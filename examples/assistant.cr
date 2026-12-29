# Assistant: a chat app with reasoning, tool calls, a plan, sources and a
# composer. Sending a message plays a short scripted answer. Dark by default. The
# workspace panel closes below 1180 points and the chat list becomes a drawer
# below 760.
require "../src/cui"

class Assistant < CUI::View
  MODELS = [
    CUI::AssistantModel.new("Atlas", "Longer answers, reads files and code", "New", :layers),
    CUI::AssistantModel.new("Atlas Fast", "Short answers in about a second", icon: :zap),
    CUI::AssistantModel.new("Atlas Mini", "Runs on your own machine", icon: :box),
  ]

  SOURCES = [
    CUI::Source.new("https://fieldnotes.dev/immediate-mode", "Immediate mode GUIs and why they keep coming back",
      "Retained and immediate mode toolkits and the trade offs between them."),
    CUI::Source.new("https://glyphlab.io/notes/subpixel", "Notes on subpixel text positioning",
      "Shaping, hinting and subpixel positioning explained with examples."),
    CUI::Source.new("https://motionbook.dev/springs", "Spring physics for interface motion",
      "Why spring physics feel more natural than cubic beziers for interface motion."),
  ]

  CONTEXT = {"Instructions" => 3200, "Files" => 41800, "Messages" => 68400}

  ANSWER = "Mostly because they do very little per frame. The interface is rebuilt from your data each frame, laid out " \
           "in one pass and drawn in a handful of batches, so there is no tree of widget objects to keep in sync.\n\n" \
           "Text is the expensive part, which is why glyphs are rasterized once into an atlas and reused. And motion " \
           "feels quick when it is driven by springs that respond to input at once, instead of fixed length curves."

  TODAY = ["Why immediate mode feels fast", "Quarterly report summary", "Spring presets for menus"]
  WEEK  = ["Gantt chart layout ideas", "Kanban drag and drop", "Color palette for charts", "Release notes draft"]

  # The names and sizes of the files in the workspace.
  FILES       = {"quarterly-report.pdf" => "2.4 MB", "metrics.csv" => "86 KB", "notes.md" => "4 KB"}
  SUGGESTIONS = {"Compare with last quarter", "Turn this into a checklist"}

  # Long after the scripted answer is complete.
  FINISHED = 99.0

  @chat : String = TODAY.first
  @draft = CUI::TextBuffer.new("Now compare these numbers with last quarter.", capacity: 2047)
  @asked : String?
  @started : Time::Span? # When the current answer began.
  @attachments = ["quarterly-report.pdf", "metrics.csv"]
  @model = 0
  @vote = CUI::Vote::None
  @narrow = false
  @drawer = CUI::Disclosure.new

  def render(ui : CUI::Frame)
    width = ui.viewport.x
    @narrow = width < 760
    @drawer.close unless @narrow
    ui.row(width: CUI.grow, height: CUI.grow, align: :stretch, background: :background) do
      unless @narrow
        sidebar(ui)
        ui.separator
      end
      conversation(ui)
      if width >= 1180
        ui.separator
        workspace(ui)
      end
    end
    ui.sheet("Muse", @drawer, side: :left, size: 300) { sidebar(ui, drawer: true) }
  end

  # Seconds since the current answer began.
  private def elapsed(ui) : Float64
    started = @started
    started ? (ui.time - started).total_seconds : FINISHED
  end

  private def sidebar(ui, drawer = false)
    ui.column(width: drawer ? CUI.grow : CUI.px(264), height: CUI.grow,
      background: drawer ? nil : CUI::Token::SurfaceMuted, pad: drawer ? 0 : 12, gap: 2) do
      ui.row(gap: 10, pad_x: 6, pad_top: 4, pad_bottom: 10, align: :center) do
        ui.stack(width: 28, height: 28, radius: 9, background: :accent, align: :center, justify: :center) do
          ui.text("M", font: :display, size: 16, color: :accent_foreground, line_height: 1)
        end
        ui.text("Muse", font: :medium, size: 15, width: CUI.grow, wrap: false)
        ui.icon_button(:square_pen, "New chat", size: :sm) do
          @asked = @started = nil
          @draft.clear
        end
      end
      chats(ui, "Today", TODAY)
      ui.box(height: 10) { }
      chats(ui, "Previous 7 days", WEEK)
      ui.spacer
      usage_card(ui)
      ui.box(height: 6) { }
      ui.user_menu("Mara Quinn", detail: "mara@muse.dev", status: "online") do
        ui.menu_item("Settings", icon: :settings)
        ui.menu_item("Keyboard shortcuts", icon: :keyboard)
        ui.menu_separator
        ui.menu_item("Log out", icon: :log_out)
      end
    end
  end

  private def chats(ui, title, chats)
    ui.nav_section(title)
    chats.each do |chat|
      ui.nav_item(chat, icon: :message_square, selected: chat == @chat, group: "chats") do
        @chat = chat
        @drawer.close
      end
    end
  end

  private def usage_card(ui)
    ui.card(pad: 14, gap: 8) do
      ui.row(gap: 8, align: :center) do
        ui.icon(:zap, size: 14, color: :accent)
        ui.text("Usage this month", font: :medium, size: 13, width: CUI.grow)
      end
      ui.progress(0.42, height: 6)
      ui.text("4,210 of 10,000 messages", size: 12, color: :text_secondary)
    end
  end

  private def conversation(ui)
    seconds = elapsed(ui)
    ui.column(width: CUI.grow, height: CUI.grow) do
      top_bar(ui)
      ui.separator
      ui.scroll(id: "chat", width: CUI.grow, height: CUI.grow, fade_edges: true) do
        ui.row(width: CUI.grow, justify: :center, pad_x: @narrow ? 12 : 24, pad_y: @narrow ? 16 : 24) do
          ui.column(width: CUI.grow, max_width: 760, gap: 14) do
            ui.chat_message("Why do immediate mode toolkits feel so fast? Cite a few sources.", mine: true)
            ui.scope("first") { finished_answer(ui) }
            if question = @asked
              ui.gap(12)
              ui.chat_message(question, mine: true)
              ui.scope("second") { live_answer(ui, seconds) }
            end
          end
        end
      end
      ui.row(width: CUI.grow, justify: :center, pad_x: @narrow ? 12 : 24, pad_bottom: @narrow ? 12 : 20) do
        ui.column(width: CUI.grow, max_width: 760, gap: 8) do
          composer(ui, busy: !@asked.nil? && seconds < 7.5)
          ui.text("Answers can be wrong. Each one links the sources it used.", size: 12, color: :text_muted,
            align: :center, width: CUI.grow)
        end
      end
    end
  end

  private def top_bar(ui)
    ui.row(width: CUI.grow, pad_x: @narrow ? 12 : 20, pad_y: 12, gap: @narrow ? 6 : 10, align: :center) do
      ui.icon_button(:menu, "Chats") { @drawer.open } if @narrow
      @model = ui.model_picker("model", MODELS, @model, ghost: true, placement: :bottom_start)
      ui.spacer
      ui.context_meter("ctx", 113400, 200000, parts: CONTEXT)
      if @narrow
        ui.icon_button(:share2, "Share")
      else
        ui.button("Share", icon: :share2, variant: :outline, size: :sm)
      end
    end
  end

  private def finished_answer(ui)
    reasoning(ui, seconds: 6)
    web_search(ui, :done, seconds: 1.4)
    ui.text(ANSWER, size: 15)
    answer_footer(ui)
  end

  # Plays the script: thinking, searching, reading, then writing.
  private def live_answer(ui, seconds)
    thinking = seconds < 2.6
    reasoning(ui, thinking: thinking, seconds: thinking ? seconds : 2.6)
    if seconds > 1.2
      searching = seconds < 3.6
      web_search(ui, searching ? CUI::TaskStatus::Running : CUI::TaskStatus::Done,
        seconds: searching ? seconds - 1.2 : 1.4)
    end
    if 2.6 < seconds < 4.2
      ui.agent_status("Reading 3 sources", elapsed: (seconds - 2.6).seconds)
    end
    ui.typewriter("answer", ANSWER, size: 15, speed: 140, caret: true) if seconds > 3.6
    answer_footer(ui) if seconds > 6.5
  end

  private def reasoning(ui, *, seconds, thinking = false)
    ui.reasoning("think", thinking: thinking, elapsed: seconds.seconds) do
      ui.text("This is about perceived speed. Two parts: how little work a frame does, and how fast input reaches the screen.",
        size: 13.5, color: :text_secondary)
      ui.text("Find sources on retained against immediate mode, text rendering cost and interface motion.",
        size: 13.5, color: :text_secondary)
    end
  end

  private def web_search(ui, status : CUI::TaskStatus, *, seconds)
    ui.tool_call("search", "web_search", status, icon: :globe, detail: "immediate mode gui performance",
      elapsed: seconds.seconds, input: %({"query": "immediate mode gui performance", "limit": 5}),
      output: %({"results": 3, "took_ms": 1380}))
  end

  private def answer_footer(ui)
    ui.row(gap: 6, align: :center) do
      SOURCES.each_with_index(1) { |source, number| ui.citation(number, source) }
    end
    ui.source_list("sources", SOURCES)
    result = ui.response_actions("actions", @vote, copy: ANSWER)
    @vote = result.vote
    @started = ui.time if result.regenerate
    ui.toast("Link copied", tone: :success) if result.share
  end

  private def composer(ui, *, busy)
    result = ui.chat_composer("composer", @draft, placeholder: "Ask a follow up", busy: busy, attachments: @attachments,
      models: MODELS, model: @model)
    @model = result.model
    if result.send?
      @asked = @draft.value
      @started = ui.time
      @draft.clear
    end
    @started = ui.time - FINISHED.seconds if result.stop?
    result.removed.try { |index| @attachments.delete_at(index) }
    ui.toast("Drop files on the window to attach them") if result.attach?
  end

  private def workspace(ui)
    ui.column(width: 330, height: CUI.grow, background: :surface, pad: 20, gap: 16) do
      ui.text("Workspace", font: :medium, size: 15)
      plan(ui, @asked ? elapsed(ui) : FINISHED)
      ui.label("Files")
      ui.column(gap: 6, width: CUI.grow) do
        FILES.each_with_index do |(name, size), index|
          ui.scope(index) { file_row(ui, name, size) }
        end
      end
      ui.label("Try asking")
      suggestions(ui)
    end
  end

  private def plan(ui, seconds)
    steps = [
      CUI::PlanStep.new("Search for sources", status(seconds, 0, 3.6), "3 results"),
      CUI::PlanStep.new("Read the sources", status(seconds, 2.6, 4.2), seconds > 4.2 ? "3 of 3" : "Reading"),
      CUI::PlanStep.new("Write the answer", status(seconds, 3.6, 7.5)),
      CUI::PlanStep.new("Check the citations", status(seconds, 7.5, 7.5)),
    ]
    ui.agent_plan("plan", steps, title: "Plan")
  end

  # The state of a step that runs from *start* to *finish*.
  private def status(seconds, start, finish) : CUI::TaskStatus
    return CUI::TaskStatus::Done if seconds > finish
    seconds > start || start.zero? ? CUI::TaskStatus::Running : CUI::TaskStatus::Pending
  end

  private def file_row(ui, name, size)
    ui.row(gap: 10, align: :center, width: CUI.grow, pad: 8, radius: 12, background: :surface_muted) do
      ui.icon(:file_text, size: 16, color: :text_secondary)
      ui.text(name, size: 13, width: CUI.grow, wrap: false)
      ui.text(size, size: 12, color: :text_muted)
    end
  end

  private def suggestions(ui)
    items = [
      CUI::PromptSuggestion.new(SUGGESTIONS[0], "Revenue, churn and costs", :chart_bar),
      CUI::PromptSuggestion.new(SUGGESTIONS[1], icon: :list_checks),
    ]
    picked = ui.prompt_suggestions("sugg", items, columns: 1)
    @draft.value = SUGGESTIONS[picked] if picked
  end
end

assistant = Assistant.new
CUI.run("Muse", width: 1440, height: 900, theme: :dark) { |ui| assistant.render(ui) }
