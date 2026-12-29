module CUI
  # A column of `Frame#table`. It takes a share of the free width by default.
  struct Column
    getter title : String
    getter width : Size
    getter align : TextAlign
    getter? sortable : Bool
    getter? descending_first : Bool

    # *descending_first* sorts high to low on the first click, as suits counts,
    # sizes and dates.
    def initialize(@title : String, *, width : Size | Number = CUI.grow,
                   @align : TextAlign = :start, @sortable : Bool = false,
                   @descending_first : Bool = false)
      @width = width.is_a?(Size) ? width : CUI.px(width)
    end
  end

  # The column a table is sorted by. Keep the instance across frames: clicks on
  # the headers update it, and you sort the rows.
  #
  # Clicks on a header go through both directions, then clear the sorting. Sort
  # a copy of the rows, so that their own order is there to return to.
  #
  # ```
  # rows = case sort.column
  #        when 0 then orders.sort_by(&.name)
  #        when 1 then orders.sort_by(&.amount)
  #        else        orders
  #        end
  # rows = rows.reverse if sort.descending?
  # ```
  class TableSort
    # *column* counts from zero. `nil` marks no column as sorted.
    #
    # Unless *clearable*, clicks on the headers only switch the direction, so
    # a sorted table stays sorted.
    def initialize(column : Int32? = nil, *, descending : Bool = false, clearable : Bool = true)
      @sort = LibCUI::TableSort.new(column: column || -1, descending: descending, clearable: clearable)
    end

    # The sorted column, or `nil` when the rows are to be shown in their own order.
    def column : Int32?
      @sort.column if @sort.column >= 0
    end

    def descending? : Bool
      @sort.descending
    end

    # Whether clicks on the headers can clear the sorting.
    def clearable? : Bool
      @sort.clearable
    end

    # Marks no column as sorted.
    def clear : Nil
      @sort.column = -1
      @sort.descending = false
    end

    # :nodoc:
    def to_unsafe
      pointerof(@sort)
    end
  end
end

