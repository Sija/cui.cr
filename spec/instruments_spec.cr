require "./spec_helper"

describe CUI::Frame do
  it "reads a dot chart" do
    result = nil
    labels = [] of Float64
    stage = Stage.open(600, 300) do |ui|
      result = ui.dot_chart("mg", [CUI::DotSeries.new([1, 5, 3], "Tea"), CUI::DotSeries.new([1, 1, 1], accent: true)],
        x_range: 6..30, units: :hours, unit: "mg", annotations: [CUI::Annotation.y(4, "Limit")],
        x_label: ->(x : Float64) { labels << x; "à#{x}" * 20 }, value_label: ->(value : Float64) { value.to_s })
      GC.collect
    end
    stage.draw
    labels.should_not be_empty
    result.try(&.index).should be_nil
    stage.ctx.mouse_move(280, 100)
    stage.draw
    result.try(&.index).should eq(1)
    result.try(&.value).should eq(6)
  end

  it "raises what a label raises" do
    ctx = CUI::Context.new(400, 300)
    expect_raises(Exception, "No label") do
      3.times do
        ctx.frame { |ui| ui.dot_chart("mg", [CUI::DotSeries.new([1, 2])], x_label: ->(_x : Float64) { raise "No label" }) }
      end
    end
  end

  it "moves events" do
    times, selected = [8.0, 12.0], nil.as(Int32?)
    stage = Stage.open(600, 200) do |ui|
      result = ui.event_track("cups", times, 6..30, selected, step: 0.25, units: :hours, label: ->(x : Float64) { x.to_s })
      times, selected = result.times, result.selected
      ui.readout("LEFT", "54", unit: "MG", detail: "tonight", accent: true)
      ui.dot_display("12:30", dim: false)
    end
    stage.draw
    stage.click(400, 12)
    times.size.should eq(3)
    selected.should eq(2)
    before = times[2]
    stage.press(:left)
    times[2].should eq(before - 0.25)
    stage.press(:delete)
    times.should eq([8.0, 12.0])
  end

  it "limits the labels of an axis" do
    CUI::Context.open do |ctx|
      series = [CUI::DotSeries.new([1, 2])]
      ctx.frame do |ui|
        ui.dot_chart("chart", series, x_range: 0..10_000, x_step: 1)
        ui.event_track("track", [0.5], 0..10_000, label_step: 1)
        expect_raises(ArgumentError) { ui.dot_chart("chart", series, x_range: 0..86_400, x_step: 1) }
        expect_raises(ArgumentError) { ui.dot_chart("chart", series, x_step: 1e-9) }
        expect_raises(ArgumentError) { ui.event_track("track", [0.5], 0..86_400, label_step: 1) }
      end
    end
  end
end
