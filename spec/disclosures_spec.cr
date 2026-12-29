require "./spec_helper"

describe CUI::Frame do
  it "shows a card under a resting pointer" do
    shown = false
    rect = CUI::Rect.new
    stage = Stage.open do |ui|
      shown = false
      ui.button("Ada")
      rect = ui.last_rect
      ui.hover_card("ada", width: 200) { shown = true }
    end
    stage.ctx.mouse_move(rect.x + 5, rect.y + 5)
    stage.draw 5
    shown.should be_false
    stage.draw
    shown.should be_true
  end

  it "confirms in a popover" do
    confirmed = 0
    stage = Stage.open do |ui|
      ui.button("Delete") { ui.open_popover("delete") }
      ui.confirm_popover("delete", title: "Delete?", danger: true) { confirmed += 1 }
    end
    stage.press(:tab)
    stage.press(:enter)
    stage.draw
    confirmed.should eq(0)
    stage.press(:enter)
    confirmed.should eq(1)
  end

  it "expands text and cards" do
    toggles = 0
    open = false
    state = CUI::Disclosure.new(true)
    stage = Stage.open(300, 600) do |ui|
      toggles += 1 if ui.expandable_text("about", "word " * 200, lines: 2)
      open = ui.expandable_card("Details", open, badge: "New", icon: :info) { ui.text("Body") }
      ui.expandable_card("More", state) { state.close }
    end
    state.open?.should be_false
    stage.press(:tab)
    stage.press(:enter)
    toggles.should eq(1)
    stage.press(:tab)
    stage.press(:enter)
    open.should be_true
  end

  it "follows the sections of a scroll area" do
    active = nil
    stage = Stage.open(400, 200) do |ui|
      ui.row do
        ui.scroll(id: "page", width: 200, height: 200) do
          %w[one two].each do |name|
            ui.toc_anchor(name)
            ui.box(height: 400) { ui.text(name) }
          end
        end
        active = ui.toc("page", [CUI::TocItem.new("One", "one"), CUI::TocItem.new("Two", "two", 1)])
      end
    end
    active.should eq(0)
    stage.ctx.mouse_move(50, 100)
    stage.ctx.scroll(-50)
    stage.draw
    active.should eq(1)
  end

  it "dismisses a banner" do
    state = CUI::Disclosure.new(true)
    hits = 0
    stage = Stage.open do |ui|
      ui.banner("Version 2 is out", state, tone: :accent, action: "Read more") { hits += 1 }
      ui.banner("Always here")
      ui.countdown("sale", 49.hours, days: false, compact: true)
    end
    stage.press(:tab)
    stage.press(:enter)
    hits.should eq(1)
    stage.press(:tab)
    stage.press(:enter)
    state.open?.should be_false
  end

  it "checks off steps" do
    steps = [CUI::ChecklistStep.new("Invite", action: "Invite people"), CUI::ChecklistStep.new("Pay")]
    actions = [] of Int32
    stage = Stage.open do |ui|
      result = ui.checklist("start", steps, title: "Start")
      steps = result.steps
      result.action.try { |index| actions << index }
    end
    3.times do
      stage.press(:tab)
      stage.press(:enter)
    end
    (actions.includes?(0) || steps.any?(&.done)).should be_true
    steps.map(&.title).should eq(%w[Invite Pay])
  end

  it "reveals what a veil covers" do
    revealed = false
    drawn = 0
    stage = Stage.open do |ui|
      revealed = ui.veil("key", revealed, label: "Secret", toggle: true) do
        drawn += 1
        ui.box(width: 200, height: 100) { ui.text("s3cret") }
      end
    end
    drawn.should be > 0
    stage.click(100, 50)
    revealed.should be_true
    stage.draw
    stage.click(100, 50)
    revealed.should be_false
  end

  it "guides through a tour" do
    step = 0.as(Int32?)
    stage = Stage.open do |ui|
      ui.button("Export")
      steps = [CUI::TourStep.new("Export", "Saves a copy.", ui.last_id), CUI::TourStep.new("Done")]
      step = ui.tour("intro", steps, step)
    end
    stage.draw
    step.should eq(0)
    stage.press(:right)
    stage.draw
    step.should eq(1)
    stage.press(:enter)
    step.should be_nil
    expect_raises(ArgumentError) { stage.ctx.frame(&.tour("bad", [] of CUI::TourStep, 0)) }
  end
end
