# Music player: generated cover art, a track list, a "made for you" grid and a
# transport bar. Shows custom painting mixed with stock components.
require "../src/cui"
require "./support/canvas"

class Music < CUI::View
  # Cover art: flat shapes in a few printed colors, like a screen printed sleeve.
  enum Cover
    Sun
    Bands
    Corner
    Rings
    Dots
    Horizon

    # The background and two inks.
    def colors : {CUI::Color, CUI::Color, CUI::Color}
      background, first, second = case self
                                  in .sun?     then {0xc8553d, 0xf2e8cf, 0x2d3047} # Terracotta, cream, ink.
                                  in .bands?   then {0x2d3047, 0xe0a458, 0xf2e8cf} # Ink, ochre, cream.
                                  in .corner?  then {0x5b8e7d, 0xf2e8cf, 0x2d3047} # Sage.
                                  in .rings?   then {0xe0a458, 0x2d3047, 0xc8553d} # Ochre.
                                  in .dots?    then {0x1f3a5f, 0x8fb8de, 0xf2e8cf} # Navy, sky.
                                  in .horizon? then {0xf2e8cf, 0xc8553d, 0x2d3047} # Cream.
                                  end
      {CUI::Color.rgb(background), CUI::Color.rgb(first), CUI::Color.rgb(second)}
    end
  end

  record Track, title : String, artist : String, album : String, length : Int32, cover : Cover
  record Playlist, name : String, detail : String, cover : Cover

  TRACKS = [
    Track.new("Low Tide", "Marlow Avenue", "Night Shift", 222, :sun),
    Track.new("Static Bloom", "Velvet Circuit", "Soft Machines", 247, :bands),
    Track.new("Low Orbit", "Kaito Mori", "Satellites", 198, :corner),
    Track.new("Paper Lanterns", "The Quiet Hours", "Ember", 263, :rings),
    Track.new("Glass Harbor", "Ilse Varga", "Tidal", 231, :dots),
    Track.new("After Hours", "Hollis & Grey", "Night Shift", 214, :sun),
    Track.new("Signal / Noise", "Pale Static", "Frequencies", 276, :horizon),
  ]

  LIBRARY = [
    Playlist.new("Late Night Coding", "48 songs", :sun),
    Playlist.new("Deep Focus", "112 songs", :bands),
    Playlist.new("Long Drive", "64 songs", :corner),
    Playlist.new("Morning Coffee", "37 songs", :rings),
    Playlist.new("Rainy Afternoons", "29 songs", :horizon),
  ]

  MIXES = [
    Playlist.new("Daily Mix 1", "Hollis & Grey, Kaito Mori and more", :corner),
    Playlist.new("Focus Flow", "Instrumental, no lyrics", :rings),
    Playlist.new("Discover Weekly", "New music picked for you", :dots),
    Playlist.new("Release Radar", "Fresh from artists you follow", :horizon),
  ]

  PAGES = {"Home" => CUI::Icon::House, "Browse" => CUI::Icon::Compass, "Radio" => CUI::Icon::Radio}

  @page = "Home"
  @playlist : Playlist = LIBRARY.first
  @playing = 0
  @paused = false
  @shuffle = false
  @liked : Set(Track) = Set{TRACKS[0], TRACKS[2]}
  @position = 74_f32 # In seconds.
  @volume = 70_f32
  @time = Time::Span.zero
  @search = CUI::TextBuffer.new(capacity: 63)
  @drawer = CUI::Disclosure.new # The library on a narrow window.

  def render(ui : CUI::Frame)
    play(ui)
    @paused = !@paused if !ui.wants_keyboard? && ui.key_pressed?(:space)
    narrow = compact?(ui)
    @drawer.close unless narrow

    ui.column(width: CUI.grow, height: CUI.grow, background: :background) do
      ui.row(width: CUI.grow, height: CUI.grow, align: :stretch) do
        unless narrow
          sidebar(ui)
          ui.separator
        end
        ui.column(width: CUI.grow) do
          top_bar(ui)
          ui.scroll(id: "main", pad: narrow ? 16 : 32, gap: narrow ? 20 : 28, fade_edges: true) do
            hero(ui)
            track_list(ui)
            made_for_you(ui)
          end
        end
      end
      ui.separator
      player_bar(ui)
    end
    ui.sheet("Tempo", @drawer, side: :left, size: 300) { library(ui) }
  end

  private def compact?(ui) : Bool
    ui.viewport.x < 820
  end

  private def track : Track
    TRACKS[@playing]
  end

  # Moves the clock on, and to the next track at the end of this one.
  private def play(ui)
    now = ui.time
    passed = @time.positive? ? Math.min(now - @time, 0.25.seconds) : Time::Span.zero
    @time = now
    return if @paused
    @position += passed.total_seconds.to_f32
    skip if @position >= track.length
    ui.request_redraw # Keeps the clock and the equalizer moving.
  end

  private def skip(tracks = 1)
    @playing = (@playing + tracks) % TRACKS.size
    @position = 0_f32
  end

  private def sidebar(ui)
    ui.column(width: 248, height: CUI.grow, background: :surface_muted, pad: 12, gap: 2) do
      ui.row(gap: 10, pad_x: 6, pad_top: 4, pad_bottom: 14, align: :center) do
        ui.stack(width: 26, height: 26, radius: 13, background: :accent, align: :center, justify: :center) do
          ui.icon(:audio_lines, size: 14, color: :accent_foreground)
        end
        ui.text("Tempo", font: :medium, size: 15)
      end
      library(ui)
    end
  end

  # Navigation and playlists: in the sidebar, or in a drawer on a narrow window.
  private def library(ui)
    PAGES.each do |page, icon|
      ui.nav_item(page, icon: icon, selected: page == @page, group: "nav") do
        @page = page
        @drawer.close
      end
    end
    ui.box(height: 14) { }
    ui.row(pad_right: 4, align: :center) do
      ui.box(width: CUI.grow) { ui.nav_section("Your library") }
      ui.icon_button(:plus, "New playlist", size: :sm)
    end
    ui.scope("library") do
      LIBRARY.each { |playlist| ui.scope(playlist.name) { playlist_row(ui, playlist) } }
    end
  end

  private def playlist_row(ui, playlist)
    ui.stack(width: CUI.grow, height: 52) do
      if ui.row_background("bg", selected: playlist == @playlist)
        @playlist = playlist
        @drawer.close
      end
      ui.row(width: CUI.grow, height: CUI.grow, pad_x: 8, gap: 12, align: :center) do
        cover(ui, "art", playlist.cover, 38, radius: 8)
        ui.column(width: CUI.grow) do
          ui.text(playlist.name, font: :medium, size: 13, wrap: false)
          ui.text(playlist.detail, size: 12, color: :text_muted, wrap: false)
        end
      end
    end
  end

  private def top_bar(ui)
    narrow = compact?(ui)
    ui.row(width: CUI.grow, pad_x: narrow ? 12 : 32, pad_y: 14, gap: 8, align: :center) do
      if narrow
        ui.icon_button(:menu, "Library") { @drawer.open }
      else
        ui.icon_button(:chevron_left, "Back")
        ui.icon_button(:chevron_right, "Forward")
      end
      ui.box(width: CUI.grow(4), max_width: 320) do
        ui.search("search", @search, placeholder: "Songs, artists, podcasts")
      end
      ui.spacer
      ui.icon_button(:bell, "What's new")
      ui.avatar("Mara Quinn", size: 30)
    end
  end

  private def hero(ui)
    narrow = compact?(ui)
    ui.row(width: CUI.grow, gap: narrow ? 20 : 28, align: :end, wrap: true) do
      cover(ui, "hero-art", :sun, narrow ? 148 : 196, radius: 16)
      ui.column(gap: 10, width: CUI.grow, min_width: 260) do
        ui.text("Late Night Coding", font: :display, size: narrow ? 32 : 44, line_height: 1.1)
        ui.text("Warm synths and steady beats for the hours after everyone has logged off.", color: :text_secondary)
        ui.row(gap: 8, align: :center) do
          ui.avatar("Mara Quinn", size: 22)
          ui.text("Mara Quinn", font: :medium, size: 13)
          ui.text("·  48 songs  ·  3 h 12 min", size: 13, color: :text_muted)
        end
        ui.box(height: 4) { }
        hero_actions(ui)
      end
    end
  end

  private def hero_actions(ui)
    ui.row(gap: 8, align: :center, wrap: true) do
      ui.button(@paused ? "Play" : "Pause", icon: play_icon, variant: :primary, size: :lg) { @paused = !@paused }
      ui.button("Shuffle", icon: :shuffle, size: :lg,
        variant: @shuffle ? CUI::ButtonVariant::Secondary : CUI::ButtonVariant::Outline) { @shuffle = !@shuffle }
      ui.icon_button(:heart, "Save to library", size: :lg)
      ui.icon_button(:download, "Download", size: :lg)
      ui.menu("More", icon: :ellipsis, icon_only: true, variant: :ghost) do
        ui.menu_item("Add to queue", icon: :list)
        ui.menu_item("Share", icon: :share2)
      end
    end
  end

  private def play_icon : CUI::Icon
    @paused ? CUI::Icon::Play : CUI::Icon::Pause
  end

  private def track_list(ui)
    # A phone shows the title, the artist and the length.
    album = ui.viewport.x >= 600
    ui.column(width: CUI.grow, gap: 2) do
      ui.row(width: CUI.grow, pad_x: 14, pad_top: 0, pad_bottom: 8, gap: 14, align: :center) do
        ui.text("#", size: 12, color: :text_muted, width: 18, align: :center)
        ui.text("Title", size: 12, color: :text_muted, width: CUI.grow)
        ui.text("Album", size: 12, color: :text_muted, width: 180) if album
        ui.box(width: 28) { }
        ui.box(width: 44, align: :end) { ui.icon(:clock, size: 14, color: :text_muted) }
      end
      ui.separator
      ui.box(height: 6) { }
      ui.scope("tracks") do
        TRACKS.each_with_index do |track, index|
          ui.scope(index) { track_row(ui, track, index, album) }
        end
      end
    end
  end

  private def track_row(ui, track, index, album)
    playing = index == @playing
    ui.stack(width: CUI.grow, height: 56) do
      if ui.row_background("bg", selected: playing)
        @playing = index
        @position = 0_f32
        @paused = false
      end
      ui.row(width: CUI.grow, height: CUI.grow, pad_x: 14, gap: 14, align: :center) do
        if playing && !@paused
          equalizer(ui)
        else
          ui.text((index + 1).to_s, size: 13, color: playing ? CUI::Token::Accent : CUI::Token::TextMuted,
            width: 18, align: :center, tabular: true)
        end
        ui.row(gap: 12, width: CUI.grow, align: :center) do
          cover(ui, "art", track.cover, 40, radius: 8)
          ui.column(gap: 1, width: CUI.grow) do
            ui.text(track.title, font: :medium, wrap: false, color: playing ? CUI::Token::Accent : CUI::Token::Foreground)
            ui.text(track.artist, size: 13, color: :text_secondary, wrap: false)
          end
        end
        ui.text(track.album, size: 13, color: :text_secondary, width: 180, wrap: false) if album
        like_button(ui, track)
        ui.text(clock(track.length), size: 13, color: :text_secondary, width: 44, align: :end, tabular: true)
      end
    end
  end

  private def like_button(ui, track)
    liked = @liked.includes?(track)
    ui.icon_button(:heart, liked ? "Remove from liked" : "Like", size: :sm,
      color: liked ? CUI::Token::Accent : CUI::Token::TextMuted) do
      liked ? @liked.delete(track) : @liked.add(track)
    end
  end

  private def made_for_you(ui)
    ui.row(width: CUI.grow, align: :center) do
      ui.text("Made for you", font: :display, size: 20, width: CUI.grow)
      ui.button("Show all", variant: :ghost, size: :sm, icon_right: :arrow_right)
    end
    ui.grid(columns: 4, min_column_width: 160, gap: 16, width: CUI.grow) do
      MIXES.each do |mix|
        ui.scope(mix.name) do
          ui.card(pad: 12, gap: 10, hoverable: true) do
            cover(ui, "art", mix.cover, CUI.grow, 150, radius: 10)
            ui.column(gap: 2, width: CUI.grow) do
              ui.text(mix.name, font: :medium, wrap: false)
              ui.text(mix.detail, size: 12, color: :text_secondary, wrap: false)
            end
          end
        end
      end
    end
  end

  private def player_bar(ui)
    narrow = compact?(ui)
    ui.row(width: CUI.grow, height: narrow ? 72 : 84, pad_x: narrow ? 12 : 20, gap: narrow ? 8 : 24,
      align: :center, background: :surface) do
      now_playing(ui, narrow ? CUI.grow : CUI.px(300))
      if narrow # A mini player: play and skip; the full controls need the width.
        play_button(ui)
        ui.icon_button(:skip_forward, "Next") { skip }
      else
        transport(ui)
        ui.row(width: 300, gap: 8, align: :center, justify: :end) do
          ui.icon_button(:mic, "Lyrics", size: :sm)
          ui.icon_button(:list, "Queue", size: :sm)
          ui.icon(@volume > 0 ? CUI::Icon::Volume2 : CUI::Icon::VolumeX, color: :text_secondary)
          @volume = ui.slider("##volume", @volume, 0..100, width: 110)
        end
      end
    end
  end

  private def now_playing(ui, width)
    track = self.track
    ui.row(width: width, gap: 12, align: :center) do
      cover(ui, "now-art", track.cover, 52, radius: 10)
      ui.column(gap: 2, width: CUI.grow) do
        ui.text(track.title, font: :medium, wrap: false)
        ui.text(track.artist, size: 12, color: :text_secondary, wrap: false)
      end
      like_button(ui, track)
    end
  end

  private def play_button(ui)
    ui.icon_button(play_icon, @paused ? "Play" : "Pause", variant: :primary, size: :lg) { @paused = !@paused }
  end

  private def transport(ui)
    length = track.length
    ui.column(width: CUI.grow, gap: 6, align: :center) do
      ui.row(gap: 10, align: :center) do
        ui.icon_button(:shuffle, "Shuffle", size: :sm, selected: @shuffle,
          color: @shuffle ? CUI::Token::Accent : nil) { @shuffle = !@shuffle }
        ui.icon_button(:skip_back, "Previous") { skip(-1) }
        play_button(ui)
        ui.icon_button(:skip_forward, "Next") { skip }
        ui.icon_button(:repeat, "Repeat", size: :sm)
      end
      ui.row(width: CUI.grow, gap: 12, align: :center) do
        ui.text(clock(@position.to_i), size: 12, color: :text_muted, tabular: true, width: 36, align: :end)
        @position = ui.slider("##position", @position, 0..length, width: CUI.grow)
        ui.text(clock(length), size: 12, color: :text_muted, tabular: true, width: 36)
      end
    end
  end

  private def clock(seconds) : String
    "%d:%02d" % seconds.divmod(60)
  end

  # Bars that move beside the playing track.
  private def equalizer(ui)
    time = @time.total_seconds.to_f32
    ui.canvas("eq", 18, 16) do |canvas, area|
      3.times do |index|
        height = 4 + 8 * (0.5_f32 + 0.5_f32 * Math.sin(time * 6 + index * 1.9_f32))
        canvas.rect({area.x + 2 + index * 4.5_f32, area.y + area.h - 2 - height, 3, height}, :accent, radius: 1)
      end
    end
  end

  private def cover(ui, id, cover : Cover, width, height = width, *, radius)
    ui.canvas(id, width, height) { |canvas, area| paint_cover(canvas, area, cover, radius) }
  end

  private def paint_cover(canvas, area, cover, radius)
    background, first, second = cover.colors
    x, y, size = area.x, area.y, area.w
    canvas.rect(area, background, radius: radius)
    canvas.clip(area) do
      case cover
      in .sun? # A low sun and a small moon.
        canvas.circle({x + size * 0.62_f32, y + size * 0.70_f32}, size * 0.36_f32, first)
        canvas.circle({x + size * 0.24_f32, y + size * 0.26_f32}, size * 0.09_f32, second)
      in .bands?
        {first, second, first}.each_with_index do |color, index|
          canvas.rect({x, y + size * (0.22_f32 + index * 0.2_f32), size, size * 0.09_f32}, color)
        end
      in .corner? # A quarter disc in the corner, a bar across.
        canvas.circle({x, y + size}, size * 0.62_f32, first)
        canvas.rect({x + size * 0.5_f32, y + size * 0.18_f32, size * 0.34_f32, size * 0.08_f32}, second)
      in .rings?
        {3 => first, 2 => second, 1 => first}.each do |ring, color|
          canvas.arc({x + size * 0.5_f32, y + size * 0.5_f32}, size * 0.12_f32 * ring, 0, Math::TAU, color, width: size * 0.035_f32)
        end
      in .dots? # A grid of dots, one out of place.
        4.times do |row|
          4.times do |column|
            canvas.circle({x + size * (0.2_f32 + column * 0.2_f32), y + size * (0.2_f32 + row * 0.2_f32)}, size * 0.045_f32,
              row == 1 && column == 2 ? second : first)
          end
        end
      in .horizon? # Half a disc on a line.
        canvas.circle({x + size * 0.5_f32, y + size * 0.58_f32}, size * 0.3_f32, first)
        canvas.rect({x, y + size * 0.58_f32, size, size * 0.42_f32}, background)
        canvas.rect({x + size * 0.1_f32, y + size * 0.58_f32, size * 0.8_f32, size * 0.025_f32}, second)
      end
    end
  end
end

music = Music.new
CUI.run("Tempo", width: 1440, height: 1180, theme: :dark, accent: :coral) { |ui| music.render(ui) }
