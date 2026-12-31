require "./spec_helper"

describe CUI::Frame do
  it "draws charts from series, pairs and numbers" do
    series = [CUI::Series.new("Sales", [3, 5, 4]), CUI::Series.new("Costs", 1..3, color: :danger)]
    marks = [CUI::Annotation.x(1, "Launch", detail: "May", accent: true),
             CUI::Annotation.y(4, "Target", color: :success),
             CUI::Annotation.point(2, 4, color: CUI::Color.rgb(0xff0000))]
    CUI::Context.open(600, 900) do |ctx|
      shot = ->(plain : Bool) do
        90.times do
          ctx.frame do |ui|
            ui.line_chart("line", series, labels: %w[Jan Feb Mar], format: "$%.0fk", area: true, smooth: true,
              dither: true, min: 0, max: 10, x_range: 0..2, annotations: plain ? nil : marks)
            ui.bar_chart("bar", series, stacked: true, grid: false, legend: false, width: 300, height: 150)
            ui.donut_chart("donut", {"Chrome" => 64, "Safari" => 19}, format: "%.0f%%")
            ui.donut_chart("pairs", [{"a", 1.5}], legend: false)
            ui.sparkline([1, 3, 2], width: 80, color: :accent)
          end
        end
        ctx.pixels
      end
      shot.call(true).should_not eq(shot.call(false))
      ctx.frame do |ui|
        ui.line_chart("empty", [] of CUI::Series)
        ui.donut_chart("empty donut", {} of String => Int32)
        ui.sparkline([] of Float32)
        expect_raises(ArgumentError) { ui.bar_chart("bad", series, min: 5) }
        expect_raises(ArgumentError) { ui.bar_chart("bad", series, format: "%s") }
      end
    end
  end

  it "rejects limits too close for the steps between them" do
    series = [CUI::Series.new("Bytes", [16_777_216, 16_777_218])]
    CUI::Context.open(300, 200) do |ctx|
      ctx.frame do |ui|
        expect_raises(ArgumentError) { ui.bar_chart("bar", series, min: 16_777_216, max: 16_777_218) }
        expect_raises(ArgumentError) { ui.line_chart("line", series, min: 16_777_216, max: 16_777_218) }
        expect_raises(ArgumentError) { ui.line_chart("equal", series, min: 1e9, max: 1e9 + 1) }
        expect_raises(ArgumentError) { ui.line_chart("infinite", series, max: Float64::INFINITY) }
        ui.line_chart("close", series, min: 16_777_216, max: 16_777_240)
      end
    end
  end
end
