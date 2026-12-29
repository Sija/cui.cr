module CUI
  # A reusable piece of UI. Keep an instance across frames to preserve its
  # state, and draw it with `Frame#render`.
  abstract class View
    abstract def render(ui : Frame)
  end

  class Frame
    # Draws a view. Pass a stable key when repeating views with the same labels.
    def render(view : View, *, key : String | Int32? = nil)
      return view.render(self) unless key
      scope(key) { view.render(self) }
    end

    # Widgets are told apart by their label or id. A scope keeps equal labels
    # apart, such as a Delete button on each row of a list.
    def scope(key : String | Int32, &)
      key.is_a?(String) ? LibCUI.push_id(self, key) : LibCUI.push_id_int(self, key)
      begin
        yield self
      ensure
        LibCUI.pop_id(self)
      end
    end

    # Greys out everything in the block and stops it from taking input.
    def disabled(value : Bool = true, &)
      LibCUI.push_disabled(self, value)
      begin
        yield self
      ensure
        LibCUI.pop_disabled(self)
      end
    end

    # Is the current position inside a disabled scope?
    def disabled? : Bool
      LibCUI.is_disabled(self)
    end

    # Makes clicks in the block act on press instead of release, or the reverse.
    # Suits transport buttons and piano keys, not destructive actions.
    def click_on_press(value : Bool = true, &)
      LibCUI.push_click_on_press(self, value)
      begin
        yield self
      ensure
        LibCUI.pop_click_on_press(self)
      end
    end

    # The identity of a widget or container called *name* in the current scope.
    def id(name : String) : Id
      LibCUI.make_id(self, name)
    end

    # The area of the most recent widget, from the latest finished layout.
    def last_rect : Rect
      LibCUI.last_rect(self)
    end

    # The area of a container drawn with this `id`, from the latest finished
    # layout. Its size is zero until then.
    def rect(id : Id) : Rect
      LibCUI.get_rect(self, id)
    end

    # :ditto:
    def rect(name : String) : Rect
      rect(id(name))
    end
  end
end
