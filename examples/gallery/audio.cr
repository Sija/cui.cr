require "./page"

class Gallery::Audio < Gallery::Page
  title "Audio", :audio_lines

  CHANNELS = %w[Kick Snare Bass Keys Vocals FX]
  MARKS    = [6_f32, 0_f32, -6_f32, -12_f32, -24_f32, -48_f32]

  @cutoff = 1800_f32
  @resonance = 0.3_f32
  @attack = 12_f32
  @pan = 0.15_f32
  @gains = [-4_f32, -9_f32, 0_f32, -15_f32, -6_f32, -2_f32]
  @tick = 0
  @tour = -1
  STEPS = [
    native(TourStep.new(title: "Turn a knob", body: "Drag up and down. Hold Shift for fine steps, double-click to reset.",
      placement: :bottom_start)),
    native(TourStep.new(title: "Watch the levels", body: "Bars fall back after each peak; the mark above them holds the peak a moment.",
      placement: :top_start)),
    native(TourStep.new(title: "Ride the faders", body: "Click a fader, then use the wheel or the arrow keys.",
      placement: :left_start)),
  ]

  @steps : Array(LibCUI::TourStep) = STEPS.dup

  # The button of the tour is above the first section.
  def components : Array(Component)
    [Component.new("Tour")] + super
  end

  def render(ui : CUI::Frame)
    @tick += 1
    levels = CHANNELS.map_with_index { |_, channel| [level(channel, 0), level(channel, 1)] }
    ui.button("Take the tour", icon: :sparkles, variant: :outline) { @tour = 0 }
    ui.row(gap: 16, wrap: true, align: :start) do
      ui.card(gap: 16, min_width: 280) { synth(ui, levels) }
      ui.card(horizontal: true, gap: 8, wrap: true) do
        CHANNELS.each_with_index { |name, channel| ui.scope(channel) { fader(ui, name, channel, levels[channel]) } }
      end
    end
    native ui.tour("audio-tour", @steps, @steps.size, pointerof(@tour)) if @tour >= 0
  end

  # A made-up beat for each channel, a little apart left and right.
  private def level(channel, side) : Float32
    time = (@tick + side * 5) / 60_f32
    beat = (time * (1.8_f32 + 0.2_f32 * channel) + channel * 0.31_f32) % 1_f32
    (0.3_f32 + 0.1_f32 * channel) * (0.2_f32 + 0.8_f32 * Math.exp(-beat * (2.5_f32 + channel)))
  end

  private def synth(ui, levels)
    heading(ui, "Synth", components: ["Knob", "Level meter", "Fader"])
    ui.row(gap: 14, wrap: true) do
      native ui.knob("Cutoff", pointerof(@cutoff), 20, 20_000, unit: "Hz", log_scale: true, reset: 1000)
      explain(ui, 0)
      native ui.knob("Resonance", pointerof(@resonance), 0, 1, format: "%.2f")
      native ui.knob("Attack", pointerof(@attack), 1, 2000, unit: "ms", log_scale: true, reset: 10)
      native ui.knob("Pan", pointerof(@pan), -1, 1, bipolar: true, format: "%+.2f")
    end
    mix = [levels[0][0] * 1.4_f32, levels[4][1] * 1.3_f32]
    native ui.level_meter("master", mix, mix.size, horizontal: true, length: 240, scale: true, segmented: true)
    explain(ui, 1)
  end

  private def fader(ui, name, channel, levels)
    native ui.fader(name, @gains.to_unsafe + channel, -48, 6, unit: "dB", length: 180, ticks: MARKS,
      tick_count: channel.zero? ? MARKS.size : 0, meter: levels, meter_channels: levels.size)
    explain(ui, 2) if channel == 2
  end

  # Points a step of the tour at the last widget.
  private def explain(ui, step)
    @steps.update(step) do |stop|
      stop.target = LibCUI.last_id(ui)
      stop
    end
  end
end
