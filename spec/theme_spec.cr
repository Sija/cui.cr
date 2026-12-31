require "./spec_helper"

describe CUI::Style do
  it "changes theme sizes and colors" do
    violet = CUI::Color.rgb(0x7747ff)
    CUI::Context.open(100, 100) do |ctx|
      ctx.frame do |ui|
        ui.dpi_scale.should eq(1)
        ui.reduced_motion = true
        ui.style.radius_control = 18
        ui.style.motion = 0
        ui.style[:accent] = violet
        expect_raises(ArgumentError) { ui.style.text_body = -1 }
        expect_raises(ArgumentError) { ui.style[:none] = violet }
      end
      ctx.frame do |ui|
        ui.style.radius_control.should eq(18)
        ui.style[:accent].should eq(violet)
      end
    end
  end

  it "scales the space inside buttons" do
    width = 0_f32
    spacing = 1
    stage = Stage.open do |ui|
      ui.style.spacing = spacing
      ui.row do
        ui.button("Save")
        width = ui.last_rect.w
      end
    end
    before = width
    spacing = 0.5
    stage.draw
    width.should be < before
  end

  it "changes sizes for a block only" do
    inside = outside = 0_f32
    Stage.open do |ui|
      ui.style.with(control_md: 60) do
        ui.button("Tall")
        inside = ui.last_rect.h
      end
      ui.button("Usual")
      outside = ui.last_rect.h
    end
    inside.should eq(60)
    outside.should be < 60

    CUI::Context.open(100, 100) do |ctx|
      ctx.frame do |ui|
        before = {ui.style.control_md, ui.style.text_body}
        ui.style.with(control_md: 28, text_body: 12) { {ui.style.control_md, ui.style.text_body} }.should eq({28, 12})
        {ui.style.control_md, ui.style.text_body}.should eq(before)
        expect_raises(Exception, "boom") { ui.style.with(control_md: 28) { raise "boom" } }
        expect_raises(ArgumentError) { ui.style.with(control_md: 28, text_body: -1) { } }
        {ui.style.control_md, ui.style.text_body}.should eq(before)
        # What the block sets itself stays.
        ui.style.with(control_md: 28) { ui.style.text_body = 20 }
        {ui.style.control_md, ui.style.text_body}.should eq({before[0], 20})
      end
    end
  end

  it "paints what the block draws in the color" do
    violet = CUI::Color.rgb(0x7747ff)
    stage = Stage.open do |ui|
      ui.style.with(:accent, violet) do
        ui.column(width: 40, height: 40, background: :accent) { }
      end
      ui.column(width: 40, height: 40, background: :accent) { }
    end
    bitmap = stage.ctx.bitmap
    bitmap[20, 20].should eq(violet)
    bitmap[20, 60].should_not eq(violet)
    bitmap[20, 60].should_not eq(bitmap[60, 60])
  end

  # CUI looks up these colors when it paints the frame, after the block.
  it "does not reach the colors of controls and canvases" do
    violet = CUI::Color.rgb(0x7747ff)
    painted = ->(view : CUI::Frame ->) { Stage.open(100, 100, &view).ctx.bitmap.pixels.dup }

    usual = painted.call(->(ui : CUI::Frame) { ui.switch("##on", true); nil })
    scoped = painted.call(->(ui : CUI::Frame) do
      ui.style.with(:control_on, violet) { ui.switch("##on", true) }
      nil
    end)
    scoped.should eq(usual)

    stage = Stage.open(100, 100) do |ui|
      ui.style.with(:accent, violet) do
        color = ui.style[:accent]
        ui.canvas("token", 40, 40) { |canvas, area| canvas.rect(area, :accent) }
        ui.canvas("color", 40, 40) { |canvas, area| canvas.rect(area, color) }
      end
    end
    stage.ctx.bitmap[20, 20].should_not eq(violet)
    stage.ctx.bitmap[20, 60].should eq(violet)
  end

  it "changes a color for a block only" do
    violet = CUI::Color.rgb(0x7747ff)
    CUI::Context.open(100, 100) do |ctx|
      ctx.frame do |ui|
        before = ui.style[:accent]
        ui.style.with(:accent, violet) do |old|
          old.should eq(before)
          ui.style[:accent].should eq(violet)
        end
        ui.style[:accent].should eq(before)
        expect_raises(Exception, "boom") { ui.style.with(:accent, violet) { raise "boom" } }
        expect_raises(ArgumentError) { ui.style.with(:none, violet) { } }
        ui.style[:accent].should eq(before)
      end
    end
  end

  it "keeps a color it was given and drops it with the mode" do
    CUI::Context.open do |ctx|
      ctx.frame { |ui| ui.style[:accent] = CUI::Color.rgb(0x7747ff) }
      ctx.frame(&.theme=(:dark))
      60.times { ctx.frame { } }
      ctx.frame { |ui| ui.style[:accent].should_not eq(CUI::Color.rgb(0x7747ff)) }
    end
  end
end

describe CUI::Frame do
  it "loads fonts" do
    CUI::Context.open do |ctx|
      ctx.frame do |ui|
        expect_raises(CUI::Error) { ui.load_font("missing.ttf") }
        expect_raises(CUI::Error) { ui.load_font(Bytes[1, 2, 3]) }
        font_path = Dir.glob("lib/cui-native/**/*.ttf").first?
        if font_path
          font = ui.load_font(font_path)
          ui.set_font(:display, font)
          ui.add_font_fallback(:body, font)
          ui.load_font(File.read(font_path).to_slice)
        end
        ui.text("Text")
      end
    end
  end
end
