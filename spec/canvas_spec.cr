require "./spec_helper"

describe CUI::Canvas do
  it "paints and reacts to the pointer" do
    clicks = 0
    stage = Stage.open(100, 100) do |ui|
      result = ui.canvas("box", 50, 50, focusable: true) do |canvas, area|
        GC.collect
        canvas.rect(area, CUI::Color.rgb(0xff0000))
      end
      clicks += 1 if result.clicked
    end
    stage.ctx.bitmap[25, 25].should eq(CUI::Color.rgb(0xff0000))
    stage.click(25, 25)
    stage.press(:enter)
    clicks.should eq(2)
  end

  it "draws every shape" do
    CUI::Context.open(100, 100) do |ctx|
      image = nil
      painted = false
      ctx.frame do |ui|
        image = ui.create_image(CUI::Bitmap.new(2, 2))
        ui.canvas("all", CUI.grow, CUI.grow) do |canvas, area|
          canvas.shadow(area, :foreground)
          canvas.gradient(area, :accent, canvas[:background], radius: 4)
          canvas.border({1, 1, 20, 20}, :border)
          canvas.line({0, 0}, {10, 10}, :accent)
          canvas.polyline([{0, 0}, {5, 5}, {0, 5}], :accent, closed: true)
          canvas.polygon([{0, 0}, {5, 5}, {0, 5}], :accent)
          canvas.arc({9, 9}, 5, 0, 1, :accent)
          canvas.text("Hi", CUI::Vec2.new(x: 1, y: 1))
          canvas.icon(:check, area)
          image.try { |picture| canvas.image(picture, area) }
          canvas.clip({0, 0, 1, 1}) { canvas.rect(area, :danger) }
          canvas.disabled?.should be_false
          painted = true
        end
      end
      painted.should be_true
    end
  end

  it "raises what a painter raised once the frame has ended" do
    CUI::Context.open do |ctx|
      expect_raises(Exception, "boom") do
        ctx.frame(&.canvas("bad", 10, 10) { raise "boom" })
      end
      ctx.frame(&.text("Fine"))
    end
  end

  it "takes the wheel and pinches over a region" do
    scrolled = [] of Float32
    pinched = [] of Float32
    stage = Stage.open(100, 100) do |ui|
      region = ui.id("region")
      ui.canvas("plot", 80, 80) do |canvas, area|
        canvas.scroll_region(region, area)
        canvas.pinch_region(region, area)
      end
      ui.take_scroll(region).try { |delta| scrolled << delta.y }
      ui.take_pinch(region).try { |scale| pinched << scale }
    end
    stage.ctx.mouse_move(40, 40)
    stage.draw 2
    stage.ctx.scroll(2)
    stage.ctx.pinch(1.5)
    stage.draw 2
    scrolled.sum.should eq(2)
    pinched.should eq([1.5_f32])
  end

  it "animates a value" do
    target = 0
    values = [] of Float32
    stage = Stage.open do |ui|
      values << ui.animate("a", target)
      ui.animate("b", target, duration: 0.2.seconds, bounce: 0.3)
    end
    target = 100
    stage.draw 2
    values.last.should be_close(50, 49.9)
    stage.draw 120
    values.last.should be_close(100, 0.5)
  end

  it "does not raise the error of a painter in a later frame" do
    ctx = CUI::Context.new(100, 100)
    expect_raises(Exception, "body") do
      ctx.frame do |ui|
        ui.canvas("dot", 20, 20) { raise "painter" }
        raise "body"
      end
    end
    ctx.frame(&.text("fine"))
    expect_raises(Exception, "painter") { ctx.frame { |ui| ui.canvas("dot", 20, 20) { raise "painter" }; nil } }
    # Leaving the block early still ends the frame.
    expect_raises(Exception, "painter") { ctx.frame { |ui| ui.canvas("dot", 20, 20) { raise "painter" }; break } }
    ctx.frame(&.text("next"))
    ctx.frame(&.text("fine"))
  end

  it "starts without the state of a context that was at the same address" do
    ctx = CUI::Context.new(100, 100)
    handle = ctx.frame(&.to_unsafe)
    stale = CUI::FrameState[handle]
    stale.fail(Exception.new("old"))
    CUI::FrameState.open(handle)
    CUI::FrameState[handle].finish
    CUI::FrameState.close(handle)
    expect_raises(CUI::Error) { CUI::FrameState[handle] }
  end
end
