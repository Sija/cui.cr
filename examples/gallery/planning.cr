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

  # Days count from Monday, times are in hours.
  WEEK = [
    native(CalEvent.new(title: "Standup", detail: "Zoom", day: 0, start: 9.5, end_: 9.75, tone: :info)),
    native(CalEvent.new(title: "Design review", detail: "Room 2", day: 0, start: 11, end_: 12.5, tone: :violet)),
    native(CalEvent.new(title: "Lunch with Maya", day: 1, start: 12.5, end_: 13.5, tone: :success)),
    native(CalEvent.new(title: "Standup", detail: "Zoom", day: 1, start: 9.5, end_: 9.75, tone: :info)),
    native(CalEvent.new(title: "Release planning", detail: "Room 1", day: 2, start: 10, end_: 11.5, tone: :warning)),
    native(CalEvent.new(title: "1:1 Jonas", day: 2, start: 10.5, end_: 11, tone: :rose)),
    native(CalEvent.new(title: "Focus time", detail: "No meetings", day: 2, start: 14, end_: 17, tone: :teal)),
    native(CalEvent.new(title: "Standup", detail: "Zoom", day: 3, start: 9.5, end_: 9.75, tone: :info)),
    native(CalEvent.new(title: "Customer call", detail: "Northlight", day: 3, start: 15, end_: 16, tone: :danger)),
    native(CalEvent.new(title: "Demo day", detail: "All hands", day: 4, start: 16, end_: 17.5, tone: :violet)),
    native(CalEvent.new(title: "Gym", day: 5, start: 10, end_: 11.5, tone: :success)),
  ]

  @week : Array(LibCUI::CalEvent) = WEEK.dup

  # No tones: each bar takes its state's color, worked out from its progress and
  # today. Days count from the start of the chart.
  TASKS = [
    native(GanttTask.new(name: "Research", owner: "Maya Okafor", start: 0, end_: 5, progress: 1, depends_on: -1)),
    native(GanttTask.new(name: "Wireframes", owner: "Aiko Tanaka", start: 4, end_: 10, progress: 1, depends_on: 0)),
    native(GanttTask.new(name: "Design system", owner: "Rosa Delgado", start: 8, end_: 17, progress: 0.7, depends_on: 1)),
    native(GanttTask.new(name: "Core engine", owner: "Jonas Berg", start: 6, end_: 20, progress: 0.55, depends_on: 0)),
    native(GanttTask.new(name: "Platform backends", owner: "Daniel Mensah", start: 14, end_: 26, progress: 0.2, depends_on: 3)),
    native(GanttTask.new(name: "Beta", start: 27, end_: 27, depends_on: 4, milestone: true)),
    native(GanttTask.new(name: "Docs and launch", owner: "Priya Nair", start: 28, end_: 36, depends_on: 5)),
  ]

  @tasks : Array(LibCUI::GanttTask) = TASKS.dup

  @month = LibCUI::Date.new
  @picked = LibCUI::Date.new
  # The days each event of the month was dragged by.
  @shifts : Array(Int32) = Array.new(EVENTS.size, 0)

  def render(ui : CUI::Frame)
    kanban(ui)
    today = Time.local.at_beginning_of_day
    monday = today.at_beginning_of_week
    week_calendar(ui, monday)
    gantt(ui, monday.shift(days: -7), today.day_of_week.value - 1 + 7)
    month_calendar(ui, today.at_beginning_of_month)
  end

  private def kanban(ui)
    section(ui, "Kanban", "Drag cards within and between columns. Columns can carry a work-in-progress limit.")
    native ui.kanban_begin("board")
    @columns.each do |column|
      added = native ui.kanban_column(column.name, column.cards.size, dot: column.color, limit: column.limit, width: 264) do
        column.cards.each { |card| kanban_card(ui, card) }
      end
      ui.toast("New card", description: column.name) if added
    end
    move = LibCUI::KanbanMove.new
    apply(move) if native ui.kanban_end(pointerof(move))
  end

  private def kanban_card(ui, card)
    clicked = native ui.kanban_card(card.id) do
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
    clicked = native ui.week_calendar("week", Page.date(monday), @week, @week.size, start_hour: 8, end_hour: 19, height: 420)
    return if clicked < 0
    event = @week[clicked]
    ui.toast(String.new(event.title), description: (String.new(event.detail) if event.detail))
  end

  private def gantt(ui, origin, today)
    section(ui, "Gantt", "Drag bars to reschedule, pull either end to change the length. Curves follow dependencies.")
    clicked = native ui.gantt("plan", @tasks, @tasks.size, Page.date(origin), 42, today: today)
    return if clicked < 0
    task = @tasks[clicked]
    ui.toast(String.new(task.name), description: task.milestone ? "Milestone" : "#{task.end_ - task.start} days")
  end

  private def month_calendar(ui, first)
    section(ui, "Month calendar", "Bars for days off and trips, timed events in time order, +N more when a day is full. Drag events to another day.")
    events = EVENTS.map_with_index do |title, index|
      start = first.shift(days: index * 5 % 27 + @shifts[index])
      event = native MonthEvent.new(title: title, start: Page.date(start), time: 9 + index % 8,
        all_day: title.in?(TRIPS) || title == "Release", tone: CUI::Tone.new(1 + index % 8))
      event.end_ = Page.date(start.shift(days: 2)) if title.in?(TRIPS)
      event
    end
    result = native ui.month_calendar("month", pointerof(@month), events, events.size, selected: pointerof(@picked), movable: true)
    @shifts[result.moved] += result.moved_days if result.moved >= 0
    ui.toast(EVENTS[result.event], description: "Opened from the month calendar") if result.event >= 0
  end
end
