require "./page"
require "./project_tree"
require "./shell"

class Gallery::Files < Gallery::Page
  title "Files", :folder

  @folder = CUI::TextBuffer.new(".", capacity: 1023)
  @chosen : Path?
  @open = CUI::Disclosure.new
  @save = CUI::Disclosure.new
  @project = ProjectTree.new
  @shell = Shell.new

  def render(ui : CUI::Frame)
    browser(ui)
    section(ui, "Tree table", "Drag rows to move them: before, after or into a folder. Esc cancels; Shift and #{PRIMARY_NAME} select " \
                              "several. Right-click a row, or press Shift+F10, for its menu.")
    ui.render(@project)
    section(ui, "Terminal", "Colors, \\r progress, history on Up and Down, Ctrl+C, Ctrl+L, drag to select.")
    @shell.folder = @folder.value
    ui.render(@shell)
  end

  private def browser(ui)
    section(ui, "File browser", "Double-click to open; type to jump; Backspace goes up.", components: ["File browser", "File picker"])
    result = ui.file_browser("files", @folder, height: 380)
    @chosen = result.picked || @chosen
    ui.row(gap: 8, align: :center, wrap: true) do
      ui.button("Open…", icon: :folder_open) { @open.open }
      ui.button("Save as…", icon: :download) { @save.open }
      @chosen.try { |path| ui.muted(path.to_s) }
    end
    @chosen = ui.file_picker("open", @open) || @chosen
    @chosen = ui.file_picker("save", @save, save: true, name: "untitled.txt") || @chosen
  end
end
