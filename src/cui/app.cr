module CUI
  class Window
    private def initialize(@handle : LibCUI::App*)
    end

    # :nodoc:
    def self.run(desc : LibCUI::AppDesc, &)
      handle = LibCUI.app_create(pointerof(desc))
      raise Error.new("Cannot create CUI window") if handle.null?
      window = new(handle)
      begin
        while LibCUI.app_frame(handle)
          Frame.draw(LibCUI.app_ui(handle)) { |frame| yield frame, window }
        end
      ensure
        window.invalidate
        LibCUI.app_destroy(handle)
      end
    end

    protected def invalidate
      @handle = Pointer(LibCUI::App).null
    end

    # Finish the current frame and exit the event loop.
    def quit
      raise Error.new("Window is closed") if @handle.null?
      LibCUI.app_quit(@handle)
    end
  end

  # Run on the main thread. The block receives a frame and an optional window.
  def self.run(title : String, *, width : Int32 = 800, height : Int32 = 600,
               theme : LibCUI::ThemeMode = :light, hidden : Bool = false, &)
    raise ArgumentError.new("Invalid window dimensions") unless width > 0 && height > 0
    desc = LibCUI::AppDesc.new(title: title.to_unsafe, width: width, height: height,
      theme: theme, hidden: hidden)
    Window.run(desc) { |frame, window| yield frame, window }
  end
end
