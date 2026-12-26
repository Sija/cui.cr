require "./spec_helper"

describe "CUI.run" do
  it "validates dimensions before opening a window" do
    expect_raises(ArgumentError) { CUI.run("invalid", width: 0) { } }
  end

  {% if flag?(:window_specs) %}
    it "runs and quits a hidden native window" do
      count = 0
      CUI.run("test", hidden: true) do |ui, app|
        ui.text("hello")
        count += 1
        app.quit
      end
      count.should eq(1)
    end

    it "invalidates the window when the block raises" do
      saved = nil.as(CUI::Window?)
      expect_raises(Exception, "unwind") do
        CUI.run("test", hidden: true) do |ui, app|
          saved = app
          raise "unwind"
        end
      end
      closed = saved || fail "No window captured"
      expect_raises(CUI::Error) { closed.quit }
    end
  {% end %}
end
