module CUI
  # A card dropped on a `Frame#kanban`. Remove it from its column first, then
  # insert it at *to_index*.
  alias KanbanMove = LibCUI::KanbanMove

  alias GanttState = LibCUI::GanttState

  # An event of `Frame#week_calendar` and `Frame#month_calendar`. *finish* is
  # exclusive for a timed event, which takes an hour without it. An event for
  # *all_day* covers the days of both.
  #
  # Calendars show timed events in the zone of their own time, and events for a
  # whole day on the same dates everywhere.
  record CalendarEvent, title : String, start : Time, finish : Time? = nil, detail : String? = nil,
    all_day : Bool = false, tone : Tone = Tone::Neutral

  # The updated events of `Frame#week_calendar`, and the index of a clicked one.
  record WeekResult, events : Array(CalendarEvent), clicked : Int32?

  # The state to keep after `Frame#month_calendar`. *clicked* is the index of an
  # event. *activated* is a day given a double click or Enter, to add an event to.
  record MonthResult, month : Time, selected : Time?, events : Array(CalendarEvent),
    clicked : Int32?, activated : Time?

  # A task of `Frame#gantt`, from the day of *start* up to the day of *finish*,
  # which is not part of it, each in its own zone. It takes a day without a
  # *finish*, and a *milestone* needs only its start. *depends_on* is the index of
  # another task.
  record GanttTask, name : String, start : Time, finish : Time? = nil, owner : String? = nil,
    progress : Float64 | Int32 = 0, tone : Tone = Tone::Neutral, depends_on : Int32? = nil,
    milestone : Bool = false, state : GanttState = GanttState::Auto

  # The updated tasks of `Frame#gantt`, and the index of a clicked one.
  record GanttResult, tasks : Array(GanttTask), clicked : Int32?
end

