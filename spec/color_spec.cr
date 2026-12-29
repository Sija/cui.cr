require "./spec_helper"

describe CUI::Color do
  it "converts between numbers and text" do
    CUI::Color.rgb(0x7747ff).to_s.should eq("#7747ff")
    CUI::Color.parse("#f0a").should eq(CUI::Color.rgb(0xff00aa))
    CUI::Color.parse("01020304").should eq(CUI::Color.new(1, 2, 3, 4))
    CUI::Color.new(1, 2, 3, 4).to_s.should eq("#01020304")
    CUI::Color.parse?("#12").should be_nil
    CUI::Color.parse?("#-12345").should be_nil
    CUI::Color.parse?("ééé").should be_nil
    expect_raises(ArgumentError) { CUI::Color.parse("red") }
    expect_raises(ArgumentError) { CUI::Color.rgb(0x1000000) }
  end

  it "mixes and fades colors" do
    black, white = CUI::Color.rgb(0), CUI::Color.rgb(0xffffff)
    black.mix(white, 0).should eq(black)
    black.mix(white, 1).should eq(white)
    gray = black.mix(white, 0.5)
    gray.r.should eq(gray.g)
    gray.r.should be_close(99, 2)
    white.fade(0.5).a.should eq(128)
    CUI::Color.oklch(1, 0, 0).should eq(white)
  end
end
