require "./page"

class Gallery::Assistant < Gallery::Page
  title "AI", :message_square

  MODELS = [
    native(Model.new(name: "Atlas", detail: "Longer answers, reads files and code", badge: "New", icon: :layers)),
    native(Model.new(name: "Atlas Fast", detail: "Short answers in about a second", icon: :zap)),
    native(Model.new(name: "Atlas Mini", detail: "Runs on your own machine", icon: :box)),
  ]

  SOURCES = [
    native(Source.new(title: "Immediate mode GUIs and why they keep coming back", url: "https://fieldnotes.dev/immediate-mode",
      snippet: "A look at retained and immediate mode toolkits and the trade offs between them.")),
    native(Source.new(title: "Notes on subpixel text positioning", url: "https://glyphlab.io/notes/subpixel",
      snippet: "Shaping, hinting and subpixel positioning explained with examples.")),
    native(Source.new(title: "Spring physics for interface motion", url: "https://motionbook.dev/springs",
      snippet: "Why spring physics feel more natural than cubic beziers for interface motion.")),
  ]

  SUGGESTIONS = [
    native(PromptSuggestion.new(icon: :code, title: "Explain this code", detail: "Walk through what it does")),
    native(PromptSuggestion.new(icon: :chart_bar, title: "Analyze a dataset", detail: "Find trends and outliers")),
    native(PromptSuggestion.new(icon: :pencil, title: "Draft an email", detail: "Clear and friendly")),
    native(PromptSuggestion.new(icon: :bug, title: "Debug an error", detail: "Paste the stack trace")),
  ]

  CONTEXT = parts({"System" => 3200, "Files" => 41800, "Messages" => 68400})

  ANSWER = "They do very little work per frame: the interface is rebuilt from your data, laid out once and drawn in a " \
           "handful of batches, so there is no tree of objects to keep in sync. Text is the expensive part, which is " \
           "why glyphs are cached in an atlas, and motion feels quick when it is driven by springs instead of fixed curves."

  WORK = 9.seconds

  @draft = CUI::TextBuffer.new(capacity: 511)
  @model = 0
  @vote = 0
  @files = ["quarterly-report.pdf", "metrics.csv"]
  @busy = false
  @started : Time::Span?

  def render(ui : CUI::Frame)
    @started = @busy ? @started || ui.time : nil
    elapsed = @started.try { |started| ui.time - started } || Time::Span.zero
    @busy = false if elapsed > WORK

    ui.row(gap: 28, align: :start, width: CUI.grow) do
      ui.column(width: CUI.grow(1.6), gap: 14) do
        section(ui, "Conversation", "Reasoning, tool calls, an answer with sources, and the composer.",
          components: ["Chat message", "Reasoning", "Tool call", "Citations", "Response actions", "Context meter", "Chat composer"])
        native ui.chat_message("Why do immediate mode toolkits feel so fast? Cite a few sources.", mine: true)
        work(ui, elapsed.total_seconds)
        native ui.typewriter("answer", ANSWER, size: 15)
        sources(ui)
        response_bar(ui)
        composer(ui)
      end
      ui.column(width: CUI.grow, gap: 14) do
        plan(ui)
        suggestions(ui)
      end
    end
  end

  # What it did before the answer.
  private def work(ui, elapsed)
    native ui.reasoning("think", thinking: @busy, seconds: @busy ? elapsed : 8) do
      ui.text("The question is about perceived speed. Two parts: how little work a frame does, and how quickly input " \
              "shows up on screen.", size: 13.5, color: :text_secondary)
      ui.text("Look for sources on retained versus immediate mode, text rendering cost and motion.", size: 13.5,
        color: :text_secondary)
    end
    native ui.tool_call("search", "web_search", icon: :globe, detail: "immediate mode gui performance", status: :done,
      seconds: 1.4, input: %({"query": "immediate mode gui performance", "limit": 5}),
      output: %({"results": [{"title": "Immediate mode GUIs", "url": "https://fieldnotes.dev/immediate-mode"}], "took_ms": 1380}))
    native ui.tool_call("read", "read_file", icon: :file_text, detail: "quarterly-report.pdf",
      status: @busy ? LibCUI::TaskStatus::Running : LibCUI::TaskStatus::Done, seconds: @busy ? elapsed : 2.1)
    native ui.agent_status("Reading quarterly-report.pdf", status: :running, seconds: elapsed) if @busy
  end

  private def sources(ui)
    ui.row(gap: 6, align: :center) do
      ui.text("Sources", size: 12, color: :text_muted)
      SOURCES.each_with_index(1) { |source, number| native ui.citation(number, pointerof(source)) }
    end
    native ui.source_list("sources", SOURCES, SOURCES.size)
  end

  private def response_bar(ui)
    ui.row(gap: 8, align: :center, width: CUI.grow) do
      events = native ui.response_actions("actions", copy_text: "They do very little work per frame.", vote: pointerof(@vote))
      @busy = true if events.bits_set?(LibCUI::RESPONSE_REGENERATE)
      ui.spacer
      native ui.context_meter("ctx", 113_400, 200_000, parts: CONTEXT, part_count: CONTEXT.size)
    end
  end

  private def composer(ui)
    removed = -1
    events = native ui.chat_composer("composer", @draft, @draft.capacity + 1, placeholder: "Ask a follow up", busy: @busy,
      attachments: @files, attachment_count: @files.size, removed: pointerof(removed),
      models: MODELS, model_count: MODELS.size, model: pointerof(@model))
    if events.bits_set?(LibCUI::COMPOSER_SEND)
      @draft.clear
      @busy = true
    end
    @busy = false if events.bits_set?(LibCUI::COMPOSER_STOP)
    @files.delete_at(removed) if events.bits_set?(LibCUI::COMPOSER_REMOVE) && 0 <= removed < @files.size
    if events.bits_set?(LibCUI::COMPOSER_ATTACH)
      ui.toast("Attach files", description: "Drop files on the window, too.")
    end
  end

  private def plan(ui)
    section(ui, "Agent plan", "Steps and their status.")
    done, running, pending = LibCUI::TaskStatus::Done, LibCUI::TaskStatus::Running, LibCUI::TaskStatus::Pending
    steps = [
      native(PlanStep.new(title: "Search for sources", detail: "3 results", status: done)),
      native(PlanStep.new(title: "Read the attached report", detail: @busy ? "Page 12 of 40" : "40 pages",
        status: @busy ? running : done)),
      native(PlanStep.new(title: "Compare the numbers with last quarter", status: @busy ? pending : done)),
      native(PlanStep.new(title: "Draft the summary", status: @busy ? pending : running)),
      native(PlanStep.new(title: "Check the citations", status: pending)),
    ]
    native ui.agent_plan("plan", steps, steps.size, title: "Research plan")
  end

  private def suggestions(ui)
    section(ui, "Suggestions", "Ways to start.", components: ["Prompt suggestions"])
    chosen = native ui.prompt_suggestions("sugg", SUGGESTIONS, SUGGESTIONS.size, columns: 1)
    @draft.value = "#{String.new(SUGGESTIONS[chosen].title)}: " if chosen >= 0
  end
end
