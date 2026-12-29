module CUI
  # Text being edited. Reuse the instance across frames.
  # Capacity counts UTF-8 bytes, without the trailing NUL.
  class TextBuffer
    getter capacity : Int32
    @bytes : Bytes

    def initialize(value : String = "", *, @capacity : Int32 = 1024)
      raise ArgumentError.new("Invalid capacity") unless 0 < @capacity < Int32::MAX
      @bytes = Bytes.new(@capacity + 1)
      self.value = value
    end

    # Replaces the text. Raises `ArgumentError` when it does not fit.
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

    def to_s(io : IO) : Nil
      io << value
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

  # What happened in a text field during a frame.
  @[Flags]
  enum Edit
    Changed   = LibCUI::CHANGED
    Submitted = LibCUI::SUBMITTED
    Focused   = LibCUI::FOCUSED
    Blurred   = LibCUI::BLURRED
  end
end

class CUI::Frame
  # A single-line text field, submitted with Enter.
  #
  # Returns edit events. Read the updated text from `buffer.value`. An *error*
  # replaces the *hint* and marks the field. *badge* is a short text at the
  # trailing edge, tinted by *badge_tone*.
  #
  # *multiline* draws a `#textarea` instead, which has no icon, prefix, suffix,
  # size, password or clear button.
  #
  # ```
  # edit = ui.input("email", email, label: "Email", icon: :mail,
  #   error: ("Enter an email" if tried && email.empty?))
  # submit if edit.submitted?
  # ```
  def input(id : String, buffer : TextBuffer, *, multiline : Bool = false,
            label : String? = nil, placeholder : String? = nil,
            hint : String? = nil, error : String? = nil,
            icon : Icon | String? = nil, prefix : String? = nil, suffix : String? = nil,
            badge : String? = nil, badge_tone : Tone = :neutral,
            size : ControlSize = :md, width : Size | Number? = nil,
            autofocus : Bool = false, password : Bool = false, clearable : Bool = false,
            read_only : Bool = false, disabled : Bool = false) : Edit
    opts = input_options(label, placeholder, hint, error, badge, badge_tone, width, autofocus, read_only, disabled)
    opts.icon = glyph(icon)
    opts.prefix = cstr(prefix)
    opts.suffix = cstr(suffix)
    opts.size = size
    opts.password = password
    opts.clearable = clearable
    return edit_text(:textarea, id, buffer, opts) if multiline
    edit_text(:input, id, buffer, opts)
  end

  # A text field with a search icon and a clear button.
  def search(id : String, buffer : TextBuffer, *, label : String? = nil,
             placeholder : String? = nil, hint : String? = nil,
             badge : String? = nil, badge_tone : Tone = :neutral,
             size : ControlSize = :md, width : Size | Number? = nil,
             autofocus : Bool = false, disabled : Bool = false) : Edit
    opts = input_options(label, placeholder, hint, nil, badge, badge_tone, width, autofocus, false, disabled)
    opts.size = size
    edit_text(:search, id, buffer, opts)
  end

  # A multi-line text field that wraps and scrolls. Enter adds a line and
  # Ctrl+Enter submits, Command+Enter on macOS. *fill* takes the remaining height instead of *height*.
  def textarea(id : String, buffer : TextBuffer, *, height : Number = 96, fill : Bool = false,
               label : String? = nil, placeholder : String? = nil,
               hint : String? = nil, error : String? = nil,
               badge : String? = nil, badge_tone : Tone = :neutral,
               width : Size | Number? = nil, autofocus : Bool = false,
               read_only : Bool = false, disabled : Bool = false) : Edit
    raise ArgumentError.new("Expected a positive height") unless height > 0
    opts = input_options(label, placeholder, hint, error, badge, badge_tone, width, autofocus, read_only, disabled)
    opts.height = fill ? -1_f32 : height.to_f32
    edit_text(:textarea, id, buffer, opts)
  end

  private def input_options(label, placeholder, hint, error, badge, badge_tone, width, autofocus, read_only, disabled)
    opts = LibCUI::InputOpts.new(width: extent(width), autofocus: autofocus,
      read_only: read_only, disabled: disabled, badge_tone: badge_tone)
    opts.label = cstr(label)
    opts.placeholder = cstr(placeholder)
    opts.hint = cstr(hint)
    opts.error = cstr(error)
    opts.badge = cstr(badge)
    opts
  end

  private macro edit_text(kind, id, buffer, opts)
    %opts = {{ opts }}
    Edit.new(LibCUI.{{ kind.id }}_ex(self, {{ id }}, {{ buffer }},
      LibC::SizeT.new({{ buffer }}.capacity + 1), pointerof(%opts)))
  end

  # A field for a number, typed or stepped with buttons and arrow keys. Returns
  # the updated value in the type it was given.
  #
  # *bounds* is inclusive and can be open-ended, such as `0..`. *decimals* only
  # affects the display.
  def number(id : String, value : T, bounds : Range = nil.., *, step : Number = 1,
             decimals : Int32 = 0, label : String? = nil, suffix : String? = nil,
             width : Size | Number? = nil, disabled : Bool = false) : T forall T
    raise ArgumentError.new("Use inclusive bounds") if bounds.end && bounds.excludes_end?
    raise ArgumentError.new("Expected a positive step") unless step > 0
    min = bounds.begin.try(&.to_f64) || T::MIN.to_f64
    max = bounds.end.try(&.to_f64) || T::MAX.to_f64
    {% if T < Int %} min, max = min.ceil, max.floor {% end %}
    raise ArgumentError.new("Expected an increasing range") unless min <= max
    current = original = value.to_f64
    opts = LibCUI::NumberOpts.new(step: step.to_f64, decimals: decimals,
      disabled: disabled, width: extent(width))
    opts.label = cstr(label)
    opts.suffix = cstr(suffix)
    LibCUI.number_ex(self, id, pointerof(current), min, max, pointerof(opts))
    return value if current == original
    # The largest 64-bit integers round up to a double out of their range.
    return T::MAX if current >= T::MAX.to_f64
    return T::MIN if current <= T::MIN.to_f64
    {% if T < Int %} T.new(current.round) {% else %} T.new(current) {% end %}
  end

  # A swatch that opens a color picker, with a field to type or paste a hex
  # value such as `#7747ff` or `#74f`. Picked colors keep the given opacity.
  def color_picker(id : String, color : Color) : Color
    value = color.to_unsafe
    LibCUI.color_picker(self, id, pointerof(value))
    Color.new(value)
  end

  # Turns typed words into removable tags. Returns the updated tags, which is
  # the same array unless a tag was added or removed. Up to 64 tags show.
  def tag_input(id : String, tags : Array(String), *, label : String? = nil,
                placeholder : String? = nil, max : Int32 = 0,
                width : Size | Number? = nil) : Array(String)
    if tags.any? { |tag| tag.blank? || tag.includes?(',') || tag.includes?('\0') }
      raise ArgumentError.new("Tags cannot be blank or contain commas")
    end
    opts = LibCUI::TagOpts.new(max_tags: max, width: extent(width))
    opts.label = cstr(label)
    opts.placeholder = cstr(placeholder)
    # Tags live in one comma-separated buffer, with room for what is typed.
    text = tags.join(", ")
    buffer = TextBuffer.new(text, capacity: text.bytesize + 1024)
    changed = LibCUI.tag_input_ex(self, id, buffer, LibC::SizeT.new(buffer.capacity + 1), pointerof(opts))
    return tags unless changed
    buffer.value.split(',').map(&.strip).reject(&.empty?)
  end

  # A row of boxes for a verification code of up to 12 letters and digits.
  # Returns true once, when the code is complete.
  def one_time_code(id : String, buffer : TextBuffer, length : Int32 = 6) : Bool
    unless 1 <= length <= 12 && length <= buffer.capacity
      raise ArgumentError.new("Expected a length up to 12 that fits the buffer")
    end
    LibCUI.otp_input(self, id, buffer, length)
  end

  # Draws the strength of a password and returns its score, from 0 to 4.
  # It checks length and character classes, not common passwords.
  def password_strength(password : TextBuffer | String) : Int32
    LibCUI.password_strength(self, password)
  end

  # A field that opens a calendar. Returns midnight of the picked day, or the
  # given time when none is picked. `nil` shows *placeholder*.
  def date_picker(id : String, date : Time?, *, label : String? = nil,
                  placeholder : String? = nil, width : Size | Number? = nil)
    opts = LibCUI::DateOpts.new(width: extent(width))
    opts.label = cstr(label)
    opts.placeholder = cstr(placeholder)
    pick_date(date) { |value| LibCUI.date_picker_ex(self, id, value, pointerof(opts)) }
  end

  # An inline calendar. Returns midnight of the picked day, or the given time
  # when none is picked.
  def calendar(id : String, date : Time?)
    pick_date(date) { |value| LibCUI.calendar(self, id, value) }
  end

  private def pick_date(date : Time?, &)
    value = LibCUI::Date.new
    if date
      value = LibCUI::Date.new(year: date.year, month: date.month, day: date.day)
    end
    return date unless yield pointerof(value)
    Time.local(value.year, value.month, value.day, location: date.try(&.location) || Time::Location.local)
  end
end
