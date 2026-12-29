require "./spec_helper"

private class ScopedCounter < CUI::View
  getter count = 0

  def render(ui : CUI::Frame)
    ui.build do
      column(pad: 12) do
        heading("Count: #{@count}")
        row(gap: 6) do
          button("Add", variant: :primary) { @count += 1 }
          last_rect
        end
      end
    end
  end
end

describe "CUI::Frame#build" do
  it "keeps view state and returns the nested block result" do
    view = ScopedCounter.new
    CUI::Context.open(320, 180) do |ctx|
      draw = -> { ctx.frame(&.render(view)) }
      draw.call
      rect = draw.call
      rect.x.should eq(12)
      ctx.mouse_move(rect.x + rect.w / 2, rect.y + rect.h / 2)
      draw.call
      ctx.mouse_button(true)
      draw.call
      ctx.mouse_button(false)
      draw.call
      view.count.should eq(1)
    end
  end

  it "restores the explicit frame after exceptions and rejects expired frames" do
    CUI::Context.open do |ctx|
      saved = ctx.frame do |ui|
        expect_raises(Exception, "unwind") do
          ui.build { disabled { raise "unwind" } }
        end
        ui.disabled?.should be_false
        ui
      end
      expect_raises(CUI::Error) { saved.build { fail "expired block ran" } }
    end
  end

  it "yields the frame for methods named like keywords" do
    CUI::Context.open do |ctx|
      ctx.frame do |ui|
        ui.build { |frame| frame.select("fruit", %w[Apple Pear], 1) }.should eq(1)
      end
    end
  end
end
