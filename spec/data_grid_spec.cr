require "./spec_helper"

private COLUMNS = [CUI::GridColumn.new("Name", 200, sortable: true), CUI::GridColumn.new("Size", 100, align: :end)]

describe CUI::Frame do
  it "draws the visible rows of a grid" do
    rows = [] of Int32
    selected = Array.new(1000, false)
    sort = CUI::TableSort.new
    result = nil.as(CUI::GridResult?)
    name = CUI::TextBuffer.new("Ada")
    stage = Stage.open(400, 300) do |ui|
      rows.clear
      current = ui.data_grid("grid", COLUMNS, 1000, selected: selected, sort: sort, height: 300) do |row|
        GC.collect if row == 0
        rows << row
        ui.grid_cell { row == 0 ? ui.grid_edit(name) : ui.text("Row #{row}") }
        ui.grid_cell(row)
      end
      result = current if current.clicked || result.nil?
    end
    rows.first.should eq(0)
    rows.size.should be < 50
    stage.click(200, 100)
    selected.count(true).should eq(1)
    result.should_not(be_nil).clicked.should eq(selected.index(true))
    stage.click(100, 20)
    sort.column.should eq(0)
    ctx = stage.ctx
    expect_raises(ArgumentError) { ctx.frame(&.data_grid("bad", COLUMNS, 2, selected: [true]) { }) }
    expect_raises(ArgumentError) { ctx.frame(&.data_grid("bad", [] of CUI::GridColumn, 2) { }) }
  end

  it "scrolls to the cursor" do
    rows = [] of Int32
    cursor = 0.as(Int32?)
    stage = Stage.open(400, 300) do |ui|
      rows.clear
      cursor = ui.data_grid("grid", COLUMNS, 1000, cursor: cursor, height: 300) { |row| rows << row }.cursor
    end
    cursor = 500
    stage.draw
    cursor.should eq(500)
    rows.should contain(500)
  end

  it "folds a tree inside a table" do
    open = false
    stage = Stage.open do |ui|
      ui.table("tree", [CUI::Column.new("Name")]) do
        ui.table_row { ui.table_cell { open = ui.tree_cell("src", open, icon: :folder) } }
        ui.table_row { ui.table_cell { ui.tree_cell("main.c", depth: 1).should be_false } } if open
      end
    end
    stage.click(22, 60)
    open.should be_true
  end

  it "filters by chosen options" do
    filters = CUI::Filters.new([CUI::FilterField.new("Team", %w[Design Docs], :users)])
    filters.match?("Team", "Docs").should be_true
    filters["Team"] = ["Design"]
    filters["Team"].should eq(["Design"])
    filters.match?("Team", "Docs").should be_false
    filters.match?("Team", "Unknown").should be_false
    changes = 0
    stage = Stage.open { |ui| changes += 1 if ui.filter_bar("filters", filters) }
    changes.should eq(0)
    stage.press(:tab)
    stage.type("ada")
    filters.search.value.should eq("ada")
    changes.should eq(1)
    filters.clear
    filters["Team"].should be_empty
    filters.search.empty?.should be_true
    expect_raises(KeyError) { filters["Role"] }
    expect_raises(ArgumentError) { filters["Team"] = ["Sales"] }
  end
end

