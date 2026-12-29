require "./spec_helper"

describe CUI::Frame do
  it "edits a graph" do
    view = CUI::NodeView.new
    positions = [CUI::Vec2.new(x: 40, y: 40), CUI::Vec2.new(x: 340, y: 40)]
    links, selected = [] of {Int32, Int32}, false
    deleted = [] of Int32
    stage = Stage.open(700, 400) do |ui|
      changes = ui.node_editor("graph", view, height: 400, minimap: false) do
        2.times do |index|
          next if deleted.includes?(index)
          state = ui.node(index, "Node", positions[index], icon: CUI::Icon::Mail) do
            index.zero? ? ui.node_output(10, "Out", type: 1) : ui.node_input(20, "In", type: 1)
            ui.node_content { ui.text("Inside") }
          end
          positions[index] = state.position
          selected = state.selected if index.zero?
        end
        links.each_with_index { |link, index| ui.node_link(index, *link) }
        GC.collect
      end
      links.concat(changes.linked)
      changes.unlinked.each { |index| links.delete_at(index) }
      deleted.concat(changes.deleted)
    end
    stage.draw
    stage.drag({80, 52}, {100, 92})
    positions[0].y.should be_close(80, 5)
    selected.should be_true
    # Pulls a line from the output, wherever its row is, to the input.
    from = (90..150).step(4).find do |y|
      (50..100).step(4).any? do |target|
        stage.drag({positions[0].x + 184, y}, {340, target})
        !links.empty?
      end
    end
    from.should_not be_nil
    links.should eq([{10, 20}])
    stage.click(positions[0].x + 40, positions[0].y + 12)
    stage.press(:delete)
    deleted.should eq([0])
  end

  it "keeps a view" do
    view = CUI::NodeView.new(10, 20)
    view.move_to(5, 6, 2)
    {view.x, view.y, view.zoom}.should eq({5, 6, 2})
    expect_raises(ArgumentError) { view.move_to(0, 0, 0) }
  end

  it "edits a board" do
    view = CUI::NodeView.new
    areas = {1 => CUI::Rect.new(x: 40, y: 40, w: 160, h: 80), 2 => CUI::Rect.new(x: 340, y: 40, w: 160, h: 80)}
    changes = [] of CUI::BoardChanges
    label = CUI::TextBuffer.new("joins")
    nested = target = nil
    stage = Stage.open(700, 400) do |ui|
      ui.board("map", view, height: 400, grid: false) do |change|
        changes << change
        change.deleted.each { |id| areas.delete(id) }
        areas.each do |id, area|
          areas[id] = ui.board_item(id, area, tone: :info) do
            ui.text("Idea")
            ui.board("inner", view) { nested = true }
          end
        end
        ui.board_link(1, 1, 2, label: label, end_cap: :arrow)
        ui.board_link(2, 1, 2, label: "Static", path: :elbow, dash: :dotted) if areas.size == 2
      end
      ui.board_menu("map") do |id|
        target = id
        ui.menu_item("Remove")
      end
    end
    stage.draw
    nested.should be_nil
    stage.drag({100, 100}, {120, 130})
    areas[1].x.should be_close(60, 5)
    stage.click(600, 350)
    stage.click(600, 350)
    changes.flat_map(&.activated).map(&.item).should eq([nil])
    stage.click(420, 100, :right)
    stage.draw
    target.should_not be_nil
    target.try(&.item).should eq(2)
    stage.press(:escape)
    stage.draw
    stage.click(420, 100)
    stage.press(:delete)
    areas.keys.should eq([1])
  end
end
