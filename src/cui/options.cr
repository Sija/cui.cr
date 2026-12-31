# Conversions from Crystal options to the C structs, where zero means "not set".
class CUI::Frame
  # Tokens travel through the C API as colors with this marker.
  private TOKEN_GREEN = 0xC5_u8
  private TOKEN_BLUE  = 0x1D_u8

  # CUI reads some strings only when the frame ends, through pointers that the
  # garbage collector does not see. The frame's own memory lasts until then.
  private def cstr(text : String?) : UInt8*
    text ? LibCUI.frame_strdup(self, text) : Pointer(UInt8).null
  end

  private def glyph(icon : String?) : UInt8*
    cstr(icon)
  end

  # Icons are drawn on every frame, so this skips the string of `Icon#glyph`.
  private def glyph(icon : Icon) : UInt8*
    char = icon.value.chr
    # Comes zeroed, which ends the text.
    memory = LibCUI.frame_alloc(self, LibC::SizeT.new(char.bytesize + 1)).as(UInt8*)
    index = 0
    char.each_byte do |byte|
      memory[index] = byte
      index += 1
    end
    memory
  end

  # The name of an enum member as a label, such as "In review" for `InReview`.
  # Members have theirs written at compile time, unless the enum has its own `to_s`.
  private def member_label(member : T) : String forall T
    {% if T.methods.any? { |method| method.name == "to_s" } %}
      member.to_s.underscore.tr("_", " ").capitalize
    {% else %}
      case member
      {% for name in T.constants %}
        when T::{{ name }} then {{ name.stringify.underscore.gsub(/_/, " ").capitalize }}
      {% end %}
      else member.to_s.underscore.tr("_", " ").capitalize
      end
    {% end %}
  end

  private def paint(color : Color | Token?) : LibCUI::Color
    case color
    in Color
      # Without any opacity it would count as "not set", or even as a token.
      color = Color.new(color.r, color.g, color.b, 1) if color.a.zero?
      color.to_unsafe
    in Token then LibCUI::Color.new(r: color.value.to_u8, g: TOKEN_GREEN, b: TOKEN_BLUE)
    in Nil   then LibCUI::Color.new
    end
  end

  private def extent(size : Size | Number?) : Size
    case size
    when Size   then size
    when Number then CUI.px(size)
    else             Size.new
    end
  end

  # Keeps an explicit zero apart from "not set", where C would use its default.
  private def explicit(value : Number?) : Float32
    return 0_f32 unless value
    raise ArgumentError.new("Expected a nonnegative number") unless value >= 0
    Math.max(value.to_f32, 1e-6_f32)
  end

  # For options whose zero would silently become the default of C.
  private def positive(value : Number) : Number
    raise ArgumentError.new("Expected a positive number") unless value > 0
    value
  end

  # For fonts whose default is not the body, where the zero of `Font::Body` would mean "not set".
  private def style_font(font : Font?) : LibCUI::Font
    raise ArgumentError.new("Expected a font other than the body") if font.try(&.body?)
    font.try(&.value) || LibCUI::Font.zero
  end

  # Pointers to optional strings, such as the icons of tabs. C reads as many
  # entries as there are items, so the sizes must match.
  private def cstrs(texts : Enumerable?, size : Int32) : UInt8**
    return Pointer(UInt8*).null unless texts
    pointers = texts.map { |text| glyph(text) }.to_a
    raise ArgumentError.new("Expected #{size} entries, got #{pointers.size}") unless pointers.size == size
    pointers.to_unsafe
  end

  # Copies structs to the memory of the frame, for lists that CUI reads after the
  # call. Fill their strings with `cstr`.
  private def kept(entries : Array(T)) : T* forall T
    return Pointer(T).null if entries.empty?
    memory = LibCUI.frame_alloc(self, LibC::SizeT.new(sizeof(T) * entries.size)).as(T*)
    memory.copy_from(entries.to_unsafe, entries.size)
    memory
  end

  # The same for a list of strings.
  private def kept_labels(texts : Enumerable) : UInt8**
    kept(texts.map { |text| glyph(text) }.to_a)
  end

  # Indexes that C reports as -1 when there is none.
  private def found(index : Int32) : Int32?
    index if index >= 0
  end

  # Whole days of the calendar date, for differences between dates.
  private def day_number(time : Time) : Int32
    (Time.utc(*time.date).to_unix // 86_400).to_i
  end

  private def native_date(time : Time) : LibCUI::Date
    LibCUI::Date.new(year: time.year, month: time.month, day: time.day)
  end

  # The start of a day in *zone*.
  private def crystal_date(date : LibCUI::Date, zone : Time::Location) : Time
    on_clock(Time.utc(date.year, date.month, date.day), zone)
  end

  # Moves by the clock of *zone*, and keeps the zone of *time*.
  private def shift_time(time : Time, zone : Time::Location, days : Int32, minutes : Int32 = 0) : Time
    return time if days.zero? && minutes.zero?
    on_clock(wall_clock(time, zone).shift(days: days, minutes: minutes), zone).in(time.location)
  end

  # What the clock of *zone* shows at *time*, as a time in UTC.
  private def wall_clock(time : Time, zone : Time::Location) : Time
    time.in(zone).to_local_in(Time::Location::UTC)
  end

  # When the clock of *zone* shows the time that *wall* has in UTC. One that the
  # clock skips is as much after the change. Crystal can put it before the change
  # instead, which for a midnight is on the previous day.
  private def on_clock(wall : Time, zone : Time::Location) : Time
    time = wall.to_local_in(zone)
    behind = wall - wall_clock(time, zone)
    behind.positive? ? time + behind : time
  end

  # CUI passes one double to printf, so any other conversion reads garbage.
  private def number_format(format : String?) : UInt8*
    if format && !format.matches?(/\A(?:[^%]|%%)*%[-+ #0]*\d{0,3}(?:\.\d{0,2})?[aefgAEFG](?:[^%]|%%)*\z/)
      raise ArgumentError.new("Expected a format with one floating point conversion, such as %.1f")
    end
    cstr(format)
  end

  private def floats(values : Enumerable) : Array(Float32)
    values.map(&.to_f32).to_a
  end

  # Defines the method along with an overload that runs a block on activation.
  private macro activatable(method)
    {% options = method.splat_index || method.args.size %}
    {{ method }}

    # Runs the block on activation and returns the same Boolean. Takes the
    # options of the form without a block.
    def {{ method.name }}(
      {% for arg, index in method.args %}
        {% if index == options %} *, {% else %} {{ arg }}, {% end %}
      {% end %}
      &
    ) : Bool
      activated = self.{{ method.name }}(
        {% for arg, index in method.args %}
          {% if index < options %}
            {{ arg.internal_name }},
          {% elsif index > options %}
            {{ arg.name }}: {{ arg.internal_name }},
          {% end %}
        {% end %}
      )
      yield if activated
      activated
    end
  end

  # Defines a choice by index along with overloads that choose a value from a
  # list or an enum. *optional* choices also accept `nil` for "none yet".
  private macro choosable(method, optional = false)
    {% options = method.splat_index %}
    {{ method }}

    {% for type in optional ? %w[T Nil] : %w[T] %}
      # Chooses one of *items*, labelled by the block, and returns the item to
      # keep for the next frame. Takes the options of the index form.
      def {{ method.name }}(
        id : String, items : Indexable(T), value : {{ type.id }}, *,
        {% for arg, index in method.args %}
          {% if index > options %} {{ arg }}, {% end %}
        {% end %}
        & : T -> String
      ) : {{ type == "T" ? "T".id : "T?".id }} forall T
        labels = Array(String).new(items.size) { |index| yield items[index] }
        index = {{ optional ? "items.index(value)".id : "items.index(value) || raise ArgumentError.new(\"The value is not among the items\")".id }}
        chosen = self.{{ method.name }}(id, labels, index,
          {% for arg, index in method.args %}
            {% if index > options %} {{ arg.name }}: {{ arg.internal_name }}, {% end %}
          {% end %}
        )
        chosen && chosen != index ? items[chosen] : value
      end
    {% end %}

    # Chooses a member of the enum of *value*, labelled by the block. Takes the
    # options of the index form.
    def {{ method.name }}(
      id : String, value : Enum, *,
      {% for arg, index in method.args %}
        {% if index > options %} {{ arg }}, {% end %}
      {% end %}
      &
    )
      self.{{ method.name }}(id, value.class.values, value,
        {% for arg, index in method.args %}
          {% if index > options %} {{ arg.name }}: {{ arg.internal_name }}, {% end %}
        {% end %}
      ) { |member| yield member }
    end

    # Chooses a member of the enum of *value*, labelled by its name: `InReview`
    # is shown as "In review". Takes the options of the index form.
    def {{ method.name }}(
      id : String, value : Enum, *,
      {% for arg, index in method.args %}
        {% if index > options %} {{ arg }}, {% end %}
      {% end %}
    )
      self.{{ method.name }}(id, value,
        {% for arg, index in method.args %}
          {% if index > options %} {{ arg.name }}: {{ arg.internal_name }}, {% end %}
        {% end %}
      ) { |member| member_label(member) }
    end
  end
end
