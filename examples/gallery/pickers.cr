require "./page"

class Gallery::Pickers < Gallery::Page
  title "Pickers", :calendar

  LANGUAGES = %w[C C++ Rust Zig Go Swift Kotlin Odin]

  DAYS   = (1..31).map(&.to_s)
  MONTHS = %w[January February March April May June July August September October November December]
  YEARS  = (2020..2031).map(&.to_s)

  # Listings by price.
  LISTINGS = [2, 4, 7, 12, 18, 26, 31, 29, 34, 40, 37, 30, 24, 22, 18, 15, 11, 9, 7, 5, 4, 3, 2, 1].map(&.to_f32)

  @languages : Array(Bool) = LANGUAGES.map(&.in?("C", "Rust", "Swift"))
  @sprint : LibCUI::DateRange = dates(date(2026, 11, 3), date(2026, 11, 14))
  @stay : LibCUI::DateRange = dates(date(2026, 12, 18), date(2026, 12, 27))
  @start_hour = 9
  @start_minute = 30
  @end_hour = 18
  @end_minute = 45
  @day = 13
  @month = 10
  @year = 6
  @dial_hour = 7
  @dial_minute = 25
  @height = 172_f32
  @temperature = 21.5_f32
  @lowest = 40_f32
  @highest = 160_f32

  def self.dates(from, to) : LibCUI::DateRange
    LibCUI::DateRange.new(start: from, end_: to)
  end

  def render(ui : CUI::Frame)
    section(ui, "Multi-select", "Chips for the chosen items, checkboxes in the list.")
    ui.row(gap: 12, align: :start) do
      ui.box(width: 320) do
        native ui.multi_select("langs", LANGUAGES, LANGUAGES.size, @languages, label: "Languages", searchable: true)
      end
    end
    date_ranges(ui)
    section(ui, "Time", "A field with hour and minute columns, 24 hour or 12 hour.", components: ["Time picker"])
    ui.row(gap: 12, wrap: true) do
      native ui.time_picker("start", pointerof(@start_hour), pointerof(@start_minute))
      native ui.time_picker("end", pointerof(@end_hour), pointerof(@end_minute), twelve_hour: true, minute_step: 15)
    end
    wheels(ui)
    rulers(ui)
  end

  private def date_ranges(ui)
    section(ui, "Date range", "Presets on the left, two months to pick a start and an end.",
      components: ["Date range picker", "Range calendar"])
    ui.row(gap: 12, wrap: true) do
      native ui.date_range_picker("range", pointerof(@sprint), width: 300)
      native ui.date_range_picker("stay", pointerof(@stay), width: 300, no_presets: true)
    end
    # As wide as its months.
    ui.row do
      ui.card(pad: 16) { native ui.range_calendar("inline-range", pointerof(@stay), 2) }
    end
  end

  private def wheels(ui)
    section(ui, "Wheels and dial", "Drag, scroll or use the arrow keys. Several wheels make a date reel.",
      components: ["Wheel picker", "Time dial"])
    ui.row(gap: 32, align: :center) do
      ui.card(horizontal: true, pad: 8) do
        native ui.wheel_picker("day", DAYS, DAYS.size, pointerof(@day), width: 64, loop: true, join_right: true)
        native ui.wheel_picker("month", MONTHS, MONTHS.size, pointerof(@month), width: 128, loop: true,
          join_left: true, join_right: true)
        native ui.wheel_picker("year", YEARS, YEARS.size, pointerof(@year), width: 80, join_left: true)
      end
      native ui.time_dial("dial", pointerof(@dial_hour), pointerof(@dial_minute), 232)
    end
  end

  private def rulers(ui)
    section(ui, "Ruler and histogram", "A tape that slides under a fixed marker, and a range over its data.",
      components: ["Ruler slider", "Histogram slider"])
    ui.row(gap: 24, align: :start) do
      ui.column(width: CUI.grow, gap: 20) do
        native ui.ruler_slider("Height", pointerof(@height), 120, 220, unit: "cm")
        native ui.ruler_slider("Temperature", pointerof(@temperature), 10, 30, step: 0.5, major_every: 4, spacing: 14,
          format: "%.1f", unit: "°C")
      end
      ui.card(width: CUI.grow, gap: 6) do
        native ui.histogram_slider("Price", LISTINGS, LISTINGS.size, pointerof(@lowest), pointerof(@highest), 0, 240,
          format: "$%.0f")
        ui.muted("1,204 listings in range")
      end
    end
  end
end