describe CUI::Tree do
  it "links, sorts and moves nodes" do
    tree = CUI::Tree.new
    src = tree.add("src", folder: true, open: true)
    beta = tree.add("b", src)
    alpha = tree.add("a", src)
    readme = tree.add("README")
    tree.children.should eq([src, readme])
    tree.children(src).should eq([beta, alpha])
    tree.sort { |a, b| tree.name(a) <=> tree.name(b) }
    tree.children.should eq([readme, src])
    tree.children(src).should eq([alpha, beta])
    tree.move([alpha], readme, :inside)
    tree.parent(alpha).should eq(readme)
    tree.folder?(readme).should be_true
    tree.move([src], alpha, :before)
    tree.children(readme).should eq([src, alpha])
    tree.parent(readme).should be_nil
    tree.select(beta)
    tree.selected.should eq([beta])
    expect_raises(IndexError) { tree.move([99], src, :after) }
    expect_raises(IndexError) { tree.add("x", 99) }
    tree.clear
    tree.children.should be_empty
  end

  it "shows, opens and drags nodes" do
    tree = CUI::Tree.new
    src = tree.add("src", folder: true, open: true)
    tree.add("a", src)
    lazy = tree.add("lazy", folder: true)
    drawn = [] of Int32
    loads = [] of Int32
    drops = [] of CUI::TreeDrop
    asked = 0
    cursor = nil.as(Int32?)
    centers = {} of Int32 => Float32
    can_drop = ->(_target : Int32, _place : CUI::TreePlace) { asked += 1; true }
    stage = Stage.open(400, 300) do |ui|
      drawn.clear
      events = ui.tree_table("files", COLUMNS, tree, cursor: cursor, guides: true, draggable: true,
        can_drop: can_drop, height: 300) do |node|
        drawn << node
        ui.tree_name(tree.name(node), icon: :file)
        ui.grid_cell { ui.text(ui.tree_depth.to_s, wrap: false); centers[node] = ui.last_rect.y }
      end
      cursor = events.cursor
      loads.concat(events.load)
      if drop = events.drop
        drops << drop
        tree.move(drop)
      end
      ui.tree_menu("files") { |node| ui.menu_item(tree.name(node)) }
    end
    drawn.should eq([src, 1, lazy])
    stage.click(100, 130)
    cursor.should eq(lazy)
    stage.press(:right)
    loads.should eq([lazy])
    tree.loaded(lazy)
    stage.drag({100, 90}, {100, 126})
    stage.draw
    drops.size.should eq(1)
    asked.should be > 0
    tree.parent(1).should_not eq(src)
  end

  it "draws an empty tree" do
    Stage.open { |ui| ui.tree_table("files", COLUMNS, CUI::Tree.new, height: 200) { fail "no rows" } }.draw 2
  end

  it "raises what can_drop raised after the table" do
    tree = CUI::Tree.new
    3.times { |index| tree.add("Node #{index}") }
    can_drop = ->(_target : Int32, _place : CUI::TreePlace) { raise "boom" if tree.size == 3; true }
    stage = Stage.open(400, 300) do |ui|
      ui.tree_table("files", COLUMNS, tree, draggable: true, can_drop: can_drop, height: 300) do |node|
        ui.tree_name(tree.name(node))
        ui.grid_cell("")
      end
    end
    expect_raises(Exception, "boom") { stage.drag({100, 60}, {100, 120}) }
  end

  it "marks no folder when nothing moves" do
    tree = CUI::Tree.new
    top = tree.add("top")
    child = tree.add("child", top)
    tree.move([child], child, :inside)
    tree.move([top], child, :inside)
    tree.move([] of Int32, child, :inside)
    tree.folder?(child).should be_false
    tree.children(top).should eq([child])
  end

  it "rejects unknown nodes" do
    tree = CUI::Tree.new
    tree.add("top")
    {-1, 1}.each do |node|
      expect_raises(IndexError) { tree.name(node) }
      expect_raises(IndexError) { tree.rename(node, "x") }
      expect_raises(IndexError) { tree.parent(node) }
      expect_raises(IndexError) { tree.children(node) }
      expect_raises(IndexError) { tree.folder?(node) }
      expect_raises(IndexError) { tree.open?(node) }
      expect_raises(IndexError) { tree.selected?(node) }
    end
  end

  it "cannot grow or clear while it is drawn" do
    tree = CUI::Tree.new
    tree.add("top")
    ctx = CUI::Context.new(400, 300)
    expect_raises(CUI::Error, "drawn") { ctx.frame(&.tree_table("files", COLUMNS, tree, height: 200) { tree.add("x") }) }
    expect_raises(CUI::Error, "drawn") { ctx.frame(&.tree_table("files", COLUMNS, tree, height: 200) { tree.clear }) }
    tree.size.should eq(1)
    tree.add("after").should eq(1)
  end

  it "appends to children after a sort and a move" do
    tree = CUI::Tree.new
    top = tree.add("top")
    b = tree.add("b", top)
    a = tree.add("a", top)
    tree.sort { |x, y| tree.name(x) <=> tree.name(y) }
    c = tree.add("c", top)
    tree.children(top).should eq([a, b, c])
    tree.move([c], a, :before)
    d = tree.add("d", top)
    tree.children(top).should eq([c, a, b, d])
    tree.move([d], top, :after)
    last = tree.add("last")
    tree.children.should eq([top, d, last])
    tree.clear
    tree.children(nil).should be_empty
    tree.add("new").should eq(0)
    tree.children.should eq([0])
  end

  it "needs a row height" do
    columns = [CUI::GridColumn.new("Name")]
    expect_raises(ArgumentError) { CUI::Context.new.frame(&.data_grid("grid", columns, 1, row_height: 0) { }) }
    expect_raises(ArgumentError) { CUI::Context.new.frame(&.tree_table("tree", columns, CUI::Tree.new, row_height: 0) { }) }
  end
end
