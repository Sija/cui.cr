require "./page"

class Gallery::Instruments < Gallery::Page
  title "Instruments", :chart_line

  # Hours since midnight. The day ends at six the next morning.
  DAY     = 6.0..30.0
  BEDTIME = 23.0
  SAMPLES =   97

  LIMIT_MG = 50
  MAX_CUPS =  8

  # Hours since midnight, sorted.
  @cups = [8.0, 10.75, 12.25]
  @selected = 2

  def render(ui : CUI::Frame)
    curves = @cups.map { |cup| Array(Float32).new(SAMPLES) { |sample| dose(time_of(sample) - cup) } }
    totals = Array(Float64).new(SAMPLES) { |sample| curves.sum(0.0, &.[sample]) }
    peak = totals.max
    peak_at = peak > 0 ? time_of(totals.index!(peak)) : DAY.begin
    left = @cups.sum(0.0) { |cup| dose(BEDTIME - cup) }
    over = left > LIMIT_MG

    section(ui, "Readouts", "A label, a value with its unit, and a line of context, in the monospaced font.")
    ui.row(gap: 40, wrap: true, align: :baseline) do
      native ui.readout("AT BED", "%.0f" % left, unit: "MG", size: :lg, accent: over,
        detail: over ? "OVER THE 50 MG LINE" : "UNDER THE 50 MG LINE")
      native ui.readout("PEAK", "%.0f" % peak, unit: "MG", detail: clock(peak_at))
      native ui.readout("CUPS", @cups.size.in?(1..4) ? @cups.size.to_s : "5+", size: :sm, detail: "95 MG EACH")
    end
    section(ui, "Dot-matrix chart and event track",
      "Drag a cup along the axis, click the chart to add one, double-click a cup to remove it.",
      components: ["Dot-matrix chart", "Event track"])
    ui.column(width: CUI.grow) do
      chart(ui, curves, annotations(peak, peak_at, left))
      event_track(ui)
    end
    section(ui, "Dot-matrix display", "Text in a 5 by 7 dot font; a long line can scroll.")
    native ui.dot_display(over ? "OVER THE LINE AT BEDTIME" : "UNDER THE LINE AT BEDTIME", pitch: 3, accent: over)
  end

  # One cup after *hours*, in mg: absorbed in about 45 minutes, then with a
  # half-life of five hours.
  private def dose(hours) : Float32
    return 0_f32 if hours <= 0
    leaving = Math.log(2) / 5
    entering = Math.log(2) / 0.25
    (95 * entering / (entering - leaving) * (Math.exp(-leaving * hours) - Math.exp(-entering * hours))).to_f32
  end

  private def time_of(sample) : Float64
    DAY.begin + 24.0 * sample / (SAMPLES - 1)
  end

  private def clock(time) : String
    hours = time.to_i
    "%02d:%02d" % {hours, ((time - hours) * 60).round(:ties_away).to_i % 60}
  end

  private def annotations(peak, peak_at, left)
    limit = native ChartAnnotation.new(kind: :y, y: LIMIT_MG, label: "50")
    return [limit] if @cups.empty?
    [
      limit,
      native(ChartAnnotation.new(kind: :x, x: BEDTIME, label: "BED 23:00", detail: "%.0f MG STILL IN YOU" % left)),
      native(ChartAnnotation.new(kind: :x, x: peak_at, label: "PEAK %.0f MG" % peak, detail: clock(peak_at))),
    ]
  end

  private def chart(ui, curves, notes)
    series = curves.map_with_index { |curve, index| native DotSeries.new(values: curve, accent: index == @selected) }
    result = native ui.dot_chart("caffeine", series, series.size, SAMPLES, height: 240, x_min: DAY.begin, x_max: DAY.end,
      x_units: :hours, min: 0, max: 260, unit: "MG", no_axis: true, annotations: notes, annotation_count: notes.size)
    pour((result.x * 4 + 0.5).floor / 4) if result.clicked && @cups.size < MAX_CUPS
  end

  private def pour(time)
    @selected = @cups.index { |cup| cup > time } || @cups.size
    @cups.insert(@selected, time)
  end

  # The track moves, adds and removes the cups in place, and keeps them sorted.
  private def event_track(ui)
    buffer = Slice(Float64).new(MAX_CUPS) { |index| @cups[index]? || 0.0 }
    count = @cups.size
    native ui.event_track("cups", buffer, pointerof(count), MAX_CUPS, DAY.begin, DAY.end, step: 0.25,
      units: :hours, label_step: 6, selected: pointerof(@selected))
    @cups = buffer[0, count].to_a
  end
end
