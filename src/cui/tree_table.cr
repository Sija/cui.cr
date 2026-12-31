module CUI
  # Where dropped nodes go, next to the target.
  enum TreePlace
    Before = LibCUI::TREE_DROP_BEFORE
    Inside = LibCUI::TREE_DROP_INSIDE
    After  = LibCUI::TREE_DROP_AFTER
  end

  # Nodes dropped in `Frame#tree_table`, to pass to `Tree#move`.
  record TreeDrop, nodes : Array(Int32), target : Int32, place : TreePlace

  # What happened in `Frame#tree_table` during a frame.
  #
  # *load* lists opened nodes without children: add them, now or later, and call
  # `Tree#loaded`.
  record TreeEvents, cursor : Int32?, activated : Int32?, expanded : Int32?, collapsed : Int32?,
    load : Array(Int32), selection_changed : Bool, sort_changed : Bool, drop : TreeDrop?

  # The nodes of `Frame#tree_table`. Keep the instance across frames.
  #
  # Nodes are numbered from zero, in the order they are added, so a parallel array
  # can hold your data. Add and clear them outside the block of the table.
  #
  # ```
  # tree = CUI::Tree.new
  # src = tree.add("src", folder: true, open: true)
  # tree.add("cui.cr", src)
  # ```
  class Tree
    @nodes = [] of LibCUI::TreeNode
    @names = [] of String
    @root = -1
    # The last child by its parent, or by -1 at the top, as far as known.
    @last = {} of Int32 => Int32
    @drawn = false

    def size : Int32
      @nodes.size
    end

    # Adds a node after the other children of *parent*, and returns its number. A
    # *folder* shows a chevron even without children.
    def add(name : String, parent : Int32? = nil, *, folder : Bool = false, open : Bool = false) : Int32
      check_not_drawn
      check(parent) if parent
      index = size
      flags = 0_u32
      flags |= LibCUI::TREE_HAS_CHILDREN if folder
      flags |= LibCUI::TREE_OPEN if open
      last = last_child(parent)
      @last[parent || -1] = index
      @nodes << LibCUI::TreeNode.new(parent: parent || -1, first_child: -1, next_sibling: -1, flags: flags)
      @names << name
      if last
        pointer(last).value.next_sibling = index
      elsif parent
        pointer(parent).value.first_child = index
        set(parent, LibCUI::TREE_HAS_CHILDREN, true)
      else
        @root = index
      end
      index
    end

    def clear : Nil
      check_not_drawn
      @last.clear
      @nodes.clear
      @names.clear
      @root = -1
    end

    def name(node : Int32) : String
      check(node)
      @names[node]
    end

    def rename(node : Int32, name : String) : Nil
      check(node)
      @names[node] = name
    end

    # The parent of a node, or `nil` at the top level.
    def parent(node : Int32) : Int32?
      check(node)
      parent = @nodes[node].parent
      parent if parent >= 0
    end

    # The children of a node, or the top level nodes.
    def children(node : Int32? = nil) : Array(Int32)
      check(node) if node
      found = [] of Int32
      child = node ? @nodes[node].first_child : @root
      while child >= 0
        found << child
        child = @nodes[child].next_sibling
      end
      found
    end

    def folder?(node : Int32) : Bool
      flag?(node, LibCUI::TREE_HAS_CHILDREN)
    end

    def open?(node : Int32) : Bool
      flag?(node, LibCUI::TREE_OPEN)
    end

    # Opens a node, or closes it.
    def open(node : Int32, value : Bool = true) : Nil
      set(node, LibCUI::TREE_OPEN, value)
    end

    def selected?(node : Int32) : Bool
      flag?(node, LibCUI::TREE_SELECTED)
    end

    def select(node : Int32, value : Bool = true) : Nil
      set(node, LibCUI::TREE_SELECTED, value)
    end

    # The selected nodes, by their numbers.
    def selected : Array(Int32)
      (0...size).select { |node| selected?(node) }
    end

    # Removes the spinner of a node that `TreeEvents#load` listed.
    def loaded(node : Int32) : Nil
      set(node, LibCUI::TREE_LOADING, false)
    end

    # Sorts the children of every node, keeping the order of equal ones.
    def sort(&compare : Int32, Int32 -> Int32) : Nil
      @last.clear
      relink(nil, compare)
      size.times { |node| relink(node, compare) }
    end

    private def relink(parent : Int32?, compare) : Nil
      siblings = children(parent)
      return if siblings.size < 2
      # `Array#sort` keeps the order of equal elements.
      siblings.sort!(&compare)
      siblings.each_with_index { |node, index| pointer(node).value.next_sibling = siblings[index + 1]? || -1 }
      if parent
        pointer(parent).value.first_child = siblings.first
      else
        @root = siblings.first
      end
    end

    # Moves nodes with all they contain. A target among them, or inside one, moves
    # nothing.
    def move(nodes : Array(Int32), target : Int32, place : TreePlace) : Nil
      nodes.each { |node| check(node) }
      check(target)
      @last.clear
      @root = LibCUI.tree_move(@nodes, size, @root, nodes, nodes.size, target, place.value)
      moved = place.inside? && nodes.any? { |node| parent(node) == target }
      set(target, LibCUI::TREE_HAS_CHILDREN, true) if moved
    end

    # :ditto:
    def move(drop : TreeDrop) : Nil
      move(drop.nodes, drop.target, drop.place)
    end

    # :nodoc:
    getter root

    # :nodoc:
    #
    # CUI holds a pointer to the nodes until the table ends, so they must not move.
    def draw(&)
      outer, @drawn = @drawn, true
      begin
        yield
      ensure
        @drawn = outer
      end
    end

    # :nodoc:
    def to_unsafe
      @nodes.to_unsafe
    end

    private def last_child(parent : Int32?) : Int32?
      @last[parent || -1]? || children(parent).last?
    end

    private def check_not_drawn : Nil
      raise Error.new("Cannot add or clear nodes while the tree is drawn") if @drawn
    end

    private def check(node) : Nil
      raise IndexError.new("Unknown node: #{node}") unless 0 <= node < size
    end

    private def pointer(node) : LibCUI::TreeNode*
      @nodes.to_unsafe + node
    end

    private def flag?(node, flag) : Bool
      check(node)
      @nodes[node].flags.bits_set?(flag)
    end

    private def set(node, flag, value) : Nil
      check(node)
      flags = pointer(node).value.flags
      pointer(node).value.flags = value ? flags | flag : flags & ~flag.to_u32
    end
  end
