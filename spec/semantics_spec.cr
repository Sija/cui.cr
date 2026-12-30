require "./spec_helper"

describe CUI::SemanticsNode do
  it "tells what is on screen" do
    name = CUI::TextBuffer.new("Ada")
    secret = CUI::TextBuffer.new("hunter2")
    stage = Stage.open do |ui|
      ui.button("Save", disabled: true)
      ui.checkbox("Enabled", true)
      ui.input("name", name, label: "Name", error: "Taken")
      ui.input("secret", secret, label: "Secret", password: true)
    end
    stage.ctx.semantics.should be_empty
    stage.ctx.semantics = true
    stage.draw 2
    button, checkbox, field, password = stage.ctx.semantics

    {button.role, button.name, button.value}.should eq({CUI::Role::Button, "Save", nil})
    button.state.disabled?.should be_true
    {checkbox.role, checkbox.name}.should eq({CUI::Role::Checkbox, "Enabled"})
    checkbox.state.should eq(CUI::SemanticsState::Checked)
    checkbox.bounds.w.should be > 0
    {field.role, field.name, field.value}.should eq({CUI::Role::TextField, "Name", "Ada"})
    field.state.invalid?.should be_true
    {password.name, password.value}.should eq({"Secret", nil})
    password.state.password?.should be_true

    stage.click(field.bounds)
    stage.ctx.semantics[2].state.focused?.should be_true
    stage.ctx.semantics = false
    stage.draw 1
    stage.ctx.semantics.should be_empty
  end

  it "tells what is out of view" do
    stage = Stage.open do |ui|
      ui.scroll(height: 40) { 9.times { |index| ui.checkbox("Box #{index}", false) } }
    end
    stage.ctx.semantics = true
    stage.draw 2
    nodes = stage.ctx.semantics
    nodes.size.should eq(9)
    nodes.first.state.offscreen?.should be_false
    nodes.last.state.offscreen?.should be_true
    nodes.last.bounds.w.should eq(0)
  end

  it "lists only the components of an open dialog" do
    confirm = CUI::Disclosure.new
    stage = Stage.open do |ui|
      ui.button("Behind")
      ui.dialog("Sure?", confirm) { ui.button("Yes") }
    end
    stage.ctx.semantics = true
    stage.draw
    stage.ctx.semantics.map(&.name).should eq(["Behind"])
    confirm.open
    stage.draw
    names = stage.ctx.semantics.map(&.name)
    names.should contain("Yes")
    names.should_not contain("Behind")
  end

  it "has the ids to focus" do
    clicks = 0
    stage = Stage.open { |ui| 2.times { |index| ui.button("Button #{index}") { clicks += index } } }
    stage.ctx.semantics = true
    stage.draw 2
    id = stage.ctx.semantics.last.id
    stage.ctx.frame { |ui| ui.focus(id); 2.times { |index| ui.button("Button #{index}") } }
    stage.draw 2
    stage.ctx.semantics.map(&.state.focused?).should eq([false, true])
    stage.press(:enter)
    clicks.should eq(1)
  end

  it "gives a frame the components of the previous one" do
    counts = [] of Int32
    CUI::Context.open do |ctx|
      3.times do
        ctx.frame do |ui|
          ui.semantics = true
          counts << ui.semantics.size
          ui.button("Save")
        end
      end
    end
    counts.should eq([0, 0, 1])
  end
end
