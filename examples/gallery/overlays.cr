require "./page"

class Gallery::Overlays < Gallery::Page
  title "Overlays", :layers

  @only_active = true
  @archived = false
  @min_score = 40_f32

  def render(ui : CUI::Frame)
    dialogs(ui)
    section(ui, "Popover and context menu", components: ["Popover", "Context menu"])
    ui.card(gap: 16) do
      ui.row(gap: 8, wrap: true) { filters(ui) }
      context_menu(ui)
    end
    toasts(ui)
    tooltips(ui)
  end

  private def dialogs(ui)
    section(ui, "Dialogs and sheets", "Esc or a click outside closes them. Focus stays inside.",
      components: ["Dialog", "Sheet"])
    ui.card do
      ui.row(gap: 8, wrap: true) do
        ui.button("Edit profile", icon: :pencil) { gallery.profile.open }
        ui.button("Open sheet", icon: :panel_left) { gallery.notifications.open }
        ui.button("Delete project", variant: :danger, icon: :trash2) { gallery.confirm.open }
        ui.button("Command palette", variant: :outline, icon: :command, tooltip: "Search everything",
          shortcut: CUI.shortcut_label(:k, primary: true)) { gallery.palette.open }
      end
    end
  end

  private def filters(ui)
    ui.button("Filters", icon: :filter) { ui.toggle_popover("filters") }
    ui.popover("filters", width: 280) do
      ui.label("Filter results")
      @only_active = ui.checkbox("Only active", @only_active)
      @archived = ui.checkbox("Include archived", @archived)
      @min_score = ui.slider("Minimum score", @min_score, 0..100, show_value: true)
      ui.row(gap: 8, justify: :end) do
        ui.button("Apply", variant: :primary, size: :sm) { ui.close_popover("filters") }
      end
    end
  end

  private def context_menu(ui)
    ui.card(muted: true, id: "ctx-area", pad: 28, align: :center, hoverable: true) do
      ui.icon(:ellipsis, size: 18, color: :text_muted)
      ui.text("Right click this area", color: :text_secondary, align: :center)
    end
    ui.context_menu("ctx") do
      ui.menu_item("Cut", icon: :scissors, shortcut: CUI.shortcut_label(:x, primary: true))
      ui.menu_item("Copy", icon: :copy, shortcut: CUI.shortcut_label(:c, primary: true))
      ui.menu_item("Paste", icon: :clipboard, shortcut: CUI.shortcut_label(:v, primary: true))
      ui.menu_separator
      ui.menu_item("Delete", icon: :trash2, danger: true)
    end
  end

  private def toasts(ui)
    section(ui, "Toasts", "They stack, expand on hover and pause while you read.")
    ui.card do
      ui.row(gap: 8, wrap: true) do
        ui.button("Save profile") do
          ui.toast("Changes saved", description: "Your profile is up to date.", tone: :success)
        end
        ui.button("Upload a 30 MB file") do
          ui.toast("Upload failed", description: "The file is larger than 25 MB.", tone: :danger)
        end
        ui.button("Archive a message") { ui.toast("Message archived", action: "Undo") }
        ui.button("Check for updates") do
          ui.toast("Update available", description: "Version 1.1 is ready to install.", tone: :info)
        end
      end
    end
  end

  private def tooltips(ui)
    section(ui, "Tooltips")
    ui.card do
      ui.row(gap: 4, wrap: true) do
        ui.icon_button(:bold, "Bold", shortcut: CUI.shortcut_label(:b, primary: true))
        ui.icon_button(:italic, "Italic", shortcut: CUI.shortcut_label(:i, primary: true))
        ui.icon_button(:underline, "Underline", shortcut: CUI.shortcut_label(:u, primary: true))
        ui.separator
        ui.icon_button(:align_left, "Align left")
        ui.icon_button(:list, "Bulleted list")
        ui.icon_button(:link, "Insert link")
      end
    end
  end
end
