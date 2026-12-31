module CUI
  alias TaskStatus = LibCUI::TaskStatus

  # A step of `Frame#agent_plan`.
  record PlanStep, title : String, status : TaskStatus = TaskStatus::Pending, detail : String? = nil

  # A document that an answer used, for `Frame#source_list` and `Frame#citation`.
  record Source, url : String, title : String? = nil, snippet : String? = nil

  # A card of `Frame#prompt_suggestions`.
  record PromptSuggestion, title : String, detail : String? = nil, icon : Icon | String? = nil

  # A choice of `Frame#model_picker`.
  record AssistantModel, name : String, detail : String? = nil, badge : String? = nil,
    icon : Icon | String? = nil

  enum Vote
    Down = -1
    None =  0
    Up   =  1
  end

  # The vote to keep after `Frame#response_actions`, and the buttons clicked.
  record ResponseResult, vote : Vote, copied : Bool, regenerate : Bool, share : Bool

  # What happened in a `Frame#chat_composer`.
  @[Flags]
  enum ComposerEvent
    Send   = LibCUI::COMPOSER_SEND
    Stop   = LibCUI::COMPOSER_STOP
    Attach = LibCUI::COMPOSER_ATTACH
    Remove = LibCUI::COMPOSER_REMOVE
    Model  = LibCUI::COMPOSER_MODEL
    Record = LibCUI::COMPOSER_RECORD
    Cancel = LibCUI::COMPOSER_CANCEL
    Voice  = LibCUI::COMPOSER_VOICE
  end

  # The result of `Frame#chat_composer`: its *events*, the index of the attachment
  # to remove and the index of the chosen model.
  record ComposerResult, events : ComposerEvent, removed : Int32?, model : Int32 do
    # The message was sent. Take it from the buffer, then clear that.
    def send? : Bool
      events.send?
    end

    # The answer should stop.
    def stop? : Bool
      events.stop?
    end

    # Files should be attached.
    def attach? : Bool
      events.attach?
    end

    # A recording should start.
    def record? : Bool
      events.record?
    end

    # The recording was thrown away.
    def cancel? : Bool
      events.cancel?
    end

    # The recording was sent.
    def voice? : Bool
      events.voice?
    end
  end
end

