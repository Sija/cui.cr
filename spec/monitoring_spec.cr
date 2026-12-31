require "./spec_helper"

describe CUI::Frame do
  it "sends a request" do
    method, url = CUI::HttpMethod::Post, CUI::TextBuffer.new("https://example.com")
    sent = [] of CUI::HttpMethod
    stage = Stage.open(700, 200) do |ui|
      bar = ui.request_bar("request", method, url)
      method = bar.method
      sent << method if bar.send
      ui.response_status(404, 0.2.seconds, 2048)
    end
    stage.draw
    stage.click(300, 20)
    stage.press(:enter)
    sent.should eq([CUI::HttpMethod::Post])
  end

  it "shows uptime" do
    hover = nil
    stage = Stage.open(700, 200) do |ui|
      hover = ui.uptime("status", [CUI::UptimeService.new("API", [1.0, 0.5, nil])], last_day: Time.utc(2026, 1, 3))
      GC.collect
    end
    stage.draw
    hover.should be_nil
    days = [] of Int32
    0.step(to: 700, by: 10) do |x|
      stage.ctx.mouse_move(x, 40)
      stage.draw 2
      hover.try { |found| days << found.day }
    end
    days.uniq.should eq([0, 1, 2])
  end

  it "selects a range of time" do
    start = Time.utc(2026, 1, 1)
    selected = nil.as(Range(Time, Time)?)
    stage = Stage.open(700, 200) do |ui|
      counts = [CUI::HistogramSeries.new("Errors", [3, 0, 5, 1], :danger)]
      selected = ui.time_histogram("events", start, 1.minute, counts, selected).selected
    end
    stage.draw
    stage.drag({200, 60}, {500, 60})
    range = selected.should_not be_nil
    range.begin.should be >= start
    range.end.should be <= start + 4.minutes
    stage.click(100, 60)
    selected.should be_nil
  end

  it "sums up coverage" do
    result = nil
    stage = Stage.open(700, 300) do |ui|
      result = ui.coverage("coverage", [CUI::CoverageFile.new("src/a.cr", 10, 5), CUI::CoverageFile.new("src/b.cr", 10, 10)])
    end
    stage.draw
    result.try(&.lines).should eq(75)
  end

  it "keeps the names of covered files" do
    final = {80, "failed in 12 of 340 steps, see the log for the details of each"}
    pixels = [[{70, "ok"}, {80, "ok"}, final], [final]].map do |states|
      hit, note = states.first
      stage = Stage.open(700, 260) do |ui|
        ui.list_item("Build", subtitle: note)
        # New strings on every frame.
        ui.coverage("coverage", {"layout" => hit, "render" => 40}.map { |name, lines| CUI::CoverageFile.new("src/#{name}.cr", 100, lines) })
        GC.collect
      end
      states.each do |state|
        hit, note = state
        stage.draw
      end
      stage.ctx.pixels
    end
    (pixels[0] == pixels[1]).should be_true
  end

  it "keeps the names of covered files when an option is invalid" do
    CUI::Context.new(700, 260).frame do |ui|
      ui.coverage("coverage", [CUI::CoverageFile.new("src/layout.cr", 100, 70)])
      expect_raises(ArgumentError) do
        ui.coverage("coverage", [CUI::CoverageFile.new("src/render.cr", 100, 70)], low: -1)
      end
      CUI::FrameState[ui.to_unsafe].@texts.values.should eq([["src/layout.cr"]])
    end
  end

  it "blames lines" do
    commits = [CUI::BlameCommit.new("abcdef1234", "Ada", "Start", Time.utc(2025, 1, 1))]
    blame = CUI::Blame.new(["# a", "puts 1"], [0, 0], commits, language: "crystal")
    clicked = nil
    stage = Stage.open(700, 300) do |ui|
      result = ui.blame("blame", blame, now: Time.utc(2026, 1, 1))
      clicked ||= result.clicked
    end
    stage.draw
    stage.click(60, 14)
    clicked.should eq(0)
    # A frame may outlive a blame made for it alone.
    stage.ctx.frame do |ui|
      ui.blame("once", CUI::Blame.new(["x" * 10], [0], commits))
      GC.collect
    end
    expect_raises(ArgumentError) { CUI::Blame.new(["a"], [1], commits) }
  end

  it "switches flags" do
    flags = [CUI::FeatureFlag.new("search", [CUI::FlagState.new(true), CUI::FlagState.new], "New search")]
    changed = nil
    stage = Stage.open(700, 300) do |ui|
      result = ui.feature_flags("flags", flags, %w[Staging Production])
      flags = result.flags
      changed ||= result.changed
    end
    stage.draw
    8.times do
      stage.press(:tab)
      stage.press(:space) unless changed
    end
    changed.should_not be_nil
    flags[0].states.map(&.on).should_not eq([true, false])
    expect_raises(ArgumentError) { stage.ctx.frame(&.feature_flags("bad", flags, %w[One])) }
  end

  it "explores an API" do
    selected = tried = nil.as(Int32?)
    stage = Stage.open(700, 500) do |ui|
      result = ui.api_explorer("api", [CUI::ApiEndpoint.new("GET", "/users/{id}", "A user", "Users",
        [CUI::ApiParam.new("id", "path", required: true)])], selected)
      selected = result.selected
      tried ||= result.try_it
    end
    stage.draw
    (50..150).step(10) { |y| stage.click(200, y) unless selected }
    selected.should eq(0)
    stage.draw
    (110..400).step(8) { |y| {40, 110}.each { |x| stage.click(x, y) unless tried } }
    tried.should eq(0)
  end

  it "refuses a rollout to nobody" do
    flags = [CUI::FeatureFlag.new("beta", [CUI::FlagState.new(true, 0)])]
    expect_raises(ArgumentError) { CUI::Context.new.frame(&.feature_flags("flags", flags, %w[Production])) }
  end

  it "takes numbers of any type" do
    CUI::UptimeService.new("API", [1.0, 0.5]).days.should eq([1.0, 0.5])
    CUI::UptimeService.new("API", [1, nil]).days.should eq([1.0, nil])
    CUI::HistogramSeries.new("Errors", [1.5, 2]).counts.should eq([1.5_f32, 2_f32])
  end
end
