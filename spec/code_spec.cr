require "./spec_helper"

describe CUI::Frame do
  it "reports markdown links and tasks" do
    notes = "- [ ] Ship it\n\n[Docs](https://example.com)\n"
    links = [] of String
    height = 0_f32
    stage = Stage.open(300, 200) do |ui|
      result = ui.markdown("notes", notes)
      height = result.height
      result.link.try { |url| links << url }
      result.task.try do |task|
        task.line.should eq(1)
        notes = task.apply(notes)
      end
    end
    height.should be > 0
    stage.press(:tab)
    stage.press(:space)
    notes.should start_with("- [x] Ship it")
    stage.press(:tab)
    stage.press(:enter)
    links.should eq(["https://example.com"])
  end

  it "applies a markdown task only to a box" do
    task = CUI::MarkdownTask.new(1, 3, true)
    task.apply("- [ ] ą").should eq("- [x] ą")
    task.apply("plain text").should eq("plain text")
    task.apply("").should eq("")
    buffer = CUI::TextBuffer.new("- [ ] a")
    task.apply(buffer)
    buffer.value.should eq("- [x] a")
  end

  it "shows code and JSON" do
    valid = [] of Bool
    selection = nil
    Stage.open do |ui|
      valid.clear
      ui.code_block("code", "a = 1\nb = 2\n", language: "python", title: "a.py", line_numbers: true, highlight: 1..2)
      ui.code_block("one", "x", highlight: 1, header: false)
      ui.column(id: "tree", width: 400) { valid << ui.json_view("json", %({"name": "Ada"})) }
      valid << ui.json_view("bad", "{")
      selection = ui.json_selection("json")
    end
    valid.should eq([true, false])
    selection.should be_nil
  end

  it "edits code" do
    code = CUI::TextBuffer.new("one\ntwo\n", capacity: 9)
    edit = nil.as(CUI::CodeEdit?)
    refused = false
    stage = Stage.open do |ui|
      edit = current = ui.code_editor("code", code, language: "c", autofocus: true,
        marks: [CUI::TextMark.new(0, 3)])
      refused ||= current.refused?
    end
    stage.ctx.frame { |ui| ui.code_editor_goto("code", 2, 1); ui.code_editor("code", code) }
    stage.draw 2
    edit.should_not(be_nil).line.should eq(2)
    stage.type("x")
    code.value.should eq("one\nxtwo\n")
    stage.type("yz")
    refused.should be_true
    code.value.should eq("one\nxtwo\n")
  end

  it "highlights markup" do
    plain, html = {"text", "html"}.map do |language|
      Stage.open(300, 100) { |ui| ui.code_block("code", %(<a href="x">y</a>), language: language, header: false) }.ctx.pixels
    end
    (plain == html).should be_false
  end

  it "edits rich text" do
    html = CUI::TextBuffer.new("<p>one <strong>two</strong></p>", capacity: 60)
    edit = nil.as(CUI::RichEdit?)
    changed = refused = false
    stage = Stage.open do |ui|
      edit = current = ui.rich_editor("doc", html, autofocus: true)
      changed ||= current.changed?
      refused ||= current.refused?
    end
    current = edit.should_not be_nil
    {current.block_count, current.word_count, current.char_count}.should eq({1, 2, 7})
    current.length.should eq(html.value.bytesize)
    current.focused?.should be_true
    {changed, current.source_mode?, current.unsupported?}.should eq({false, false, false})

    stage.type("x")
    changed.should be_true
    html.value.should contain("xone <strong>two</strong>")
    before = html.value
    stage.type("y" * 60)
    refused.should be_true
    html.value.should eq(before)

    html.value = "<p>a</p><table></table>"
    stage.draw 2
    edit.should_not(be_nil).unsupported?.should be_true
  end

  it "knows where the links in markdown are" do
    places = [] of CUI::Rect
    clicked = nil.as(String?)
    stage = Stage.open(300, 200) do |ui|
      result = ui.markdown("text", "A [link](#first)\n\n[another](#second)")
      result.link.try { |url| clicked = url }
      places = Array.new(3) { |index| ui.markdown_link_rect("text", index) }
      ui.markdown_link_rect(ui.id("text"), 0).should eq(places[0])
    end
    first, second, none = places
    first.x.should be > second.x
    first.y.should be < second.y
    none.w.should eq(0)
    stage.click(second)
    clicked.should eq("#second")
  end

  it "reports the links of rich text" do
    html = CUI::TextBuffer.new(%(<p><a href="https://example.com">#{"link " * 20}</a></p>))
    links = [] of String
    area = CUI::Rect.new
    stage = Stage.open(400, 300) do |ui|
      ui.rich_editor("doc", html, read_only: true, toolbar: false).link.try { |url| links << url }
      area = ui.last_rect
    end
    stage.click(area.x + 40, area.y + 24)
    links.should eq(["https://example.com"])
  end

  it "shows the source of rich text" do
    html = CUI::TextBuffer.new("<p>a</p>")
    edit = nil.as(CUI::RichEdit?)
    Stage.open do |ui|
      edit = ui.rich_editor("doc", html, show_source: true, fill: true, bold_font: :display)
    end
    edit.should_not(be_nil).source_mode?.should be_true
  end

  it "compares texts" do
    current = nil.as(Int32?)
    result = nil.as(CUI::DiffResult?)
    stage = Stage.open do |ui|
      shown = ui.diff_view("diff", "a\nb\nc\n", "a\nx\nc\nd\n", current: current, old_title: "Old", new_title: "New")
      current = shown.current
      result = shown
    end
    shown = result.should_not be_nil
    {shown.added, shown.removed, shown.changes, shown.current}.should eq({2, 1, 2, nil})
    current = 1
    stage.draw
    current.should eq(1)
  end
end

describe CUI do
  it "lists the hunks of a diff" do
    hunks = CUI.diff("a\nb\nc\n", "a\nx\nc\nd\n")
    hunks.map { |hunk| {hunk.old_start, hunk.old_count, hunk.new_start, hunk.new_count} }
      .should eq([{1, 1, 1, 1}, {3, 0, 3, 1}])
    CUI.diff("a\r\n", "a\n", ignore_eol: true).should be_empty
    CUI.diff("", "").should be_empty
  end

  it "shows small JSON with a huge limit" do
    CUI::Context.new.frame do |ui|
      ui.json_view("json", %([1, [2], {"a": null}]), max_nodes: Int32::MAX).should be_true
      ui.json_view("flat", "[1,2,3,4]", max_nodes: 5).should be_true
      ui.json_view("large", "[1,2,3,4]", max_nodes: 4).should be_false
      ui.json_view("one", "1", max_nodes: Int32::MAX).should be_true
      ui.json_view("empty", "", max_nodes: Int32::MAX).should be_false
    end
  end

  it "rejects what the widgets cannot show" do
    CUI::Context.new.frame do |ui|
      expect_raises(ArgumentError) { ui.json_view("json", "{}", depth: 0) }
      expect_raises(ArgumentError) { ui.rich_editor("doc", CUI::TextBuffer.new, height: 0) }
      expect_raises(ArgumentError) { ui.rich_editor("doc", CUI::TextBuffer.new, bold_font: :body) }
      expect_raises(ArgumentError) { ui.diff_view("diff", "a", "b", context: 0) }
    end
  end

  it "copies markdown before the frame ends" do
    before, after = {false, true}.map do |change|
      ctx = CUI::Context.new(400, 200)
      4.times do
        ctx.frame do |ui|
          text = CUI::TextBuffer.new("Hello **there**")
          ui.markdown("notes", text)
          text.value = "x" * 14 if change
        end
      end
      ctx.pixels
    end
    (before == after).should be_true
  end
end
