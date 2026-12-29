require "./spec_helper"

describe CUI::Frame do
  it "colors text by token and by value" do
    CUI::Context.open(200, 60) do |ctx|
      draw = ->(color : CUI::Color | CUI::Token?) do
        ctx.frame(&.text("Text", size: 30, color: color))
        ctx.pixels
      end
      plain = draw.call(nil)
      danger = draw.call(CUI::Token::Danger)
      danger.should_not eq(plain)
      token = ctx.frame { |ui| ui.style[:danger] }
      draw.call(token).should eq(danger)
    end
  end

  it "hides transparent text instead of using the default color" do
    CUI::Context.open(200, 60) do |ctx|
      # The second one has the bytes of a theme token.
      [CUI::Color.new(0, 0, 0, 0), CUI::Color.new(17, 0xC5, 0x1D, 0)].each do |color|
        ctx.frame(&.text("Text", size: 30, color: color))
        ctx.pixels.each_slice(4).all? { |pixel| pixel.min > 250 }.should be_true
      end
    end
  end

  it "accepts the text options" do
    Stage.open do |ui|
      ui.text("12", font: :mono, align: :end, wrap: false, tabular: true, selectable: true,
        width: 200, line_height: 1.5, direction: :rtl)
      ui.heading("Title", 2)
      ui.code("code")
      ui.kbd("Ctrl K")
      ui.icon(:zap, size: 20, color: :accent)
      ui.icon("\u{e06c}")
    end
  end

  it "follows a link" do
    rect = CUI::Rect.new
    followed = 0
    stage = Stage.open do |ui|
      ui.link("Docs") { followed += 1 }
      rect = ui.last_rect
    end
    stage.click(rect)
    followed.should eq(1)
  end

  it "measures text" do
    Stage.open do |ui|
      short = ui.measure_text("Hi")
      long = ui.measure_text("Hi there", size: 28, font: :medium)
      short.width.should be > 0
      long.width.should be > short.width
      long.height.should be > short.height
    end
  end
end
