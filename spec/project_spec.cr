require "./spec_helper"

describe CUI::Query do
  it "tests records" do
    query = CUI::Query.new([CUI::QueryField.new("Title"), CUI::QueryField.new("Votes", :number),
                            CUI::QueryField.new("State", :choice, %w[open closed])])
    query.matches?(["a", "1", "open"]).should be_true
    query.add(0, "contains", "bug")
    query.add(1, ">=", "3")
    query.size.should eq(2)
    query.matches?(["A bug", "3", "open"]).should be_true
    query.matches?(["A bug", "2", "open"]).should be_false
    query.to_s.should contain("bug")
    CUI::Query.operators(:bool).should eq(["is true", "is false"])
    expect_raises(ArgumentError) { query.add(1, "contains", "3") }
    expect_raises(ArgumentError) { query.add(0, "is", "x" * 64) }
    expect_raises(ArgumentError) { query.matches?(["a"]) }
    query.clear
    query.size.should eq(0)
    query.add(2, "is", "open")
    query.group(any: true) do
      query.add(0, "contains", "bug")
      query.add(1, ">", "5")
    end
    query.size.should eq(3)
    query.matches?(["A bug", "1", "open"]).should be_true
    query.matches?(["Idea", "6", "open"]).should be_true
    query.matches?(["Idea", "1", "open"]).should be_false
    query.matches?(["A bug", "6", "closed"]).should be_false
  end

  it "leaves the group when it is cleared inside" do
    query = CUI::Query.new([CUI::QueryField.new("Title")])
    query.group do
      query.group { query.clear }
      query.add(0, "is", "a")
    end
    query.add(0, "is", "b")
    expected = CUI::Query.new(query.fields)
    expected.add(0, "is", "a")
    expected.add(0, "is", "b")
    query.to_s.should eq(expected.to_s)
    depths = [] of Int32
    query.edit { |_, _, nodes, count, _| depths = Array.new(count.value) { |index| nodes[index].depth.to_i }; false }
    depths.should eq([0, 1, 1])
  end
end

describe CUI do
  it "finds the next run of a schedule" do
    zone = Time::Location.fixed(7200)
    CUI.next_cron_run("30 9 * * *", Time.local(2026, 1, 1, 10, location: zone))
      .should eq(Time.local(2026, 1, 2, 9, 30, location: zone))
    CUI.next_cron_run("nonsense", Time.utc).should be_nil
  end
end

