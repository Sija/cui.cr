module CUI
  alias FormatAlign = LibCUI::FormatAlign
  alias FormatList = LibCUI::FormatList

  # The format of a text, for `Frame#format_bar`. *style* is the index of a
  # `TextStyle`, and `Tone::Neutral` the usual color.
  record TextFormat, style : Int32 = 0, size : Float32 = 16_f32, color : Tone = Tone::Neutral,
    bold : Bool = false, underline : Bool = false, link : Bool = false,
    align : FormatAlign = FormatAlign::Left, list : FormatList = FormatList::None

  # A style to choose in `Frame#format_bar`. *preview_size* is the size of its name in
  # the menu.
  record TextStyle, name : String, size : Float32, preview_size : Float32 = 14_f32,
    font : Font = Font::Body

  # The format to keep after `Frame#format_bar`, and which of its buttons were
  # clicked. *delete* was confirmed.
  record FormatResult, format : TextFormat, changed : Bool, link : Bool, delete : Bool, more : Bool

  # Another person, for `Frame#live_cursors` and `Frame#presence_pill`. The *name*
  # tells people apart. *x* and *y* are the place of their pointer. Without a color
  # and a tone, the name picks one.
  record LiveUser, name : String, x : Float32 = 0_f32, y : Float32 = 0_f32, says : String? = nil,
    color : Color | Token? = nil, tone : Tone = Tone::Neutral, speaking : Bool = false,
    away : Bool = false, avatar : Image? = nil

  # A button of `Frame#canvas_controls` that stays pressed while *on*.
  record CanvasToggle, label : String, icon : Icon | String, on : Bool = false

  # The toggles to keep after `Frame#canvas_controls`, whether the zoom changed and
  # whether the button to fit was clicked.
  record CanvasControlsResult, toggles : Array(CanvasToggle), zoomed : Bool, fit : Bool

  # An action of `Frame#selection_bar`.
  record SelectionAction, label : String, icon : Icon | String? = nil, tone : Tone = Tone::Neutral

  # The index of an action chosen in `Frame#selection_bar`, and whether the
  # selection was *cleared*.
  record SelectionBarResult, action : Int32?, cleared : Bool
end

