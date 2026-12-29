require "./spec_helper"

describe CUI::Frame do
  it "activates list and tree items" do
    rects = {} of String => CUI::Rect
    hits = [] of String
    open = false
    state = CUI::Disclosure.new(true)
    stage = Stage.open do |ui|
      ui.list_item("Ada", subtitle: "Engineer", trailing: "Now", avatar: "Ada", selected: true) { hits << "list" }
      rects["list"] = ui.last_rect
      open = ui.tree("src", open, icon: :folder) do
        ui.tree_item("cui.cr", icon: :file, selected: true) { hits << "leaf" }
        rects["leaf"] = ui.last_rect
      end
      rects["branch"] = ui.last_rect unless open
      ui.tree("spec", state) { state.close }
    end
    state.open?.should be_false
    stage.click(rects["list"])
    stage.click(rects["branch"])
    open.should be_true
    stage.draw
    stage.click(rects["leaf"])
    hits.should eq(%w[list leaf])
  end

  it "folds accordion sections" do
    open = false
    state = CUI::Disclosure.new(true)
    rect = CUI::Rect.new
    stage = Stage.open do |ui|
      ui.column(id: "area", width: 300) do
        open = ui.accordion("Shipping", open) { ui.text("Two days") }
      end
      rect = ui.rect("area") unless open
      ui.accordion("Returns", state) { state.close }
    end
    state.open?.should be_false
    stage.click(rect)
    open.should be_true
  end

  it "sorts and selects table rows" do
    sort = CUI::TableSort.new
    sort.column.should be_nil
    columns = [CUI::Column.new("Name", width: 200, sortable: true),
               CUI::Column.new("Total", width: 200, align: :end, sortable: true, descending_first: true)]
    selected = nil.as(Int32?)
    stage = Stage.open(400, 300) do |ui|
      ui.table("orders", columns, sort: sort, height: 200, striped: true, compact: true, selectable: true) do
        GC.collect
        3.times do |index|
          clicked = ui.table_row(selected: selected == index) do
            ui.table_cell("Row #{index}")
            ui.table_cell { ui.text(index.to_s) }
          end
          selected = index if clicked
        end
        ui.table_reveal_row(2)
      end
    end
    stage.click(300, 15)
    sort.column.should eq(1)
    sort.descending?.should be_true
    stage.click(100, 15)
    sort.column.should eq(0)
    sort.descending?.should be_false
    stage.click(100, 100)
    selected.should_not be_nil
    CUI::TableSort.new(2, descending: true).column.should eq(2)
    expect_raises(ArgumentError) { stage.ctx.frame(&.table("bad", [] of CUI::Column) { }) }
  end

  it "clears the sorting on the third click" do
    columns = [CUI::Column.new("Name", width: 200, sortable: true),
               CUI::Column.new("Total", width: 200, sortable: true, descending_first: true)]
    sort = CUI::TableSort.new
    stage = Stage.open(400, 300) { |ui| ui.table("orders", columns, sort: sort) { } }
    clicks = ->(x : Int32) do
      Array.new(4) do
        stage.click(x, 15)
        {sort.column, sort.descending?}
      end
    end
    clicks.call(100).should eq([{0, false}, {0, true}, {nil, false}, {0, false}])
    clicks.call(300).should eq([{1, true}, {1, false}, {nil, false}, {1, true}])
    sort.clear
    {sort.column, sort.descending?}.should eq({nil, false})

    sort = CUI::TableSort.new(clearable: false)
    sort.clearable?.should be_false
    clicks.call(100).should eq([{0, false}, {0, true}, {0, false}, {0, true}])
  end

  it "folds the rows of a table group" do
    open = true
    rows = 0
    stage = Stage.open(400, 300) do |ui|
      rows = 0
      ui.table("groups", [CUI::Column.new("Name")], plain: true) do
        open = ui.table_group_row(open) { ui.table_cell("Group") }
        if open
          ui.table_row { ui.table_cell(1) }
          rows += 1
        end
        ui.table_group_row(true, disabled: true) { ui.table_cell("Fixed") }.should be_true
      end
    end
    rows.should eq(1)
    stage.click(100, 60)
    open.should be_false
    rows.should eq(0)
  end

  it "moves dragged rows" do
    order = [10, 20, 30]
    drops = 0
    drawn = [] of Int32
    centers = {} of Int32 => {Float32, Float32}
    stage = Stage.open(300, 300) do |ui|
      drawn.clear
      changed = ui.reorderable("tasks", order) do |item|
        drawn << item
        ui.scope(item) do
          ui.row(id: "row", height: 40, width: 200) { ui.text(item.to_s) }
          rect = ui.rect("row")
          centers[item] = {rect.x + rect.w / 2, rect.y + rect.h / 2}
        end
      end
      drops += 1 if changed
    end
    # Rows are dragged by the grip at their start.
    x, y = 12, centers[10][1]
    stage.drag({x, y}, {x, centers[30][1] + 15})
    stage.draw
    order.should eq([20, 30, 10])
    drawn.should eq(order)
    drops.should eq(1)
  end

  it "lets a reorderable block change the array" do
    CUI::Context.open do |ctx|
      order = [1, 2, 3]
      ctx.frame { |ui| ui.reorderable("rows", order) { order.clear } }
      order.should be_empty
      expect_raises(Exception, "boom") do
        ctx.frame { |ui| ui.reorderable("rows", [1, 2]) { raise "boom" } }
      end
      ctx.frame(&.text("Fine"))
    end
  end
end
