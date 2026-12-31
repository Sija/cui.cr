module CUI
  # Where a `Frame#node_editor` or a `Frame#board` is scrolled and zoomed to. Keep
  # the instance across frames.
  class NodeView
    @view = LibCUI::NodeView.new

    def initialize(x : Number = 0, y : Number = 0, zoom : Number = 1)
      move_to(x, y, zoom)
    end

    # The position of the canvas origin, in points from the left edge.
    def x : Float32
      @view.x
    end

    # The position of the canvas origin, in points from the top edge.
    def y : Float32
      @view.y
    end

    def zoom : Float32
      @view.zoom
    end

    def move_to(x : Number, y : Number, zoom : Number = self.zoom) : Nil
      raise ArgumentError.new("Expected a positive zoom") unless zoom > 0
      @view = LibCUI::NodeView.new(x: x.to_f32, y: y.to_f32, zoom: zoom.to_f32)
    end

    # :nodoc:
    def to_unsafe
      pointerof(@view)
    end
  end

  # What the user changed in a `Frame#node_editor`: new links from an output to an
  # input pin, and the numbers of removed links and deleted nodes.
  record NodeChanges, linked : Array({Int32, Int32}), unlinked : Array(Int32), deleted : Array(Int32)

  # The position to keep after `Frame#node`, and whether the node is selected.
  record NodeState, position : Vec2, selected : Bool

  alias BoardPath = LibCUI::BoardPath
  alias BoardDash = LibCUI::BoardDash
  alias BoardCap = LibCUI::BoardCap

  # A place on a `Frame#board` where the user asked for something. *item* is the
  # item there or, for a dropped line, the one it starts from.
  record BoardPlace, item : Int32?, x : Float32, y : Float32

  # What the user changed on a `Frame#board`.
  #
  # *deleted* and *unlinked* have the numbers of items and lines to remove, and
  # *linked* the items to join. *dropped* are lines pulled to an empty place, which
  # ask for a new item. *activated* are places given a double click or Enter.
  # *relabelled* are lines whose label was edited.
  record BoardChanges, deleted : Array(Int32), unlinked : Array(Int32), linked : Array({Int32, Int32}),
    dropped : Array(BoardPlace), activated : Array(BoardPlace), relabelled : Array(Int32)

  # What a `Frame#board_menu` was opened on. Without an item and a link it is the
  # empty canvas.
  record BoardTarget, item : Int32?, link : Int32?, x : Float32, y : Float32
end