class CUI::Frame
  # The thoughts of a model, given by the block. It is open while *thinking*, then
  # folds. The block runs while any of it shows.
  def reasoning(id : String, *, thinking : Bool = false, elapsed : Time::Span = Time::Span.zero,
                title : String? = nil, &) : Nil
    opts = LibCUI::ReasoningOpts.new(thinking: thinking, seconds: elapsed.total_seconds.to_f32)
    opts.title = cstr(title)
    return unless LibCUI.reasoning_begin(self, id, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.reasoning_end(self)
    end
  end

  # A row for the use of a tool, which opens to show its *input* and *output*.
  def tool_call(id : String, name : String, status : TaskStatus = :pending, *,
                detail : String? = nil, input : String? = nil, output : String? = nil,
                icon : Icon | String? = nil, elapsed : Time::Span = Time::Span.zero) : Nil
    opts = LibCUI::ToolCallOpts.new(status: status, seconds: elapsed.total_seconds.to_f32)
    opts.icon = glyph(icon)
    opts.detail = cstr(detail)
    opts.input = cstr(input)
    opts.output = cstr(output)
    LibCUI.tool_call_ex(self, id, name, pointerof(opts))
  end

  # The steps of an agent with their progress. Returns the index of a clicked one.
  def agent_plan(id : String, steps : Array(PlanStep), *, title : String? = nil) : Int32?
    entries = kept(steps.map do |step|
      LibCUI::PlanStep.new(title: cstr(step.title), detail: cstr(step.detail), status: step.status)
    end)
    opts = LibCUI::AgentPlanOpts.new
    opts.title = cstr(title)
    found LibCUI.agent_plan_ex(self, id, entries, steps.size, pointerof(opts))
  end

  # A pill that says what an agent does right now, and for how long.
  def agent_status(content : String, status : TaskStatus = :running, *, icon : Icon | String? = nil,
                   elapsed : Time::Span = Time::Span.zero) : Nil
    opts = LibCUI::AgentStatusOpts.new(status: status, seconds: elapsed.total_seconds.to_f32)
    opts.icon = glyph(icon)
    LibCUI.agent_status_ex(self, content, pointerof(opts))
  end

  # Cards for the documents of an answer. Returns the index of a clicked one.
  def source_list(id : String, sources : Array(Source)) : Int32?
    found LibCUI.source_list(self, id, kept(sources.map { |source| native_source(source) }), sources.size)
  end

  # A small *number* in a text, with the card of its source on hover. Returns true
  # when clicked.
  activatable def citation(number : Int32, source : Source) : Bool
    LibCUI.citation(self, number, kept([native_source(source)]))
  end

  private def native_source(source : Source) : LibCUI::Source
    LibCUI::Source.new(title: cstr(source.title), url: cstr(source.url), snippet: cstr(source.snippet))
  end

  # A ring for how much of the context of a model is in use. *parts* pairs what
  # fills it with amounts, for the card that shows on hover.
  def context_meter(id : String, used : Number, limit : Number, *, parts : Enumerable? = nil,
                    colors : Enumerable? = nil, unit : String? = nil) : Nil
    raise ArgumentError.new("Expected a positive limit") unless limit > 0
    opts = LibCUI::ContextOpts.new
    opts.unit = cstr(unit)
    if parts
      entries = shares(parts, colors)
      opts.parts = kept(entries)
      opts.part_count = entries.size
    end
    LibCUI.context_meter_ex(self, id, used.to_f32, limit.to_f32, pointerof(opts))
  end

  # Buttons under an answer. The first one copies *copy*, when given.
  #
  # ```
  # result = ui.response_actions("actions", vote, copy: answer)
  # vote = result.vote
  # ask_again if result.regenerate
  # ```
  def response_actions(id : String, vote : Vote = :none, *, copy : String? = nil,
                       regenerate : Bool = true, share : Bool = true) : ResponseResult
    value = vote.value
    opts = LibCUI::ResponseActionsOpts.new(vote: pointerof(value), no_regenerate: !regenerate, no_share: !share)
    opts.copy_text = cstr(copy)
    events = LibCUI.response_actions_ex(self, id, pointerof(opts))
    ResponseResult.new(Vote.new(value), copied: events.bits_set?(LibCUI::RESPONSE_COPY),
      regenerate: events.bits_set?(LibCUI::RESPONSE_REGENERATE), share: events.bits_set?(LibCUI::RESPONSE_SHARE))
  end

  # Cards to start a conversation with. Returns the index of a clicked one.
  def prompt_suggestions(id : String, items : Array(PromptSuggestion), *, columns : Int32 = 2) : Int32?
    raise ArgumentError.new("Expected at least one column") unless columns > 0
    entries = kept(items.map do |item|
      LibCUI::PromptSuggestion.new(icon: glyph(item.icon), title: cstr(item.title), detail: cstr(item.detail))
    end)
    opts = LibCUI::PromptSuggestionsOpts.new(columns: columns)
    found LibCUI.prompt_suggestions_ex(self, id, entries, items.size, pointerof(opts))
  end

  # A button that opens a list of models. Returns the index to keep for the next
  # frame. The list opens above the button by default, which CUI also does for
  # `Placement::BottomStart`.
  def model_picker(id : String, models : Array(AssistantModel), selected : Int32, *,
                   ghost : Bool = false, placement : Placement = :top_start) : Int32
    check_choice(models, selected)
    opts = LibCUI::ModelPickerOpts.new(ghost: ghost, placement: placement)
    LibCUI.model_picker_ex(self, id, native_models(models), models.size, pointerof(selected), pointerof(opts))
    note_picker(id, :model)
    selected
  end

  private def native_models(models : Array(AssistantModel)) : LibCUI::Model*
    kept(models.map do |model|
      LibCUI::Model.new(name: cstr(model.name), detail: cstr(model.detail), badge: cstr(model.badge),
        icon: glyph(model.icon))
    end)
  end

  # A field to write a message in, which grows up to *max_lines*. Enter sends it,
  # and Shift+Enter starts a line. While *busy*, its button stops the answer.
  #
  # *microphone* adds a button to record. While *recording* is given, the time so
  # far, it shows *levels* from 0 to 1 instead of the text. It records nothing
  # itself.
  #
  # ```
  # result = ui.chat_composer("message", draft, busy: answering)
  # if result.send?
  #   ask(draft.value)
  #   draft.clear
  # end
  # ```
  def chat_composer(id : String, buffer : TextBuffer, *, placeholder : String? = nil,
                    busy : Bool = false, attachments : Array(String)? = nil,
                    models : Array(AssistantModel)? = nil, model : Int32 = 0, max_lines : Int32 = 8,
                    microphone : Bool = false, recording : Time::Span? = nil,
                    levels : Enumerable? = nil, width : Size | Number? = nil) : ComposerResult
    removed = -1
    opts = LibCUI::ComposerOpts.new(busy: busy, removed: pointerof(removed), max_lines: positive(max_lines),
      width: extent(width), mic: microphone, recording: !recording.nil?)
    opts.placeholder = cstr(placeholder)
    opts.record_seconds = recording.total_seconds.to_f32 if recording
    if attachments
      opts.attachments = kept_labels(attachments)
      opts.attachment_count = attachments.size
    end
    if models
      check_choice(models, model)
      opts.models = native_models(models)
      opts.model_count = models.size
      opts.model = pointerof(model)
    end
    if levels
      loudness = floats(levels)
      opts.levels = kept(loudness)
      opts.level_count = loudness.size
    end
    flags = LibCUI.chat_composer_ex(self, id, buffer, LibC::SizeT.new(buffer.capacity + 1), pointerof(opts))
    events = ComposerEvent.new(flags)
    ComposerResult.new(events, events.remove? ? found(removed) : nil, model)
  end
end
