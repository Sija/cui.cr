require "./spec_helper"

describe CUI::Frame do
  it "edits and submits a decorated field" do
    buffer = CUI::TextBuffer.new
    events = [] of CUI::Edit
    rect = CUI::Rect.new
    stage = Stage.open do |ui|
      edit = ui.input("email", buffer, label: "Email", placeholder: "you@example.com", icon: :mail,
        prefix: "@", suffix: ".com", size: :lg, width: 300, clearable: true, hint: "Work address")
      events << edit unless edit.none?
      rect = ui.last_rect
    end
    stage.click(rect)
    stage.type("ada")
    stage.press(:enter)
    buffer.to_s.should eq("ada")
    events.any?(&.focused?).should be_true
    events.any?(&.changed?).should be_true
    events.any?(&.submitted?).should be_true
  end

  it "draws an error in place of the hint" do
    CUI::Context.open(300, 100) do |ctx|
      draw = ->(hint : String?, error : String?) do
        buffer = CUI::TextBuffer.new
        60.times { ctx.frame(&.input("field", buffer, hint: hint, error: error)) }
        ctx.pixels
      end
      draw.call("Hint", "Error").should eq(draw.call(nil, "Error"))
      draw.call("Hint", nil).should_not eq(draw.call(nil, "Error"))
    end
  end

  it "draws a badge in every kind of text field" do
    text = CUI::TextBuffer.new
    {% for kind in %w[input search textarea] %}
      plain, neutral, success = [{nil, CUI::Tone::Neutral}, {"New", CUI::Tone::Neutral}, {"New", CUI::Tone::Success}].map do |badge, tone|
        stage = Stage.open(300, 150, &.{{ kind.id }}("field", text, badge: badge, badge_tone: tone))
        stage.ctx.pixels
      end
      neutral.should_not eq(plain)
      success.should_not eq(neutral)
    {% end %}
  end

  it "keeps a copy of the placeholder until the frame ends" do
    text = CUI::TextBuffer.new
    {% for kind in %w[input search textarea] %}
      kept, overwritten = [false, true].map do |overwrite|
        stage = Stage.open(300, 150) do |ui|
          placeholder = "Project " * 2
          ui.{{ kind.id }}("field", text, placeholder: placeholder)
          # As if the garbage collector had freed the string for another one.
          placeholder.to_unsafe.map!(placeholder.bytesize) { 'x'.ord.to_u8 } if overwrite
        end
        stage.ctx.pixels
      end
      overwritten.should eq(kept)
    {% end %}
  end

  it "leaves read-only and disabled fields alone" do
    fixed, off = CUI::TextBuffer.new("a"), CUI::TextBuffer.new("b")
    rects = [] of CUI::Rect
    stage = Stage.open do |ui|
      rects.clear
      ui.input("fixed", fixed, read_only: true)
      rects << ui.last_rect
      ui.input("off", off, disabled: true)
      rects << ui.last_rect
    end
    rects.each do |rect|
      stage.click(rect)
      stage.type("x")
    end
    fixed.value.should eq("a")
    off.value.should eq("b")
  end

  it "searches and writes several lines" do
    query, notes = CUI::TextBuffer.new, CUI::TextBuffer.new
    stage = Stage.open do |ui|
      ui.focus("notes") if ui.frame_count == 2
      ui.search("query", query, placeholder: "Search", size: :sm, width: 200)
      ui.textarea("notes", notes, label: "Notes", height: 120, error: "Too short")
      ui.textarea("rest", CUI::TextBuffer.new, fill: true)
    end
    stage.type("a")
    stage.press(:enter)
    stage.type("b")
    notes.value.should eq("a\nb")
    query.value.should be_empty
    expect_raises(ArgumentError) { stage.ctx.frame(&.textarea("bad", notes, height: 0)) }
  end

  it "steps numbers in their own type and within bounds" do
    count, ratio, open = 9_u8, 0.5, 5
    stage = Stage.open do |ui|
      ui.focus("count") if ui.frame_count == 2
      count = ui.number("count", count, 0..10, label: "Count", suffix: "px", width: 120)
      ratio = ui.number("ratio", ratio, 0.0..1.0, step: 0.1, decimals: 1)
      open = ui.number("open", open, 0..)
    end
    typeof(count).should eq(UInt8)
    typeof(ratio).should eq(Float64)
    3.times { stage.press(:up) }
    count.should eq(10)
    {ratio, open}.should eq({0.5, 5})
    stage.ctx.frame do |ui|
      ui.number("fraction", 5, 0..2.7).should eq(2)
      ui.number("max", Int64::MAX).should eq(Int64::MAX)
      expect_raises(ArgumentError) { ui.number("bad", 1, 0...5) }
      expect_raises(ArgumentError) { ui.number("bad", 1, 5..0) }
      expect_raises(ArgumentError) { ui.number("bad", 1, step: 0) }
    end
  end

  it "steps an integer without bounds" do
    value = 5
    stage = Stage.open do |ui|
      ui.focus("value") if ui.frame_count == 2
      value = ui.number("value", value, step: 5)
    end
    2.times { stage.press(:down) }
    value.should eq(-5)
  end

  it "adds and removes tags" do
    tags = %w[red]
    rect = CUI::Rect.new
    stage = Stage.open do |ui|
      ui.box(id: "area", width: 300) { tags = ui.tag_input("tags", tags, label: "Tags", placeholder: "Add", max: 5) }
      rect = ui.rect("area")
    end
    stage.click(rect.x + rect.w - 20, rect.y + rect.h - 15)
    stage.type("green")
    stage.press(:enter)
    tags.should eq(%w[red green])
    stage.press(:backspace)
    tags.should eq(%w[red])
    stage.ctx.frame do |ui|
      ui.tag_input("same", tags).should be(tags)
      expect_raises(ArgumentError) { ui.tag_input("bad", ["a,b"]) }
      expect_raises(ArgumentError) { ui.tag_input("bad", [" "]) }
    end
  end

  it "completes a one-time code once" do
    code = CUI::TextBuffer.new(capacity: 6)
    completed = 0
    rect = CUI::Rect.new
    stage = Stage.open do |ui|
      completed += 1 if ui.one_time_code("code", code)
      rect = ui.last_rect
    end
    stage.click(20, 20)
    stage.type("123456")
    stage.draw
    code.value.should eq("123456")
    completed.should eq(1)
    expect_raises(ArgumentError) { stage.ctx.frame(&.one_time_code("bad", code, 7)) }
  end

  it "scores passwords and keeps an unpicked color" do
    CUI::Context.open do |ctx|
      ctx.frame do |ui|
        ui.password_strength("").should eq(0)
        ui.password_strength(CUI::TextBuffer.new("Tr0ub4dor&3xtra!")).should eq(4)
        color = CUI::Color.new(1, 2, 3, 4)
        ui.color_picker("color", color).should eq(color)
      end
    end
  end

  it "takes a typed hex color" do
    color = CUI::Color.new(0x77, 0x47, 0xff, 100)
    stage = Stage.open(400, 400) { |ui| color = ui.color_picker("brand", color) }
    stage.press(:tab)
    stage.press(:enter)
    stage.draw
    # The field of the open picker comes next and selects its text.
    stage.press(:tab)
    stage.draw 2
    stage.type("#0f9d58")
    color.should eq(CUI::Color.new(0x0f, 0x9d, 0x58, 100))
    stage.press(:enter)
    stage.draw 2
    stage.type("#f80")
    color.should eq(CUI::Color.new(0x0f, 0x9d, 0x58, 100))
    stage.press(:enter)
    color.should eq(CUI::Color.new(0xff, 0x88, 0x00, 100))
  end

  it "picks a day in the time zone of the date" do
    zone = Time::Location.fixed("Test", 3600)
    date = Time.local(2024, 5, 15, 13, 30, location: zone)
    original = date
    stage = Stage.open(400, 400) do |ui|
      picked = ui.calendar("day", date)
      date = picked if picked
    end
    date.should eq(original)
    stage.click(130, 200)
    date.should_not eq(original)
    {date.year, date.month, date.hour, date.location}.should eq({2024, 5, 0, zone})
    stage.ctx.frame do |ui|
      ui.date_picker("due", nil, label: "Due", placeholder: "Pick a day", width: 200).should be_nil
      ui.date_picker("set", original).should eq(original)
    end
  end

  it "picks a day whose midnight the clock skips" do
    zone = Time::Location.load("America/Santiago")
    first = Time.local(2026, 9, 6, 1, location: zone)
    date = Time.local(2026, 9, 15, location: zone).as(Time?)
    range = (Time.local(2026, 9, 15, location: zone)..Time.local(2026, 9, 16, location: zone)).as(Range(Time, Time)?)
    # The last cell of the first week, which starts on a Monday.
    stage = Stage.open(400, 400) { |ui| date = ui.calendar("day", date) }
    stage.click(233, 82)
    date.should eq(first)
    stage = Stage.open(400, 400) { |ui| range = ui.range_calendar("days", range) }
    stage.click(233, 82)
    range.should eq(first..first)
  end
end