class CUI::Frame
  # A canvas of `#node`s joined by `#node_link`s, which pans and zooms. You own
  # them all: apply the changes it returns. The numbers of nodes, pins and links are
  # yours, and each pin needs its own.
  #
  # ```
  # changes = ui.node_editor("graph", view) do
  #   state = ui.node(1, "Color", position) do
  #     ui.node_input(10, "Tint")
  #     ui.node_output(11, "Result")
  #   end
  #   position = state.position
  #   links.each { |id, (from, to)| ui.node_link(id, from, to) }
  # end
  # changes.unlinked.each { |id| links.delete(id) }
  # ```
  def node_editor(id : String, view : NodeView, *, width : Size | Number? = nil,
                  height : Size | Number? = nil, zoom : Range = 0.25..2, grid : Bool = true,
                  minimap : Bool = false, plain : Bool = false, &) : NodeChanges
    min, max = slider_bounds(zoom)
    positive(min)
    linked = [] of {Int32, Int32}
    unlinked = [] of Int32
    deleted = [] of Int32
    opts = LibCUI::NodeEditorOpts.new(width: extent(width), height: extent(height), min_zoom: min,
      max_zoom: max, no_grid: !grid, minimap: minimap, plain: plain)
    if LibCUI.node_editor_begin_ex(self, id, view, pointerof(opts))
      begin
        yield self
        first = second = 0
        while LibCUI.node_link_created(self, pointerof(first), pointerof(second))
          linked << {first, second}
        end
        while LibCUI.node_link_removed(self, pointerof(first))
          unlinked << first
        end
        while LibCUI.node_deleted(self, pointerof(first))
          deleted << first
        end
      ensure
        LibCUI.node_editor_end(self)
      end
    end
    NodeChanges.new(linked, unlinked, deleted)
  end

  # A node at *position* on the canvas of a `#node_editor`. Its block adds rows
  # with `#node_input`, `#node_output` and `#node_content`.
  def node(id : Int32, title : String, position : Vec2 | {Number, Number}, *, width : Number = 0,
           icon : Icon | String? = nil, &) : NodeState
    x, y = place(position)
    opts = LibCUI::NodeOpts.new(width: width.to_f32)
    opts.icon = glyph(icon)
    selected = LibCUI.node_begin_ex(self, id, pointerof(x), pointerof(y), cstr(title), pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.node_end(self)
    end
    NodeState.new(Vec2.new(x: x, y: y), selected)
  end

  private def place(position : Vec2 | Tuple) : {Float32, Float32}
    position.is_a?(Vec2) ? {position.x, position.y} : {position[0].to_f32, position[1].to_f32}
  end

  {% for side, about in {
                          input:  "A row of a `#node` with a pin on the left, for a link to end at.",
                          output: "A row of a `#node` with a pin on the right, for a link to start from.",
                        } %}
    # {{ about.id }}
    # *type* picks its color, and only pins of the same type link. 0 links to any.
    # Returns whether the pin has a link.
    def node_{{ side.id }}(pin : Int32, label : String, *, type : Int32 = 0) : Bool
      opts = LibCUI::PinOpts.new(type_: type)
      LibCUI.node_{{ side.id }}_ex(self, pin, cstr(label), pointerof(opts))
    end
  {% end %}

  # A row of a `#node` for other widgets.
  def node_content(&) : Nil
    LibCUI.node_content_begin(self)
    begin
      yield self
    ensure
      LibCUI.node_content_end(self)
    end
  end

  # A link between two pins of a `#node_editor`. Returns whether it is selected.
  def node_link(id : Int32, from : Int32, to : Int32) : Bool
    LibCUI.node_link(self, id, from, to)
  end

  # A canvas of `#board_item`s joined by `#board_link`s, for mind maps and
  # whiteboards. The block gets the changes to apply before it builds the items.
  # It does not run in a board inside another one.
  #
  # *snap* is the step of the grid that items land on. *drag_selects* selects
  # instead of panning when the empty canvas is dragged.
  #
  # ```
  # ui.board("map", view) do |changes|
  #   changes.deleted.each { |id| areas.delete(id) }
  #   areas.each do |id, area|
  #     areas[id] = ui.board_item(id, area) { ui.text("Idea") }
  #   end
  # end
  # ```
  def board(id : String, view : NodeView, *, width : Size | Number? = nil,
            height : Size | Number? = nil, zoom : Range = 0.1..4, snap : Number = 0,
            grid : Bool = true, minimap : Bool = false, drag_selects : Bool = false,
            read_only : Bool = false, connect : Bool = true, & : BoardChanges ->) : Nil
    min, max = slider_bounds(zoom)
    positive(min)
    opts = LibCUI::BoardOpts.new(width: extent(width), height: extent(height), min_zoom: min,
      max_zoom: max, snap: snap.to_f32, no_grid: !grid, minimap: minimap,
      drag_selects: drag_selects, read_only: read_only, no_connect: !connect)
    return unless LibCUI.board_begin_ex(self, id, view, pointerof(opts))
    begin
      yield board_changes
    ensure
      LibCUI.board_end(self)
    end
  end

  private def board_changes : BoardChanges
    changes = BoardChanges.new([] of Int32, [] of Int32, [] of {Int32, Int32}, [] of BoardPlace,
      [] of BoardPlace, [] of Int32)
    first = second = 0
    x = y = 0_f32
    while LibCUI.board_item_deleted(self, pointerof(first))
      changes.deleted << first
    end
    while LibCUI.board_link_removed(self, pointerof(first))
      changes.unlinked << first
    end
    while LibCUI.board_link_created(self, pointerof(first), pointerof(second))
      changes.linked << {first, second}
    end
    while LibCUI.board_link_dropped(self, pointerof(first), pointerof(x), pointerof(y))
      changes.dropped << BoardPlace.new(first, x, y)
    end
    while LibCUI.board_activated(self, pointerof(first), pointerof(x), pointerof(y))
      changes.activated << BoardPlace.new(found(first), x, y)
    end
    while LibCUI.board_label_changed(self, pointerof(first))
      changes.relabelled << first
    end
    changes
  end

  # An item of a `#board`, with *area* in canvas points. A height of 0 follows the
  # content. The block runs while the item is in view. Returns the area to keep for
  # the next frame.
  #
  # *fixed* items keep their size, and *locked* ones also stay in place.
  def board_item(id : Int32, area : Rect, *, tone : Tone = :neutral, fill : Color | Token? = nil,
                 border : Color | Token? = nil, border_width : Number = 0, radius : Number = 0,
                 pad : Number = 0, min_width : Number = 0, min_height : Number = 0,
                 fixed : Bool = false, locked : Bool = false, &) : Rect
    opts = LibCUI::BoardItemOpts.new(fill: paint(fill), tone: tone, border: paint(border),
      border_width: border_width.to_f32, radius: radius.to_f32, pad: pad.to_f32,
      min_width: min_width.to_f32, min_height: min_height.to_f32, fixed_size: fixed, locked: locked)
    if LibCUI.board_item_begin_ex(self, id, pointerof(area), pointerof(opts))
      begin
        yield self
      ensure
        LibCUI.board_item_end(self)
      end
    end
    area
  end

  # Is the item selected? Call it inside the `#board`.
  def board_selected?(id : Int32) : Bool
    LibCUI.board_selected(self, id)
  end

  # A line between two items of a `#board`. Returns whether it is selected.
  #
  # A *label* given as a `TextBuffer` can be edited in place.
  def board_link(id : Int32, from : Int32, to : Int32, *, label : (String | TextBuffer)? = nil,
                 path : BoardPath = :curve, dash : BoardDash = :solid, start_cap : BoardCap = :none,
                 end_cap : BoardCap = :none, width : Number = 0, tone : Tone = :neutral,
                 color : Color | Token? = nil) : Bool
    opts = LibCUI::BoardLinkOpts.new(path: path, dash: dash, start_cap: start_cap, end_cap: end_cap,
      width: width.to_f32, color: paint(color), tone: tone)
    case label
    in TextBuffer
      opts.label_edit = label.to_unsafe
      opts.label_cap = LibC::SizeT.new(label.capacity + 1)
    in String then opts.label = cstr(label)
    in Nil
    end
    LibCUI.board_link_ex(self, id, from, to, pointerof(opts))
  end

  # The context menu of the `#board` called *id*. Call it after the board, and fill
  # it like a `#menu`.
  def board_menu(id : String, & : BoardTarget ->) : Nil
    target = LibCUI::BoardTarget.new
    return unless LibCUI.board_menu_begin(self, id, pointerof(target))
    overlays.add_menu
    begin
      yield BoardTarget.new(found(target.item), found(target.link), target.x, target.y)
    ensure
      LibCUI.board_menu_end(self)
    end
  end
end
