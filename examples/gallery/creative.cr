require "./page"

class Gallery::Creative < Gallery::Page
  title "Creative controls", :palette

  TAGS = {
    "Pending"     => LibCUI::TagStatus::Pending,
    "In progress" => LibCUI::TagStatus::InProgress,
    "Submitted"   => LibCUI::TagStatus::Submitted,
    "In review"   => LibCUI::TagStatus::InReview,
    "Success"     => LibCUI::TagStatus::Success,
    "Failed"      => LibCUI::TagStatus::Failed,
    "Expired"     => LibCUI::TagStatus::Expired,
  }

  COLORS      = {0xeef0f5, 0x5c6370, 0x37c6d0, 0x1f3a5f, 0xf2bd68}.map { |color| CUI::Color.rgb(color).to_unsafe }
  BACKGROUNDS = %w[hidden visible]
  FORMATS     = {"png" => "2.4 MB", "jpg" => "640 KB", "webp" => "410 KB"}

  @tags : Hash(String, LibCUI::TagStatus) = TAGS.dup
  @coffee = 0.37_f32
  @training = 0.8_f32
  @hue = 190_f32
  @kelvin = 5600_f32
  @opacity = 0.72_f32
  @picking = false
  @variations = 3
  @generated = 0
  @palette : Array(LibCUI::Color) = COLORS.to_a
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
      native ui.ratio_slider("COFFEE", "MILK", pointerof(@coffee), tone: :warning)
      native ui.ratio_slider("TRAIN", "TEST", pointerof(@training), tone: :info)
    end
    gradient_sliders(ui)
    section(ui, "Palette strip", "Click a swatch to lock it, then shuffle the rest.")
    native ui.palette_strip("Color palette", @palette, @locked, @palette.size, seed: pointerof(@palette_seed),
      value: "Click a swatch to lock it")
    image_options(ui)
  end

  private def status_tags(ui)
    section(ui, "Status tag", "An icon, a label and a tinted fill for each state. Click a small tag to remove it.")
    ui.row(gap: 8, wrap: true) do
      TAGS.each { |label, status| native ui.status_tag(label, status) }
    end
    ui.row(gap: 6, wrap: true, align: :center) do
      if @tags.empty?
        ui.button("Bring them back", size: :sm, variant: :ghost) { @tags = TAGS.dup }
      else
        @tags.reject! { |label, status| native ui.status_tag(label, status, size: :sm, removable: true) }
      end
    end
  end

  private def gradient_sliders(ui)
    section(ui, "Gradient and step sliders", "The track is the value: a hue, a white balance, an opacity. Step sliders snap to a few stops.",
      components: ["Gradient slider", "Step slider"])
    ui.grid(columns: 2, min_column_width: 260, gap: 12, width: CUI.grow) do
      native ui.gradient_slider("Hue", pointerof(@hue), 0, 360, swatch: true)
      events = native ui.gradient_slider("White balance", pointerof(@kelvin), 2500, 10_000, track: :temperature, step: 100,
        tool: :target, tool_tooltip: "Pick from image", tool_on: @picking)
      @picking = !@picking if events.bits_set?(LibCUI::WELL_ACTION)
      native ui.gradient_slider("Opacity", pointerof(@opacity), 0, 1, track: :opacity, color: CUI::Color.rgb(0x2bb8a6))
      # The text shows the number of images from before this frame.
      made = "#{@variations} · generated #{@generated} times" if @generated > 0
      events = native ui.step_slider("Variations", pointerof(@variations), 1, 4, tool: :refresh_cw,
        tool_tooltip: "Generate", value: made)
      @generated += 1 if events.bits_set?(LibCUI::WELL_ACTION)
    end
  end

  private def image_options(ui)
    section(ui, "Aspect ratio, options and seed", "Each ratio drawn as its own shape, a choice with the action it feeds, and a seed that rolls.",
      components: ["Aspect ratio", "Option with an action", "Seed field"])
    ui.column(gap: 12, width: CUI.grow) do
      native ui.aspect_picker("Aspect ratio", pointerof(@aspect), custom: true)
      ui.grid(columns: 2, min_column_width: 260, gap: 12, width: CUI.grow) do
        native ui.option_action("Background", BACKGROUNDS, BACKGROUNDS.size, pointerof(@background), :scissors,
          tooltip: "Cut out", value: "erase")
        size = FORMATS.values[@format]
        events = native ui.option_action("Save as", FORMATS.keys, FORMATS.size, pointerof(@format), :download,
          tooltip: "Download", value: @saved_as == @format ? "saved, #{size}" : size)
        @saved_as = @format if events.bits_set?(LibCUI::WELL_ACTION)
      end
      native ui.seed_field("Seed", pointerof(@seed), pointerof(@seed_fixed),
        value: @seed_fixed ? "Same image every run" : "Random each run")
    end
  end
end