class CUI::Frame
  # A surface that groups content. Always draws its contents. A *hoverable*
  # card returns true on activation, and needs an *id* to keep its state when
  # the widgets before it change.
  def card(*, id : String? = nil, hoverable : Bool = false, selected : Bool = false,
           muted : Bool = false, horizontal : Bool = false, wrap : Bool = false,
           gap : Number? = nil, pad : Number? = nil,
           pad_x : Number? = nil, pad_y : Number? = nil,
           width : Size | Number? = nil, height : Size | Number? = nil,
           min_width : Number = 0, max_width : Number = 0,
           align : Align = :default, &) : Bool
    opts = LibCUI::CardOpts.new(hoverable: hoverable, selected: selected, muted: muted,
      dir: horizontal ? LibCUI::Dir::Row : LibCUI::Dir::Column, wrap: wrap,
      gap: explicit(gap), pad: explicit(pad), pad_x: explicit(pad_x), pad_y: explicit(pad_y),
      width: extent(width), height: extent(height),
      min_width: min_width.to_f32, max_width: max_width.to_f32, align: align)
    opts.id = cstr(id)
    clicked = LibCUI.card_begin(self, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.card_end(self)
    end
    clicked
  end

  # A row with a title and a detail line. Returns true when clicked; pass
  # *selected* on every frame. *avatar* is a person's name, used in place of
  # the icon.
  activatable def list_item(title : String, *, subtitle : String? = nil,
                            trailing : String? = nil, icon : Icon | String? = nil,
                            avatar : String? = nil, selected : Bool = false) : Bool
    opts = LibCUI::ListItemOpts.new(selected: selected)
    opts.subtitle = cstr(subtitle)
    opts.trailing = cstr(trailing)
    opts.icon = glyph(icon)
    opts.avatar = cstr(avatar)
    LibCUI.list_item_ex(self, title, pointerof(opts))
  end

  # A branch of a tree, whose block runs while it is open. Returns the open
  # state to keep for the next frame.
  def tree(label : String, open : Bool, *, icon : Icon | String? = nil,
           selected : Bool = false, &) : Bool
    tree_branch(label, pointerof(open), icon, selected) { yield self }
    open
  end

  # A branch whose open state can also change inside its block.
  def tree(label : String, state : Disclosure, *, icon : Icon | String? = nil,
           selected : Bool = false, &) : Nil
    tree_branch(label, state.to_unsafe, icon, selected) { yield self }
  end

  private def tree_branch(label, open : Bool*, icon, selected, &) : Nil
    opts = LibCUI::TreeOpts.new(selected: selected)
    opts.icon = glyph(icon)
    return unless LibCUI.tree_begin(self, label, open, pointerof(opts))
    begin
      yield
    ensure
      LibCUI.tree_end(self)
    end
  end

  # An item of a tree without children. Returns true when clicked.
  activatable def tree_item(label : String, *, icon : Icon | String? = nil,
                            selected : Bool = false) : Bool
    opts = LibCUI::TreeOpts.new(leaf: true, selected: selected)
    opts.icon = glyph(icon)
    LibCUI.tree_begin(self, label, nil, pointerof(opts))
    LibCUI.tree_clicked(self)
  end

  # A section that folds under its header. The block runs while it is open or
  # closing. Returns the open state to keep for the next frame.
  def accordion(title : String, open : Bool, &) : Bool
    accordion_section(title, pointerof(open)) { yield self }
    open
  end

  # A section whose open state can also change inside its block.
  def accordion(title : String, state : Disclosure, &) : Nil
    accordion_section(title, state.to_unsafe) { yield self }
  end

  private def accordion_section(title, open : Bool*, &) : Nil
    return unless LibCUI.accordion_begin(self, title, open)
    begin
      yield
    ensure
      LibCUI.accordion_end(self)
    end
  end

  # Rows and columns of data. Fill it with `#table_row` and `#table_cell`.
  #
  # With a *height* the body scrolls under a fixed header. *plain* leaves out
  # the surface and border. Rows react to clicks when *selectable*.
  #
  # ```
  # ui.table("orders", columns, sort: sort, selectable: true) do
  #   orders.each do |order|
  #     clicked = ui.table_row(selected: order == selected) do
  #       ui.table_cell(order.name)
  #       ui.table_cell { ui.badge(order.status, tone: :success) }
  #     end
  #     selected = order if clicked
  #   end
  # end
  # ```
  def table(id : String, columns : Array(Column), *, sort : TableSort? = nil,
            height : Size | Number? = nil, striped : Bool = false,
            compact : Bool = false, selectable : Bool = false, plain : Bool = false, &) : Nil
    raise ArgumentError.new("Expected at least one column") if columns.empty?
    # CUI reads the columns until the table ends, from memory the garbage
    # collector does not scan. The frame's own memory outlives the table.
    size = LibC::SizeT.new(sizeof(LibCUI::TableColumn) * columns.size)
    entries = LibCUI.frame_alloc(self, size).as(LibCUI::TableColumn*)
    columns.each_with_index do |column, index|
      entries[index] = LibCUI::TableColumn.new(title: cstr(column.title),
        width: column.width, align: column.align,
        sortable: column.sortable?, descending_first: column.descending_first?)
    end
    opts = LibCUI::TableOpts.new(height: extent(height), striped: striped,
      compact: compact, selectable: selectable, plain: plain)
    opts.sort = sort.to_unsafe if sort
    LibCUI.table_begin_ex(self, id, entries, columns.size, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.table_end(self)
    end
  end

  # A row of the enclosing `#table`. Returns true when clicked.
  def table_row(*, selected : Bool = false, &) : Bool
    clicked = LibCUI.table_row(self, selected)
    yield self
    clicked
  end

  # A row that folds the rows after it: add them only while it is open. Returns
  # the open state to keep for the next frame.
  #
  # ```
  # open = ui.table_group_row(open) { ui.table_cell(group.name) }
  # group.rows.each { |row| draw(row) } if open
  # ```
  def table_group_row(open : Bool, *, disabled : Bool = false, &) : Bool
    opts = LibCUI::TableGroupRowOpts.new(disabled: disabled)
    LibCUI.table_group_row_ex(self, pointerof(open), pointerof(opts))
    yield self
    open
  end

  # The next cell of the current row, holding any widgets.
  def table_cell(&) : Nil
    LibCUI.table_cell(self)
    yield self
  end

  # The next cell of the current row, holding text.
  def table_cell(content : String | Number) : Nil
    LibCUI.table_cell_text(self, content.to_s)
  end

  # Scrolls the enclosing table just enough to show a row, counted from zero
  # without group rows. Call it when the selection changes.
  def table_reveal_row(index : Int32) : Nil
    LibCUI.table_reveal_row(self, index)
  end

  # A list whose rows are dragged into a new order. Yields the items of *order*,
  # such as indexes or database ids, and moves them in place. Returns true when
  # a drop changed the order.
  #
  # Items must be unique. Rows past the first 256 cannot be dragged.
  #
  # ```
  # save(order) if ui.reorderable("tasks", order) { |id| ui.text(tasks[id].title) }
  # ```
  def reorderable(id : String, order : Array(Int32), & : Int32 ->) : Bool
    # A copy keeps the native pointer valid if the block changes the array.
    rows = order.dup
    LibCUI.reorder_begin(self, id, rows, rows.size)
    begin
      # CUI applies a drop when the list begins, before drawing the rows.
      changed = rows != order
      order.replace(rows) if changed
      rows.each_with_index do |item, position|
        LibCUI.reorder_item_begin(self, position)
        begin
          yield item
        ensure
          LibCUI.reorder_item_end(self)
        end
      end
    ensure
      LibCUI.reorder_end(self)
    end
    changed
  end
end
