require "weak_ref"

module CUI
  # :nodoc:
  #
  # What belongs to one native context but has to live in Crystal: objects that
  # CUI reads when the frame ends, from memory that the garbage collector does not
  # scan, and what their callbacks raised.
  #
  # The `Context` or `Window` that opened it owns it. Callbacks know only the
  # native context, and find it by that.
  class FrameState
    @@all = {} of Void* => WeakRef(FrameState)
    # `Mutex` suspends fibers, which plain threads cannot do.
    @@lock = Thread::Mutex.new

    # Replaces what a collected context at the same address left behind.
    def self.open(context : LibCUI::Ctx*) : self
      state = new(context)
      @@lock.synchronize do
        @@all.reject! { |_, other| other.value.nil? }
        @@all[context.as(Void*)] = WeakRef.new(state)
      end
      state
    end

    def self.close(context : LibCUI::Ctx*) : Nil
      @@lock.synchronize { @@all.delete(context.as(Void*)) }
    end

    def self.[](context : LibCUI::Ctx*) : self
      @@lock.synchronize { @@all[context.as(Void*)]?.try(&.value) } || raise Error.new("Unknown context")
    end

    @kept = [] of Void*
    @texts = {} of Id => Array(String)
    @frame = 0_u64
    @error : Exception?

    private def initialize(@context : LibCUI::Ctx*)
    end

    # Keeps an object until the frame ends.
    def keep(object : Void*) : Nil
      # A window draws several frames before `#finish` while it is resized.
      frame = LibCUI.frame_count(@context)
      @kept.clear if @frame != frame
      @frame = frame
      @kept << object
    end

    # Returns the texts that a widget drew first, for as long as they stay equal,
    # and keeps them. This is for widgets that hold on to the text of an earlier
    # frame until they see another one. CUI does not tell when it forgets a widget,
    # so its last texts stay until the context closes.
    def last_equal(id : Id, texts : Array(String)) : Array(String)
      if last = @texts[id]?
        return last if last == texts
        # What this frame already drew can still use the old ones.
        keep(last.as(Void*))
      end
      @texts[id] = texts
    end

    # An exception must not unwind the C code that called back.
    def fail(error : Exception) : Nil
      @error ||= error
      LibCUI.request_redraw(@context)
    end

    # Call it when CUI ended the frame. Raises what a callback raised, unless the
    # frame *failed* by itself.
    def finish(failed : Bool = false) : Nil
      @kept.clear
      error, @error = @error, nil
      raise error if error && !failed
    end
  end
end
