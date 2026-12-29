require "./page"

class Gallery::Actions < Gallery::Page
  title "Actions", :command

  SAVES   = {"Save as draft" => CUI::Icon::FileText, "Save and publish" => CUI::Icon::Send, "Schedule…" => CUI::Icon::Clock}
  FORMATS = {"Bold" => CUI::Icon::Bold, "Italic" => CUI::Icon::Italic, "Underline" => CUI::Icon::Underline, "Code" => CUI::Icon::Code}
  SIDES   = {"Left" => CUI::Icon::AlignLeft, "Center" => CUI::Icon::List, "Right" => CUI::Icon::Menu}

  MESSAGES = ["Review the design tokens", "Reply to Jonas about the release", "Book the offsite venue"]
  DONE     = CUI::SwipeAction.new("Done", :check, :success)
  ARCHIVE  = CUI::SwipeAction.new("Archive", :archive, :info)
  DELETE   = CUI::SwipeAction.new("Delete", :trash2, :danger)

  CREATE = [
    CUI::SpeedAction.new("New note", :file_text),
    CUI::SpeedAction.new("Upload image", :image),
    CUI::SpeedAction.new("Record memo", :mic),
  ]

  @saved : String?
  @formats = [true, false, false, false]
  @side = [true, false, false]
  @deleted = false
  @save_status : CUI::Status = :idle
  @status_since = Time::Span.zero
  @reactions = [
    CUI::Reaction.new(:thumbs_up, 12, active: true),
    CUI::Reaction.new(:heart, 4),
    CUI::Reaction.new(:rocket, 7),
    CUI::Reaction.new(:smile, 2),
  ]
  @created : String?

  def render(ui : CUI::Frame)
    split_buttons(ui)
    toggle_groups(ui)
    morphing_buttons(ui)
    section(ui, "Reactions", "Counts roll when they change.")
    @reactions = ui.reactions("reactions", @reactions)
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
      if choice = ui.split_button("Save", SAVES.keys, icons: SAVES.values, icon: :save)
        @saved = choice.zero? ? "Saved" : SAVES.keys[choice - 1]
      end
      ui.split_button("Export", SAVES.keys, variant: :outline, icon: :download)
      @saved.try { |saved| ui.muted(saved) }
    end
  end

  private def toggle_groups(ui)
    section(ui, "Toggle group", "Independent toggles for toolbars, or exclusive like radio buttons.")
    ui.row(gap: 12, wrap: true) do
      @formats = ui.toggle_group("format", FORMATS.keys, @formats, icons: FORMATS.values, icon_only: true)
      @side = ui.toggle_group("align", SIDES.keys, @side, icons: SIDES.values, exclusive: true)
    end
  end

  private def morphing_buttons(ui)
    section(ui, "Morphing buttons", "Confirm before destroying, and show the result of work in place.")
    ui.row(gap: 12, wrap: true) do
      ui.confirm_button("Delete project", icon: :trash2) { @deleted = true }
      pressed = ui.status_button("Save changes", @save_status, icon: :save, success_label: "Saved")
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
      current = gallery.system_theme? ? CUI::ThemeChoice::System : ui.theme.dark? ? CUI::ThemeChoice::Dark : CUI::ThemeChoice::Light
      choice = ui.theme_switcher(current, system: true)
      gallery.system_theme = choice.system? if choice != current
      gallery.system_theme = false if ui.theme_toggle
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
      ui.user_menu("Maya Okafor", detail: "maya@fieldwork.studio", status: "online", placement: :bottom_start) do
        ui.menu_item("Profile", icon: :user, shortcut: CUI.shortcut_label(:p, primary: true))
        ui.menu_item("Billing", icon: :credit_card)
        ui.menu_item("Settings", icon: :settings, shortcut: CUI.shortcut_label(:comma, primary: true))
        ui.menu_separator
        ui.menu_item("Log out", icon: :log_out)
      end
    end
  end

  private def swipe_row(ui, message)
    action = ui.swipe_item("row", left: [DONE], right: [ARCHIVE, DELETE]) do
      ui.icon(:circle, color: :text_muted)
      ui.text(message, width: CUI.grow, wrap: false)
      ui.text("Today", size: 12, color: :text_muted)
    end
    case action
    when DONE    then ui.toast("Marked as done", tone: :success)
    when ARCHIVE then ui.toast("Archived", tone: :success)
    when DELETE  then ui.toast("Deleted", tone: :danger)
    end
  end

  private def speed_dial(ui)
    section(ui, "Speed dial", "A floating action button that fans out related actions.")
    ui.row(gap: 16, align: :center, height: 80) do
      choice = ui.speed_dial("dial", CREATE, tooltip: "Create")
      @created = CREATE[choice].label if choice
      @created.try { |created| ui.muted(created) }
    end
  end
end
