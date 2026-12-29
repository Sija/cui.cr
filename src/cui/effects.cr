module CUI
  alias LoaderStyle = LibCUI::LoaderStyle

  # A tab of `Frame#tab_bar`. *badge* is a count on its icon.
  record TabBarItem, icon : Icon | String, label : String, badge : Int32 = 0

  # A track of `Frame#now_playing`. Without an *image* its tile has the color
  # *tile*.
  record Track, title : String, artist : String? = nil, duration : Time::Span = Time::Span.zero,
    image : Image? = nil, tile : Color | Token? = nil

  # The state to keep after `Frame#now_playing`. *skip* is -1 when the button for
  # the previous track was clicked, 1 for the next one and 0 otherwise.
  record Playback, playing : Bool, position : Time::Span, skip : Int32 = 0
end

# The effects show their final state when reduced motion is on.
class CUI::Frame
  # Text with a highlight that sweeps across it, for work in progress. *speed* is
  # in sweeps per second.
  def shimmer_text(content : String, *, size : Number = 0, font : Font = :body,
                   color : Color | Token? = nil, wrap : Bool = true, speed : Number = 0,
                   width : Size | Number? = nil) : Nil
    opts = text_effect(size, font, color, wrap, width)
    opts.speed = speed.to_f32
    LibCUI.shimmer_text_ex(self, content, pointerof(opts))
  end

  # Types the text, at *speed* characters per second. It goes on when the text
  # grows, as with a streamed answer. Returns true once it is complete.
  def typewriter(id : String, content : String, *, size : Number = 0, font : Font = :body,
                 color : Color | Token? = nil, wrap : Bool = true, speed : Number = 0,
                 delay : Time::Span = Time::Span.zero, caret : Bool = false,
                 width : Size | Number? = nil) : Bool
    opts = text_effect(size, font, color, wrap, width)
    opts.speed = speed.to_f32
    opts.delay = delay.total_seconds.to_f32
    opts.caret = caret
    LibCUI.typewriter_ex(self, id, content, pointerof(opts))
  end

  # Fades the words in one after another when the text appears or changes.
  def text_reveal(id : String, content : String, *, size : Number = 0, font : Font = :body,
                  color : Color | Token? = nil, wrap : Bool = true,
                  delay : Time::Span = Time::Span.zero, width : Size | Number? = nil) : Nil
    opts = text_effect(size, font, color, wrap, width)
    opts.delay = delay.total_seconds.to_f32
    LibCUI.text_reveal_ex(self, id, content, pointerof(opts))
  end

  # Shows one of *words* at a time, each for *interval*.
  def word_rotate(id : String, words : Array(String), *, interval : Time::Span = 2.seconds,
                  size : Number = 0, font : Font = :body, color : Color | Token? = nil) : Nil
    raise ArgumentError.new("Expected a positive interval") unless interval.positive?
    opts = text_effect(size, font, color, true, nil)
    LibCUI.word_rotate_ex(self, id, kept_labels(words), words.size, interval.total_seconds.to_f32, pointerof(opts))
  end

  # A formatted number, such as `"$64,210"`, whose digits roll when they change.
  def number_roll(id : String, content : String, *, size : Number = 0, font : Font = :body,
                  color : Color | Token? = nil) : Nil
    opts = text_effect(size, font, color, true, nil)
    LibCUI.number_roll_ex(self, id, content, pointerof(opts))
  end

  private def text_effect(size, font, color, wrap, width) : LibCUI::TextFxOpts
    LibCUI::TextFxOpts.new(font: font.value, size: size.to_f32, color: paint(color),
      width: extent(width), nowrap: !wrap)
  end

  # Text painted in a gradient, which drifts when *animate* is on.
  def gradient_text(content : String, *, from : Color | Token? = nil, to : Color | Token? = nil,
                    animate : Bool = false, size : Number = 0, font : Font = :body,
                    width : Size | Number? = nil) : Nil
    opts = LibCUI::GradientTextOpts.new(font: font.value, size: size.to_f32, from: paint(from),
      to: paint(to), animate: animate, width: extent(width))
    LibCUI.gradient_text_ex(self, content, pointerof(opts))
  end

  # A card with a light that follows the pointer. *beam* sends another one around
  # its edge.
  def spotlight(id : String, *, width : Size | Number? = nil, height : Size | Number? = nil,
                pad : Number = 0, gap : Number = 0, color : Color | Token? = nil,
                beam : Bool = false, &) : Nil
    opts = LibCUI::SpotlightOpts.new(width: extent(width), height: extent(height), pad: pad.to_f32,
      gap: gap.to_f32, color: paint(color), beam: beam)
    LibCUI.spotlight_begin(self, id, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.spotlight_end(self)
    end
  end

  # An animation for work without a known end.
  def loader(style : LoaderStyle = :dots, *, size : Number = 0, color : Color | Token? = nil) : Nil
    opts = LibCUI::LoaderOpts.new(style: style, size: size.to_f32, color: paint(color))
    LibCUI.loader_ex(self, pointerof(opts))
  end

  # A row of icons that grow under the pointer. Fill it with `#dock_item` and
  # `#dock_separator`.
  #
  # ```
  # ui.dock("apps") do
  #   ui.dock_item(CUI::Icon::Mail, "Mail", badge: 3) { open_mail }
  # end
  # ```
  def dock(id : String, *, size : Number = 0, magnify : Number = 0, &) : Nil
    opts = LibCUI::DockOpts.new(size: size.to_f32, magnify: magnify.to_f32)
    LibCUI.dock_begin(self, id, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.dock_end(self)
    end
  end

  # An icon of a `#dock`. *running* puts a dot under it. Returns true when
  # clicked.
  activatable def dock_item(icon : Icon | String, label : String, *, color : Color | Token? = nil,
                            running : Bool = false, badge : Int32 = 0) : Bool
    opts = LibCUI::DockItemOpts.new(color: paint(color), running: running, badge: badge)
    LibCUI.dock_item_ex(self, glyph(icon), label, pointerof(opts))
  end

  def dock_separator : Nil
    LibCUI.dock_separator(self)
  end

  # Tabs along the bottom of a narrow window. Returns the index to keep for the
  # next frame. Without *labels* only the selected tab shows its own.
  def tab_bar(id : String, items : Array(TabBarItem), selected : Int32, *, labels : Bool = true,
              width : Size | Number? = nil) : Int32
    check_choice(items, selected)
    entries = kept(items.map do |item|
      LibCUI::TabBarItem.new(icon: glyph(item.icon), label: cstr(item.label), badge: item.badge)
    end)
    opts = LibCUI::TabBarOpts.new(width: extent(width), labels_on_selected_only: !labels)
    LibCUI.tab_bar_ex(self, id, entries, items.size, pointerof(selected), pointerof(opts))
    selected
  end

  # A large switch with an icon. *detail* replaces "On" and "Off". Returns the
  # state to keep for the next frame.
  def control_tile(label : String, on : Bool, *, icon : Icon | String? = nil, detail : String? = nil,
                   color : Color | Token? = nil, wide : Bool = false,
                   width : Size | Number? = nil) : Bool
    opts = LibCUI::TileOpts.new(color: paint(color), width: extent(width), wide: wide)
    opts.icon = glyph(icon)
    opts.detail = cstr(detail)
    LibCUI.control_tile_ex(self, label, pointerof(on), pointerof(opts))
    on
  end

  # Bars from *peaks*, each from 0 to 1.
  def waveform(id : String, peaks : Enumerable, *, bar : Number = 0, gap : Number = 0,
               color : Color | Token? = nil, width : Size | Number? = nil, height : Number = 0) : Nil
    draw_waveform(id, peaks, Pointer(Float32).null, bar, gap, color, width, height)
  end

  # Bars of a recording of which the part up to *progress*, from 0 to 1, was
  # played. A click or a drag seeks. Returns the progress to keep.
  def waveform(id : String, peaks : Enumerable, progress : Number, *, bar : Number = 0,
               gap : Number = 0, color : Color | Token? = nil, width : Size | Number? = nil,
               height : Number = 0) : Float32
    slide(progress, 0..1) do |value|
      draw_waveform(id, peaks, value, bar, gap, color, width, height)
    end
  end

  private def draw_waveform(id, peaks, progress, bar, gap, color, width, height) : Nil
    levels = floats(peaks)
    opts = LibCUI::WaveformOpts.new(width: extent(width), height: height.to_f32, bar: bar.to_f32,
      gap: gap.to_f32, color: paint(color))
    LibCUI.waveform_ex(self, id, kept(levels), levels.size, progress, pointerof(opts))
  end

  # A card with the controls of a player. It plays nothing itself: pass the
  # *position* on every frame.
  #
  # ```
  # playback = ui.now_playing("player", track, playing, position)
  # playing, position = playback.playing, playback.position
  # ```
  def now_playing(id : String, track : Track, playing : Bool, position : Time::Span, *,
                  compact : Bool = false, width : Size | Number? = nil) : Playback
    state = LibCUI::NowPlaying.new(art_color: paint(track.tile), position: position.total_seconds.to_f32,
      duration: track.duration.total_seconds.to_f32, playing: playing)
    state.title = cstr(track.title)
    state.artist = cstr(track.artist)
    track.image.try { |image| state.art = image.to_unsafe }
    opts = LibCUI::NowPlayingOpts.new(width: extent(width), compact: compact)
    events = LibCUI.now_playing_ex(self, id, pointerof(state), pointerof(opts))
    skip = 0
    skip -= 1 if events.bits_set?(LibCUI::PLAYER_PREV)
    skip += 1 if events.bits_set?(LibCUI::PLAYER_NEXT)
    position = state.position.seconds if events.bits_set?(LibCUI::PLAYER_SEEK)
    Playback.new(state.playing, position, skip)
  end
end
