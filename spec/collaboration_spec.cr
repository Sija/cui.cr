require "./spec_helper"

describe CUI::Frame do
  it "formats text" do
    format, more = CUI::TextFormat.new, false
    stage = Stage.open(700, 200) do |ui|
      result = ui.format_bar("format", format, styles: [CUI::TextStyle.new("Body", 16)], colors: [CUI::Tone::Info])
      format = result.format
      more ||= result.more
      result.delete.should be_false
    end
    stage.draw
    stage.click(88, 22)
    format.bold.should be_true
    stage.click(516, 22)
    more.should be_true
  end

  it "shows other people" do
    images = [] of CUI::Image
    stage = Stage.open(600, 300) do |ui|
      images << ui.create_image(CUI::Bitmap.new(4, 4)) if images.empty?
      users = [CUI::LiveUser.new("Ada", 40, 40, "Hi", :info), CUI::LiveUser.new("Bo", speaking: true, avatar: images[0])]
      ui.column(id: "shared", width: 300, height: 100) { ui.text("Shared") }
      ui.live_cursors("cursors", users, view: CUI::NodeView.new)
      ui.selection_ring(:accent, name: "Ada")
      ui.presence_pill("here", users)
      GC.collect
    end
    stage.draw
  end

  it "zooms a canvas" do
    view = CUI::NodeView.new
    toggles = [CUI::CanvasToggle.new("Grid", CUI::Icon::Mail)]
    fit = false
    stage = Stage.open(600, 400) do |ui|
      ui.node_editor("graph", view, height: 400) { }
      result = ui.canvas_controls("zoom", view, toggles: toggles, steps: [0.5, 1, 2], content: CUI::Rect.new(x: 0, y: 0, w: 100, h: 100))
      toggles = result.toggles
      fit ||= result.fit
    end
    stage.draw
    zooms = [] of Float32
    (20..390).step(12) do |y|
      stage.click(575, y)
      stage.draw
      zooms << view.zoom
    end
    zooms.uniq.size.should be > 1
    fit.should be_true
    toggles[0].on.should be_true
  end

  it "opens a result" do
    opened = 0
    ctx = CUI::Context.new(400, 500)
    image = ctx.frame(&.create_image(CUI::Bitmap.new(8, 10)))
    stage = Stage.new(ctx) do |ui|
      ui.result_card("render", image, "Render", caption: "4K", badge: "Done", badge_tone: :success) { opened += 1 }
    end
    stage.draw
    stage.click(100, 100)
    opened.should eq(1)
  end

  it "acts on a selection" do
    count, picked = 3, nil
    stage = Stage.open(600, 300) do |ui|
      ui.column(id: "list", width: 600, height: 150) { ui.text("List") }
      result = ui.selection_bar("bulk", count, [CUI::SelectionAction.new("Move", CUI::Icon::Mail), CUI::SelectionAction.new("Delete", tone: :danger)],
        anchor: ui.id("list"))
      picked ||= result.action
      count = 0 if result.cleared
    end
    stage.draw
    (100..290).step(10) { |y| stage.click(328, y) unless picked }
    picked.should_not be_nil
    stage.press(:escape)
    count.should eq(0)
  end
end
