require "./page"

class Gallery::Navigation < Gallery::Page
  title "Navigation", :compass

  TABS     = %w[Overview Analytics Reports Settings]
  SETTINGS = {"Account" => CUI::Icon::User, "Password" => CUI::Icon::Lock, "Billing" => CUI::Icon::CreditCard}
  PATH     = %w[Home Projects CUI Settings]
  STEPS    = ["Account", "Workspace", "Invite team", "Done"]

  @tab = "Overview"
  @setting = "Account"
  @page = 0
  @step = 1

  def render(ui : CUI::Frame)
    section(ui, "Tabs", "The indicator slides to the active tab.")
    ui.card(gap: 16) do
      @tab = ui.tabs("tabs", TABS, @tab, &.itself)
      ui.column(gap: 6, pad_y: 4) do
        ui.label(@tab)
        ui.secondary("Tabs switch between views of the same thing. Content changes in place.")
      end
      @setting = ui.tabs("tabs2", SETTINGS.keys, @setting, variant: :pill, icons: SETTINGS.values, &.itself)
    end
    section(ui, "Breadcrumb and pagination", components: ["Breadcrumb", "Pagination"])
    ui.card(gap: 18) do
      ui.breadcrumb(PATH).try { |index| ui.toast(PATH[index]) }
      @page = ui.pagination("pages", @page, 12)
    end
    section(ui, "Stepper")
    ui.card(gap: 18) do
      ui.stepper(STEPS, @step)
      ui.row(gap: 8, wrap: true) do
        ui.button("Back", disabled: @step.zero?) { @step -= 1 }
        next_button(ui)
      end
    end
  end

  private def next_button(ui)
    last = @step == STEPS.size - 1
    # One id for both captions, so keyboard focus stays when Next becomes Finish.
    ui.button(last ? "Finish###step_next" : "Next###step_next", variant: :primary, icon_right: :arrow_right) do
      last ? ui.toast("All set", tone: :success) : (@step += 1)
    end
  end
end
