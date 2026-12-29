require "./spec_helper"

describe CUI::Icon do
  it "encodes the glyph of an icon" do
    CUI::Icon::Check.glyph.bytes.should eq([0xee, 0x81, 0xac])
  end
end
