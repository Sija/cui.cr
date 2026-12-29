require "./spec_helper"

describe CUI::Frame do
  it "splits and toggles buttons" do
    chosen = [] of Int32
    values = [false, true]
    rects = {} of String => CUI::Rect
    stage = Stage.open do |ui|
      ui.split_button("Merge", ["Squash", "Rebase"], icons: [CUI::Icon::Check, nil]).try { |index| chosen << index }
      ui.column(id: "group") do
        values = ui.toggle_group("style", %w[Bold Italic], values, icons: [CUI::Icon::Bold, CUI::Icon::Italic], icon_only: true)
      end
      rects["group"] = ui.rect("group")
    end
    before = values
    stage.draw 1
    values.should be(before)
    stage.press(:tab)
    stage.press(:enter)
    chosen.should eq([0])
    stage.press(:tab)
    stage.press(:enter)
    stage.draw
    2.times { stage.press(:down) }
    stage.press(:enter)
    chosen.should eq([0, 2])
    stage.draw
    group = rects["group"]
    stage.click(group.x + 15, group.y + group.h / 2)
    values.should eq([true, true])
    before.should eq([false, true])
    expect_raises(ArgumentError) { stage.ctx.frame(&.toggle_group("bad", %w[a b], [true])) }
  end

  it "asks before it acts and shows the status" do
    confirmed = started = 0
    visible = [] of Bool
    rects = {} of String => CUI::Rect
    stage = Stage.open do |ui|
      ui.confirm_button("Delete", icon: :trash2) { confirmed += 1 }
      rects["confirm"] = ui.last_rect
      ui.status_button("Save", :idle) { started += 1 }
      rects["status"] = ui.last_rect
      visible = [ui.status_spinner("busy", :busy), ui.status_spinner("idle", :idle)]
    end
    stage.click(rects["confirm"])
    confirmed.should eq(0)
    stage.draw 20
    stage.click(rects["confirm"])
    confirmed.should eq(1)
    stage.click(rects["status"])
    started.should eq(1)
    visible.should eq([true, false])
  end

  it "counts reactions" do
    reactions = [CUI::Reaction.new(:heart, 2), CUI::Reaction.new(:check, 1, true)]
    stage = Stage.open { |ui| reactions = ui.reactions("r", reactions) }
    stage.press(:tab)
    stage.press(:enter)
    reactions[0].count.should eq(3)
    reactions[0].active.should be_true
    reactions[1].count.should eq(1)
  end

  it "opens a speed dial and a user menu" do
    chosen = nil.as(Int32?)
    signed_out = false
    shown = false
    dial = menu = CUI::Rect.new
    stage = Stage.open do |ui|
      shown = false
      ui.box(pad: 200) do
        index = ui.speed_dial("dial", [CUI::SpeedAction.new("Note", :pencil), CUI::SpeedAction.new("Photo", :image)], icon: :plus)
        chosen = index if index
        dial = ui.last_rect
        ui.column(id: "menu") do
          ui.user_menu("Ada Lovelace", detail: "ada@example.com", status: "online", compact: true) do
            shown = true
            ui.menu_item("Sign out") { signed_out = true }
          end
        end
        menu = ui.rect("menu")
      end
    end
    stage.press(:tab)
    stage.press(:enter)
    stage.draw
    stage.press(:tab)
    stage.press(:enter)
    chosen.should_not be_nil
    stage.draw
    stage.click(menu.x + 20, menu.y + 20)
    stage.draw
    shown.should be_true
    stage.press(:down)
    stage.press(:enter)
    signed_out.should be_true
  end

  it "switches the theme" do
    choice = CUI::ThemeChoice::Light
    toggles = 0
    rect = CUI::Rect.new
    stage = Stage.open do |ui|
      choice = ui.theme_switcher(choice, system: true)
      toggles += 1 if ui.theme_toggle
      rect = ui.last_rect
    end
    stage.click(rect)
    toggles.should eq(1)
    stage.draw 2
    choice.should eq(CUI::ThemeChoice::Dark)
    expect_raises(ArgumentError) { stage.ctx.frame(&.theme_switcher(:system)) }
  end

  it "chooses an action with a long swipe" do
    archive = CUI::SwipeAction.new("Archive", :archive)
    delete = CUI::SwipeAction.new("Delete", :trash2, :danger)
    chosen = [] of CUI::SwipeAction
    stage = Stage.open(400, 200) do |ui|
      action = ui.swipe_item("row", left: [archive], right: [delete]) { ui.box(height: 50, width: 400) { ui.text("Mail") } }
      chosen << action if action
    end
    stage.drag({380, 25}, {20, 25})
    stage.draw
    stage.drag({20, 25}, {390, 25})
    stage.draw
    chosen.should eq([delete, archive])
  end
end
