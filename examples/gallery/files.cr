require "./page"
require "./project_tree"
require "./shell"

class Gallery::Files < Gallery::Page
  title "Files", :folder

  @folder = CUI::TextBuffer.new(".", capacity: 1023)
  @chosen = CUI::TextBuffer.new(capacity: 1023)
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
    result = native ui.file_browser("files", @folder, @folder.capacity + 1, height: 380)
    @chosen.value = String.new(result.picked) if result.picked
    ui.row(gap: 8, align: :center, wrap: true) do
      ui.button("Open…", icon: :folder_open) { @open.open }
      ui.button("Save as…", icon: :download) { @save.open }
      ui.muted(@chosen.value) unless @chosen.empty?
    end
    native ui.file_picker("open", @open, @chosen, @chosen.capacity + 1)
    native ui.file_picker("save", @save, @chosen, @chosen.capacity + 1, save: true, name: "untitled.txt")
  end
end
