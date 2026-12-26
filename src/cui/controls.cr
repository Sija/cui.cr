module CUI
  # Reuse across frames. Capacity excludes the trailing NUL.
  class TextBuffer
    getter capacity : Int32
    @bytes : Bytes

    def initialize(value : String = "", *, @capacity : Int32 = 1024)
      raise ArgumentError.new("Invalid capacity") unless 0 < @capacity < Int32::MAX
      @bytes = Bytes.new(@capacity + 1)
      self.value = value
    end

    def value=(text : String)
      if text.bytesize > capacity || text.includes?('\0')
        raise ArgumentError.new("Text exceeds capacity or contains NUL")
      end
      @bytes.copy_from(text.to_slice)
      @bytes[text.bytesize] = 0_u8
    end

    def value : String
      String.new(to_unsafe)
    end

    def empty? : Bool
      @bytes[0].zero?
    end

    # Reset the text without reallocating its storage.
    def clear : Nil
      @bytes[0] = 0_u8
    end

    def to_unsafe
      @bytes.to_unsafe
    end
  end

  @[Flags]
  enum Edit
    Changed   = LibCUI::CHANGED
    Submitted = LibCUI::SUBMITTED
    Focused   = LibCUI::FOCUSED
    Blurred   = LibCUI::BLURRED
  end

  class Frame
    # Returns edit events; read the updated string from `buffer.value`.
    def input(id : String, buffer : TextBuffer, *, multiline = false, autofocus = false,
              password = false, disabled = false, placeholder : String = "") : Edit
      opts = LibCUI::InputOpts.new(autofocus: autofocus, password: password,
        disabled: disabled, placeholder: placeholder)
      capacity = LibC::SizeT.new(buffer.capacity + 1)
      flags = if multiline
                LibCUI.textarea_ex(self, id, buffer, capacity, pointerof(opts))
              else
                LibCUI.input_ex(self, id, buffer, capacity, pointerof(opts))
              end
      Edit.new(flags)
    end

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

    # Returns the zero-based index to keep for the next frame.
    def tabs(id : String, items : Array(String), index : Int32 = 0, *,
             variant : LibCUI::TabsVariant = :underline, full_width : Bool = false) : Int32
      pointers = choice_labels(items, index)
      opts = LibCUI::TabsOpts.new(variant: variant, full_width: full_width)
      LibCUI.tabs_ex(self, id, pointers, items.size, pointerof(index), pointerof(opts))
      index
    end

    def select(id : String, items : Array(String), index : Int32) : Int32
      pointers = choice_labels(items, index)
      LibCUI.select_ex(self, id, pointers, items.size, pointerof(index), nil)
      index
    end

    def progress(value : Number)
      raise ArgumentError.new("Expected progress between 0 and 1") unless 0 <= value <= 1
      LibCUI.progress_ex(self, value.to_f32, nil)
    end
  end
end
