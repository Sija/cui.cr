require "./spec_helper"

describe CUI::Context do
  it "renders owned RGBA snapshots with the software backend" do
    CUI::Context.open(160, 80) do |ctx|
      expect_raises(CUI::Error) { ctx.pixels }
      ctx.frame(&.viewport.x.should(eq(160)))
      blank = ctx.pixels
      blank.size.should eq(160 * 80 * 4)
      ctx.frame { |ui| LibCUI.text_ex(ui, "hello", nil) }
      ctx.pixels.should_not eq(blank)
    end
  end

  it "rejects nested frames, early close and stale handles even after exceptions" do
    ctx = CUI::Context.new
    old = nil.as(CUI::Frame?)
    expect_raises(Exception, "unwind") do
      ctx.frame do |ui|
        old = ui
        expect_raises(CUI::Error) { ctx.frame { } }
        expect_raises(CUI::Error) { ctx.close }
        expect_raises(CUI::Error) { ctx.pixels }
        raise "unwind"
      end
    end
    stale = old || fail "No frame captured"
    ctx.frame { expect_raises(CUI::Error) { stale.viewport } }
    ctx.close
    ctx.close
    ctx.closed?.should be_true
    expect_raises(CUI::Error) { ctx.frame { } }
    expect_raises(CUI::Error) { ctx.text_input("x") }
  end

  it "dispatches input and persists the theme between frames" do
    CUI::Context.open do |ctx|
      ctx.mouse_move(10, 15)
      ctx.mouse_button(true)
      ctx.key(:a, true)
      ctx.text_input("ø")
      ctx.frame do |ui|
        LibCUI.mouse_pos(ui).x.should eq(10)
        LibCUI.mouse_down(ui, LibCUI::MouseButton::Left).should be_true
        LibCUI.key_down(ui, LibCUI::Key::A).should be_true
        ui.theme = :dark
        ui.accent = :violet
        expect_raises(ArgumentError) { ui.accent = :count }
      end
      ctx.frame do |ui|
        ui.theme.dark?.should be_true
        ui.accent.violet?.should be_true
      end
    end
  end

  it "zooms what is under the pointer with a pinch" do
    CUI::Context.open(400, 300) do |ctx|
      view = LibCUI::NodeView.new(zoom: 1)
      opts = LibCUI::BoardOpts.new
      draw = -> do
        ctx.frame do |ui|
          LibCUI.board_end(ui) if LibCUI.board_begin_ex(ui, "board", pointerof(view), pointerof(opts))
        end
      end
      ctx.mouse_move(100, 80)
      2.times { draw.call }
      ctx.pinch(1.5)
      draw.call
      view.zoom.should be_close(1.5, 1e-4)
      ((100 - view.x) / view.zoom).should be_close(100, 0.01)
      draw.call
      view.zoom.should be_close(1.5, 1e-4)
      {0, -1, Float64::NAN, Float64::INFINITY}.each do |scale|
        expect_raises(ArgumentError) { ctx.pinch(scale) }
      end
    end
  end

  it "opens a swipe row with fingers on a trackpad, and leaves it when they lift" do
    CUI::Context.open(400, 100) do |ctx|
      actions = [LibCUI::SwipeAction.new(label: "Archive"), LibCUI::SwipeAction.new(label: "Delete")]
      chosen = -1
      draw = -> do
        ctx.frame do |ui|
          LibCUI.swipe_item_begin(ui, "row", nil, 0, actions, actions.size)
          ui.text("Swipe me", width: CUI.grow)
          action = LibCUI.swipe_item_end(ui)
          chosen = action if action >= 0
        end
      end
      ctx.mouse_move(200, 15)
      2.times { draw.call }
      ctx.scroll_phase = :fingers
      5.times { ctx.scroll(0, x: -0.5); draw.call }
      60.times { draw.call } # resting fingers hold it
      ctx.scroll_phase = :momentum
      30.times { ctx.scroll(0, x: -2); draw.call }
      chosen.should eq(-1)
      # Delete is at the edge, Archive beside it.
      ctx.mouse_move(300, 15)
      draw.call
      {true, false}.each { |down| ctx.mouse_button(down); draw.call }
      chosen.should eq(100)
    end
  end

  it "takes a flick that is over within a frame, and one action from one swipe" do
    CUI::Context.open(400, 100) do |ctx|
      actions = [LibCUI::SwipeAction.new(label: "Archive"), LibCUI::SwipeAction.new(label: "Delete")]
      chosen = [] of Int32
      draw = -> do
        ctx.frame do |ui|
          LibCUI.swipe_item_begin(ui, "row", nil, 0, actions, actions.size)
          ui.text("Swipe me", width: CUI.grow)
          action = LibCUI.swipe_item_end(ui)
          chosen << action if action >= 0
        end
      end
      click = -> { {true, false}.each { |down| ctx.mouse_button(down); draw.call } }
      ctx.mouse_move(390, 15)
      2.times { draw.call }
      ctx.scroll_phase = :fingers
      ctx.scroll(0, x: -2)
      ctx.scroll_phase = :momentum
      60.times { ctx.scroll(0, x: -0.1); draw.call }
      click.call
      chosen.should eq([101]) # it is open, with Delete at the edge

      # The fingers go on after a click on an action: that chooses no other one.
      60.times { draw.call }
      ctx.scroll_phase = :fingers
      5.times { ctx.scroll(0, x: -0.5); draw.call }
      click.call
      chosen.size.should eq(2)
      20.times { ctx.scroll(0, x: -0.5); draw.call }
      ctx.scroll_phase = :momentum
      30.times { draw.call }
      chosen.size.should eq(2)
    end
  end

  it "runs the action of a long swipe unless the system takes the swipe away" do
    CUI::Context.open(400, 100) do |ctx|
      actions = [LibCUI::SwipeAction.new(label: "Archive")]
      chosen = [] of Int32
      draw = -> do
        ctx.frame do |ui|
          LibCUI.swipe_item_begin(ui, "row", nil, 0, actions, actions.size)
          ui.text("Swipe me", width: CUI.grow)
          action = LibCUI.swipe_item_end(ui)
          chosen << action if action >= 0
        end
      end
      ctx.mouse_move(200, 15)
      2.times { draw.call }
      { {:cancelled, 0}, {:momentum, 1} }.each do |(phase, count)|
        ctx.scroll_phase = :fingers
        20.times { ctx.scroll(0, x: -0.4); draw.call }
        5.times { draw.call } # resting, so that it is no flick
        ctx.scroll_phase = phase == :cancelled ? CUI::ScrollPhase::Cancelled : CUI::ScrollPhase::Momentum
        60.times { draw.call }
        chosen.size.should eq(count)
        ctx.mouse_move(200, 90)
        {true, false}.each { |down| ctx.mouse_button(down); draw.call } # closes it
        60.times { draw.call }
        ctx.mouse_move(200, 15)
        draw.call
      end
    end
  end

  it "gives a swipe to the row alone, over a board and over a ruler slider" do
    actions = [LibCUI::SwipeAction.new(label: "Archive")]
    row = ->(ui : CUI::Frame) do
      LibCUI.swipe_item_begin(ui, "row", nil, 0, actions, actions.size)
      ui.text("Swipe me", width: CUI.grow)
      LibCUI.swipe_item_end(ui)
    end
    CUI::Context.open(400, 200) do |ctx|
      view = LibCUI::NodeView.new(zoom: 1)
      options = LibCUI::BoardOpts.new(height: CUI.px(200))
      place = LibCUI::Rect.new(x: 20, y: 20, w: 300, h: 60)
      draw = -> do
        ctx.frame do |ui|
          if LibCUI.board_begin_ex(ui, "board", pointerof(view), pointerof(options))
            if LibCUI.board_item_begin_ex(ui, 1, pointerof(place), nil)
              row.call(ui)
              LibCUI.board_item_end(ui)
            end
            LibCUI.board_end(ui)
          end
        end
      end
      ctx.mouse_move(200, 40)
      3.times { draw.call }
      ctx.scroll_phase = :fingers
      # The first step is too short to tell where it goes.
      {-0.05, -0.1, -0.2}.each { |x| ctx.scroll(0, x); draw.call }
      view.x.should eq(0)
    end
    CUI::Context.open(400, 200) do |ctx|
      value = 50_f32
      options = LibCUI::RulerOpts.new
      draw = -> do
        ctx.frame do |ui|
          LibCUI.ruler_slider_ex(ui, "Ruler", pointerof(value), 0, 100, pointerof(options))
          row.call(ui)
        end
      end
      ctx.mouse_move(200, 130)
      2.times { draw.call }
      ctx.scroll_phase = :fingers
      ctx.scroll(0, -0.5)
      draw.call
      ctx.mouse_move(200, 90)
      draw.call
      2.times { ctx.scroll(0, -0.5); draw.call }
      value.should eq(50)
      ctx.scroll_phase = :wheel # the pointer is on the ruler
      ctx.scroll(0, -1)
      draw.call
      value.should eq(51)
    end
  end

  it "runs the action of a long swipe unless the drag ends outside the window" do
    actions = [LibCUI::SwipeAction.new(label: "Archive"), LibCUI::SwipeAction.new(label: "Delete")]
    drag = ->(finish : CUI::Context ->) do
      chosen = [] of Int32
      CUI::Context.open(400, 100) do |ctx|
        draw = -> do
          ctx.frame do |ui|
            LibCUI.swipe_item_begin(ui, "row", nil, 0, actions, actions.size)
            ui.text("Swipe me", width: CUI.grow)
            action = LibCUI.swipe_item_end(ui)
            chosen << action if action >= 0
          end
        end
        ctx.mouse_move(380, 15)
        2.times { draw.call }
        ctx.mouse_button(true)
        draw.call
        {300, 200, 100, 20}.each { |x| ctx.mouse_move(x, 15); draw.call }
        finish.call(ctx)
        draw.call
        ctx.mouse_button(false)
        60.times { draw.call }
        # What did not run stays open, with Delete at the edge.
        ctx.mouse_move(390, 15)
        draw.call
        {true, false}.each { |down| ctx.mouse_button(down); draw.call }
      end
      chosen
    end
    drag.call(->(_ctx : CUI::Context) { }).should eq([100])
    drag.call(->(ctx : CUI::Context) { ctx.mouse_leave }).should eq([101])
    drag.call(->(ctx : CUI::Context) { ctx.mouse_move(-5, 15) }).should eq([101])
    drag.call(->(ctx : CUI::Context) { ctx.mouse_move(20, 100) }).should eq([101])
    # Back inside, it counts again.
    drag.call(->(ctx : CUI::Context) { ctx.mouse_leave; ctx.mouse_move(20, 15) }).should eq([100])
  end

  it "runs no action of a swipe row for a click that ends outside the window" do
    actions = [LibCUI::SwipeAction.new(label: "Archive")]
    {true, false}.each do |outside|
      chosen = [] of Int32
      CUI::Context.open(400, 100) do |ctx|
        draw = -> do
          ctx.frame do |ui|
            LibCUI.swipe_item_begin(ui, "row", nil, 0, actions, actions.size)
            ui.text("Swipe me", width: CUI.grow)
            action = LibCUI.swipe_item_end(ui)
            chosen << action if action >= 0
          end
        end
        ctx.mouse_move(390, 15)
        2.times { draw.call }
        ctx.scroll_phase = :fingers
        ctx.scroll(0, x: -1.5)
        ctx.scroll_phase = :momentum
        60.times { draw.call }
        ctx.mouse_button(true)
        draw.call
        # The pointer is back over the action before the next frame.
        ctx.mouse_move(390, -5) if outside
        ctx.mouse_button(false)
        ctx.mouse_move(390, 15)
        3.times { draw.call }
        chosen.should eq(outside ? [] of Int32 : [100])
        3.times { draw.call }
        {true, false}.each { |down| ctx.mouse_button(down); draw.call } if outside
      end
      chosen.should eq([100]) # it stayed open
    end
  end

  it "keeps the first points of a scroll from a swipe row when the fingers touch again" do
    actions = [LibCUI::SwipeAction.new(label: "Archive")]
    CUI::Context.open(400, 100) do |ctx|
      top = 0_f32
      draw = -> do
        ctx.frame do |ui|
          ui.scroll(id: "page", height: CUI.px(100)) do
            LibCUI.swipe_item_begin(ui, "row", nil, 0, actions, actions.size)
            ui.text("Swipe me", width: CUI.grow)
            LibCUI.swipe_item_end(ui)
            top = LibCUI.get_rect(ui, LibCUI.make_id(ui, "row")).y
            ui.gap(500)
          end
        end
      end
      ctx.mouse_move(200, 15)
      3.times { draw.call }
      ctx.scroll_phase = :fingers
      ctx.scroll(-0.07)
      draw.call
      top.should eq(0)
      ctx.scroll_phase = :momentum
      ctx.scroll_phase = :fingers
      draw.call
      ctx.scroll_phase = :momentum
      90.times { draw.call }
      top.should be_close(-0.07 * 44, 0.5)
    end
  end

  it "leaves a swipe that a ruler slider got first out of a swipe row" do
    actions = [LibCUI::SwipeAction.new(label: "Archive")]
    CUI::Context.open(400, 200) do |ctx|
      value = 50_f32
      options = LibCUI::RulerOpts.new
      chosen = [] of Int32
      draw = -> do
        ctx.frame do |ui|
          LibCUI.ruler_slider_ex(ui, "Ruler", pointerof(value), 0, 100, pointerof(options))
          LibCUI.swipe_item_begin(ui, "row", nil, 0, actions, actions.size)
          ui.text("Swipe me", width: CUI.grow)
          action = LibCUI.swipe_item_end(ui)
          chosen << action if action >= 0
        end
      end
      swipe = -> { 20.times { ctx.scroll(0, -0.5); draw.call } }
      ctx.mouse_move(200, 90)
      2.times { draw.call }
      ctx.scroll_phase = :fingers
      ctx.scroll(0, -0.05)
      draw.call
      value.should_not eq(50)
      ctx.mouse_move(390, 130)
      swipe.call
      ctx.scroll_phase = :momentum
      draw.call
      chosen.should be_empty
      # The next touch is for the row.
      ctx.scroll_phase = :fingers
      swipe.call
      ctx.scroll_phase = :momentum
      draw.call
      chosen.should eq([100])
    end
  end

  it "shows a theme that is set elsewhere in the theme switcher, unless it is on system" do
    CUI::Context.open do |ctx|
      choice = -1
      draw = ->(theme : CUI::ThemeMode) do
        ctx.frame do |ui|
          ui.theme = theme
          LibCUI.theme_switcher(ui, pointerof(choice), true).should be_false
        end
        choice
      end
      draw.call(CUI::ThemeMode::Dark).should eq(1)
      draw.call(CUI::ThemeMode::Light).should eq(0)
      choice = 2
      draw.call(CUI::ThemeMode::Dark).should eq(2)
    end
  end

  it "turns the slides of a carousel only with a sideways scroll" do
    CUI::Context.open(400, 200) do |ctx|
      slide = 1
      options = LibCUI::CarouselOpts.new(height: 100)
      draw = -> do
        ctx.frame do |ui|
          LibCUI.carousel_begin(ui, "carousel", 3, pointerof(slide), pointerof(options))
          3.times { LibCUI.carousel_slide_begin(ui); LibCUI.carousel_slide_end(ui) }
          LibCUI.carousel_end(ui)
        end
      end
      ctx.mouse_move(200, 50)
      2.times { draw.call }
      {CUI::ScrollPhase::Wheel, CUI::ScrollPhase::Fingers}.each do |phase|
        ctx.scroll_phase = phase
        3.times { ctx.scroll(-0.3, 0.02); draw.call }
        slide.should eq(1)
      end
      # Fingers that began to scroll down turn nothing, however they go on or came down.
      ctx.scroll(-0.1, 0.3)
      draw.call
      slide.should eq(1)
      ctx.scroll_phase = :wheel
      ctx.scroll_phase = :fingers
      { {0, 0.03}, {-0.3, 0.02}, {-0.3, 0.02} }.each { |(y, x)| ctx.scroll(y, x); draw.call }
      slide.should eq(1)

      ctx.scroll_phase = :wheel
      ctx.scroll(0, 1)
      draw.call
      slide.should_not eq(1)
    end
  end

  it "keeps the arrows of a carousel while the pointer is on one" do
    CUI::Context.open(400, 200) do |ctx|
      slide = 1
      options = LibCUI::CarouselOpts.new(height: 100, auto_advance: 0.5)
      # The darkest pixel of the arrow on the left, after a second with the pointer at a place.
      arrow = ->(x : Int32, y : Int32) do
        ctx.mouse_move(x, y)
        60.times do
          ctx.frame do |ui|
            LibCUI.carousel_begin(ui, "carousel", 3, pointerof(slide), pointerof(options))
            3.times { LibCUI.carousel_slide_begin(ui); LibCUI.carousel_slide_end(ui) }
            LibCUI.carousel_end(ui)
          end
        end
        pixels = ctx.pixels
        (40..60).min_of { |row| (20..40).min_of { |column| pixels[(row * 400 + column) * 4] } }
      end
      over_slides = arrow.call(200, 50)
      arrow.call(30, 50).should be_close(over_slides, 20)
      slide.should eq(1) # it does not go on by itself either
      arrow.call(200, 190).should be > over_slides + 60
      slide.should_not eq(1)
    end
  end

  it "keeps the divider of an image comparison inside the rounded corners" do
    CUI::Context.open(200, 100) do |ctx|
      options = LibCUI::CompareOpts.new(height: 100)
      corners = [{0, 0}, {199, 0}, {0, 99}, {199, 99}]
      # The divider is white. It takes some frames to get dark.
      60.times { ctx.frame(&.theme=(:dark)) }
      # The corners of the picture and the middle of its upper edge, with the divider at a place.
      render = ->(divider : Float32) do
        2.times do
          ctx.frame do |ui|
            LibCUI.image_compare_ex(ui, "compare", 0, 0, pointerof(divider), pointerof(options))
          end
        end
        pixels = ctx.pixels
        at = ->(x : Int32, y : Int32) { pixels[(y * 200 + x) * 4, 3].to_a }
        {corners.map { |(x, y)| at.call(x, y) }, at.call(100, 0), {at.call(0, 25), at.call(199, 25)}}
      end
      free, line, edges = render.call(0.5_f32)
      {0_f32, 0.004_f32, 0.996_f32, 1_f32}.each do |divider|
        found, _, sides = render.call(divider)
        found.should eq(free)
        # It is still there, along the straight part of the edge.
        sides.should_not eq(edges)
      end
      line.should_not eq(render.call(0_f32)[1])
    end
  end

  it "draws the divider of an image comparison however many boxes clip it" do
    CUI::Context.open(200, 100) do |ctx|
      options = LibCUI::CompareOpts.new(height: 100)
      # The upper end of the divider beside a rounded corner, in that many boxes.
      divider_in = ->(boxes : Int32) do
        divider = 0.04_f32
        2.times do
          ctx.frame do |ui|
            box = LibCUI::Box.new(clip: true, width: CUI.grow)
            boxes.times { LibCUI.box_begin(ui, pointerof(box)) }
            LibCUI.image_compare_ex(ui, "compare", 0, 0, pointerof(divider), pointerof(options))
            boxes.times { LibCUI.box_end(ui) }
          end
        end
        ctx.pixels[(25 * 200 + 8) * 4, 3].to_a
      end
      60.times { ctx.frame(&.theme=(:dark)) }
      divider_in.call(70).should eq(divider_in.call(0))
    end
  end

  it "turns one slide of a carousel with one swipe, the way the fingers go" do
    CUI::Context.open(400, 200) do |ctx|
      slide = 2
      options = LibCUI::CarouselOpts.new(height: 100)
      draw = -> do
        ctx.frame do |ui|
          LibCUI.carousel_begin(ui, "carousel", 5, pointerof(slide), pointerof(options))
          5.times { LibCUI.carousel_slide_begin(ui); LibCUI.carousel_slide_end(ui) }
          LibCUI.carousel_end(ui)
        end
      end
      swipe = ->(x : Float64) { 8.times { ctx.scroll(0, x); draw.call } }
      ctx.mouse_move(200, 50)
      2.times { draw.call }

      # A wheel, or a trackpad that does not tell its phases: a swipe ends with a pause.
      swipe.call(-0.5)
      slide.should eq(3)
      15.times { draw.call }
      swipe.call(0.5)
      slide.should eq(2)

      # Fingers: a swipe ends when they lift, not when they rest.
      ctx.scroll_phase = :fingers
      swipe.call(-0.5)
      15.times { draw.call }
      swipe.call(-0.5)
      slide.should eq(3)
      ctx.scroll_phase = :momentum
      swipe.call(-0.5)
      slide.should eq(3)
      ctx.scroll_phase = :fingers
      swipe.call(-0.5)
      slide.should eq(4)

      # Also when they lift before a frame saw them.
      ctx.scroll_phase = :wheel
      ctx.scroll_phase = :fingers
      ctx.scroll(0, 1)
      ctx.scroll_phase = :momentum
      draw.call
      slide.should eq(3)
    end
  end

  it "moves a ruler slider only along the axis of the scroll" do
    CUI::Context.open(400, 200) do |ctx|
      value = 100_f32
      options = LibCUI::RulerOpts.new
      draw = -> { ctx.frame { |ui| LibCUI.ruler_slider_ex(ui, "Ruler", pointerof(value), 0, 100, pointerof(options)) } }
      ctx.mouse_move(200, 90)
      2.times { draw.call }
      ctx.scroll(1)
      draw.call
      value.should eq(99) # the pointer is on the ruler
      ctx.scroll(-1)
      draw.call
      {CUI::ScrollPhase::Wheel, CUI::ScrollPhase::Fingers}.each do |phase|
        ctx.scroll_phase = phase
        4.times do
          ctx.scroll(-0.3, 0.02)
          draw.call
          value.should eq(100)
        end
      end
      ctx.scroll_phase = :wheel
      ctx.scroll(0, 1)
      draw.call
      value.should eq(99)

      # And a sideways one by its sideways part, whichever way it drifts.
      {CUI::ScrollPhase::Wheel, CUI::ScrollPhase::Fingers}.each do |phase|
        ctx.scroll_phase = phase
        value = 50_f32
        {0.03, -0.03, 0.03}.each { |y| ctx.scroll(y, -0.3); draw.call }
        value.should eq(53)
      end
    end
  end

  it "turns a knob along the axis of the scroll" do
    CUI::Context.open(100, 100) do |ctx|
      value = 50_f32
      options = LibCUI::KnobOpts.new(size: 60, step: 1)
      draw = -> { ctx.frame { |ui| LibCUI.knob_ex(ui, "knob", pointerof(value), 0, 100, pointerof(options)) } }
      ctx.mouse_move(50, 30)
      2.times { draw.call }
      # Clicks give it the focus, which the wheel may need.
      {true, false}.each { |down| ctx.mouse_button(down); draw.call }
      scrolled = ->(x : Float64 | Int32, y : Float64 | Int32) do
        value = 50_f32
        4.times { ctx.scroll(y, x); draw.call }
        value
      end
      scrolled.call(0, 1).should be_close(54, 0.01)
      scrolled.call(-1, 0).should be_close(54, 0.01)
      # The drift along the other axis does not count.
      scrolled.call(-1, -0.1).should be_close(54, 0.01)
      scrolled.call(0.1, 1).should be_close(54, 0.01)
    end
  end

  it "leaves a sideways swipe over a wide box on a slide to the box" do
    CUI::Context.open(400, 200) do |ctx|
      slide = 1
      options = LibCUI::CarouselOpts.new(height: 100)
      draw = -> do
        ctx.frame do |ui|
          LibCUI.carousel_begin(ui, "carousel", 3, pointerof(slide), pointerof(options))
          3.times do |index|
            LibCUI.carousel_slide_begin(ui)
            ui.scroll(id: "wide-#{index}", horizontal: true, width: 400, height: 90) do
              ui.box(width: 2000, height: 50) { }
            end
            LibCUI.carousel_slide_end(ui)
          end
          LibCUI.carousel_end(ui)
        end
      end
      ctx.mouse_move(200, 40)
      3.times { draw.call }
      ctx.scroll_phase = :fingers
      # The second step leans down, but both together go sideways.
      { {0, -0.07}, {-0.05, -0.02}, {0, -0.3}, {0, -0.3} }.each { |(y, x)| ctx.scroll(y, x); draw.call }
      slide.should eq(1)
    end
  end

  it "disables the zoom buttons of an image viewer at the limits" do
    CUI::Context.open(300, 100) do |ctx|
      view = LibCUI::ImageView.new
      options = LibCUI::ImageViewerOpts.new(height: CUI.px(100), max_zoom: 4)
      # The darkest pixels of the minus and the plus at a zoom. A disabled button is paler.
      shades = ->(zoom : Int32) do
        view.zoom = zoom.to_f32
        30.times do
          ctx.frame { |ui| LibCUI.image_viewer_ex(ui, "viewer", LibCUI::Texture.new(0), 1000, 500, pointerof(view), pointerof(options)) }
        end
        pixels = ctx.pixels
        {135, 241}.map do |center|
          (71..77).min_of { |row| (center - 3..center + 3).min_of { |column| pixels[(row * 300 + column) * 4] } }
        end
      end
      fitted, between, largest = shades.call(0), shades.call(1), shades.call(4)
      fitted[0].should be > between[0]
      largest[0].should eq(between[0])
      fitted[1].should eq(between[1])
      largest[1].should be > between[1]
    end
  end

  it "keeps the keyboard on an image viewer when its zoom button turns off" do
    CUI::Context.open(300, 100) do |ctx|
      view = LibCUI::ImageView.new(zoom: 0.9)
      options = LibCUI::ImageViewerOpts.new(height: CUI.px(100), max_zoom: 1)
      draw = -> do
        ctx.frame { |ui| LibCUI.image_viewer_ex(ui, "viewer", LibCUI::Texture.new(0), 1000, 500, pointerof(view), pointerof(options)) }
      end
      press = ->(key : CUI::Key) do
        {true, false}.each { |down| ctx.key(key, down) }
        2.times { draw.call }
      end
      2.times { draw.call }
      3.times { press.call(CUI::Key::Tab) } # the viewer, "Zoom out", "Zoom in"
      press.call(CUI::Key::Enter)
      view.zoom.should eq(1)
      press.call(CUI::Key::Minus)
      view.zoom.should be < 1

      # Also when something else than the button reaches the limit.
      2.times { press.call(CUI::Key::Tab) }
      ctx.mouse_move(20, 20)
      draw.call
      ctx.scroll(10)
      2.times { draw.call }
      view.zoom.should eq(1)
      press.call(CUI::Key::Minus)
      view.zoom.should be < 1
    end
  end

  it "keeps what is dragged in place when the pointer leaves the window" do
    CUI::Context.open(300, 200) do |ctx|
      view = LibCUI::NodeView.new(zoom: 1)
      options = LibCUI::BoardOpts.new(height: CUI.px(200))
      position = CUI::Vec2.new
      draw = -> do
        ctx.frame do |ui|
          position = ui.mouse_position
          LibCUI.board_end(ui) if LibCUI.board_begin_ex(ui, "board", pointerof(view), pointerof(options))
        end
      end
      ctx.mouse_move(100, 100)
      2.times { draw.call }
      ctx.mouse_button(true)
      draw.call
      ctx.mouse_move(140, 130)
      draw.call
      ctx.mouse_leave
      draw.call
      {position.x, position.y}.should eq({140, 130})
      ctx.mouse_button(false)
      2.times { draw.call }

      {view.x, view.y}.should eq({40, 30})
      position.x.should be < 0
    end
  end

  it "moves a slider to a tap that is over before a frame" do
    CUI::Context.open(300, 200) do |ctx|
      volume, hue, step, clicks = 0, 0_f32, 1, 0
      gradient = LibCUI::GradientSliderOpts.new(plain: true)
      steps = LibCUI::StepSliderOpts.new(plain: true)
      places = [] of CUI::Rect
      draw = -> do
        ctx.frame do |ui|
          places.clear
          volume = ui.slider("Volume", volume, 0..100)
          places << LibCUI.last_rect(ui)
          LibCUI.gradient_slider_ex(ui, "Hue", pointerof(hue), 0, 100, pointerof(gradient))
          places << LibCUI.last_rect(ui)
          LibCUI.step_slider_ex(ui, "Step", pointerof(step), 1, 5, pointerof(steps))
          places << LibCUI.last_rect(ui)
          clicks += 1 if ui.button("Button")
          places << LibCUI.last_rect(ui)
        end
      end
      tap = ->(place : CUI::Rect, part : Float64) do
        ctx.mouse_move(place.x + place.w * part, place.y + place.h - 10)
        draw.call
        ctx.mouse_button(true)
        ctx.mouse_button(false)
        draw.call
      end
      2.times { draw.call }
      {0.75, 0.25}.each do |part|
        tap.call(places[0], part)
        volume.should be_close(part * 100, 4)
        tap.call(places[1], part)
        hue.should be_close(part * 100, 6)
        tap.call(places[2], part)
        step.should eq(1 + part * 4)
      end
      # The button is let go after it: nothing follows the pointer.
      ctx.mouse_move(places[2].x + places[2].w, places[2].y + places[2].h - 10)
      2.times { draw.call }
      step.should eq(2)
      # A tap is one click, in the frame that sees it.
      tap.call(places[3], 0.1)
      clicks.should eq(1)
      3.times { draw.call }
      clicks.should eq(1)
    end
  end

  it "counts a press right after a tap apart from the tap" do
    # Whether a frame saw the tap before the press, and the button that is pressed.
    { {false, 0}, {true, 0}, {true, 1} }.each do |(seen, pressed)|
      CUI::Context.open(300, 200) do |ctx|
        clicks = [0, 0]
        places = [] of CUI::Rect
        draw = -> do
          ctx.frame do |ui|
            places.clear
            2.times do |i|
              clicks[i] += 1 if ui.button("Button #{i}")
              places << LibCUI.last_rect(ui)
            end
          end
        end
        point = ->(place : CUI::Rect) { ctx.mouse_move(place.x + place.w / 2, place.y + place.h / 2) }
        2.times { draw.call }
        point.call(places[0])
        draw.call
        {true, false}.each { |down| ctx.mouse_button(down) }
        draw.call if seen
        point.call(places[pressed])
        ctx.mouse_button(true)
        3.times { draw.call }
        clicks.should eq([1, 0]) # the press is still held
        ctx.mouse_button(false)
        3.times { draw.call }
        clicks.should eq(pressed == 0 ? [2, 0] : [1, 1])
      end
    end
  end

  it "lets a slider see its release before the press that follows" do
    CUI::Context.open(300, 200) do |ctx|
      volume, clicks = 20, 0
      slider = button = CUI::Rect.new
      draw = -> do
        ctx.frame do |ui|
          volume = ui.slider("Volume", volume, 0..100)
          slider = LibCUI.last_rect(ui)
          clicks += 1 if ui.button("Button")
          button = LibCUI.last_rect(ui)
        end
      end
      point = ->(place : CUI::Rect, part : Float64) { ctx.mouse_move(place.x + place.w * part, place.y + place.h - 10) }
      2.times { draw.call }
      point.call(slider, 0.2)
      draw.call
      ctx.mouse_button(true)
      draw.call
      point.call(slider, 0.8)
      draw.call
      ctx.mouse_button(false)
      point.call(button, 0.5)
      {true, false}.each { |down| ctx.mouse_button(down) }
      5.times { draw.call }
      volume.should be_close(80, 4)
      clicks.should eq(1)
    end
  end

  it "takes a card back when the pointer is let go out of sight" do
    CUI::Context.open(400, 300) do |ctx|
      thrown = [] of Int32
      options = LibCUI::CardStackOpts.new(width: CUI.px(200), height: 150)
      draw = -> do
        ctx.frame do |ui|
          LibCUI.card_stack_begin(ui, "cards", 3, pointerof(options))
          2.downto(0) do |depth|
            LibCUI.card_stack_item_begin(ui, depth)
            ui.text("Card #{depth}")
            LibCUI.card_stack_item_end(ui)
          end
          result = LibCUI.card_stack_end(ui)
          thrown << result unless result == 0
        end
      end
      2.times { draw.call }
      {true, false}.each do |leaves|
        ctx.mouse_move(100, 75)
        draw.call
        ctx.mouse_button(true)
        {140, 180, 220}.each { |x| ctx.mouse_move(x, 75); draw.call }
        ctx.mouse_leave if leaves
        draw.call
        ctx.mouse_button(false)
        60.times { draw.call }
        thrown.empty?.should eq(leaves)
      end
    end
  end

  it "gives the wheel to a dial as soon as it is clicked" do
    CUI::Context.open(300, 200) do |ctx|
      value, place = 50_f32, CUI::Rect.new
      options = LibCUI::KnobOpts.new
      draw = -> do
        ctx.frame do |ui|
          ui.scroll(id: "page", width: 300, height: 200) do
            ui.box(height: 60) { }
            LibCUI.knob_ex(ui, "knob", pointerof(value), 0, 100, pointerof(options))
            place = LibCUI.last_rect(ui)
            ui.box(height: 1000) { }
          end
        end
      end
      2.times { draw.call }
      ctx.mouse_move(place.x + place.w / 2, place.y + place.h / 2)
      ctx.scroll(-0.1)
      10.times { draw.call }
      value.should eq(50)

      ctx.mouse_button(true)
      draw.call
      ctx.mouse_button(false)
      2.times { draw.call }
      top = place.y
      ctx.scroll(1)
      draw.call
      value.should be > 50
      place.y.should eq(top)
    end
  end

  it "leaves a scroll to what was under the pointer when it began" do
    CUI::Context.open(400, 200) do |ctx|
      view = LibCUI::ImageView.new
      options = LibCUI::ImageViewerOpts.new(height: CUI.px(300))
      top = 0_f32
      draw = -> do
        ctx.frame do |ui|
          ui.scroll(id: "page", width: 400, height: 200) do
            ui.box(height: 250) { }
            LibCUI.image_viewer_ex(ui, "viewer", LibCUI::Texture.new(0), 1000, 500, pointerof(view), pointerof(options))
            top = LibCUI.last_rect(ui).y
            ui.box(height: 1000) { }
          end
        end
      end
      # One line is 44 points. The viewer comes under the pointer on the way.
      scroll_page = -> do
        view = LibCUI::ImageView.new
        8.times { ctx.scroll(-0.5); 3.times { draw.call } }
        20.times { draw.call }
      end
      ctx.mouse_move(200, 100)
      2.times { draw.call }
      {CUI::ScrollPhase::Wheel, CUI::ScrollPhase::Fingers}.each do |phase|
        ctx.scroll_phase = phase
        start = top
        scroll_page.call
        view.zoom.should eq(0)
        top.should be_close(start - 8 * 22, 1)
        top.should be < 100
        if phase.fingers?
          # The momentum too, but not the next scroll.
          ctx.scroll_phase = :momentum
          ctx.scroll(-0.5)
          20.times { draw.call }
          view.zoom.should eq(0)
          ctx.scroll_phase = :fingers
        else
          40.times { draw.call } # a wheel ends its scroll with a pause
        end
        moved = top
        ctx.scroll(0.5)
        draw.call
        view.zoom.should be > 0
        top.should eq(moved)

        view = LibCUI::ImageView.new
        ctx.scroll_phase = :wheel
        ctx.mouse_move(200, top - 20) # back over the page itself
        10.times { ctx.scroll(2); draw.call }
        ctx.mouse_move(200, 100)
        40.times { draw.call }
      end
      # So does a wheel after the pointer moved.
      scroll_page.call
      ctx.mouse_move(230, 100)
      ctx.scroll(0.5)
      draw.call
      view.zoom.should be > 0
    end
  end

  it "leaves a sideways scroll to the strip it began on" do
    CUI::Context.open(400, 200) do |ctx|
      view = LibCUI::ImageView.new
      options = LibCUI::ImageViewerOpts.new(width: CUI.px(400), height: CUI.px(150))
      left = 0_f32
      draw = -> do
        ctx.frame do |ui|
          ui.scroll(id: "strip", horizontal: true, width: 400, height: 200) do
            ui.row(width: 2000) do
              ui.box(width: 300, height: 100) { }
              LibCUI.image_viewer_ex(ui, "viewer", LibCUI::Texture.new(0), 1000, 500, pointerof(view), pointerof(options))
              left = LibCUI.last_rect(ui).x
            end
          end
        end
      end
      ctx.mouse_move(200, 80)
      2.times { draw.call }
      start = left
      8.times { ctx.scroll(0.02, -0.5); 3.times { draw.call } }
      20.times { draw.call }
      left.should be_close(start - 8 * 22, 1)
      left.should be < 200
      view.zoom.should eq(0)
    end
  end

  it "does not show a thrown card again" do
    CUI::Context.open(300, 200) do |ctx|
      cards = [CUI::Color.parse("#ff00ff")] + [CUI::Color.parse("#00ff00")] * 3
      options = LibCUI::CardStackOpts.new(width: CUI.px(200), height: 100)
      thrown = 0
      draw = -> do
        ctx.frame do |ui|
          LibCUI.card_stack_begin(ui, "deck", 3, pointerof(options))
          3.times do |depth|
            LibCUI.card_stack_item_begin(ui, depth)
            ui.box(width: CUI.grow, height: CUI.grow, background: cards[depth]) { }
            LibCUI.card_stack_item_end(ui)
          end
          direction = LibCUI.card_stack_end(ui)
          cards.shift unless direction.zero?
          thrown += direction
        end
      end
      # Only the first card has no green.
      first_card = -> { ctx.pixels[(50 * 300 + 60) * 4 + 1] < 128 }

      ctx.mouse_move(20, 50)
      2.times { draw.call }
      first_card.call.should be_true
      ctx.mouse_button(true)
      draw.call
      ctx.mouse_move(170, 50)
      draw.call
      ctx.mouse_button(false)
      shown = Array.new(60) { draw.call; first_card.call }
      thrown.should eq(1)
      shown.should_not contain(true)
    end
  end

  it "rejects invalid dimensions and deltas" do
    expect_raises(ArgumentError) { CUI::Context.new(0, 10) }
    CUI::Context.open do |ctx|
      expect_raises(ArgumentError) { ctx.frame(-1) { } }
      expect_raises(ArgumentError) { ctx.frame(Float64::NAN) { } }
    end
  end

  it "resizes an offscreen context" do
    CUI::Context.open(10, 10) do |ctx|
      ctx.frame { }
      ctx.resize(20, 30)
      expect_raises(CUI::Error) { ctx.pixels }
      ctx.frame { |ui| {ui.viewport.x, ui.viewport.y}.should eq({20, 30}) }
      ctx.bitmap.height.should eq(30)
      expect_raises(ArgumentError) { ctx.resize(0, 1) }
    end
  end

  it "draws contexts on several threads at once" do
    errors = Atomic(Int32).new(0)
    threads = Array.new(4) do
      Thread.new do
        ctx = CUI::Context.new(100, 50)
        200.times do
          ctx.frame { |ui| 20.times { |i| ui.canvas("dot #{i}", 5, 5) { } } }
        end
      rescue
        errors.add(1)
      end
    end
    threads.each(&.join)
    errors.get.should eq(0)
  end
end
