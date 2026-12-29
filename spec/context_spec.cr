require "./spec_helper"

describe CUI::Context do
  it "renders owned RGBA snapshots with the software backend" do
    CUI::Context.open(160, 80) do |ctx|
      expect_raises(CUI::Error) { ctx.pixels }
      ctx.frame(&.viewport.x.should(eq(160)))
      blank = ctx.pixels
      blank.size.should eq(160 * 80 * 4)
      ctx.frame { |ui| LibCUI.text_ex(ui, "hello", nil) }
      ctx.pixels.should_not eq(blank)
    end
  end

  it "rejects nested frames, early close and stale handles even after exceptions" do
    ctx = CUI::Context.new
    old = nil.as(CUI::Frame?)
    expect_raises(Exception, "unwind") do
      ctx.frame do |ui|
        old = ui
        expect_raises(CUI::Error) { ctx.frame { } }
        expect_raises(CUI::Error) { ctx.close }
        expect_raises(CUI::Error) { ctx.pixels }
        raise "unwind"
      end
    end
    stale = old || fail "No frame captured"
    ctx.frame { expect_raises(CUI::Error) { stale.viewport } }
    ctx.close
    ctx.close
    ctx.closed?.should be_true
    expect_raises(CUI::Error) { ctx.frame { } }
    expect_raises(CUI::Error) { ctx.text_input("x") }
  end

  it "dispatches input and persists the theme between frames" do
    CUI::Context.open do |ctx|
      ctx.mouse_move(10, 15)
      ctx.mouse_button(true)
      ctx.key(:a, true)
      ctx.text_input("ø")
      ctx.frame do |ui|
        LibCUI.mouse_pos(ui).x.should eq(10)
        LibCUI.mouse_down(ui, LibCUI::MouseButton::Left).should be_true
        LibCUI.key_down(ui, LibCUI::Key::A).should be_true
        ui.theme = :dark
        ui.accent = :violet
        expect_raises(ArgumentError) { ui.accent = :count }
      end
      ctx.frame do |ui|
        ui.theme.dark?.should be_true
        ui.accent.violet?.should be_true
      end
    end
  end

  it "rejects invalid dimensions and deltas" do
    expect_raises(ArgumentError) { CUI::Context.new(0, 10) }
    CUI::Context.open do |ctx|
      expect_raises(ArgumentError) { ctx.frame(-1) { } }
      expect_raises(ArgumentError) { ctx.frame(Float64::NAN) { } }
    end
  end

  it "resizes an offscreen context" do
    CUI::Context.open(10, 10) do |ctx|
      ctx.frame { }
      ctx.resize(20, 30)
      expect_raises(CUI::Error) { ctx.pixels }
      ctx.frame { |ui| {ui.viewport.x, ui.viewport.y}.should eq({20, 30}) }
      ctx.pixels.size.should eq(20 * 30 * 4)
      expect_raises(ArgumentError) { ctx.resize(0, 1) }
    end
  end
end
