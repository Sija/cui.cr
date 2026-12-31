module CUI
  alias ToolbarStyle = LibCUI::ToolbarStyle

  # A tab of `Frame#doc_tabs`. The title is also its identity: tell two tabs of
  # one name apart with a hidden key, such as `"main.cr##src"`. A *dirty* tab
  # has unsaved changes.
  record DocTab, title : String, icon : Icon | String? = nil,
    tooltip : String? = nil, dirty : Bool = false

  # What the user did with `Frame#doc_tabs`. *close* is the tab to close, and
  # *move* the old and new index of a dragged one. Both are yours to apply.
  record DocTabsResult, selected : Int32, close : Int32?, move : {Int32, Int32}? do
    # Applies the move or the close to *tabs*, and returns the index to select.
    def apply(tabs : Array) : Int32
      if move = @move
        tabs.insert(move[1], tabs.delete_at(move[0]))
      end
      return selected unless close = @close
      tabs.delete_at(close)
      index = close < selected ? selected - 1 : selected
      index.clamp(0, Math.max(tabs.size - 1, 0))
    end
  end
end

class CUI::Frame
  # The menus along the top of a window. Fill it with `#menu_bar_menu`.
  #
  # Alt or F10 focuses the bar, and Alt with a menu's letter opens the menu.
  #
  # ```
  # ui.menu_bar("menus") do
  #   ui.menu_bar_menu("File") do
  #     ui.menu_item("Open", shortcut: CUI.shortcut_label(:o, primary: true)) { open }
  #   end
  # end
  # ```
  def menu_bar(id : String, *, border : Bool = true, &) : Nil
    opts = LibCUI::MenuBarOpts.new(no_border: !border)
    LibCUI.menu_bar_begin(self, id, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.menu_bar_end(self)
    end
  end

  # A menu of the enclosing `#menu_bar`, whose block runs while it is open. Fill
  # it like a `#menu`. *mnemonic* is the letter that opens it with Alt, by
  # default the first of the label.
  def menu_bar_menu(label : String, *, mnemonic : Char? = nil, width : Number = 0,
                    disabled : Bool = false, &) : Nil
    raise ArgumentError.new("Expected an ASCII letter or digit") if mnemonic && !mnemonic.ascii_alphanumeric?
    opts = LibCUI::MenuBarMenuOpts.new(mnemonic: mnemonic ? mnemonic.ord.to_u8 : 0_u8,
      width: width.to_f32, disabled: disabled)
    return unless LibCUI.menu_bar_menu_begin(self, label, pointerof(opts))
    overlays.add_menu
    begin
      yield self
    ensure
      LibCUI.menu_bar_menu_end(self)
    end
  end

  # A row of compact buttons. Those that do not fit move into a "more" menu.
  #
  # The `:grouped` style puts each `#toolbar_group` on a raised well, and
  # `:floating` is a pill for bars over content.
  def toolbar(id : String, *, style : ToolbarStyle = :plain, border : Bool = true, &) : Nil
    opts = LibCUI::ToolbarOpts.new(style: style, no_border: !border)
    LibCUI.toolbar_begin(self, id, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.toolbar_end(self)
    end
  end

  # Keeps the items in the block together.
  def toolbar_group(&) : Nil
    LibCUI.toolbar_group_begin(self)
    begin
      yield self
    ensure
      LibCUI.toolbar_group_end(self)
    end
  end

  # A button of a toolbar. It needs a *tooltip*, which is its name, or a *label*.
  # *flyout* marks a button that opens more options.
  activatable def toolbar_button(icon : Icon | String?, tooltip : String? = nil, *,
                                 label : String? = nil, shortcut : String? = nil,
                                 tone : Tone = :neutral, flyout : Bool = false,
                                 disabled : Bool = false) : Bool
    opts = tool_options(icon, tooltip, label, shortcut, tone, flyout, disabled)
    LibCUI.toolbar_button_ex(self, glyph(icon), pointerof(opts))
  end

  # A button that stays pressed. Returns the updated value.
  def toolbar_toggle(icon : Icon | String?, value : Bool, tooltip : String? = nil, *,
                     label : String? = nil, shortcut : String? = nil,
                     tone : Tone = :neutral, disabled : Bool = false) : Bool
    opts = tool_options(icon, tooltip, label, shortcut, tone, false, disabled)
    opts.toggle = pointerof(value)
    LibCUI.toolbar_button_ex(self, glyph(icon), pointerof(opts))
    value
  end

  # The main action at the end of a `:grouped` toolbar.
  activatable def toolbar_primary(icon : Icon | String?, tooltip : String? = nil, *,
                                  label : String? = nil, shortcut : String? = nil,
                                  disabled : Bool = false) : Bool
    opts = tool_options(icon, tooltip, label, shortcut, Tone::Neutral, false, disabled)
    LibCUI.toolbar_primary_ex(self, glyph(icon), pointerof(opts))
  end

  # Icons of which one is on. *items* name them in the "more" menu. Returns the
  # index to keep for the next frame.
  choosable def toolbar_radio(id : String, items : Array(String), index : Int32 = 0, *,
                              icons : Enumerable) : Int32
    raise ArgumentError.new("Expected up to 32 items") if items.size > 32
    check_choice(items, index)
    opts = LibCUI::ToolbarRadioOpts.new(labels: kept_labels(items))
    LibCUI.toolbar_radio_ex(self, id, cstrs(icons, items.size), items.size, pointerof(index), pointerof(opts))
    index
  end

  # A picker that steps to its next choice on each click, such as a zoom level.
  # Returns the index to keep for the next frame.
  choosable def toolbar_cycle(id : String, items : Array(String), index : Int32 = 0, *,
                              tooltip : String? = nil, shortcut : String? = nil,
                              tone : Tone = :neutral, disabled : Bool = false) : Int32
    check_choice(items, index)
    opts = LibCUI::ToolOpts.new(tone: tone, disabled: disabled)
    opts.tooltip = cstr(tooltip)
    opts.shortcut = cstr(shortcut)
    LibCUI.toolbar_cycle_ex(self, id, kept_labels(items), items.size, pointerof(index), pointerof(opts))
    index
  end

  def toolbar_separator : Nil
    LibCUI.toolbar_separator(self)
  end

  # Pushes the following items of a toolbar to its end.
  def toolbar_spacer : Nil
    LibCUI.toolbar_spacer(self)
  end

  # Marks the previous widget with a corner that says it opens more options.
  def flyout_mark : Nil
    LibCUI.flyout_mark(self)
  end

  private def tool_options(icon, tooltip, label, shortcut, tone, flyout, disabled)
    raise ArgumentError.new("Expected a tooltip or a label") unless tooltip || label
    opts = LibCUI::ToolOpts.new(tone: tone, flyout: flyout, disabled: disabled)
    opts.label = cstr(label)
    opts.tooltip = cstr(tooltip)
    opts.shortcut = cstr(shortcut)
    opts
  end

  # A thin bar along the bottom of a window. Items after a `#status_bar_spacer`
  # go to its end.
  #
  # ```
  # ui.status_bar("status") do
  #   ui.status_bar_text("Saved", icon: :check, tone: :success)
  #   ui.status_bar_spacer
  #   ui.status_bar_item("Ln 12, Col 4") { go_to_line.open }
  # end
  # ```
  def status_bar(id : String, *, border : Bool = true, &) : Nil
    opts = LibCUI::StatusBarOpts.new(no_border: !border)
    LibCUI.status_bar_begin(self, id, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.status_bar_end(self)
    end
  end

  # A message in a status bar. *tone* colors its icon.
  def status_bar_text(content : String, *, icon : Icon | String? = nil,
                      tone : Tone = :neutral, tooltip : String? = nil) : Nil
    opts = LibCUI::StatusItemOpts.new(tone: tone)
    opts.icon = glyph(icon)
    opts.tooltip = cstr(tooltip)
    LibCUI.status_bar_text_ex(self, content, pointerof(opts))
  end

  # A small clickable item of a status bar.
  activatable def status_bar_item(label : String, *, icon : Icon | String? = nil,
                                  tone : Tone = :neutral, tooltip : String? = nil,
                                  disabled : Bool = false) : Bool
    opts = LibCUI::StatusItemOpts.new(tone: tone, disabled: disabled)
    opts.icon = glyph(icon)
    opts.tooltip = cstr(tooltip)
    LibCUI.status_bar_item_ex(self, label, pointerof(opts))
  end

  # A small progress bar, from 0 to 1. `nil` shows that the end is unknown.
  def status_bar_progress(value : Number?, *, label : String? = nil, width : Number = 0) : Nil
    fraction = value ? unit_fraction(value) : 0_f32
    opts = LibCUI::StatusProgressOpts.new(indeterminate: value.nil?, width: width.to_f32)
    opts.label = cstr(label)
    LibCUI.status_bar_progress_ex(self, fraction, pointerof(opts))
  end

  def status_bar_spacer : Nil
    LibCUI.status_bar_spacer(self)
  end

  # The top row of a window opened with `custom_title_bar: true`. Its empty space
  # moves the window. It is 40 points high, so give its controls `size: :sm`.
  #
  # Where the system draws the title bar, it is a bar without window buttons.
  # Without *window_buttons* it is a part of the title bar over a sidebar.
  def title_bar(id : String, *, title : String? = nil, icon : Icon | String? = nil,
                border : Bool = true, window_buttons : Bool = true, &) : Nil
    opts = LibCUI::TitleBarOpts.new(no_border: !border, no_window_buttons: !window_buttons)
    opts.title = cstr(title)
    opts.icon = glyph(icon)
    LibCUI.title_bar_begin(self, id, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.title_bar_end(self)
    end
  end

  # The tabs of open documents, which can be closed and dragged. Returns what to
  # apply to your list.
  #
  # *shortcuts* answers Ctrl+Tab and Ctrl+W, or Command+W, in the whole window.
  #
  # ```
  # tabs = documents.map { |doc| CUI::DocTab.new(doc.name, dirty: doc.changed?) }
  # current = ui.doc_tabs("documents", tabs, current).apply(documents)
  # ```
  def doc_tabs(id : String, tabs : Array(DocTab), selected : Int32 = 0, *,
               shortcuts : Bool = false, closable : Bool = true,
               reorderable : Bool = true) : DocTabsResult
    check_choice(tabs, selected) unless tabs.empty?
    entries = tabs.map do |tab|
      LibCUI::DocTab.new(title: cstr(tab.title), icon: glyph(tab.icon),
        tooltip: cstr(tab.tooltip), dirty: tab.dirty)
    end
    opts = LibCUI::DocTabsOpts.new(shortcuts: shortcuts, no_close: !closable, no_reorder: !reorderable)
    result = LibCUI.doc_tabs_ex(self, id, entries, entries.size, pointerof(selected), pointerof(opts))
    DocTabsResult.new(selected, found(result.close),
      ({result.move_from, result.move_to} if result.move_from >= 0))
  end

  # A workspace of panels that the user resizes, stacks and drags around. Draw
  # every `#dock_panel` in the block, on every frame.
  #
  # *layout* is the first arrangement, in the format of `#dock_layout`. The *id*
  # ignores scopes, so it must be unique in the window.
  #
  # ```
  # ui.dockspace("main", layout: "dock1 h0.25([Files],[Editor])") do
  #   ui.dock_panel("Files", files_open) { draw_files }
  #   ui.dock_panel("Editor") { draw_editor }
  # end
  # ```
  def dockspace(id : String, *, layout : String? = nil, width : Size | Number? = nil,
                height : Size | Number? = nil, min_panel_width : Number = 0,
                min_panel_height : Number = 0, shortcuts : Bool = false, &) : Nil
    opts = LibCUI::DockspaceOpts.new(width: extent(width), height: extent(height),
      min_panel_width: min_panel_width.to_f32, min_panel_height: min_panel_height.to_f32,
      shortcuts: shortcuts)
    opts.layout = cstr(layout)
    LibCUI.dockspace_begin_ex(self, id, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.dockspace_end(self)
    end
  end

  # A panel of the enclosing `#dockspace`, whose block runs while its tab shows.
  # With a *state* the user can close it, and opening the state brings it back.
  # Titles are unique and take up to 63 bytes. A dockspace holds 48 panels.
  def dock_panel(title : String, state : Disclosure? = nil, *,
                 icon : Icon | String? = nil, dirty : Bool = false, &) : Nil
    raise ArgumentError.new("Expected a title of 1 to 63 bytes") unless 1 <= title.bytesize <= 63
    opts = LibCUI::DockPanelOpts.new(dirty: dirty)
    opts.icon = glyph(icon)
    open = state ? state.to_unsafe : Pointer(Bool).null
    return unless LibCUI.dock_panel_begin_ex(self, title, open, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.dock_panel_end(self)
    end
  end

  # The arrangement of a `#dockspace` as a line of text to save, or `nil` before
  # its first frame.
  def dock_layout(id : String) : String?
    size = LibCUI.dock_save(self, id, nil, LibC::SizeT.new(0))
    return if size.zero?
    String.new(size) do |buffer|
      LibCUI.dock_save(self, id, buffer, size + 1)
      {size, 0}
    end
  end

  # Restores what `#dock_layout` returned. Returns false, and changes nothing,
  # when the text is malformed.
  def restore_dock_layout(id : String, layout : String) : Bool
    LibCUI.dock_load(self, id, layout)
  end

  # Labelled rows for editing the properties of something. Fill it with
  # `#inspector_group` and `#prop`.
  #
  # ```
  # ui.inspector("layer") do
  #   open = ui.inspector_group("Layer", open) do
  #     opacity = ui.prop("Opacity", opacity, 0..100, suffix: "%")
  #     visible = ui.prop("Visible", visible)
  #   end
  # end
  # ```
  def inspector(id : String, *, width : Size | Number? = nil, label_width : Number = 0, &) : Nil
    opts = LibCUI::InspectorOpts.new(width: extent(width), label_width: label_width.to_f32)
    return unless LibCUI.inspector_begin_ex(self, id, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.inspector_end(self)
    end
  end

  # A folding group of an `#inspector`. Returns the open state to keep.
  def inspector_group(title : String, open : Bool, &) : Bool
    yield self if LibCUI.inspector_group(self, title, pointerof(open))
    open
  end

  # A group whose open state can also change inside its block.
  def inspector_group(title : String, state : Disclosure, &) : Nil
    yield self if LibCUI.inspector_group(self, title, state)
  end

  # A group that does not fold.
  def inspector_group(title : String, &) : Nil
    yield self if LibCUI.inspector_group(self, title, nil)
  end

  # The least and the greatest `Int32` that a `Float32` can hold.
  private INT_MIN = -2147483648_f32
  private INT_MAX =  2147483520_f32

  # A row that edits a number: drag it, type or use the arrow keys. Returns the
  # updated value. *bounds* is inclusive.
  def prop(label : String, value : Float32 | Float64, bounds : Range? = nil, *, step : Number = 0,
           format : String? = nil, suffix : String? = nil, tooltip : String? = nil,
           disabled : Bool = false)
    opts = prop_options(tooltip, disabled, bounds, step, format, suffix)
    current = original = value.to_f32
    LibCUI.prop_float_ex(self, label, pointerof(current), pointerof(opts))
    current == original ? value : value.class.new(current)
  end

  # A row that edits a whole number, as above. CUI edits it as a `Float32`, so one
  # beyond 16 777 216 moves in steps of more than 1.
  def prop(label : String, value : Int32, bounds : Range? = nil, *, step : Int32 = 1,
           suffix : String? = nil, tooltip : String? = nil, disabled : Bool = false) : Int32
    opts = prop_options(tooltip, disabled, bounds, step, nil, suffix)
    # CUI edits the value as a float, and rounding a bound up would overflow it.
    opts.min = opts.min.clamp(INT_MIN, INT_MAX)
    opts.max = opts.max.clamp(INT_MIN, INT_MAX)
    # Equal ones would count as "not set".
    raise ArgumentError.new("Expected bounds within Int32 that a Float32 can tell apart") if bounds && opts.min == opts.max
    LibCUI.prop_int_ex(self, label, pointerof(value), pointerof(opts))
    value
  end

  # A row that edits two to four numbers, such as a position. Returns the updated
  # values.
  def prop(label : String, value : StaticArray(Float32, N), bounds : Range? = nil, *,
           step : Number = 0, format : String? = nil, suffix : String? = nil,
           tooltip : String? = nil, disabled : Bool = false) : StaticArray(Float32, N) forall N
    {% raise "Expected 2 to 4 numbers" unless N >= 2 && N <= 4 %}
    opts = prop_options(tooltip, disabled, bounds, step, format, suffix)
    LibCUI.prop_vec_ex(self, label, value.to_unsafe, N, pointerof(opts))
    value
  end

  # A row with a switch, or a *checkbox*. Returns the updated value.
  def prop(label : String, value : Bool, *, checkbox : Bool = false,
           tooltip : String? = nil, disabled : Bool = false) : Bool
    opts = prop_options(tooltip, disabled)
    opts.checkbox = checkbox
    LibCUI.prop_bool_ex(self, label, pointerof(value), pointerof(opts))
    value
  end

  # A row that edits text in place. Returns true when it changed.
  def prop(label : String, buffer : TextBuffer, *, placeholder : String? = nil,
           tooltip : String? = nil, disabled : Bool = false) : Bool
    opts = prop_options(tooltip, disabled)
    opts.placeholder = cstr(placeholder)
    LibCUI.prop_text_ex(self, label, buffer, LibC::SizeT.new(buffer.capacity + 1), pointerof(opts))
  end

  # A row that picks a color.
  def prop(label : String, value : Color, *, tooltip : String? = nil, disabled : Bool = false) : Color
    opts = prop_options(tooltip, disabled)
    color = value.to_unsafe
    LibCUI.prop_color_ex(self, label, pointerof(color), pointerof(opts))
    note_prop_picker(label, :color)
    Color.new(color)
  end

  # A row that chooses from a list. Returns the index to keep for the next frame.
  choosable def prop_select(label : String, items : Array(String), index : Int32 = 0, *,
                            tooltip : String? = nil, disabled : Bool = false) : Int32
    pointers = choice_labels(items, index)
    opts = prop_options(tooltip, disabled)
    LibCUI.prop_enum_ex(self, label, pointers, pointers.size, pointerof(index), pointerof(opts))
    note_prop_picker(label, :select)
    index
  end

  private def prop_options(tooltip, disabled, bounds : Range? = nil, step = 0, format = nil, suffix = nil)
    opts = LibCUI::PropOpts.new(step: step.to_f32, disabled: disabled)
    if bounds
      opts.min, opts.max = slider_bounds(bounds)
    end
    opts.format = number_format(format)
    opts.suffix = cstr(suffix)
    opts.tooltip = cstr(tooltip)
    opts
  end
end
