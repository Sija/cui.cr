require "./spec_helper"

describe CUI::Frame do
  it "shows requests" do
    selected = nil.as(Int32?)
    stage = Stage.open(800, 300) do |ui|
      timing = CUI::NetTiming.new(waiting: 0.2.seconds, download: 0.1.seconds)
      selected = ui.waterfall("network", [CUI::NetRequest.new("/a.js", timing, kind: "script", bytes: 2048_i64)],
        selected, dom_loaded: 0.2.seconds, loaded: 0.4.seconds).selected
    end
    stage.draw
    (30..100).step(10) { |y| stage.click(60, y) unless selected }
    selected.should eq(0)
  end

  it "traces spans" do
    tracks = [CUI::TraceTrack.new("Main"), CUI::TraceTrack.new("Worker")]
    trace = CUI::Trace.new([
      CUI::TraceSpan.new("work", 0.5, 1.0, track: 1), CUI::TraceSpan.new("request", 0, 0.4),
      CUI::TraceSpan.new("parse", 0, 0.1, depth: 1),
    ])
    trace.spans.map(&.name).should eq(%w[request parse work])
    view = CUI::TraceView.new
    selected = nil.as(Int32?)
    area = nil
    stage = Stage.open(800, 400) do |ui|
      result = ui.trace_view("trace", tracks, trace, view, selected, epoch: Time.utc(2026, 1, 1),
        markers: [CUI::TraceMarker.new("Paint", 0.3, :info)], links: [CUI::TraceLink.new(0, 2)],
        colors: [CUI::Color.rgb(0x00ff00)])
      tracks, selected = result.tracks, result.selected
      area = ui.trace_span_rect(ui.last_id, trace, 2)
    end
    stage.draw
    span = area.should_not be_nil
    stage.click(span)
    selected.should eq(2)
    view.measured.should be_nil
    (20..120).step(6) { |y| stage.click(40, y) if tracks.none?(&.collapsed) }
    tracks.any?(&.collapsed).should be_true
    view.range = 0.0..0.2
    stage.draw
    view.range.should eq(0.0..0.2)
  end

  it "tests a pattern" do
    pattern, text = CUI::TextBuffer.new("(a)b"), CUI::TextBuffer.new("ab ab")
    result = nil
    stage = Stage.open(600, 500) { |ui| result = ui.regex_tester("regex", pattern, text) }
    stage.draw
    result.should eq(CUI::RegexTesterResult.new(true, 2, nil))
    pattern.value = "(a"
    stage.draw
    result.try(&.valid).should be_false
    result.try(&.error).should_not be_nil
  end

  it "runs tests" do
    result = nil
    all = false
    stage = Stage.open(600, 400) do |ui|
      result = ui.test_explorer("tests", [
        CUI::TestItem.new("Suite"), CUI::TestItem.new("works", 1, :passed, 0.1.seconds),
        CUI::TestItem.new("breaks", 1, :failed, 0.1.seconds, "Expected 1"),
      ])
      all ||= result.try(&.run_all) || false
    end
    stage.draw
    state = result.should_not be_nil
    {state.passed, state.failed, state.skipped, state.total}.should eq({1, 1, 0, 2})
    stage.press(:tab)
    stage.press(:enter)
    all.should be_true
  end

  it "shows a stack trace" do
    clicked = nil
    stage = Stage.open(600, 400) do |ui|
      index = ui.stack_trace("error", [
        CUI::StackFrame.new("divide", "math.cr", 2, 5, source: ["def divide(a, b)", "  a // b", "end"]),
        CUI::StackFrame.new(nil, "main.cr", 9), CUI::StackFrame.new("run", "lib.cr", external: true),
      ], title: "DivisionByZeroError", message: "Division by 0", language: "crystal")
      clicked ||= index
      GC.collect
    end
    stage.draw
    (60..300).step(10) { |y| stage.click(100, y) unless clicked }
    clicked.should_not be_nil
  end

  it "refuses spans outside of the lanes" do
    expect_raises(ArgumentError) { CUI::Trace.new([CUI::TraceSpan.new("bad", 0.0, 1.0, track: -1)]) }
    expect_raises(ArgumentError) { CUI::Trace.new([CUI::TraceSpan.new("bad", 0.0, 1.0, depth: -1)]) }
    expect_raises(ArgumentError) { CUI::Profile.new([CUI::Span.new("bad", 0.0, 1.0, depth: -1)]) }
  end
end