class CUI::Frame
  # A board of `#kanban_column`s with cards to drag. Returns where a card was
  # dropped.
  #
  # ```
  # move = ui.kanban("board") do
  #   columns.each do |column|
  #     ui.kanban_column(column.title, column.cards.size) do
  #       column.cards.each { |card| ui.kanban_card(card.id) { ui.text(card.title) } }
  #     end
  #   end
  # end
  # if move
  #   card = columns[move.from_column].take(move.card)
  #   columns[move.to_column].cards.insert(move.to_index, card)
  # end
  # ```
  def kanban(id : String, &) : KanbanMove?
    move = KanbanMove.new
    LibCUI.kanban_begin(self, id)
    begin
      yield self
    ensure
      dropped = LibCUI.kanban_end(self, pointerof(move))
    end
    move if dropped
  end

  # A column of a `#kanban` with *count* cards. *limit* marks it when it holds
  # more. Returns true when the button to add a card is clicked.
  def kanban_column(title : String, count : Int32, *, dot : Color | Token? = nil,
                    limit : Int32 = 0, width : Number = 0, &) : Bool
    opts = LibCUI::KanbanColumnOpts.new(dot: paint(dot), limit: limit, width: width.to_f32)
    added = LibCUI.kanban_column_begin_ex(self, title, count, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.kanban_column_end(self)
    end
    added
  end

  # A card of a `#kanban_column`, with your own number for it. Returns true when
  # clicked.
  def kanban_card(id : Int32, &) : Bool
    clicked = LibCUI.kanban_card_begin(self, id)
    begin
      yield self
    ensure
      LibCUI.kanban_card_end(self)
    end
    clicked
  end

  # The seven days from *start*, with events to move and resize. *hours* are the
  # ones to show. It skips events of other days or for a whole day.
  #
  # ```
  # result = ui.week_calendar("week", monday, events)
  # events = result.events
  # ```
  def week_calendar(id : String, start : Time, events : Array(CalendarEvent), *,
                    hours : Range = 7..21, hour_height : Number = 0, read_only : Bool = false,
                    plain : Bool = false, height : Size | Number? = nil) : WeekResult
    raise ArgumentError.new("Use an inclusive range of hours") if hours.excludes_end?
    unless 0 <= hours.begin < hours.end <= 24
      raise ArgumentError.new("Expected an increasing range of hours")
    end
    first = day_number(start)
    shown = [] of Int32
    entries = [] of LibCUI::CalEvent
    zone = start.location
    events.each_with_index do |event, index|
      begins = event.start.in(zone)
      day = day_number(begins) - first
      next if event.all_day || !(0 <= day < 7)
      last = finish_of(event).in(zone)
      finish = hour_of(last) + 24 * (day_number(last) - first - day)
      shown << index
      entries << LibCUI::CalEvent.new(title: cstr(event.title), detail: cstr(event.detail), day: day,
        start: hour_of(begins), end_: finish.clamp(hour_of(begins), 24_f32), tone: event.tone)
    end
    opts = LibCUI::WeekOpts.new(start_hour: hours.begin.to_f32, end_hour: hours.end.to_f32,
      hour_height: hour_height.to_f32, height: extent(height), read_only: read_only, plain: plain)
    slots = kept(entries)
    clicked = LibCUI.week_calendar_ex(self, id, native_date(start), slots, entries.size, pointerof(opts))
    updated = nil
    entries.each_with_index do |before, slot|
      after = slots[slot]
      next if {after.day, after.start, after.end_} == {before.day, before.start, before.end_}
      updated ||= events.dup
      event = events[shown[slot]]
      days = after.day - before.day
      begins, finish = event.start, finish_of(event)
      if {after.day, after.start} == {before.day, before.start}
        # The end of the day stands for a later finish, so this is no change of that.
        midnight = Time.utc(*event.start.in(zone).date)
        finish = on_clock(midnight.shift(minutes: minutes_between(0, after.end_)), zone).in(finish.location)
      else
        begins, finish = move(event, zone, days, minutes_between(before.start, after.start))
        finish = nil unless event.finish
      end
      updated[shown[slot]] = event.copy_with(start: begins, finish: finish)
    end
    WeekResult.new(updated || events, clicked >= 0 ? shown[clicked] : nil)
  end

  private def finish_of(event : CalendarEvent) : Time
    event.finish || event.start + 1.hour
  end

  private def finish_of(task : GanttTask) : Time
    task.finish || (task.milestone ? task.start : shift_time(task.start, task.start.location, 1))
  end

  # Moves both ends of a timed event by the clock of *zone*. When that skips the new
  # start, or repeats an hour so that the finish comes first, the event keeps its
  # duration instead: a drag moves it on every frame, which would shrink it more
  # and more.
  private def move(event : CalendarEvent, zone : Time::Location, days : Int32, minutes : Int32 = 0) : {Time, Time}
    finish = finish_of(event)
    start = shift_time(event.start, zone, days, minutes)
    moved = shift_time(finish, zone, days, minutes)
    on_time = wall_clock(start, zone) == wall_clock(event.start, zone).shift(days: days, minutes: minutes)
    moved = (start + (finish - event.start)).in(finish.location) unless on_time && moved > start
    {start, moved}
  end

  private def hour_of(time : Time) : Float32
    (time.hour + time.minute / 60).to_f32
  end

  private def minutes_between(before : Number, after : Number) : Int32
    ((after - before) * 60).round.to_i
  end

  # A month of events, which move to another day when *movable*. *today* replaces
  # the date of the system.
  #
  # ```
  # result = ui.month_calendar("month", month, events, day)
  # month, day, events = result.month, result.selected, result.events
  # ```
  def month_calendar(id : String, month : Time, events : Array(CalendarEvent), selected : Time? = nil, *,
                     first_weekday : Time::DayOfWeek = :monday, movable : Bool = false,
                     twelve_hour : Bool = false, today : Time? = nil,
                     month_names : Array(String)? = nil, day_names : Array(String)? = nil,
                     cell_height : Number = 0) : MonthResult
    zone = month.location
    entries = events.map do |event|
      first, last = month_span(event, zone)
      LibCUI::MonthEvent.new(title: cstr(event.title), start: native_date(first),
        end_: native_date(last), time: hour_of(first), all_day: event.all_day, tone: event.tone)
    end
    shown = native_date(month)
    day = selected ? native_date(selected) : LibCUI::Date.new
    opts = LibCUI::MonthOpts.new(selected: pointerof(day), first_weekday: first_weekday.value - 1,
      cell_height: cell_height.to_f32, hour12: twelve_hour, movable: movable)
    opts.month_names = chart_labels(month_names, 12)
    opts.day_names = chart_labels(day_names, 7)
    opts.today = native_date(today) if today
    result = LibCUI.month_calendar_ex(self, id, pointerof(shown), kept(entries), entries.size, pointerof(opts))
    if result.moved >= 0
      events = events.dup
      event = events[result.moved]
      if event.all_day
        begins, finish = {event.start, finish_of(event)}.map { |time| shift_time(time, time.location, result.moved_days) }
      else
        begins, finish = move(event, zone, result.moved_days)
      end
      events[result.moved] = event.copy_with(start: begins, finish: event.finish && finish)
    end
    month = crystal_date(shown, zone) if result.month_changed
    if day.year.zero?
      selected = nil
    elsif !selected || day != native_date(selected)
      selected = crystal_date(day, zone)
    end
    MonthResult.new(month, selected, events, found(result.event), result.day_activated ? selected : nil)
  end

  # The first and the last day of an event.
  private def month_span(event : CalendarEvent, zone : Time::Location) : {Time, Time}
    finish = event.finish || event.start
    return {event.start, finish} if event.all_day
    # One that ends at midnight is not on the next day.
    finish -= 1.nanosecond if finish > event.start
    {event.start.in(zone), finish.in(zone)}
  end

  # Tasks on a timeline of *days* from *start*, with bars to move and resize.
  # *today* is a day to mark, after *start*.
  #
  # ```
  # tasks = ui.gantt("plan", tasks, monday, 28, today: Time.local).tasks
  # ```
  def gantt(id : String, tasks : Array(GanttTask), start : Time, days : Int32, *,
            today : Time? = nil, read_only : Bool = false, plain : Bool = false,
            day_width : Number = 0, row_height : Number = 0,
            height : Size | Number? = nil) : GanttResult
    raise ArgumentError.new("Expected at least one day") unless days > 0
    origin = day_number(start)
    entries = tasks.map do |task|
      check_choice(tasks, task.depends_on)
      LibCUI::GanttTask.new(name: cstr(task.name), owner: cstr(task.owner),
        start: day_number(task.start) - origin, end_: day_number(finish_of(task)) - origin,
        progress: task.progress.to_f32, tone: task.tone, depends_on: task.depends_on || -1,
        milestone: task.milestone, state: task.state)
    end
    opts = LibCUI::GanttOpts.new(day_width: day_width.to_f32, row_height: row_height.to_f32,
      height: extent(height), read_only: read_only, plain: plain)
    opts.today = day_number(today) - origin if today
    slots = kept(entries)
    clicked = LibCUI.gantt_ex(self, id, slots, entries.size, native_date(start), days, pointerof(opts))
    moved = entries.each_index.select do |index|
      {slots[index].start, slots[index].end_} != {entries[index].start, entries[index].end_}
    end.to_a
    tasks = tasks.dup unless moved.empty?
    moved.each do |index|
      task = tasks[index]
      before, after = entries[index], slots[index]
      resized = after.end_ - after.start != before.end_ - before.start
      finish = finish_of(task)
      finish = task.finish || resized ? shift_time(finish, finish.location, after.end_ - before.end_) : nil
      begins = shift_time(task.start, task.start.location, after.start - before.start)
      tasks[index] = task.copy_with(start: begins, finish: finish)
    end
    GanttResult.new(tasks, found(clicked))
  end
end
