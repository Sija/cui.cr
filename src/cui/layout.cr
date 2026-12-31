class CUI::Frame
  {% for kind, about in {
                          row:    "Lays out children from left to right, centered vertically.\n#\n# With *align* `:baseline`, text of any size stands on one line, also inside\n# buttons, fields and nested containers. What has no text stands on it with its\n# bottom edge.",
                          column: "Lays out children from top to bottom, stretched to the full width.",
                          box:    "A column, for a painted panel or a sized area.",
                          stack:  "Draws children on top of each other. *align* places them\n# horizontally and *justify* vertically.",
                          grid:   "Places children in equal columns, row by row.\n#\n# With *min_column_width*, uses as many columns of at least that width as fit,\n# up to *columns* when that is set too.",
                        } %}
    # {{ about.id }}
    #
    # Sizes are points, `:grow`, `CUI.grow` or `CUI.percent`, and fit the content by
    # default. A side such as *pad_top* overrides *pad_x* and *pad_y*, which
    # override *pad*. Name the container with *id* to look up its `#rect`.
    def {{ kind.id }}(*, id : String? = nil,
        {% if kind == "grid" %}
          columns : Int32 = 0, min_column_width : Number = 0,
        {% end %}
        gap : Number = 0, pad : Number = 0,
        pad_x : Number? = nil, pad_y : Number? = nil,
        pad_top : Number? = nil, pad_right : Number? = nil,
        pad_bottom : Number? = nil, pad_left : Number? = nil,
        width : Size | Number | Nil = nil, height : Size | Number | Nil = nil,
        min_width : Number = 0, max_width : Number = 0,
        min_height : Number = 0, max_height : Number = 0,
        align : Align = :default, justify : Justify = :start,
        {% if kind == "row" || kind == "column" || kind == "box" %}
          wrap : Bool = false,
        {% end %}
        background : Color | Token | Nil = nil,
        border : Number = 0, border_color : Color | Token | Nil = nil,
        radius : Number = 0, elevation : Elevation = :none,
        opacity : Number = 1, clip : Bool = false,
        direction : Direction = :inherit, &)
      {% if kind == "grid" %}
        unless columns > 0 || min_column_width > 0
          raise ArgumentError.new("Expected columns or min_column_width")
        end
      {% end %}
      opts = LibCUI::Box.new(
        gap: gap.to_f32,
        pad_top: (pad_top || pad_y || pad).to_f32,
        pad_right: (pad_right || pad_x || pad).to_f32,
        pad_bottom: (pad_bottom || pad_y || pad).to_f32,
        pad_left: (pad_left || pad_x || pad).to_f32,
        width: extent(width), height: extent(height),
        min_width: min_width.to_f32, max_width: max_width.to_f32,
        min_height: min_height.to_f32, max_height: max_height.to_f32,
        align: align, justify: justify,
        bg: paint(background), border: border.to_f32, border_color: paint(border_color),
        radius: radius.to_f32, elevation: elevation, opacity: explicit(opacity),
        clip: clip, direction: direction,
      )
      opts.id = cstr(id)
      {% if kind == "grid" %}
        opts.columns = columns
        opts.min_column_width = min_column_width.to_f32
      {% elsif kind != "stack" %}
        opts.wrap = wrap
      {% end %}
      {% if kind == "row" || kind == "column" %}
        LibCUI.{{ kind.id }}_begin(self, pointerof(opts))
      {% else %}
        opts.dir = LibCUI::Dir::{{ kind == "box" ? "Column".id : kind.stringify.capitalize.id }}
        LibCUI.box_begin(self, pointerof(opts))
      {% end %}
      begin
        yield self
      ensure
        LibCUI.box_end(self)
      end
    end
  {% end %}

  # A scrolling area. Fills the remaining height by default.
  #
  # Give it an *id* when there are several, or to use `#scroll_to`.
  # *fade_edges* fades out the content at an edge that has more to show.
  def scroll(*, id : String? = nil, horizontal : Bool = false,
             width : Size | Number? = nil, height : Size | Number? = nil,
             gap : Number = 0, pad : Number = 0, fade_edges : Bool = false,
             fade_color : Color | Token? = nil, &)
    opts = LibCUI::ScrollOpts.new(horizontal: horizontal,
      width: extent(width), height: extent(height), gap: gap.to_f32, pad: pad.to_f32,
      fade_edges: fade_edges, fade_color: paint(fade_color))
    opts.id = cstr(id)
    LibCUI.scroll_begin(self, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.scroll_end(self)
    end
  end

  # Scrolls the area called *id* so that *offset* points are above its top.
  # Call it from the scope that contains the area.
  def scroll_to(id : String, offset : Number) : Nil
    LibCUI.scroll_to(self, id, offset.to_f32)
  end

  # Scrolls the area called *id* just enough to show a container inside it.
  # Call it when the selection changes, from the scope that contains the area.
  #
  # ```
  # target = ui.scope(selected) { ui.id("row") }
  # ui.scroll_reveal("messages", target) if moved
  # ```
  def scroll_reveal(id : String, target : Id) : Nil
    LibCUI.scroll_reveal(self, id, target)
  end

  # Yields the indexes of the visible rows of a long scrolling list. Each row
  # is laid out in exactly *row_height* points, in its own scope.
  def virtual_list(id : String, count : Int32, *, row_height : Number,
                   height : Size | Number? = nil, & : Int32 ->) : Nil
    raise ArgumentError.new("Expected a nonnegative count") if count < 0
    raise ArgumentError.new("Expected a positive row height") unless row_height > 0
    first = last = 0
    LibCUI.virtual_list_begin(self, id, count, row_height.to_f32, extent(height),
      pointerof(first), pointerof(last))
    begin
      first.upto(last - 1) do |index|
        scope(index) do
          row(width: CUI.grow, height: row_height, clip: true) { yield index }
        end
      end
    ensure
      LibCUI.virtual_list_end(self)
    end
  end

  # Yields the visible items with their indexes.
  def virtual_list(id : String, items : Indexable(T), *, row_height : Number,
                   height : Size | Number? = nil, & : T, Int32 ->) : Nil forall T
    virtual_list(id, items.size, row_height: row_height, height: height) do |index|
      yield items[index], index
    end
  end

  # Two panes with a draggable divider. Call `#split_next` between them.
  # *ratio* is the first pane's share, from 0 to 1. Keep the returned value for
  # the next frame.
  #
  # ```
  # ratio = ui.split("main", ratio, min_first: 220) do
  #   sidebar(ui)
  #   ui.split_next
  #   editor(ui)
  # end
  # ```
  def split(id : String, ratio : Number, *, vertical : Bool = false,
            min_first : Number = 120, min_second : Number = 120,
            width : Size | Number? = nil, height : Size | Number? = nil, &) : Float32
    share = ratio.to_f32
    raise ArgumentError.new("Expected a ratio between 0 and 1") unless 0 <= share <= 1
    opts = LibCUI::SplitOpts.new(vertical: vertical,
      min_first: explicit(min_first), min_second: explicit(min_second),
      width: extent(width), height: extent(height))
    LibCUI.split_begin(self, id, pointerof(share), pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.split_end(self)
    end
    share
  end

  # Ends the first pane of the enclosing `#split` and starts the second.
  def split_next : Nil
    LibCUI.split_next(self)
  end

  # Flexible space, which pushes the following children to the end.
  def spacer : Nil
    LibCUI.spacer(self)
  end

  # Inserts a fixed amount of space along the current layout axis.
  def gap(points : Number) : Nil
    size = points.to_f32
    raise ArgumentError.new("Invalid gap") unless size.finite? && size >= 0
    LibCUI.gap(self, size)
  end

  # A thin line: horizontal in columns, vertical in rows.
  def separator : Nil
    LibCUI.separator(self)
  end
end
