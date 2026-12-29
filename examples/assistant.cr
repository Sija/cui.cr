# Assistant: a chat app with reasoning, tool calls, a plan, sources and a
# composer. Sending a message plays a short scripted answer. Dark by default. The
# workspace panel closes below 1180 points and the chat list becomes a drawer
# below 760.
require "../src/cui"
require "./support/native"

class Assistant < CUI::View
  MODELS = [
    native(Model.new(name: "Atlas", detail: "Longer answers, reads files and code", badge: "New", icon: :layers)),
    native(Model.new(name: "Atlas Fast", detail: "Short answers in about a second", icon: :zap)),
    native(Model.new(name: "Atlas Mini", detail: "Runs on your own machine", icon: :box)),
  ]

  SOURCES = [
    native(Source.new(title: "Immediate mode GUIs and why they keep coming back",
      url: "https://fieldnotes.dev/immediate-mode",
      snippet: "Retained and immediate mode toolkits and the trade offs between them.")),
    native(Source.new(title: "Notes on subpixel text positioning",
      url: "https://glyphlab.io/notes/subpixel",
      snippet: "Shaping, hinting and subpixel positioning explained with examples.")),
    native(Source.new(title: "Spring physics for interface motion",
      url: "https://motionbook.dev/springs",
      snippet: "Why spring physics feel more natural than cubic beziers for interface motion.")),
  ]

  CONTEXT = [
    native(VizItem.new(label: "Instructions", value: 3200)),
    native(VizItem.new(label: "Files", value: 41800)),
    native(VizItem.new(label: "Messages", value: 68400)),
  ]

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
  FINISHED = 99_f32

  @chat : String = TODAY.first
  @draft = CUI::TextBuffer.new("Now compare these numbers with last quarter.", capacity: 2047)
  @asked : String?
  @started : Time::Span? # When the current answer began.
  @attachments = ["quarterly-report.pdf", "metrics.csv"]
  @model = 0
  @vote = 0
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
  private def elapsed(ui) : Float32
    started = @started
    started ? (ui.time - started).total_seconds.to_f32 : FINISHED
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
      native ui.user_menu("Mara Quinn", detail: "mara@muse.dev", status: "online") do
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
            native ui.chat_message("Why do immediate mode toolkits feel so fast? Cite a few sources.", mine: true)
            ui.scope("first") { finished_answer(ui) }
            if question = @asked
              ui.gap(12)
              native ui.chat_message(question, mine: true)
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
      native ui.model_picker("model", MODELS, MODELS.size, pointerof(@model), ghost: true, placement: :bottom_start)
      ui.spacer
      native ui.context_meter("ctx", 113400, 200000, parts: CONTEXT, part_count: CONTEXT.size)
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
      web_search(ui, searching ? LibCUI::TaskStatus::Running : LibCUI::TaskStatus::Done,
        seconds: searching ? seconds - 1.2 : 1.4)
    end
    if 2.6 < seconds < 4.2
      native ui.agent_status("Reading 3 sources", status: :running, seconds: seconds - 2.6)
    end
    native ui.typewriter("answer", ANSWER, size: 15, speed: 140, caret: true) if seconds > 3.6
    answer_footer(ui) if seconds > 6.5
  end

  private def reasoning(ui, *, seconds, thinking = false)
    native ui.reasoning("think", thinking: thinking, seconds: seconds) do
      ui.text("This is about perceived speed. Two parts: how little work a frame does, and how fast input reaches the screen.",
        size: 13.5, color: :text_secondary)
      ui.text("Find sources on retained against immediate mode, text rendering cost and interface motion.",
        size: 13.5, color: :text_secondary)
    end
  end

  private def web_search(ui, status : LibCUI::TaskStatus, *, seconds)
    native ui.tool_call("search", "web_search", icon: :globe, detail: "immediate mode gui performance", status: status,
      seconds: seconds, input: %({"query": "immediate mode gui performance", "limit": 5}),
      output: %({"results": 3, "took_ms": 1380}))
  end

  private def answer_footer(ui)
    ui.row(gap: 6, align: :center) do
      SOURCES.each_with_index(1) { |source, number| native ui.citation(number, pointerof(source)) }
    end
    native ui.source_list("sources", SOURCES, SOURCES.size)
    actions = native ui.response_actions("actions", copy_text: ANSWER, vote: pointerof(@vote))
    @started = ui.time if actions.bits_set?(LibCUI::RESPONSE_REGENERATE)
    ui.toast("Link copied", tone: :success) if actions.bits_set?(LibCUI::RESPONSE_SHARE)
  end

  private def composer(ui, *, busy)
    removed = -1
    events = native ui.chat_composer("composer", @draft, @draft.capacity + 1, placeholder: "Ask a follow up",
      busy: busy, attachments: @attachments, attachment_count: @attachments.size, removed: pointerof(removed),
      models: MODELS, model_count: MODELS.size, model: pointerof(@model))
    if events.bits_set?(LibCUI::COMPOSER_SEND)
      @asked = @draft.value
      @started = ui.time
      @draft.clear
    end
    @started = ui.time - FINISHED.seconds if events.bits_set?(LibCUI::COMPOSER_STOP)
    @attachments.delete_at(removed) if events.bits_set?(LibCUI::COMPOSER_REMOVE) && removed >= 0
    ui.toast("Drop files on the window to attach them") if events.bits_set?(LibCUI::COMPOSER_ATTACH)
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
      native(PlanStep.new(title: "Search for sources", detail: "3 results", status: status(seconds, 0, 3.6))),
      native(PlanStep.new(title: "Read the sources", detail: seconds > 4.2 ? "3 of 3" : "Reading", status: status(seconds, 2.6, 4.2))),
      native(PlanStep.new(title: "Write the answer", status: status(seconds, 3.6, 7.5))),
      native(PlanStep.new(title: "Check the citations", status: status(seconds, 7.5, 7.5))),
    ]
    native ui.agent_plan("plan", steps, steps.size, title: "Plan")
  end

  # The state of a step that runs from *start* to *finish*.
  private def status(seconds, start, finish) : LibCUI::TaskStatus
    return LibCUI::TaskStatus::Done if seconds > finish
    seconds > start || start.zero? ? LibCUI::TaskStatus::Running : LibCUI::TaskStatus::Pending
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
      native(PromptSuggestion.new(icon: :chart_bar, title: SUGGESTIONS[0], detail: "Revenue, churn and costs")),
      native(PromptSuggestion.new(icon: :list_checks, title: SUGGESTIONS[1])),
    ]
    picked = native ui.prompt_suggestions("sugg", items, items.size, columns: 1)
    @draft.value = SUGGESTIONS[picked] if picked >= 0
  end
end

assistant = Assistant.new
CUI.run("Muse", width: 1440, height: 900, theme: :dark) { |ui| assistant.render(ui) }
