# Issue tracker: grouped issue list, custom status and priority glyphs, a detail
# pane with properties and activity. Dark by default. Narrower windows open the
# detail in a sheet, and a phone keeps the sidebar in a drawer.
require "../src/cui"
require "./support/canvas"

class Tracker < CUI::View
  enum Status
    Backlog
    Todo
    InProgress
    InReview
    Done

    def to_s : String
      super.underscore.tr("_", " ").capitalize
    end
  end

  enum Priority
    None
    Low
    Medium
    High
    Urgent

    def to_s : String
      none? ? "No priority" : super
    end
  end

  record Issue, key : String, title : String, assignee : String, date : String,
    status : Status, priority : Priority, labels : Hash(String, CUI::Tone)

  record Destination, name : String, icon : CUI::Icon, badge : String? = nil

  ISSUES = [
    Issue.new("ENG-214", "Text input drops the last character on fast typing", "Maya Okafor", "Nov 6",
      :in_progress, :urgent, {"Bug" => CUI::Tone::Danger, "Input" => CUI::Tone::Neutral}),
    Issue.new("ENG-209", "Spring animations for popover placement flips", "Jonas Berg", "Nov 8",
      :in_progress, :high, {"Motion" => CUI::Tone::Violet}),
    Issue.new("ENG-205", "Software renderer: SIMD path for text quads", "Lena Fischer", "Nov 12",
      :in_progress, :medium, {"Perf" => CUI::Tone::Teal}),
    Issue.new("ENG-198", "Keyboard navigation for the color picker", "Priya Nair", "Nov 7",
      :in_review, :high, {"A11y" => CUI::Tone::Info, "Input" => CUI::Tone::Neutral}),
    Issue.new("ENG-196", "Wayland backend through libdecor", "Tomas Rivera", "Nov 9",
      :in_review, :medium, {"Platform" => CUI::Tone::Rose}),
    Issue.new("ENG-221", "Inline IME composition on macOS", "Aiko Tanaka", "Nov 14",
      :todo, :high, {"Platform" => CUI::Tone::Rose, "Input" => CUI::Tone::Neutral}),
    Issue.new("ENG-219", "Virtual table with sticky header", "Sam Whitfield", "Nov 18",
      :todo, :medium, {"Data" => CUI::Tone::Teal}),
    Issue.new("ENG-217", "Docs: theming cookbook", "Maya Okafor", "Nov 20",
      :todo, :low, {"Docs" => CUI::Tone::Neutral}),
    Issue.new("ENG-188", "Ship 1.0 release notes", "Jonas Berg", "Nov 1",
      :done, :medium, {"Docs" => CUI::Tone::Neutral}),
    Issue.new("ENG-185", "Gliding highlight in segmented controls", "Priya Nair", "Oct 30",
      :done, :low, {"Motion" => CUI::Tone::Violet}),
  ]

  GROUPS = [Status::InProgress, Status::InReview, Status::Todo, Status::Done]
  VIEWS  = ["All issues", "Active", "Backlog"]
  PEOPLE = ["Maya Okafor", "Jonas Berg", "Priya Nair", "Lena Fischer", "Aiko Tanaka"]

  PERSONAL = [
    Destination.new("Inbox", :inbox, "4"),
    Destination.new("My issues", :circle_user),
    Destination.new("Views", :layers),
  ]
  WORKSPACE = [
    Destination.new("Projects", :box),
    Destination.new("Cycles", :refresh_cw),
    Destination.new("Roadmap", :map_pin),
  ]
  TEAMS = [
    Destination.new("Engine", :cpu),
    Destination.new("Design", :palette),
    Destination.new("Platform", :server),
  ]

  COMMANDS = [
    CUI::Command.new("Create issue", :plus, "Issues", "C"),
    CUI::Command.new("Assign to me", :user, "Issues", "I"),
    CUI::Command.new("Change status", :circle_dot, "Issues", "S"),
    CUI::Command.new("Go to inbox", :inbox, "Navigation", "G I"),
    CUI::Command.new("Go to cycles", :refresh_cw, "Navigation", "G C"),
  ]

  @destination = "Engine"
  @view = 0
  @selected : Issue = ISSUES.first
  @subscribed = false
  @comment = CUI::TextBuffer.new(capacity: 255)
  @palette = CUI::Disclosure.new
  @panes = 3 # 3, 2 or 1, from the window width.

  # The sidebar and the detail when they do not fit.
  @drawer = CUI::Disclosure.new
  @sheet = CUI::Disclosure.new

  def render(ui : CUI::Frame)
    @palette.open if ui.shortcut?(:k, primary: true)
    width = ui.viewport.x
    @panes = case width
             when .< 760  then 1
             when .< 1200 then 2
             else              3
             end
    @drawer.close if @panes > 1
    @sheet.close if @panes == 3

    ui.row(width: CUI.grow, height: CUI.grow, align: :stretch, background: :background) do
      if @panes > 1
        sidebar(ui)
        ui.separator
      end
      issue_list(ui)
      if @panes == 3
        ui.separator
        detail(ui)
      end
    end
    ui.sheet("Orbit", @drawer, side: :left, size: 280) { sidebar(ui, drawer: true) }
    ui.sheet(@selected.key, @sheet, size: @panes == 1 ? width : 420) { detail(ui, sheet: true) }
    if command = ui.command_palette(@palette, COMMANDS)
      ui.toast(command.title, tone: :success)
    end
  end

  private def sidebar(ui, drawer = false)
    ui.column(width: drawer ? CUI.grow : CUI.px(240), height: CUI.grow,
      background: drawer ? nil : CUI::Token::SurfaceMuted, pad: drawer ? 0 : 12, gap: 2) do
      ui.row(gap: 10, pad_x: 6, pad_top: 4, pad_bottom: 12, align: :center) do
        ui.stack(width: 26, height: 26, radius: 8, background: :accent, align: :center, justify: :center) do
          ui.icon(:target, size: 16, color: :accent_foreground)
        end
        ui.text("Orbit", font: :medium, size: 15, width: CUI.grow, wrap: false)
        ui.icon_button(:square_pen, "New issue", size: :sm)
      end
      destinations(ui, PERSONAL) { @drawer.close }
      ui.box(height: 12) { }
      ui.nav_section("Workspace")
      destinations(ui, WORKSPACE) { @drawer.close }
      ui.box(height: 12) { }
      ui.nav_section("Teams")
      destinations(ui, TEAMS) { }
      ui.spacer
      cycle_card(ui)
      ui.box(height: 8) { }
      ui.row(gap: 10, pad_x: 6, pad_y: 4, align: :center) do
        ui.avatar("Maya Okafor", size: 28, status: :online)
        ui.column(width: CUI.grow) do
          ui.text("Maya Okafor", font: :medium, size: 13, wrap: false)
          ui.text("maya@orbit.dev", size: 12, color: :text_muted, wrap: false)
        end
        ui.icon_button(:settings, "Settings", size: :sm)
      end
    end
  end

  private def destinations(ui, destinations, &)
    destinations.each do |item|
      ui.nav_item(item.name, icon: item.icon, badge: item.badge, selected: item.name == @destination, group: "nav") do
        @destination = item.name
        yield
      end
    end
  end

  private def cycle_card(ui)
    ui.card(pad: 14, gap: 10) do
      ui.row(gap: 8, align: :center) do
        ui.icon(:zap, size: 14, color: :accent)
        ui.text("Cycle 24", font: :medium, size: 13, width: CUI.grow)
        ui.text("6 days left", size: 12, color: :text_muted)
      end
      ui.progress(0.64, height: 6)
      ui.text("32 of 50 issues done", size: 12, color: :text_secondary)
    end
  end

  private def issue_list(ui)
    phone = @panes == 1
    ui.column(width: CUI.grow, height: CUI.grow) do
      ui.row(width: CUI.grow, pad_x: phone ? 12 : 24, pad_y: 14, gap: phone ? 6 : 12, align: :center) do
        ui.icon_button(:menu, "Menu") { @drawer.open } if phone
        ui.breadcrumb(%w[Engine Issues])
        ui.spacer
        if phone
          ui.icon_button(:filter, "Filter")
          ui.icon_button(:plus, "New issue", variant: :primary, size: :sm)
        else
          ui.button("Filter", icon: :filter, size: :sm, variant: :ghost)
          ui.button("Display", icon: :sliders_horizontal, size: :sm, variant: :ghost)
          ui.button("New issue", icon: :plus, size: :sm, variant: :primary)
        end
      end
      ui.row(width: CUI.grow, pad_x: phone ? 12 : 24, pad_top: 0, pad_bottom: 12, align: :center) do
        @view = ui.tabs("views", VIEWS, @view, variant: :pill)
        ui.spacer
        ui.avatar_group(PEOPLE, size: 24)
      end
      ui.separator
      ui.scroll(id: "issues", pad: phone ? 4 : 12, gap: 2, fade_edges: true) do
        GROUPS.each { |status| issue_group(ui, status) }
      end
    end
  end

  private def issue_group(ui, status)
    issues = ISSUES.select { |issue| issue.status == status }
    ui.scope(status.to_s) do
      ui.row(width: CUI.grow, pad_x: 12, pad_top: status == GROUPS.first ? 4 : 14, pad_bottom: 6, gap: 10, align: :center) do
        status_icon(ui, "group", status)
        ui.text(status.to_s, font: :medium, size: 13, wrap: false)
        ui.text(issues.size.to_s, size: 13, color: :text_muted)
        ui.spacer
        ui.icon_button(:plus, "Add issue", size: :sm)
      end
    end
    issues.each { |issue| ui.scope(issue.key) { issue_row(ui, issue) } }
  end

  private def issue_row(ui, issue)
    ui.stack(width: CUI.grow, height: 44) do
      if ui.row_background("bg", selected: issue == @selected, radius: 8)
        @selected = issue
        @sheet.open if @panes < 3
      end
      ui.row(width: CUI.grow, height: CUI.grow, pad_x: 12, gap: 12, align: :center) do
        priority_icon(ui, "prio", issue.priority)
        ui.text(issue.key, font: :mono, size: 12, color: :text_muted, width: 62, wrap: false)
        status_icon(ui, "status", issue.status)
        ui.text(issue.title, width: CUI.grow, wrap: false)
        if @panes > 1 # A phone keeps the title, the status and who has it.
          labels(ui, issue)
          ui.text(issue.date, size: 12, color: :text_muted, width: 46, align: :end, wrap: false)
        end
        ui.avatar(issue.assignee, size: 22)
      end
    end
  end

  private def labels(ui, issue)
    issue.labels.each { |label, tone| ui.badge(label, tone: tone) }
  end

  private def detail(ui, sheet = false)
    issue = @selected
    ui.column(width: sheet ? CUI.grow : CUI.px(380), height: CUI.grow,
      background: sheet ? nil : CUI::Token::Surface) do
      unless sheet
        detail_bar(ui, issue)
        ui.separator
      end
      ui.scroll(id: "detail", pad: sheet ? 0 : 20, gap: 18, fade_edges: true) do
        ui.text(issue.title, font: :display, size: 20, line_height: 1.3)
        ui.text("Typing quickly into a focused field sometimes loses the final keystroke when the frame " \
                "that receives it also changes focus. Repro: type and press Tab in the same frame.",
          color: :text_secondary)
        properties(ui, issue)
        ui.separator
        ui.label("Activity")
        activity(ui)
      end
      ui.separator
      ui.row(width: CUI.grow, pad: sheet ? 0 : 16, pad_top: 16, gap: 8, align: :center) do
        ui.input("comment", @comment, placeholder: "Leave a comment", width: CUI.grow)
        ui.icon_button(:send, "Send", variant: :primary)
      end
    end
  end

  private def detail_bar(ui, issue)
    ui.row(width: CUI.grow, pad_x: 20, pad_y: 14, gap: 6, align: :center) do
      ui.text(issue.key, font: :mono, size: 12, color: :text_secondary)
      ui.copy_button("copy", issue.key)
      ui.spacer
      ui.icon_button(:bell, @subscribed ? "Unsubscribe" : "Subscribe", size: :sm) { @subscribed = !@subscribed }
      ui.menu("More", icon: :ellipsis, icon_only: true, variant: :ghost, placement: :bottom_end) do
        ui.menu_item("Copy link", icon: :link, shortcut: CUI.shortcut_label(:l, primary: true))
        ui.menu_item("Duplicate", icon: :copy)
        ui.menu_separator
        ui.menu_item("Delete issue", icon: :trash2, danger: true)
      end
    end
  end

  private def properties(ui, issue)
    ui.column(gap: 12, width: CUI.grow) do
      property(ui, "Status") do
        status_icon(ui, "d-status", issue.status)
        ui.text(issue.status.to_s, size: 13)
      end
      property(ui, "Priority") do
        priority_icon(ui, "d-prio", issue.priority)
        ui.text(issue.priority.to_s, size: 13)
      end
      property(ui, "Assignee") do
        ui.avatar(issue.assignee, size: 20)
        ui.text(issue.assignee, size: 13)
      end
      property(ui, "Labels", gap: 6) { labels(ui, issue) }
      property(ui, "Cycle") do
        ui.icon(:refresh_cw, size: 14, color: :text_secondary)
        ui.text("Cycle 24", size: 13)
      end
      property(ui, "Due date") do
        ui.icon(:calendar, size: 14, color: :text_secondary)
        ui.text(issue.date, size: 13)
      end
    end
  end

  private def property(ui, name, *, gap = 8, &)
    ui.row(gap: gap, align: :center) do
      ui.text(name, size: 13, color: :text_secondary, width: 96, wrap: false)
      yield
    end
  end

  private def activity(ui)
    ui.column(width: CUI.grow) do
      ui.timeline_item("Maya moved this to In progress", time: "2h ago", icon: :arrow_right, tone: :warning)
      ui.timeline_item("Jonas linked a pull request", time: "5h ago", icon: :git_branch, tone: :accent,
        description: "Keep pending text across focus changes")
      ui.timeline_item("Priya set the priority to Urgent", time: "Yesterday", icon: :circle_alert, tone: :warning)
      ui.timeline_item("Issue created", time: "Nov 2", icon: :plus, last: true)
    end
  end

  private def status_icon(ui, id, status)
    ui.canvas(id, 16, 16) { |canvas, area| paint_status(canvas, area, status) }
  end

  private def paint_status(canvas, area, status)
    center = {area.x + area.w / 2, area.y + area.h / 2}
    case status
    in .backlog? # A dashed ring.
      8.times do |index|
        canvas.arc(center, 6.5, Math::TAU * index / 8 + 0.12, Math::TAU * (index + 1) / 8 - 0.12, :text_muted, width: 1.5)
      end
    in .todo?
      canvas.arc(center, 6.5, 0, Math::TAU, :text_secondary, width: 1.5)
    in .in_progress?
      paint_pie(canvas, center, 2, :warning)
    in .in_review?
      paint_pie(canvas, center, 3, :accent)
    in .done?
      canvas.circle(center, 7.25, :accent)
      canvas.icon(:check, area, :accent_foreground, size: 10)
    end
  end

  # A ring with some quarters of a pie in it. Polygons have to be convex, so
  # three quarters are drawn as two halves.
  private def paint_pie(canvas, center, quarters, color : CUI::Token)
    canvas.arc(center, 6.5, 0, Math::TAU, color, width: 1.5)
    edge = (0..32).map do |index|
      angle = -Math::TAU / 4 + Math::TAU * quarters / 4 * index / 32
      {center[0] + Math.cos(angle) * 3.5, center[1] + Math.sin(angle) * 3.5}
    end
    sectors = quarters > 2 ? [edge[..16], edge[16..]] : [edge]
    sectors.each { |sector| canvas.polygon([{center[0].to_f64, center[1].to_f64}] + sector, color) }
  end

  private def priority_icon(ui, id, priority)
    ui.canvas(id, 16, 16) { |canvas, area| paint_priority(canvas, area, priority) }
  end

  INK = CUI::Color.rgb(0x1a1a1a)

  private def paint_priority(canvas, area, priority)
    bright = canvas[:text_secondary]
    dim = bright.fade(0.3)
    case priority
    when .urgent? # An exclamation mark.
      canvas.rect({area.x + 1, area.y + 1, area.w - 2, area.h - 2}, :warning, radius: 3.5)
      left = area.x + area.w / 2 - 0.9
      canvas.rect({left, area.y + 4, 1.8, 5.5}, INK, radius: 0.9)
      canvas.rect({left, area.y + area.h - 5.6, 1.8, 1.8}, INK, radius: 0.9)
    when .none? # Three dashes.
      3.times do |index|
        canvas.rect({area.x + 2 + index * 4.5, area.y + area.h / 2 - 0.75, 3, 1.5}, dim, radius: 0.75)
      end
    else # Bars like those of a signal.
      3.times do |index|
        height = 4 + index * 3.5
        canvas.rect({area.x + 2 + index * 4.5, area.y + area.h - 2 - height, 3, height},
          index < priority.value ? bright : dim, radius: 1)
      end
    end
  end
end

tracker = Tracker.new
CUI.run("Orbit", width: 1440, height: 900, theme: :dark) { |ui| tracker.render(ui) }
