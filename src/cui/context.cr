module CUI
  class Error < Exception
  end

  # A borrowed UI valid only for the duration of a frame block.
  class Frame
    private def initialize(@handle : LibCUI::Ctx*)
    end

    # :nodoc:
    def self.draw(handle : LibCUI::Ctx*, &)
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
      LibCUI.set_viewport(@handle, @width.to_f32, @height.to_f32, 1_f32)
    end

    def closed?
      @handle.null?
    end

    def close : Nil
      raise Error.new("Cannot close inside a frame") if @active
      LibCUI.destroy(@handle) unless closed?
      @handle = Pointer(LibCUI::Ctx).null
      LibCUI.sw_destroy(@renderer) unless @renderer.null?
      @renderer = Pointer(LibCUI::SwRenderer).null
    end

    def finalize
      close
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
      begin
        Frame.draw(@handle) { |ui| yield ui }
      ensure
        LibCUI.end_frame(@handle)
        @active = false
        @rendered = true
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

    def mouse_button(down : Bool, button : MouseButton = :left)
      LibCUI.input_mouse_button(idle, button, down)
    end

    # Moves the pointer out of the window.
    def mouse_leave
      LibCUI.input_mouse_leave(idle)
    end

    # Scrolls by wheel steps. A positive *y* scrolls up.
    def scroll(y : Number, x : Number = 0)
      LibCUI.input_scroll(idle, x.to_f32, y.to_f32)
    end

    # Drops files at a position, for `Frame#dropped_files`.
    def drop_files(paths : Enumerable(Path | String), x : Number = 0, y : Number = 0)
      names = paths.map(&.to_s).to_a
      LibCUI.input_file_drop(idle, names.map(&.to_unsafe), names.size, x.to_f32, y.to_f32)
    end

    # Presses or releases a key. *modifiers* combines values of `LibCUI::Mod`,
    # which stay held until the next press.
    def key(key : Key, down : Bool, modifiers = 0)
      LibCUI.input_key(idle, key, down, modifiers)
    end

    def text_input(text : String)
      LibCUI.input_text(idle, text)
    end
  end
end
