require "./page"

class Gallery::Assistant < Gallery::Page
  title "AI", :message_square

  MODELS = [
    CUI::AssistantModel.new("Atlas", "Longer answers, reads files and code", "New", :layers),
    CUI::AssistantModel.new("Atlas Fast", "Short answers in about a second", icon: :zap),
    CUI::AssistantModel.new("Atlas Mini", "Runs on your own machine", icon: :box),
  ]

  SOURCES = [
    CUI::Source.new("https://fieldnotes.dev/immediate-mode", "Immediate mode GUIs and why they keep coming back",
      "A look at retained and immediate mode toolkits and the trade offs between them."),
    CUI::Source.new("https://glyphlab.io/notes/subpixel", "Notes on subpixel text positioning",
      "Shaping, hinting and subpixel positioning explained with examples."),
    CUI::Source.new("https://motionbook.dev/springs", "Spring physics for interface motion",
      "Why spring physics feel more natural than cubic beziers for interface motion."),
  ]

  SUGGESTIONS = [
    CUI::PromptSuggestion.new("Explain this code", "Walk through what it does", :code),
    CUI::PromptSuggestion.new("Analyze a dataset", "Find trends and outliers", :chart_bar),
    CUI::PromptSuggestion.new("Draft an email", "Clear and friendly", :pencil),
    CUI::PromptSuggestion.new("Debug an error", "Paste the stack trace", :bug),
  ]

  CONTEXT = {"System" => 3200, "Files" => 41800, "Messages" => 68400}

  ANSWER = "They do very little work per frame: the interface is rebuilt from your data, laid out once and drawn in a " \
           "handful of batches, so there is no tree of objects to keep in sync. Text is the expensive part, which is " \
           "why glyphs are cached in an atlas, and motion feels quick when it is driven by springs instead of fixed curves."

  WORK = 9.seconds

  @draft = CUI::TextBuffer.new(capacity: 511)
  @model = 0
  @vote = CUI::Vote::None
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
        ui.chat_message("Why do immediate mode toolkits feel so fast? Cite a few sources.", mine: true)
        work(ui, elapsed)
        ui.typewriter("answer", ANSWER, size: 15)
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
    ui.reasoning("think", thinking: @busy, elapsed: @busy ? elapsed : 8.seconds) do
      ui.text("The question is about perceived speed. Two parts: how little work a frame does, and how quickly input " \
              "shows up on screen.", size: 13.5, color: :text_secondary)
      ui.text("Look for sources on retained versus immediate mode, text rendering cost and motion.", size: 13.5,
        color: :text_secondary)
    end
    ui.tool_call("search", "web_search", :done, icon: :globe, detail: "immediate mode gui performance",
      elapsed: 1.4.seconds, input: %({"query": "immediate mode gui performance", "limit": 5}),
      output: %({"results": [{"title": "Immediate mode GUIs", "url": "https://fieldnotes.dev/immediate-mode"}], "took_ms": 1380}))
    ui.tool_call("read", "read_file", @busy ? CUI::TaskStatus::Running : CUI::TaskStatus::Done, icon: :file_text,
      detail: "quarterly-report.pdf", elapsed: @busy ? elapsed : 2.1.seconds)
    ui.agent_status("Reading quarterly-report.pdf", elapsed: elapsed) if @busy
  end

  private def sources(ui)
    ui.row(gap: 6, align: :center) do
      ui.text("Sources", size: 12, color: :text_muted)
      SOURCES.each_with_index(1) { |source, number| ui.citation(number, source) }
    end
    ui.source_list("sources", SOURCES)
  end

  private def response_bar(ui)
    ui.row(gap: 8, align: :center, width: CUI.grow) do
      result = ui.response_actions("actions", @vote, copy: "They do very little work per frame.")
      @vote = result.vote
      @busy = true if result.regenerate
      ui.spacer
      ui.context_meter("ctx", 113_400, 200_000, parts: CONTEXT)
    end
  end

  private def composer(ui)
    result = ui.chat_composer("composer", @draft, placeholder: "Ask a follow up", busy: @busy, attachments: @files,
      models: MODELS, model: @model)
    @model = result.model
    if result.send?
      @draft.clear
      @busy = true
    end
    @busy = false if result.stop?
    result.removed.try { |index| @files.delete_at(index) }
    ui.toast("Attach files", description: "Drop files on the window, too.") if result.attach?
  end

  private def plan(ui)
    section(ui, "Agent plan", "Steps and their status.")
    done, running, pending = CUI::TaskStatus::Done, CUI::TaskStatus::Running, CUI::TaskStatus::Pending
    steps = [
      CUI::PlanStep.new("Search for sources", done, "3 results"),
      CUI::PlanStep.new("Read the attached report", @busy ? running : done, @busy ? "Page 12 of 40" : "40 pages"),
      CUI::PlanStep.new("Compare the numbers with last quarter", @busy ? pending : done),
      CUI::PlanStep.new("Draft the summary", @busy ? pending : running),
      CUI::PlanStep.new("Check the citations", pending),
    ]
    ui.agent_plan("plan", steps, title: "Research plan")
  end

  private def suggestions(ui)
    section(ui, "Suggestions", "Ways to start.", components: ["Prompt suggestions"])
    chosen = ui.prompt_suggestions("sugg", SUGGESTIONS, columns: 1)
    @draft.value = "#{SUGGESTIONS[chosen].title}: " if chosen
  end
end
