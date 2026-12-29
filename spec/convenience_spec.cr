require "./spec_helper"

describe CUI do
  it "names the keys of a shortcut as the platform does" do
    label = CUI.shortcut_label(:k, primary: true)
    all = CUI.shortcut_label(:left_bracket, ctrl: true, shift: true, alt: true, super_key: true)
    {% if flag?(:darwin) %}
      label.should eq "Cmd K"
      all.should eq "Ctrl Opt Shift Cmd ["
    {% else %}
      label.should eq "Ctrl K"
      all.should eq "Ctrl Win Alt Shift ["
    {% end %}
    CUI.shortcut_label(:escape).should eq "Esc"
    CUI::Context.open do |ctx|
      combo = LibCUI::KeyCombo.new(mods: 15, key: CUI::Key::LeftBracket)
      ctx.frame { |ui| String.new(LibCUI.shortcut_label(ui, combo)).should eq all }
    end
  end
end

describe CUI::Frame do
  it "distinguishes pressed keys, held keys and exact shortcuts" do
    CUI::Context.open do |ctx|
      ctx.key(:s, true, LibCUI::Mod::Ctrl.value | LibCUI::Mod::Shift.value)
      ctx.frame do |ui|
        ui.key_pressed?(:s).should be_true
        ui.key_down?(:s).should be_true
        ui.shortcut?(:s, ctrl: true, shift: true).should be_true
        ui.shortcut?(:s, ctrl: true).should be_false
        ui.shortcut?(:s, alt: true, super_key: true).should be_false
      end
      ctx.frame do |ui|
        ui.key_pressed?(:s).should be_false
        ui.key_down?(:s).should be_true
      end
      ctx.key(:s, false)
      ctx.frame(&.key_down?(:s)).should be_false
    end
  end

  it "runs the button action once on activation and retains the Boolean result" do
    CUI::Context.open do |ctx|
      hits = 0
      disabled = false
      draw = -> {
        ctx.frame do |ui|
          clicked = ui.button("Save", variant: :primary, disabled: disabled) { hits += 1 }
          ui.tooltip("Save changes")
          {clicked, ui.last_rect, ui.last_hovered?}
        end
      }
      draw.call[0].should be_false
      rect = draw.call[1]
      ctx.mouse_move(rect.x + rect.w / 2, rect.y + rect.h / 2)
      draw.call[2].should be_true
      ctx.mouse_button(true)
      draw.call
      ctx.mouse_button(false)
      draw.call[0].should be_true
      disabled = true
      ctx.mouse_button(true)
      draw.call
      ctx.mouse_button(false)
      draw.call[0].should be_false
      hits.should eq(1)
    end
  end

  it "renders text styles and inserts a fixed gap" do
    CUI::Context.open do |ctx|
      draw = ->(gap : Float64) {
        ctx.frame do |ui|
          ui.column do
            ui.label("Name")
            ui.secondary("Optional")
            ui.muted("Hint")
            ui.gap(gap)
            ui.button("Next")
            ui.last_rect.y
          end
        end
      }
      draw.call(0.0)
      start = draw.call(16.0)
      draw.call(16.0).should eq(start + 16)
      expect_raises(ArgumentError) { draw.call(-1.0) }
      expect_raises(ArgumentError) { draw.call(Float64::NAN) }
    end
  end
end

describe CUI::TextBuffer do
  it "clears and reuses the same UTF-8 buffer" do
    buffer = CUI::TextBuffer.new("ø", capacity: 2)
    buffer.empty?.should be_false
    buffer.clear
    buffer.empty?.should be_true
    buffer.value.should eq("")
    buffer.value = "ab"
    buffer.value.should eq("ab")
  end
end
