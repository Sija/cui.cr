require "./page"

class Gallery::Actions < Gallery::Page
  title "Actions", :command

  SYSTEM  = 2 # The last choice of the theme switcher, after light and dark.
  SAVES   = {"Save as draft" => CUI::Icon::FileText, "Save and publish" => CUI::Icon::Send, "Schedule…" => CUI::Icon::Clock}
  FORMATS = {"Bold" => CUI::Icon::Bold, "Italic" => CUI::Icon::Italic, "Underline" => CUI::Icon::Underline, "Code" => CUI::Icon::Code}
  SIDES   = {"Left" => CUI::Icon::AlignLeft, "Center" => CUI::Icon::List, "Right" => CUI::Icon::Menu}

  MESSAGES = ["Review the design tokens", "Reply to Jonas about the release", "Book the offsite venue"]
  DONE     = [native(SwipeAction.new(icon: :check, label: "Done", tone: :success))]
  REMOVE   = [
    native(SwipeAction.new(icon: :archive, label: "Archive", tone: :info)),
    native(SwipeAction.new(icon: :trash2, label: "Delete", tone: :danger)),
  ]

  CREATE = {"New note" => CUI::Icon::FileText, "Upload image" => CUI::Icon::Image, "Record memo" => CUI::Icon::Mic}

  @saved : String?
  @formats = [true, false, false, false]
  @side = [true, false, false]
  @deleted = false
  @save_status : LibCUI::Status = :idle
  @status_since = Time::Span.zero
  REACTIONS = [
    native(Reaction.new(icon: :thumbs_up, count: 12, active: true)),
    native(Reaction.new(icon: :heart, count: 4)),
    native(Reaction.new(icon: :rocket, count: 7)),
    native(Reaction.new(icon: :smile, count: 2)),
  ]

  @reactions : Array(LibCUI::Reaction) = REACTIONS.dup
  @created : String?

  def render(ui : CUI::Frame)
    split_buttons(ui)
    toggle_groups(ui)
    morphing_buttons(ui)
    section(ui, "Reactions", "Counts roll when they change.")
    native ui.reactions("reactions", @reactions, @reactions.size)
    theme(ui)
    user_menu(ui)
    section(ui, "Swipe actions", "Drag a row sideways or swipe with two fingers.")
    # No padding, so that the actions reach the frame.
    ui.column(width: CUI.grow, background: :surface, border: 1, radius: 10, clip: true) do
      MESSAGES.each_with_index do |message, index|
        ui.separator unless index.zero?
        ui.scope(index) { swipe_row(ui, message) }
      end
    end
    speed_dial(ui)
  end

  private def split_buttons(ui)
    section(ui, "Split button", "A main action with related actions one click away.")
    ui.row(gap: 12, wrap: true) do
      # The main action comes before the ones in the menu.
      choice = native ui.split_button("Save", SAVES.keys, SAVES.size, item_icons: SAVES.values, icon: :save)
      @saved = choice.zero? ? "Saved" : SAVES.keys[choice - 1] if choice >= 0
      native ui.split_button("Export", SAVES.keys, SAVES.size, variant: :outline, icon: :download)
      @saved.try { |saved| ui.muted(saved) }
    end
  end

  private def toggle_groups(ui)
    section(ui, "Toggle group", "Independent toggles for toolbars, or exclusive like radio buttons.")
    ui.row(gap: 12, wrap: true) do
      native ui.toggle_group("format", FORMATS.keys, FORMATS.size, @formats, icons: FORMATS.values, icon_only: true)
      native ui.toggle_group("align", SIDES.keys, SIDES.size, @side, icons: SIDES.values, exclusive: true)
    end
  end

  private def morphing_buttons(ui)
    section(ui, "Morphing buttons", "Confirm before destroying, and show the result of work in place.")
    ui.row(gap: 12, wrap: true) do
      confirmed = native ui.confirm_button("Delete project", icon: :trash2)
      @deleted ||= confirmed
      pressed = native ui.status_button("Save changes", @save_status, icon: :save, success_label: "Saved")
      save(ui, pressed)
      ui.request_redraw unless @save_status.idle?
      ui.muted("Project deleted") if @deleted
    end
  end

  private def theme(ui)
    section(ui, "Theme", "A compact switcher and a single toggle that morphs between sun and moon.",
      components: ["Theme switcher", "Theme toggle"])
    ui.row(gap: 16, wrap: true) do
      # The switcher shows the theme in use, and applies all but the one of the system.
      choice = gallery.system_theme? ? SYSTEM : 0
      gallery.system_theme = choice == SYSTEM if native ui.theme_switcher(pointerof(choice), true)
      gallery.system_theme = false if native ui.theme_toggle
    end
  end

  # Pretends to save for a moment, and shows for another that it worked.
  private def save(ui, pressed)
    now = ui.time
    if pressed
      @save_status = :busy
      @status_since = now
    elsif @save_status.busy? && now - @status_since > 1.4.seconds
      @save_status = :success
      @status_since = now
    elsif @save_status.success? && now - @status_since > 1.6.seconds
      @save_status = :idle
    end
  end

  private def user_menu(ui)
    section(ui, "User menu", "Account trigger for sidebars and headers.")
    ui.box(width: 260) do
      native ui.user_menu("Maya Okafor", detail: "maya@fieldwork.studio", status: "online", placement: :bottom_start) do
        ui.menu_item("Profile", icon: :user, shortcut: CUI.shortcut_label(:p, primary: true))
        ui.menu_item("Billing", icon: :credit_card)
        ui.menu_item("Settings", icon: :settings, shortcut: CUI.shortcut_label(:comma, primary: true))
        ui.menu_separator
        ui.menu_item("Log out", icon: :log_out)
      end
    end
  end

  private def swipe_row(ui, message)
    native ui.swipe_item_begin("row", DONE, DONE.size, REMOVE, REMOVE.size)
    ui.icon(:circle, color: :text_muted)
    ui.text(message, width: CUI.grow, wrap: false)
    ui.text("Today", size: 12, color: :text_muted)
    # Actions on the right count from 100.
    case native ui.swipe_item_end
    when   0 then ui.toast("Marked as done", tone: :success)
    when 100 then ui.toast("Archived", tone: :success)
    when 101 then ui.toast("Deleted", tone: :danger)
    end
  end

  private def speed_dial(ui)
    section(ui, "Speed dial", "A floating action button that fans out related actions.")
    ui.row(gap: 16, align: :center, height: 80) do
      actions = CREATE.map { |label, icon| native SpeedAction.new(icon: icon, label: label) }
      choice = native ui.speed_dial("dial", actions, actions.size, tooltip: "Create")
      @created = CREATE.keys[choice] if choice >= 0
      @created.try { |created| ui.muted(created) }
    end
  end
end
