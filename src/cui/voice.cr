module CUI
  alias VoiceState = LibCUI::VoiceState
  alias VoiceOwner = LibCUI::VoiceOwner

  # The level of a stretch without any audio.
  VOICE_SILENT = -1_f32

  # Fits the levels of a recording into fewer *columns*, to keep with a message.
  def self.resample_voice(levels : Enumerable, columns : Int32) : Array(Float32)
    raise ArgumentError.new("Expected at least one column") unless columns > 0
    loudness = levels.map(&.to_f32).to_a
    resampled = Array(Float32).new(columns, 0_f32)
    count = LibCUI.voice_resample(loudness, loudness.size, resampled, columns)
    resampled.first(count)
  end

  # A recorded message of `Frame#voice_note`, with the state of its playback.
  # *levels* are its loudness from 0 to 1.
  record VoiceNote, levels : Array(Float32), duration : Time::Span,
    position : Time::Span = Time::Span.zero, speed : Float32 = 1_f32, playing : Bool = false

  # The state to keep after `Frame#voice_session`, and whether to end it.
  record VoiceSession, muted : Bool, ended : Bool
end

class CUI::Frame
  # The loudness of a voice, from 0 to 1 with the newest last, or
  # `CUI::VOICE_SILENT`. The newest levels scroll in, unless *clip* fits all of
  # them. *owners* are one per level, for two voices.
  def voice_wave(id : String, levels : Enumerable, *, clip : Bool = false,
                 owners : Array(VoiceOwner)? = nil, owner : VoiceOwner = :you,
                 color : Color | Token? = nil, pitch : Number = 0,
                 width : Size | Number? = nil) : Nil
    opts = LibCUI::VoiceWaveOpts.new(clip: clip, owner: owner, color: paint(color),
      pitch: pitch.to_f32, width: extent(width))
    draw_voice(id, levels, owners, pointerof(opts))
  end

  # A recording of which the part up to *progress*, from 0 to 1, was played. A
  # click, a drag or an arrow key, by *step*, seeks. Returns the progress to keep.
  def voice_wave(id : String, levels : Enumerable, progress : Number, *,
                 owners : Array(VoiceOwner)? = nil, owner : VoiceOwner = :you,
                 color : Color | Token? = nil, pitch : Number = 0, step : Number = 0.05,
                 width : Size | Number? = nil) : Float32
    slide(progress, 0..1) do |value|
      opts = LibCUI::VoiceWaveOpts.new(progress: value, owner: owner, color: paint(color),
        pitch: pitch.to_f32, step: positive(step).to_f32, width: extent(width))
      draw_voice(id, levels, owners, pointerof(opts))
    end
  end

  private def draw_voice(id, levels, owners, opts) : Nil
    loudness = floats(levels)
    opts.value.owners = voice_owners(owners, loudness.size)
    LibCUI.voice_wave_ex(self, id, kept(loudness), loudness.size, opts)
  end

  private def voice_owners(owners : Array(VoiceOwner)?, size : Int32) : UInt8*
    return Pointer(UInt8).null unless owners
    raise ArgumentError.new("Expected #{size} owners, got #{owners.size}") unless owners.size == size
    kept(owners.map(&.value.to_u8))
  end

  # A recorded message in a bubble. It plays nothing itself: pass the position on
  # every frame. Returns the note to keep for the next frame.
  def voice_note(id : String, note : VoiceNote, *, mine : Bool = false,
                 width : Size | Number? = nil) : VoiceNote
    state = LibCUI::VoiceNote.new(levels: kept(note.levels), count: note.levels.size,
      position: note.position.total_seconds.to_f32, duration: note.duration.total_seconds.to_f32,
      speed: note.speed, playing: note.playing)
    opts = LibCUI::VoiceNoteOpts.new(mine: mine, width: extent(width))
    events = LibCUI.voice_note_ex(self, id, pointerof(state), pointerof(opts))
    return note if events.zero?
    position = events.bits_set?(LibCUI::PLAYER_SEEK) ? state.position.seconds : note.position
    note.copy_with(position: position, speed: state.speed, playing: state.playing)
  end

  # A spoken conversation, with both voices on one strip. *transcript* is what
  # *speaker* said so far, and *upcoming* the rest.
  #
  # ```
  # session = ui.voice_session("talk", :listening, levels, muted, owners: owners)
  # muted = session.muted
  # hang_up if session.ended
  # ```
  def voice_session(id : String, state : VoiceState, levels : Enumerable, muted : Bool = false, *,
                    owners : Array(VoiceOwner)? = nil, label : String? = nil,
                    transcript : String? = nil, upcoming : String? = nil,
                    speaker : VoiceOwner = :you, you : String? = nil, assistant : String? = nil,
                    mutable : Bool = true, endable : Bool = true,
                    width : Size | Number? = nil) : VoiceSession
    loudness = floats(levels)
    opts = LibCUI::VoiceSessionOpts.new(speaker: speaker, no_end: !endable, width: extent(width))
    opts.owners = voice_owners(owners, loudness.size)
    opts.label = cstr(label)
    opts.transcript = cstr(transcript)
    opts.upcoming = cstr(upcoming)
    opts.you = cstr(you)
    opts.assistant = cstr(assistant)
    opts.muted = pointerof(muted) if mutable
    events = LibCUI.voice_session_ex(self, id, state, kept(loudness), loudness.size, pointerof(opts))
    VoiceSession.new(muted, events.bits_set?(LibCUI::VOICE_SESSION_END))
  end
end
