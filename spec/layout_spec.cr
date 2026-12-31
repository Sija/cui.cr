require "./spec_helper"

describe CUI::Frame do
  it "resolves padding from the most specific side" do
    rect = CUI::Rect.new
    Stage.open do |ui|
      ui.column(pad: 10, pad_x: 20, pad_top: 0, width: CUI.grow, height: 100) do
        ui.box(id: "child", width: CUI.grow, height: CUI.grow) { }
        rect = ui.rect("child")
      end
    end
    {rect.x, rect.y, rect.w, rect.h}.should eq({20, 0, 760, 90})
  end

  it "takes :grow as a size" do
    sizes = [] of CUI::Rect
    Stage.open(300, 200) do |ui|
      sizes.clear
      ui.row(id: "named", width: :grow, height: 40) { }
      ui.row(id: "called", width: CUI.grow, height: 40) { }
      ui.row(id: "fixed", width: 50, height: 40) { }
      ui.column(id: "rest", width: CUI.percent(50), height: :grow) { }
      ui.canvas("drawing", :grow, 10) { }
      ui.skeleton(:grow)
      ui.text("Text", width: :grow)
      %w[named called fixed rest].each { |id| sizes << ui.rect(id) }
    end
    named, called, fixed, rest = sizes
    named.w.should eq(300)
    called.w.should eq(300)
    fixed.w.should eq(50)
    rest.w.should eq(150)
    rest.h.should be > 0
  end

  it "takes :grow as the width of a column" do
    CUI::Column.new("Name", width: :grow).should eq(CUI::Column.new("Name"))
    CUI::Column.new("Size", width: 80).width.should eq(CUI.px(80))
  end

  it "fits as many grid columns as the minimum width allows" do
    tops = [] of Float32
    stage = Stage.open(400, 300) do |ui|
      tops.clear
      ui.grid(columns: 4, min_column_width: 180, gap: 10, width: CUI.grow) do
        4.times do |index|
          ui.box(id: "cell#{index}", height: 20) { }
          tops << ui.rect("cell#{index}").y
        end
      end
    end
    tops.should eq([0, 0, 30, 30])
    expect_raises(ArgumentError) { stage.ctx.frame(&.grid { }) }
  end

  it "stands the children of a row on one baseline" do
    small = large = block = row = CUI::Rect.new
    Stage.open do |ui|
      ui.row do
        ui.row(id: "row", align: :baseline) do
          ui.box(id: "small", pad_bottom: 60) { ui.text("Total", size: 12) }
          ui.box(id: "large") { ui.text("1,240", size: 40) }
          ui.box(id: "block", width: 10, height: 10) { }
        end
        row = ui.rect("row")
        small, large, block = ui.rect("small"), ui.rect("large"), ui.rect("block")
      end
    end
    large.y.should eq(row.y)
    small.y.should be > large.y + 10
    (small.y + small.h).should be_close(row.y + row.h, 0.01)
    # Without text, the bottom edge stands on the line.
    block_end = block.y + block.h
    block_end.should be > small.y
    block_end.should be < large.y + large.h
  end

  it "stacks children in the same place" do
    rects = [] of CUI::Rect
    Stage.open do |ui|
      rects.clear
      ui.stack(width: 100, height: 100, align: :center, justify: :center) do
        2.times do |index|
          ui.box(id: "layer#{index}", width: 20, height: 20) { }
          rects << ui.rect("layer#{index}")
        end
      end
    end
    rects[0].should eq(rects[1])
    rects[0].x.should eq(40)
  end

  it "paints containers and hides them at zero opacity" do
    CUI::Context.open(20, 20) do |ctx|
      paint = ->(opacity : Float64) do
        ctx.frame do |ui|
          ui.box(width: 20, height: 20, opacity: opacity, clip: true,
            background: CUI::Color.rgb(0xff0000)) { }
        end
        ctx.bitmap[10, 10]
      end
      paint.call(1.0).should eq(CUI::Color.rgb(0xff0000))
      hidden = paint.call(0.0)
      hidden.should eq(ctx.frame { |ui| ui.style[:background] })
    end
  end

  it "paints with the current color of a token" do
    violet = CUI::Color.rgb(0x7747ff)
    CUI::Context.open(20, 20) do |ctx|
      ctx.frame { |ui| ui.style[:accent] = violet }
      ctx.frame { |ui| ui.box(width: 20, height: 20, background: :accent) { } }
      ctx.bitmap[10, 10].should eq(violet)
    end
  end

  it "builds only the visible rows of a virtual list" do
    visible = [] of {String, Int32}
    last = CUI::Rect.new
    items = Array.new(1000, &.to_s)
    stage = Stage.open(300, 200) do |ui|
      visible.clear
      ui.virtual_list("rows", items, row_height: 20, height: 200) do |item, index|
        visible << {item, index}
        ui.box(id: "content") { }
        last = ui.rect("content")
      end
    end
    visible.first.should eq({"0", 0})
    visible.size.should be < 20
    last.y.should eq(visible.last[1] * 20 + 10)
    stage.ctx.mouse_move(100, 100)
    stage.ctx.scroll(-10)
    stage.draw
    visible.first[1].should be > 0
    ui_error = ->(count : Int32, height : Int32) do
      expect_raises(ArgumentError) do
        stage.ctx.frame(&.virtual_list("bad", count, row_height: height) { })
      end
    end
    ui_error.call(-1, 20)
    ui_error.call(1, 0)
  end

  it "handles an empty virtual list" do
    Stage.open(&.virtual_list("rows", 0, row_height: 20) { fail "no rows expected" })
  end

  it "scrolls to an offset and reveals a container" do
    top = 0_f32
    offset = nil.as(Int32?)
    reveal = nil.as(Int32?)
    stage = Stage.open(300, 100) do |ui|
      if y = offset
        ui.scroll_to("list", y)
        offset = nil
      end
      ui.scroll(id: "list", height: 100, fade_edges: true, fade_color: :surface) do
        20.times do |index|
          ui.scope(index) { ui.row(id: "row", height: 20) { } }
        end
        top = ui.scope(0) { ui.rect("row").y }
      end
      if index = reveal
        ui.scroll_reveal("list", ui.scope(index) { ui.id("row") })
        reveal = nil
      end
    end
    top.should eq(0)
    offset = 60
    stage.draw 120
    top.should be_close(-60, 0.5)
    reveal = 0
    stage.draw 120
    top.should be_close(0, 0.5)
  end

  it "resizes split panes by dragging the divider" do
    ratio = 0.5_f32
    stage = Stage.open(400, 200) do |ui|
      ratio = ui.split("main", ratio, min_first: 50, min_second: 50) do
        ui.text("First")
        ui.split_next
        ui.text("Second")
      end
    end
    ratio.should eq(0.5)
    stage.drag({200, 100}, {100, 100})
    ratio.should be_close(0.25, 0.01)
    expect_raises(ArgumentError) { stage.ctx.frame(&.split("bad", 2) { }) }
  end
end
