# Caffeine: how much is still in you at bedtime. Drag a cup along the time axis,
# click the chart to add one, double-click a cup to remove it, and the curve, the
# peak and the verdict follow. It shows the instrument components together: a
# dot-matrix chart with annotations, an event track under it, readouts and a
# dot-matrix display.
require "../src/cui"
require "./support/native"

class Caffeine < CUI::View
  MAX_CUPS  =  12
  SAMPLES   = 145 # Every 10 minutes from 06:00 to 06:00.
  DAY       = 6.0..30.0
  BEDTIME   = 23.0
  LIMIT_MG  = 50.0 # What still lets you fall asleep, for this example.
  CUP_MG    = 95.0
  HALF_LIFE =  5.0 # In hours.

  # Hours since midnight, sorted.
  @cups = [8.0, 10.75, 12.25]
  @selected = 2

  def render(ui : CUI::Frame)
    curves = @cups.map { |cup| Array(Float32).new(SAMPLES) { |sample| level(cup, time_of(sample)).to_f32 } }
    totals = Array(Float64).new(SAMPLES) { |sample| curves.sum(0.0, &.[sample]) }
    peak = totals.max
    peak_at = time_of(totals.index!(peak))
    at_bed = total_level(@cups, BEDTIME)

    ui.column(width: CUI.grow, height: CUI.grow, background: :background, align: :center) do
      ui.column(width: CUI.grow, max_width: 880, height: CUI.grow, pad: 28, gap: 22) do
        header(ui, peak, peak_at, at_bed)
        ui.column(width: CUI.grow) do
          chart(ui, curves, peak, peak_at, at_bed)
          event_track(ui)
        end
        ui.spacer
        verdict = self.verdict
        native ui.dot_display(verdict, pitch: 3, width: CUI.grow, accent: verdict.starts_with?("OVER"))
      end
    end
  end

  private def header(ui, peak, peak_at, at_bed)
    ui.row(width: CUI.grow, gap: 28, wrap: true, align: :end) do
      ui.column(gap: 4) do
        ui.text("CAFFEINE", font: :mono)
        ui.text("%d CUPS · %.0f MG · HALF-LIFE %.0fH" % {@cups.size, @cups.size * CUP_MG, HALF_LIFE},
          font: :mono, color: :text_muted, size: 12)
      end
      ui.spacer
      native ui.readout("PEAK", @cups.empty? ? "—" : "%.0f" % peak, unit: "MG", size: :sm,
        detail: @cups.empty? ? "" : clock(peak_at))
      over = at_bed > LIMIT_MG
      native ui.readout("AT BED", "%.0f" % at_bed, unit: "MG", size: :sm, accent: over,
        detail: over ? "OVER THE LINE" : "UNDER THE LINE")
    end
  end

  # One series per cup, the selected one in the accent color.
  private def chart(ui, curves, peak, peak_at, at_bed)
    series = curves.map_with_index do |curve, index|
      native DotSeries.new(values: curve, accent: index == @selected)
    end
    notes = [native ChartAnnotation.new(kind: :y, y: LIMIT_MG, label: "50")]
    unless @cups.empty?
      notes << native ChartAnnotation.new(kind: :x, x: BEDTIME, label: "BED 23:00", detail: "%.0f MG STILL IN YOU" % at_bed)
      notes << native ChartAnnotation.new(kind: :x, x: peak_at, label: "PEAK %.0f MG" % peak, detail: clock(peak_at))
    end
    result = native ui.dot_chart("level", series, series.size, SAMPLES, height: 300,
      x_min: DAY.begin, x_max: DAY.end, x_units: :hours, min: 0, max: 260, unit: "MG", no_axis: true,
      annotations: notes, annotation_count: notes.size)
    pour((result.x * 4 + 0.5).floor / 4) if result.clicked && @cups.size < MAX_CUPS
  end

  # The track moves, adds and removes the cups in place, and keeps them sorted.
  private def event_track(ui)
    buffer = Slice(Float64).new(MAX_CUPS) { |index| @cups[index]? || 0.0 }
    count = @cups.size
    native ui.event_track("cups", buffer, pointerof(count), MAX_CUPS, DAY.begin, DAY.end, step: 0.25,
      units: :hours, label_step: 6, selected: pointerof(@selected))
    @cups = buffer[0, count].to_a
  end

  private def pour(time)
    index = @cups.index { |cup| cup > time }
    # A second cup at the time of the last one leaves that selected.
    repeated = index.nil? && @selected >= 0 && @cups[@selected]? == time
    @cups.insert(index || @cups.size, time)
    @selected = index || @cups.size - 1 unless repeated
  end

  # The latest time the last cup could be drunk and still be under the line.
  private def verdict : String
    return "NO CUPS YET" if @cups.empty?
    others = @cups[...-1]
    return "OVER THE LINE EVEN WITHOUT THE LAST CUP" if total_level(others, BEDTIME) > LIMIT_MG

    early, late = DAY.begin, BEDTIME
    40.times do
      middle = (early + late) / 2
      if total_level(others, BEDTIME) + level(middle, BEDTIME) <= LIMIT_MG
        early = middle
      else
        late = middle
      end
    end
    "LAST CUP BY #{clock((early * 4).floor / 4)}"
  end

  # One cup's caffeine at *time*: absorbed over about 45 minutes, then cleared
  # with a half-life of five hours.
  private def level(cup, time) : Float64
    hours = time - cup
    return 0.0 if hours <= 0
    clearing = Math.log(2) / HALF_LIFE
    absorbing = Math.log(2) / 0.25
    CUP_MG * absorbing / (absorbing - clearing) * (Math.exp(-clearing * hours) - Math.exp(-absorbing * hours))
  end

  private def total_level(cups, time) : Float64
    cups.sum(0.0) { |cup| level(cup, time) }
  end

  private def time_of(sample) : Float64
    DAY.begin + (DAY.end - DAY.begin) * sample / (SAMPLES - 1)
  end

  private def clock(hours) : String
    minutes = (hours * 60).round(:ties_away).to_i % (24 * 60)
    "%02d:%02d" % minutes.divmod(60)
  end
end

caffeine = Caffeine.new
CUI.run("Caffeine", width: 900, height: 700, theme: :dark, accent: :blue) { |ui| caffeine.render(ui) }
