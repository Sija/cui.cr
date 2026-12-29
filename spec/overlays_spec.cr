require "./spec_helper"

describe CUI::Disclosure do
  it "opens, closes and toggles" do
    state = CUI::Disclosure.new
    state.open?.should be_false
    state.open
    state.open?.should be_true
    state.toggle
    state.open?.should be_false
    CUI::Disclosure.new(true).tap(&.close).open?.should be_false
  end
end
