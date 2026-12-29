require "./page"

class Gallery::DataDisplay < Gallery::Page
  title "Data display", :database

  record Member, name : String, email : String, role : String, status : String, tone : CUI::Tone, revenue : String
  record Task, title : String, label : String, tone : CUI::Tone

  MEMBERS = [
    Member.new("Jonas Berg", "jonas@northlight.io", "Owner", "Active", :success, "$12,384"),
    Member.new("Priya Nair", "priya@harbor.dev", "Admin", "Active", :success, "$9,846"),
    Member.new("Tomas Rivera", "tomas@kiln.app", "Editor", "Invited", :warning, "$7,215"),
    Member.new("Lena Fischer", "lena@fischer.dev", "Viewer", "Active", :success, "$3,127"),
    Member.new("Aiko Tanaka", "aiko@tanaka.design", "Editor", "Suspended", :danger, "$1,962"),
  ]

  COLUMNS = [
    CUI::Column.new("Name", sortable: true),
    CUI::Column.new("Email", width: CUI.grow(1.2)),
    CUI::Column.new("Role", width: 110, sortable: true),
    CUI::Column.new("Status", width: 120, sortable: true),
    CUI::Column.new("Revenue", width: 110, align: :right),
  ]

  TASKS = [
    Task.new("Write the release notes", "Docs", :info),
    Task.new("Record the demo video", "Video", :neutral),
    Task.new("Update the screenshots", "Docs", :info),
    Task.new("Tag version 1.0", "Release", :warning),
    Task.new("Post the announcement", "Blog", :teal),
  ]

  FILES = %w[button.c dialog.c slider.c table.c]

  FAQ = {
    "Is it really dependency free?" => "Yes. The core is plain C99. Windows uses Win32, macOS uses Cocoa and Linux " \
                                       "uses X11. Fonts and icons are embedded.",
    "Can I use my own renderer?" => "CUI outputs vertices and draw commands. Port the 60 line shader to Vulkan, " \
                                    "Metal or Direct3D and you are done.",
    "Does it respect reduced motion?" => "Every animation has a reduced motion path that keeps the final state and feedback.",
  }

  INVOICES = 10_000

  @sort = CUI::TableSort.new(0)
  @member : Member = MEMBERS[1]
  @source = CUI::Disclosure.new(true)
  @widgets = CUI::Disclosure.new(true)
  @assets = CUI::Disclosure.new
  @file : String = FILES[2]
  @tasks : Array(Int32) = TASKS.each_index.to_a
  @answers : Hash(String, CUI::Disclosure) = FAQ.each_with_index.to_h { |(question, _), index| {question, CUI::Disclosure.new(index.zero?)} }

  def render(ui : CUI::Frame)
    section(ui, "Table", "Sortable columns, row selection and components in cells.")
    ui.table("people", COLUMNS, sort: @sort, selectable: true) do
      sorted_members.each { |member| member_row(ui, member) }
    end
    pair(ui) do
      ui.column(gap: 12) { file_tree(ui) }
      ui.column(gap: 12) do
        section(ui, "List")
        ui.card(pad: 8, gap: 2) do
          ui.list_item("Design review", avatar: "Jonas Berg", subtitle: "Tomorrow at 10:00", trailing: "45m")
          ui.list_item("Release 1.0", avatar: "Priya Nair", subtitle: "Ship it", trailing: "2h", selected: true)
          ui.list_item("Planning", avatar: "Tomas Rivera", subtitle: "Q1 roadmap", trailing: "1h")
        end
      end
    end
    tasks(ui)
    section(ui, "Accordion")
    ui.card(pad_y: 4) do
      FAQ.each { |question, answer| ui.accordion(question, @answers[question]) { ui.secondary(answer) } }
    end
    section(ui, "Virtual list", "Ten thousand rows. Only the visible ones are built.")
    ui.card(pad: 6) do
      ui.virtual_list("big", INVOICES, row_height: 36, height: 220) { |index| invoice(ui, index) }
    end
  end

  private def sorted_members : Array(Member)
    return MEMBERS unless @sort.column
    members = MEMBERS.sort do |a, b|
      order = sort_key(a) <=> sort_key(b)
      @sort.descending? ? -order : order
    end
    members
  end

  private def sort_key(member) : String
    case @sort.column
    when 0 then member.name
    when 2 then member.role
    else        member.status
    end
  end

  private def member_row(ui, member)
    clicked = ui.table_row(selected: member == @member) do
      ui.table_cell do
        ui.avatar(member.name, size: 26)
        ui.text(member.name, font: :medium, wrap: false)
      end
      ui.table_cell { ui.text(member.email, color: :text_secondary, wrap: false) }
      ui.table_cell(member.role)
      ui.table_cell { ui.badge(member.status, tone: member.tone, dot: true) }
      ui.table_cell(member.revenue)
    end
    @member = member if clicked
  end

  private def file_tree(ui)
    section(ui, "Tree view")
    ui.card(pad: 10, gap: 1) do
      ui.tree("src", @source) do
        ui.tree("components", @widgets) do
          FILES.each { |file| ui.tree_item(file, selected: file == @file) { @file = file } }
        end
        ui.tree("assets", @assets) { ui.tree_item("logo.png", icon: :image) }
        ui.tree_item("main.c")
      end
    end
  end

  private def tasks(ui)
    section(ui, "Reorderable list", "Drag a row. The others make room as you go.")
    # The rows carry their own edges: no card around them.
    ui.column(width: CUI.grow) do
      moved = ui.reorderable("tasks", @tasks) do |index|
        task = TASKS[index]
        ui.text(task.title, wrap: false, width: CUI.grow)
        ui.badge(task.label, tone: task.tone)
      end
      ui.toast("Order saved") if moved
    end
  end

  private def invoice(ui, index)
    hash = (index + 1).to_u32 &* 2654435761_u32
    ui.row(width: CUI.grow, height: 36, pad_x: 12, gap: 12) do
      ui.icon(:file_text, color: :text_muted)
      ui.text("Invoice 2026-%05d" % (INVOICES - index), wrap: false, width: CUI.grow, tabular: true)
      ui.text("$%d.%02d" % {40 + (hash >> 8) % 2400, (hash >> 4) % 100}, size: 13, tabular: true, wrap: false)
      ui.text((hash >> 20).divisible_by?(5) ? "Due" : "Paid", size: 12, color: :text_muted, wrap: false, width: 32)
    end
  end
end
