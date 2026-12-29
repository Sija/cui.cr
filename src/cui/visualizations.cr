module CUI
  alias GaugeStyle = LibCUI::GaugeStyle

  # A flow of `Frame#sankey` between two nodes, given by their indexes.
  record SankeyLink, from : Int32, to : Int32, value : Float64 | Int32

  # What was clicked in a `Frame#sankey`: the index of a *node* or of a *link*.
  record SankeyClick, node : Int32? = nil, link : Int32? = nil

  # A colored stretch of `Frame#radial_gauge`, from the one before up to *to*.
  # *name* shows while the value is in it.
  record GaugeBand, to : Float64 | Int32, tone : Tone, name : String? = nil

  # Points of `Frame#scatter_chart`, as pairs of x and y. With *sizes*, one per
  # point, they are bubbles.
  class ScatterSeries
    getter name : String
    getter points : Array(Vec2)
    getter sizes : Array(Float32)?
    getter color : Color | Token?

    def initialize(@name : String, points : Enumerable, *, sizes : Enumerable? = nil,
                   @color : Color | Token? = nil)
      @points = points.map { |(x, y)| Vec2.new(x: x.to_f32, y: y.to_f32) }.to_a
      @sizes = sizes.try(&.map(&.to_f32).to_a)
      if (all = @sizes) && all.size != @points.size
        raise ArgumentError.new("Expected #{@points.size} sizes, got #{all.size}")
      end
    end
  end

  # The prices of one period in a `Frame#candlestick`.
  struct Candle
    getter open : Float32
    getter high : Float32
    getter low : Float32
    getter close : Float32
    getter volume : Float32

    def initialize(open : Number, high : Number, low : Number, close : Number, volume : Number = 0)
      @open = open.to_f32
      @high = high.to_f32
      @low = low.to_f32
      @close = close.to_f32
      @volume = volume.to_f32
    end

    # :nodoc:
    def to_unsafe
      LibCUI::Candle.new(open: open, high: high, low: low, close: close, volume: volume)
    end
  end
end

