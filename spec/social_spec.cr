require "./spec_helper"

describe CUI::Frame do
  it "shows a conversation" do
    results = [] of CUI::MarkdownResult?
    Stage.open do |ui|
      ui.chat_divider("Today")
      results << ui.chat_message("Hi", author: "Ada", time: "9:41", last_in_group: true)
      results << ui.chat_message("**Hello**", mine: true, status: "Read", markdown: true)
      ui.typing_indicator("Ada")
      ui.presence("here", [CUI::PresenceUser.new("Ada", :accent), CUI::PresenceUser.new("Bo", idle: true)])
      ui.counter("sales", 1234, format: "$%.0f", group_thousands: true)
      ui.ticker("tick", [CUI::TickerItem.new("Churn", "1.7%", -0.6, lower_is_better: true)])
      GC.collect
    end.draw
    results[0].should be_nil
    results[1].should_not be_nil
  end

  it "likes and replies to a comment" do
    liked, likes, replies = false, 2, 0
    stage = Stage.open do |ui|
      result = ui.comment("c1", "Ada", "Looks good.", liked: liked, likes: likes, badge: "Author")
      liked, likes = result.liked, result.likes
      replies += 1 if result.reply
    end
    stage.press(:tab)
    stage.press(:enter)
    {liked, likes}.should eq({true, 3})
    stage.press(:tab)
    stage.press(:enter)
    replies.should eq(1)
  end

  it "pages a carousel" do
    slide = 0
    drawn = [] of Int32
    stage = Stage.open(400, 300) do |ui|
      drawn.clear
      slide = ui.carousel("tour", 3, slide, height: 200) { |index| drawn << index }
    end
    drawn.should eq([0, 1, 2])
    stage.drag({300, 100}, {60, 100})
    stage.draw
    slide.should eq(1)
    expect_raises(ArgumentError) { stage.ctx.frame(&.carousel("bad", 2, 2) { }) }
  end

  it "flicks a card away" do
    sides = [] of CUI::Side
    stage = Stage.open(400, 300) do |ui|
      side = ui.card_stack("deck", 3, width: 260, height: 200) { |depth| ui.text(depth.to_s) }
      sides << side if side
    end
    stage.drag({130, 100}, {390, 100})
    stage.draw
    sides.should eq([CUI::Side::Right])
  end

  it "compares images" do
    position = 0.5_f32
    images = [] of CUI::Image
    stage = Stage.open(400, 300) do |ui|
      2.times { images << ui.create_image(CUI::Bitmap.new(4, 2)) } if images.empty?
      position = ui.image_compare("cmp", images[0], images[1], position, width: 400, height: 200)
    end
    position.should eq(0.5_f32)
    stage.drag({200, 100}, {100, 100})
    position.should be_close(0.25, 0.05)
  end

  it "builds only the cards in view" do
    depths = [] of Int32
    CUI::Context.new(600, 400).frame do |ui|
      ui.card_stack("deck", 1000, visible: 2) { |depth| depths << depth }
      ui.card_stack("short", 1) { |depth| depths << depth }
      ui.card_stack("none", 0) { |depth| depths << depth }
    end
    depths.should eq([0, 1, 2, 0])
  end

  it "copies a message before the frame ends" do
    before, after = {false, true}.map do |change|
      ctx = CUI::Context.new(400, 200)
      4.times do
        ctx.frame do |ui|
          text = String.new("Fine `too`".to_slice)
          ui.chat_message(text, markdown: true)
          text.to_unsafe.map!(text.bytesize) { 'x'.ord.to_u8 } if change
        end
      end
      ctx.pixels
    end
    (before == after).should be_true
  end

  it "rejects the body font, which CUI takes for its default" do
    CUI::Context.new.frame do |ui|
      expect_raises(ArgumentError) { ui.counter("sales", 1, font: :body) }
      expect_raises(ArgumentError) { ui.inline_edit("name", CUI::TextBuffer.new, font: :body) }
    end
  end
end
