require "./spec_helper"

describe CUI::Frame do
  it "reports the pointer, drops and time" do
    CUI::Context.open do |ctx|
      ctx.mouse_move(30, 40)
      ctx.mouse_button(true, :right)
      ctx.drop_files([Path["/tmp/a.txt"], "/tmp/b.txt"], 30, 40)
      ctx.frame(0.25) do |ui|
        {ui.mouse_position.x, ui.mouse_position.y}.should eq({30, 40})
        ui.mouse_down?(:right).should be_true
        ui.mouse_clicked?(:right).should be_true
        ui.mouse_clicked?.should be_false
        ui.dropped_files.should eq([Path["/tmp/a.txt"], Path["/tmp/b.txt"]])
        ui.file_drag_active?.should be_false
        ui.delta_time.should eq(0.25.seconds)
        ui.frame_count.should eq(1)
        ui.wants_mouse?.should be_false
        ui.window_focused?
        ui.request_redraw
        ui.redraw_in(1.second)
        ui.clipboard = "copied"
        ui.clipboard
        expect_raises(ArgumentError) { ui.redraw_in(-1.seconds) }
      end
      ctx.mouse_leave
      ctx.frame do |ui|
        ui.dropped_files.should be_empty
        ui.time.should be > 0.seconds
      end
    end
  end

  it "acts on press inside a block" do
    hits = 0
    rect = CUI::Rect.new
    stage = Stage.open do |ui|
      ui.click_on_press do
        ui.button("Play") { hits += 1 }
        rect = ui.last_rect
      end
    end
    stage.ctx.mouse_move(rect.x + 5, rect.y + 5)
    stage.draw 1
    stage.ctx.mouse_button(true)
    stage.draw 1
    hits.should eq(1)
  end

  it "moves the keyboard focus" do
    buffer = CUI::TextBuffer.new
    action = :none
    stage = Stage.open do |ui|
      case action
      when :focus then ui.focus("name")
      when :blur  then ui.blur
      end
      action = :none
      ui.input("name", buffer)
    end
    stage.type("a")
    buffer.empty?.should be_true
    action = :focus
    stage.draw 2
    stage.type("b")
    buffer.value.should eq("b")
    stage.ctx.frame(&.wants_keyboard?.should be_true)
    stage.draw 1
    action = :blur
    stage.draw 2
    stage.type("c")
    buffer.value.should eq("b")
  end

  it "names a shortcut" do
    shortcut = CUI::Shortcut.new(:p, ctrl: true, shift: true)
    shortcut.modifiers.should eq(CUI.modifiers(ctrl: true, shift: true))
    shortcut.to_s.should eq(CUI.shortcut_label(:p, ctrl: true, shift: true))
    CUI::Shortcut.new(:p).modifiers.should eq(CUI::Modifiers::None)
  end

  it "keeps tab inside the active scope" do
    first, second = CUI::TextBuffer.new, CUI::TextBuffer.new
    stage = Stage.open do |ui|
      ui.focus_scope("back", false) { ui.input("first", first) }
      ui.focus_scope("front", true) { ui.input("second", second) }
      ui.cursor = :move
    end
    stage.press(:tab)
    stage.type("a")
    stage.press(:tab)
    stage.type("b")
    first.value.should eq("")
    second.value.should_not eq("")
  end
end
