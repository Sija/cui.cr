module CUI
  alias Status = LibCUI::Status

  # An icon with a count, for `Frame#reactions`. *active* marks your own.
  record Reaction, icon : Icon | String, count : Int32 = 0, active : Bool = false

  # An action of `Frame#speed_dial`.
  record SpeedAction, label : String, icon : Icon | String

  # An action behind a `Frame#swipe_item`.
  record SwipeAction, label : String, icon : Icon | String? = nil, tone : Tone = Tone::Neutral

  # A choice of `Frame#theme_switcher`.
  enum ThemeChoice
    Light
    Dark
    System
  end
end

class CUI::Frame
  # A button with a menu of related actions. Returns 0 for the button itself, a
  # number from 1 for an item of the menu, and `nil` otherwise.
  #
  # ```
  # case ui.split_button("Merge", ["Squash and merge", "Rebase and merge"])
  # when 0 then merge
  # when 1 then squash
  # when 2 then rebase
  # end
  # ```
  def split_button(label : String, items : Array(String), *, variant : ButtonVariant = :primary,
                   size : ControlSize = :md, icon : Icon | String? = nil,
                   icons : Enumerable? = nil, disabled : Bool = false) : Int32?
    opts = LibCUI::SplitButtonOpts.new(variant: variant, size: size, disabled: disabled,
      item_icons: cstrs(icons, items.size))
    opts.icon = glyph(icon)
    chosen = LibCUI.split_button_ex(self, label, kept_labels(items), items.size, pointerof(opts))
    note_picker(label, :split_button)
    found chosen
  end

  # Up to 32 buttons that each stay pressed, such as bold and italic. Returns the
  # updated values, which is the same array unless one changed.
  #
  # *exclusive* keeps exactly one on. *icon_only* shows the labels as tooltips.
  def toggle_group(id : String, items : Array(String), values : Array(Bool), *,
                   icons : Enumerable? = nil, icon_only : Bool = false, exclusive : Bool = false,
                   size : ControlSize = :md) : Array(Bool)
    raise ArgumentError.new("Expected up to 32 items") if items.size > 32
    raise ArgumentError.new("Expected #{items.size} values, got #{values.size}") unless values.size == items.size
    updated = values.dup
    opts = LibCUI::ToggleGroupOpts.new(size: size, exclusive: exclusive, icon_only: icon_only,
      icons: cstrs(icons, items.size))
    changed = LibCUI.toggle_group_ex(self, id, kept_labels(items), items.size, updated, pointerof(opts))
    changed ? updated : values
  end

  # Asks for a second click within *timeout* before it returns true.
  activatable def confirm_button(label : String, *, confirm_label : String? = nil,
                                 icon : Icon | String? = nil, variant : ButtonVariant = :secondary,
                                 size : ControlSize = :md, timeout : Time::Span = 3.seconds) : Bool
    raise ArgumentError.new("Expected a positive timeout") unless timeout.positive?
    opts = LibCUI::ConfirmOpts.new(variant: variant, size: size, timeout: timeout.total_seconds.to_f32)
    opts.confirm_label = cstr(confirm_label)
    opts.icon = glyph(icon)
    LibCUI.confirm_button_ex(self, label, pointerof(opts))
  end

  # A button that shows the *status* of the work it started. Returns true when
  # clicked while idle.
  activatable def status_button(label : String, status : Status, *, busy_label : String? = nil,
                                success_label : String? = nil, error_label : String? = nil,
                                icon : Icon | String? = nil, variant : ButtonVariant = :primary,
                                size : ControlSize = :md) : Bool
    opts = LibCUI::StatusButtonOpts.new(variant: variant, size: size)
    opts.busy_label = cstr(busy_label)
    opts.success_label = cstr(success_label)
    opts.error_label = cstr(error_label)
    opts.icon = glyph(icon)
    LibCUI.status_button_ex(self, label, status, pointerof(opts))
  end

  # A spinner that ends in a check or a cross and fades, unless told to *keep* it.
  # Returns whether it still shows something.
  def status_spinner(id : String, status : Status, *, size : Number = 20,
                     color : Color | Token? = nil, keep : Bool = false) : Bool
    opts = LibCUI::StatusSpinnerOpts.new(size: size.to_f32, color: paint(color), keep: keep)
    LibCUI.status_spinner_ex(self, id, status, pointerof(opts))
  end

  # Reactions with counts, which a click turns on and off. Returns the updated
  # reactions, which is the same array unless one changed.
  def reactions(id : String, reactions : Array(Reaction)) : Array(Reaction)
    entries = reactions.map do |reaction|
      LibCUI::Reaction.new(icon: glyph(reaction.icon), count: reaction.count, active: reaction.active)
    end
    index = LibCUI.reactions(self, id, entries, entries.size)
    return reactions if index < 0
    updated = reactions.dup
    updated[index] = reactions[index].copy_with(count: entries[index].count, active: entries[index].active)
    updated
  end

  # A round button that fans out up to 16 actions. Returns the index of a chosen
  # one.
  def speed_dial(id : String, actions : Array(SpeedAction), *, icon : Icon | String? = nil,
                 placement : Placement = :top, tooltip : String? = nil) : Int32?
    entries = kept(actions.map { |action| LibCUI::SpeedAction.new(icon: glyph(action.icon), label: cstr(action.label)) })
    opts = LibCUI::SpeedDialOpts.new(placement: placement)
    opts.icon = glyph(icon)
    opts.tooltip = cstr(tooltip)
    index = LibCUI.speed_dial_ex(self, id, entries, actions.size, pointerof(opts))
    found index
  end

  # Switches between the light and the dark theme, which it applies. Returns the
  # choice to keep for the next frame.
  #
  # With *system*, follow the system's theme yourself:
  #
  # ```
  # choice = ui.theme_switcher(choice, system: true)
  # window.follow_system_theme = choice.system?
  # ```
  def theme_switcher(choice : ThemeChoice, *, system : Bool = false) : ThemeChoice
    raise ArgumentError.new("Expected system: true for this choice") if choice.system? && !system
    mode = choice.value
    LibCUI.theme_switcher(self, pointerof(mode), system)
    ThemeChoice.new(mode)
  end

  # A button that switches between the light and the dark theme. Returns true when
  # clicked.
  def theme_toggle : Bool
    LibCUI.theme_toggle(self)
  end

  # A person's name and avatar, which open a menu. Fill it like a `#menu`.
  #
  # *status* is `"online"`, `"busy"`, `"away"` or another word. *compact* shows
  # only the avatar.
  def user_menu(name : String, *, detail : String? = nil, status : String? = nil,
                avatar : Image? = nil, compact : Bool = false,
                placement : Placement = :bottom_start, width : Number = 0, &) : Nil
    opts = LibCUI::UserMenuOpts.new(compact: compact, placement: placement, width: width.to_f32)
    opts.detail = cstr(detail)
    opts.status = cstr(status)
    opts.avatar = avatar.to_unsafe if avatar
    return unless LibCUI.user_menu_begin(self, name, pointerof(opts))
    overlays.add_menu
    begin
      yield self
    ensure
      LibCUI.user_menu_end(self)
    end
  end

  # A row that is swiped or dragged sideways to show its actions. Returns the
  # chosen one. A long swipe chooses the first action of that side.
  #
  # ```
  # archive = CUI::SwipeAction.new("Archive", :archive)
  # chosen = ui.swipe_item("mail-1", right: [archive]) { ui.list_item("Hello") }
  # ```
  def swipe_item(id : String, *, left : Array(SwipeAction) = [] of SwipeAction,
                 right : Array(SwipeAction) = [] of SwipeAction, &) : SwipeAction?
    LibCUI.swipe_item_begin(self, id, swipe_actions(left), left.size, swipe_actions(right), right.size)
    begin
      yield self
    ensure
      chosen = LibCUI.swipe_item_end(self)
    end
    return if chosen < 0
    chosen >= 100 ? right[chosen - 100] : left[chosen]
  end

  private def swipe_actions(actions)
    kept(actions.map do |action|
      LibCUI::SwipeAction.new(icon: glyph(action.icon), label: cstr(action.label), tone: action.tone)
    end)
  end
end
