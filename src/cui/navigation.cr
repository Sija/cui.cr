class CUI::Frame
  # Switches between views. Draws only the strip of tabs: show the content of
  # the selected tab yourself. Returns the index to keep for the next frame.
  #
  # *icons* and *badges* have one entry, or `nil`, per tab. Up to 32 tabs show.
  #
  # ```
  # page = ui.tabs("pages", page) # an enum member
  # ```
  choosable def tabs(id : String, items : Array(String), index : Int32 = 0, *,
                     variant : TabsVariant = :underline, size : ControlSize = :md,
                     full_width : Bool = false, icons : Enumerable? = nil,
                     badges : Enumerable? = nil) : Int32
    pointers = choice_labels(items, index)
    opts = LibCUI::TabsOpts.new(variant: variant, size: size, full_width: full_width,
      icons: cstrs(icons, items.size), badges: cstrs(badges, items.size))
    LibCUI.tabs_ex(self, id, pointers, items.size, pointerof(index), pointerof(opts))
    index
  end

  # An item of a sidebar. Returns true when clicked; pass *selected* on every
  # frame. Items of the same *group* share one gliding highlight.
  activatable def nav_item(label : String, *, icon : Icon | String? = nil,
                           badge : String? = nil, selected : Bool = false,
                           group : String? = nil) : Bool
    opts = LibCUI::NavOpts.new(selected: selected)
    opts.icon = glyph(icon)
    opts.badge = cstr(badge)
    opts.group = cstr(group)
    LibCUI.nav_item_ex(self, label, pointerof(opts))
  end

  # A title above a set of `#nav_item`s.
  def nav_section(title : String) : Nil
    LibCUI.nav_section(self, title)
  end

  # The path to the current page, which is the last item. Returns the index of
  # a clicked item.
  def breadcrumb(items : Array(String)) : Int32?
    index = LibCUI.breadcrumb(self, items.map(&.to_unsafe), items.size)
    index if index >= 0
  end

  # Buttons for the pages of a list. *page* counts from zero, while the buttons
  # show numbers from one. Returns the page to keep for the next frame. An empty
  # list has the single page zero.
  def pagination(id : String, page : Int32, count : Int32) : Int32
    raise ArgumentError.new("Expected a page below the count") unless 0 <= page < Math.max(count, 1)
    LibCUI.pagination(self, id, pointerof(page), count)
    page
  end

  # The steps of a process. Those before *current*, which counts from zero, are
  # marked done. Pass the number of steps to mark all of them.
  def stepper(steps : Array(String), current : Int32) : Nil
    raise ArgumentError.new("Invalid step") unless 0 <= current <= steps.size
    LibCUI.stepper(self, steps.map(&.to_unsafe), steps.size, current)
  end
end
