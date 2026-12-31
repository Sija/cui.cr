require "./main_thread"

{% if flag?(:darwin) %}
  lib LibC
    fun pthread_main_np : Int
  end
{% end %}

module CUI
  # The native window passed to the block of `CUI.run`. Only `#wake` may be
  # called from another thread.
  class Window
    # Where a window is and whether it is maximized. Save its fields when the
    # app closes, and pass them back to `CUI.run` to reopen it there.
    alias Placement = LibCUI::WindowPlacement
    alias State = LibCUI::WindowState

    # `Mutex` suspends fibers, which plain threads cannot do.
    @wake_lock = Thread::Mutex.new

    # What the block raised while the system held the event loop.
    @error : Exception? = nil

    # The system ties the window and its graphics to the thread that opened it.
    @thread : Thread = Thread.current

    private def initialize(@handle : LibCUI::App*, @draw : Frame, Window ->)
    end

    # :nodoc:
    def self.run(desc : LibCUI::AppDesc, backdrop : Backdrop?, opacity : UInt8, &draw : Frame, Window ->)
      {% if flag?(:darwin) %}
        raise Error.new("Open windows on the main thread. #{THREAD_HINT}") if LibC.pthread_main_np == 0
      {% end %}
      handle = if backdrop
                 LibCUI.app_create_with_backdrop(pointerof(desc), backdrop, opacity)
               else
                 LibCUI.app_create(pointerof(desc))
               end
      raise Error.new("Cannot create CUI window") if handle.null?
      window = new(handle, draw)
      begin
        window.run
      ensure
        window.invalidate
        if window.on_own_thread?
          context = LibCUI.app_ui(handle)
          LibCUI.app_destroy(handle)
          FrameState.close(context)
        else
          # Destroying the window on another thread would crash, so leave it. The
          # system can still resize it, which must not call the block.
          LibCUI.app_set_live_frame(handle, nil, nil)
        end
      end
    end

    protected def run : Nil
      state = FrameState.open(LibCUI.app_ui(@handle))
      # macOS and Windows hold the loop below while the user drags an edge of
      # the window. CUI then asks for frames through this callback.
      LibCUI.app_set_live_frame(@handle, ->(_ui : LibCUI::Ctx*, window : Void*) {
        window.as(Window).draw_live
      }, self.as(Void*))
      while LibCUI.app_frame(@handle)
        state.finish(failed: !@error.nil?)
        draw
      end
      # The error of the frame comes first.
      state.finish(failed: !@error.nil?)
      @error.try { |error| raise error }
    end

    private def draw : Nil
      Frame.draw(LibCUI.app_ui(@handle)) { |frame| @draw.call(frame, self) }
      check_thread!
    end

    {% if Fiber.has_constant?(:ExecutionContext) &&
            Fiber::ExecutionContext.has_constant?(:ISOLATE_MAIN_THREAD) %}
      private THREAD_HINT = "Fibers of `spawn` run on other threads, " \
                            "where only `Window#wake` may be called"
    {% else %}
      private THREAD_HINT = "Crystal can move the program to another thread " \
                            "when its default execution context has more than one"
    {% end %}

    protected def on_own_thread? : Bool
      @thread == Thread.current
    end

    private def check_thread! : Nil
      raise Error.new("The window's block changed threads. #{THREAD_HINT}") unless on_own_thread?
    end

    # An exception must not unwind the system's own loop, so `#run` raises it
    # once that loop returns.
    protected def draw_live : Nil
      draw
    rescue error
      # Going back into the system's loop would crash, without a word on why.
      abort(error.inspect_with_backtrace) unless on_own_thread?
      @error = error
      quit
    end

    # Waits for a wake in progress, so that it cannot reach a destroyed window.
    protected def invalidate
      @wake_lock.synchronize { @handle = Pointer(LibCUI::App).null }
    end

    # CUI takes null for "the current window", so never pass it on.
    private def handle
      raise Error.new("Window is closed") if @handle.null?
      check_thread!
      @handle
    end

    # Finish the current frame and exit the event loop.
    def quit : Nil
      # The system can hold the loop for longer. Draw nothing more meanwhile.
      LibCUI.app_set_live_frame(handle, nil, nil)
      LibCUI.app_quit(handle)
    end

    # Draws a frame soon. Call it from another thread after publishing a result
    # for the UI, since the window sleeps between events. Does nothing once the
    # window is closed.
    def wake : Nil
      @wake_lock.synchronize { LibCUI.app_wake(@handle) }
    end

    # Lets the app ask before the window closes. With interception on, a
    # request to close only sets `#close_requested?`, and `#quit` closes.
    #
    # ```
    # window.intercept_close = true
    # if window.close_requested?
    #   saved ? window.quit : confirm.open
    # end
    # ```
    def intercept_close=(value : Bool)
      LibCUI.app_set_intercept_close(handle, value)
    end

    # True once after the user asks to close an intercepted window.
    def close_requested? : Bool
      LibCUI.app_close_requested(handle)
    end

    def title=(title : String)
      LibCUI.app_set_title(handle, title)
    end

    # The size of the content in points.
    def size : Vec2
      LibCUI.app_size(handle)
    end

    # Changes the size of the content, unless the window is fullscreen.
    def resize(width : Int32, height : Int32) : Nil
      raise ArgumentError.new("Invalid window dimensions") unless width > 0 && height > 0
      LibCUI.app_set_size(handle, width, height)
    end

    # Moves the window, in the desktop coordinates of a `Placement`.
    def move(x : Int32, y : Int32) : Nil
      LibCUI.app_set_position(handle, x, y)
    end

    # Where the window is, or returns to when it is maximized or fullscreen.
    def placement : Placement
      placement = Placement.new
      LibCUI.app_placement(handle, pointerof(placement))
      placement
    end

    # Normal, maximized, minimized or fullscreen. On Linux a change can take a
    # few frames to show.
    def state : State
      LibCUI.app_window_state(handle)
    end

    def maximize : Nil
      LibCUI.app_maximize(handle)
    end

    def minimize : Nil
      LibCUI.app_minimize(handle)
    end

    # Fills the display. Give people a visible way back: the close button goes.
    def fullscreen : Nil
      LibCUI.app_fullscreen(handle)
    end

    # Undoes a maximize, a minimize or a fullscreen.
    def restore : Nil
      LibCUI.app_restore(handle)
    end

    # Starts or stops following the system's light or dark setting. Stop it
    # before setting `Frame#theme=` yourself.
    def follow_system_theme=(value : Bool)
      LibCUI.app_follow_system_theme(handle, value)
    end

    # The material behind the window. The system can decline the requested one,
    # and only decides once the window shows.
    def backdrop : Backdrop
      LibCUI.app_backdrop(handle)
    end

    # Asks for another material, and returns whether the system took it.
    def request_backdrop(backdrop : Backdrop) : Bool
      LibCUI.app_set_backdrop(handle, backdrop)
    end

    # How much of the background color covers a translucent backdrop, from 0,
    # which is clear, to 1.
    def backdrop_opacity=(value : Number)
      LibCUI.app_set_backdrop_opacity(handle, CUI.opacity_byte(value))
    end

    # Does the app draw its own title bar? Only Windows and macOS let it.
    def custom_title_bar? : Bool
      LibCUI.app_custom_title_bar(handle)
    end

    # Asks to draw the title bar in the app, or to leave it to the system.
    # Returns whether the system allows it: Windows and macOS do, but macOS not on
    # the way into or out of fullscreen.
    def request_custom_title_bar(value : Bool = true) : Bool
      LibCUI.app_set_custom_title_bar(handle, value)
    end

    # The window for calls to the system: an `NSWindow*`, a `HWND`, a `wl_surface*`,
    # or the number of an X11 window as an address. It stays CUI's, so do not close
    # or keep it.
    def native_handle : Void*
      LibCUI.app_native_window(handle)
    end

    # The connection to X11 or Wayland that the window belongs to: a `Display*` or a
    # `wl_display*`. Null on other systems. Do not close it.
    def native_display : Void*
      LibCUI.app_native_display(handle)
    end

    # Is the window drawn without a GPU?
    def software_rendered? : Bool
      LibCUI.app_is_software(handle)
    end

    # Asks for a file to open. Blocks until the user answers and returns `nil`
    # when they cancel. *extensions* limit the choice, under *filter_name*.
    #
    # ```
    # path = window.open_file("Add a photo", extensions: %w[png jpg], filter_name: "Images")
    # ```
    def open_file(title : String? = nil, *, extensions : Array(String) = [] of String,
                  filter_name : String? = nil) : Path?
      file_dialog(:open, title, extensions, filter_name)
    end

    # Asks where to save a file. See `#open_file`.
    def save_file(title : String? = nil, *, name : String? = nil,
                  extensions : Array(String) = [] of String,
                  filter_name : String? = nil) : Path?
      file_dialog(:save, title, extensions, filter_name, name)
    end

    # Asks for a folder. See `#open_file`.
    def choose_folder(title : String? = nil) : Path?
      file_dialog(:folder, title)
    end

    private def file_dialog(kind : LibCUI::FileDialogKind, title, extensions = [] of String,
                            filter_name = nil, name = nil) : Path?
      opts = LibCUI::FileDialogOpts.new(kind: kind)
      opts.title = title if title
      opts.filter_name = filter_name if filter_name
      opts.filter = extensions.map(&.lchop('.')).join(';') unless extensions.empty?
      opts.default_name = name if name
      buffer = Bytes.new(4096)
      return unless LibCUI.app_file_dialog(handle, pointerof(opts), buffer, LibC::SizeT.new(buffer.size))
      Path[String.new(buffer.to_unsafe)]
    end

    # Copies the pixels of the current frame. This finishes the frame, so call
    # it last in the block of `CUI.run`, outside any layout.
    def screenshot : Bitmap
      ui = LibCUI.app_ui(handle)
      # Until the frame ends, the native size is that of the frame before it.
      LibCUI.end_frame(ui)
      data = LibCUI.get_draw_data(ui).value
      bitmap = Bitmap.new(data.width_px, data.height_px)
      return bitmap if LibCUI.app_screenshot(handle, bitmap.pixels, bitmap.width, bitmap.height)
      raise Error.new("Cannot capture the window")
    end
  end

  # Opens a window and draws it with the block, which runs again for every
  # frame until the window closes. Run it on the main thread. To close the window
  # from the block, call `Window#quit`: Crystal does not allow `break` here.
  #
  # Frames come only with input and animations: see `Frame#redraw_in` and
  # `Window#wake`, or pass *continuous* for games and video. Waiting for the
  # next one blocks the thread, so run background work in another execution
  # context rather than in a fiber of this one.
  #
  # The window cannot change threads. Where Crystal has
  # `Fiber::ExecutionContext.isolate_main_thread!`, `require "cui"` calls it: the
  # main fiber keeps its thread, and `spawn` runs fibers in parallel with the
  # block. Without it, leave the parallelism of `Fiber::ExecutionContext.default`
  # at 1, or Crystal can move the block to another thread, which raises an `Error`.
  #
  # *placement* reopens a window where `Window#placement` said it was, and
  # replaces the size. *app_id* is the name of the app's `.desktop` file on Linux.
  #
  # *backdrop* shows a system material behind the window, where there is one, and
  # *custom_title_bar* leaves the title bar to the app on Windows and macOS. On
  # macOS the system's window buttons stay, and the title bar makes room for them.
  #
  # ```
  # CUI.run("Notes", width: 900, height: 600) do |ui, window|
  #   ui.button("Quit") { window.quit }
  # end
  # ```
  def self.run(title : String, *, width : Int32 = 800, height : Int32 = 600,
               min_width : Int32 = Math.min(width, 360),
               min_height : Int32 = Math.min(height, 280), resizable : Bool = true,
               theme : ThemeMode = :light, accent : Accent = :neutral,
               follow_system_theme : Bool = false, renderer : Renderer = :auto,
               continuous : Bool = false, vsync : Bool = true, fullscreen : Bool = false,
               hidden : Bool = false, app_id : String? = nil,
               placement : Window::Placement? = nil, custom_title_bar : Bool = false,
               backdrop : Backdrop? = nil, backdrop_opacity : Number = 0.75, &draw : Frame, Window ->) : Nil
    unless width > 0 && height > 0 && min_width >= 0 && min_height >= 0
      raise ArgumentError.new("Invalid window dimensions")
    end
    desc = LibCUI::AppDesc.new(title: title, width: width, height: height,
      # Zero would mean the default minimum.
      min_width: Math.max(min_width, 1), min_height: Math.max(min_height, 1), fixed_size: !resizable,
      theme: theme, accent: accent, follow_system_theme: follow_system_theme,
      renderer: renderer, continuous: continuous, no_vsync: !vsync,
      fullscreen: fullscreen, hidden: hidden, custom_title_bar: custom_title_bar)
    desc.app_id = app_id if app_id
    if placement
      reopened = placement
      desc.placement = pointerof(reopened)
    end
    Window.run(desc, backdrop, opacity_byte(backdrop_opacity), &draw)
  end

  # :nodoc:
  def self.opacity_byte(value : Number) : UInt8
    raise ArgumentError.new("Expected an opacity between 0 and 1") unless 0 <= value <= 1
    (value * 255).round.to_u8
  end

  # The name of the window system in use, such as `"cocoa"`, `"win32"`, `"x11"`
  # or `"wayland"`.
  def self.backend : String
    String.new(LibCUI.app_backend(nil))
  end

  # Opens a URL or a file with the system's default app. Returns whether it
  # could be opened.
  def self.open_url(url : String) : Bool
    LibCUI.app_open_url(url)
  end
end
