module CUI
  # The keys held with another one. `CUI.modifiers` picks the ones of the platform.
  @[Flags]
  enum Modifiers
    Shift = LibCUI::Mod::Shift
    Ctrl  = LibCUI::Mod::Ctrl
    Alt   = LibCUI::Mod::Alt
    Super = LibCUI::Mod::Super
  end

  # The label of a shortcut, for the `shortcut` of a button, menu item or
  # `Command`, or for `Frame#kbd`. It takes the arguments of `Frame#shortcut?`
  # and names the keys as the platform does.
  #
  # ```
  # CUI.shortcut_label(:k, primary: true)              # => "Ctrl K", on macOS "Cmd K"
  # CUI.shortcut_label(:z, primary: true, shift: true) # => "Ctrl Shift Z", on macOS "Shift Cmd Z"
  # ```
  def self.shortcut_label(key : Key, *, primary : Bool = false, ctrl : Bool = false,
                          shift : Bool = false, alt : Bool = false, super_key : Bool = false) : String
    names = {% if flag?(:darwin) %}
              {"Ctrl": ctrl, "Opt": alt, "Shift": shift, "Cmd": super_key || primary}
            {% else %}
              {"Ctrl": ctrl || primary, "Win": super_key, "Alt": alt, "Shift": shift}
            {% end %}
    String.build do |io|
      names.each { |name, held| io << name << ' ' if held }
      io << String.new(LibCUI.key_name(key))
    end
  end

  # The modifiers for a `Shortcut`, `Context#key` and `Frame#keymap`. *primary* is
  # Command on macOS and Ctrl elsewhere.
  def self.modifiers(*, primary : Bool = false, ctrl : Bool = false, shift : Bool = false,
                     alt : Bool = false, super_key : Bool = false) : Modifiers
    {% if flag?(:darwin) %} super_key ||= primary {% else %} ctrl ||= primary {% end %}
    held = Modifiers::None
    held |= Modifiers::Ctrl if ctrl
    held |= Modifiers::Shift if shift
    held |= Modifiers::Alt if alt
    held |= Modifiers::Super if super_key
    held
  end
end

class CUI::Frame
  # Was the most recent widget under the pointer?
  def last_hovered? : Bool
    LibCUI.last_hovered(self)
  end

  # Was the key pressed since the last frame? Includes repeats of a held key.
  def key_pressed?(key : Key) : Bool
    LibCUI.key_pressed(self, key)
  end

  # Is the key held?
  def key_down?(key : Key) : Bool
    LibCUI.key_down(self, key)
  end

  # The modifier keys that are held, such as during a click that extends a
  # selection. The window only hears of them while it is active.
  def modifiers : Modifiers
    Modifiers.new(LibCUI.key_mods(self))
  end

  # Was the key pressed with exactly these modifiers?
  #
  # *primary* is Command on macOS and Ctrl elsewhere. *super_key* is always
  # Command or the Windows key. `CUI.shortcut_label` takes the same arguments
  # and returns the text to show.
  #
  # Also matches while the user types: check `#wants_keyboard?` first for a
  # shortcut that a text field could use.
  def shortcut?(key : Key, *, primary : Bool = false, ctrl : Bool = false,
                shift : Bool = false, alt : Bool = false, super_key : Bool = false) : Bool
    LibCUI.shortcut(self, CUI.modifiers(primary: primary, ctrl: ctrl, shift: shift, alt: alt, super_key: super_key).value, key)
  end

  # Is a text field using the keyboard?
  def wants_keyboard? : Bool
    LibCUI.wants_keyboard(self)
  end

  # Is the pointer over a widget or held by one?
  def wants_mouse? : Bool
    LibCUI.wants_mouse(self)
  end

  # The pointer's position in points.
  def mouse_position : Vec2
    LibCUI.mouse_pos(self)
  end

  def mouse_down?(button : MouseButton = :left) : Bool
    LibCUI.mouse_down(self, button)
  end

  # Was the button pressed since the last frame?
  def mouse_clicked?(button : MouseButton = :left) : Bool
    LibCUI.mouse_clicked(self, button)
  end

  # Moves the keyboard focus to the control called *id* in the current scope.
  # Suits text fields, whose id is their name.
  #
  # ```
  # ui.focus("search") if !ui.wants_keyboard? && ui.key_pressed?(:slash)
  # ui.search("search", query)
  # ```
  def focus(id : String) : Nil
    LibCUI.focus_id(self, self.id(id))
  end

  # Moves the keyboard focus to the control with an id, such as `#last_id` or
  # `SemanticsNode#id`.
  def focus(id : Id) : Nil
    LibCUI.focus_id(self, id)
  end

  # The control that has the keyboard focus, or `nil`.
  def focused_id : Id?
    id = LibCUI.focused_id(self)
    id unless id.zero?
  end

  # Does the control called *id* in the current scope have the keyboard focus?
  def focused?(id : String) : Bool
    focused?(self.id(id))
  end

  # Does the control with this id, such as `#last_id`, have the keyboard focus?
  def focused?(id : Id) : Bool
    focused_id == id
  end

  # Clears the keyboard focus.
  def blur : Nil
    LibCUI.focus_id(self, 0)
  end

  # Is the window the active one?
  def window_focused? : Bool
    LibCUI.window_focused(self)
  end

  # The text on the clipboard, or an empty string. Offscreen contexts have none.
  def clipboard : String
    String.new(LibCUI.get_clipboard_text(self))
  end

  def clipboard=(text : String)
    LibCUI.set_clipboard_text(self, text)
  end

  # Files dropped on the window since the last frame.
  def dropped_files : Array(Path)
    Array.new(LibCUI.dropped_file_count(self)) do |index|
      Path[String.new(LibCUI.dropped_file(self, index))]
    end
  end

  # Are files being dragged over the window?
  def file_drag_active? : Bool
    LibCUI.file_drag_active(self)
  end

  # Draws another frame right after this one.
  def request_redraw : Nil
    LibCUI.request_redraw(self)
  end

  # Draws a frame within *delay*, even without input. Frames otherwise come
  # only with input and animations, so call it on every frame for a clock or
  # for data you poll.
  def redraw_in(delay : Time::Span) : Nil
    raise ArgumentError.new("Expected a nonnegative delay") if delay.negative?
    LibCUI.request_wakeup(self, delay.total_seconds.to_f32)
  end

  # Time since the UI started.
  def time : Time::Span
    LibCUI.time(self).seconds
  end

  # Time since the last frame.
  def delta_time : Time::Span
    LibCUI.delta_time(self).seconds
  end

  def frame_count : UInt64
    LibCUI.frame_count(self)
  end
end
