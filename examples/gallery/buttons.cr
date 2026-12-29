require "./page"

class Gallery::Buttons < Gallery::Page
  title "Buttons", :zap

  VIEWS  = {"List" => CUI::Icon::List, "Board" => CUI::Icon::LayoutDashboard, "Timeline" => CUI::Icon::History}
  RANGES = %w[Day Week Month Year]
  BLENDS = %w[Normal Multiply Screen]

  @loading = false
  @view = "List"
  @range = "Day"
  @layer = true
  @opacity = 80_f32
  @blend = 0
  @visible = true

  def render(ui : CUI::Frame)
    variants(ui)
    sizes(ui)
    states(ui)
    groups(ui)
    section(ui, "Segmented control", "A highlight glides to the selected option.")
    ui.card(gap: 16) do
      @view = ui.segmented("view", VIEWS.keys, @view, icons: VIEWS.values, &.itself)
      @range = ui.segmented("range", RANGES, @range, size: :sm, &.itself)
    end
    menus(ui)
    spacing(ui)
  end

  private def variants(ui)
    section(ui, "Variants", "One primary action per view. Secondary for everything else.", components: ["Button"])
    ui.card do
      ui.row(gap: 8, wrap: true) do
        ui.button("Primary", variant: :primary)
        ui.button("Secondary")
        ui.button("Outline", variant: :outline)
        ui.button("Ghost", variant: :ghost)
        ui.button("Danger", variant: :danger)
        ui.button("Link", variant: :link)
      end
    end
  end

  private def sizes(ui)
    section(ui, "Sizes and icons", components: ["Button sizes", "Icon button"])
    ui.card(gap: 16) do
      ui.row(gap: 8, wrap: true) do
        ui.button("Small", size: :sm)
        ui.button("Medium")
        ui.button("Large", size: :lg)
      end
      ui.row(gap: 8, wrap: true) do
        ui.button("New project", variant: :primary, icon: :plus)
        ui.button("Download", icon: :download)
        ui.button("Continue", variant: :outline, icon_right: :arrow_right)
        ui.icon_button(:copy, "Copy", shortcut: CUI.shortcut_label(:c, primary: true))
        ui.icon_button(:share2, "Share")
        ui.icon_button(:heart, "Like", variant: :outline)
        ui.icon_button(:trash2, "Delete", variant: :secondary)
      end
    end
  end

  private def states(ui)
    section(ui, "States", "Loading keeps the label so the layout does not jump.", components: ["Button states"])
    ui.card do
      ui.row(gap: 8, wrap: true) do
        ui.button(@loading ? "Saving" : "Save changes", variant: :primary, loading: @loading) { @loading = true }
        ui.button("Reset##loading") { @loading = false }
        ui.button("Disabled", disabled: true)
        ui.button("Selected", variant: :ghost, selected: true, icon: :check)
      end
    end
  end

  private def groups(ui)
    section(ui, "Groups, copy and hold to confirm", "Hold the button until it fills to confirm a destructive action.",
      components: ["Button group", "Copy button", "Hold to confirm"])
    ui.card do
      ui.row(gap: 12, wrap: true) do
        ui.button_group do
          ui.button("Bold##group", icon: :bold)
          ui.button("Italic##group", icon: :italic)
          ui.button("Underline##group", icon: :underline)
        end
        ui.row(gap: 6, background: :surface_muted, radius: 18, pad_left: 14, pad_right: 4, pad_y: 2) do
          ui.text("npm i cui", font: :mono, wrap: false)
          ui.copy_button("install", "npm i cui")
        end
        ui.hold_button("Hold to delete", icon: :trash2) { ui.toast("Deleted", tone: :danger) }
      end
    end
  end

  private def menus(ui)
    section(ui, "Dropdown menu")
    ui.card do
      ui.row(gap: 8, wrap: true) do
        ui.menu("Options", icon: :settings) do
          ui.menu_label("Project")
          ui.menu_item("Rename", icon: :pencil, shortcut: "F2")
          ui.menu_item("Duplicate", icon: :copy, shortcut: CUI.shortcut_label(:d, primary: true))
          ui.menu_item("Share", icon: :share2)
          ui.menu_separator
          ui.menu_item("Delete", icon: :trash2, danger: true) { gallery.confirm.open }
        end
        ui.menu("More actions", icon_only: true, icon: :ellipsis) do
          ui.menu_item("Archive", icon: :archive)
          ui.menu_item("Export", icon: :download)
        end
      end
    end
  end

  private def spacing(ui)
    section(ui, "Spacing", "The theme scales the space inside every button and property inspector of the app.",
      components: ["Spacing", "Property inspector"])
    ui.card(gap: 20) do
      ui.style.spacing = ui.slider("Spacing", ui.style.spacing, 0.4..1.6, step: 0.1, show_value: true, format: "%.1fx")
      ui.row(gap: 8, wrap: true) do
        ui.button("Publish##spacing", variant: :primary, icon: :send)
        ui.button("Preview##spacing", icon: :eye)
        ui.button("Small##spacing", variant: :outline, size: :sm, icon: :plus)
      end
      native ui.inspector("layer") do
        if native ui.inspector_group("Layer", pointerof(@layer))
          native ui.prop_float("Opacity", pointerof(@opacity), min: 0, max: 100, step: 1, suffix: "%")
          native ui.prop_enum("Blend mode", BLENDS, BLENDS.size, pointerof(@blend))
          native ui.prop_bool("Visible", pointerof(@visible))
        end
      end
    end
  end
end
