require "./page"

class Gallery::Selection < Gallery::Page
  title "Selection", :sliders_horizontal

  enum Autosave
    EveryChange
    Periodic
    Manual
  end

  PLACES = [
    CUI::Choice.new("This computer", "Saved next to the project. Nothing leaves the machine.", icon: :monitor),
    CUI::Choice.new("Team server", "Synced to your company server every few minutes.", icon: :server, badge: "Default"),
    CUI::Choice.new("Both", "A local copy, uploaded to the server every night.", icon: :layers),
  ]

  TEAMS = %w[Design Engineering Marketing Sales Support Finance]

  @airplane = false
  @wifi = true
  @bluetooth = false
  @newsletter = true
  @marketing = false
  @brightness = 40_f32
  @autosave = Autosave::Periodic
  @place = 1
  @volume = 64_f32
  @prices : Range(Float32, Float32) = 20_f32..75_f32
  @teams = Set{"Design", "Marketing"}
  @stars = 4

  def render(ui : CUI::Frame)
    pair(ui) do
      ui.column(gap: 12) { checkboxes(ui) }
      ui.column(gap: 12) { switches(ui) }
    end
    autosave(ui)
    section(ui, "Radio cards", "For choices that need a sentence of explanation.")
    @place = ui.radio_cards("places", PLACES, @place)
    section(ui, "Sliders", "Drag past either end: the track stretches like rubber.",
      components: ["Slider", "Range slider"])
    ui.card(gap: 20) do
      @volume = ui.slider("Volume", @volume, 0..100, show_value: true)
      @brightness = ui.slider("Brightness", @brightness, 0..100, step: 10, show_value: true, format: "%.0f%%")
      @prices = ui.range_slider("Price range", @prices, 0..100)
    end
    section(ui, "Chips and rating", components: ["Chip", "Rating"])
    ui.card(gap: 16) do
      ui.row(gap: 8, wrap: true) do
        TEAMS.each { |team| ui.chip(team, team.in?(@teams)) ? @teams.add(team) : @teams.delete(team) }
      end
      @stars = ui.rating("rating", @stars)
    end
  end

  private def checkboxes(ui)
    section(ui, "Checkbox")
    ui.card(gap: 14) do
      @newsletter = ui.checkbox("Email notifications", @newsletter, description: "Product news, at most once a month.")
      @marketing = ui.checkbox("Marketing", @marketing, description: "Offers from our partners.")
      ui.checkbox("Disabled option", false, disabled: true)
    end
  end

  private def switches(ui)
    section(ui, "Switch")
    ui.card(gap: 14) do
      @wifi = ui.switch("Wi-Fi", @wifi)
      @bluetooth = ui.switch("Bluetooth", @bluetooth)
      @airplane = ui.switch("Airplane mode", @airplane, description: "Turns off all radios.")
    end
  end

  private def autosave(ui)
    section(ui, "Radio group")
    ui.card(gap: 12) do
      {
        Autosave::EveryChange => {"Every change", "Save as you type. Uses the most disk."},
        Autosave::Periodic    => {"Every 5 minutes", "A good balance for most projects."},
        Autosave::Manual      => {"Only when I save", "Nothing is written until you press #{PRIMARY_NAME} S."},
      }.each do |autosave, (label, description)|
        @autosave = ui.radio(label, @autosave, autosave, description: description)
      end
    end
  end
end
