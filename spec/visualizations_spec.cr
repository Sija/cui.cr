require "./spec_helper"

describe CUI::Frame do
  it "draws every chart" do
    shares = {"Rent" => 1200, "Food" => 400}
    stage = Stage.open(800, 4000) do |ui|
      ui.heatmap("heat", [[1, 2], [3, 4]], row_labels: %w[a b], column_labels: %w[c d], format: "%.0f")
      ui.calendar_heatmap("days", Time.utc(2026, 1, 1), (0...60), unit: "commits")
      ui.treemap("tree", shares, colors: [CUI::Color.rgb(0x112233), nil])
      ui.radar_chart("radar", [CUI::Series.new("A", [1, 2, 3])], %w[x y z])
      ui.funnel("funnel", shares)
      ui.waffle("waffle", shares, columns: 5)
      ui.split_bar("split", shares, format: "$%.0f")
      ui.activity_rings("rings", {"Move" => 0.7}, center: "70%", caption: "today", legend: true)
      ui.radial_gauge("cpu", 72, unit: "%", label: "CPU", target: 80,
        bands: [CUI::GaugeBand.new(60, :success), CUI::GaugeBand.new(100, :danger, "High")])
      ui.scatter_chart("scatter", [CUI::ScatterSeries.new("Cats", [{3.5, 24}, {4.1, 26}], sizes: [1, 2])], x_label: "kg")
      # The lists above are only reachable through the memory of the frame.
      GC.collect
    end
    stage.draw
    stage.ctx.bitmap.should_not be_nil
  end

  it "returns the clicked cell" do
    clicked = nil
    rect = CUI::Rect.new
    stage = Stage.open(400, 400) do |ui|
      if cell = ui.heatmap("heat", [[1, 2], [3, 4]], cell: 40)
        clicked = cell
      end
      rect = ui.last_rect
    end
    stage.draw
    20.step(to: 380, by: 20) do |x|
      20.step(to: 180, by: 20) { |y| stage.click(x, y) unless clicked == {1, 1} }
    end
    clicked.should eq({1, 1})
  end

  it "selects a tile" do
    selected = nil
    stage = Stage.open(400, 300) do |ui|
      selected = ui.treemap("tree", {"A" => 3, "B" => 1}, selected, width: 400, height: 300)
    end
    stage.draw
    stage.click(50, 150)
    selected.should eq(0)
    stage.click(50, 150)
    selected.should be_nil
  end

  it "tells nodes from links" do
    clicks = [] of CUI::SankeyClick
    stage = Stage.open(400, 300) do |ui|
      links = [CUI::SankeyLink.new(0, 1, 3), CUI::SankeyLink.new(0, 2, 1.5)]
      click = ui.sankey("flow", %w[In Rent Food], links, width: 400, height: 300, colors: [nil, nil, CUI::Token::Danger])
      clicks << click if click
    end
    stage.draw
    0.step(to: 400, by: 4) { |x| stage.click(x, 100) }
    clicks.compact_map(&.node).should contain(0)
    clicks.compact_map(&.link).should contain(0)
  end

  it "ranks bars" do
    clicked = nil
    stage = Stage.open(400, 300) do |ui|
      index = ui.bar_list("bars", {"Low" => 1, "High" => 9}, width: 400)
      clicked = index if index
    end
    stage.draw
    stage.click(200, 12)
    clicked.should eq(1)
  end

  it "reads the candle under the pointer" do
    hovered = nil
    candles = Array.new(20) { |i| CUI::Candle.new(10 + i, 14 + i, 8 + i, 12 + i, volume: 5) }
    average = CUI::Series.new("Average", candles.map(&.close))
    stage = Stage.open(400, 300) do |ui|
      hovered = ui.candlestick("price", candles, overlays: [average], width: 400, height: 300,
        labels: Array.new(20, &.to_s))
    end
    stage.draw
    hovered.should be_nil
    stage.ctx.mouse_move(150, 100)
    stage.draw
    hovered.should_not be_nil
  end

  it "rejects lists that do not match" do
    ctx = CUI::Context.new(200, 200)
    ctx.frame do |ui|
      expect_raises(ArgumentError) { ui.heatmap("a", [[1, 2], [3]]) }
      expect_raises(ArgumentError) { ui.treemap("b", {"A" => 1}, colors: [] of CUI::Color?) }
      expect_raises(ArgumentError) { ui.radar_chart("c", [CUI::Series.new("A", [1])], %w[x y z]) }
      expect_raises(ArgumentError) { ui.sankey("d", %w[A], [CUI::SankeyLink.new(0, 1, 1)]) }
    end
    expect_raises(ArgumentError) { CUI::ScatterSeries.new("A", [{1, 2}], sizes: [1, 2]) }
  end
end
