require "./spec_helper"

describe CUI::Frame do
  it "opens a menu from the menu bar" do
    shown = false
    chosen = 0
    stage = Stage.open do |ui|
      shown = false
      ui.menu_bar("menus") do
        ui.menu_bar_menu("File", mnemonic: 'f') do
          shown = true
          ui.menu_item("Open") { chosen += 1 }
        end
        ui.menu_bar_menu("Edit", disabled: true) { }
      end
    end
    shown.should be_false
    stage.click(20, 15)
    stage.draw
    shown.should be_true
    stage.press(:down)
    stage.press(:enter)
    chosen.should eq(1)
    expect_raises(ArgumentError) { stage.ctx.frame(&.menu_bar("m") { |ui| ui.menu_bar_menu("x", mnemonic: 'é') { } }) }
  end

  it "runs the items of a toolbar" do
    rects = {} of String => CUI::Rect
    hits = 0
    bold = false
    fruit = Fruit::Apple
    zoom = 0
    stage = Stage.open do |ui|
      ui.toolbar("tools", style: :grouped) do
        ui.toolbar_group do
          ui.toolbar_button(:undo2, "Undo") { hits += 1 }
          rects["undo"] = ui.last_rect
          bold = ui.toolbar_toggle(:bold, bold, "Bold")
          rects["bold"] = ui.last_rect
          fruit = ui.toolbar_radio("fruit", fruit, icons: %i[a b c].map { CUI::Icon::Check })
        end
        ui.toolbar_separator
        zoom = ui.toolbar_cycle("zoom", %w[1x 2x], zoom, tooltip: "Zoom")
        rects["zoom"] = ui.last_rect
        ui.toolbar_primary(:sparkles, "Generate") { hits += 10 }
        rects["primary"] = ui.last_rect
      end
    end
    %w[undo bold zoom primary].each { |name| stage.click(rects[name]) }
    hits.should eq(11)
    bold.should be_true
    zoom.should eq(1)
    fruit.should eq(Fruit::Apple)
    expect_raises(ArgumentError, "tooltip") { stage.ctx.frame(&.toolbar_button(:undo2)) }
  end

  it "keeps the names of toolbar items that overflow" do
    Stage.open(120, 200) do |ui|
      ui.toolbar("tools") do
        8.times { |index| ui.toolbar_button(:check, "Item #{index}") }
        ui.toolbar_radio("fruit", Fruit::Apple, icons: Array.new(3) { CUI::Icon::Check })
        GC.collect
      end
    end.draw
  end

  it "shows status and title bars" do
    hits = 0
    rect = CUI::Rect.new
    stage = Stage.open do |ui|
      ui.title_bar("title", title: "Notes", icon: :check) { ui.spacer }
      ui.status_bar("status") do
        ui.status_bar_text("Saved", icon: :check, tone: :success)
        ui.status_bar_progress(0.4, label: "Indexing")
        ui.status_bar_progress(nil)
        ui.status_bar_spacer
        ui.status_bar_item("Ln 1") { hits += 1 }
        rect = ui.last_rect
      end
    end
    stage.click(rect)
    hits.should eq(1)
  end

  it "selects and closes document tabs" do
    names = %w[one two three]
    selected = 0
    stage = Stage.open do |ui|
      tabs = names.map { |name| CUI::DocTab.new(name, dirty: name == "two") }
      selected = ui.doc_tabs("tabs", tabs, selected).apply(names)
    end
    stage.press(:tab)
    stage.press(:right)
    selected.should eq(1)
    stage.press(:delete)
    names.should eq(%w[one three])
    selected.should eq(1)
  end

  it "applies moves and closes to a list" do
    list = %w[a b c]
    CUI::DocTabsResult.new(2, nil, {0, 2}).apply(list).should eq(2)
    list.should eq(%w[b c a])
    CUI::DocTabsResult.new(2, 0, nil).apply(list).should eq(1)
    CUI::DocTabsResult.new(1, 1, nil).apply(list).should eq(0)
    CUI::DocTabsResult.new(0, 0, nil).apply(list).should eq(0)
    list.should be_empty
  end

  it "docks panels and restores their layout" do
    state = CUI::Disclosure.new(true)
    drawn = [] of String
    layout = nil
    load = nil.as(String?)
    stage = Stage.open do |ui|
      drawn.clear
      load.try { |text| ui.restore_dock_layout("main", text).should be_true }
      load = nil
      ui.dockspace("main", layout: "dock1 h0.25([Files],[Editor])") do
        ui.dock_panel("Files", state) { drawn << "Files" }
        ui.dock_panel("Editor") { drawn << "Editor" }
      end
      layout = ui.dock_layout("main")
      ui.dock_layout("other").should be_nil
      ui.restore_dock_layout("main", "nonsense").should be_false
    end
    stage.draw
    drawn.should eq(%w[Files Editor])
    saved = layout.should_not be_nil
    saved.should start_with("dock1 h0.25")
    state.close
    stage.draw
    drawn.should eq(%w[Editor])
    load = saved
    stage.draw
    state.open?.should be_true
  end

  it "edits properties in an inspector" do
    visible, opacity, count = false, 40.0, 3
    name = CUI::TextBuffer.new("Layer")
    position = StaticArray[1_f32, 2_f32, 3_f32]
    color = CUI::Color.rgb(0x7747ff)
    fruit = Fruit::Pear
    open = false
    stage = Stage.open do |ui|
      ui.inspector("layer") do
        ui.inspector_group("Layer") do
          visible = ui.prop("Visible", visible, checkbox: true)
          opacity = ui.prop("Opacity", opacity, 0..100, suffix: "%", format: "%.0f")
          count = ui.prop("Count", count, 0..10)
          position = ui.prop("Position", position)
          color = ui.prop("Color", color)
          fruit = ui.prop_select("Fruit", fruit)
          ui.prop("Name", name, placeholder: "Name")
        end
        open = ui.inspector_group("More", open) { ui.prop("Hidden", 1.5_f32) }
      end
    end
    {opacity, count, color, fruit, name.value}.should eq({40.0, 3, CUI::Color.rgb(0x7747ff), Fruit::Pear, "Layer"})
    position.should eq(StaticArray[1_f32, 2_f32, 3_f32])
    stage.press(:tab)
    stage.press(:space)
    visible.should be_true
    expect_raises(ArgumentError) { stage.ctx.frame(&.prop("Bad", 1.0, 0..1, format: "%s")) }
  end

  it "rejects a progress out of range in a status bar" do
    ctx = CUI::Context.new
    {-0.1, 5, Float64::NAN}.each do |value|
      expect_raises(ArgumentError) { ctx.frame(&.status_bar("status", &.status_bar_progress(value))) }
    end
  end

  it "keeps a whole number within the range of its type" do
    count = Int32::MAX
    seen = [] of Int32
    stage = Stage.open(400, 200) do |ui|
      ui.inspector("numbers") { count = ui.prop("Count", count, 0..Int32::MAX) }
      seen << count
    end
    count.should eq(Int32::MAX)
    count = Int32::MAX - 1000
    seen.clear
    stage.drag({200, 15}, {5000, 15})
    seen.min.should be >= Int32::MAX - 1000
    seen.max.should be > Int32::MAX - 1000
  end

  it "rejects bounds that no whole number of its type can reach" do
    stage = Stage.open(400, 200) { }
    [3_000_000_000..4_000_000_000, -5_000_000_000..-3_000_000_000].each do |bounds|
      expect_raises(ArgumentError) { stage.ctx.frame(&.inspector("numbers", &.prop("Count", 1, bounds))) }
    end
  end
end
