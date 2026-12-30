# WYSIWYG HTML editor: formatted text beside its HTML source, both editable. With
# starter templates, a theme toggle, a copy button and messages for followed links.
require "../src/cui"

class Wysiwyg < CUI::View
  TEMPLATES = {
    "Welcome Guide" => <<-HTML,
      <h1>CUI WYSIWYG HTML Editor</h1>
      <p>Edit this document visually on the left &mdash; every change serializes into clean semantic <strong>HTML</strong> in real time. Try <em>italics</em>, <u>underline</u>, <s>strikethrough</s>, <code>inline code</code>, <span data-tone="info" style="color: #2563eb">theme colors</span> and <a href="https://github.com/yappologistic/CUI">clickable links</a> (Ctrl+Click to show URL).</p>
      <h2>What works out of the box</h2>
      <ul>
        <li><strong>Block styles:</strong> Paragraphs, Headings 1&ndash;3, Blockquotes, Code blocks and Horizontal rules</li>
        <li><strong>Lists:</strong> Bulleted and numbered lists (press <code>Enter</code> on an empty item to exit)</li>
        <li><strong>Shortcuts:</strong> <code>Ctrl+B</code>, <code>Ctrl+I</code>, <code>Ctrl+U</code>, <code>Ctrl+K</code>, <code>Ctrl+Z</code> / <code>Ctrl+Y</code>, <code>Shift+Enter</code> for <code>&lt;br&gt;</code></li>
      </ul>
      <blockquote>Good editors stay out of your way and keep the underlying markup clean and predictable.</blockquote>
      <pre><code>edit = ui.rich_editor("doc", html, fill: true,
          placeholder: "Start writing...")</code></pre>
      <hr>
      <p style="text-align: center">Toggle <strong>Live HTML</strong> in the top bar to edit both views side by side.</p>
      HTML
    "Newsletter" => <<-HTML,
      <h1>Fieldwork Monthly &mdash; December</h1>
      <p>Hi everyone,</p>
      <p>We shipped <strong>version 1.5</strong> this week with a brand-new native WYSIWYG editor written in pure C99. Zero webviews, instant startup, and full keyboard navigation.</p>
      <h2>Highlights</h2>
      <ol>
        <li>Native mixed-font text wrapping with exact caret positioning</li>
        <li>Built-in HTML parser &amp; serializer with round-trip support</li>
        <li>Integrated HTML syntax highlighting in source mode</li>
      </ol>
      <p>Read the full write-up at <a href="https://example.com/release-1-5">example.com/release-1-5</a> or reply to this message with feedback.</p>
      HTML
    "Release Notes" => <<-HTML,
      <h2>Changelog &mdash; v1.5.0</h2>
      <h3>Added</h3>
      <ul>
        <li><code>rich_editor</code> component backed by a caller-owned HTML buffer</li>
        <li>HTML &amp; XML syntax highlighting in <code>code_block</code> and <code>code_editor</code></li>
      </ul>
      <h3>Notes</h3>
      <p>External edits to the HTML buffer are picked up automatically on the next frame without re-parsing idle frames.</p>
      HTML
    "Blank" => "",
  }

  @html = CUI::TextBuffer.new(TEMPLATES.first_value, capacity: 64 * 1024 - 1)
  @template = 0
  @split = true
  @read_only = false
  @ratio = 0.58_f32

  # Another id gives an editor a new undo history: both for another template, and
  # the source for a visual edit after its own.
  @document_epoch = 0
  @source_epoch = 0
  @source_edited = false

  def render(ui : CUI::Frame)
    edit = nil.as(CUI::RichEdit?)
    ui.column(width: CUI.grow, height: CUI.grow, background: :background) do
      top_bar(ui)
      ui.separator
      ui.column(width: CUI.grow, height: CUI.grow, pad: 16) do
        if @split
          @ratio = ui.split("main_split", @ratio, min_first: 300, min_second: 260) do
            ui.column(width: CUI.grow, height: CUI.grow, pad_right: 8) { edit = document(ui) }
            ui.split_next
            ui.column(width: CUI.grow, height: CUI.grow, pad_left: 8, gap: 6) { source(ui) }
          end
        else
          edit = document(ui)
        end
      end
      ui.separator
      edit.try { |current| status_bar(ui, current) }
    end
  end

  private def top_bar(ui)
    ui.row(width: CUI.grow, pad_x: 16, pad_y: 10, gap: 10, align: :center, background: :surface) do
      ui.text("#{CUI::Icon::NotebookPen.glyph}  WYSIWYG HTML", font: :medium, size: 15, wrap: false)
      ui.gap(4)
      picked = ui.segmented("template", TEMPLATES.keys, @template, size: :sm)
      load(picked) if picked != @template
      ui.spacer
      @split = ui.switch("Live HTML", @split)
      @read_only = ui.switch("Read only", @read_only)
      ui.button("Copy HTML", variant: :outline, size: :sm, icon: :copy) do
        ui.clipboard = @html.value
        ui.toast("HTML copied to clipboard", tone: :success)
      end
      dark = ui.theme.dark?
      ui.icon_button(dark ? CUI::Icon::Sun : CUI::Icon::Moon, "Toggle theme") do
        ui.theme = dark ? CUI::ThemeMode::Light : CUI::ThemeMode::Dark
      end
    end
  end

  private def load(template)
    @template = template
    @html.value = TEMPLATES.values[template]
    @document_epoch += 1
    renew_source
  end

  private def renew_source
    @source_epoch += 1
    @source_edited = false
  end

  private def document(ui) : CUI::RichEdit
    edit = ui.rich_editor("document-#{@document_epoch}", @html, fill: true, read_only: @read_only,
      source_toggle: !@split, autofocus: !@split, placeholder: "Start writing formatted HTML...")
    renew_source if edit.changed? && @source_edited
    edit.link.try { |url| ui.toast("Link clicked: #{url}", tone: :info) }
    warn_full(ui) if edit.refused?
    edit
  end

  private def source(ui)
    ui.row(width: CUI.grow, align: :center) do
      ui.text("Live HTML Source", font: :medium, size: 12, color: :text_secondary)
      ui.spacer
      ui.badge("Two-way sync", tone: :info)
    end
    edit = ui.code_editor("source-#{@source_epoch}", @html, language: "html", fill: true,
      read_only: @read_only, placeholder: "<p>HTML source...</p>")
    @source_edited = true if edit.changed?
    warn_full(ui) if edit.refused?
  end

  private def warn_full(ui)
    ui.toast("Document buffer is full", tone: :warning)
  end

  private def status_bar(ui, edit)
    ui.row(width: CUI.grow, pad_x: 16, pad_y: 6, gap: 16, align: :center, background: :surface) do
      ui.text("#{edit.word_count} words")
      ui.text("#{edit.char_count} chars")
      ui.text("#{edit.block_count} blocks")
      ui.text("#{edit.length} B HTML")
      ui.spacer
      ui.text(edit.source_mode? ? "Mode: HTML Source" : "Mode: Visual WYSIWYG", size: 12, color: :text_secondary)
    end
  end
end

editor = Wysiwyg.new
CUI.run("CUI - WYSIWYG HTML Editor", width: 1180, height: 760, min_width: 520, min_height: 420) do |ui|
  editor.render(ui)
end
