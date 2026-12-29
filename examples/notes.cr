# Notes: a small but complete app. Split view, search, create, edit, pin and
# delete notes, with keyboard shortcuts and a command palette. On a phone the
# list and the editor take turns.
require "../src/cui"

class Notes < CUI::View
  enum Tag
    Personal
    Work
    Ideas

    def tone : CUI::Tone
      case self
      in .personal? then CUI::Tone::Neutral
      in .work?     then CUI::Tone::Info
      in .ideas?    then CUI::Tone::Violet
      end
    end
  end

  class Note
    getter title : CUI::TextBuffer
    getter body : CUI::TextBuffer
    property tag : Tag
    property? pinned = false

    def initialize(title : String, body : String, @tag)
      @title = CUI::TextBuffer.new(title, capacity: 95)
      @body = CUI::TextBuffer.new(body, capacity: 2047)
    end

    def name : String
      title.empty? ? "Untitled" : title.value
    end

    def matches?(query : String) : Bool
      "#{title} #{body}".downcase.includes?(query.downcase)
    end

    def toggle_pin : Nil
      @pinned = !@pinned
    end

    # The lines of the note joined with a dot, without their list markers.
    def preview : String
      return "No content" if body.empty?
      body.value.each_line.map(&.lstrip("-* ")).reject(&.empty?).join("  ·  ")
    end

    # A word has a letter or digit in it, so list dashes do not count.
    def word_count : Int32
      body.value.split.count(&.each_char.any?(&.alphanumeric?))
    end
  end

  NEW    = CUI::Command.new("New note", :square_pen, "Notes", CUI.shortcut_label(:n, primary: true))
  PIN    = CUI::Command.new("Pin or unpin note", :bookmark, "Notes")
  DELETE = CUI::Command.new("Delete note", :trash2, "Notes", "Del")
  DARK   = CUI::Command.new("Toggle dark mode", :moon, "View")

  @notes = [
    Note.new("Launch checklist", <<-TEXT, :work),
      Ship the 1.0 release.

      - Final pass on docs
      - Record the demo video
      - Write the announcement post
      - Celebrate
      TEXT
    Note.new("Reading list", <<-TEXT, :personal),
      The Design of Everyday Things
      A Pattern Language
      The Art of Computer Programming
      TEXT
    Note.new("App ideas", "A calm habit tracker with springy check marks. A tiny music player that lives in the menu bar.", :ideas),
    Note.new("Meeting notes", "Discussed the roadmap for Q1. Focus on accessibility, keyboard support and docs.", :work),
  ]
  @selected : Note?
  @query = CUI::TextBuffer.new(capacity: 63)
  @filter : Tag?
  @list_share = 0.32_f32
  @palette = CUI::Disclosure.new
  @confirm = CUI::Disclosure.new
  @one_pane = false # On a phone: the list or the open note.
  @editing = false

  property! window : CUI::Window

  def initialize
    @selected = @notes.first
    @notes.first.pinned = true
  end

  def render(ui : CUI::Frame)
    add_note if ui.shortcut?(:n, primary: true)
    @palette.open if ui.shortcut?(:k, primary: true)
    @confirm.open if !ui.wants_keyboard? && ui.key_pressed?(:delete) && !@notes.empty?
    @one_pane = ui.viewport.x < 640

    ui.box(width: CUI.grow, height: CUI.grow, background: :background) do
      if !@one_pane
        @list_share = ui.split("split", @list_share, min_first: 240, min_second: 360) do
          list_pane(ui)
          ui.split_next
          editor_pane(ui)
        end
      elsif @editing && @selected
        editor_pane(ui)
      else
        list_pane(ui)
      end
    end
    confirm_dialog(ui)
    run(ui, ui.command_palette(@palette, [NEW, PIN, DELETE, DARK]))
  end

  private def run(ui, command)
    case command
    when NEW    then add_note
    when PIN    then @selected.try(&.toggle_pin)
    when DELETE then @confirm.open
    when DARK   then ui.theme = ui.theme.dark? ? CUI::ThemeMode::Light : CUI::ThemeMode::Dark
    end
  end

  private def add_note(title = "Untitled", body = "", tag = Tag::Personal)
    @notes << (@selected = Note.new(title, body, tag))
    @editing = true
  end

  private def delete_selected
    return unless note = @selected
    index = @notes.index!(note)
    @notes.delete_at(index)
    @selected = @notes[index]? || @notes.last?
  end

  private def list_pane(ui)
    ui.column(width: CUI.grow, height: CUI.grow, background: :surface_muted, pad: 12, gap: 10) do
      ui.row(gap: 8, pad_x: 4, pad_top: 4) do
        ui.text("Notes", font: :medium, size: 16, width: CUI.grow, wrap: false)
        ui.icon_button(:square_pen, "New note", shortcut: CUI.shortcut_label(:n, primary: true)) { add_note(tag: @filter || Tag::Personal) }
      end
      ui.search("q", @query, placeholder: "Search notes", size: :sm)
      @filter = ui.segmented("filter", [nil, Tag::Personal, Tag::Work, Tag::Ideas], @filter,
        size: :sm, full_width: true) { |tag| tag ? tag.to_s : "All" }
      ui.scroll(id: "list", gap: 2, fade_edges: true) do
        query = @query.value
        shown = @notes.select { |note| (@filter.nil? || note.tag == @filter) && note.matches?(query) }
        shown.partition(&.pinned?).each(&.each { |note| ui.scope(@notes.index!(note)) { list_row(ui, note) } })
        if shown.empty?
          ui.empty_state("No notes found", icon: :search, description: "Try another search or create a note.")
        end
      end
    end
  end

  private def list_row(ui, note)
    ui.list_item(note.name, subtitle: note.preview, selected: note == @selected,
      icon: note.pinned? ? CUI::Icon::Bookmark : CUI::Icon::FileText) do
      @selected = note
      @editing = true
    end
    ui.context_menu("note-menu") do
      ui.menu_item(note.pinned? ? "Unpin" : "Pin to top", icon: :bookmark) { note.toggle_pin }
      ui.menu_item("Duplicate", icon: :copy) { add_note(note.title.value, note.body.value, note.tag) }
      ui.menu_separator
      ui.menu_item("Delete", icon: :trash2, danger: true) do
        @selected = note
        @confirm.open
      end
    end
  end

  private def editor_pane(ui)
    ui.column(width: CUI.grow, height: CUI.grow, pad_x: @one_pane ? 16 : 40, pad_y: @one_pane ? 16 : 28, gap: 16) do
      if note = @selected
        note_actions(ui, note)
        ui.scope(@notes.index!(note)) do
          ui.input("title", note.title, placeholder: "Title", size: :lg)
          ui.textarea("body", note.body, placeholder: "Start writing", fill: true)
          ui.text("#{note.word_count} words  ·  #{note.body.value.size} characters")
        end
      else
        ui.spacer
        ui.empty_state("Nothing selected", icon: :notebook_pen,
          description: "Pick a note on the left or start a new one.", action: "New note") { add_note }
        ui.spacer
      end
    end
  end

  private def note_actions(ui, note)
    ui.row(gap: 8) do
      ui.icon_button(:chevron_left, "All notes") { @editing = false } if @one_pane
      ui.badge(note.tag.to_s, tone: note.tag.tone)
      ui.text(note.pinned? ? "Pinned" : "", size: 12, color: :text_muted, wrap: false, width: CUI.grow)
      ui.icon_button(:bookmark, note.pinned? ? "Unpin" : "Pin", selected: note.pinned?,
        color: note.pinned? ? CUI::Token::Accent : nil) { note.toggle_pin }
      ui.menu("Note actions", icon_only: true, icon: :ellipsis, placement: :bottom_end) do
        Tag.each do |tag|
          ui.menu_item(tag.to_s, icon: :tag, checked: tag == note.tag) { note.tag = tag }
        end
        ui.menu_separator
        ui.menu_item("Export as text", icon: :download) { export(ui, note) }
        ui.menu_separator
        ui.menu_item("Delete note", icon: :trash2, danger: true, shortcut: "Del") { @confirm.open }
      end
    end
  end

  private def export(ui, note)
    name = note.title.empty? ? "note" : note.title.value
    path = window.save_file("Export note", name: "#{name}.txt", extensions: %w[txt], filter_name: "Text")
    return unless path
    File.write(path, "#{note.title}\n\n#{note.body}\n")
    ui.toast("Note exported", description: path.to_s, tone: :success)
  rescue IO::Error
    ui.toast("Could not write the file", tone: :danger)
  end

  private def confirm_dialog(ui)
    ui.dialog("Delete this note?", @confirm, description: "The note will be removed permanently.", width: 380) do
      ui.dialog_footer do
        ui.button("Cancel") { @confirm.close }
        ui.button("Delete note", variant: :danger) do
          delete_selected
          @confirm.close
          ui.toast("Note deleted")
        end
      end
    end
  end
end

notes = Notes.new
CUI.run("Notes", width: 1100, height: 720, accent: :amber) do |ui, window|
  notes.window = window
  notes.render(ui)
end
