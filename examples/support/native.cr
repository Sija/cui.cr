# The examples also show widgets that `CUI::Frame` has no methods for yet.
# `native` calls their C functions in the style of the methods:
#
# ```
# native ui.readout("PEAK", "95", unit: "MG", size: :sm)
#
# native ui.title_bar("title", title: "Notes") do
#   ui.spacer
# end
#
# step = native Step.new(title: "Build", done: true)
# ```
#
# Arguments after the positional ones fill in the options struct. A block runs
# between the `_begin` and `_end` functions. Widgets that close, such as menus,
# only run it while they are open.
# Each argument is converted to the C type it is for, so that symbols work for
# enums, icons and theme colors, and numbers for sizes. State that the widget
# changes is passed by `pointerof`.
#
# CUI reads some strings only when the frame ends, so the calls copy theirs to
# the memory of the frame, which the garbage collector leaves alone. A struct
# made on its own does so when it gets the *frame*.
macro native(call, frame = nil, &block)
  {% if call.name == "new" %}
    {% fields = LibCUI.resolve.constant(call.receiver.stringify).resolve.instance_vars
       (call.named_args || [] of Nil).each do |option|
         call.raise "LibCUI::#{call.receiver} has no '#{option.name}'" unless fields.any? { |field| field.name.stringify == option.name.stringify }
       end %}
    %struct = LibCUI::{{ call.receiver }}.new
    {% for field in fields %}
      {% for option in call.named_args || [] of Nil %}
        {% if option.name.stringify == field.name.stringify %}
          %struct.{{ option.name }} = native_value({{ option.value }}, {{ field.type.stringify }}, {{ frame }})
        {% end %}
      {% end %}
    {% end %}
    %struct
  {% else %}
    {% name = call.name.stringify
       body = call.block || block
       names = body ? [name + "_begin_ex", name + "_begin"] : [name + "_ex", name]
       function = names.map { |candidate| LibCUI.resolve.methods.find { |method| method.name == candidate } }.find { |method| method }
       call.raise "CUI has no function for '#{name.id}'" unless function
       types = function.stringify.gsub(/\A[^(]*\(/, "").gsub(/\) : [^)]*\)?\z/, "").split(", ")
       options = types.size == call.args.size + 2 ? types.last.gsub(/\A::Pointer\((.*)\)\z/, "\\1") : nil
       call.raise "expected #{types.size - 1} arguments for '#{function.name}', got #{call.args.size}" unless options || types.size == call.args.size + 1
       call.raise "'#{function.name}' has no options" if call.named_args && !options %}
    {% if options %}
      %options = native({{ options.id }}.new({% if call.named_args %}{{ call.named_args.splat }}{% end %}), {{ call.receiver }})
    {% end %}
    {% returns = function.return_type.stringify != "Void" && function.return_type.stringify != "Nil" %}
    {% if body && returns %} %result = {% end %}LibCUI.{{ function.name }}({{ call.receiver }},
      {% for arg, index in call.args %} native_value({{ arg }}, {{ types[index + 1] }}, {{ call.receiver }}), {% end %}
      {% if options %} pointerof(%options) {% end %})
    {% if body %}
      {% closable = %w[accordion board board_item board_menu context_menu dialog dock_panel expandable_card
           hover_card inspector menu menu_bar_menu popover reasoning sheet table tree tree_table_menu user_menu].includes?(name) %}
      {% if closable %} if %result {% end %}
      begin
        {{ body.body }}
      ensure
        LibCUI.{{ function.name.stringify.gsub(/_begin(_ex)?\z/, "_end").id }}({{ call.receiver }})
      end
      {% if closable %} end {% end %}
      {% if returns %} %result {% end %}
    {% end %}
  {% end %}
end

# :nodoc:
macro native_value(value, type, frame)
  {% type = type.gsub(/LibCUI::|\A::/, "") %}
  {% if type == "Pointer(UInt8)" %}
    Native.text({{ value.is_a?(SymbolLiteral) ? "CUI::Icon::#{value.id.stringify.camelcase.id}".id : value }}, {{ frame }})
  {% elsif type == "Pointer(Pointer(UInt8))" || type == "Pointer(::Pointer(UInt8))" %}
    Native.texts({{ value }}, {{ frame }})
  {% elsif type == "Color" %}
    Native.color({{ value }})
  {% elsif type == "Size" %}
    Native.size({{ value }})
  {% elsif type == "Float32" || type == "LibC::Float" %}
    ({{ value }}).to_f32
  {% elsif type == "UInt64" || type == "LibC::SizeT" %}
    ({{ value }}).to_u64
  {% elsif type == "Float64" || type == "LibC::Double" %}
    ({{ value }}).to_f64
  {% elsif type == "Int32" && value.is_a?(SymbolLiteral) %}
    CUI::Font::{{ value.id.stringify.camelcase.id }}.value
  {% elsif value.is_a?(SymbolLiteral) %}
    LibCUI::{{ type.id }}::{{ value.id.stringify.camelcase.id }}
  {% else %}
    {{ value }}
  {% end %}
end

# :nodoc:
module Native
  extend self

  def text(value : String, frame : CUI::Frame) : UInt8*
    LibCUI.frame_strdup(frame, value)
  end

  def text(value : String, frame : Nil) : UInt8*
    value.to_unsafe
  end

  def text(value : CUI::Icon, frame : CUI::Frame?) : UInt8*
    text(value.glyph, frame)
  end

  # Text that the widget edits stays where it is.
  def text(value : CUI::TextBuffer | Array(UInt8), frame : CUI::Frame?) : UInt8*
    value.to_unsafe
  end

  def text(value : UInt8*, frame : CUI::Frame?) : UInt8*
    value
  end

  def text(value : Nil, frame : CUI::Frame?) : UInt8*
    Pointer(UInt8).null
  end

  def texts(values : Enumerable, frame : CUI::Frame) : UInt8**
    pointers = texts(values.map { |value| text(value, frame) }, nil)
    kept = LibCUI.frame_alloc(frame, LibC::SizeT.new(sizeof(UInt8*) * values.size)).as(UInt8**)
    kept.copy_from(pointers, values.size)
  end

  def texts(values : Enumerable, frame : Nil) : UInt8**
    values.map { |value| text(value, nil) }.to_a.to_unsafe
  end

  def texts(values : Nil, frame : CUI::Frame?) : UInt8**
    Pointer(UInt8*).null
  end

  # Theme tokens travel as colors with this marker, like `CUI_TOKEN_COLOR`.
  def color(token : CUI::Token) : LibCUI::Color
    LibCUI::Color.new(r: token.value.to_u8, g: 0xC5_u8, b: 0x1D_u8)
  end

  def color(color : CUI::Color) : LibCUI::Color
    color.to_unsafe
  end

  def color(color : LibCUI::Color) : LibCUI::Color
    color
  end

  def color(color : Nil) : LibCUI::Color
    LibCUI::Color.new
  end

  def size(size : CUI::Size) : CUI::Size
    size
  end

  def size(points : Number) : CUI::Size
    CUI.px(points)
  end
end
