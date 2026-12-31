module CUI
  # A section listed by `Frame#toc`, at the `Frame#toc_anchor` called *anchor*.
  # *level* indents it, up to 4.
  record TocItem, title : String, anchor : String, level : Int32 = 0

  # A step of `Frame#checklist`. *action* labels the button of the first step that
  # is not done.
  record ChecklistStep, title : String, description : String? = nil,
    action : String? = nil, done : Bool = false

  # The updated steps of `Frame#checklist`, and the index of the step whose action
  # was clicked.
  record ChecklistResult, steps : Array(ChecklistStep), action : Int32?

  # A step of `Frame#tour`. *target* is the `Frame#last_id` of a widget. Without it
  # the card shows in the middle.
  record TourStep, title : String, body : String? = nil, target : Id? = nil,
    placement : Placement = Placement::BottomStart
end

class CUI::Frame
  # A card that shows while the pointer rests on the previous widget or on the
  # card, whose block runs meanwhile.
  def hover_card(id : String, *, placement : Placement = :bottom_start, width : Number = 0,
                 delay : Time::Span = 0.45.seconds, &) : Nil
    opts = LibCUI::HoverCardOpts.new(placement: placement, width: width.to_f32,
      delay: explicit(delay.total_seconds))
    return unless LibCUI.hover_card_begin(self, id, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.hover_card_end(self)
    end
  end

  # A question at the previous widget. Open it with `#open_popover`. Returns true
  # when confirmed.
  #
  # ```
  # ui.button("Delete") { ui.open_popover("delete") }
  # ui.confirm_popover("delete", title: "Delete this file?", danger: true) { delete }
  # ```
  activatable def confirm_popover(id : String, *, title : String? = nil, description : String? = nil,
                                  confirm_label : String? = nil, cancel_label : String? = nil,
                                  danger : Bool = false, placement : Placement = :bottom_start) : Bool
    opts = LibCUI::ConfirmPopoverOpts.new(danger: danger, placement: placement)
    opts.title = cstr(title)
    opts.description = cstr(description)
    opts.confirm_label = cstr(confirm_label)
    opts.cancel_label = cstr(cancel_label)
    confirmed = LibCUI.confirm_popover_ex(self, id, pointerof(opts))
    note_picker(id, :confirm_popover)
    confirmed
  end

  # Text cut to a few *lines*, with a button to show the rest. *fade_to* is the
  # color behind it. Returns true when it was folded or unfolded.
  def expandable_text(id : String, content : String, *, lines : Int32 = 3, size : Number = 0,
                      color : Color | Token? = nil, fade_to : Color | Token? = nil) : Bool
    opts = LibCUI::ExpandableTextOpts.new(lines: positive(lines), size: size.to_f32,
      color: paint(color), fade_to: paint(fade_to))
    LibCUI.expandable_text_ex(self, id, content, pointerof(opts))
  end

  # A card that folds under its header. The block runs while it is open or
  # closing. Returns the open state to keep for the next frame.
  def expandable_card(title : String, open : Bool, *, description : String? = nil,
                      icon : Icon | String? = nil, badge : String? = nil,
                      badge_tone : Tone = :neutral, &) : Bool
    expandable_section(title, pointerof(open), description, icon, badge, badge_tone) { yield self }
    open
  end

  # A card whose open state can also change inside its block.
  def expandable_card(title : String, state : Disclosure, *, description : String? = nil,
                      icon : Icon | String? = nil, badge : String? = nil,
                      badge_tone : Tone = :neutral, &) : Nil
    expandable_section(title, state.to_unsafe, description, icon, badge, badge_tone) { yield self }
  end

  private def expandable_section(title, open : Bool*, description, icon, badge, badge_tone, &) : Nil
    opts = LibCUI::ExpandableCardOpts.new(badge_tone: badge_tone)
    opts.description = cstr(description)
    opts.icon = glyph(icon)
    opts.badge = cstr(badge)
    return unless LibCUI.expandable_card_begin(self, title, open, pointerof(opts))
    begin
      yield
    ensure
      LibCUI.expandable_card_end(self)
    end
  end

  # The sections of the `#scroll` area called *scroll_id*, which a click scrolls
  # to. Call it in the same scope. Returns the index of the section in view.
  def toc(scroll_id : String, items : Array(TocItem)) : Int32?
    entries = kept(items.map do |item|
      LibCUI::TocItem.new(title: cstr(item.title), anchor: cstr(item.anchor), level: item.level)
    end)
    index = LibCUI.toc(self, scroll_id, entries, items.size)
    found index
  end

  # Marks the start of a section for `#toc`.
  def toc_anchor(name : String) : Nil
    LibCUI.toc_anchor(self, name)
  end

  # An announcement across the top of a view, shown while *state* is open.
  # Returns true when the button labelled *action* is clicked.
  activatable def banner(content : String, state : Disclosure? = nil, *, tone : Tone = :neutral,
                         icon : Icon | String? = nil, action : String? = nil,
                         dismissible : Bool = !state.nil?) : Bool
    opts = LibCUI::BannerOpts.new(tone: tone, dismissible: dismissible)
    opts.icon = glyph(icon)
    opts.action = cstr(action)
    open = true
    LibCUI.banner_ex(self, content, state ? state.to_unsafe : pointerof(open), pointerof(opts))
  end

  # The time left, as days, hours, minutes and seconds. Call it on every frame:
  # it draws the next ones itself.
  def countdown(id : String, left : Time::Span, *, days : Bool = true, compact : Bool = false) : Nil
    opts = LibCUI::CountdownOpts.new(hide_days: !days, compact: compact)
    LibCUI.countdown_ex(self, id, left.total_seconds, pointerof(opts))
  end

  # Steps to get started, with their progress. A click on a circle marks a step as
  # done or not.
  #
  # ```
  # result = ui.checklist("start", steps)
  # steps = result.steps
  # invite if result.action == 1
  # ```
  def checklist(id : String, steps : Array(ChecklistStep), *, title : String? = nil,
                description : String? = nil) : ChecklistResult
    entries = steps.map do |step|
      LibCUI::CheckStep.new(title: cstr(step.title), description: cstr(step.description),
        action: cstr(step.action), done: step.done)
    end
    opts = LibCUI::ChecklistOpts.new
    opts.title = cstr(title)
    opts.description = cstr(description)
    action = LibCUI.checklist_ex(self, id, entries, entries.size, pointerof(opts))
    if steps.each_with_index.any? { |step, index| step.done != entries[index].done }
      steps = steps.map_with_index { |step, index| step.copy_with(done: entries[index].done) }
    end
    ChecklistResult.new(steps, found(action))
  end

  # Covers the content of the block until it is clicked, such as a secret or a
  # spoiler. Returns whether it is revealed, to keep for the next frame. *toggle*
  # covers it again on the next click.
  def veil(id : String, revealed : Bool, *, label : String? = nil, hint : String? = nil,
           toggle : Bool = false, radius : Number = 0, color : Color | Token? = nil,
           width : Size | Number? = nil, &) : Bool
    opts = LibCUI::VeilOpts.new(toggle: toggle, radius: radius.to_f32, color: paint(color), width: extent(width))
    opts.label = cstr(label)
    opts.hint = cstr(hint)
    LibCUI.veil_begin_ex(self, id, pointerof(revealed), pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.veil_end(self)
    end
    revealed
  end

  # Points at one widget after the other and explains it. Returns the step to keep
  # for the next frame, which is `nil` once the tour ends. Call it after the
  # widgets.
  #
  # ```
  # ui.button("Export")
  # steps = [CUI::TourStep.new("Export", "Saves a copy.", ui.last_id)]
  # step = ui.tour("intro", steps, step)
  # ```
  def tour(id : String, steps : Array(TourStep), step : Int32?, *, width : Number = 300,
           padding : Number = 6, block_target : Bool = false, next_label : String? = nil,
           back_label : String? = nil, done_label : String? = nil) : Int32?
    return unless step
    raise ArgumentError.new("Invalid step") unless 0 <= step < steps.size
    entries = kept(steps.map do |entry|
      LibCUI::TourStep.new(target: entry.target || Id.zero, title: cstr(entry.title),
        body: cstr(entry.body), placement: entry.placement)
    end)
    opts = LibCUI::TourOpts.new(width: positive(width).to_f32, padding: explicit(padding), block_target: block_target)
    opts.next_label = cstr(next_label)
    opts.back_label = cstr(back_label)
    opts.done_label = cstr(done_label)
    current = step
    LibCUI.tour_ex(self, id, entries, steps.size, pointerof(current), pointerof(opts))
    found current
  end
end
