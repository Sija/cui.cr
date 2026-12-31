require "./spec_helper"

private MONDAY = Time.utc(2026, 11, 2)

describe CUI::Frame do
  it "moves a card to another column" do
    move, clicked = nil, 0
    stage = Stage.open(700, 400) do |ui|
      dropped = ui.kanban("board") do
        ui.kanban_column("To do", 1, dot: :accent, limit: 3) do
          clicked += 1 if ui.kanban_card(7) { ui.text("Write") }
        end
        ui.kanban_column("Done", 0) { }
      end
      move = dropped if dropped
    end
    stage.draw
    stage.click(100, 75)
    clicked.should eq(1)
    stage.drag({100, 75}, {440, 90})
    stage.draw
    moved = move.should_not be_nil
    {moved.card, moved.from_column, moved.to_column, moved.to_index}.should eq({7, 0, 1, 0})
  end

  it "moves an event of the week" do
    events = [
      CUI::CalendarEvent.new("Elsewhere", MONDAY + 30.days, MONDAY + 30.days + 1.hour),
      CUI::CalendarEvent.new("Standup", MONDAY + 9.hours, MONDAY + 10.hours),
    ]
    clicked = nil
    stage = Stage.open(800, 600) do |ui|
      result = ui.week_calendar("week", MONDAY, events, hours: 8..18, hour_height: 40)
      events = result.events
      clicked = result.clicked || clicked
    end
    stage.draw
    # The header is 57 points high and an hour 40.
    stage.click(90, 57 + 50)
    clicked.should eq(1)
    stage.drag({90, 57 + 50}, {90 + 106, 57 + 90})
    events[1].start.should eq(MONDAY + 1.day + 10.hours)
    events[1].finish.should eq(MONDAY + 1.day + 11.hours)
    events[0].start.should eq(MONDAY + 30.days)
    expect_raises(ArgumentError) { stage.ctx.frame(&.week_calendar("bad", MONDAY, events, hours: 9..9)) }
    expect_raises(ArgumentError) { stage.ctx.frame(&.week_calendar("bad", MONDAY, events, hours: 8...18)) }
  end

  it "moves an event of the week without a finish" do
    events = [CUI::CalendarEvent.new("Standup", MONDAY + 9.hours)]
    stage = Stage.open(800, 600) do |ui|
      events = ui.week_calendar("week", MONDAY, events, hours: 8..18, hour_height: 40).events
    end
    stage.draw
    stage.drag({90, 57 + 50}, {90 + 106, 57 + 90})
    {events[0].start, events[0].finish}.should eq({MONDAY + 1.day + 10.hours, nil})
  end

  it "browses months" do
    month, day, activated = MONDAY, nil.as(Time?), nil.as(Time?)
    events = [CUI::CalendarEvent.new("Trip", MONDAY, MONDAY + 2.days, all_day: true, tone: :info)]
    stage = Stage.open(900, 800) do |ui|
      result = ui.month_calendar("month", month, events, day, movable: true, today: MONDAY)
      month, day, events = result.month, result.selected, result.events
      activated ||= result.activated
    end
    stage.draw
    day.should be_nil
    stage.click(300, 400)
    day.should_not be_nil
    stage.press(:enter)
    activated.should eq(day)
    stage.press(:page_down)
    month.month.should eq(12)
  end

  it "moves an event of the month" do
    events = [CUI::CalendarEvent.new("Trip", MONDAY + 9.hours, MONDAY + 10.hours)]
    stage = Stage.open(900, 800) do |ui|
      events = ui.month_calendar("month", MONDAY, events, movable: true, today: MONDAY).events
    end
    stage.draw
    # The second row of cells holds the 2nd.
    y = (100..400).step(4).find do |v|
      stage.drag({60, v}, {60 + 128, v})
      stage.draw
      events[0].start != MONDAY + 9.hours
    end
    y.should_not be_nil
    events[0].start.should eq(MONDAY + 1.day + 9.hours)
    events[0].finish.should eq(MONDAY + 1.day + 10.hours)
  end

  it "moves a task" do
    tasks = [
      CUI::GanttTask.new("Design", MONDAY, MONDAY + 4.days, owner: "Ada", progress: 1),
      CUI::GanttTask.new("Build", MONDAY + 4.days, MONDAY + 9.days, depends_on: 0),
      CUI::GanttTask.new("Ship", MONDAY + 10.days, milestone: true),
    ]
    stage = Stage.open(900, 400) do |ui|
      tasks = ui.gantt("plan", tasks, MONDAY, 20, today: MONDAY + 3.days, day_width: 30).tasks
    end
    stage.draw
    x = (200..500).step(20).find do |v|
      stage.drag({v, 76}, {v + 60, 76})
      tasks[0].start != MONDAY
    end
    x.should_not be_nil
    tasks[0].start.should eq(MONDAY + 2.days)
    tasks[0].finish.should eq(MONDAY + 6.days)
    expect_raises(ArgumentError) { stage.ctx.frame(&.gantt("bad", tasks, MONDAY, 0)) }
  end

  it "leaves out the day of a midnight finish" do
    pixels = {1.day, 1.day - 1.minute}.map do |finish|
      events = [CUI::CalendarEvent.new("Late", MONDAY + 22.hours, MONDAY + finish)]
      stage = Stage.open(900, 800) { |ui| ui.month_calendar("month", MONDAY, events, today: MONDAY) }
      stage.draw
      stage.ctx.pixels
    end
    (pixels[0] == pixels[1]).should be_true
  end

  it "shows events in the zone of the calendar" do
    # 22:00 on the day before.
    start = (MONDAY + 1.day + 3.hours).in(Time::Location.fixed(-5 * 3600))
    draws = {
      ->(ui : CUI::Frame, events : Array(CUI::CalendarEvent)) { ui.week_calendar("week", MONDAY, events, hours: 0..12); nil },
      ->(ui : CUI::Frame, events : Array(CUI::CalendarEvent)) { ui.month_calendar("month", MONDAY, events, today: MONDAY); nil },
    }
    draws.each do |draw|
      pixels = {start, start.to_utc}.map do |time|
        events = [CUI::CalendarEvent.new("Call", time, time + 1.hour)]
        stage = Stage.open(900, 800) { |ui| draw.call(ui, events) }
        stage.draw
        stage.ctx.pixels
      end
      (pixels[0] == pixels[1]).should be_true
    end
  end

  it "keeps the zone of a moved event" do
    zone = Time::Location.fixed(-5 * 3600)
    events = [CUI::CalendarEvent.new("Call", (MONDAY + 9.hours).in(zone), (MONDAY + 10.hours).in(zone))]
    stage = Stage.open(800, 600) do |ui|
      events = ui.week_calendar("week", MONDAY, events, hours: 8..18, hour_height: 40).events
    end
    stage.draw
    stage.drag({90, 57 + 50}, {90 + 106, 57 + 90})
    events[0].start.should eq(MONDAY + 1.day + 10.hours)
    events[0].start.location.should eq(zone)
    events[0].finish.should eq(MONDAY + 1.day + 11.hours)
  end

  it "gives a gantt task without a finish one day" do
    start = MONDAY + 1.day
    tasks = [] of CUI::GanttTask
    results = (190..320).step(6).map do |x|
      tasks = [CUI::GanttTask.new("Ship", start)]
      stage = Stage.open(900, 500) { |ui| tasks = ui.gantt("plan", tasks, MONDAY, 14, day_width: 40).tasks }
      stage.drag({x, 76}, {x + 80, 76})
      {tasks[0].start, tasks[0].finish}
    end.to_a.uniq!
    results.should contain({start + 2.days, nil})
    results.should contain({start, start + 3.days})
    results.all? { |(from, _)| from >= start }.should be_true
  end

  it "resizes an event that runs past midnight" do
    event = CUI::CalendarEvent.new("Party", MONDAY + 20.hours, MONDAY + 26.hours)
    events = [event]
    stage = Stage.open(900, 900) do |ui|
      events = ui.week_calendar("week", MONDAY, events, hours: 14..24, hour_height: 40).events
    end
    stage.draw
    # The day ends at 457.
    stage.ctx.mouse_move(90, 454)
    stage.draw 1
    stage.ctx.mouse_button(true)
    stage.draw 1
    events.should eq([event])
    stage.ctx.mouse_move(90, 376)
    stage.draw 1
    events[0].finish.should eq(MONDAY + 22.hours)
    stage.ctx.mouse_button(false)
    stage.draw 1
    {events[0].start, events[0].finish}.should eq({MONDAY + 20.hours, MONDAY + 22.hours})

    events = [event]
    stage.press(:up, CUI::Modifiers::Shift)
    events[0].finish.should eq(MONDAY + 23.hours + 45.minutes)
  end

  it "moves to a day whose midnight the clock skips" do
    zone = Time::Location.load("America/Santiago")
    friday = Time.local(2026, 9, 4, location: zone)
    first = Time.local(2026, 9, 6, 1, location: zone)

    tasks = [] of CUI::GanttTask
    starts = (190..320).step(6).map do |x|
      tasks = [CUI::GanttTask.new("Ship", friday)]
      stage = Stage.open(900, 500) { |ui| tasks = ui.gantt("plan", tasks, friday, 14, day_width: 40).tasks }
      stage.drag({x, 76}, {x + 80, 76})
      tasks[0].start
    end
    starts.to_a.should contain(first)

    events = [] of CUI::CalendarEvent
    selected = nil.as(Time?)
    picked = [] of Time?
    stage = Stage.open(900, 800) do |ui|
      result = ui.month_calendar("month", friday, events, selected, today: friday)
      selected = result.selected
    end
    (100..700).step(40) do |y|
      stage.click(850, y)
      picked << selected
    end
    picked.should contain(first)
  end

  it "keeps the duration of an event moved to a start that the clock skips" do
    zone = Time::Location.load("America/Santiago")
    saturday = Time.local(2026, 9, 5, location: zone)
    at = ->(day : Int32, hour : Int32, minute : Int32) { Time.local(2026, 9, day, hour, minute, location: zone) }
    {
      { {0, 45}, {1, 15}, {1, 45}, {2, 15} },
      { {0, 0}, {1, 0}, {1, 0}, {2, 0} },
      { {0, 15}, {3, 0}, {1, 15}, {4, 0} },
      { {1, 30}, {3, 0}, {1, 30}, {3, 0} },
    }.each do |start, finish, new_start, new_finish|
      event = CUI::CalendarEvent.new("Night", at.call(5, *start), at.call(5, *finish))
      expected = {at.call(6, *new_start), at.call(6, *new_finish)}

      events = [event]
      stage = Stage.open(800, 600) do |ui|
        events = ui.week_calendar("week", saturday, events, hours: 0..10, hour_height: 40).events
      end
      stage.draw
      y = 57 + start[0] * 40 + start[1] * 40 / 60 + 8
      stage.drag({90, y}, {90 + 106, y})
      {events[0].start, events[0].finish}.should eq(expected)

      events = [event]
      stage = Stage.open(900, 800) do |ui|
        events = ui.month_calendar("month", saturday, events, movable: true, today: saturday).events
      end
      stage.draw
      (100..400).step(4).find do |v|
        stage.drag({700, v}, {700 + 128, v})
        stage.draw
        events[0].start != event.start
      end
      {events[0].start, events[0].finish}.should eq(expected)
    end
  end
end