class CUI::Frame
  # A floating bar for the format of selected text. *delete* and *more* add their
  # buttons.
  #
  # ```
  # result = ui.format_bar("format", format)
  # format = result.format
  # delete_selection if result.delete
  # ```
  def format_bar(id : String, format : TextFormat, *, styles : Array(TextStyle)? = nil,
                 colors : Array(Tone)? = nil, delete : Bool = true, more : Bool = true,
                 footer : String? = nil, footer_keys : String? = nil,
                 delete_question : String? = nil) : FormatResult
    check_choice(styles, format.style) if styles
    state = LibCUI::TextFormat.new(color: format.color, bold: format.bold, underline: format.underline,
      link: format.link, style: format.style, size: format.size, align: format.align, list: format.list)
    opts = LibCUI::FormatBarOpts.new(no_delete: !delete, no_more: !more)
    opts.footer = cstr(footer)
    opts.footer_keys = cstr(footer_keys)
    opts.delete_question = cstr(delete_question)
    if styles
      opts.styles = kept(styles.map do |style|
        LibCUI::TextStyle.new(name: cstr(style.name), size: style.size, preview_size: style.preview_size,
          font: style.font.value)
      end)
      opts.style_count = styles.size
    end
    if colors
      opts.colors = kept(colors)
      opts.color_count = colors.size
    end
    events = LibCUI.format_bar_ex(self, id, pointerof(state), pointerof(opts))
    changed = events.bits_set?(LibCUI::FORMAT_CHANGED)
    if changed
      format = TextFormat.new(state.style, state.size, state.color, state.bold, state.underline,
        state.link, state.align, state.list)
    end
    FormatResult.new(format, changed, link: events.bits_set?(LibCUI::FORMAT_LINK),
      delete: events.bits_set?(LibCUI::FORMAT_DELETE), more: events.bits_set?(LibCUI::FORMAT_MORE))
  end

  # The pointers of other people over the previous widget. They are points in it, or
  # in the canvas of *view*. *glide* moves them smoothly.
  def live_cursors(id : String, users : Array(LiveUser), *, view : NodeView? = nil, glide : Bool = true) : Nil
    opts = LibCUI::LiveCursorsOpts.new(no_glide: !glide)
    opts.view = view.to_unsafe if view
    LibCUI.live_cursors_ex(self, id, live_users(users), users.size, pointerof(opts))
  end

  # Who is here, as avatars. It names those who speak.
  def presence_pill(id : String, users : Array(LiveUser), *, size : Number = 0, max_visible : Int32 = 5) : Nil
    opts = LibCUI::PresencePillOpts.new(size: size.to_f32, max_visible: positive(max_visible))
    LibCUI.presence_pill_ex(self, id, live_users(users), users.size, pointerof(opts))
  end

  private def live_users(users : Array(LiveUser)) : LibCUI::LiveUser*
    kept(users.map do |user|
      LibCUI::LiveUser.new(name: cstr(user.name), color: paint(user.color), tone: user.tone, x: user.x,
        y: user.y, says: cstr(user.says), speaking: user.speaking, away: user.away,
        avatar: user.avatar.try(&.to_unsafe) || LibCUI::Texture.zero)
    end)
  end

  # A ring around the previous widget, for what someone else selected.
  def selection_ring(color : Color | Token, *, name : String? = nil, radius : Number = 0) : Nil
    opts = LibCUI::SelectionRingOpts.new(radius: radius.to_f32)
    opts.name = cstr(name)
    LibCUI.selection_ring_ex(self, paint(color), pointerof(opts))
  end

  # Buttons over the previous widget to zoom *view*, with your own *toggles*. *content*
  # is the area of the canvas to fit. Without it, the result only reports the click.
  #
  # *steps* are the zooms in ascending order. *start_side* moves the buttons to the
  # left edge.
  def canvas_controls(id : String, view : NodeView, *, toggles : Array(CanvasToggle) = [] of CanvasToggle,
                      content : Rect? = nil, steps : Enumerable? = nil, fit : Bool = true,
                      start_side : Bool = false) : CanvasControlsResult
    flags = kept(toggles.map(&.on))
    entries = toggles.map_with_index do |toggle, index|
      LibCUI::CanvasToggle.new(icon: glyph(toggle.icon), label: cstr(toggle.label), on: flags + index)
    end
    opts = LibCUI::CanvasControlsOpts.new(toggles: kept(entries), toggle_count: entries.size,
      no_fit: !fit, start_side: start_side)
    opts.content = content if content
    if steps
      zooms = floats(steps)
      opts.steps = kept(zooms)
      opts.step_count = zooms.size
    end
    events = LibCUI.canvas_controls_ex(self, id, view, pointerof(opts))
    if events.bits_set?(LibCUI::CANVAS_TOGGLED)
      toggles = toggles.map_with_index { |toggle, index| toggle.copy_with(on: flags[index]) }
    end
    CanvasControlsResult.new(toggles, zoomed: events.bits_set?(LibCUI::CANVAS_ZOOMED),
      fit: events.bits_set?(LibCUI::CANVAS_FIT))
  end

  # A picture with a title on it, such as an export. *badge* is a small text in its
  # corner, and *aspect* its height over its width. Returns true when clicked.
  activatable def result_card(id : String, image : Image, title : String, *, caption : String? = nil,
                              badge : String? = nil, badge_tone : Tone = :neutral,
                              width : Size | Number? = nil, aspect : Number = 0) : Bool
    opts = LibCUI::ResultCardOpts.new(badge_tone: badge_tone, image_w: image.width, image_h: image.height,
      width: extent(width), aspect: aspect.to_f32)
    opts.caption = cstr(caption)
    opts.badge = cstr(badge)
    LibCUI.result_card_ex(self, id, image, cstr(title), pointerof(opts))
  end

  # A bar under the previous widget while *count* of its items are selected. Escape
  # clears them too, unless *escape* is off. *anchor* is another widget to put it
  # under, and has to be given for a list made of a `#column`: `ui.id("list")`.
  #
  # ```
  # bar = ui.selection_bar("bulk", chosen.size, [CUI::SelectionAction.new("Delete", tone: :danger)])
  # chosen.clear if bar.cleared
  # ```
  def selection_bar(id : String, count : Int32, actions : Array(SelectionAction), *,
                    anchor : Id? = nil, escape : Bool = true) : SelectionBarResult
    raise ArgumentError.new("Expected a nonnegative count") if count < 0
    entries = kept(actions.map do |action|
      LibCUI::SelectionAction.new(icon: glyph(action.icon), label: cstr(action.label), tone: action.tone)
    end)
    opts = LibCUI::SelectionBarOpts.new(anchor: anchor || Id.zero, no_escape: !escape)
    chosen = LibCUI.selection_bar_ex(self, id, count, entries, actions.size, pointerof(opts))
    SelectionBarResult.new(found(chosen), chosen == LibCUI::SELECTION_CLEARED)
  end
end
