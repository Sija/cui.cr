require "./spec_helper"

describe CUI::Frame do
  it "draws card contents without a click and visits only expanded branches" do
    children = [] of String
    CUI::Context.open do |ctx|
      ctx.frame do |ui|
        clicked = ui.card(hoverable: true, gap: 8) do
          ui.tree("Closed", false) { fail "collapsed branch yielded" }.should be_false
          ui.tree("Open", true) do |branch|
            children << "child"
            branch.text("child")
          end.should be_true
        end
        clicked.should be_false
      end
    end
    children.should eq(["child"])
  end

  it "restores the parent layout after a nested block raises" do
    CUI::Context.open do |ctx|
      2.times do
        ctx.frame do |ui|
          ui.button("Before")
          left = ui.last_rect.x
          expect_raises(Exception, "unwind") do
            ui.card(pad: 30) { ui.tree("Parent", true) { raise "unwind" } }
          end
          ui.button("After")
          ui.last_rect.x.should eq(left)
        end
      end
    end
  end
end
