module CUI
  alias CurveMode = LibCUI::CurveMode
  alias GradientTrack = LibCUI::GradientTrack
  alias TagStatus = LibCUI::TagStatus

  # A key of `Frame#curve_editor` and of a `TimelineTrack`. Keep keys sorted by *x*.
  #
  # *mode* shapes the segment after it. The handles are offsets from the key, and
  # count for `CurveMode::Free`.
  struct CurveKey
    getter x : Float32
    getter y : Float32
    getter mode : CurveMode
    # The handle towards the key before.
    getter handle_in : {Float32, Float32}
    # The handle towards the key after.
    getter handle_out : {Float32, Float32}

    def initialize(x : Number, y : Number, @mode : CurveMode = :smooth, *,
                   handle_in : {Number, Number} = {0, 0}, handle_out : {Number, Number} = {0, 0})
      @x = x.to_f32
      @y = y.to_f32
      @handle_in = handle_in.map(&.to_f32)
      @handle_out = handle_out.map(&.to_f32)
    end

    # :nodoc:
    def self.new(key : LibCUI::CurveKey)
      new(key.x, key.y, CurveMode.new(key.mode.to_i32), handle_in: {key.in_dx, key.in_dy},
        handle_out: {key.out_dx, key.out_dy})
    end

    # :nodoc:
    def to_unsafe
      LibCUI::CurveKey.new(x: x, y: y, in_dx: handle_in[0], in_dy: handle_in[1],
        out_dx: handle_out[0], out_dy: handle_out[1], mode: mode.value.to_u8)
    end
  end

  # A color at a *position* from 0 to 1. Keep stops sorted by position.
  struct GradientStop
    getter position : Float32
    getter color : Color

    def initialize(position : Number, @color : Color)
      @position = position.to_f32
    end

    # :nodoc:
    def to_unsafe
      LibCUI::GradientStop.new(pos: position, color: color)
    end
  end

  # The value of a curve at *x*, as `Frame#curve_editor` draws it.
  def self.curve_value(keys : Array(CurveKey), x : Number) : Float32
    LibCUI.curve_eval(keys.map(&.to_unsafe), keys.size, x.to_f32)
  end

  # The color of a gradient at a *position* from 0 to 1.
  def self.gradient_color(stops : Array(GradientStop), position : Number) : Color
    raise ArgumentError.new("Expected at least one stop") if stops.empty?
    Color.new(LibCUI.gradient_eval(stops.map(&.to_unsafe), stops.size, position.to_f32))
  end

  # The state to keep after `Frame#curve_editor`. *added* and *removed* are indexes
  # of keys, to update data beside them. *pointer* is the place on the curve under
  # the pointer.
  record CurveResult, keys : Array(CurveKey), selected : Int32?, changed : Bool, added : Int32?,
    removed : Int32?, pointer : Vec2?

  # The state to keep after `Frame#gradient_editor`.
  record GradientResult, stops : Array(GradientStop), selected : Int32?, changed : Bool,
    added : Int32?, removed : Int32?

  # The value to keep after a control with a button, and whether that was pressed.
  record WellResult(T), value : T, action : Bool

  # The state to keep after `Frame#palette_strip`. *shuffled* tells that its button
  # was pressed.
  record PaletteResult, colors : Array(Color), locked : Array(Bool), seed : UInt32, shuffled : Bool

  # The state to keep after `Frame#seed_field`.
  record SeedResult, seed : UInt32, locked : Bool, rolled : Bool

  # A choice of `Frame#aspect_picker`. The label is its ratio by default.
  record Aspect, width : Int32, height : Int32, label : String? = nil

  # The usual ratios of photos and videos, for `Frame#aspect_picker`.
  PHOTO_ASPECTS = [{1, 1}, {4, 5}, {3, 2}, {16, 9}, {9, 16}, {21, 9}].map { |(width, height)| Aspect.new(width, height) }
end

