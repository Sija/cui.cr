module CUI
  class Error < Exception
  end

  # A borrowed UI valid only for the duration of a frame block.
  class Frame
    private def initialize(@handle : LibCUI::Ctx*)
    end

    # :nodoc:
    def self.draw(handle : LibCUI::Ctx*, &)
      FrameState[handle].overlays.next_frame { |popup| LibCUI.popup_set(handle, popup, false) }
      ui = new(handle)
      begin
        yield ui
      ensure
        ui.invalidate
      end
    end

    protected def invalidate
      @handle = Pointer(LibCUI::Ctx).null
    end

    private def check_active!
      raise Error.new("Frame has ended") if @handle.null?
    end

    # Borrow for direct LibCUI calls. Never retain or free the pointer.
    def to_unsafe
      check_active!
      @handle
    end

    # Makes frame methods available without a receiver inside this block.
    # The block executes immediately and returns its last expression.
    #
    # `select` is a Crystal keyword, so call it on the frame, which is also
    # yielded.
    def build(&)
      check_active!
      with self yield self
    end
  end

  # An offscreen UI with its own software renderer. Use on a single thread.
  class Context
    @handle = Pointer(LibCUI::Ctx).null
    @renderer = Pointer(LibCUI::SwRenderer).null
    @active = false
    @rendered = false
    @state : FrameState?

    def self.open(width = 800, height = 600, &)
      ctx = new(width, height)
      begin
        yield ctx
      ensure
        ctx.close
      end
    end

    def initialize(@width : Int32 = 800, @height : Int32 = 600)
      check_dimensions(@width, @height)
      @renderer = LibCUI.sw_create
      raise Error.new("Cannot create software renderer") if @renderer.null?
      desc = LibCUI::CtxDesc.new(renderer: LibCUI.sw_iface(@renderer))
      @handle = LibCUI.create(pointerof(desc))
      if closed?
        close
        raise Error.new("Cannot create CUI context")
      end
      @state = FrameState.open(@handle)
      LibCUI.set_viewport(@handle, @width.to_f32, @height.to_f32, 1_f32)
    end

    def closed?
      @handle.null?
    end

    def close : Nil
      raise Error.new("Cannot close inside a frame") if @active
      FrameState.close(@handle) unless closed?
      free
    end

    # Runs during a garbage collection, which can interrupt code that holds the
    # lock of `FrameState.close`.
    def finalize
      free
    end

    private def free : Nil
      LibCUI.destroy(@handle) unless closed?
      @handle = Pointer(LibCUI::Ctx).null
      LibCUI.sw_destroy(@renderer) unless @renderer.null?
      @renderer = Pointer(LibCUI::SwRenderer).null
    end

    private def idle
      raise Error.new("Context is closed") if closed?
      raise Error.new("Frame in progress") if @active
      @handle
    end

    def frame(dt : Number = 1.0 / 60, &)
      delta = dt.to_f32
      raise ArgumentError.new("Invalid frame time") unless delta.finite? && delta >= 0
      LibCUI.begin_frame(idle, delta)
      @active = true
      failed = false
      begin
        Frame.draw(@handle) { |ui| yield ui }
      rescue error
        failed = true
        raise error
      ensure
        # An error raised here after a `break` out of the block runs this again.
        if @active
          LibCUI.end_frame(@handle)
          @active = false
          @rendered = true
          # The error of the frame comes first.
          @state.try(&.finish(failed: failed))
        end
      end
    end

    # A new RGBA buffer, independent of subsequent frames and context lifetime.
    def pixels : Bytes
      handle = idle
      raise Error.new("No frame rendered") unless @rendered
      bytes = Bytes.new(@width * @height * 4)
      LibCUI.sw_render(@renderer, LibCUI.get_draw_data(handle), bytes, @width, @height, @width * 4, LibCUI::SwFormat::Rgba)
      bytes
    end

    # A copy of the last frame's pixels, which can be saved as a PNG file.
    def bitmap : Bitmap
      Bitmap.new(@width, @height, pixels)
    end

    # Changes the size of the following frames.
    def resize(width : Int32, height : Int32) : Nil
      handle = idle
      check_dimensions(width, height)
      @width, @height = width, height
      @rendered = false
      LibCUI.set_viewport(handle, width.to_f32, height.to_f32, 1_f32)
    end

    private def check_dimensions(width, height)
      return if width > 0 && height > 0 && width.to_i64 * height <= Int32::MAX // 4
      raise ArgumentError.new("Invalid RGBA dimensions")
    end

    def mouse_move(x : Number, y : Number)
      LibCUI.input_mouse_move(idle, x.to_f32, y.to_f32)
    end

    # Presses or releases a mouse button.
    #
    # A press and a release that come before the same frame, as a tap on a
    # trackpad does, click in that frame. The button counts as held in it, and as
    # released in the next one.
    def mouse_button(down : Bool, button : MouseButton = :left)
      LibCUI.input_mouse_button(idle, button, down)
    end

    # Moves the pointer out of the window.
    #
    # While a mouse button is down, `Frame#mouse_position` stays where it was, so
    # what is dragged does not jump. Releasing the button then clicks nothing.
    def mouse_leave
      LibCUI.input_mouse_leave(idle)
    end

    # Scrolls by wheel steps. A positive *y* scrolls up.
    #
    # A scroll stays with what was under the pointer when it began, whatever
    # comes there meanwhile. A wheel starts another one after a pause of half a
    # second, a move of the pointer or a click, a trackpad when fingers come down
    # again (see `#scroll_phase=`), and both when a modifier key changes.
    def scroll(y : Number, x : Number = 0)
      LibCUI.input_scroll(idle, x.to_f32, y.to_f32)
    end

    # Tells what the following calls of `#scroll` come from: a wheel, fingers on
    # a trackpad, or the momentum after they lift. A swipe row follows the
    # fingers and settles when they lift.
    #
    # ```
    # context.scroll_phase = :fingers
    # context.scroll(0, x: -2)
    # context.scroll_phase = :momentum
    # ```
    #
    # `:cancelled` is for a swipe that the system took away: the row settles as
    # after `:momentum`, and runs no action.
    def scroll_phase=(phase : ScrollPhase)
      LibCUI.input_scroll_phase(idle, phase)
    end

    # Pinches on a trackpad: zooms what is under the pointer by a factor. A
    # *scale* above 1 zooms in, below 1 zooms out.
    def pinch(scale : Number)
      factor = scale.to_f32
      raise ArgumentError.new("Invalid pinch scale") unless factor.finite? && factor > 0
      LibCUI.input_pinch(idle, factor)
    end

    # Drops files at a position, for `Frame#dropped_files`.
    def drop_files(paths : Enumerable(Path | String), x : Number = 0, y : Number = 0)
      names = paths.to_a(&.to_s)
      LibCUI.input_file_drop(idle, names.map(&.to_unsafe), names.size, x.to_f32, y.to_f32)
    end

    # Presses or releases a key. The *modifiers* stay held until the next
    # press.
    def key(key : Key, down : Bool, modifiers : Modifiers | Int = Modifiers::None)
      LibCUI.input_key(idle, key, down, modifiers.to_i)
    end

    def text_input(text : String)
      LibCUI.input_text(idle, text)
    end
  end
end
