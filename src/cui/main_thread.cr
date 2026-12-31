# Windows belong to the main thread, but since Crystal 1.21 a slow `Fiber.syscall`,
# as in `File.open` or a DNS lookup, continues the program on another one. This
# keeps the main thread with its scheduler: such a call then blocks the other
# fibers of the default context, as it did in earlier versions.
#
# TODO: Use `Fiber::ExecutionContext.isolate_main_thread!` instead, once Crystal has
# it: https://github.com/crystal-lang/crystal/pull/18177
{% if (!flag?(:without_mt) && !flag?(:preview_mt) || flag?(:execution_context)) &&
        Fiber.has_constant?(:ExecutionContext) &&
        Fiber::ExecutionContext.has_constant?(:Scheduler) &&
        Fiber::ExecutionContext::Scheduler.has_method?(:syscall) %}
  class Fiber::ExecutionContext::Parallel::Scheduler
    # :nodoc:
    CUI_MAIN_THREAD = Thread.current

    # :nodoc:
    def syscall(& : -> U) : U forall U
      if Thread.current == CUI_MAIN_THREAD
        yield
      else
        super { yield }
      end
    end
  end
{% end %}