class CUI::Frame
  # A curve through keys, for easing and response. Drag keys and their handles,
  # double click to add one, and press Delete to remove the selected one. It has
  # from 2 up to *capacity* keys.
  #
  # ```
  # result = ui.curve_editor("ease", keys, selected)
  # keys, selected = result.keys, result.selected
  # height = CUI.curve_value(keys, time)
  # ```
  def curve_editor(id : String, keys : Array(CurveKey), selected : Int32? = nil, *,
                   x_range : Range = 0..1, y_range : Range = 0..1, x_label : String? = nil,
                   y_label : String? = nil, x_format : String? = nil, y_format : String? = nil,
                   snap : Bool = false, playhead : Number? = nil, capacity : Int32 = 64,
                   width : Size | Number? = nil, height : Number = 0) : CurveResult
    check_choice(keys, selected)
    raise ArgumentError.new("Expected up to #{capacity} keys") if keys.size > capacity
    x_min, x_max = slider_bounds(x_range)
    y_min, y_max = slider_bounds(y_range)
    index = selected || -1
    count = keys.size
    slots = roomy(keys.map(&.to_unsafe), capacity)
    opts = LibCUI::CurveOpts.new(x_min: x_min, x_max: x_max, y_min: y_min, y_max: y_max,
      width: extent(width), height: height.to_f32, selected: pointerof(index), snap: snap)
    opts.x_format = number_format(x_format)
    opts.y_format = number_format(y_format)
    opts.x_label = cstr(x_label)
    opts.y_label = cstr(y_label)
    if playhead
      opts.show_playhead = true
      opts.playhead = playhead.to_f32
    end
    result = LibCUI.curve_editor_ex(self, id, slots, pointerof(count), capacity, pointerof(opts))
    keys = Array.new(count) { |position| CurveKey.new(slots[position]) } if result.changed
    CurveResult.new(keys, found(index), result.changed, found(result.added), found(result.removed),
      result.hovered ? Vec2.new(x: result.hover_x, y: result.hover_y) : nil)
  end

  # Entries with room for C to add more.
  private def roomy(entries : Array(T), capacity : Int32) : T* forall T
    slots = LibCUI.frame_alloc(self, LibC::SizeT.new(sizeof(T) * capacity)).as(T*)
    slots.clear(capacity)
    slots.copy_from(entries.to_unsafe, entries.size)
    slots
  end

  # A ramp of colors with its stops. Click it to add a stop, drag one off to remove
  # it. It has from 2 up to *capacity* stops.
  #
  # ```
  # result = ui.gradient_editor("sky", stops, selected)
  # stops, selected = result.stops, result.selected
  # ```
  def gradient_editor(id : String, stops : Array(GradientStop), selected : Int32? = nil, *,
                      capacity : Int32 = 32, width : Size | Number? = nil,
                      height : Number = 0) : GradientResult
    check_choice(stops, selected)
    raise ArgumentError.new("Expected up to #{capacity} stops") if stops.size > capacity
    index = selected || -1
    count = stops.size
    slots = roomy(stops.map(&.to_unsafe), capacity)
    opts = LibCUI::GradientOpts.new(width: extent(width), height: height.to_f32, selected: pointerof(index))
    result = LibCUI.gradient_editor_ex(self, id, slots, pointerof(count), capacity, pointerof(opts))
    if result.changed
      stops = Array.new(count) { |i| GradientStop.new(slots[i].pos, Color.new(slots[i].color)) }
    end
    GradientResult.new(stops, found(index), result.changed, found(result.added), found(result.removed))
  end

  # A tinted label for a state, with its icon. Without a label it shows the name of
  # the state. `TagStatus::Custom` has only your *icon* and *tone*.
  #
  # A *removable* one is a button, which returns true when clicked. Give those that
  # share a label an *id*.
  activatable def status_tag(status : TagStatus, label : String? = nil, *, icon : Icon | String? = nil,
                             tone : Tone = :neutral, size : ControlSize = :md,
                             removable : Bool = false, id : String? = nil) : Bool
    opts = LibCUI::StatusTagOpts.new(size: size, removable: removable, tone: tone)
    opts.icon = glyph(icon)
    opts.id = cstr(id)
    LibCUI.status_tag_ex(self, cstr(label), status, pointerof(opts))
  end

  # A whole split into two named parts. *ratio* is the share of the first, from 0
  # to 1. Returns the one to keep for the next frame.
  def ratio_slider(first : String, second : String, ratio : Number, *, tone : Tone = :neutral,
                   step : Number = 0.01, disabled : Bool = false, width : Size | Number? = nil,
                   height : Number = 0) : Float32
    opts = LibCUI::RatioSliderOpts.new(tone: tone, step: positive(step).to_f32, height: height.to_f32,
      width: extent(width), disabled: disabled)
    slide(ratio, 0..1) do |value|
      LibCUI.ratio_slider_ex(self, cstr(first), cstr(second), value, pointerof(opts))
    end
  end

  # A slider over colors: a *track* of CUI, or your own *stops*. *color* is the one
  # that `GradientTrack::Opacity` fades in.
  #
  # *note* replaces the value beside the label. *tool* is the icon of a button after
  # the track, which sets `action` in the result. *plain* drops the panel around it.
  # The controls below share these options.
  #
  # ```
  # hue = ui.gradient_slider("Hue", hue, 0..360, swatch: true).value
  # ```
  def gradient_slider(label : String, value : Number, bounds : Range, *, track : GradientTrack = :hue,
                      stops : Array(GradientStop)? = nil, color : Color | Token? = nil, step : Number = 0,
                      format : String? = nil, note : String? = nil, swatch : Bool = false,
                      tool : Icon | String? = nil, tooltip : String? = nil, tool_on : Bool = false,
                      plain : Bool = false, disabled : Bool = false) : WellResult(Float32)
    opts = LibCUI::GradientSliderOpts.new(track: track, color: paint(color), step: step.to_f32,
      swatch: swatch, tool_on: tool_on, plain: plain, disabled: disabled)
    opts.format = number_format(format)
    opts.value = cstr(note)
    opts.tool = glyph(tool)
    opts.tool_tooltip = cstr(tooltip)
    if stops
      opts.stops = kept(stops.map(&.to_unsafe))
      opts.stop_count = stops.size
    end
    events = 0
    updated = slide(value, bounds) do |pointer, min, max|
      events = LibCUI.gradient_slider_ex(self, cstr(label), pointer, min, max, pointerof(opts))
    end
    WellResult.new(updated, events.bits_set?(LibCUI::WELL_ACTION))
  end

  # A slider with a dot for each whole number in *bounds*. *names* has one for each,
  # to show as the value.
  def step_slider(label : String, value : Int32, bounds : Range(Int32, Int32), *,
                  names : Array(String)? = nil, note : String? = nil, tool : Icon | String? = nil,
                  tooltip : String? = nil, tool_on : Bool = false, plain : Bool = false,
                  disabled : Bool = false) : WellResult(Int32)
    raise ArgumentError.new("Use inclusive bounds") if bounds.excludes_end?
    raise ArgumentError.new("Expected an increasing range") unless bounds.begin < bounds.end
    raise ArgumentError.new("Expected a value within the bounds") unless bounds.includes?(value)
    opts = LibCUI::StepSliderOpts.new(tool_on: tool_on, plain: plain, disabled: disabled)
    opts.labels = chart_labels(names, bounds.end - bounds.begin + 1)
    opts.value = cstr(note)
    opts.tool = glyph(tool)
    opts.tool_tooltip = cstr(tooltip)
    events = LibCUI.step_slider_ex(self, cstr(label), pointerof(value), bounds.begin, bounds.end, pointerof(opts))
    WellResult.new(value, events.bits_set?(LibCUI::WELL_ACTION))
  end

  # Up to 16 joined swatches, where a click locks a color. The button after them
  # recolors the others from *seed*.
  #
  # ```
  # palette = ui.palette_strip("Colors", palette.colors, palette.locked, palette.seed)
  # ```
  def palette_strip(label : String, colors : Array(Color), locked : Array(Bool), seed : UInt32, *,
                    shuffle : Bool = true, note : String? = nil, plain : Bool = false,
                    height : Number = 0) : PaletteResult
    raise ArgumentError.new("Expected up to 16 colors") if colors.size > 16
    raise ArgumentError.new("Expected #{colors.size} locks, got #{locked.size}") unless locked.size == colors.size
    swatches = kept(colors.map(&.to_unsafe))
    locks = kept(locked)
    opts = LibCUI::PaletteStripOpts.new(seed: pointerof(seed), no_shuffle: !shuffle,
      height: height.to_f32, plain: plain)
    opts.value = cstr(note)
    events = LibCUI.palette_strip_ex(self, cstr(label), swatches, locks, colors.size, pointerof(opts))
    if events.bits_set?(LibCUI::WELL_CHANGED) || events.bits_set?(LibCUI::WELL_ACTION)
      locked = Array.new(colors.size) { |index| locks[index] }
      colors = Array.new(colors.size) { |index| Color.new(swatches[index]) }
    end
    PaletteResult.new(colors, locked, seed, events.bits_set?(LibCUI::WELL_ACTION))
  end

  # Ratios of width to height, drawn as rectangles. Returns the index to keep for
  # the next frame. *custom* adds a choice with that label, whose index is the
  # number of ratios.
  #
  # The size beside the label has a short side of *base* pixels; `nil` hides it.
  def aspect_picker(label : String, index : Int32, ratios : Array(Aspect) = PHOTO_ASPECTS, *, custom : String? = nil,
                    base : Int32? = 1080, note : String? = nil, plain : Bool = false) : Int32
    unless 0 <= index < ratios.size + (custom ? 1 : 0)
      raise ArgumentError.new("Invalid choice")
    end
    opts = LibCUI::AspectPickerOpts.new(count: ratios.size, custom: !custom.nil?, base: base ? positive(base) : -1, plain: plain)
    opts.ratios = kept(ratios.map do |ratio|
      LibCUI::Aspect.new(w: ratio.width, h: ratio.height, label: cstr(ratio.label))
    end)
    opts.custom_label = cstr(custom)
    opts.value = cstr(note)
    LibCUI.aspect_picker_ex(self, cstr(label), pointerof(index), pointerof(opts))
    index
  end

  # A few options beside the button of the action they are for.
  #
  # ```
  # result = ui.option_action("Save as", %w[PNG JPG], format, CUI::Icon::Download)
  # format = result.value
  # save(format) if result.action
  # ```
  def option_action(label : String, items : Array(String), index : Int32, icon : Icon | String, *,
                    tooltip : String? = nil, note : String? = nil, action_on : Bool = false,
                    action_disabled : Bool = false, plain : Bool = false) : WellResult(Int32)
    check_choice(items, index)
    opts = LibCUI::OptionActionOpts.new(action_on: action_on, action_disabled: action_disabled, plain: plain)
    opts.tooltip = cstr(tooltip)
    opts.value = cstr(note)
    events = LibCUI.option_action_ex(self, cstr(label), kept_labels(items), items.size, pointerof(index),
      glyph(icon), pointerof(opts))
    WellResult.new(index, events.bits_set?(LibCUI::WELL_ACTION))
  end

  # A random seed with buttons to roll a new one and to lock it.
  def seed_field(label : String, seed : UInt32, locked : Bool, *, note : String? = nil,
                 random_text : String? = nil, fixed_text : String? = nil, plain : Bool = false) : SeedResult
    opts = LibCUI::SeedFieldOpts.new(plain: plain)
    opts.value = cstr(note)
    opts.random_text = cstr(random_text)
    opts.fixed_text = cstr(fixed_text)
    events = LibCUI.seed_field_ex(self, cstr(label), pointerof(seed), pointerof(locked), pointerof(opts))
    SeedResult.new(seed, locked, events.bits_set?(LibCUI::WELL_ACTION))
  end
end
