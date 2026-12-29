module CUI
  # A column of `Frame#data_grid` and `Frame#tree_table`. *width* is the one it
  # starts with, in points.
  #
  # In a narrow grid, columns with a *priority* hide, the highest first.
  record GridColumn, title : String, width : Float64 | Int32 = 150, align : TextAlign = TextAlign::Start,
    sortable : Bool = false, resizable : Bool = true, priority : Int32 = 0,
    descending_first : Bool = false

  # What happened in `Frame#data_grid`: the row of the keyboard *cursor*, and a
  # *clicked* one.
  record GridResult, cursor : Int32?, clicked : Int32?

  # A field of `Filters`, with up to 32 options.
  record FilterField, name : String, options : Array(String), icon : Icon | String? = nil

  # The filters chosen in `Frame#filter_bar`. Keep the instance across frames.
  #
  # ```
  # filters = CUI::Filters.new([CUI::FilterField.new("Team", ["Design", "Docs"])])
  # ui.filter_bar("filters", filters)
  # rows = people.select { |person| filters.match?("Team", person.team) }
  # ```
  class Filters
    getter fields : Array(FilterField)
    # The text typed in the search field.
    getter search : TextBuffer

    # :nodoc:
    getter masks : Array(UInt32)

    def initialize(@fields : Array(FilterField), *, capacity : Int32 = 256)
      if @fields.size > 32 || @fields.any?(&.options.size.> 32)
        raise ArgumentError.new("Expected up to 32 fields with up to 32 options")
      end
      @search = TextBuffer.new(capacity: capacity)
      @masks = Array(UInt32).new(@fields.size, 0_u32)
    end

    # The chosen options of the field called *name*.
    def [](name : String) : Array(String)
      index = index(name)
      fields[index].options.each_with_index.select { |_, option| masks[index].bit(option) == 1 }.map(&.first).to_a
    end

    # Chooses options of the field called *name*.
    def []=(name : String, options : Array(String))
      index = index(name)
      masks[index] = options.reduce(0_u32) do |mask, option|
        place = fields[index].options.index(option) || raise ArgumentError.new("Unknown option: #{option}")
        mask | 1_u32 << place
      end
    end

    # Is *option* chosen, or none of the field called *name*?
    def match?(name : String, option : String) : Bool
      index = index(name)
      return true if masks[index].zero?
      place = fields[index].options.index(option)
      !place.nil? && masks[index].bit(place) == 1
    end

    # Clears the filters and the search.
    def clear : Nil
      masks.fill(0_u32)
      search.clear
    end

    private def index(name) : Int32
      fields.index(&.name.== name) || raise KeyError.new("Unknown filter: #{name}")
    end
  end
end

class CUI::Frame
  # A table for thousands of rows, with columns to resize and sort, and a
  # keyboard cursor. Yields the index of each visible row: fill it with
  # `#grid_cell` and `#grid_edit`.
  #
  # *selected* has a flag for each row, updated in place, and adds checkboxes.
  # Setting *cursor* to another row scrolls to it. See `TableSort` for *sort*.
  #
  # ```
  # ui.data_grid("people", columns, people.size, selected: selected, height: 420) do |row|
  #   ui.grid_cell(people[row].name)
  #   ui.grid_cell { ui.badge(people[row].team) }
  # end
  # ```
  def data_grid(id : String, columns : Array(GridColumn), count : Int32, *,
                selected : Array(Bool)? = nil, checkboxes : Bool = true, sort : TableSort? = nil,
                cursor : Int32? = nil, striped : Bool = false, row_height : Number = 40,
                width : Size | Number? = nil, height : Size | Number? = nil, & : Int32 ->) : GridResult
    raise ArgumentError.new("Expected a nonnegative count") if count < 0
    raise ArgumentError.new("Expected #{count} flags, got #{selected.size}") if selected && selected.size != count
    position = cursor || -1
    opts = LibCUI::GridOpts.new(width: extent(width), height: extent(height),
      row_height: positive(row_height).to_f32, striped: striped, cursor: pointerof(position),
      hide_checkboxes: !checkboxes)
    opts.selected = selected.to_unsafe if selected
    opts.sort = sort.to_unsafe if sort
    clicked = nil
    first = last = 0
    if LibCUI.data_grid_begin_ex(self, id, grid_columns(columns), columns.size, count,
         pointerof(first), pointerof(last), pointerof(opts))
      begin
        first.upto(last - 1) do |row|
          clicked = row if LibCUI.data_grid_row(self, row)
          yield row
        end
      ensure
        LibCUI.data_grid_end(self)
      end
    end
    GridResult.new(found(position), clicked)
  end

  # CUI reads the columns until the grid ends.
  private def grid_columns(columns : Array(GridColumn))
    raise ArgumentError.new("Expected at least one column") if columns.empty?
    kept(columns.map do |column|
      LibCUI::GridColumn.new(title: cstr(column.title), width: column.width.to_f32, align: column.align,
        sortable: column.sortable, fixed: !column.resizable, priority: column.priority,
        descending_first: column.descending_first)
    end)
  end

  # The next cell of a row of `#data_grid` or `#tree_table`, holding any widgets.
  def grid_cell(&) : Nil
    LibCUI.data_grid_cell(self)
    yield self
  end

  # The next cell, holding text.
  def grid_cell(content : String | Number) : Nil
    LibCUI.data_grid_cell_text(self, content.to_s)
  end

  # Text that a double click, or Enter on the cursor's row, edits in place. Use it
  # inside a `#grid_cell` block. Returns true when an edit is saved.
  def grid_edit(buffer : TextBuffer) : Bool
    LibCUI.data_grid_edit(self, buffer, LibC::SizeT.new(buffer.capacity + 1))
  end

  # An indented cell with a chevron, for a tree inside a `#table` or a
  # `#data_grid`. With *open*, it has children, and returns the open state to keep
  # for the next frame.
  def tree_cell(label : String, open : Bool? = nil, *, depth : Int32 = 0, icon : Icon | String? = nil) : Bool
    state = open || false
    LibCUI.tree_cell(self, label, depth, !open.nil?, pointerof(state), glyph(icon))
    state
  end

  # A search field and a chip for each active filter, updated in *filters*.
  # Returns true when anything changed.
  def filter_bar(id : String, filters : Filters, *, search : Bool = true) : Bool
    fields = kept(filters.fields.map do |field|
      LibCUI::FilterField.new(name: cstr(field.name), icon: glyph(field.icon),
        options: kept_labels(field.options), option_count: field.options.size)
    end)
    buffer = search ? filters.search.to_unsafe : Pointer(UInt8).null
    LibCUI.filter_bar(self, id, fields, filters.fields.size, filters.masks, buffer,
      LibC::SizeT.new(filters.search.capacity + 1))
  end
end
