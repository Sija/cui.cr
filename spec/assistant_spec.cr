require "./spec_helper"

describe CUI::Frame do
  it "shows the work of an agent" do
    thoughts = 0
    stage = Stage.open(600, 900) do |ui|
      ui.reasoning("why", thinking: true, elapsed: 3.seconds) do
        thoughts += 1
        ui.text("Because")
      end
      ui.tool_call("call", "read_file", :done, detail: "a.cr", input: %({"path": "a.cr"}), output: "ok", elapsed: 1.second)
      ui.agent_plan("plan", [CUI::PlanStep.new("Look", :done), CUI::PlanStep.new("Write", :running, "a.cr")], title: "Work")
      ui.agent_status("Reading", elapsed: 5.seconds)
      ui.context_meter("context", 90, 100, parts: {"Files" => 60, "Chat" => 30}, unit: "tokens")
      GC.collect
    end
    stage.draw
    thoughts.should be > 0
    expect_raises(ArgumentError) { stage.ctx.frame(&.context_meter("bad", 1, 0)) }
  end

  it "opens sources and suggestions" do
    source, cited, suggestion = nil, 0, nil
    rects = [] of CUI::Rect
    stage = Stage.open(600, 400) do |ui|
      doc = CUI::Source.new("https://example.com/a", "Example", "A snippet")
      source = ui.source_list("sources", [doc]) || source
      ui.citation(1, doc) { cited += 1 }
      rects = [ui.last_rect]
      suggestion = ui.prompt_suggestions("ideas", [CUI::PromptSuggestion.new("Plan", "a trip", CUI::Icon::Mail)]) || suggestion
    end
    stage.draw
    stage.click(60, 30)
    source.should eq(0)
    stage.click(rects[0])
    cited.should eq(1)
    stage.click(150, 110)
    suggestion.should eq(0)
  end

  it "votes on an answer" do
    vote, again = CUI::Vote::None, 0
    stage = Stage.open(600, 200) do |ui|
      result = ui.response_actions("actions", vote, copy: "Answer")
      vote = result.vote
      again += 1 if result.regenerate
    end
    5.times do
      stage.press(:tab)
      stage.press(:enter)
    end
    again.should eq(1)
    vote.should_not eq(CUI::Vote::None)
  end

  it "picks a model" do
    model = 0
    models = [CUI::AssistantModel.new("Small", badge: "New"), CUI::AssistantModel.new("Large", "Slower")]
    stage = Stage.open(600, 400) { |ui| model = ui.model_picker("model", models, model) }
    stage.click(20, 15)
    stage.draw
    stage.click(100, 100)
    model.should eq(1)
  end

  it "sends a message" do
    draft = CUI::TextBuffer.new
    sent = [] of String
    stage = Stage.open(600, 300) do |ui|
      result = ui.chat_composer("message", draft, attachments: %w[a.txt], microphone: true,
        models: [CUI::AssistantModel.new("Small")])
      result.stop?.should be_false
      result.attach?.should be_false
      result.record?.should be_false
      result.removed.should be_nil
      if result.send?
        sent << draft.value
        draft.clear
      end
    end
    5.times do
      stage.press(:tab)
      stage.type("Hi")
      break unless draft.empty?
    end
    stage.press(:enter)
    sent.should eq(["Hi"])
    draft.empty?.should be_true
  end

  it "cancels a recording" do
    cancelled = false
    recording = nil.as(Time::Span?)
    draft = CUI::TextBuffer.new
    stage = Stage.open(600, 300) do |ui|
      result = ui.chat_composer("message", draft, microphone: true, recording: recording, levels: [0.1, 0.9])
      cancelled ||= result.cancel?
      result.voice?.should be_false
    end
    recording = 2.seconds
    stage.draw
    6.times do
      stage.press(:tab)
      stage.press(:escape)
    end
    cancelled.should be_true
  end
end
