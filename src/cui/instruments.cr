module CUI
  alias AxisUnits = LibCUI::AxisUnits

  # Values of `Frame#dot_chart`. An *accent* series stands out.
  class DotSeries
    getter name : String?
    getter values : Array(Float32)
    getter? accent : Bool

    def initialize(values : Enumerable, name : String? = nil, *, @accent : Bool = false)
      @name = name
      @values = values.map(&.to_f32).to_a
    end
  end

  # What is under the pointer in `Frame#dot_chart`: the *index* of a point with its
  # *x* and its stacked *value*. *clicked* tells whether *x* was clicked.
  record DotChartResult, index : Int32?, x : Float64, value : Float32, clicked : Bool

  # The state to keep after `Frame#event_track`. *added* and *removed* are indexes.
  record EventTrackResult, times : Array(Float64), selected : Int32?, added : Int32?,
    removed : Int32?, dragging : Bool

  # :nodoc:
  #
  # Writes the labels of an axis with a block. An exception must not unwind the C
  # code that calls it.
  class AxisLabel
    CALLBACK = LibCUI::AxisLabelFn.new do |user, value, output, capacity|
      user.as(AxisLabel).write(value, output.to_slice(capacity.to_i32))
    end

    def initialize(@context : LibCUI::Ctx*, @label : Float64 -> String)
    end

    def write(value : Float64, output : Bytes) : Nil
      output[0] = 0_u8
      text = @label.call(value).to_slice
      size = Math.min(text.size, output.size - 1)
      # Does not cut a character apart.
      while 0 < size < text.size && (text[size] & 0xC0) == 0x80
        size -= 1
      end
      text[0, size].copy_to(output)
      output[size] = 0_u8
    rescue error
      output[0] = 0_u8
      FrameState[@context].fail(error)
    end
  end
end

