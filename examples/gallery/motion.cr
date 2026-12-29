require "./page"

class Gallery::Motion < Gallery::Page
  title "Motion", :activity

  PLACES    = ["staging.", "eu-west.", "us-east.", "all regions."]
  RENDERERS = {
    "Software"   => "Plain C into a pixel buffer. No GPU needed.",
    "OpenGL 3.3" => "The default on desktop. Deploying now.",
    "Your own"   => "The core emits triangles; bring any GPU API.",
  }

  PEAKS = Array.new(96) { |index| 0.18_f32 + 0.8_f32 * (Math.sin(index * 0.37_f32) * Math.sin(index * 0.11_f32 + 1.3_f32)).abs }

  TABS = [
    CUI::TabBarItem.new(:house, "Home"),
    CUI::TabBarItem.new(:search, "Search"),
    CUI::TabBarItem.new(:inbox, "Inbox", badge: 4),
    CUI::TabBarItem.new(:user, "Profile"),
  ]

  TRACK = CUI::Track.new("Low Tide", "Marlow Avenue", 222.seconds, tile: CUI::Color.rgb(0xc8553d))

  @replays = 0
  @wifi = true
  @hotspot = false
  @focus = true
  @sharing = false
  @dark = true
  @playing = true
  @position : Time::Span = 76.seconds
  @progress = 0.36_f32
  @tab = 0

  def render(ui : CUI::Frame)
    text_effects(ui)
    spotlights(ui)
    section(ui, "Loaders", "Dots, bars, pulse, orbit and grid.")
    ui.row(gap: 36, align: :center) do
      CUI::LoaderStyle.each { |style| ui.loader(style, size: 28) }
    end
    dock(ui)
    ui.row(gap: 28, align: :start, width: CUI.grow) do
      ui.column(width: CUI.grow, gap: 10) { control_tiles(ui) }
      ui.column(width: CUI.grow, gap: 10) do
        player(ui)
        section(ui, "Tab bar", "For compact layouts.")
        @tab = ui.tab_bar("tabs", TABS, @tab, width: 360)
      end
    end
  end

  private def text_effects(ui)
    section(ui, "Text effects", "A shimmer for pending work, a typewriter for streamed text, words that settle into place.",
      components: ["Shimmer text", "Typewriter", "Text reveal", "Word rotate"])
    ui.card(gap: 18, pad: 20, width: CUI.grow) do
      ui.row(gap: 10, align: :center) do
        ui.loader(:dots, size: 22)
        ui.shimmer_text("Thinking about your question…", size: 15)
      end
      ui.scope(@replays) do # The effects start again under a new id.
        ui.typewriter("tw", "CUI draws a full frame in a fraction of a millisecond, so text can stream in as fast as it arrives.",
          caret: true, size: 15)
        ui.text_reveal("rv", "The release build finished in 3 minutes 42 seconds.", size: 20, font: :display)
      end
      ui.row(gap: 8, align: :center) do
        ui.text("Deploying to", font: :display, size: 26)
        ui.word_rotate("rot", PLACES, interval: 2.2.seconds, font: :display, size: 26)
      end
      ui.button("Replay", size: :sm, icon: :rotate_ccw, variant: :outline) { @replays += 1 }
    end
  end

  private def spotlights(ui)
    section(ui, "Gradient text and spotlight cards",
      "A light follows the pointer across a card and along its edge. A beam marks the one card that is live.",
      components: ["Gradient text", "Spotlight card"])
    ui.gradient_text("Kiln 2.4", font: :display, size: 34, animate: true)
    ui.row(gap: 14, align: :stretch, width: CUI.grow) do
      RENDERERS.each do |name, description|
        ui.scope(name) do
          ui.spotlight("spot", width: CUI.grow, beam: name.starts_with?("OpenGL")) do
            ui.text(name, font: :medium, size: 15)
            ui.text(description, size: 13, color: :text_secondary)
          end
        end
      end
    end
  end

  private def dock(ui)
    section(ui, "Dock", "Icons grow as the pointer passes.")
    ui.row(width: CUI.grow, justify: :center, height: 110, align: :end) do
      ui.dock("dock") do
        ui.dock_item(:folder, "Files", color: CUI::Color.rgb(0x3b82f6), running: true) { ui.toast("Files") }
        ui.dock_item(:mail, "Mail", color: CUI::Color.rgb(0x0ea5e9), badge: 3, running: true)
        ui.dock_item(:calendar, "Calendar", color: CUI::Color.rgb(0xef4444))
        ui.dock_item(:music, "Music", color: CUI::Color.rgb(0xec4899), running: true)
        ui.dock_item(:square_terminal, "Terminal", color: CUI::Color.rgb(0x27272a))
        ui.dock_item(:palette, "Design", color: CUI::Color.rgb(0x8b5cf6))
        ui.dock_separator
        ui.dock_item(:settings, "Settings")
        ui.dock_item(:trash2, "Trash")
      end
    end
  end

  private def control_tiles(ui)
    section(ui, "Control tiles", "Big toggles for quick settings.")
    ui.grid(columns: 2, gap: 10, width: 300) do
      @wifi = ui.control_tile("Wi-Fi", @wifi, icon: :wifi, detail: @wifi ? "Home" : "Off")
      @hotspot = ui.control_tile("Hotspot", @hotspot, icon: :radio)
      @focus = ui.control_tile("Focus", @focus, icon: :moon, detail: @focus ? "Until 6 pm" : "Off")
      @sharing = ui.control_tile("AirShare", @sharing, icon: :share2, detail: @sharing ? "Everyone" : "Contacts only")
    end
    @dark = ui.control_tile("Dark appearance", @dark, icon: :sun, wide: true, width: 300)
  end

  private def player(ui)
    section(ui, "Now playing", "Artwork, a scrubber and transport.")
    playback = ui.now_playing("np", TRACK, @playing, @position)
    @playing, @position = playback.playing, playback.position
    ui.toast("Next track") if playback.skip > 0
    if @playing
      @position += ui.delta_time
      @position = Time::Span.zero if @position > TRACK.duration
    end
    section(ui, "Waveform", "Click or drag to seek.")
    ui.card(pad: 14, gap: 8, width: 360) do
      ui.row(gap: 12, align: :center, width: CUI.grow) do
        ui.icon_button(:play, "Play", size: :sm, variant: :secondary)
        ui.box(width: CUI.grow) { @progress = ui.waveform("wave", PEAKS, @progress, height: 34) }
        ui.text("0:42", size: 12, tabular: true, color: :text_muted)
      end
    end
  end
end
