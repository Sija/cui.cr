module CUI
  alias DiffMode = LibCUI::DiffMode
  alias DiffHunk = LibCUI::DiffHunk

  # A checkbox that was clicked in `Frame#markdown`. *line* counts from one, and
  # *offset* is the byte between the brackets.
  record MarkdownTask, line : Int32, offset : Int32, checked : Bool do
    # Returns *text* with the box updated.
    def apply(text : String) : String
      bytes = text.to_slice
      return text unless box?(bytes)
      copy = bytes.dup
      copy[offset] = mark
      String.new(copy)
    end

    # Updates the box in place.
    def apply(buffer : TextBuffer) : Nil
      bytes = Slice.new(buffer.to_unsafe, buffer.value.bytesize)
      bytes[offset] = mark if box?(bytes)
    end

    private def mark : UInt8
      (checked ? 'x' : ' ').ord.to_u8
    end

    private def box?(bytes) : Bool
      0 < offset < bytes.size - 1 && bytes[offset - 1] === '[' && bytes[offset + 1] === ']'
    end
  end

  # What happened in `Frame#markdown` during a frame. *link* is the URL of a
  # followed link, which is not opened for you.
  record MarkdownResult, link : String?, hovered_link : String?,
    task : MarkdownTask?, height : Float32 do
    # :nodoc:
    def self.new(result : LibCUI::MarkdownResult)
      task = if result.task_offset >= 0 && result.task_line > 0
               MarkdownTask.new(result.task_line, result.task_offset, result.task_checked)
             end
      new(result.link ? String.new(result.link) : nil,
        result.hovered_link ? String.new(result.hovered_link) : nil, task, result.height)
    end
  end

  # A highlighted range of bytes in `Frame#code_editor`. *color* 0 is the accent,
  # and 1 to 6 are the colors of a chart's series.
  record TextMark, start : Int32, end : Int32, color : Int32 = 0

  # The state of `Frame#code_editor`. Offsets count bytes, lines and columns count
  # from one. An edit that did not fit the buffer is `refused?`.
  struct CodeEdit
    # :nodoc:
    def initialize(@result : LibCUI::CodeEditorResult)
    end

    {% for flag in %w[changed refused focused] %}
      def {{ flag.id }}? : Bool
        @result.{{ flag.id }}
      end
    {% end %}

    {% for field in %w[cursor anchor line column line_count length find_matches] %}
      def {{ field.id }} : Int32
        @result.{{ field.id }}
      end
    {% end %}

    # The selected match of the find bar, counted from one.
    def find_index : Int32?
      @result.find_index if @result.find_index > 0
    end
  end

  # The state of `Frame#rich_editor`. An edit that did not fit the buffer is
  # `refused?`.
  struct RichEdit
    # The URL of a followed link. It is as written in the document, `javascript:`
    # ones too, and not opened for you.
    getter link : String?

    # :nodoc:
    def initialize(@result : LibCUI::RichEditorResult)
      @link = String.new(@result.clicked_link) if @result.clicked_link
    end

    {% for flag in %w[changed refused focused source_mode] %}
      def {{ flag.id }}? : Bool
        @result.{{ flag.id }}
      end
    {% end %}

    # Does the HTML have something that the first edit will drop?
    def unsupported? : Bool
      @result.has_unsupported
    end

    {% for field in %w[block_count word_count char_count] %}
      def {{ field.id }} : Int32
        @result.{{ field.id }}
      end
    {% end %}

    # The size of the HTML in bytes.
    def length : Int32
      @result.html_length
    end
  end

  # The state of `Frame#diff_view`. *current* is the selected change, to pass
  # back on the next frame, and *mode* what fits the width.
  record DiffResult, added : Int32, removed : Int32, changes : Int32,
    current : Int32?, mode : DiffMode, approximate : Bool

  # Compares two texts line by line. The hunks count lines from zero.
  #
  # ```
  # CUI.diff("a\nb\n", "a\nc\n").first.old_start # => 1
  # ```
  def self.diff(old : String, new : String, *, ignore_eol : Bool = false) : Array(DiffHunk)
    flags = LibC::UInt.new(ignore_eol ? LibCUI::DIFF_IGNORE_EOL : 0)
    stats = LibCUI::DiffStats.new
    hunks = [] of DiffHunk
    # The first pass counts the hunks, and the second one fills them in.
    loop do
      count = LibCUI.diff_compute(old, LibC::SizeT.new(old.bytesize), new, LibC::SizeT.new(new.bytesize),
        flags, hunks, hunks.size, pointerof(stats))
      raise Error.new("Cannot compare the texts") if count < 0
      return hunks if count == hunks.size
      hunks = Array.new(count) { DiffHunk.new }
    end
  end
end

lib LibCUI
  # Only in the source of CUI, not in its headers.
  fun hash = cui__hash(data : Void*, size : LibC::SizeT, seed : UInt32) : UInt32
end

