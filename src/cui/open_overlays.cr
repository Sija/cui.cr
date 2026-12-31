lib LibCUI
  # What CUI keeps for each popup. Both functions and this struct are only in the
  # source of CUI, not in its headers.
  struct Popup
    id : Id
    parent_layer : Id
    anchor : Id
    trigger : Id
    anchor_rect : Rect
    open : Bool
    at_mouse : Bool
    mouse : Vec2
    opened_frame : UInt64
    z : Int32
    last_frame : UInt64
    t : Float32
    # How far it has faded in, from 0 to 1.
    shown : Float32
    speed : Float32
  end

  fun popup_get = cui__popup_get(ctx : Ctx*, id : Id, create : Bool) : Popup*
  fun popup_set = cui__popup_set(ctx : Ctx*, id : Id, open : Bool) : Void
end

class CUI::FrameState
  # What is drawn above the rest of the window. Widgets tell of themselves in each
  # frame, so what a frame has not drawn yet counts as in the one before.
  getter overlays = Overlays.new

  # :nodoc:
  class Overlays
    # What CUI changes in the id of a picker to get that of its popup.
    enum Picker : UInt32
      Select         =  0x5E1E
      MultiSelect    =  0x3517
      Date           =  0xDA7E
      DateRange      =  0xDA7F
      Time           =  0x7177
      Color          = 0xC010E
      Model          =  0x30DE
      SplitButton    =  0x6557 # 0x5B17 ^ 0x3E40
      ConfirmPopover =       0
    end

    # What one frame has drawn.
    private class Drawn
      getter dialogs = [] of Disclosure
      getter palettes = [] of Disclosure
      # The popups of all pickers, and those of them that were open.
      getter pickers = [] of Id
      getter open_pickers = [] of Id
      property? menu = false

      def clear : Nil
        dialogs.clear
        palettes.clear
        pickers.clear
        open_pickers.clear
        self.menu = false
      end
    end

    @now = Drawn.new
    @last = Drawn.new

    # Call it before each frame. Yields the popups of the pickers that went away
    # while they were open. They would stay open for CUI, and keep the keyboard for
    # good.
    def next_frame(& : Id ->) : Nil
      gone = @last.open_pickers.reject { |popup| @now.pickers.includes?(popup) }
      @last, @now = @now, @last
      @now.clear
      gone.each { |popup| yield popup }
    end

    def add_dialog(dialog : Disclosure) : Nil
      @now.dialogs << dialog
    end

    def add_palette(palette : Disclosure) : Nil
      @now.palettes << palette
    end

    def add_picker(popup : Id, *, open : Bool) : Nil
      @now.pickers << popup
      return unless open
      @now.open_pickers << popup
      add_menu
    end

    def add_menu : Nil
      @now.menu = true
    end

    # Asks the dialogs themselves, as code can open and close them at any time.
    def dialog? : Bool
      {@now, @last}.any?(&.dialogs.any?(&.open?))
    end

    def palette? : Bool
      {@now, @last}.any?(&.palettes.any?(&.open?))
    end

    def menu? : Bool
      @now.menu? || @last.menu?
    end
  end
end

class CUI::Frame
  # Is a `#dialog`, `#sheet` or `#file_picker` open? It takes all input, so
  # shortcuts should not reach what is behind it.
  def dialog_open? : Bool
    overlays.dialog?
  end

  # Is a menu, a popover, or the list or calendar of a picker on screen? A menu
  # still is while it fades out.
  #
  # Leaves out the menus inside larger widgets, such as those of `#rich_editor`,
  # `#data_grid` and `#chat_composer`, and what takes no keys, such as a `#tooltip`
  # or a `#hover_card`.
  def menu_open? : Bool
    overlays.menu?
  end

  # Is a dialog, a menu or a `#command_palette` open? Check it before a shortcut
  # that they could use too.
  #
  # ```
  # delete if ui.shortcut?(:delete) && !ui.overlay_open? && !ui.wants_keyboard?
  # ```
  def overlay_open? : Bool
    dialog_open? || menu_open? || overlays.palette?
  end

  private def overlays : FrameState::Overlays
    FrameState[to_unsafe].overlays
  end

  # Call it after a widget with a popup of its own that takes no block.
  private def note_picker(id : String, kind : FrameState::Overlays::Picker) : Nil
    popup = self.id(id) ^ kind.value
    state = LibCUI.popup_get(self, popup, false)
    # It is still on screen while it fades out.
    open = !state.null? && (state.value.open || state.value.shown > 0)
    overlays.add_picker(popup, open: open)
  end

  # The row of an inspector scopes its editor, which has a name of its own.
  private def note_prop_picker(label : String, kind : FrameState::Overlays::Picker) : Nil
    scope(label) { note_picker("##v", kind) }
  end
end
