lib LibCUI
  # Both are only in the source of CUI, not in its headers. The first one tells
  # whether a popup is open above what is being drawn.
  fun keys_covered = cui__keys_covered(ctx : Ctx*) : Bool
  fun close_all_popups = cui__close_all_popups(ctx : Ctx*) : Void
end

class CUI::FrameState
  # What is drawn above the rest of the window. Widgets tell of themselves in each
  # frame, so what a frame has not drawn yet counts as in the one before.
  getter overlays = Overlays.new

  # :nodoc:
  class Overlays
    # What one frame has drawn.
    private class Drawn
      getter dialogs = [] of Disclosure
      getter palettes = [] of Disclosure
      getter pickers = [] of Id
      # Those that a popup was open above, which may be their own.
      getter covered = [] of Id
      property? menu = false

      def clear : Nil
        dialogs.clear
        palettes.clear
        pickers.clear
        covered.clear
        self.menu = false
      end
    end

    @frame = 0_u64
    @now = Drawn.new
    @last = Drawn.new

    # Starts anew for each *frame*. The block closes all popups: that of a picker which
    # went away would stay open for CUI, and keep the keyboard for good.
    def at(frame : UInt64, & : ->) : self
      return self if frame == @frame
      # A frame without any call has drawn no picker.
      next_one = frame == @frame + 1
      gone = next_one ? !(@last.covered - @now.pickers).empty? : !@now.covered.empty?
      @last, @now = @now, @last
      @last.clear unless next_one
      @now.clear
      @frame = frame
      if gone
        yield
        @last.menu = false
        @last.covered.clear
      end
      self
    end

    def add_dialog(dialog : Disclosure) : Nil
      @now.dialogs << dialog
    end

    def add_palette(palette : Disclosure) : Nil
      @now.palettes << palette
    end

    def add_picker(id : Id, *, covered : Bool) : Nil
      @now.pickers << id
      return unless covered
      @now.covered << id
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
    FrameState[to_unsafe].overlays.at(frame_count) { LibCUI.close_all_popups(self) }
  end

  # Call it after a widget with a popup of its own that takes no block.
  private def note_picker(id : String) : Nil
    overlays.add_picker(self.id(id), covered: LibCUI.keys_covered(self))
  end
end
