require "./spec_helper"

# What the window backends call while the user drags an edge.
lib LibCUI
  fun app_live_frame = cui__app_live_frame(App*) : Void
end

class CUI::Window
  # Makes the window belong to another thread, as if the block had moved.
  setter thread : Thread
end

lib LibC
  {% if flag?(:win32) %}
    fun cui_spec_sleep = Sleep(ms : UInt32) : Void
  {% else %}
    fun cui_spec_usleep = usleep(us : UInt32) : Int
  {% end %}
end

# Blocks for longer than Crystal waits before it gives up on the thread.
def slow_call
  {% if Fiber.class.has_method?(:syscall) %}
    Fiber.syscall do
      {% if flag?(:win32) %} LibC.cui_spec_sleep(100) {% else %} LibC.cui_spec_usleep(100_000) {% end %}
    end
  {% end %}
end

describe "CUI.run" do
  it "keeps the main thread after a slow call" do
    thread = Thread.current
    slow_call
    Thread.current.should be(thread)
  end

  {% if Fiber.has_constant?(:ExecutionContext) && Fiber::ExecutionContext.has_constant?(:ISOLATE_MAIN_THREAD) %}
    it "keeps the main thread when the default context has more than one" do
      thread = Thread.current
      Fiber::ExecutionContext.default.resize(4)
      begin
        done = Channel(Thread).new
        8.times { spawn { slow_call; done.send(Thread.current) } }
        slow_call
        8.times { done.receive.should_not be(thread) }
        Thread.current.should be(thread)
      ensure
        Fiber::ExecutionContext.default.resize(1)
      end
    end
  {% end %}

  it "validates dimensions before opening a window" do
    expect_raises(ArgumentError) { CUI.run("invalid", width: 0) { } }
  end

  it "validates the backdrop opacity before opening a window" do
    expect_raises(ArgumentError) { CUI.run("invalid", backdrop_opacity: 1.1) { } }
    CUI.opacity_byte(0).should eq(0)
    CUI.opacity_byte(0.75).should eq(191)
    CUI.opacity_byte(1).should eq(255)
  end

  {% if flag?(:darwin) %}
    it "refuses to open a window outside the main thread" do
      error = nil.as(Exception?)
      Thread.new do
        CUI.run("test", hidden: true) { |_, window| window.quit }
      rescue ex
        error = ex
      end.join
      error.should be_a(CUI::Error)
      error.try(&.message).to_s.should contain("main thread")
    end
  {% end %}

  {% if flag?(:window_specs) %}
    it "draws after a slow call in the block" do
      frames = 0
      CUI.run("test", hidden: true, continuous: true) do |ui, window|
        frames += 1
        slow_call if frames == 1
        window.title = "still here"
        ui.canvas("dot", 20, 20) { slow_call if frames == 1 }
        window.quit if frames == 3
      end
      frames.should eq(3)
    end

    {% if Fiber.has_constant?(:ExecutionContext) && Fiber::ExecutionContext.has_constant?(:ISOLATE_MAIN_THREAD) %}
      it "runs spawned fibers while the window waits" do
        done = Channel(String).new(1)
        message = nil.as(String?)
        frames = 0
        start = Time.instant
        CUI.run("test", hidden: true) do |ui, window|
          frames += 1
          if frames == 1
            spawn do
              window.title = "other thread"
            rescue error : CUI::Error
              done.send(error.message.to_s)
              window.wake
            end
          end
          select
          when received = done.receive
            message = received
          else
          end
          # Gives up in the end, in case the fiber never runs.
          ui.redraw_in(5.seconds)
          window.quit if message || Time.instant - start > 5.seconds
        end
        message.to_s.should contain("Window#wake")
      end
    {% end %}

    it "raises when the block continues on another thread" do
      other = Thread.new { }
      other.join
      frames = 0
      handle = Pointer(LibCUI::App).null
      expect_raises(CUI::Error, "changed threads") do
        CUI.run("test", hidden: true, continuous: true) do |_, window|
          frames += 1
          handle = window.@handle
          window.thread = other
          expect_raises(CUI::Error, "changed threads") { window.title = "moved" }
          window.wake
        end
      end
      # The window stays open, but the system no longer reaches the block.
      LibCUI.app_live_frame(handle)
      frames.should eq(1)
    end

    it "runs and quits a hidden native window" do
      count = 0
      CUI.run("test", hidden: true) do |ui, app|
        ui.text("hello")
        count += 1
        app.quit
      end
      count.should eq(1)
    end

    it "gives the window to calls of the system" do
      CUI.run("test", hidden: true) do |_, window|
        window.native_handle.null?.should be_false
        window.native_display.null?.should eq({{ flag?(:darwin) || flag?(:win32) }})
        window.quit
      end
    end

    it "invalidates the window when the block raises" do
      saved = nil.as(CUI::Window?)
      expect_raises(Exception, "unwind") do
        CUI.run("test", hidden: true) do |ui, app|
          saved = app
          raise "unwind"
        end
      end
      closed = saved.should_not be_nil
      expect_raises(CUI::Error) { closed.quit }
      closed.wake
    end

    it "draws while the system holds the loop for a resize" do
      frames = 0
      CUI.run("test", hidden: true) do |ui, window|
        frames += 1
        ui.text("Frame #{frames}")
        next unless frames == 1
        LibCUI.app_live_frame(window.@handle)
        frames.should eq(2)
        window.quit
        LibCUI.app_live_frame(window.@handle)
      end
      frames.should eq(2)
    end

    it "raises an error of a live frame once the loop returns" do
      frames = 0
      returned = false
      expect_raises(Exception, "live") do
        CUI.run("test", hidden: true, continuous: true) do |_, window|
          frames += 1
          raise "live" if frames == 2
          LibCUI.app_live_frame(window.@handle)
          returned = true
        end
      end
      returned.should be_true
      frames.should eq(2)
    end

    it "asks before closing an intercepted window" do
      frames = 0
      CUI.run("test", hidden: true, continuous: true) do |ui, window|
        frames += 1
        window.intercept_close = true
        window.close_requested?.should be_false
        window.quit if frames == 3
        ui.text("Unsaved")
      end
      frames.should eq(3)
    end

    it "resizes, moves and reopens a window" do
      placement = nil.as(CUI::Window::Placement?)
      frames = 0
      CUI.run("test", width: 300, height: 200, hidden: true,
        continuous: true, theme: :dark, accent: :violet, app_id: "test") do |ui, window|
        frames += 1
        case frames
        when 1
          {window.size.x, window.size.y}.should eq({300, 200})
          window.title = "renamed"
          window.follow_system_theme = false
          window.state.normal?.should be_true
          window.software_rendered?
          window.resize(320, 240)
          window.move(50, 60)
          expect_raises(ArgumentError) { window.resize(0, 1) }
        when 5
          window.size.x.should eq(320)
          placement = window.placement
          window.quit
        end
        ui.theme.dark?.should be_true
      end
      saved = placement.should_not be_nil
      saved.width.should eq(320)
      CUI.run("test", min_width: 0, hidden: true, placement: saved) do |_, window|
        window.size.x.should eq(320)
        window.quit
      end
    end

    {% if flag?(:darwin) %}
      it "leaves the title bar to the app" do
        frames = 0
        CUI.run("test", width: 400, height: 300, hidden: true, continuous: true, custom_title_bar: true) do |_, window|
          frames += 1
          case frames
          when 1
            window.custom_title_bar?.should be_true
            window.size.y.should eq(300)
            window.request_custom_title_bar(false).should be_true
            window.custom_title_bar?.should be_false
          when 3
            # The system's title bar takes its height from the content.
            window.size.y.should be < 300
            window.request_custom_title_bar.should be_true
          when 5
            window.size.y.should eq(300)
            window.quit
          end
        end
      end
    {% end %}

    {% if flag?(:darwin) %}
      {% for renderer in %w[auto software] %}
        it "switches between the system's materials with the {{ renderer.id }} renderer" do
          backdrops = CUI::Backdrop.values
          frames = 0
          CUI.run("test", width: 400, height: 300, hidden: true, continuous: true,
            renderer: {{ renderer.id.symbolize }}, backdrop: :sidebar) do |ui, window|
            window.backdrop.sidebar?.should be_true if frames == 0
            window.size.should eq(CUI::Vec2.new(x: 400, y: 300))
            if backdrop = backdrops[frames]?
              window.request_backdrop(backdrop).should be_true
              window.backdrop.should eq(backdrop)
              ui.theme = frames.even? ? CUI::ThemeMode::Dark : CUI::ThemeMode::Light
            else
              window.quit
            end
            frames += 1
          end
          frames.should eq(backdrops.size + 1)
        end
      {% end %}
    {% end %}

    it "opens with a backdrop and falls back where there is none" do
      CUI.run("test", hidden: true, backdrop: :translucent, backdrop_opacity: 0.5) do |ui, window|
        CUI.backend.should_not be_empty
        window.request_backdrop(:none).should be_true
        window.backdrop.none?.should be_true
        window.backdrop_opacity = 1
        expect_raises(ArgumentError) { window.backdrop_opacity = -0.1 }
        {% unless flag?(:win32) || flag?(:darwin) %}
          window.custom_title_bar?.should be_false
          window.request_custom_title_bar.should be_false
        {% end %}
        ui.text("hello")
        window.quit
      end
    end

    it "captures the current frame" do
      red = CUI::Color.rgb(0xff0000)
      frames = 0
      CUI.run("test", width: 100, height: 100, hidden: true, continuous: true, renderer: :software) do |ui, window|
        ui.box(width: 100, height: 100, background: red) { }
        frames += 1
        next if frames < 3
        shot = window.screenshot
        shot[shot.width // 2, shot.height // 2].should eq(red)
        window.quit
      end
    end

    it "captures a window that just shrank" do
      shot = nil.as(CUI::Bitmap?)
      frames = 0
      CUI.run("test", width: 200, height: 200, min_width: 0, min_height: 0, hidden: true, continuous: true) do |ui, window|
        frames += 1
        window.resize(100, 80) if frames == 2
        if ui.viewport.x == 100
          shot = window.screenshot
          shot.try(&.width).should eq((100 * ui.dpi_scale).to_i)
          window.quit
        end
        window.quit if frames == 60
      end
      shot.should_not be_nil
    end

    it "wakes from several threads at once" do
      errors = Atomic(Int32).new(0)
      threads = [] of Thread
      CUI.run("test", hidden: true, continuous: true) do |_, window|
        if threads.empty?
          4.times do
            threads << Thread.new do
              5000.times { window.wake }
            rescue
              errors.add(1)
            end
          end
        else
          window.quit
        end
      end
      threads.each(&.join)
      errors.get.should eq(0)
    end

    it "wakes from another thread" do
      frames = 0
      thread = nil.as(Thread?)
      CUI.run("test", hidden: true) do |ui, window|
        frames += 1
        thread ||= Thread.new { window.wake }
        ui.redraw_in(5.seconds)
        window.quit if frames > 1
      end
      thread.try(&.join)
      frames.should be > 1
    end
  {% end %}
end