end

class CUI::Frame
  # What the callbacks of `#tree_table` need. An exception must not unwind the C
  # code that calls them.
  private class TreeCallbacks
    property error : Exception?

    def initialize(@tree : Tree, @can_drop : Proc(Int32, TreePlace, Bool)?)
    end

    def label(node : Int32) : UInt8*
      @tree.name(node).to_unsafe
    end

    def can_drop?(target : Int32, place : TreePlace) : Bool
      check = @can_drop
      check.nil? || check.call(target, place)
    rescue error
      @error = error
      false
    end
  end

  # A tree with columns, for thousands of nodes. Yields each visible node: draw its
  # `#tree_name` first, then a `#grid_cell` for each other column.
  #
  # Rows are selected as in a `#data_grid`. With *draggable* they are dragged to
  # other places: pass `events.drop` to `Tree#move`. *can_drop* can refuse a place.
  #
  # ```
  # events = ui.tree_table("files", columns, tree, cursor: cursor, draggable: true) do |node|
  #   ui.tree_name(tree.name(node), icon: :file)
  #   ui.grid_cell(sizes[node])
  # end
  # cursor = events.cursor
  # events.drop.try { |drop| tree.move(drop) }
  # events.load.each { |node| tree.loaded(node) }
  # ```
  def tree_table(id : String, columns : Array(GridColumn), tree : Tree, *,
                 cursor : Int32? = nil, sort : TableSort? = nil, guides : Bool = false,
                 draggable : Bool = false, can_drop : Proc(Int32, TreePlace, Bool)? = nil,
                 row_height : Number = 32, width : Size | Number? = nil,
                 height : Size | Number? = nil, & : Int32 ->) : TreeEvents
    position = cursor || -1
    callbacks = TreeCallbacks.new(tree, can_drop)
    opts = LibCUI::TreeTableOpts.new(width: extent(width), height: extent(height),
      row_height: positive(row_height).to_f32, root: Math.max(tree.root, 0), cursor: pointerof(position),
      guides: guides, draggable: draggable, user: callbacks.as(Void*))
    opts.label = ->(user : Void*, node : LibC::Int) { user.as(TreeCallbacks).label(node) }
    opts.can_drop = ->(user : Void*, target : LibC::Int, place : LibC::Int) {
      user.as(TreeCallbacks).can_drop?(target, TreePlace.new(place))
    }
    opts.sort = sort.to_unsafe if sort
    entries = grid_columns(columns)
    events = tree.draw do
      LibCUI.tree_table_begin_ex(self, id, entries, columns.size, tree, tree.size, pointerof(opts))
      begin
        while (node = LibCUI.tree_table_row(self)) >= 0
          yield node
        end
      ensure
        ended = LibCUI.tree_table_end(self)
      end
      ended
    end
    callbacks.error.try { |error| raise error }
    tree_events(position, events)
  end

  private def tree_events(cursor, events) : TreeEvents
    drop = if events.drop_count > 0
             TreeDrop.new(events.dropped.to_slice(events.drop_count).to_a, events.drop_target, TreePlace.new(events.drop_where))
           end
    TreeEvents.new(
      cursor: found(cursor),
      activated: found(events.activated),
      expanded: found(events.expanded),
      collapsed: found(events.collapsed),
      load: events.load_count > 0 ? events.load.to_slice(events.load_count).to_a : [] of Int32,
      selection_changed: events.selection_changed, sort_changed: events.sort_changed, drop: drop)
  end

  # The first cell of a row of `#tree_table`: the indentation, the chevron and the
  # name.
  def tree_name(name : String, *, icon : Icon | String? = nil) : Nil
    LibCUI.tree_table_name(self, name, glyph(icon))
  end

  # How deep the current row of a `#tree_table` is, from zero.
  def tree_depth : Int32
    LibCUI.tree_table_depth(self)
  end

  # A menu for the rows of the `#tree_table` called *id*, opened by a right click.
  # Call it after the table, on every frame. Yields the node, and is filled like a
  # `#menu`.
  def tree_menu(id : String, & : Int32 ->) : Nil
    node = -1
    return unless LibCUI.tree_table_menu_begin(self, id, pointerof(node))
    overlays.add_menu
    begin
      yield node
    ensure
      LibCUI.tree_table_menu_end(self)
    end
  end
end
