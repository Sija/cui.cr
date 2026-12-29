# Account settings: section navigation, forms, preferences and a danger zone. On a
# narrow window the sections become tabs and each setting's label sits above its
# control.
require "../src/cui"

class Settings < CUI::View
  enum Section
    Profile
    Notifications
    Appearance
    Account

    def icon : CUI::Icon
      case self
      in .profile?       then CUI::Icon::User
      in .notifications? then CUI::Icon::Bell
      in .appearance?    then CUI::Icon::Palette
      in .account?       then CUI::Icon::Shield
      end
    end

    def description : String
      case self
      in .profile?       then "How others see you."
      in .notifications? then "Choose what you hear about."
      in .appearance?    then "Make it yours."
      in .account?       then "Security and data."
      end
    end
  end

  enum Density
    Comfortable
    Compact
  end

  TIME_ZONES = ["Pacific Time (UTC-8)", "Eastern Time (UTC-5)", "London (UTC+0)", "Berlin (UTC+1)",
                "Tehran (UTC+3:30)", "Tokyo (UTC+9)"]
  LANGUAGES = %w[English Deutsch Español Français Italiano Português]
  ACCENTS   = CUI::Accent.values.reject(&.count?)

  @section = Section::Profile
  @dirty = false

  @first_name = CUI::TextBuffer.new("Maya", capacity: 63)
  @last_name = CUI::TextBuffer.new("Okafor", capacity: 63)
  @email = CUI::TextBuffer.new("maya@fieldwork.studio", capacity: 95)
  @username = CUI::TextBuffer.new("maya.okafor", capacity: 47)
  @website = CUI::TextBuffer.new("https://fieldwork.studio", capacity: 95)
  @bio = CUI::TextBuffer.new("Product designer in Berlin. Currently on onboarding and the settings pages.", capacity: 399)
  @time_zone = 3
  @language = 0

  @email_comments = true
  @email_mentions = true
  @email_digest = false
  @push_all = false
  @push_mentions = true
  @desktop = false

  @theme = CUI::ThemeMode::Light
  @accent = CUI::Accent::Neutral
  @density = Density::Comfortable
  @font_scale = 1_f32
  @reduced_motion = false

  @confirm = CUI::Disclosure.new
  @confirmation = CUI::TextBuffer.new(capacity: 63)

  def render(ui : CUI::Frame)
    narrow = ui.viewport.x < 760
    ui.scroll(id: "page", width: CUI.grow, fade_edges: true) do
      ui.row(justify: :center, align: :start) do
        ui.column(width: CUI.grow, max_width: 1040, pad_x: narrow ? 16 : 40, pad_top: narrow ? 20 : 40,
          pad_bottom: 80, gap: narrow ? 20 : 28) do
          ui.column(gap: 6) do
            ui.breadcrumb(["Workspace", "Settings", @section.to_s])
            ui.heading("Settings")
          end
          @section = ui.tabs("sections", @section, variant: :pill, icons: Section.values.map(&.icon)) if narrow
          ui.row(gap: 40, align: :start) do
            navigation(ui) unless narrow
            section(ui)
          end
        end
      end
    end
  end

  private def navigation(ui)
    ui.column(width: 220, gap: 2) do
      Section.each do |section|
        ui.nav_item(section.to_s, icon: section.icon, selected: section == @section, group: "sections") do
          @section = section
        end
      end
    end
  end

  private def section(ui)
    ui.column(width: CUI.grow, gap: 20) do
      ui.column(gap: 4) do
        ui.heading(@section.to_s, 3)
        ui.secondary(@section.description)
      end
      case @section
      in .profile?       then profile(ui)
      in .notifications? then notifications(ui)
      in .appearance?    then appearance(ui)
      in .account?       then account(ui)
      end
      ui.row(gap: 8, justify: :end) do
        ui.button("Discard", variant: :ghost, disabled: !@dirty) { @dirty = false }
        ui.button("Save changes", variant: :primary, disabled: !@dirty, icon: :check) do
          @dirty = false
          ui.toast("Settings saved", tone: :success)
        end
      end
    end
  end

  # Notes that there is something to save when a control returns a new value.
  private def edited(old, new)
    @dirty = true if new != old
    new
  end

  private def edited(edit : CUI::Edit) : Nil
    @dirty = true if edit.changed?
  end

  private def profile(ui)
    ui.card(gap: 24) do
      ui.row(gap: 16) do
        ui.avatar("Maya Okafor", size: 64)
        ui.column(gap: 8, width: CUI.grow) do
          ui.label("Profile photo")
          ui.row(gap: 8) do
            ui.button("Upload", icon: :upload, size: :sm)
            ui.button("Remove", variant: :ghost, size: :sm)
          end
        end
      end
      ui.separator
      ui.grid(columns: 2, min_column_width: 220, gap: 16) do
        edited ui.input("first", @first_name, label: "First name")
        edited ui.input("last", @last_name, label: "Last name")
        edited ui.input("email", @email, label: "Email", icon: :mail, hint: "Used for sign in and notifications.")
        edited ui.input("user", @username, label: "Username", icon: :at_sign,
          error: @username.value.includes?(' ') ? "Usernames cannot contain spaces." : nil)
      end
      edited ui.input("web", @website, label: "Website", icon: :globe, placeholder: "https://")
      edited ui.textarea("bio", @bio, label: "Bio", height: 100,
        hint: "A few words about you. Shown on your public profile.")
      ui.grid(columns: 2, min_column_width: 220, gap: 16) do
        @time_zone = edited(@time_zone, ui.select("tz", TIME_ZONES, @time_zone, label: "Time zone", searchable: true))
        @language = edited(@language, ui.select("lang", LANGUAGES, @language, label: "Language"))
      end
    end
  end

  private def notifications(ui)
    ui.card(gap: 20) do
      setting_group(ui, "Email", "What we send to your inbox.") do
        @email_comments = edited(@email_comments, ui.checkbox("Comments", @email_comments,
          description: "When someone replies to your comment."))
        @email_mentions = edited(@email_mentions, ui.checkbox("Mentions", @email_mentions,
          description: "When someone mentions you."))
        @email_digest = edited(@email_digest, ui.checkbox("Weekly digest", @email_digest,
          description: "A summary of activity every Monday."))
      end
      ui.separator
      setting_group(ui, "Push", "Notifications on your devices.") do
        @push_all = edited(@push_all, ui.switch("Everything", @push_all))
        @push_mentions = edited(@push_mentions, ui.switch("Mentions only", @push_mentions))
        @desktop = edited(@desktop, ui.switch("Desktop notifications", @desktop,
          description: "Show a banner even when the app is in the background."))
      end
    end
  end

  # Several controls beside one name.
  private def setting_group(ui, title, description, &)
    ui.row(align: :start, gap: 24, wrap: true, width: CUI.grow) do
      field_name(ui, title, description)
      ui.column(gap: 14, width: CUI.grow) { yield }
    end
  end

  private def setting(ui, title, description = nil, &)
    ui.row(gap: 24, wrap: true, width: CUI.grow) do
      field_name(ui, title, description)
      yield
    end
  end

  private def field_name(ui, title, description)
    ui.column(width: CUI.grow, min_width: 200, max_width: 240, gap: 3) do
      ui.label(title)
      ui.text(description, size: 12, color: :text_secondary) if description
    end
  end

  # These settings apply at once.
  private def appearance(ui)
    ui.card(gap: 20) do
      setting(ui, "Theme", "Choose how the app looks.") do
        theme = ui.segmented("theme", @theme, icons: [CUI::Icon::Sun, CUI::Icon::Moon])
        ui.theme = @theme = theme if theme != @theme
      end
      ui.separator
      setting(ui, "Accent", "Used for selection and focus.") do
        accent = ui.select("accent", ACCENTS, @accent, width: 200, &.to_s)
        ui.accent = @accent = accent if accent != @accent
      end
      ui.separator
      setting(ui, "Density") { @density = ui.segmented("density", @density, size: :sm) }
      ui.separator
      setting(ui, "Text size", "Scales all text in the app.") do
        scale = ui.slider("##fontscale", @font_scale, 0.85..1.3, step: 0.05, show_value: true, format: "%.2fx")
        ui.style.font_scale = @font_scale = scale if scale != @font_scale
      end
      ui.separator
      setting(ui, "Reduce motion", "Keep state changes, drop travel and bounce.") do
        reduced = ui.switch("##motion", @reduced_motion)
        ui.reduced_motion = @reduced_motion = reduced if reduced != @reduced_motion
      end
    end
  end

  private def account(ui)
    ui.card(gap: 16) do
      ui.label("Sessions")
      ui.list_item("MacBook Pro, Berlin", icon: :monitor, subtitle: "This device", trailing: "Now")
      ui.list_item("Windows desktop, Tehran", icon: :monitor, subtitle: "Chrome", trailing: "2h ago")
      ui.list_item("Linux laptop, Tokyo", icon: :monitor, subtitle: "Firefox", trailing: "Yesterday")
    end
    ui.card(gap: 14) do
      ui.row(gap: 16, wrap: true, width: CUI.grow) do
        ui.column(gap: 4, width: CUI.grow, min_width: 220) do
          ui.text("Delete account", font: :medium, color: :danger)
          ui.secondary("Permanently remove your account and all of its data. This cannot be undone.")
        end
        ui.button("Delete account", variant: :danger) do
          @confirm.open
          @confirmation.clear
        end
      end
    end
    confirm_dialog(ui)
  end

  private def confirm_dialog(ui)
    ui.dialog("Delete account", @confirm,
      description: "Type DELETE to confirm. Your projects, comments and files will be removed.") do
      ui.input("confirm", @confirmation, placeholder: "DELETE", autofocus: true)
      ui.dialog_footer do
        ui.button("Cancel") { @confirm.close }
        ui.button("Delete account", variant: :danger, disabled: @confirmation.value != "DELETE") do
          @confirm.close
          ui.toast("Account scheduled for deletion", description: "You have 14 days to change your mind.", tone: :danger)
        end
      end
    end
  end
end

settings = Settings.new
CUI.run("Settings", width: 1180, height: 860) { |ui| settings.render(ui) }
