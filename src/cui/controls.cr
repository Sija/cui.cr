module CUI
  class Frame
    {% for kind in [:checkbox, :switch] %}
      # Returns the updated value, not a change flag.
      def {{ kind.id }}(label : String, value : Bool, *, disabled = false) : Bool
        opts = LibCUI::CheckOpts.new(disabled: disabled)
        LibCUI.{{ kind.id }}_ex(self, label, pointerof(value), pointerof(opts))
        value
      end
    {% end %}

    def radio(label : String, current : Int32, option : Int32) : Int32
      LibCUI.radio_ex(self, label, pointerof(current), option, nil)
      current
    end

    def slider(label : String, value : Number, bounds : Range, *, step : Number = 0) : Float32
      min, max = bounds.begin.to_f32, bounds.end.to_f32
      current = value.to_f32
      increment = step.to_f32
      raise ArgumentError.new("Use inclusive bounds") if bounds.excludes_end?
      unless min.finite? && max.finite? && min < max && min <= current <= max && increment.finite? && increment >= 0
        raise ArgumentError.new("Expected an inclusive slider range, in-range value and nonnegative step")
      end
      opts = LibCUI::SliderOpts.new(step: increment)
      LibCUI.slider_ex(self, label, pointerof(current), min, max, pointerof(opts))
      current
    end

    private def choice_labels(items : Array(String), index : Int32)
      raise ArgumentError.new("Invalid choice") unless 0 <= index < items.size
      items.map(&.to_unsafe)
    end

    def select(id : String, items : Array(String), index : Int32) : Int32
      pointers = choice_labels(items, index)
      LibCUI.select_ex(self, id, pointers, items.size, pointerof(index), nil)
      index
    end
  end
end
