module CUI
  # A command listed by `Frame#command_palette`. The shortcut is only a hint:
  # `CUI.shortcut_label` names its keys.
  record Command, title : String, icon : Icon | String? = nil,
    group : String? = nil, shortcut : String? = nil
end

class CUI::Frame
  # Opens a menu from a button. Fill it with `#menu_item`, `#menu_label` and
  # `#menu_separator`.
  #
  # ```
  # ui.menu("Options", icon: :settings) do
  #   ui.menu_item("Rename", shortcut: "F2") { rename }
  #   ui.menu_separator
  #   ui.menu_item("Delete", danger: true) { confirm.open }
  # end
  # ```
  def menu(label : String, *, icon : Icon | String? = nil, icon_only : Bool = false,
           variant : ButtonVariant = :default, placement : Placement = :bottom_start,
           width : Number = 0, &) : Nil
    opts = LibCUI::MenuOpts.new(icon_only: icon_only, variant: variant,
      placement: placement, width: width.to_f32)
    opts.icon = glyph(icon)
    return unless LibCUI.menu_begin(self, label, pointerof(opts))
    overlays.add_menu
    begin
      yield self
    ensure
      LibCUI.menu_end(self)
    end
  end

  # Opens a menu on a right click on the previous widget, which must react to
  # the pointer, such as a hoverable card.
  def context_menu(id : String, &) : Nil
    return unless LibCUI.context_menu_begin(self, id)
    overlays.add_menu
    begin
      yield self
    ensure
      LibCUI.context_menu_end(self)
    end
  end

  # A command in a menu. Returns true when chosen, which closes the menu.
  activatable def menu_item(label : String, *, icon : Icon | String? = nil,
                            shortcut : String? = nil, danger : Bool = false,
                            checked : Bool = false, disabled : Bool = false) : Bool
    opts = LibCUI::MenuItemOpts.new(danger: danger, checked: checked, disabled: disabled)
    opts.icon = glyph(icon)
    opts.shortcut = cstr(shortcut)
    LibCUI.menu_item_ex(self, label, pointerof(opts))
  end

  # A line between menu items.
  def menu_separator : Nil
    LibCUI.menu_separator(self)
  end

  # A title above menu items.
  def menu_label(title : String) : Nil
    LibCUI.menu_label(self, title)
  end

  # A floating panel anchored to the previous widget. Call it on every frame:
  # the block runs only while the popover is on screen.
  #
  # ```
  # ui.button("Filters") { ui.toggle_popover("filters") }
  # ui.popover("filters", width: 280) do
  #   active = ui.checkbox("Only active", active)
  # end
  # ```
  def popover(id : String, *, placement : Placement = :bottom_start, width : Number = 0,
              pad : Number? = nil, gap : Number? = nil, &) : Nil
    opts = LibCUI::PopoverOpts.new(placement: placement, width: width.to_f32,
      pad: explicit(pad), gap: explicit(gap))
    return unless LibCUI.popover_begin(self, id, pointerof(opts))
    overlays.add_menu
    begin
      yield self
    ensure
      LibCUI.popover_end(self)
    end
  end

  # Opens the popover called *id* in the current scope.
  def open_popover(id : String) : Nil
    LibCUI.popover_open(self, id)
  end

  # Closes the popover called *id*. Also works inside its own block.
  def close_popover(id : String) : Nil
    LibCUI.popover_close(self, id)
  end

  def toggle_popover(id : String) : Nil
    LibCUI.popover_toggle(self, id)
  end

  def popover_open?(id : String) : Bool
    LibCUI.popover_is_open(self, id)
  end

  # Attaches a tooltip to the previous widget, which must react to the pointer.
  # Buttons also take a *tooltip* option.
  def tooltip(message : String) : Nil
    LibCUI.tooltip(self, message)
  end

  # A modal window for a decision or a short form. Call it on every frame.
  #
  # Escape, the close button and a click outside close it. Without
  # *dismissible* only the close button and your code do; hide the button with
  # *close_button*. The block also runs during the closing animation.
  #
  # ```
  # ui.dialog("Delete project?", confirm, description: "This cannot be undone.") do
  #   ui.dialog_footer do
  #     ui.button("Cancel") { confirm.close }
  #     ui.button("Delete", variant: :danger) { delete; confirm.close }
  #   end
  # end
  # ```
  def dialog(title : String, state : Disclosure, *, description : String? = nil,
             width : Number = 440, dismissible : Bool = true, close_button : Bool = true,
             draggable : Bool = false, resizable : Bool = false, &) : Nil
    opts = LibCUI::DialogOpts.new(width: width.to_f32, persistent: !dismissible,
      no_close_button: !close_button, draggable: draggable, resizable: resizable)
    opts.description = cstr(description)
    overlays.add_dialog(state)
    return unless LibCUI.dialog_begin(self, title, state, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.dialog_end(self)
    end
  end

  # The row of buttons at the bottom of a `#dialog`.
  def dialog_footer(&)
    LibCUI.dialog_footer_begin(self)
    begin
      yield self
    ensure
      LibCUI.dialog_footer_end(self)
    end
  end

  # A panel that slides in from an edge, with scrolling content. *size* is its
  # width, or its height on the top and bottom. Call it on every frame.
  def sheet(title : String, state : Disclosure, *, side : Side = :right,
            size : Number = 400, description : String? = nil, &) : Nil
    opts = LibCUI::SheetOpts.new(side: side, size: size.to_f32)
    opts.description = cstr(description)
    overlays.add_dialog(state)
    return unless LibCUI.sheet_begin(self, title, state, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.sheet_end(self)
    end
  end

  # A search box over the app's commands. Returns the chosen command once and
  # closes. Keep commands of the same group next to each other.
  #
  # ```
  # palette.open if ui.shortcut?(:k, primary: true)
  # if command = ui.command_palette(palette, commands)
  #   run(command)
  # end
  # ```
  def command_palette(state : Disclosure, commands : Array(Command)) : Command?
    overlays.add_palette(state)
    entries = commands.map do |command|
      LibCUI::Command.new(title: cstr(command.title), icon: glyph(command.icon),
        group: cstr(command.group), shortcut: cstr(command.shortcut))
    end
    index = LibCUI.command_palette(self, state, entries, entries.size)
    commands[index] if index >= 0
  end

  # What is typed in the open command palette. Read it before
  # `#command_palette`, in the same scope.
  def command_palette_query : String
    String.new(LibCUI.command_palette_query(self))
  end
end
