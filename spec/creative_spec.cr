require "./spec_helper"

describe CUI do
  it "evaluates curves and gradients" do
    keys = [CUI::CurveKey.new(0, 0, :linear), CUI::CurveKey.new(1, 10)]
    CUI.curve_value(keys, 0.5).should be_close(5, 0.01)
    stops = [CUI::GradientStop.new(0, CUI::Color.rgb(0x000000)), CUI::GradientStop.new(1, CUI::Color.rgb(0xffffff))]
    CUI.gradient_color(stops, 0.5).r.should be_close(128, 2)
    expect_raises(ArgumentError) { CUI.gradient_color([] of CUI::GradientStop, 0) }
  end
end

describe CUI::Frame do
  it "edits a curve" do
    keys = [CUI::CurveKey.new(0, 0), CUI::CurveKey.new(0.5, 0.5, :free, handle_in: {-0.1, 0}, handle_out: {0.1, 0}), CUI::CurveKey.new(1, 1)]
    selected = nil.as(Int32?)
    added = [] of Int32
    removed = [] of Int32
    stage = Stage.open(500, 400) do |ui|
      result = ui.curve_editor("ease", keys, selected, playhead: 0.3, x_label: "Time")
      keys, selected = result.keys, result.selected
      result.added.try { |index| added << index }
      result.removed.try { |index| removed << index }
    end
    stage.draw
    2.times { stage.click(400, 40) }
    keys.size.should eq(4)
    added.should eq([2])
    keys[1].handle_in[0].should be_close(-0.1, 0.001)
    selected.should eq(2)
    stage.press(:delete)
    removed.should eq([2])
    keys.size.should eq(3)
    expect_raises(ArgumentError) { stage.ctx.frame(&.curve_editor("bad", keys, capacity: 2)) }
  end

  it "edits a gradient" do
    stops = [CUI::GradientStop.new(0, CUI::Color.rgb(0x000000)), CUI::GradientStop.new(1, CUI::Color.rgb(0xffffff))]
    selected = nil.as(Int32?)
    stage = Stage.open(400, 200) do |ui|
      result = ui.gradient_editor("sky", stops, selected)
      stops, selected = result.stops, result.selected
    end
    stage.draw
    stage.click(200, 12)
    stops.size.should eq(3)
    stops[1].position.should be_close(0.5, 0.03)
    selected.should eq(1)
  end

  it "moves creative sliders" do
    ratio, hue, steps = 0.5_f32, 180_f32, 1
    actions = 0
    stage = Stage.open(400, 400) do |ui|
      ratio = ui.ratio_slider("COFFEE", "MILK", ratio, tone: :warning)
      result = ui.gradient_slider("Hue", hue, 0..360, swatch: true, tool: CUI::Icon::Search, tooltip: "Pick")
      hue = result.value
      actions += 1 if result.action
      count = ui.step_slider("Copies", steps, 1..3, names: %w[one two three])
      steps = count.value
      ui.gradient_slider("Own", 0, 0..1, plain: true, stops: [
        CUI::GradientStop.new(0, CUI::Color.rgb(0x000000)), CUI::GradientStop.new(1, CUI::Color.rgb(0xffffff)),
      ])
      GC.collect
    end
    stage.drag({200, 26}, {240, 26})
    ratio.should be_close(0.6, 0.05)
    stage.press(:tab)
    6.times do
      stage.press(:tab)
      stage.press(:right)
      stage.press(:enter)
    end
    hue.should be > 180
    steps.should be > 1
    actions.should be > 0
    expect_raises(ArgumentError) { stage.ctx.frame(&.step_slider("Bad", 5, 1..3)) }
  end

  it "picks palettes, ratios and seeds" do
    palette = CUI::PaletteResult.new([CUI::Color.rgb(0x112233), CUI::Color.rgb(0x445566)], [false, false], 7_u32, false)
    shuffled = false
    aspect, format, saved = 0, 0, false
    seed, locked, rolled = 5_u32, false, false
    stage = Stage.open(400, 500) do |ui|
      palette = ui.palette_strip("Colors", palette.colors, palette.locked, palette.seed)
      shuffled ||= palette.shuffled
      aspect = ui.aspect_picker("Aspect", aspect, [CUI::Aspect.new(1, 1), CUI::Aspect.new(16, 9)], custom: "Free")
      result = ui.option_action("Save as", %w[PNG JPG], format, CUI::Icon::Download, tooltip: "Save")
      format = result.value
      saved ||= result.action
      roll = ui.seed_field("Seed", seed, locked)
      seed, locked = roll.seed, roll.locked
      rolled ||= roll.rolled
    end
    10.times do
      stage.press(:tab)
      stage.press(:enter)
    end
    palette.locked.should contain(true)
    shuffled.should be_true
    palette.colors.should contain(CUI::Color.rgb(0x112233))
    palette.seed.should_not eq(7)
    saved.should be_true
    rolled.should be_true
    seed.should_not eq(5)
    expect_raises(ArgumentError) { stage.ctx.frame(&.aspect_picker("Bad", 1, [CUI::Aspect.new(1, 1)])) }
  end

  it "removes a tag" do
    removed = 0
    stage = Stage.open do |ui|
      ui.status_tag(:in_progress).should be_false
      ui.status_tag(:custom, "Red", icon: CUI::Icon::Mail, tone: :danger, removable: true, id: "red") { removed += 1 }
    end
    stage.press(:tab)
    stage.press(:enter)
    removed.should eq(1)
  end
end
