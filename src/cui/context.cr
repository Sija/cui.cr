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

    # Make frame methods available without a receiver inside this block.
    # The block executes immediately and returns its last expression.
    def build(&)
      check_active!
      with self yield
    end

    def viewport
      LibCUI.viewport_size(self)
    end

    def theme
      LibCUI.get_theme_mode(self)
    end

    def theme=(mode : LibCUI::ThemeMode)
      LibCUI.set_theme(self, mode)
    end

    def accent
      LibCUI.get_accent(self)
    end

    def accent=(value : LibCUI::Accent)
      raise ArgumentError.new("Invalid accent") if value.count?
      LibCUI.set_accent(self, value)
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
      unless @width > 0 && @height > 0 && @width.to_i64 * @height <= Int32::MAX // 4
        raise ArgumentError.new("Invalid RGBA dimensions")
      end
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

    def mouse_move(x : Number, y : Number)
      LibCUI.input_mouse_move(idle, x.to_f32, y.to_f32)
    end

    def mouse_button(down : Bool, button : LibCUI::MouseButton = :left)
      LibCUI.input_mouse_button(idle, button, down)
    end

    def key(key : LibCUI::Key, down : Bool, modifiers = 0)
      LibCUI.input_key(idle, key, down, modifiers)
    end

    def text_input(text : String)
      LibCUI.input_text(idle, text)
    end
  end
end
