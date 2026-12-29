require "./page"

class Gallery::MoreCharts < Gallery::Page
  title "More charts", :chart_pie

  DAYS  = %w[Mon Tue Wed Thu Fri Sat Sun]
  HOURS = Array.new(24) { |hour| "#{hour}h" if hour.divisible_by?(3) }.map(&.to_s)

  # Requests of every hour: busy at work, with a smaller peak in the evening.
  TRAFFIC = DAYS.map_with_index do |_, day|
    share = day < 5 ? 1_f32 : 0.45_f32
    HOURS.map_with_index do |_, hour|
      bell(hour, 13.5_f32, 4.2_f32) * 90 * share + bell(hour, 20.5_f32, 2_f32) * 35 + (day * 31 + hour * 17) % 11
    end
  end

  YEAR = 364

  MODULES = {"Layout" => 55, "Text" => 42, "Draw" => 35, "Controls" => 31, "Charts" => 23, "Overlays" => 19,
             "Platform" => 16, "Theme" => 9, "Icons" => 7, "Grid" => 6}

  QUALITIES = %w[Speed Size Polish Docs Platforms Tests]
  RELEASES  = [CUI::Series.new("1.0", [82, 64, 90, 58, 75, 88]), CUI::Series.new("1.1", [70, 85, 72, 80, 60, 79])]

  STAGES    = {"Visited" => 12840, "Signed up" => 4210, "Activated" => 2380, "Subscribed" => 860}
  FRAME     = {"Layout" => 38, "Text" => 24, "Paint" => 21, "Input" => 9, "Other" => 8}
  PLATFORMS = {"Windows" => 46, "macOS" => 31, "Linux" => 23}
  GOALS     = {"Move" => 0.82, "Exercise" => 1.24, "Stand" => 0.58}

  SOURCES = ["Search", "Social", "Referral", "Sign up", "Bounced", "Trial", "Paid", "Churned"]
  FLOWS   = [{0, 3, 420}, {1, 3, 260}, {2, 3, 180}, {0, 4, 300}, {1, 4, 220}, {3, 5, 860}, {5, 6, 580}, {5, 7, 280}]
    .map { |source, target, value| CUI::SankeyLink.new(source, target, value) }

  # Frame time against node count, sized by draw calls.
  SOFTWARE = Array.new(40) do |index|
    nodes = 200 + index * 95
    {nodes, 0.08 + nodes * 0.00006 + (index * 37 % 13) * 0.004}
  end
  OPENGL = Array.new(40) do |index|
    nodes = 200 + index * 95
    {nodes * 0.9 + 150, 0.15 + nodes * 0.00011 + (index * 53 % 17) * 0.006}
  end
  RENDERERS = [
    CUI::ScatterSeries.new("Software", SOFTWARE, sizes: Array.new(40) { |index| 10 + index * 7 % 40 }),
    CUI::ScatterSeries.new("OpenGL", OPENGL, sizes: Array.new(40) { |index| 20 + index * 11 % 50 }),
  ]

  LOADS = [
    CUI::GaugeBand.new(60, :success, "Normal"),
    CUI::GaugeBand.new(85, :warning, "Busy"),
    CUI::GaugeBand.new(100, :danger, "Overloaded"),
  ]

  PRICES = begin
    price = 64_f32
    Array.new(2_000) do |index|
      open = price
      price = open * (1 + Math.sin(index * 0.37_f32) * 0.012_f32 + Math.cos(index * 0.043_f32) * 0.008_f32)
      CUI::Candle.new(open, Math.max(open, price) * 1.006, Math.min(open, price) * 0.994, price, 2000 + index * 7919 % 900 * 10)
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
        ui.heatmap("traffic", TRAFFIC, row_labels: DAYS, column_labels: HOURS, format: "%.0f req")
      end
    end
    calendar(ui)
    ui.row(gap: 24, align: :start, width: CUI.grow) do
      ui.column(width: CUI.grow(1.3), gap: 10) do
        section(ui, "Treemap", "Bundle size by module.")
        ui.treemap("bundle", MODULES, height: 280, format: "%.0f KB")
      end
      ui.column(width: CUI.grow, gap: 10, align: :center) do
        section(ui, "Radar", "Two releases across six qualities.")
        ui.radar_chart("radar", RELEASES, QUALITIES, size: 220, max: 100)
      end
    end
    shares(ui)
    section(ui, "Sankey", "Where sign ups come from and where they end up.")
    ui.card(pad: 18, width: CUI.grow) do
      ui.sankey("flow", SOURCES, FLOWS, height: 280)
    end
    ui.row(gap: 24, align: :start, width: CUI.grow) do
      ui.column(width: CUI.grow(1.4), gap: 10) { visits(ui) }
      ui.column(width: CUI.grow, gap: 10, align: :center) do
        section(ui, "Activity rings", "Past one, a ring keeps winding.")
        ui.activity_rings("rings", GOALS, size: 170, center: "82%", caption: "of goal")
      end
    end
    performance(ui)
  end

  private def calendar(ui)
    section(ui, "Calendar heatmap", "A year of activity, one square a day.")
    start = Time.local.at_beginning_of_day.shift(days: 1 - YEAR)
    activity = @activity ||= contributions(start)
    ui.card(pad: 18) do
      ui.calendar_heatmap("activity", start, activity, unit: "contributions")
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
        ui.funnel("funnel", STAGES)
      end
      ui.column(width: CUI.grow, gap: 10) do
        section(ui, "Split bar", "Where the time goes.")
        ui.split_bar("split", FRAME, format: "%.0f ms")
        ui.gap(18)
        section(ui, "Waffle", "Platforms of the last 100 installs.")
        ui.waffle("waffle", PLATFORMS, cell: 14)
      end
    end
  end

  private def visits(ui)
    section(ui, "Bar list", "Ranked, keyed by label: press Shuffle and the rows slide to their new rank.")
    ui.bar_list("pages", @visits)
    ui.button("Shuffle", size: :sm, icon: :shuffle, variant: :outline) do
      @visits.transform_values! { rand(500...5500) }
    end
  end

  private def performance(ui)
    section(ui, "Scatter", "Frame time against node count, sized by draw calls.")
    ui.card(pad: 18, width: CUI.grow) do
      ui.scatter_chart("scatter", RENDERERS, height: 300, x_label: "Nodes",
        y_label: "Frame time (ms)", y_format: "%.2f")
    end
    ui.card(id: landmark(ui, "Radial gauge"), pad: 18, width: CUI.grow, horizontal: true, wrap: true, gap: 24, align: :center) do
      ui.radial_gauge("cpu", 64, unit: "%", label: "CPU", bands: LOADS, size: 180)
      ui.radial_gauge("temp", 71, 20..100, unit: "C", label: "GPU temperature", target: 85, size: 180)
      ui.radial_gauge("mem", 0.62 * 32, 0..32, format: "%.1f", unit: "GB", label: "Memory", style: :ring,
        detail: "of 32 GB", size: 150)
    end
    ui.card(id: landmark(ui, "Candlestick chart"), pad: 18, width: CUI.grow, gap: 10) do
      ui.label("Price, 2,000 periods")
      ui.candlestick("price", PRICES, height: 280)
    end
  end
end
