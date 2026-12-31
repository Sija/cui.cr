# Windows belong to the main thread, but since Crystal 1.21 a slow `Fiber.syscall`,
# as in `File.open` or a DNS lookup, continues the program on another one.
#
# `Fiber::ExecutionContext.isolate_main_thread!` keeps the main fiber on its thread,
# and `spawn` then runs fibers on others. Macros cannot be looked up, so check for
# the constructor behind it.
#
# TODO: Keep only that call once every supported version of Crystal has it:
# https://github.com/crystal-lang/crystal/pull/18177
{% if Fiber.has_constant?(:ExecutionContext) &&
        Fiber::ExecutionContext.has_constant?(:Isolated) &&
        Fiber::ExecutionContext::Isolated.class.has_method?(:main) %}
  Fiber::ExecutionContext.isolate_main_thread!
{% elsif (!flag?(:without_mt) && !flag?(:preview_mt) || flag?(:execution_context)) &&
           Fiber.has_constant?(:ExecutionContext) &&
           Fiber::ExecutionContext.has_constant?(:Scheduler) &&
           Fiber::ExecutionContext::Scheduler.has_method?(:syscall) %}
  # Without it, keep the main thread with its scheduler: a slow call then blocks
  # the other fibers of the default context, as it did in earlier versions.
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
