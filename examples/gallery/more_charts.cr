require "./page"

class Gallery::MoreCharts < Gallery::Page
  title "More charts", :chart_pie

  DAYS  = %w[Mon Tue Wed Thu Fri Sat Sun]
  HOURS = Array.new(24) { |hour| "#{hour}h" if hour.divisible_by?(3) }

  # Requests of every hour: busy at work, with a smaller peak in the evening.
  TRAFFIC = DAYS.each_index.flat_map do |day|
    share = day < 5 ? 1_f32 : 0.45_f32
    HOURS.each_index.map do |hour|
      bell(hour, 13.5_f32, 4.2_f32) * 90 * share + bell(hour, 20.5_f32, 2_f32) * 35 + (day * 31 + hour * 17) % 11
    end
  end.to_a

  YEAR = 364

  MODULES = parts({"Layout" => 55, "Text" => 42, "Draw" => 35, "Controls" => 31, "Charts" => 23, "Overlays" => 19,
                   "Platform" => 16, "Theme" => 9, "Icons" => 7, "Grid" => 6})

  QUALITIES = %w[Speed Size Polish Docs Platforms Tests]
  RELEASES  = {
    "1.0" => [82_f32, 64_f32, 90_f32, 58_f32, 75_f32, 88_f32],
    "1.1" => [70_f32, 85_f32, 72_f32, 80_f32, 60_f32, 79_f32],
  }.map { |name, values| native Series.new(name: name, values: values, count: values.size) }

  STAGES    = parts({"Visited" => 12840, "Signed up" => 4210, "Activated" => 2380, "Subscribed" => 860})
  FRAME     = parts({"Layout" => 38, "Text" => 24, "Paint" => 21, "Input" => 9, "Other" => 8})
  PLATFORMS = parts({"Windows" => 46, "macOS" => 31, "Linux" => 23})
  GOALS     = parts({"Move" => 0.82, "Exercise" => 1.24, "Stand" => 0.58})

  SOURCES = ["Search", "Social", "Referral", "Sign up", "Bounced", "Trial", "Paid", "Churned"]
  FLOWS   = [{0, 3, 420}, {1, 3, 260}, {2, 3, 180}, {0, 4, 300}, {1, 4, 220}, {3, 5, 860}, {5, 6, 580}, {5, 7, 280}]
    .map { |source, target, value| native SankeyLink.new(from: source, to: target, value: value) }

  # Frame time against node count, sized by draw calls.
  SOFTWARE = Array.new(40) do |index|
    nodes = 200 + index * 95_f32
    CUI::Vec2.new(x: nodes, y: 0.08_f32 + nodes * 0.00006_f32 + (index * 37 % 13) * 0.004_f32)
  end
  OPENGL = Array.new(40) do |index|
    nodes = 200 + index * 95_f32
    CUI::Vec2.new(x: nodes * 0.9_f32 + 150, y: 0.15_f32 + nodes * 0.00011_f32 + (index * 53 % 17) * 0.006_f32)
  end
  RENDERERS = [
    native(ScatterSeries.new(name: "Software", points: SOFTWARE, count: 40, sizes: Array.new(40) { |index| 10_f32 + index * 7 % 40 })),
    native(ScatterSeries.new(name: "OpenGL", points: OPENGL, count: 40, sizes: Array.new(40) { |index| 20_f32 + index * 11 % 50 })),
  ]

  LOADS = [
    native(GaugeBand.new(to: 60, tone: :success, name: "Normal")),
    native(GaugeBand.new(to: 85, tone: :warning, name: "Busy")),
    native(GaugeBand.new(to: 100, tone: :danger, name: "Overloaded")),
  ]

  PRICES = begin
    price = 64_f32
    Array.new(2_000) do |index|
      open = price
      price = open * (1 + Math.sin(index * 0.37_f32) * 0.012_f32 + Math.cos(index * 0.043_f32) * 0.008_f32)
      LibCUI::Candle.new(open: open, high: Math.max(open, price) * 1.006_f32, low: Math.min(open, price) * 0.994_f32,
        close: price, volume: 2000_f32 + index * 7919 % 900 * 10)
    end
  end

  @activity : Array(Float32)?
  @visits = {"/docs" => 4820, "/" => 3920, "/gallery" => 2410, "/blog/fast-ui-in-c" => 1830, "/download" => 1210, "/pricing" => 640}

  private def self.bell(hour, peak, width) : Float32
    Math.exp(-(((hour - peak) / width) ** 2))
  end

  def render(ui : CUI::Frame)
    ui.column(width: CUI.grow, gap: 10) do
      section(ui, "Heatmap", "Requests by weekday and hour.")
      ui.card(pad: 18, width: CUI.grow) do
        native ui.heatmap("traffic", TRAFFIC, DAYS.size, HOURS.size, row_labels: DAYS, col_labels: HOURS, format: "%.0f req")
      end
    end
    calendar(ui)
    ui.row(gap: 24, align: :start, width: CUI.grow) do
      ui.column(width: CUI.grow(1.3), gap: 10) do
        section(ui, "Treemap", "Bundle size by module.")
        native ui.treemap("bundle", MODULES, MODULES.size, height: 280, format: "%.0f KB")
      end
      ui.column(width: CUI.grow, gap: 10, align: :center) do
        section(ui, "Radar", "Two releases across six qualities.")
        native ui.radar_chart("radar", RELEASES, RELEASES.size, QUALITIES, QUALITIES.size, size: 220, max: 100)
      end
    end
    shares(ui)
    section(ui, "Sankey", "Where sign ups come from and where they end up.")
    ui.card(pad: 18, width: CUI.grow) do
      native ui.sankey("flow", SOURCES, SOURCES.size, FLOWS, FLOWS.size, height: 280)
    end
    ui.row(gap: 24, align: :start, width: CUI.grow) do
      ui.column(width: CUI.grow(1.4), gap: 10) { visits(ui) }
      ui.column(width: CUI.grow, gap: 10, align: :center) do
        section(ui, "Activity rings", "Past one, a ring keeps winding.")
        native ui.activity_rings("rings", GOALS, GOALS.size, size: 170, center: "82%", caption: "of goal")
      end
    end
    performance(ui)
  end

  private def calendar(ui)
    section(ui, "Calendar heatmap", "A year of activity, one square a day.")
    start = Time.local.at_beginning_of_day.shift(days: 1 - YEAR)
    activity = @activity ||= contributions(start)
    ui.card(pad: 18) do
      native ui.calendar_heatmap("activity", Page.date(start), activity, activity.size, unit: "contributions")
    end
  end

  # Made-up activity: busier on weekdays and in waves, with days off.
  private def contributions(start) : Array(Float32)
    noise = 7_u32
    Array.new(YEAR) do |index|
      noise = noise &* 1103515245_u32 &+ 12345_u32
      chance = ((noise >> 16) % 1000).to_f32 / 1000
      weekend = (start.day_of_week.value - 1 + index) % 7 >= 5
      wave = Math.sin(index / 40_f32)
      level = (weekend ? 0.6_f32 : 3.2_f32) * (0.6_f32 + 0.4_f32 * wave * wave)
      chance < 0.18_f32 ? 0_f32 : (level * chance * 4).floor
    end
  end

  private def shares(ui)
    ui.row(gap: 24, align: :start, width: CUI.grow) do
      ui.column(width: CUI.grow, gap: 10) do
        section(ui, "Funnel", "Sign up conversion.")
        native ui.funnel("funnel", STAGES, STAGES.size)
      end
      ui.column(width: CUI.grow, gap: 10) do
        section(ui, "Split bar", "Where the time goes.")
        native ui.split_bar("split", FRAME, FRAME.size, format: "%.0f ms")
        ui.gap(18)
        section(ui, "Waffle", "Platforms of the last 100 installs.")
        native ui.waffle("waffle", PLATFORMS, PLATFORMS.size, cell: 14)
      end
    end
  end

  private def visits(ui)
    section(ui, "Bar list", "Ranked, keyed by label: press Shuffle and the rows slide to their new rank.")
    pages = Page.parts(@visits)
    native ui.bar_list("pages", pages, pages.size)
    ui.button("Shuffle", size: :sm, icon: :shuffle, variant: :outline) do
      @visits.transform_values! { rand(500...5500) }
    end
  end

  private def performance(ui)
    section(ui, "Scatter", "Frame time against node count, sized by draw calls.")
    ui.card(pad: 18, width: CUI.grow) do
      native ui.scatter_chart("scatter", RENDERERS, RENDERERS.size, height: 300, x_label: "Nodes",
        y_label: "Frame time (ms)", y_format: "%.2f")
    end
    ui.card(id: landmark(ui, "Radial gauge"), pad: 18, width: CUI.grow, horizontal: true, wrap: true, gap: 24, align: :center) do
      native ui.radial_gauge("cpu", 64, 0, 100, unit: "%", label: "CPU", bands: LOADS, band_count: LOADS.size, size: 180)
      native ui.radial_gauge("temp", 71, 20, 100, unit: "C", label: "GPU temperature", show_target: true, target: 85, size: 180)
      native ui.radial_gauge("mem", 0.62 * 32, 0, 32, format: "%.1f", unit: "GB", label: "Memory", style: :ring,
        detail: "of 32 GB", size: 150)
    end
    ui.card(id: landmark(ui, "Candlestick chart"), pad: 18, width: CUI.grow, gap: 10) do
      ui.label("Price, 2,000 periods")
      native ui.candlestick("price", PRICES, PRICES.size, height: 280)
    end
  end
end
