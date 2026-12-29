require "./spec_helper"

describe CUI::Frame do
  it "animates text" do
    done = false
    stage = Stage.open do |ui|
      ui.shimmer_text("Thinking")
      done = ui.typewriter("type", "Hello there", speed: 20, caret: true)
      ui.text_reveal("reveal", "One two", delay: 0.1.seconds)
      ui.word_rotate("rotate", %w[fast small], interval: 1.second)
      ui.number_roll("roll", "$64,210")
      ui.gradient_text("Gradient", from: :accent, to: CUI::Color.rgb(0xff0000), animate: true)
      ui.loader(:orbit)
      ui.waveform("static", [0.2, 0.8])
      GC.collect
    end
    done.should be_false
    stage.draw 120
    done.should be_true
    expect_raises(ArgumentError) { stage.ctx.frame(&.word_rotate("bad", %w[a], interval: 0.seconds)) }
  end

  it "runs the blocks of a spotlight and a dock" do
    opened = 0
    item = CUI::Rect.new
    stage = Stage.open do |ui|
      ui.spotlight("card", pad: 10, beam: true) { ui.text("Lit") }
      ui.dock("apps") do
        ui.dock_item(CUI::Icon::Mail, "Mail", badge: 3, running: true) { opened += 1 }
        item = ui.last_rect
        ui.dock_separator
        ui.dock_item(CUI::Icon::Search, "Find").should be_false
      end
    end
    stage.draw
    stage.click(item)
    opened.should eq(1)
  end

  it "changes tabs and tiles" do
    tab, on = 0, false
    stage = Stage.open(400, 300) do |ui|
      tab = ui.tab_bar("tabs", [CUI::TabBarItem.new(CUI::Icon::Mail, "Mail", 2), CUI::TabBarItem.new(CUI::Icon::Search, "Find")], tab)
      on = ui.control_tile("Wi-Fi", on, icon: CUI::Icon::Mail, detail: "Home")
    end
    stage.click(300, 25)
    tab.should eq(1)
    stage.click(40, 100)
    on.should be_true
  end

  it "seeks in a waveform" do
    progress = 0_f32
    stage = Stage.open(400, 100) do |ui|
      progress = ui.waveform("wave", Array.new(50, 0.5), progress, width: 400, height: 60)
    end
    stage.click(200, 30)
    progress.should be_close(0.5, 0.02)
  end

  it "controls a player" do
    playing, position, skipped = false, 10.seconds, 0
    track = CUI::Track.new("Song", "Band", 200.seconds)
    stage = Stage.open(400, 300) do |ui|
      playback = ui.now_playing("player", track, playing, position)
      playing, position = playback.playing, playback.position
      skipped += playback.skip
    end
    position.should eq(10.seconds)
    stage.click(282, 47)
    playing.should be_true
    stage.click(329, 47)
    skipped.should eq(1)
    stage.click(180, 100)
    position.should be_close(100.seconds, 5.seconds)
  end
end