describe CUI::Frame do
  it "edits pairs" do
    pairs = [CUI::KeyValue.new("Accept", "text/plain")]
    stage = Stage.open(600, 300) { |ui| pairs = ui.key_value_editor("headers", pairs) }
    stage.draw
    stage.click(9, 15)
    pairs[0].enabled.should be_false
    stage.click(100, 51)
    "X-Id".each_char { |char| stage.type(char.to_s) }
    pairs.map(&.key).should eq(["Accept", "X-Id"])
    expect_raises(ArgumentError) do
      stage.ctx.frame(&.key_value_editor("bad", [CUI::KeyValue.new("k" * 64)]))
    end
  end

  it "lists problems" do
    result = nil
    stage = Stage.open(600, 300) do |ui|
      result = ui.problems("problems", [
        CUI::Diagnostic.new(:error, "Undefined method", "a.cr", 3, 5, "crystal"),
        CUI::Diagnostic.new(:warning, "Unused", "b.cr"),
      ])
      GC.collect
    end
    stage.draw
    result.try(&.shown).should eq(2)
    result.try(&.activated).should be_nil
  end

  it "selects jobs, commits and nodes" do
    job = commit = node = nil.as(Int32?)
    stage = Stage.open(800, 900) do |ui|
      job = ui.pipeline("build", %w[Test Ship], [
        CUI::PipelineJob.new("specs", 0, :passed, 3.seconds), CUI::PipelineJob.new("deploy", 1),
      ], job).selected
      commit = ui.commit_graph("log", [
        CUI::Commit.new("aaaaaaaa", "Merge", [1, 2], refs: "main"), CUI::Commit.new("bbbbbbbb", "Fix", [2]),
        CUI::Commit.new("cccccccc", "Start", author: "Ada", date: "Mar 3"),
      ], commit, height: 200).selected
      node = ui.graph_view("deps", [CUI::GraphNode.new("app"), CUI::GraphNode.new("lib", "shard")],
        [CUI::GraphEdge.new(0, 1, "uses", 2, :dashed)], node, height: 300).selected
      GC.collect
    end
    stage.draw
    {% for name, area in {job: "80, 60, 200", commit: "400, 100, 330", node: "0, 340, 640"} %}
      {% x, from, to = area.split(", ") %}
      ({{ from.id }}..{{ to.id }}).step(12) do |y|
        (40..760).step(40) { |x| stage.click(x, y) unless {{ name.id }} }
      end
      {{ name.id }}.should_not be_nil
    {% end %}
    expect_raises(ArgumentError) { stage.ctx.frame(&.graph_view("bad", [] of CUI::GraphNode, [CUI::GraphEdge.new(0, 1)])) }
  end

  it "edits a query" do
    query = CUI::Query.new([CUI::QueryField.new("Title")])
    changes = 0
    stage = Stage.open(600, 300) { |ui| ui.query_builder("filter", query) { changes += 1 } }
    8.times do
      stage.press(:tab)
      stage.press(:enter) if query.size.zero?
      stage.press(:escape)
    end
    changes.should be > 0
  end

  it "edits a schedule" do
    schedule = CUI::TextBuffer.new("30 9 * * 1-5")
    result = nil
    now = Time.utc(2026, 11, 2, 10)
    stage = Stage.open(600, 400) { |ui| result = ui.schedule_picker("backup", schedule, now: now) }
    stage.draw
    state = result.should_not be_nil
    state.valid.should be_true
    state.next_run.should eq(Time.utc(2026, 11, 3, 9, 30))
    stage.ctx.frame do |ui|
      ui.describe_cron("30 9 * * 1-5").should eq("Every weekday at 09:30")
      ui.describe_cron("nonsense").should be_nil
      ui.schedule_picker("local", schedule, upcoming: 0).valid.should be_true
    end
  end

  it "shows shortcuts on a keyboard" do
    result = nil
    clicked = nil
    save = CUI::KeyBinding.new(CUI::Shortcut.new(:s, primary: true), "Save")
    stage = Stage.open(900, 500) do |ui|
      result = ui.keymap("keys", [save, save.copy_with(action: "Search")], categories: %w[File], modifiers: save.shortcut.modifiers)
      clicked ||= result.try(&.clicked)
    end
    stage.draw
    result.try(&.conflicts).should eq(1)
    result.try(&.modifiers).should eq(save.shortcut.modifiers)
    (60..400).step(20) { |y| stage.click(300, y) unless clicked }
    clicked.should_not be_nil
  end

  it "schedules by the clock when it changes" do
    zone = Time::Location.load("Europe/Warsaw")
    at = ->(month : Int32, day : Int32, hour : Int32, minute : Int32) { Time.local(2026, month, day, hour, minute, location: zone) }
    CUI.next_cron_run("30 9 * * *", at.call(3, 28, 12, 0)).should eq(at.call(3, 29, 9, 30))
    CUI.next_cron_run("30 9 * * *", at.call(10, 24, 12, 0)).should eq(at.call(10, 25, 9, 30))
    CUI.next_cron_run("0 12 1 7 *", at.call(1, 1, 0, 0)).should eq(at.call(7, 1, 12, 0))
    # 2:30 does not exist on this day.
    CUI.next_cron_run("30 2 * * *", at.call(3, 28, 12, 0)).should eq(at.call(3, 29, 3, 30))
    time = at.call(10, 25, 0, 50)
    6.times do
      following = CUI.next_cron_run("*/20 * * * *", time).should_not be_nil
      following.should be > time
      time = following
    end
  end

  it "runs a skipped time after the change" do
    zone = Time::Location.load("Europe/Warsaw")
    run = Time.utc(2026, 3, 29, 1, 30)
    {Time.utc(2025, 7, 1), Time.utc(2026, 3, 28), Time.utc(2026, 3, 29, 1, 10)}.each do |time|
      CUI.next_cron_run("30 2 29 3 *", time.in(zone)).should eq(run)
    end
    CUI.next_cron_run("*/15 * * * *", Time.utc(2026, 3, 29, 0, 45).in(zone)).should eq(Time.utc(2026, 3, 29, 1))
  end

  it "repeats only frequent runs when the clock goes back" do
    zone = Time::Location.load("Europe/Warsaw")
    {"*/15 * * * *" => 15.minutes, "0 * * * *" => 1.hour}.each do |expression, step|
      time = Time.utc(2026, 10, 24, 22).in(zone)
      20.times do
        CUI.next_cron_run(expression, time).should eq(time + step)
        time += step
      end
    end
    first = Time.utc(2026, 10, 25, 0, 30)
    CUI.next_cron_run("30 2 * * *", Time.utc(2026, 1, 1).in(zone)).should eq(Time.utc(2026, 1, 1, 1, 30))
    CUI.next_cron_run("30 2 25 10 *", Time.utc(2026, 1, 1).in(zone)).should eq(first)
    # The second 2:10 of that night.
    {first, Time.utc(2026, 10, 25, 1, 10)}.each do |time|
      CUI.next_cron_run("30 2 * * *", time.in(zone)).should eq(Time.utc(2026, 10, 26, 1, 30))
    end
  end

  it "needs room for a schedule" do
    buffer = CUI::TextBuffer.new("0 9 * * *", capacity: 10)
    expect_raises(ArgumentError) { CUI::Context.new.frame(&.schedule_picker("s", buffer)) }
  end
end
