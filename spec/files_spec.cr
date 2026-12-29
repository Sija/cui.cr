require "./spec_helper"

private def with_folder(&)
  folder = Path[File.tempname("cui")]
  Dir.mkdir(folder)
  begin
    File.write(folder / "a.txt", "a")
    File.write(folder / "b.png", "b")
    yield folder
  ensure
    File.delete?(folder / "a.txt")
    File.delete?(folder / "b.png")
    Dir.delete(folder)
  end
end

describe CUI::Frame do
  it "clicks and types a path" do
    clicked = [] of Int32
    submitted = [] of String
    editing = false
    stage = Stage.open do |ui|
      result = ui.path_bar("path", %w[home ada notes], icon: :folder, menus: true)
      result.clicked.try { |index| clicked << index }
      result.submitted.try { |path| submitted << path }
      editing = result.editing
      ui.path_bar_menu("path") { |segment| ui.menu_item("Child of #{segment}") }
    end
    stage.press(:tab)
    stage.press(:enter)
    clicked.should eq([0])
    stage.click(700, 18)
    stage.draw 1
    editing.should be_true
    stage.type("/etc")
    stage.press(:enter)
    submitted.size.should eq(1)
    submitted.first.should end_with("/etc")
  end

  it "browses a folder" do
    with_folder do |folder|
      path = CUI::TextBuffer.new(folder.to_s, capacity: 4096)
      picked = [] of Path
      error = true
      stage = Stage.open do |ui|
        result = ui.file_browser("files", path, extensions: %w[png], places: [folder], height: 400)
        result.picked.try { |file| picked << file }
        error = result.error
      end
      stage.draw
      error.should be_false
      missing = CUI::TextBuffer.new((folder / "missing").to_s)
      Stage.open { |ui| error = ui.file_browser("files", missing).error }
      error.should be_true
    end
  end

  it "asks where to save" do
    with_folder do |folder|
      state = CUI::Disclosure.new(true)
      chosen = nil.as(Path?)
      stage = Stage.open do |ui|
        path = ui.file_picker("save", state, save: true, start: folder, name: "new.txt")
        chosen = path if path
      end
      stage.draw
      stage.click(730, 501)
      stage.draw 5
      chosen.try(&.basename).should eq("new.txt")
      state.open?.should be_false
    end
  end
end
