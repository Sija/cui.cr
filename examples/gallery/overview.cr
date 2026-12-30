require "./page"

class Gallery::Overview < Gallery::Page
  title "Overview", :layout_dashboard

  record Person, name : String, email : String, role : String, status : CUI::Presence? = nil, tone : CUI::Tone = :neutral

  TEAM = [
    Person.new("Jonas Berg", "jonas@northlight.io", "Owner", :online, :accent),
    Person.new("Priya Nair", "priya@harbor.dev", "Admin", :away),
    Person.new("Tomas Rivera", "tomas@kiln.app", "Editor"),
    Person.new("Lena Fischer", "lena@fischer.dev", "Viewer"),
  ]

  @weekly = false

  def render(ui : CUI::Frame)
    introduction(ui)
    ui.grid(columns: 3, min_column_width: 200, gap: 16) do
      ui.metric("Components", "210", icon: :box)
      ui.metric("Frame time", "0.4 ms", delta: -18, delta_label: "-18% vs v0.9", lower_is_better: true,
        spark: [9, 7, 8, 6, 5, 6, 4, 4, 3], icon: :zap)
      ui.metric("Dependencies", "0", icon: :package)
    end
    pair(ui) do
      workspace_form(ui)
      team(ui)
    end
  end

  private def introduction(ui)
    ui.column(gap: 14, pad_bottom: 8) do
      ui.heading("Components for C", 1)
      ui.text("Forms, tables, charts, planning boards and chat pieces that draw themselves the same way on Windows, " \
              "macOS and Linux. Most work from the keyboard.", color: :text_secondary, size: 15)
      ui.row(gap: 8, pad_top: 6, wrap: true) do
        ui.button("Browse components", variant: :primary, icon_right: :arrow_right) { gallery.open(Buttons) }
        ui.button("Open command palette", variant: :outline, icon: :command) { gallery.palette.open }
      end
    end
  end

  private def workspace_form(ui)
    ui.card(gap: 16) do
      ui.column(gap: 4) do
        ui.heading("Create a workspace", 4)
        ui.secondary("You can invite people once it exists.")
      end
      ui.input("ov-name", gallery.name, label: "Name", placeholder: "Your name")
      ui.input("ov-email", gallery.email, label: "Email", icon: :mail, placeholder: "you@company.com")
      @weekly = ui.checkbox("Email me a weekly summary", @weekly)
      ui.button("Create workspace", variant: :primary, full_width: true) do
        ui.toast("Workspace created", description: "It is empty for now. Start with a project.", tone: :success)
      end
    end
  end

  private def team(ui)
    ui.card(gap: 12) do
      ui.row do
        ui.column(gap: 4, width: CUI.grow) do
          ui.heading("Team", 4)
          ui.secondary("Four people, one owner.")
        end
        ui.button("Invite", icon: :user_plus, size: :sm)
      end
      TEAM.each do |person|
        ui.row(gap: 12, pad_y: 4) do
          ui.avatar(person.name, size: 34, status: person.status)
          ui.column(width: CUI.grow, gap: 1) do
            ui.text(person.name, font: :medium, wrap: false)
            ui.text(person.email, size: 12, color: :text_secondary, wrap: false)
          end
          ui.badge(person.role, tone: person.tone)
        end
      end
    end
  end
end
