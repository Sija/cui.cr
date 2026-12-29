require "./spec_helper"

describe CUI::Frame do
  it "shows and seeks a voice" do
    progress = 0_f32
    owners = [CUI::VoiceOwner::You, CUI::VoiceOwner::Reply]
    stage = Stage.open(400, 200) do |ui|
      progress = ui.voice_wave("clip", Array.new(50, 0.5), progress, width: 400)
      ui.voice_wave("live", [0.5, CUI::VOICE_SILENT], owners: owners)
      GC.collect
    end
    stage.click(200, 20)
    progress.should be_close(0.5, 0.05)
    expect_raises(ArgumentError) { stage.ctx.frame(&.voice_wave("bad", [0.5], owners: owners)) }
  end

  it "plays a note" do
    note = CUI::VoiceNote.new([0.5_f32, 0.8_f32], 10.seconds)
    stage = Stage.open(400, 200) { |ui| note = ui.voice_note("note", note, mine: true) }
    stage.press(:tab)
    stage.press(:enter)
    note.playing.should be_true
    note.position.should eq(0.seconds)
    note.speed.should eq(1)
  end

  it "mutes and ends a session" do
    muted, ended = false, false
    stage = Stage.open(400, 400) do |ui|
      session = ui.voice_session("talk", :listening, [0.5, 0.2], muted, transcript: "Hello", upcoming: "there")
      muted = session.muted
      ended ||= session.ended
    end
    stage.press(:tab)
    stage.press(:enter)
    {muted, ended}.should eq({true, false})
    stage.press(:tab)
    stage.press(:enter)
    ended.should be_true
  end
end

describe CUI do
  it "resamples a voice" do
    CUI.resample_voice([0.1, 0.9, 0.2, 0.3], 2).should eq([0.9_f32, 0.3_f32])
  end
end
