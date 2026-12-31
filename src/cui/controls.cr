module CUI
  # One option of `Frame#radio_cards`.
  record Choice, title : String, description : String? = nil,
    icon : Icon | String? = nil, badge : String? = nil
end

class CUI::Frame
  {% for kind, about in {
                          checkbox: "A box to tick, for a choice that is confirmed later.",
                          switch:   "An on/off switch, for a setting that applies at once.",
                        } %}
    # {{ about.id }}
    #
    # Returns the updated value, not a change flag.
    def {{ kind.id }}(label : String, value : Bool, *, description : String? = nil,
        {% if kind == "checkbox" %} indeterminate : Bool = false, {% end %}
        disabled : Bool = false) : Bool
      opts = LibCUI::CheckOpts.new(disabled: disabled)
      opts.description = cstr(description)
      {% if kind == "checkbox" %} opts.indeterminate = indeterminate {% end %}
      LibCUI.{{ kind.id }}_ex(self, label, pointerof(value), pointerof(opts))
      value
    end
  {% end %}

  # One option of several. Returns *option* when it is chosen and *current*
  # otherwise. The two can be any comparable values, such as enum members.
  #
  # ```
  # plan = ui.radio("Monthly", plan, Plan::Monthly)
  # plan = ui.radio("Yearly", plan, Plan::Yearly)
  # ```
  def radio(label : String, current, option, *, description : String? = nil,
            disabled : Bool = false)
    opts = LibCUI::CheckOpts.new(disabled: disabled)
    opts.description = cstr(description)
    selected = current == option ? 0 : -1
    changed = LibCUI.radio_ex(self, label, pointerof(selected), 0, pointerof(opts))
    changed ? option : current
  end

  # A column of radio buttons. Returns the index to keep for the next frame.
  # `nil` leaves all of them unselected.
  choosable(def radio_group(id : String, items : Array(String), index : Int32?, *,
                            disabled : Bool = false)
    selected = index || -1
    pointers = choice_labels(items, index)
    disabled(disabled) do
      LibCUI.radio_group(self, id, pointers, items.size, pointerof(selected))
    end
    picked(selected, index)
  end, optional: true)

  # One choice of a few, shown as cards with an explanation. Returns the index
  # to keep for the next frame. `nil` leaves all of them unselected.
  def radio_cards(id : String, choices : Array(Choice), index : Int32?, *,
                  columns : Int32 = 0)
    check_choice(choices, index)
    cards = choices.map do |choice|
      LibCUI::Choice.new(title: cstr(choice.title), description: cstr(choice.description),
        icon: glyph(choice.icon), badge: cstr(choice.badge))
    end
    opts = LibCUI::RadioCardsOpts.new(columns: columns)
    selected = index || -1
    LibCUI.radio_cards_ex(self, id, cards, cards.size, pointerof(selected), pointerof(opts))
    picked(selected, index)
  end

  # Picks a number by dragging. *bounds* is inclusive.
  #
  # *format* is a printf format for one floating point number, such as
  # `"%.1f dB"`, used by *show_value*.
  def slider(label : String, value : Number, bounds : Range, *, step : Number = 0,
             show_value : Bool = false, format : String? = nil, disabled : Bool = false,
             width : Size | Number? = nil) : Float32
    increment = step.to_f32
    raise ArgumentError.new("Expected a nonnegative step") unless increment.finite? && increment >= 0
    opts = LibCUI::SliderOpts.new(step: increment, show_value: show_value,
      format: number_format(format), disabled: disabled, width: extent(width))
    slide(value, bounds) { |current, min, max| LibCUI.slider_ex(self, label, current, min, max, pointerof(opts)) }
  end

  # Picks a range with two thumbs. Both ranges are inclusive.
  #
  # ```
  # price = ui.range_slider("Price", price, 0..500)
  # ```
  def range_slider(label : String, value : Range, bounds : Range) : Range(Float32, Float32)
    slide_range(value, bounds) { |low, high, min, max| LibCUI.range_slider(self, label, low, high, min, max) }
  end

  # Yields a pointer to the value, and the bounds, to a native slider.
  private def slide(value : Number, bounds : Range, &) : Float32
    min, max = slider_bounds(bounds)
    current = value.to_f32
    raise ArgumentError.new("Expected a value within the bounds") unless min <= current <= max
    yield pointerof(current), min, max
    moved(value.to_f32, current, min, max)
  end

  # The same for both ends of a range.
  private def slide_range(value : Range, bounds : Range, &) : Range(Float32, Float32)
    raise ArgumentError.new("Use inclusive bounds") if value.excludes_end?
    min, max = slider_bounds(bounds)
    low, high = value.begin.to_f32, value.end.to_f32
    raise ArgumentError.new("Expected a range within the bounds") unless min <= low <= high <= max
    yield pointerof(low), pointerof(high), min, max
    moved(value.begin.to_f32, low, min, max)..moved(value.end.to_f32, high, min, max)
  end

  # The native sliders convert the value to a fraction and back on every frame.
  # This keeps the rounding from changing a value that nobody touched, and from
  # passing the bounds.
  private def moved(from : Float32, to : Float32, min : Float32, max : Float32) : Float32
    rounding = 2 * Float32::EPSILON * {min.abs, max.abs, max - min}.max
    (to - from).abs <= rounding ? from : to.clamp(min, max)
  end

  private def slider_bounds(bounds : Range) : {Float32, Float32}
    raise ArgumentError.new("Use inclusive bounds") if bounds.excludes_end?
    min, max = bounds.begin.to_f32, bounds.end.to_f32
    unless min.finite? && max.finite? && min < max
      raise ArgumentError.new("Expected an increasing range")
    end
    {min, max}
  end

  # Picks from 0 to *max* stars, up to 16. Clicking the current value clears it.
  def rating(id : String, stars : Int32, max : Int32 = 5) : Int32
    unless 1 <= max <= 16 && 0 <= stars <= max
      raise ArgumentError.new("Expected up to 16 stars and a rating among them")
    end
    LibCUI.rating(self, id, pointerof(stars), max)
    stars
  end

  # A small toggle for filters and tags. Returns the updated value.
  def chip(label : String, selected : Bool, *, icon : Icon | String? = nil,
           disabled : Bool = false) : Bool
    opts = LibCUI::ChipOpts.new(disabled: disabled)
    opts.icon = glyph(icon)
    LibCUI.chip_ex(self, label, pointerof(selected), pointerof(opts))
    selected
  end

  # Two to five choices with one always selected, for views of the same content.
  # Returns the index to keep for the next frame.
  choosable def segmented(id : String, items : Array(String), index : Int32 = 0, *,
                          size : ControlSize = :md, full_width : Bool = false,
                          icons : Enumerable? = nil) : Int32
    pointers = choice_labels(items, index)
    opts = LibCUI::SegmentedOpts.new(size: size, full_width: full_width,
      icons: cstrs(icons, items.size))
    LibCUI.segmented_ex(self, id, pointers, items.size, pointerof(index), pointerof(opts))
    index
  end

  # Picks one item from a list that opens under the field. Returns the index to
  # keep for the next frame.
  #
  # `nil` means nothing is chosen, and shows *placeholder*. *searchable* adds a
  # filter to the list.
  #
  # ```
  # country = ui.select("country", countries, country, label: "Country", &.name)
  # ```
  choosable(def select(id : String, items : Array(String), index : Int32?, *,
                       label : String? = nil, placeholder : String? = nil,
                       searchable : Bool = false, disabled : Bool = false,
                       width : Size | Number? = nil,
                       icons : Enumerable? = nil)
    pointers = choice_labels(items, index)
    selected = index || -1
    opts = LibCUI::SelectOpts.new(searchable: searchable, disabled: disabled,
      width: extent(width), icons: cstrs(icons, items.size))
    opts.label = cstr(label)
    opts.placeholder = cstr(placeholder)
    LibCUI.select_ex(self, id, pointers, items.size, pointerof(selected), pointerof(opts))
    note_picker(id, :select)
    picked(selected, index)
  end, optional: true)

  # A choice that has been made stays made, so only an unmade one can be nil.
  private def picked(selected : Int32, index : Int32) : Int32
    selected
  end

  private def picked(selected : Int32, index : Nil) : Int32?
    found selected
  end

  # The native controls clamp or ignore a bad index, which would hide a bug.
  private def check_choice(items : Array, index : Int32?) : Nil
    return unless index
    raise ArgumentError.new("Invalid choice") unless 0 <= index < items.size
  end

  private def choice_labels(items : Array(String), index : Int32?) : Array(UInt8*)
    check_choice(items, index)
    items.map(&.to_unsafe)
  end
end
