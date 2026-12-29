require "./page"

class Gallery::Planning < Gallery::Page
  title "Planning", :list_checks

  record Card, id : Int32, title : String, tag : String, owner : String, tone : CUI::Tone,
    comments : Int32 = 0, files : Int32 = 0, progress : Float64 = 0.0

  record Column, name : String, color : CUI::Color, cards : Array(Card), limit : Int32 = 0

  EVENTS = ["Standup", "Design review", "Offsite", "1:1", "Release", "Planning", "Customer call", "Lunch", "Retro",
            "Holiday", "Demo", "Board meeting"]
  TRIPS = ["Offsite", "Holiday"]

  @columns = [
    Column.new("Backlog", CUI::Color.rgb(0x94a3b8), [
      Card.new(1, "Audit the color tokens for contrast", "Design", "Maya Okafor", :violet, comments: 3),
      Card.new(2, "Virtualize the activity feed", "Perf", "Jonas Berg", :teal, comments: 1, files: 2),
      Card.new(3, "Dark mode screenshots for docs", "Docs", "Aiko Tanaka", :rose, files: 4),
    ]),
    Column.new("In progress", CUI::Color.rgb(0x3b82f6), [
      Card.new(4, "Keyboard nav in the date range picker", "A11y", "Priya Nair", :info, comments: 5, progress: 0.6),
      Card.new(5, "IME composition on Windows", "Platform", "Daniel Mensah", :warning, comments: 2, files: 1, progress: 0.3),
    ], limit: 3),
    Column.new("Review", CUI::Color.rgb(0xf59e0b), [
      Card.new(6, "Spring presets", "Motion", "Rosa Delgado", :violet, comments: 4, progress: 1),
    ]),
    Column.new("Done", CUI::Color.rgb(0x22c55e), [
      Card.new(7, "Glyph atlas eviction", "Perf", "Lena Fischer", :teal, progress: 1),
      Card.new(8, "Retina screenshots", "Docs", "Aiko Tanaka", :rose, comments: 1, files: 3, progress: 1),
    ]),
  ]

  @events : Array(CUI::CalendarEvent) = begin
    first = Time.local.at_beginning_of_month
    EVENTS.map_with_index do |title, index|
      start = first.shift(days: index * 5 % 27, hours: 9 + index % 8)
      CUI::CalendarEvent.new(title, start, (start.shift(days: 2) if title.in?(TRIPS)),
        all_day: title.in?(TRIPS) || title == "Release", tone: CUI::Tone.new(1 + index % 8))
    end
  end

  @month : Time = Time.local.at_beginning_of_month
  @picked : Time?
  @week : Array(CUI::CalendarEvent)
  @tasks : Array(CUI::GanttTask)

  def initialize(gallery)
    super
    monday = Time.local.at_beginning_of_week
    @week = Planning.week(monday)
    @tasks = Planning.tasks(monday.shift(days: -7))
  end

  protected def self.week(monday) : Array(CUI::CalendarEvent)
    at = ->(day : Int32, hour : Float64) { monday.shift(days: day, minutes: (hour * 60).to_i) }
    [
      CUI::CalendarEvent.new("Standup", at.call(0, 9.5), at.call(0, 9.75), "Zoom", tone: :info),
      CUI::CalendarEvent.new("Design review", at.call(0, 11.0), at.call(0, 12.5), "Room 2", tone: :violet),
      CUI::CalendarEvent.new("Lunch with Maya", at.call(1, 12.5), at.call(1, 13.5), tone: :success),
      CUI::CalendarEvent.new("Standup", at.call(1, 9.5), at.call(1, 9.75), "Zoom", tone: :info),
      CUI::CalendarEvent.new("Release planning", at.call(2, 10.0), at.call(2, 11.5), "Room 1", tone: :warning),
      CUI::CalendarEvent.new("1:1 Jonas", at.call(2, 10.5), at.call(2, 11.0), tone: :rose),
      CUI::CalendarEvent.new("Focus time", at.call(2, 14.0), at.call(2, 17.0), "No meetings", tone: :teal),
      CUI::CalendarEvent.new("Standup", at.call(3, 9.5), at.call(3, 9.75), "Zoom", tone: :info),
      CUI::CalendarEvent.new("Customer call", at.call(3, 15.0), at.call(3, 16.0), "Northlight", tone: :danger),
      CUI::CalendarEvent.new("Demo day", at.call(4, 16.0), at.call(4, 17.5), "All hands", tone: :violet),
      CUI::CalendarEvent.new("Gym", at.call(5, 10.0), at.call(5, 11.5), tone: :success),
    ]
  end

  # No tones: each bar takes its state's color, worked out from its progress and
  # today.
  protected def self.tasks(start) : Array(CUI::GanttTask)
    day = ->(days : Int32) { start.shift(days: days) }
    [
      CUI::GanttTask.new("Research", day.call(0), day.call(5), "Maya Okafor", 1),
      CUI::GanttTask.new("Wireframes", day.call(4), day.call(10), "Aiko Tanaka", 1, depends_on: 0),
      CUI::GanttTask.new("Design system", day.call(8), day.call(17), "Rosa Delgado", 0.7, depends_on: 1),
      CUI::GanttTask.new("Core engine", day.call(6), day.call(20), "Jonas Berg", 0.55, depends_on: 0),
      CUI::GanttTask.new("Platform backends", day.call(14), day.call(26), "Daniel Mensah", 0.2, depends_on: 3),
      CUI::GanttTask.new("Beta", day.call(27), depends_on: 4, milestone: true),
      CUI::GanttTask.new("Docs and launch", day.call(28), day.call(36), "Priya Nair", depends_on: 5),
    ]
  end

  def render(ui : CUI::Frame)
    kanban(ui)
    monday = Time.local.at_beginning_of_week
    week_calendar(ui, monday)
    gantt(ui, monday.shift(days: -7))
    month_calendar(ui)
  end

  private def kanban(ui)
    section(ui, "Kanban", "Drag cards within and between columns. Columns can carry a work-in-progress limit.")
    move = ui.kanban("board") do
      @columns.each do |column|
        added = ui.kanban_column(column.name, column.cards.size, dot: column.color, limit: column.limit, width: 264) do
          column.cards.each { |card| kanban_card(ui, card) }
        end
        ui.toast("New card", description: column.name) if added
      end
    end
    apply(move) if move
  end

  private def kanban_card(ui, card)
    clicked = ui.kanban_card(card.id) do
      ui.badge(card.tag, tone: card.tone, size: :sm)
      ui.text(card.title, font: :medium, size: 13.5, line_height: 1.35)
      ui.progress(card.progress, height: 4) if 0 < card.progress < 1
      ui.row(gap: 10, align: :center, width: CUI.grow) do
        ui.avatar(card.owner, size: 22)
        ui.spacer
        count(ui, :paperclip, card.files)
        count(ui, :message_square, card.comments)
        ui.icon(:circle_check, size: 14, color: :success) if card.progress >= 1
      end
    end
    ui.toast(card.title) if clicked
  end

  private def count(ui, icon : CUI::Icon, number)
    return if number.zero?
    ui.icon(icon, size: 12, color: :text_muted)
    ui.text(number.to_s, size: 12, color: :text_muted)
  end

  private def apply(move)
    cards = @columns[move.from_column].cards
    return unless index = cards.index { |card| card.id == move.card }
    card = cards.delete_at(index)
    target = @columns[move.to_column].cards
    target.insert(move.to_index.clamp(0, target.size), card)
  end

  private def week_calendar(ui, monday)
    section(ui, "Week calendar", "Drag events to move them in 15 minute steps, or pull the bottom edge to resize.")
    result = ui.week_calendar("week", monday, @week, hours: 8..19, height: 420)
    @week = result.events
    return unless clicked = result.clicked
    event = @week[clicked]
    ui.toast(event.title, description: event.detail)
  end

  private def gantt(ui, start)
    section(ui, "Gantt", "Drag bars to reschedule, pull either end to change the length. Curves follow dependencies.")
    result = ui.gantt("plan", @tasks, start, 42, today: Time.local)
    @tasks = result.tasks
    return unless clicked = result.clicked
    task = @tasks[clicked]
    finish = task.finish
    ui.toast(task.name, description: finish ? "#{(finish - task.start).total_days.round.to_i} days" : "Milestone")
  end

  private def month_calendar(ui)
    section(ui, "Month calendar", "Bars for days off and trips, timed events in time order, +N more when a day is full. Drag events to another day.")
    result = ui.month_calendar("month", @month, @events, @picked, movable: true)
    @month, @picked, @events = result.month, result.selected, result.events
    result.clicked.try { |index| ui.toast(@events[index].title, description: "Opened from the month calendar") }
  end
end
