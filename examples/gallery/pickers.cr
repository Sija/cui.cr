require "./page"

class Gallery::Pickers < Gallery::Page
  title "Pickers", :calendar

  LANGUAGES = %w[C C++ Rust Zig Go Swift Kotlin Odin]

  DAYS   = (1..31).map(&.to_s)
  MONTHS = %w[January February March April May June July August September October November December]
  YEARS  = (2020..2031).map(&.to_s)

  # Listings by price.
  LISTINGS = [2, 4, 7, 12, 18, 26, 31, 29, 34, 40, 37, 30, 24, 22, 18, 15, 11, 9, 7, 5, 4, 3, 2, 1]

  @languages = %w[C Rust Swift]
  @sprint : Range(Time, Time)? = Time.utc(2026, 11, 3)..Time.utc(2026, 11, 14)
  @stay : Range(Time, Time)? = Time.utc(2026, 12, 18)..Time.utc(2026, 12, 27)
  @start = 9.hours + 30.minutes
  @end = 18.hours + 45.minutes
  @day = 13
  @month = 10
  @year = 6
  @alarm = 7.hours + 25.minutes
  @height = 172_f32
  @temperature = 21.5_f32
  @prices : Range(Float32, Float32) = 40_f32..160_f32

  def render(ui : CUI::Frame)
    section(ui, "Multi-select", "Chips for the chosen items, checkboxes in the list.")
    ui.row(gap: 12, align: :start) do
      ui.box(width: 320) do
        @languages = ui.multi_select("langs", LANGUAGES, @languages, label: "Languages", searchable: true, &.itself)
      end
    end
    date_ranges(ui)
    section(ui, "Time", "A field with hour and minute columns, 24 hour or 12 hour.", components: ["Time picker"])
    ui.row(gap: 12, wrap: true) do
      @start = ui.time_picker("start", @start)
      @end = ui.time_picker("end", @end, twelve_hour: true, minute_step: 15)
    end
    wheels(ui)
    rulers(ui)
  end

  private def date_ranges(ui)
    section(ui, "Date range", "Presets on the left, two months to pick a start and an end.",
      components: ["Date range picker", "Range calendar"])
    ui.row(gap: 12, wrap: true) do
      @sprint = ui.date_range_picker("range", @sprint, width: 300)
      @stay = ui.date_range_picker("stay", @stay, width: 300, presets: false)
    end
    # As wide as its months.
    ui.row do
      ui.card(pad: 16) { @stay = ui.range_calendar("inline-range", @stay, months: 2) }
    end
  end

  private def wheels(ui)
    section(ui, "Wheels and dial", "Drag, scroll or use the arrow keys. Several wheels make a date reel.",
      components: ["Wheel picker", "Time dial"])
    ui.row(gap: 32, align: :center) do
      ui.card(horizontal: true, pad: 8) do
        @day = ui.wheel_picker("day", DAYS, @day, width: 64, loop: true, join_right: true)
        @month = ui.wheel_picker("month", MONTHS, @month, width: 128, loop: true,
          join_left: true, join_right: true)
        @year = ui.wheel_picker("year", YEARS, @year, width: 80, join_left: true)
      end
      @alarm = ui.time_dial("dial", @alarm, size: 232)
    end
  end

  private def rulers(ui)
    section(ui, "Ruler and histogram", "A tape that slides under a fixed marker, and a range over its data.",
      components: ["Ruler slider", "Histogram slider"])
    ui.row(gap: 24, align: :start) do
      ui.column(width: CUI.grow, gap: 20) do
        @height = ui.ruler_slider("Height", @height, 120..220, unit: "cm")
        @temperature = ui.ruler_slider("Temperature", @temperature, 10..30, step: 0.5, major_every: 4, spacing: 14,
          format: "%.1f", unit: "°C")
      end
      ui.card(width: CUI.grow, gap: 6) do
        @prices = ui.histogram_slider("Price", @prices, 0..240, LISTINGS, format: "$%.0f")
        ui.muted("1,204 listings in range")
      end
    end
  end
end
