require "./spec_helper"

private class Counter < CUI::View
  getter count = 0

  def render(ui : CUI::Frame)
    @count += 1 if ui.button("Add", variant: :primary)
  end
end

describe CUI::Frame do
  it "routes a native click to the right instance of a reusable view" do
    first = Counter.new
    second = Counter.new
    CUI::Context.open do |ctx|
      draw = -> {
        ctx.frame do |ui|
          ui.row(gap: 8, pad: 10) do
            ui.render(first, key: 1)
            ui.render(second, key: 2)
            ui.last_rect
          end
        end
      }
      draw.call
      rect = draw.call
      rect.w.should be > 0
      ctx.mouse_move(rect.x + rect.w / 2, rect.y + rect.h / 2)
      draw.call
      ctx.mouse_button(true)
      draw.call
      ctx.mouse_button(false)
      draw.call
      first.count.should eq(0)
      second.count.should eq(1)
    end
  end

  it "lays out text, separators and a view without an explicit key" do
    CUI.percent(50).value.should eq(50)
    expect_raises(ArgumentError) { CUI.percent(101) }
    CUI::Context.open do |ctx|
      ctx.frame do |ui|
        ui.box(width: CUI.percent(50)) do
          ui.heading("Cart")
          ui.separator
          ui.text("Subtotal", size: 14, align: :center)
          ui.spacer
          ui.render(Counter.new)
        end
      end
      ctx.pixels.any? { |byte| byte > 0 }.should be_true
    end
  end

  it "unwinds native scopes on exceptions" do
    CUI::Context.open do |ctx|
      ctx.frame do |ui|
        expect_raises(Exception, "stop") do
          ui.column(width: CUI.grow, height: CUI.px(100)) do
            ui.scroll do
              ui.scope("form") do
                ui.disabled do
                  ui.disabled?.should be_true
                  raise "stop"
                end
              end
            end
          end
        end
        ui.disabled?.should be_false
        ui.button("OK").should be_false
      end
    end
  end
end
