module CUI
  # Named values drawn by a chart. Without a color it takes the next one of the
  # theme's palette. Keep the instance while the values do not change.
  class Series
    getter name : String
    getter values : Array(Float32)
    getter color : Color | Token?

    def initialize(@name : String, values : Enumerable, *, @color : Color | Token? = nil)
      @values = values.map(&.to_f32).to_a
    end
  end

  # A line or point drawn over a chart, created by `.x`, `.y` or `.point`.
  #
  # Positions along x are indexes of points, or in the units of the chart's
  # *x_range*.
  struct Annotation
    protected def initialize(@kind : LibCUI::AnnotationKind, @x : Float64, @y : Float64,
                             @label : String?, @detail : String?, @accent : Bool,
                             @color : Color | Token?)
    end

    # A vertical line at *x*.
    def self.x(x : Number, label : String? = nil, *, detail : String? = nil,
               accent : Bool = false, color : Color | Token? = nil) : self
      new(:x, x.to_f64, 0.0, label, detail, accent, color)
    end

    # A horizontal line at *y*, such as a target.
    def self.y(y : Number, label : String? = nil, *, detail : String? = nil,
               accent : Bool = false, color : Color | Token? = nil) : self
      new(:y, 0.0, y.to_f64, label, detail, accent, color)
    end

    # A mark at one point.
    def self.point(x : Number, y : Number, label : String? = nil, *, detail : String? = nil,
                   accent : Bool = false, color : Color | Token? = nil) : self
      new(:point, x.to_f64, y.to_f64, label, detail, accent, color)
    end

    # :nodoc:
    getter kind, x, y, label, detail, accent, color
  end
end

class CUI::Frame
  {% for kind, about in {
                          line: "Lines over a shared axis, with a crosshair and values on hover.\n#\n# *area* fills the first series and *smooth* rounds the lines.",
                          bar:  "Bars grouped by point, or in one column when *stacked*.",
                        } %}
    # {{ about.id }}
    #
    # *labels* name the points along the x axis. *format* is a printf format
    # for one floating point number, such as `"$%.0fk"`. The y axis fits the
    # data unless *min* and *max* are set. *x_range* gives the first and last
    # point's position for annotations.
    #
    # ```
    # ui.{{ kind.id }}_chart("revenue", [CUI::Series.new("Sales", [3, 5, 4])], labels: %w[Jan Feb Mar])
    # ```
    def {{ kind.id }}_chart(id : String, series : Array(Series), *,
        labels : Array(String)? = nil, format : String? = nil,
        width : Size | Number | Nil = nil, height : Number = 220,
        {% if kind == "line" %} area : Bool = false, smooth : Bool = false, dither : Bool = false, {% end %}
        stacked : Bool = false, grid : Bool = true, legend : Bool = true,
        min : Number = 0, max : Number = 0, x_range : Range? = nil,
        annotations : Array(Annotation)? = nil) : Nil
      check_limits(min, max)
      entries = series.map do |line|
        LibCUI::Series.new(name: cstr(line.name), values: line.values.to_unsafe,
          count: line.values.size, color: paint(line.color))
      end
      opts = LibCUI::ChartOpts.new(width: extent(width), height: height.to_f32,
        format: number_format(format), stacked: stacked, no_grid: !grid, no_legend: !legend,
        min: min.to_f32, max: max.to_f32)
      {% if kind == "line" %}
        opts.area = area
        opts.smooth = smooth
        opts.dither = dither
      {% end %}
      if labels
        opts.labels = labels.map(&.to_unsafe)
        opts.label_count = labels.size
      end
      if x_range
        opts.x_min = x_range.begin.to_f64
        opts.x_max = x_range.end.to_f64
      end
      if annotations
        marks = annotations.map { |mark| native_annotation(mark) }
        opts.annotations = marks
        opts.annotation_count = marks.size
      end
      LibCUI.{{ kind.id }}_chart_ex(self, id, entries, entries.size, pointerof(opts))
    end
  {% end %}

  private def check_limits(min : Number, max : Number) : Nil
    raise ArgumentError.new("Expected max above min") if min > max
    return if min == max
    first, last = min.to_f32, max.to_f32
    raise ArgumentError.new("Expected finite limits") unless (last - first).finite?
    # CUI adds up to 7 steps between them as a `Float32`. Smaller steps than its
    # precision add nothing, so the chart would never end.
    least = Math.max(first.abs, last.abs) * Float32::EPSILON * 8
    raise ArgumentError.new("Expected limits further apart") if last - first < least
  end

  private def native_annotation(mark : Annotation) : LibCUI::ChartAnnotation
    LibCUI::ChartAnnotation.new(kind: mark.kind, x: mark.x, y: mark.y, label: cstr(mark.label),
      detail: cstr(mark.detail), accent: mark.accent, color: paint(mark.color))
  end

  # A ring of labelled shares. *slices* pairs labels with values, like a hash.
  # The middle shows the total, or the leading share when *format* has a `%%`.
  #
  # ```
  # ui.donut_chart("share", {"Chrome" => 64, "Safari" => 19}, format: "%.0f%%")
  # ```
  def donut_chart(id : String, slices : Enumerable, *, format : String? = nil,
                  legend : Bool = true, width : Size | Number? = nil,
                  height : Number = 180) : Nil
    pairs = slices.to_a
    values = pairs.map { |(_, value)| value.to_f32 }
    labels = pairs.map { |(label, _)| label.to_unsafe }
    opts = LibCUI::ChartOpts.new(width: extent(width), height: height.to_f32,
      format: number_format(format), no_legend: !legend)
    LibCUI.donut_chart_ex(self, id, values, labels, pairs.size, pointerof(opts))
  end

  # A small line without axes, for use beside a number.
  def sparkline(values : Enumerable, *, width : Size | Number = 120, height : Number = 32,
                color : Color | Token? = nil) : Nil
    points = floats(values)
    LibCUI.sparkline(self, points, points.size, extent(width), height.to_f32, paint(color))
  end
end
