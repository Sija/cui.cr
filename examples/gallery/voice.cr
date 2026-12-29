require "./page"

class Gallery::Voice < Gallery::Page
  title "Voice", :mic

  RATE       =  20 # Levels a second.
  MAX_LEVELS = 600 # Thirty seconds.
  MAX_NOTES  =   8
  SAMPLES    =  64 # Levels in the waveform of a message.

  # A turn in a spoken conversation. While the assistant thinks there is no sound.
  record Turn, speaker : CUI::VoiceOwner, seconds : Float32, words : String? = nil do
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

  RECEIVED = Array.new(SAMPLES) do |index|
    (0.2_f32 + noise(index * 0.3_f32, 0.4_f32) * 0.8_f32) * (Math.sin(index * 0.45_f32 + 0.4_f32) > -0.7_f32 ? 1_f32 : 0.15_f32)
  end

  CLIP = Array.new(160) do |index|
    (0.2_f32 + noise(index * 0.22_f32, 1.3_f32) * 0.8_f32) * (Math.sin(index * 0.12_f32 + 1) > -0.75_f32 ? 1_f32 : 0.1_f32)
  end

  @draft = CUI::TextBuffer.new(capacity: 255)
  @notes = [CUI::VoiceNote.new(RECEIVED, 9.seconds)]
  @recording = false
  @take = [] of Float32
  @muted = false
  @call = Deque(Float32).new
  @speakers = Deque(CUI::VoiceOwner).new
  @call_started = 0.0
  @clip_progress = 0.3_f32
  @last : Time::Span?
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
    passed = @last.try { |last| ui.time - last } || Time::Span.zero
    @last = ui.time
    now = ui.time.total_seconds
    measure(now)
    messages(ui, passed)
    session(ui, now)
    ui.redraw_in(1.second / RATE)
    section(ui, "Voice waveform", "The strip on its own: the newest levels scroll in from the right, a finished clip fits the width and seeks.")
    ui.column(gap: 12, width: CUI.grow, max_width: 620) do
      ui.voice_wave("live", @call, owners: @speakers.to_a)
      @clip_progress = ui.voice_wave("clip", CLIP, @clip_progress)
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
      @speakers << turn.speaker
      @call << call_level(turn, time)
      @next_level += 1 / RATE
    end
    @next_level = now if @next_level - now > 1 # After a pause, start from now.
  end

  private def call_level(turn, time) : Float32
    case
    when turn.thinking?      then CUI::VOICE_SILENT
    when turn.speaker.reply? then Voice.level(time * 1.4_f32, 5_f32)
    when @muted              then 0_f32
    else                          0.8_f32 * Voice.level(time * 1.3_f32, 2_f32)
    end
  end

  private def messages(ui, passed)
    section(ui, "Voice messages", "Press the microphone to record: the strip scrolls with the level. Cancel throws the take away, send adds it below.")
    ui.column(gap: 10, width: CUI.grow, max_width: 620) do
      @notes = @notes.map_with_index do |note, index|
        if note.playing
          note = play(note, passed)
          ui.redraw_in(1.second / 30)
        end
        # The first one was received.
        ui.scope(index) { ui.voice_note("note", note, mine: index > 0) }
      end
      composer(ui)
      ui.redraw_in(1.second / RATE) if @recording
    end
  end

  # Nothing sounds: only the position moves.
  private def play(note, passed) : CUI::VoiceNote
    position = note.position + passed * note.speed
    return note.copy_with(position: position) if position < note.duration
    note.copy_with(position: Time::Span.zero, playing: false)
  end

  private def seconds(levels : Int32) : Time::Span
    levels.seconds / RATE
  end

  private def composer(ui)
    result = ui.chat_composer("composer", @draft, placeholder: "Message", microphone: true,
      recording: (seconds(@take.size) if @recording), levels: @take)
    if result.record?
      @recording = true
      @take.clear
    end
    @recording = false if result.cancel?
    send_take if result.voice?
    @draft.clear if result.send?
  end

  private def send_take
    @recording = false
    @notes.delete_at(1) if @notes.size == MAX_NOTES # The first one stays.
    @notes << CUI::VoiceNote.new(CUI.resample_voice(@take, SAMPLES), seconds(@take.size))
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
      session = ui.voice_session("call", state(turn), @call, @muted, owners: @speakers.to_a,
        transcript: words[0, shown], upcoming: words[shown..], speaker: said.speaker)
      @muted = session.muted
      if session.ended
        @call_started = now
        @call.clear
        @speakers.clear
        ui.toast("Call ended", description: "A new one starts from the top.")
      end
    end
  end

  private def state(turn) : CUI::VoiceState
    case
    when turn.thinking?      then CUI::VoiceState::Thinking
    when turn.speaker.reply? then CUI::VoiceState::Speaking
    when @muted              then CUI::VoiceState::Muted
    else                          CUI::VoiceState::Listening
    end
  end
end
