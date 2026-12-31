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

describe CUI::Frame do
  it "chooses a menu item" do
    menu = CUI::Rect.new
    hits = shown = 0
    stage = Stage.open do |ui|
      shown = 0
      ui.menu("Options", icon: :settings, placement: :bottom_end, width: 200) do
        shown += 1
        ui.menu_label("Project")
        ui.menu_item("Rename", icon: :pencil, shortcut: "F2", checked: true) { fail "wrong item" }
        ui.menu_separator
        ui.menu_item("Delete", danger: true) { hits += 1 }
      end
      menu = ui.last_rect if shown == 0
    end
    shown.should eq(0)
    stage.click(menu)
    stage.draw
    shown.should eq(1)
    2.times { stage.press(:down) }
    stage.press(:enter)
    hits.should eq(1)
    stage.draw
    shown.should eq(0)
  end

  it "opens a context menu on a right click" do
    card = CUI::Rect.new
    shown = false
    stage = Stage.open do |ui|
      shown = false
      ui.card(id: "card", hoverable: true) { ui.text("File") }
      card = ui.last_rect
      ui.context_menu("file") do
        shown = true
        ui.menu_item("Copy")
      end
    end
    stage.click(card)
    stage.draw
    shown.should be_false
    stage.click(card, :right)
    stage.draw
    shown.should be_true
  end

  it "opens and closes a popover from code" do
    shown = closing = false
    stage = Stage.open do |ui|
      shown = false
      ui.open_popover("filters") if ui.frame_count == 3
      ui.button("Filters") { ui.toggle_popover("filters") }
      ui.tooltip("Filter the list")
      ui.popover("filters", width: 200, pad: 0, gap: 4) do
        shown = true
        ui.close_popover("filters") if closing
      end
      ui.popover_open?("filters").should be_false if closing
    end
    shown.should be_false
    stage.draw
    shown.should be_true
    closing = true
    stage.draw
    shown.should be_false
  end

  it "closes a dialog from its own block and with Escape" do
    state = CUI::Disclosure.new(true)
    close = CUI::Rect.new
    runs = 0
    stage = Stage.open do |ui|
      ui.dialog("Delete?", state, description: "Forever", width: 300, draggable: true, resizable: true) do
        runs += 1
        ui.dialog_footer do
          ui.button("Cancel") { state.close }
          close = ui.last_rect
        end
      end
    end
    stage.draw
    runs.should be > 0
    stage.click(close)
    state.open?.should be_false
    stage.draw
    runs = 0
    stage.draw
    runs.should eq(0)
    state.open
    stage.draw
    stage.press(:escape)
    state.open?.should be_false
  end

  it "keeps a dialog that is not dismissible open" do
    state = CUI::Disclosure.new(true)
    stage = Stage.open do |ui|
      ui.dialog("Working", state, dismissible: false, close_button: false) { ui.text("Wait") }
    end
    stage.draw
    stage.press(:escape)
    stage.click(5, 5)
    state.open?.should be_true
  end

  it "slides in a sheet" do
    state = CUI::Disclosure.new(true)
    rect = CUI::Rect.new
    stage = Stage.open do |ui|
      ui.sheet("Details", state, side: :left, size: 250, description: "More") do
        ui.box(id: "body", width: CUI.grow, height: 20) { }
        rect = ui.rect("body")
      end
    end
    stage.draw
    rect.w.should be_close(250, 60)
    rect.x.should be < 60
    stage.press(:escape)
    state.open?.should be_false
  end

  it "runs the command found in the palette" do
    state = CUI::Disclosure.new
    commands = [CUI::Command.new("Open file", :folder, group: "File", shortcut: "Ctrl O"),
                CUI::Command.new("Toggle theme", group: "View")]
    chosen = [] of String
    query = ""
    stage = Stage.open do |ui|
      state.open if ui.shortcut?(:k, primary: true)
      query = ui.command_palette_query
      if command = ui.command_palette(state, commands)
        chosen << command.title
      end
    end
    primary = {{ flag?(:darwin) }} ? LibCUI::Mod::Super : LibCUI::Mod::Ctrl
    stage.press(:k, primary.value)
    state.open?.should be_true
    stage.draw
    stage.type("theme")
    stage.draw 2
    query.should eq("theme")
    stage.press(:enter)
    chosen.should eq(["Toggle theme"])
    state.open?.should be_false
  end

  it "closes overlays when their block raises" do
    CUI::Context.open do |ctx|
      state = CUI::Disclosure.new(true)
      expect_raises(Exception, "boom") do
        ctx.frame do |ui|
          ui.dialog("Title", state) { ui.dialog_footer { raise "boom" } }
        end
      end
      expect_raises(Exception, "boom") do
        ctx.frame { |ui| ui.sheet("Title", state) { raise "boom" } }
      end
      ctx.frame(&.text("Fine"))
    end
  end