class CUI::Frame
  # Shows markdown as native content: headings, lists, tasks, tables, quotes,
  # links and highlighted code. HTML shows as plain text.
  #
  # *streaming* is for text that is still arriving: unfinished marks at its end do
  # not flicker. *compact* suits chat bubbles.
  #
  # ```
  # result = ui.markdown("notes", notes)
  # result.link.try { |url| CUI.open_url(url) }
  # result.task.try { |task| notes = task.apply(notes) }
  # ```
  def markdown(id : String, content : String | TextBuffer, *, size : Number = 0,
               color : Color | Token? = nil, width : Size | Number? = nil,
               fit_content : Bool = false, streaming : Bool = false,
               compact : Bool = false) : MarkdownResult
    opts = LibCUI::MarkdownOpts.new(width: extent(width), fit_content: fit_content,
      size: size.to_f32, color: paint(color), streaming: streaming, compact: compact)
    # CUI paints from the text itself when the frame ends.
    MarkdownResult.new(LibCUI.markdown_ex(self, id, LibCUI.frame_strdup(self, content), pointerof(opts)))
  end

  # The area of a link in the `#markdown` called *id* in the current scope, from
  # the latest finished layout. *index* counts its links from zero. Empty when there
  # is no such link. One over several lines has the area of its last line.
  #
  # ```
  # ui.markdown("notes", "See [the guide](https://example.com).")
  # area = ui.markdown_link_rect("notes", 0)
  # ```
  def markdown_link_rect(id : String, index : Int32) : Rect
    markdown_link_rect(self.id(id), index)
  end

  # The same for the id of a `#markdown`.
  def markdown_link_rect(id : Id, index : Int32) : Rect
    # As `md_link_id` of CUI makes it.
    rect(LibCUI.hash(pointerof(index), LibC::SizeT.new(sizeof(Int32)), id ^ 0x3D11A_u32))
  end

  # Highlighted code with a copy button. *language* is `"c"`, `"cpp"`, `"js"`,
  # `"ts"`, `"python"`, `"rust"`, `"go"`, `"json"`, `"shell"`, `"sql"`, `"html"`,
  # `"xml"` or `"text"`.
  #
  # *highlight* emphasizes a range of lines, counted from one. Past *max_height*
  # the code scrolls.
  def code_block(id : String, code : String, *, language : String? = nil,
                 title : String? = nil, line_numbers : Bool = false,
                 highlight : (Range(Int32, Int32) | Int32)? = nil,
                 max_height : Number = 0, size : Number = 0, header : Bool = true) : Nil
    opts = LibCUI::CodeOpts.new(line_numbers: line_numbers, max_height: max_height.to_f32,
      size: size.to_f32, no_header: !header)
    case highlight
    in Int32 then opts.highlight_from = opts.highlight_to = highlight
    in Range
      opts.highlight_from = highlight.begin
      opts.highlight_to = highlight.excludes_end? ? highlight.end - 1 : highlight.end
    in Nil
    end
    opts.lang = cstr(language)
    opts.title = cstr(title)
    LibCUI.code_block_ex(self, id, code, pointerof(opts))
  end

  # A collapsible tree of JSON. Returns false for invalid text, and shows the
  # error. The first *depth* levels start open, at least one. *plain* leaves out
  # the surface.
  def json_view(id : String, json : String, *, depth : Int32 = 2, max_height : Number = 0,
                max_nodes : Int32 = 4096, plain : Bool = false) : Bool
    raise ArgumentError.new("Expected a positive depth") unless depth > 0
    # CUI allocates all of them, and each value takes at least a byte of the text.
    limit = Math.min(positive(max_nodes), json.bytesize + 1)
    opts = LibCUI::JsonOpts.new(expand_depth: depth, max_height: max_height.to_f32,
      max_nodes: limit, plain: plain)
    LibCUI.json_view_ex(self, id, json, pointerof(opts))
  end

  # The path and the value of the node selected in a `#json_view`, such as
  # `{"items[2].name", "Ada"}`. The path of the root is empty.
  def json_selection(id : String) : {String, String}?
    path = LibCUI.json_view_selected_path(self, id)
    value = LibCUI.json_view_selected_value(self, id)
    {String.new(path), String.new(value)} if path && value
  end

  # Editable code, highlighted as by `#code_block`. Edits *buffer* in place.
  #
  # It has undo, a find bar and a "go to line" bar. *marks* highlight ranges, in
  # order of their start. *fill* takes the remaining height instead of *height*.
  #
  # ```
  # edit = ui.code_editor("script", script, language: "js")
  # ui.muted("Ln #{edit.line}, Col #{edit.column}")
  # ```
  def code_editor(id : String, buffer : TextBuffer, *, language : String = "text",
                  width : Size | Number? = nil, height : Number = 320, fill : Bool = false,
                  size : Number = 0, tab_size : Int32 = 4, use_tabs : Bool = false,
                  read_only : Bool = false, line_numbers : Bool = true, autofocus : Bool = false,
                  placeholder : String? = nil, marks : Array(TextMark)? = nil) : CodeEdit
    raise ArgumentError.new("Expected a positive height") unless height > 0
    opts = LibCUI::CodeEditorOpts.new(width: extent(width), height: fill ? -1_f32 : height.to_f32,
      size: size.to_f32, tab_size: positive(tab_size), use_tabs: use_tabs, read_only: read_only,
      no_line_numbers: !line_numbers, autofocus: autofocus)
    opts.lang = cstr(language)
    opts.placeholder = cstr(placeholder)
    if marks && !marks.empty?
      opts.marks = kept(marks.map { |mark| LibCUI::TextMark.new(start: mark.start, end_: mark.end, color: mark.color) })
      opts.mark_count = marks.size
    end
    CodeEdit.new(LibCUI.code_editor_ex(self, id, buffer, LibC::SizeT.new(buffer.capacity + 1), pointerof(opts)))
  end

  # Moves the caret of a `#code_editor`, focuses it and scrolls there. Lines and
  # columns count from one.
  def code_editor_goto(id : String, line : Int32, column : Int32 = 1) : Nil
    LibCUI.code_editor_goto(self, id, line, column)
  end

  # Selects a range of bytes in a `#code_editor` and scrolls there.
  def code_editor_select(id : String, anchor : Int32, cursor : Int32) : Nil
    LibCUI.code_editor_select(self, id, anchor, cursor)
  end

  # Opens the find bar of a `#code_editor`. `nil` closes it.
  def code_editor_find(id : String, query : String?) : Nil
    LibCUI.code_editor_find(self, id, cstr(query))
  end

  # Formatted text, edited in place. *buffer* holds it as HTML, which you can also
  # change yourself.
  #
  # It keeps paragraphs, headings, lists, quotes, code blocks, rules, links,
  # alignment, colors and the usual inline styles. The first edit drops anything
  # else, such as images, tables, nested lists and classes: check
  # `RichEdit#unsupported?` before. Sanitize the HTML before a browser shows it.
  #
  # *show_source* starts with the HTML itself, and *source_toggle* is the button
  # that switches to it. *fill* takes the remaining height instead of *height*.
  # Fonts that are not set come from the theme, with slanted letters for italics.
  # Only *font* can be `:body`.
  #
  # ```
  # edit = ui.rich_editor("letter", letter, placeholder: "Dear ...")
  # save(letter.value) if edit.changed?
  # edit.link.try { |url| CUI.open_url(url) if url.starts_with?("https://") }
  # ```
  def rich_editor(id : String, buffer : TextBuffer, *, width : Size | Number? = nil,
                  height : Number = 360, fill : Bool = false, size : Number = 0,
                  read_only : Bool = false, toolbar : Bool = true, show_source : Bool = false,
                  source_toggle : Bool = true, autofocus : Bool = false,
                  placeholder : String? = nil, font : Font? = nil, bold_font : Font? = nil,
                  italic_font : Font? = nil, bold_italic_font : Font? = nil,
                  mono_font : Font? = nil) : RichEdit
    raise ArgumentError.new("Expected a positive height") unless height > 0
    opts = LibCUI::RichEditorOpts.new(width: extent(width), height: fill ? -1_f32 : height.to_f32,
      size: size.to_f32, read_only: read_only, no_toolbar: !toolbar, show_source: show_source,
      no_source_toggle: !source_toggle, autofocus: autofocus)
    opts.placeholder = cstr(placeholder)
    opts.font_regular = font.value if font
    opts.font_bold = style_font(bold_font)
    opts.font_italic = style_font(italic_font)
    opts.font_bold_italic = style_font(bold_italic_font)
    opts.font_mono = style_font(mono_font)
    RichEdit.new(LibCUI.rich_editor_ex(self, id, buffer, LibC::SizeT.new(buffer.capacity + 1), pointerof(opts)))
  end

  # Compares two texts, side by side or inline. A narrow view is always inline.
  #
  # *current* is the selected change, counted from zero: keep `result.current`,
  # and set another to scroll to it. *context* unchanged lines, at least
  # one, show around each change, unless *fold* is off.
  def diff_view(id : String, old : String, new : String, *, current : Int32? = nil,
                mode : DiffMode = :split, language : String? = nil,
                old_title : String? = nil, new_title : String? = nil,
                context : Int32 = 3, fold : Bool = true, ignore_eol : Bool = false,
                width : Size | Number? = nil, height : Number = 0, fill : Bool = false,
                size : Number = 0) : DiffResult
    raise ArgumentError.new("Expected a positive context") unless context > 0
    selected = current || -1
    opts = LibCUI::DiffOpts.new(mode: mode, current: pointerof(selected), context: context,
      no_fold: !fold, ignore_eol: ignore_eol, width: extent(width),
      height: fill ? -1_f32 : height.to_f32, size: size.to_f32)
    opts.language = cstr(language)
    opts.old_title = cstr(old_title)
    opts.new_title = cstr(new_title)
    result = LibCUI.diff_view_ex(self, id, old, new, pointerof(opts))
    DiffResult.new(result.added, result.removed, result.changes,
      found(selected), result.mode, result.approximate)
  end
end
