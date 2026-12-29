require "./spec_helper"

describe CUI::Frame do
  it "ignores clicks while a button is loading" do
    rect = CUI::Rect.new
    loading = true
    hits = 0
    stage = Stage.open do |ui|
      ui.button("Save", icon: :check, icon_right: :arrow_right, size: :lg, loading: loading,
        selected: true, color: :accent, width: 200, tooltip: "Save", shortcut: "Ctrl S") { hits += 1 }
      rect = ui.last_rect
    end
    rect.w.should eq(200)
    stage.click(rect)
    hits.should eq(0)
    loading = false
    stage.click(rect)
    hits.should eq(1)
  end

  it "activates icon, grouped and copy buttons" do
    rects = {} of String => CUI::Rect
    hits = [] of String
    stage = Stage.open do |ui|
      ui.icon_button(:trash2, "Delete", shortcut: "Del") { hits << "delete" }
      rects["delete"] = ui.last_rect
      ui.button_group do
        ui.button("Bold") { hits << "bold" }
        ui.button("Italic") { hits << "italic" }
        rects["italic"] = ui.last_rect
      end
      ui.copy_button("key", "secret") { hits << "copy" }
      rects["copy"] = ui.last_rect
    end
    rects.each_value { |rect| stage.click(rect) }
    hits.should eq(%w[delete italic copy])
  end

  it "fires a hold button once after its duration" do
    rect = CUI::Rect.new
    hits = 0
    stage = Stage.open do |ui|
      ui.hold_button("Delete", duration: 0.5.seconds, icon: :trash2) { hits += 1 }
      rect = ui.last_rect
    end
    stage.click(rect)
    hits.should eq(0)
    stage.ctx.mouse_button(true)
    stage.draw 90
    hits.should eq(1)
    expect_raises(ArgumentError) do
      stage.ctx.frame(&.hold_button("Bad", duration: 0.seconds))
    end
  end
end
