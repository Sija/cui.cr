require "./page"

class Gallery::Charts < Gallery::Page
  title "Charts", :chart_line

  MONTHS = %w[Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec]
  MONEY  = [
    CUI::Series.new("Revenue", [18, 22, 21, 27, 31, 29, 36, 41, 39, 46, 52, 58]),
    CUI::Series.new("Costs", [12, 13, 15, 14, 18, 19, 21, 22, 24, 25, 27, 29]),
  ]
  VISITS = [
    CUI::Series.new("Desktop", [42, 51, 38, 64, 58, 71]),
    CUI::Series.new("Mobile", [28, 33, 30, 41, 46, 49]),
  ]
  PLATFORMS = {"Windows" => 46, "macOS" => 27, "Linux" => 17, "Other" => 10}

  HOURS    = %w[00:00 02:00 04:00 06:00 08:00 10:00 12:00 14:00 16:00 18:00 20:00 22:00]
  REQUESTS = [
    CUI::Series.new("API", [22, 19, 17, 21, 30, 38, 41, 37, 34, 39, 33, 26], color: :series4),
    CUI::Series.new("Web", [18, 15, 13, 16, 24, 33, 36, 40, 38, 42, 35, 28], color: :series1),
  ]

  STORAGE = [CUI::MeterPart.new("Photos", 81), CUI::MeterPart.new("Video", 58),
             CUI::MeterPart.new("Apps", 41), CUI::MeterPart.new("Docs", 32)]

  # Test runs per week.
  WEEKS = %w[W1 W2 W3 W4 W5 W6 W7 W8]
  RUNS  = [
    CUI::Series.new("Passed", [112, 124, 131, 128, 140, 152, 149, 161]),
    CUI::Series.new("Retried", [9, 11, 8, 12, 10, 9, 13, 8]),
    CUI::Series.new("Failed", [4, 6, 3, 5, 7, 4, 6, 3]),
  ]

  @grayscale = false

  def render(ui : CUI::Frame)
    section(ui, "Line chart", "Hover to inspect values. The crosshair glides between points.")
    ui.card do
      ui.line_chart("revenue", MONEY, labels: MONTHS, area: true, smooth: true, height: 240, format: "$%.0fk")
    end
    pair(ui) do
      ui.column(gap: 12) do
        section(ui, "Bar chart")
        ui.card { ui.bar_chart("visits", VISITS, labels: MONTHS.first(6), height: 200) }
      end
      ui.column(gap: 12) do
        section(ui, "Donut chart")
        ui.card(align: :center) { ui.donut_chart("platforms", PLATFORMS, height: 180, format: "%.0f%%") }
      end
    end
    section(ui, "Dither area chart", "Fills made of dots that thin out toward the base; stacked bands keep their own color.")
    ui.card do
      ui.line_chart("requests", REQUESTS, labels: HOURS, dither: true, stacked: true, smooth: true, height: 220, format: "%.0fk")
    end
    section(ui, "Pattern meter", "Each part has a color and a density, so it reads in grayscale too. Hover a part or a legend entry.")
    ui.card(gap: 24) do
      ui.pattern_meter("storage", STORAGE, total: 256, label: "Storage", unit: "GB", grayscale: @grayscale)
      @grayscale = ui.checkbox("Grayscale", @grayscale)
    end
    section(ui, "Stacked bars and gauges", components: ["Stacked bar chart", "Gauge"])
    pair(ui) do
      ui.card { ui.bar_chart("runs", RUNS, labels: WEEKS, stacked: true, height: 200) }
      ui.card(horizontal: true, gap: 24, align: :center) do
        ui.gauge("CPU", 0.42, 130)
        ui.gauge("Memory", 0.81, 130)
      end
    end
  end
end