end

# What `CUI::Frame` says is open: a menu, a dialog, and anything at all.
private def open_in(stage) : {Bool, Bool, Bool}
  opened = {false, false, false}
  stage.ctx.frame do |ui|
    opened = {ui.menu_open?, ui.dialog_open?, ui.overlay_open?}
  end
  stage.draw 1
  opened
end

describe CUI::Frame do
  it "knows which overlays are open" do
    dialog, sheet, picker, palette = Array.new(4) { CUI::Disclosure.new }
    menu = CUI::Rect.new
    stage = Stage.open do |ui|
      ui.menu("More") { ui.menu_item("One") }
      menu = ui.last_rect if ui.frame_count < 3
      ui.dialog("Question", dialog) { }
      ui.sheet("Details", sheet) { }
      ui.file_picker("file", picker)
      ui.command_palette(palette, [] of CUI::Command)
    end
    open_in(stage).should eq({false, false, false})
    stage.click(menu)
    open_in(stage).should eq({true, false, true})
    stage.press(:escape)
    stage.draw
    open_in(stage).should eq({false, false, false})
    [dialog, sheet, picker].each do |state|
      state.open
      open_in(stage).should eq({false, true, true})
      # Code can close it at any time.
      state.close
      open_in(stage).should eq({false, false, false})
      stage.draw
    end
    palette.open
    open_in(stage).should eq({false, false, true})
  end

  {% for name, call in {
                         select:            %(ui.select("pick", %w[a b], 0)),
                         multi_select:      %(ui.multi_select("pick", %w[a b], [] of Int32)),
                         date_picker:       %(ui.date_picker("pick", nil)),
                         date_range_picker: %(ui.date_range_picker("pick", nil)),
                         time_picker:       %(ui.time_picker("pick", 9.hours)),
                         color_picker:      %(ui.color_picker("pick", CUI::Color.rgb(0x7747ff))),
                         model_picker:      %(ui.model_picker("pick", [CUI::AssistantModel.new("A")], 0)),
                         confirm_popover:   %(ui.button("Delete") { ui.open_popover("pick") }; ui.confirm_popover("pick")),
                       } %}
    it "knows when the popup of `{{ name.id }}` is open" do
      area = CUI::Rect.new
      stage = Stage.open do |ui|
        ui.column { ui.box(id: "area") { {{ call.id }} } }
        area = ui.rect("area")
      end
      open_in(stage).should eq({false, false, false})
      stage.click(area.x + 20, area.y + 16)
      stage.draw 5
      open_in(stage).should eq({true, false, true})
    end
  {% end %}

  it "knows when the lists of a split button and an inspector are open" do
    stage = Stage.open { |ui| ui.split_button("Merge", %w[Squash Rebase]) }
    2.times { stage.press(:tab) }
    open_in(stage).should eq({false, false, false})
    stage.press(:enter)
    open_in(stage).should eq({true, false, true})

    stage = Stage.open { |ui| ui.inspector("inspector") { ui.prop_select("Fruit", %w[a b]) } }
    stage.press(:tab)
    open_in(stage).should eq({false, false, false})
    stage.press(:enter)
    open_in(stage).should eq({true, false, true})
  end

  it "closes the popup of a picker that went away" do
    area = CUI::Rect.new
    shown = true
    pressed = 0
    stage = Stage.open do |ui|
      ui.column(gap: 200) do
        ui.box(id: "area") { ui.select("one", %w[a b], 0) } if shown
        area = ui.rect("area") if shown
        ui.select("two", %w[a b], 0)
      end
      pressed += 1 if ui.shortcut?(:delete) && !ui.menu_open?
    end
    stage.click(area.x + 20, area.y + 16)
    stage.draw 5
    stage.press(:delete)
    pressed.should eq(0)
    shown = false
    stage.draw 1
    stage.press(:delete)
    pressed.should eq(1)
  end
end
