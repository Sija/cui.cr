require "./page"
require "./landscape"

class Gallery::Disclosures < Gallery::Page
  title "Disclosure", :layers

  ABOUT = "CUI is a component library for C. It draws everything itself, so an app looks the same on Windows, macOS " \
          "and Linux, and it ships the parts most apps need: inputs, pickers, menus, dialogs, tables, charts and a " \
          "command palette. Every component supports the keyboard, light and dark themes and reduced motion. The core " \
          "is plain C99 with no dependencies, and it renders through OpenGL or a built-in software rasterizer, so it " \
          "also runs in virtual machines and over remote desktop."

  SALE = 2.days + 5.hours + 42.minutes + 18.seconds

  @banner = CUI::Disclosure.new(true)
  @billing = CUI::Disclosure.new(true)
  @security = CUI::Disclosure.new
  @deleted = false
  @sale_ends : Time::Span?
  @photo = CUI::Disclosure.new
  @key = CUI::Disclosure.new
  @spoiler = CUI::Disclosure.new
  STEPS = [
    native(CheckStep.new(title: "Create your workspace", description: "Pick a name and invite your team.",
      action: "Create", done: true)),
    native(CheckStep.new(title: "Connect a repository", description: "Link GitHub or GitLab to sync issues and pull requests.",
      action: "Connect")),
    native(CheckStep.new(title: "Import your data", description: "Bring tasks over from a CSV or another tool.",
      action: "Import")),
    native(CheckStep.new(title: "Turn on notifications", description: "Get pinged when something needs you.",
      action: "Enable")),
  ]

  @steps : Array(LibCUI::CheckStep) = STEPS.dup

  # The banner is above the first section.
  def components : Array(Component)
    [Component.new("Banner")] + super
  end

  def render(ui : CUI::Frame)
    banner(ui)
    hover_card(ui)
    confirm_popover(ui)
    section(ui, "Expandable text", "Long text clamps to a few lines with a fade.")
    native ui.expandable_text("about", ABOUT, lines: 2)
    expandable_cards(ui)
    countdowns(ui)
    checklist(ui)
    section(ui, "Undo toast", "A draining line shows how long Undo stays.")
    ui.button("Archive 3 conversations", icon: :archive) do
      ui.toast("3 conversations archived", action: "Undo", show_timer: true)
    end
    veils(ui)
  end

  private def banner(ui)
    read = native ui.banner("CUI 1.1 is out: data grid, kanban and forty new components.", @banner,
      action: "Read the notes", dismissible: true)
    ui.toast("Opening release notes") if read
    ui.button("Show the banner again", size: :sm) { @banner.open } unless @banner.open?
  end

  private def hover_card(ui)
    section(ui, "Hover card", "Rest the pointer on a name.")
    ui.row(gap: 6, wrap: true) do
      ui.text("Assigned to")
      ui.link("@jonas")
      native ui.hover_card("grace-card", width: 300) do
        ui.row(gap: 12, align: :start) do
          ui.avatar("Jonas Berg", size: 44, status: :online)
          ui.column(gap: 4, width: CUI.grow) do
            ui.text("Jonas Berg", font: :medium)
            ui.text("Engineer on the rendering team. Joined March 2024.", size: 13, color: :text_secondary)
            ui.row(gap: 6, pad_top: 4, wrap: true) do
              ui.icon(:calendar, size: 12, color: :text_muted)
              ui.text("Usually replies within an hour", size: 12, color: :text_muted)
            end
          end
        end
      end
      ui.text("and due Friday.")
    end
  end

  private def confirm_popover(ui)
    section(ui, "Confirm popover", "Ask right where the action is.")
    ui.row(gap: 12, wrap: true) do
      ui.button("Delete branch", icon: :trash2) { ui.open_popover("confirm-delete") }
      confirmed = native ui.confirm_popover("confirm-delete", title: "Delete feature/grid?",
        description: "The branch and its 12 commits are removed from the remote.",
        confirm_label: "Delete branch", danger: true)
      @deleted ||= confirmed
      ui.muted("Branch deleted") if @deleted
    end
  end

  private def expandable_cards(ui)
    section(ui, "Expandable cards", "A header that opens a body with a spring.")
    ui.column(gap: 10) do
      native ui.expandable_card("Billing", @billing, description: "Pro plan, renews on December 1", icon: :credit_card,
        badge: "Active", badge_tone: :success) do
        # Plain label and value pairs: a card inside the card would only add edges.
        ui.row(gap: 40, wrap: true) do
          {"This month" => "$84.00", "Seats" => "7 of 10"}.each do |label, value|
            ui.column(gap: 2) do
              ui.muted(label)
              ui.text(value, font: :display, size: 22, tabular: true)
            end
          end
        end
        ui.row(gap: 8, wrap: true) do
          ui.button("Change plan", size: :sm)
          ui.button("Invoices", size: :sm, variant: :ghost)
        end
      end
      native ui.expandable_card("Security", @security, description: "Two-factor authentication is on", icon: :shield) do
        ui.text("Recovery codes were generated 3 months ago.", color: :text_secondary)
      end
    end
  end

  private def countdowns(ui)
    section(ui, "Countdown", "Digits roll as the time passes.")
    left = (@sale_ends ||= ui.time + SALE) - ui.time
    ui.row(gap: 24, align: :center) do
      native ui.countdown("launch", left.total_seconds)
      native ui.countdown("sale", (left - 2.days).total_seconds, compact: true, hide_days: true)
    end
  end

  private def checklist(ui)
    section(ui, "Onboarding checklist", "Progress, with the next step open.")
    ui.box(width: 460) do
      chosen = native ui.checklist("onboarding", @steps, @steps.size, title: "Set up your workspace")
      if chosen >= 0
        @steps.update(chosen) do |step|
          step.done = true
          step
        end
        ui.toast(String.new(@steps[chosen].title), tone: :success)
      end
    end
  end

  private def veils(ui)
    section(ui, "Veil", "Covers a picture, a secret or a spoiler with moving dots, and dissolves when clicked.")
    ui.column(gap: 12, pad: 12, background: :surface, border: 1, radius: 16, width: CUI.grow, max_width: 420) do
      native ui.veil("photo", @photo, label: "Sensitive image", hint: "Click to show", toggle: true, radius: 10) do
        ui.image(Landscape.image(ui), width: 234, height: 150, radius: 10)
      end
      secret(ui)
      ui.row(gap: 4, wrap: true, align: :center) do
        ui.text("Finished it last night. The ending:")
        native ui.veil("spoiler", @spoiler, toggle: true, radius: 4) { ui.text("the keeper was the narrator") }
      end
    end
  end

  private def secret(ui)
    ui.row(gap: 8, align: :center, pad: 8, pad_x: 10, background: :surface_muted, radius: 10, width: CUI.grow) do
      ui.text("sk-live-", font: :mono, size: 12.5, color: :text_secondary)
      ui.box(width: CUI.grow) do
        native ui.veil("key", @key, color: :surface) { ui.text("4f9a82c1e07d55b3a9", font: :mono, size: 12.5) }
      end
      ui.button(@key.open? ? "Hide" : "Reveal", size: :sm) { @key.toggle }
    end
  end
end
