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
  end
end