# Charts that pair labels with values take *items* like a hash, as in
# `{"Rent" => 1200, "Food" => 400}`. Their *colors* are one per item, where `nil`
# keeps the color of the theme. They return the index of a clicked item.
class CUI::Frame
  # A grid of cells, darker for higher values. *rows* are lists of the same size.
  # Returns the row and the column of a clicked cell.
  def heatmap(id : String, rows : Indexable, *, row_labels : Array(String)? = nil,
              column_labels : Array(String)? = nil, cell : Number = 0, min : Number = 0,
              max : Number = 0, color : Color | Token? = nil, format : String? = nil,
              width : Size | Number? = nil) : {Int32, Int32}?
    columns = rows.empty? ? 0 : rows.first.size
    values = Array(Float32).new(rows.size * columns)
    rows.each do |row|
      raise ArgumentError.new("Expected rows of the same size") unless row.size == columns
      row.each { |value| values << value.to_f32 }
    end
    opts = LibCUI::HeatmapOpts.new(cell: cell.to_f32, min: min.to_f32, max: max.to_f32,
      color: paint(color), width: extent(width))
    opts.row_labels = chart_labels(row_labels, rows.size)
    opts.col_labels = chart_labels(column_labels, columns)
    opts.format = number_format(format)
    index = LibCUI.heatmap_ex(self, id, kept(values), rows.size, columns, pointerof(opts))
    index.divmod(columns) if index >= 0
  end

  # A cell per day from *start*, with the weeks as columns. Returns the index of a
  # clicked day.
  #
  # ```
  # ui.calendar_heatmap("commits", Time.local(2026, 1, 1), counts, unit: "commits")
  # ```
  def calendar_heatmap(id : String, start : Time, values : Enumerable, *, cell : Number = 0,
                       color : Color | Token? = nil, format : String? = nil,
                       unit : String? = nil) : Int32?
    days = floats(values)
    opts = LibCUI::CalendarHeatmapOpts.new(cell: cell.to_f32, color: paint(color))
    opts.format = number_format(format)
    opts.unit = cstr(unit)
    found LibCUI.calendar_heatmap_ex(self, id, native_date(start), kept(days), days.size, pointerof(opts))
  end

  # Tiles with areas in proportion to their values.
  def treemap(id : String, items : Enumerable, *, colors : Enumerable? = nil,
              format : String? = nil, width : Size | Number? = nil, height : Number = 0) : Int32?
    tiles(id, items, colors, format, width, height, Pointer(Int32).null)
  end

  # Tiles of which one can be selected. Returns the index to keep for the next
  # frame. A second click clears it.
  def treemap(id : String, items : Enumerable, selected : Int32?, *, colors : Enumerable? = nil,
              format : String? = nil, width : Size | Number? = nil, height : Number = 0) : Int32?
    index = selected || -1
    tiles(id, items, colors, format, width, height, pointerof(index))
    found index
  end

  private def tiles(id, items, colors, format, width, height, selected) : Int32?
    entries = shares(items, colors)
    opts = LibCUI::TreemapOpts.new(width: extent(width), height: height.to_f32, selected: selected)
    opts.format = number_format(format)
    found LibCUI.treemap_ex(self, id, kept(entries), entries.size, pointerof(opts))
  end

  # Series over shared axes around a center, one value per axis. *max* is the
  # value at the outer ring. Returns the index of a clicked axis.
  def radar_chart(id : String, series : Array(Series), axes : Array(String), *, size : Number = 0,
                  max : Number = 0, format : String? = nil, legend : Bool = true) : Int32?
    unless series.all?(&.values.size.== axes.size)
      raise ArgumentError.new("Expected #{axes.size} values in each series")
    end
    entries = kept_series(series)
    opts = LibCUI::RadarOpts.new(size: size.to_f32, max: max.to_f32, no_legend: !legend)
    opts.format = number_format(format)
    found LibCUI.radar_chart_ex(self, id, entries, series.size, kept_labels(axes), axes.size, pointerof(opts))
  end

  # Stages that narrow by value, with the conversion between them.
  def funnel(id : String, items : Enumerable, *, colors : Enumerable? = nil,
             color : Color | Token? = nil, format : String? = nil,
             width : Size | Number? = nil, height : Number = 0) : Int32?
    entries = shares(items, colors)
    opts = LibCUI::FunnelOpts.new(width: extent(width), height: height.to_f32, color: paint(color))
    opts.format = number_format(format)
    found LibCUI.funnel_ex(self, id, kept(entries), entries.size, pointerof(opts))
  end

  # Flows between *nodes*, in columns from their sources.
  #
  # ```
  # ui.sankey("budget", %w[Income Rent Savings], [CUI::SankeyLink.new(0, 1, 1200), CUI::SankeyLink.new(0, 2, 300)])
  # ```
  def sankey(id : String, nodes : Array(String), links : Array(SankeyLink), *,
             colors : Enumerable? = nil, format : String? = nil, node_width : Number = 0,
             width : Size | Number? = nil, height : Number = 0) : SankeyClick?
    entries = links.map do |link|
      check_choice(nodes, link.from)
      check_choice(nodes, link.to)
      LibCUI::SankeyLink.new(from: link.from, to: link.to, value: link.value.to_f32)
    end
    opts = LibCUI::SankeyOpts.new(width: extent(width), height: height.to_f32, node_width: node_width.to_f32)
    opts.format = number_format(format)
    opts.node_colors = kept(paints(colors, nodes.size)) if colors
    index = LibCUI.sankey_ex(self, id, kept_labels(nodes), nodes.size, kept(entries), entries.size, pointerof(opts))
    return if index < 0
    index < nodes.size ? SankeyClick.new(node: index) : SankeyClick.new(link: index - nodes.size)
  end

  # A grid of squares split by share.
  def waffle(id : String, items : Enumerable, *, colors : Enumerable? = nil, cell : Number = 0,
             columns : Int32 = 10, rows : Int32 = 10, format : String? = nil) : Int32?
    raise ArgumentError.new("Expected 1 to 60 columns and rows") unless 1 <= columns <= 60 && 1 <= rows <= 60
    entries = shares(items, colors)
    opts = LibCUI::WaffleOpts.new(cell: cell.to_f32, columns: columns, rows: rows)
    opts.format = number_format(format)
    found LibCUI.waffle_ex(self, id, kept(entries), entries.size, pointerof(opts))
  end

  # One bar split into parts.
  def split_bar(id : String, items : Enumerable, *, colors : Enumerable? = nil,
                format : String? = nil, legend : Bool = true, width : Size | Number? = nil,
                height : Number = 0) : Int32?
    entries = shares(items, colors)
    opts = LibCUI::SplitBarOpts.new(width: extent(width), height: height.to_f32, no_legend: !legend)
    opts.format = number_format(format)
    found LibCUI.split_bar_ex(self, id, kept(entries), entries.size, pointerof(opts))
  end

  # Horizontal bars, the largest first unless *sort* is off. Rows slide to their
  # new rank when the values change.
  def bar_list(id : String, items : Enumerable, *, colors : Enumerable? = nil,
               color : Color | Token? = nil, format : String? = nil, sort : Bool = true,
               max_rows : Int32 = 0, width : Size | Number? = nil) : Int32?
    entries = shares(items, colors)
    opts = LibCUI::BarListOpts.new(width: extent(width), max_rows: max_rows, keep_order: !sort, color: paint(color))
    opts.format = number_format(format)
    found LibCUI.bar_list_ex(self, id, kept(entries), entries.size, pointerof(opts))
  end

  # Rings of progress inside each other, where 1 is a full turn. *center* is a
  # text in the middle, with *caption* under it.
  def activity_rings(id : String, items : Enumerable, *, colors : Enumerable? = nil,
                     center : String? = nil, caption : String? = nil, legend : Bool = false,
                     size : Number = 0, thickness : Number = 0) : Int32?
    entries = shares(items, colors)
    opts = LibCUI::RingsOpts.new(size: size.to_f32, thickness: thickness.to_f32, legend: legend)
    opts.center = cstr(center)
    opts.caption = cstr(caption)
    found LibCUI.activity_rings_ex(self, id, kept(entries), entries.size, pointerof(opts))
  end

  # Points on two axes. Returns the index that the native chart gives a clicked
  # point: it counts through the series in order.
  #
  # ```
  # ui.scatter_chart("size", [CUI::ScatterSeries.new("Cats", [{3.5, 24}, {4.1, 26}])], x_label: "Weight")
  # ```
  def scatter_chart(id : String, series : Array(ScatterSeries), *, x_label : String? = nil,
                    y_label : String? = nil, x_format : String? = nil, y_format : String? = nil,
                    legend : Bool = true, width : Size | Number? = nil, height : Number = 0) : Int32?
    entries = series.map do |group|
      LibCUI::ScatterSeries.new(name: cstr(group.name), points: kept(group.points),
        sizes: group.sizes.try { |sizes| kept(sizes) } || Pointer(Float32).null,
        count: group.points.size, color: paint(group.color))
    end
    opts = LibCUI::ScatterOpts.new(width: extent(width), height: height.to_f32, no_legend: !legend)
    opts.x_label = cstr(x_label)
    opts.y_label = cstr(y_label)
    opts.x_format = number_format(x_format)
    opts.y_format = number_format(y_format)
    found LibCUI.scatter_chart_ex(self, id, kept(entries), entries.size, pointerof(opts))
  end

  # A large value on an arc. *bands* color its stretches, up to 16, and *target*
  # marks a goal. *ends* labels both ends of the arc.
  #
  # ```
  # ui.radial_gauge("cpu", load, 0..100, unit: "%", label: "CPU load", bands: [
  #   CUI::GaugeBand.new(60, :success), CUI::GaugeBand.new(100, :danger, "High"),
  # ])
  # ```
  def radial_gauge(id : String, value : Number, bounds : Range = 0..100, *, label : String? = nil,
                   format : String? = nil, unit : String? = nil, detail : String? = nil,
                   bands : Array(GaugeBand)? = nil, target : Number? = nil, ends : Bool = true,
                   style : GaugeStyle = :auto, color : Color | Token? = nil, size : Number = 0,
                   sweep : Number = 0) : Nil
    min, max = slider_bounds(bounds)
    opts = LibCUI::RadialGaugeOpts.new(size: size.to_f32, sweep: sweep.to_f32, ticks: ends ? 0 : -1,
      style: style, color: paint(color))
    opts.label = cstr(label)
    opts.format = number_format(format)
    opts.unit = cstr(unit)
    opts.detail = cstr(detail)
    if target
      opts.target = target.to_f32
      opts.show_target = true
    end
    if bands
      raise ArgumentError.new("Expected up to 16 bands") if bands.size > 16
      opts.bands = kept(bands.map do |band|
        LibCUI::GaugeBand.new(to: band.to.to_f32, tone: band.tone, name: cstr(band.name))
      end)
      opts.band_count = bands.size
    end
    LibCUI.radial_gauge_ex(self, id, value.to_f32, min, max, pointerof(opts))
  end

  # Prices per period, which zoom and pan. *labels* name the periods, and up to 4
  # *overlays* are lines with a value per candle. *bars* draws open and close as
  # ticks instead of bodies. Returns the index of the candle under the crosshair.
  def candlestick(id : String, candles : Array(Candle), *, labels : Array(String)? = nil,
                  overlays : Array(Series)? = nil, format : String? = nil, volume : Bool = true,
                  bars : Bool = false, up : Color | Token? = nil, down : Color | Token? = nil,
                  width : Size | Number? = nil, height : Number = 0) : Int32?
    opts = LibCUI::CandlestickOpts.new(width: extent(width), height: height.to_f32,
      no_volume: !volume, ohlc: bars, up: paint(up), down: paint(down))
    opts.labels = chart_labels(labels, candles.size)
    opts.format = number_format(format)
    if overlays
      raise ArgumentError.new("Expected up to 4 overlays") if overlays.size > 4
      opts.overlays = kept_series(overlays)
      opts.overlay_count = overlays.size
    end
    found LibCUI.candlestick_ex(self, id, kept(candles.map(&.to_unsafe)), candles.size, pointerof(opts))
  end

  private def shares(items : Enumerable, colors : Enumerable?) : Array(LibCUI::VizItem)
    entries = items.map { |(label, value)| LibCUI::VizItem.new(label: cstr(label), value: value.to_f32) }.to_a
    if colors
      paints(colors, entries.size).each_with_index { |color, index| entries.to_unsafe[index].color = color }
    end
    entries
  end

  private def paints(colors : Enumerable, size : Int32) : Array(LibCUI::Color)
    painted = colors.map { |color| paint(color) }.to_a
    raise ArgumentError.new("Expected #{size} colors, got #{painted.size}") unless painted.size == size
    painted
  end

  private def chart_labels(labels : Array(String)?, size : Int32) : UInt8**
    return Pointer(UInt8*).null unless labels
    raise ArgumentError.new("Expected #{size} labels, got #{labels.size}") unless labels.size == size
    kept_labels(labels)
  end

  private def kept_series(series : Array(Series)) : LibCUI::Series*
    kept(series.map do |line|
      LibCUI::Series.new(name: cstr(line.name), values: kept(line.values), count: line.values.size,
        color: paint(line.color))
    end)
  end
end
