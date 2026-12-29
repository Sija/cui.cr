module CUI
  enum LogLevel
    Trace
    Debug
    Info
    Warn
    Error
  end

  # A line of a `LogBuffer`. *time* is in seconds.
  record LogEntry, level : LogLevel, time : Float64, text : String

  # The lines shown by `Frame#log_view`. When its memory is full, new lines replace
  # the oldest ones.
  #
  # ```
  # log = CUI::LogBuffer.new
  # log.append("Loaded 3 files")
  # log.append("Cannot read a.cr", :error)
  # ```
  class LogBuffer
    # *lines* is the number of lines and *bytes* the size of their text to keep.
    def initialize(*, lines : Int32 = 4096, bytes : Int32 = 256 * 1024)
      raise ArgumentError.new("Expected positive sizes") unless lines > 0 && bytes > 0
      @lines = Array(LibCUI::LogLine).new(lines, LibCUI::LogLine.new)
      @text = Bytes.new(bytes)
      @buffer = uninitialized LibCUI::LogBuffer
      LibCUI.log_init(pointerof(@buffer), @lines, lines, @text, LibC::SizeT.new(bytes))
    end

    # Adds a line. The view shows *time* as a time of day.
    def append(text : String, level : LogLevel = :info, time : Time = Time.local) : Nil
      LibCUI.log_append_text(to_unsafe, LibCUI::LogLevel.new(level.value), time.time_of_day.total_seconds,
        text, text.bytesize)
    end

    def clear : Nil
      LibCUI.log_clear(to_unsafe)
    end

    # The number of lines held now.
    def size : Int32
      @buffer.count
    end

    # The number of lines ever added.
    def total : UInt64
      @buffer.total
    end

    # The number of lines of a level held now.
    def count(level : LogLevel) : Int32
      @buffer.level_count[level.value]
    end

    # The line at *index*, where 0 is the oldest.
    def [](index : Int32) : LogEntry
      line = LibCUI.log_get(to_unsafe, index, out text)
      raise IndexError.new if line.null?
      LogEntry.new(LogLevel.new(line.value.level.to_i32), line.value.time, String.new(text, line.value.len))
    end

    # :nodoc:
    def to_unsafe
      pointerof(@buffer)
    end
  end

  # The output shown by `Frame#terminal`, with its colors. When its memory is full,
  # new lines replace the oldest ones.
  #
  # It is an `IO` to write to, so a process can use it:
  #
  # ```
  # output = CUI::TerminalBuffer.new
  # Process.run("ls", output: output, error: output)
  # ```
  class TerminalBuffer < IO
    # *lines* is the number of lines and *bytes* the size of their text to keep.
    def initialize(*, lines : Int32 = 8192, bytes : Int32 = 512 * 1024)
      raise ArgumentError.new("Expected positive sizes") unless lines > 0 && bytes > 0
      @lines = Array(LibCUI::TerminalLine).new(lines, LibCUI::TerminalLine.new)
      @text = Bytes.new(bytes)
      @buffer = uninitialized LibCUI::TerminalBuffer
      LibCUI.terminal_init(pointerof(@buffer), @text, LibC::SizeT.new(bytes), @lines, lines)
    end

    def read(slice : Bytes) : NoReturn
      raise IO::Error.new("Cannot read from a terminal buffer")
    end

    def write(slice : Bytes) : Nil
      LibCUI.terminal_write(to_unsafe, slice, slice.size) unless slice.empty?
    end

    def clear : Nil
      LibCUI.terminal_clear(to_unsafe)
    end

    # The number of lines held now, with the one still being written.
    def line_count : Int32
      @buffer.count
    end

    # :nodoc:
    def to_unsafe
      pointerof(@buffer)
    end
  end

  # The *command* entered in a `Frame#terminal`, and whether to *interrupt* the
  # one that runs.
  record TerminalResult, command : String?, interrupt : Bool

  # What `Frame#emoji_picker` remembers. Keep the instance across frames, and save
  # its values to keep them between runs.
  class EmojiMemory
    # The emoji picked before, newest first and separated by spaces.
    getter recent : TextBuffer
    @tone : Int32

    # *tone* is a skin tone from 0, for none, to 5, the darkest.
    def initialize(recent : String = "", tone : Int32 = 0)
      raise ArgumentError.new("Expected a tone from 0 to 5") unless 0 <= tone <= 5
      @recent = TextBuffer.new(recent, capacity: 1023)
      @tone = tone
    end

    def tone : Int32
      @tone
    end

    # :nodoc:
    def tone_pointer : Int32*
      pointerof(@tone)
    end
  end

  # Bytes marked in a `Frame#hex_view`. *label* shows on hover.
  record HexMark, offset : Int32, size : Int32, tone : Tone, label : String? = nil

  # The state after `Frame#hex_view`. *selected* is the range of bytes to pass to
  # the next frame. *edited* is the range that was overwritten.
  record HexResult, selected : Range(Int64, Int64)?, edited : Range(Int64, Int64)?,
    hovered : Int64?, copied : Bool

  # The time that a function took, for a `Profile`. Times are in seconds, and
  # *depth* is 0 for the outermost calls. Spans of a depth cannot overlap.
  #
  # The color follows the name, unless *color_key* is set.
  record Span, name : String, start : Float64, finish : Float64, depth : Int32 = 0,
    color_key : UInt32 = 0_u32

  # Sorted spans for `Frame#flame_graph`. Keep the instance while they do not
  # change.
  class Profile
    # The spans by depth and start. Indexes of the graph refer to them.
    getter spans : Array(Span)
    @native : Array(LibCUI::FlameSpan)

    def initialize(spans : Enumerable(Span))
      @spans = spans.to_a.sort_by { |span| {span.depth, span.start, -span.finish} }
      raise ArgumentError.new("Expected nonnegative depths") if @spans.any? { |span| span.depth < 0 }
      @native = @spans.map do |span|
        LibCUI::FlameSpan.new(name: span.name.to_unsafe, start: span.start, end_: span.finish,
          depth: span.depth, color_key: span.color_key)
      end
    end

    # :nodoc:
    def to_unsafe
      @native.to_unsafe
    end
  end

  # The range of time in a `FlameView` or a `TraceView`.
  module TimeView
    # The visible range in seconds, or `nil` when all spans fit.
    def range : Range(Float64, Float64)?
      @view.start..@view.end_ if @view.end_ > @view.start
    end

    def range=(range : Range?) : Nil
      @view.start = range ? range.begin.to_f64 : 0.0
      @view.end_ = range ? range.end.to_f64 : 0.0
    end
  end

  # The part of a `Profile` in view. Keep the instance across frames.
  class FlameView
    include TimeView

    @view = LibCUI::FlameView.new

    # :nodoc:
    def to_unsafe
      pointerof(@view)
    end
  end

  # The state after `Frame#flame_graph`. *selected* is the index to pass to the
  # next frame. *time* is the one under the pointer.
  record FlameResult, selected : Int32?, hovered : Int32?, zoomed : Int32?, time : Float64?
