module CUI
  # Keep a view instance across frames to preserve application state.
  abstract class View
    abstract def render(ui : Frame)
  end

  class Frame
    # Pass a stable key when repeating a view containing identical labels.
    def render(view : View, *, key : String | Int32? = nil)
      return view.render(self) unless key
      scope(key) { view.render(self) }
    end

    def scope(key : String | Int32, &)
      key.is_a?(String) ? LibCUI.push_id(self, key) : LibCUI.push_id_int(self, key)
      begin
        yield self
      ensure
        LibCUI.pop_id(self)
      end
    end

    def disabled(value : Bool = true, &)
      LibCUI.push_disabled(self, value)
      begin
        yield self
      ensure
        LibCUI.pop_disabled(self)
      end
    end

    def disabled?
      LibCUI.is_disabled(self)
    end

    def last_rect
      LibCUI.last_rect(self)
    end
  end
end
