require "./spec_helper"

describe CUI::Frame do
  it "selects several items" do
    chosen = [2]
    fruits = [Fruit::Pear]
    stage = Stage.open do |ui|
      chosen = ui.multi_select("list", %w[a b c], chosen, label: "Letters")
      fruits = ui.multi_select("fruits", Fruit.values, fruits, &.to_s)
    end
    stage.press(:tab)
    stage.press(:enter)
    stage.draw
    stage.press(:down)
    stage.press(:enter)
    chosen.size.should_not eq(1)
    chosen.should eq(chosen.sort)
    fruits.should eq([Fruit::Pear])
    expect_raises(ArgumentError) { stage.ctx.frame(&.multi_select("bad", %w[a], [1])) }
  end

  it "picks a range of days" do
    range = nil.as(Range(Time, Time)?)
    stage = Stage.open do |ui|
      range = ui.range_calendar("days", range)
      ui.date_range_picker("field", range, label: "Stay", presets: false).should eq(range)
    end
    # The second and the third week, which every month has in full.
    stage.click(125, 118)
    first = range.should_not be_nil
    stage.click(125, 154)
    picked = range.should_not be_nil
    picked.begin.should eq(first.begin)
    (picked.end.day - picked.begin.day).should eq(7)
    stage.draw 1
    range.should eq(picked)
  end

  it "keeps a time of day until it is changed" do
    time = Time::Span.new(hours: 9, minutes: 41, seconds: 5)
    stage = Stage.open do |ui|
      time = ui.time_picker("alarm", time, label: "Alarm", twelve_hour: true)
      time = ui.time_dial("dial", time)
    end
    time.should eq(Time::Span.new(hours: 9, minutes: 41, seconds: 5))
    stage.click(130, 150)
    expect_raises(ArgumentError) { stage.ctx.frame(&.time_picker("bad", 1.day)) }
  end

  it "slides values with the keyboard" do
    fruit = Fruit::Apple
    values = [50_f32, 50_f32, 50_f32, 50_f32]
    price = 20_f32..80_f32
    stage = Stage.open do |ui|
      fruit = ui.wheel_picker("wheel", fruit)
      values[0] = ui.ruler_slider("Ruler", values[0], 0..100, unit: "cm")
      values[1] = ui.scrub("Scrub", values[1], 0..100, step: 1, suffix: "px", icon: :check)
      values[2] = ui.knob("knob", values[2], 0..100, step: 1, label: "Gain", format: "%+.1f")
      values[3] = ui.fader("fader", values[3], 0..100, step: 1, ticks: [0, 50, 100], meter: [0.5, 0.2])
      price = ui.histogram_slider("Price", price, 0..100, [1, 4, 2])
      ui.level_meter("vu", [0.5, 0.9], scale: true).should be_false
      GC.collect
    end
    values.should eq([50, 50, 50, 50])
    price.should eq(20_f32..80_f32)
    stage.press(:tab)
    stage.press(:down)
    stage.draw
    fruit.should eq(Fruit::Pear)
    4.times do
      stage.press(:tab)
      stage.press(:up)
      stage.draw 20
    end
    values.count(&.!= 50).should be >= 3
    ctx = stage.ctx
    expect_raises(ArgumentError) { ctx.frame(&.knob("bad", 200, 0..100)) }
    expect_raises(ArgumentError) { ctx.frame(&.knob("bad", 0, 0..100, log_scale: true)) }
    expect_raises(ArgumentError) { ctx.frame(&.level_meter("bad", [] of Float32)) }
  end

  it "records a signature" do
    strokes = [] of Array(CUI::Vec2)
    clear = false
    stage = Stage.open(400, 200) do |ui|
      ui.signature_pad("sign", width: 400, height: 200)
      ui.clear_signature("sign") if clear
      strokes = ui.signature("sign")
    end
    strokes.should be_empty
    stage.drag({50, 50}, {150, 100})
    stage.drag({200, 50}, {300, 100})
    strokes.size.should eq(2)
    strokes.all? { |stroke| stroke.size > 2 }.should be_true
    strokes[1].first.x.should be_close(200, 2)
    clear = true
    stage.draw 1
    strokes.should be_empty
  end

  it "takes dropped files" do
    files = [] of Path
    browsed = 0
    stage = Stage.open(400, 200) do |ui|
      result = ui.dropzone("drop", extensions: %w[png .jpg], title: "Photos")
      files.concat(result.files)
      browsed += 1 if result.browse
    end
    stage.ctx.drop_files(["a.txt", "b.png", "c.jpg"], 100, 50)
    stage.draw 2
    files.should eq([Path["b.png"], Path["c.jpg"]])
    stage.click(100, 50)
    browsed.should eq(1)
  end

  it "replaces an uploaded avatar" do
    path = File.tempname("cui", ".png")
    CUI::Bitmap.new(6, 3).save(path)
    image = original = nil.as(CUI::Image?)
    begin
      stage = Stage.open(200, 200) do |ui|
        original ||= image = ui.create_image(CUI::Bitmap.new(2, 2))
        image = ui.avatar_upload("me", "Ada", image).image
      end
      stage.ctx.drop_files([path], 40, 40)
      stage.draw 3
      replaced = image.should_not be_nil
      {replaced.width, replaced.height}.should eq({6, 3})
      original.try(&.destroyed?).should be_true
    ensure
      File.delete?(path)
    end
  end

  it "edits text and money in place" do
    name = CUI::TextBuffer.new("Ada")
    amount = 1234.5
    saved = 0
    stage = Stage.open do |ui|
      saved += 1 if ui.inline_edit("name", name)
      amount = ui.money_input("price", amount, label: "Price", code: "USD")
    end
    amount.should eq(1234.5)
    stage.press(:tab)
    stage.press(:enter)
    stage.draw 2
    stage.press(:end)
    stage.type("!")
    stage.press(:enter)
    saved.should eq(1)
    name.value.should contain("!")
  end

  it "records a shortcut" do
    shortcut = nil.as(CUI::Shortcut?)
    pressed = 0
    stage = Stage.open do |ui|
      shortcut = ui.shortcut_recorder("save", shortcut)
      shortcut.try { |keys| pressed += 1 if ui.shortcut?(keys) }
    end
    stage.press(:tab)
    stage.press(:enter)
    stage.press(:k, LibCUI::Mod::Ctrl.value | LibCUI::Mod::Shift.value)
    recorded = shortcut.should_not be_nil
    recorded.key.should eq(CUI::Key::K)
    recorded.to_s.should eq("Ctrl Shift K")
  end

  it "shows money without decimals" do
    pictures = [0, 2].map do |decimals|
      stage = Stage.open(300, 60) { |ui| ui.money_input("price", 98_000, decimals: decimals) }
      stage.draw
      stage.ctx.bitmap.pixels.to_a
    end
    pictures[0].should_not eq(pictures[1])
    expect_raises(ArgumentError) { CUI::Context.new.frame(&.money_input("price", 1, decimals: -1)) }
  end

  it "refuses zeros that would become defaults" do
    ctx = CUI::Context.new
    expect_raises(ArgumentError) { ctx.frame(&.multi_select("m", %w[a], [] of Int32, max_chips: 0)) }
    expect_raises(ArgumentError) { ctx.frame(&.wheel_picker("w", %w[a], 0, rows: 0)) }
    expect_raises(ArgumentError) { ctx.frame(&.level_meter("l", [0.5], min_db: 0)) }
    ctx.frame(&.level_meter("l", [0.5], decay: 0))
  end

  it "rejects a ruler with more ticks than it can count" do
    CUI::Context.new.frame do |ui|
      ui.ruler_slider("Most", 16_000_000, 0..16_000_000).should eq(16_000_000)
      expect_raises(ArgumentError, "steps") { ui.ruler_slider("Frequency", 20_000_000, 0..100_000_000) }
      expect_raises(ArgumentError, "steps") { ui.ruler_slider("Fine", 1, 0..1, step: 1e-8) }
    end
  end
end