end

class CUI::Frame
  # A console with filters, search and a button to copy. It shows the newest lines
  # until scrolled up. A negative *height* fills the space.
  def log_view(id : String, buffer : LogBuffer, *, timestamps : Bool = false, toolbar : Bool = true,
               size : Number = 0, width : Size | Number? = nil, height : Number = 0) : Nil
    opts = LibCUI::LogViewOpts.new(width: extent(width), height: height.to_f32,
      timestamps: timestamps, no_toolbar: !toolbar, size: size.to_f32)
    LibCUI.log_view_ex(self, id, buffer, pointerof(opts))
  end

  # The output of programs over a line to enter commands in, which it also adds to
  # the output. A negative *height* fills the space.
  #
  # ```
  # if command = ui.terminal("shell", output).command
  #   run(command)
  # end
  # ```
  def terminal(id : String, buffer : TerminalBuffer, *, prompt : String? = nil, input : Bool = true,
               size : Number = 0, width : Size | Number? = nil, height : Number = 0) : TerminalResult
    opts = LibCUI::TerminalOpts.new(width: extent(width), height: height.to_f32, size: size.to_f32,
      no_input: !input)
    opts.prompt = cstr(prompt)
    result = LibCUI.terminal_ex(self, id, buffer, pointerof(opts))
    TerminalResult.new(result.command.null? ? nil : String.new(result.command), result.interrupt)
  end

  # Loads a font for emoji, in place of the one of the system. Raises `CUI::Error`
  # when it cannot be used.
  def load_emoji_font(path : Path | String) : Nil
    return if LibCUI.emoji_font_load_file(self, path.to_s)
    raise Error.new("Cannot load emoji font #{path}")
  end

  # :ditto:
  def load_emoji_font(data : Bytes) : Nil
    return if LibCUI.emoji_font_load_memory(self, data, LibC::SizeT.new(data.size), true)
    raise Error.new("Cannot load emoji font")
  end

  # Loads the emoji font of the system, which `#emoji_picker` does by itself.
  # Returns whether there is one.
  def load_system_emoji_font : Bool
    LibCUI.emoji_font_load_system(self)
  end

  # Can the font draw this emoji?
  def emoji?(emoji : String) : Bool
    LibCUI.emoji_supported(self, emoji, emoji.bytesize)
  end

  # One emoji, *size* points large.
  def emoji(emoji : String, size : Number = 20) : Nil
    LibCUI.emoji(self, cstr(emoji), size.to_f32)
  end

  # A grid of emoji with search. Returns the picked one. Put it in a `#popover` to
  # open it from a button. *preview* is the row with the name at the bottom.
  def emoji_picker(id : String, memory : EmojiMemory? = nil, *, search : Bool = true,
                   preview : Bool = true, tones : Bool = true, placeholder : String? = nil,
                   empty_text : String? = nil, hint : String? = nil,
                   group_names : Array(String)? = nil, size : Number = 0,
                   width : Size | Number? = nil, height : Number = 0) : String?
    opts = LibCUI::EmojiPickerOpts.new(width: extent(width), height: height.to_f32, size: size.to_f32,
      no_search: !search, no_preview: !preview, no_tone: !tones)
    opts.placeholder = cstr(placeholder)
    opts.empty_text = cstr(empty_text)
    opts.hint = cstr(hint)
    opts.group_names = chart_labels(group_names, 10)
    if memory
      opts.recent = memory.recent.to_unsafe
      opts.recent_cap = LibC::SizeT.new(memory.recent.capacity + 1)
      opts.tone = memory.tone_pointer
    end
    picked = LibCUI.emoji_picker_ex(self, id, pointerof(opts))
    String.new(picked) unless picked.null?
  end

  # Bytes as hexadecimal numbers and text. *base* is the address of the first one.
  # With *editable*, typing overwrites *data*. A negative *height* fills the space.
  #
  # ```
  # selected = ui.hex_view("file", data, selected).selected
  # ```
  def hex_view(id : String, data : Bytes, selected : Range(Int, Int)? = nil, *,
               marks : Array(HexMark)? = nil, base : Int = 0, bytes_per_row : Int32 = 16,
               editable : Bool = false, ascii : Bool = true, header : Bool = true, size : Number = 0,
               width : Size | Number? = nil, height : Number = 0) : HexResult
    raise ArgumentError.new("Expected 8, 16 or 32 bytes per row") unless bytes_per_row.in?(8, 16, 32)
    raise ArgumentError.new("Expected writable data") if editable && data.read_only?
    opts = LibCUI::HexViewOpts.new(width: extent(width), height: height.to_f32, base: base.to_u64,
      bytes_per_row: bytes_per_row, no_ascii: !ascii, no_header: !header, size: size.to_f32)
    opts.edit = data.to_unsafe if editable
    if marks
      opts.ranges = kept(marks.map do |mark|
        raise ArgumentError.new("Expected a mark inside the data") if mark.offset < 0 || mark.size < 0
        LibCUI::HexRange.new(offset: LibC::SizeT.new(mark.offset), length: LibC::SizeT.new(mark.size),
          tone: mark.tone, label: cstr(mark.label))
      end)
      opts.range_count = marks.size
    end
    result = LibCUI.hex_view_ex(self, id, data, LibC::SizeT.new(data.size),
      hex_selection(id, selected, data.size), pointerof(opts))
    edited = byte_range(result.edit_offset, result.edit_length) if result.edited
    HexResult.new(byte_range(result.selection.start, result.selection.length), edited,
      result.hovered >= 0 ? result.hovered : nil, result.copied)
  end

  # The view moves its cursor within a selection, which a range cannot say, so its
  # last state is kept with the widget.
  private def hex_selection(id : String, selected : Range?, size : Int32) : LibCUI::HexSelection*
    state = LibCUI.state(self, self.id("#{id}/selection"), LibC::SizeT.new(sizeof(LibCUI::HexSelection)))
      .as(LibCUI::HexSelection*)
    first = selected ? selected.begin.to_i64 : 0_i64
    length = selected ? selected.end.to_i64 - first + (selected.excludes_end? ? 0 : 1) : 0_i64
    raise ArgumentError.new("Expected a selection inside the data") unless first >= 0 && length >= 0 && first + length <= size
    # Without a selection the cursor stays.
    if length != state.value.length || (length > 0 && first != state.value.start)
      state.value.start = LibC::SizeT.new(first)
      state.value.length = LibC::SizeT.new(length)
      state.value.cursor = LibC::SizeT.new(first)
    end
    state
  end

  private def byte_range(offset : LibC::SizeT, length : LibC::SizeT) : Range(Int64, Int64)?
    offset.to_i64..(offset + length - 1).to_i64 unless length.zero?
  end

  # Selects the byte at *offset* in the `#hex_view` called *id*, and scrolls there.
  def hex_view_goto(id : String, offset : Int) : Nil
    LibCUI.hex_view_goto(self, id, LibC::SizeT.new(offset))
  end

  # Spans of time by the depth of their calls, to pan and zoom. With *epoch*, the
  # time of second 0, its ruler shows the clock.
  #
  # ```
  # selected = ui.flame_graph("profile", profile, view, selected).selected
  # ```
  def flame_graph(id : String, profile : Profile, view : FlameView, selected : Int32? = nil, *,
                  colors : Array(Color)? = nil, epoch : Time? = nil, min_range : Time::Span? = nil,
                  row_height : Number = 0, width : Size | Number? = nil, height : Number = 0) : FlameResult
    check_choice(profile.spans, selected)
    index = selected || -1
    opts = LibCUI::FlameOpts.new(width: extent(width), height: height.to_f32, row_height: row_height.to_f32)
    opts.min_range = min_range.total_seconds if min_range
    if colors
      opts.colors = kept(paints(colors, colors.size))
      opts.color_count = colors.size
    end
    if epoch
      opts.clock_epoch = epoch.to_unix_f
      opts.utc = epoch.utc?
    end
    result = LibCUI.flame_graph_ex(self, id, profile, profile.spans.size, view, pointerof(index), pointerof(opts))
    FlameResult.new(found(index), found(result.hovered), found(result.zoomed),
      result.has_hover_time ? result.hover_time : nil)
  end

  # Where a span of a `#flame_graph` was drawn, or `nil` when it is out of view.
  # *graph* is the `#last_id` after its call.
  def flame_span_rect(graph : Id, profile : Profile, index : Int32) : Rect?
    check_choice(profile.spans, index)
    area = LibCUI.flame_span_rect(self, graph, profile.to_unsafe + index)
    area unless area.w.zero?
  end
end

struct CUI::Canvas
  # One emoji, drawn to fit *area*.
  def emoji(emoji : String, area) : Nil
    LibCUI.draw_emoji(@context, emoji, emoji.bytesize, rectangle(area))
  end
end
