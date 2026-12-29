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
  @tour : Int32?

  @steps = [
    CUI::TourStep.new("Turn a knob", "Drag up and down. Hold Shift for fine steps, double-click to reset."),
    CUI::TourStep.new("Watch the levels", "Bars fall back after each peak; the mark above them holds the peak a moment.",
      placement: :top_start),
    CUI::TourStep.new("Ride the faders", "Click a fader, then use the wheel or the arrow keys.", placement: :left_start),
  ]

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
    @tour = ui.tour("audio-tour", @steps, @tour)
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
      @cutoff = ui.knob("Cutoff", @cutoff, 20..20_000, unit: "Hz", log_scale: true, reset: 1000)
      explain(ui, 0)
      @resonance = ui.knob("Resonance", @resonance, 0..1, format: "%.2f")
      @attack = ui.knob("Attack", @attack, 1..2000, unit: "ms", log_scale: true, reset: 10)
      @pan = ui.knob("Pan", @pan, -1..1, bipolar: true, format: "%+.2f")
    end
    mix = [levels[0][0] * 1.4_f32, levels[4][1] * 1.3_f32]
    ui.level_meter("master", mix, horizontal: true, length: 240, scale: true, segmented: true)
    explain(ui, 1)
  end

  private def fader(ui, name, channel, levels)
    @gains[channel] = ui.fader(name, @gains[channel], -48..6, unit: "dB", length: 180,
      ticks: (MARKS if channel.zero?), meter: levels)
    explain(ui, 2) if channel == 2
  end

  # Points a step of the tour at the last widget.
  private def explain(ui, step)
    @steps[step] = @steps[step].copy_with(target: ui.last_id)
  end
end
