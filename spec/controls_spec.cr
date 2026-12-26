require "./spec_helper"

describe CUI::TextBuffer do
  it "counts capacity in bytes and rejects invalid replacements atomically" do
    buf = CUI::TextBuffer.new("ø", capacity: 2)
    expect_raises(ArgumentError) { buf.value = "abc" }
    expect_raises(ArgumentError) { buf.value = "\0" }
    expect_raises(ArgumentError) { CUI::TextBuffer.new(capacity: -1) }
    buf.value.should eq("ø")
    buf.value = "x"
    buf.value.should eq("x")
  end

  it "edits UTF-8 through a focused native control" do
    buf = CUI::TextBuffer.new
    CUI::Context.open do |ctx|
      2.times { ctx.frame(&.input("name", buf, autofocus: true)) }
      ctx.text_input("Málaga")
      result = ctx.frame(&.input("name", buf, autofocus: true))
      result.changed?.should be_true
      buf.value.should eq("Málaga")
    end
  end
end

describe "form controls" do
  it "updates the selected tab after a click and preserves it on the next frame" do
    CUI::Context.open(320, 100) do |ctx|
      index = 0
      draw = -> {
        ctx.frame do |ui|
          index = ui.tabs("pages", ["One", "Two"], index, variant: :pill, full_width: true)
        end
      }
      2.times { draw.call }
      index.should eq(0)
      ctx.mouse_move(240, 16)
      draw.call
      ctx.mouse_button(true)
      draw.call
      ctx.mouse_button(false)
      draw.call.should eq(1)
      draw.call.should eq(1)
    end
  end

  it "validates tab indexes before calling CUI" do
    CUI::Context.open do |ctx|
      ctx.frame do |ui|
        ui.tabs("pages", ["One"]).should eq(0)
        expect_raises(ArgumentError) { ui.tabs("empty", [] of String) }
        expect_raises(ArgumentError) { ui.tabs("bad", ["One"], 1) }
      end
    end
  end

  it "returns current values and rejects invalid ranges and indexes" do
    CUI::Context.open do |ctx|
      ctx.frame do |ui|
        ui.checkbox("Enabled", true).should be_true
        ui.switch("Dark", false).should be_false
        ui.radio("One", 2, 1).should eq(2)
        ui.slider("Volume", 3, 0..10).should eq(3)
        ui.select("Fruit", ["Apple", "Pear"], 1).should eq(1)
        ui.progress(0.5)
        ui.input("notes", CUI::TextBuffer.new, multiline: true).changed?.should be_false
        expect_raises(ArgumentError) { ui.select("bad", ["a"], -1) }
        expect_raises(ArgumentError) { ui.slider("bad", 0, 1..0) }
        expect_raises(ArgumentError) { ui.slider("bad", 0, 0...10) }
        expect_raises(ArgumentError) { ui.progress(2) }
      end
    end
  end
end
