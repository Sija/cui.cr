require "./spec_helper"

describe CUI::LogBuffer do
  it "keeps the newest lines" do
    log = CUI::LogBuffer.new(lines: 2)
    log.append("one")
    log.append("two", :warn, Time.utc(2026, 1, 1, 0, 1))
    log.append("three é", :error)
    {log.size, log.total, log.count(:error), log.count(:info)}.should eq({2, 3, 1, 0})
    log[0].should eq(CUI::LogEntry.new(:warn, 60.0, "two"))
    log[1].text.should eq("three é")
    expect_raises(IndexError) { log[2] }
    log.clear
    log.size.should eq(0)
  end
end

describe CUI::TerminalBuffer do
  it "is written to like any IO" do
    output = CUI::TerminalBuffer.new
    output << "\e[31mred\e[0m\n"
    output.print("two\nthree")
    output.line_count.should eq(3)
    expect_raises(IO::Error) { output.gets }
    output.clear
    output.line_count.should be <= 1
  end
end

describe CUI::Frame do
  it "shows a log" do
    log = CUI::LogBuffer.new
    log.append("Hello")
    stage = Stage.open(&.log_view("log", log, timestamps: true))
    stage.draw
    log.size.should eq(1)
  end

  it "takes commands" do
    output = CUI::TerminalBuffer.new
    commands = [] of String
    stage = Stage.open(600, 400) do |ui|
      result = ui.terminal("shell", output, prompt: "> ", height: 300)
      result.command.try { |command| commands << command }
      result.interrupt.should be_false
    end
    stage.click(300, 150)
    stage.type("ls")
    stage.press(:enter)
    commands.should eq(["ls"])
    output.line_count.should be > 0
  end

  it "shows emoji" do
    memory = CUI::EmojiMemory.new("😀", tone: 2)
    stage = Stage.open(500, 500) do |ui|
      ui.emoji("😀", 24)
      ui.emoji_picker("emoji", memory, height: 200).should be_nil
      ui.canvas("face", 20, 20) { |canvas, area| canvas.emoji("😀", area) }
    end
    stage.draw
    memory.tone.should eq(2)
    memory.recent.value.should eq("😀")
    stage.ctx.frame do |ui|
      ui.emoji?("😀").should be_true if ui.load_system_emoji_font
      expect_raises(CUI::Error) { ui.load_emoji_font("missing.ttf") }
      expect_raises(CUI::Error) { ui.load_emoji_font(Bytes[1, 2, 3]) }
    end
    expect_raises(ArgumentError) { CUI::EmojiMemory.new(tone: 6) }
  end

  it "selects and edits bytes" do
    data = Bytes.new(64, &.to_u8)
    selected = nil.as(Range(Int64, Int64)?)
    edited = nil
    stage = Stage.open(700, 300) do |ui|
      result = ui.hex_view("hex", data, selected, editable: true, base: 0x8000,
        marks: [CUI::HexMark.new(0, 8, :info, "Header")])
      selected = result.selected
      edited ||= result.edited
    end
    stage.draw
    selected.should be_nil
    stage.click(200, 80)
    first = selected.should_not be_nil
    first.size.should eq(1)
    stage.type("ff")
    data[first.begin].should eq(0xff)
    edited.should eq(first)
    stage.ctx.frame(&.hex_view_goto("hex", 40))
    stage.draw 3
    selected.should eq(40_i64..40_i64)
    expect_raises(ArgumentError) { stage.ctx.frame(&.hex_view("bad", data, 60..70)) }
  end

  it "selects a span" do
    profile = CUI::Profile.new([
      CUI::Span.new("inner", 0.2, 0.4, depth: 1),
      CUI::Span.new("outer", 0.0, 1.0),
    ])
    profile.spans.map(&.name).should eq(%w[outer inner])
    view = CUI::FlameView.new
    selected = nil.as(Int32?)
    hovered = time = area = nil
    stage = Stage.open(700, 300) do |ui|
      result = ui.flame_graph("flame", profile, view, selected, colors: [CUI::Color.rgb(0xff0000)],
        epoch: Time.utc(2026, 1, 1))
      selected, hovered, time = result.selected, result.hovered, result.time
      area = ui.flame_span_rect(ui.last_id, profile, 1)
    end
    stage.draw
    span = area.should_not be_nil
    stage.click(span)
    selected.should eq(1)
    hovered.should eq(1)
    time.should_not be_nil
    view.range = 0.6..0.8
    stage.draw
    view.range.should eq(0.6..0.8)
    area.should be_nil
  end
end
