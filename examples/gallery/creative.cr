require "./page"

class Gallery::Creative < Gallery::Page
  title "Creative controls", :palette

  TAGS = {
    "Pending"     => CUI::TagStatus::Pending,
    "In progress" => CUI::TagStatus::InProgress,
    "Submitted"   => CUI::TagStatus::Submitted,
    "In review"   => CUI::TagStatus::InReview,
    "Success"     => CUI::TagStatus::Success,
    "Failed"      => CUI::TagStatus::Failed,
    "Expired"     => CUI::TagStatus::Expired,
  }

  COLORS      = {0xeef0f5, 0x5c6370, 0x37c6d0, 0x1f3a5f, 0xf2bd68}.map { |color| CUI::Color.rgb(color) }.to_a
  BACKGROUNDS = %w[hidden visible]
  FORMATS     = {"png" => "2.4 MB", "jpg" => "640 KB", "webp" => "410 KB"}

  @tags : Hash(String, CUI::TagStatus) = TAGS.dup
  @coffee = 0.37_f32
  @training = 0.8_f32
  @hue = 190_f32
  @kelvin = 5600_f32
  @opacity = 0.72_f32
  @picking = false
  @variations = 3
  @generated = 0
  @palette : Array(CUI::Color) = COLORS
  @locked : Array(Bool) = Array.new(COLORS.size, false)
  @palette_seed = 7_u32
  @aspect = 1
  @background = 0
  @format = 0
  @saved_as : Int32?
  @seed = 1234567890_u32
  @seed_fixed = false

  def render(ui : CUI::Frame)
    status_tags(ui)
    section(ui, "Ratio slider", "Two named parts with a bar between them. Drag it or use the arrow keys (Shift for steps of ten).")
    ui.column(gap: 12, width: CUI.grow) do
      @coffee = ui.ratio_slider("COFFEE", "MILK", @coffee, tone: :warning)
      @training = ui.ratio_slider("TRAIN", "TEST", @training, tone: :info)
    end
    gradient_sliders(ui)
    section(ui, "Palette strip", "Click a swatch to lock it, then shuffle the rest.")
    strip = ui.palette_strip("Color palette", @palette, @locked, @palette_seed, note: "Click a swatch to lock it")
    @palette, @locked, @palette_seed = strip.colors, strip.locked, strip.seed
    image_options(ui)
  end

  private def status_tags(ui)
    section(ui, "Status tag", "An icon, a label and a tinted fill for each state. Click a small tag to remove it.")
    ui.row(gap: 8, wrap: true) do
      TAGS.each { |label, status| ui.status_tag(status, label) }
    end
    ui.row(gap: 6, wrap: true, align: :center) do
      if @tags.empty?
        ui.button("Bring them back", size: :sm, variant: :ghost) { @tags = TAGS.dup }
      else
        @tags.reject! { |label, status| ui.status_tag(status, label, size: :sm, removable: true) }
      end
    end
  end

  private def gradient_sliders(ui)
    section(ui, "Gradient and step sliders", "The track is the value: a hue, a white balance, an opacity. Step sliders snap to a few stops.",
      components: ["Gradient slider", "Step slider"])
    ui.grid(columns: 2, min_column_width: 260, gap: 12, width: CUI.grow) do
      @hue = ui.gradient_slider("Hue", @hue, 0..360, swatch: true).value
      balance = ui.gradient_slider("White balance", @kelvin, 2500..10_000, track: :temperature, step: 100,
        tool: :target, tooltip: "Pick from image", tool_on: @picking)
      @kelvin = balance.value
      @picking = !@picking if balance.action
      @opacity = ui.gradient_slider("Opacity", @opacity, 0..1, track: :opacity, color: CUI::Color.rgb(0x2bb8a6)).value
      # The text shows the number of images from before this frame.
      made = "#{@variations} · generated #{@generated} times" if @generated > 0
      steps = ui.step_slider("Variations", @variations, 1..4, tool: :refresh_cw, tooltip: "Generate", note: made)
      @variations = steps.value
      @generated += 1 if steps.action
    end
  end

  private def image_options(ui)
    section(ui, "Aspect ratio, options and seed", "Each ratio drawn as its own shape, a choice with the action it feeds, and a seed that rolls.",
      components: ["Aspect ratio", "Option with an action", "Seed field"])
    ui.column(gap: 12, width: CUI.grow) do
      @aspect = ui.aspect_picker("Aspect ratio", @aspect, custom: "Custom")
      ui.grid(columns: 2, min_column_width: 260, gap: 12, width: CUI.grow) do
        @background = ui.option_action("Background", BACKGROUNDS, @background, :scissors, tooltip: "Cut out",
          note: "erase").value
        size = FORMATS.values[@format]
        option = ui.option_action("Save as", FORMATS.keys, @format, :download, tooltip: "Download",
          note: @saved_as == @format ? "saved, #{size}" : size)
        @format = option.value
        @saved_as = @format if option.action
      end
      seed = ui.seed_field("Seed", @seed, @seed_fixed, note: @seed_fixed ? "Same image every run" : "Random each run")
      @seed, @seed_fixed = seed.seed, seed.locked
    end
  end
end
