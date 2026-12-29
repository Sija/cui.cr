require "./page"

class Gallery::Voice < Gallery::Page
  title "Voice", :mic

  RATE       =  20 # Levels a second.
  MAX_LEVELS = 600 # Thirty seconds.
  MAX_NOTES  =   8

  SILENT = -1_f32

  # A turn in a spoken conversation. While the assistant thinks there is no sound.
  record Turn, speaker : LibCUI::VoiceOwner, seconds : Float32, words : String? = nil do
    def thinking? : Bool
      words.nil?
    end
  end

  # You ask, it thinks and answers, in a loop.
  CONVERSATION = [
    Turn.new(:you, 3.2_f32, "What's the weather like tomorrow morning?"),
    Turn.new(:reply, 1.4_f32),
    Turn.new(:reply, 4.2_f32, "Clear and cool, about 9 degrees at eight, warming to 15 by noon."),
    Turn.new(:you, 2.4_f32, "Should I bring a jacket?"),
    Turn.new(:reply, 1.1_f32),
    Turn.new(:reply, 3_f32, "A light one, yes. It's breezy until around ten."),
  ]

  # A voice message, with a short waveform.
  class Note
    SAMPLES = 64

    getter? mine : Bool
    @levels : Array(Float32)
    @note : LibCUI::VoiceNote

    def initialize(@levels, duration : Float32, @mine = false)
      @note = LibCUI::VoiceNote.new(levels: @levels, count: SAMPLES, duration: duration, speed: 1)
    end

    # Nothing sounds: only the position moves.
    def play(seconds : Float32) : Nil
      @note.position += seconds * (@note.speed > 0 ? @note.speed : 1)
      return if @note.position < @note.duration
      @note.position = 0
      @note.playing = false
    end

    def playing? : Bool
      @note.playing
    end

    def to_unsafe
      pointerof(@note)
    end
  end

  RECEIVED = Array.new(Note::SAMPLES) do |index|
    (0.2_f32 + noise(index * 0.3_f32, 0.4_f32) * 0.8_f32) * (Math.sin(index * 0.45_f32 + 0.4_f32) > -0.7_f32 ? 1_f32 : 0.15_f32)
  end

  CLIP = Array.new(160) do |index|
    (0.2_f32 + noise(index * 0.22_f32, 1.3_f32) * 0.8_f32) * (Math.sin(index * 0.12_f32 + 1) > -0.75_f32 ? 1_f32 : 0.1_f32)
  end

  @draft = CUI::TextBuffer.new(capacity: 255)
  @notes : Array(Note) = [Note.new(RECEIVED, 9_f32)]
  @recording = false
  @take = [] of Float32
  @muted = false
  @call = Deque(Float32).new
  @speakers = Deque(UInt8).new
  @call_started = 0.0
  @clip_progress = 0.3_f32
  @last : Float64?
  @next_level = 0.0

  # A stand-in for a microphone: words with pauses between them.
  protected def self.level(time : Float32, seed : Float32) : Float32
    word = Math.sin(time * 2.6_f32 + seed) > -0.45_f32
    (word ? 1_f32 : 0.06_f32) * (0.28_f32 + noise(time * 2.4_f32, seed) * 0.72_f32)
  end

  protected def self.noise(time : Float32, seed : Float32) : Float32
    (Math.sin(time * 1.7_f32 + seed) * 0.5_f32 + Math.sin(time * 3.1_f32 + seed * 2.3_f32) * 0.3_f32 +
      Math.sin(time * 7.3_f32 + seed * 0.7_f32) * 0.2_f32) * 0.5_f32 + 0.5_f32
  end

  # The turn at the given time, by its index, and how far into it that is.
  protected def self.turn_at(time : Float32) : {Int32, Float32}
    time %= CONVERSATION.sum(0_f32, &.seconds)
    CONVERSATION.each_with_index do |turn, index|
      return {index, time} if time < turn.seconds
      time -= turn.seconds
    end
    {0, 0_f32}
  end

  def render(ui : CUI::Frame)
    now = ui.time.total_seconds
    passed = @last.try { |last| (now - last).to_f32 } || 0_f32
    @last = now
    measure(now)
    messages(ui, passed)
    session(ui, now)
    ui.redraw_in(1.second / RATE)
    section(ui, "Voice waveform", "The strip on its own: the newest levels scroll in from the right, a finished clip fits the width and seeks.")
    ui.column(gap: 12, width: CUI.grow, max_width: 620) do
      native ui.voice_wave("live", @call.to_a, @call.size, owners: @speakers.to_a)
      native ui.voice_wave("clip", CLIP, CLIP.size, progress: pointerof(@clip_progress))
    end
  end

  # Measures the microphone and the call a few times a second, as an app would
  # read its audio input.
  private def measure(now)
    while @next_level <= now
      time = @next_level.to_f32
      @take << 0.85_f32 * Voice.level(time * 1.1_f32, 1.7_f32) if @recording && @take.size < MAX_LEVELS
      turn = CONVERSATION[Voice.turn_at(time - @call_started.to_f32)[0]]
      if @call.size == 240
        @call.shift
        @speakers.shift
      end
      @speakers << turn.speaker.value.to_u8
      @call << call_level(turn, time)
      @next_level += 1 / RATE
    end
    @next_level = now if @next_level - now > 1 # After a pause, start from now.
  end

  private def call_level(turn, time) : Float32
    case
    when turn.thinking?      then SILENT
    when turn.speaker.reply? then Voice.level(time * 1.4_f32, 5_f32)
    when @muted              then 0_f32
    else                          0.8_f32 * Voice.level(time * 1.3_f32, 2_f32)
    end
  end

  private def messages(ui, passed)
    section(ui, "Voice messages", "Press the microphone to record: the strip scrolls with the level. Cancel throws the take away, send adds it below.")
    ui.column(gap: 10, width: CUI.grow, max_width: 620) do
      @notes.each_with_index do |note, index|
        if note.playing?
          note.play(passed)
          ui.redraw_in(1.second / 30)
        end
        ui.scope(index) { native ui.voice_note("note", note, mine: note.mine?) }
      end
      composer(ui)
      ui.redraw_in(1.second / RATE) if @recording
    end
  end

  private def composer(ui)
    events = native ui.chat_composer("composer", @draft, @draft.capacity + 1, placeholder: "Message", mic: true,
      recording: @recording, levels: @take, level_count: @take.size, record_seconds: @take.size / RATE)
    if events.bits_set?(LibCUI::COMPOSER_RECORD)
      @recording = true
      @take.clear
    end
    @recording = false if events.bits_set?(LibCUI::COMPOSER_CANCEL)
    send_take if events.bits_set?(LibCUI::COMPOSER_VOICE)
    @draft.clear if events.bits_set?(LibCUI::COMPOSER_SEND)
  end

  private def send_take
    @recording = false
    @notes.delete_at(1) if @notes.size == MAX_NOTES # The first one stays.
    levels = Array.new(Note::SAMPLES, 0_f32)
    LibCUI.voice_resample(@take, @take.size, levels, levels.size)
    @notes << Note.new(levels, @take.size.to_f32 / RATE, mine: true)
  end

  private def session(ui, now)
    section(ui, "Voice session", "Both voices on one timeline, with the live transcript. While it thinks there is no sound, so the strip stays flat.")
    index, into = Voice.turn_at((now - @call_started).to_f32)
    turn = CONVERSATION[index]
    said = turn.thinking? ? CONVERSATION[index - 1] : turn
    words = said.words.to_s
    spoken = turn.thinking? ? 1_f32 : Math.min(into / turn.seconds * 1.15_f32, 1_f32)
    shown = (words.size * spoken).to_i

    ui.card(pad: 20, width: CUI.grow, max_width: 620) do
      events = native ui.voice_session("call", state(turn), @call.to_a, @call.size, owners: @speakers.to_a,
        transcript: words[0, shown], upcoming: words[shown..], speaker: said.speaker, muted: pointerof(@muted))
      if events.bits_set?(LibCUI::VOICE_SESSION_END)
        @call_started = now
        @call.clear
        @speakers.clear
        ui.toast("Call ended", description: "A new one starts from the top.")
      end
    end
  end

  private def state(turn) : LibCUI::VoiceState
    case
    when turn.thinking?      then LibCUI::VoiceState::Thinking
    when turn.speaker.reply? then LibCUI::VoiceState::Speaking
    when @muted              then LibCUI::VoiceState::Muted
    else                          LibCUI::VoiceState::Listening
    end
  end
end