class CUI::Frame
  # Columns of dots, lit up to each value. Series stack. *x_range* is what the first
  # and the last value stand for.
  #
  # With `AxisUnits::Hours`, 12.25 shows as 12:15. *x_label* and *value_label*
  # write their labels from a number instead.
  #
  # ```
  # ui.dot_chart("mg", [CUI::DotSeries.new(caffeine)], x_range: 6..30, units: :hours, unit: "mg")
  # ```
  def dot_chart(id : String, series : Array(DotSeries), *, x_range : Range? = nil, units : AxisUnits = :number,
                x_format : String? = nil, x_step : Number = 0, min : Number = 0, max : Number = 0,
                format : String? = nil, unit : String? = nil, pitch : Number = 0, grid : Bool = true,
                axis : Bool = true, readout : Bool = true, annotations : Array(Annotation)? = nil,
                x_label : (Float64 -> String)? = nil, value_label : (Float64 -> String)? = nil,
                width : Size | Number? = nil, height : Number = 0) : DotChartResult
    size = series.first?.try(&.values.size) || 0
    raise ArgumentError.new("Expected series of the same size") unless series.all?(&.values.size.== size)
    entries = series.map do |line|
      LibCUI::DotSeries.new(values: kept(line.values), name: cstr(line.name), accent: line.accent?)
    end
    opts = LibCUI::DotChartOpts.new(width: extent(width), height: height.to_f32, x_units: units,
      x_step: x_step.to_f64, min: min.to_f32, max: max.to_f32, pitch: pitch.to_f32, no_grid: !grid,
      no_axis: !axis, no_readout: !readout)
    opts.x_format = number_format(x_format)
    opts.format = number_format(format)
    opts.unit = cstr(unit)
    if x_range
      opts.x_min = x_range.begin.to_f64
      opts.x_max = x_range.end.to_f64
    end
    # Without a range the axis counts the values.
    check_axis(x_range ? opts.x_max - opts.x_min : size, x_step)
    if annotations
      opts.annotations = kept(annotations.map { |mark| native_annotation(mark) })
      opts.annotation_count = annotations.size
    end
    if x_label
      opts.x_label = AxisLabel::CALLBACK
      opts.x_label_user = axis_label(x_label)
    end
    if value_label
      opts.value_label = AxisLabel::CALLBACK
      opts.value_label_user = axis_label(value_label)
    end
    result = LibCUI.dot_chart_ex(self, id, kept(entries), entries.size, size, pointerof(opts))
    DotChartResult.new(found(result.hovered), result.x, result.value, result.clicked)
  end

  # CUI goes through every label, so a tiny step would freeze the window.
  private def check_axis(length : Number, step : Number) : Nil
    return unless step > 0 && length / step > 10_000
    raise ArgumentError.new("Expected a step for up to 10000 labels")
  end

  private def axis_label(label : Float64 -> String) : Void*
    writer = AxisLabel.new(to_unsafe, label).as(Void*)
    FrameState[to_unsafe].keep(writer)
    writer
  end

  # Moments on an axis, as dots to drag. A click adds one and a double click
  # removes it. They snap to multiples of *step*. *times* are sorted, up to
  # *capacity*.
  #
  # ```
  # result = ui.event_track("cups", cups, 6..30, selected, step: 0.25, units: :hours)
  # cups, selected = result.times, result.selected
  # ```
  def event_track(id : String, times : Array(Float64), bounds : Range, selected : Int32? = nil, *,
                  step : Number = 0, units : AxisUnits = :number, format : String? = nil,
                  label_step : Number = 0, add : Bool = true, remove : Bool = true, axis : Bool = true,
                  label : (Float64 -> String)? = nil, capacity : Int32 = 64,
                  width : Size | Number? = nil) : EventTrackResult
    check_choice(times, selected)
    slider_bounds(bounds)
    check_axis(bounds.end.to_f64 - bounds.begin.to_f64, label_step)
    raise ArgumentError.new("Expected up to #{capacity} times") if times.size > capacity
    index = selected || -1
    count = times.size
    slots = roomy(times, capacity)
    opts = LibCUI::EventTrackOpts.new(width: extent(width), step: step.to_f64, units: units,
      label_step: label_step.to_f64, selected: pointerof(index), no_add: !add, no_remove: !remove,
      no_axis: !axis)
    opts.format = number_format(format)
    if label
      opts.label = AxisLabel::CALLBACK
      opts.label_user = axis_label(label)
    end
    result = LibCUI.event_track_ex(self, id, slots, pointerof(count), capacity, bounds.begin.to_f64,
      bounds.end.to_f64, pointerof(opts))
    times = Array.new(count) { |i| slots[i] } if result.changed
    EventTrackResult.new(times, found(index), found(result.added), found(result.removed), result.dragging)
  end

  # One figure with its *label*, its *unit* and a line of *detail*.
  #
  # ```
  # ui.readout("LEFT AT 23:00", "54", unit: "MG")
  # ```
  def readout(label : String, value : String, *, unit : String? = nil, detail : String? = nil,
              size : ControlSize = :md, tone : Tone = :neutral, accent : Bool = false,
              align : TextAlign = :start, width : Size | Number? = nil) : Nil
    opts = LibCUI::ReadoutOpts.new(size: size, tone: tone, accent: accent, align: align, width: extent(width))
    opts.unit = cstr(unit)
    opts.detail = cstr(detail)
    LibCUI.readout_ex(self, cstr(label), cstr(value), pointerof(opts))
  end

  # Text in a font of 5 by 7 dots, which has glyphs for ASCII. *dim* shows the unlit
  # dots, and *marquee* scrolls text that does not fit.
  def dot_display(content : String, *, pitch : Number = 0, color : Color | Token? = nil,
                  accent : Bool = false, dim : Bool = true, marquee : Bool = false,
                  align : TextAlign = :start, width : Size | Number? = nil) : Nil
    opts = LibCUI::DotDisplayOpts.new(pitch: pitch.to_f32, color: paint(color), accent: accent,
      no_dim: !dim, marquee: marquee, align: align, width: extent(width))
    LibCUI.dot_display_ex(self, cstr(content), pointerof(opts))
  end
end
