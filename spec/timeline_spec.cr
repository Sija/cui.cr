require "./spec_helper"

describe CUI::Frame do
  it "edits a timeline" do
    tracks = [
      CUI::TimelineTrack.new("Hero", icon: CUI::Icon::Mail),
      CUI::TimelineTrack.new("Turn", [CUI::CurveKey.new(0, 0), CUI::CurveKey.new(2, 30)], depth: 1),
      CUI::TimelineTrack.new("Film", clips: [CUI::TimelineClip.new("Intro", 1, 3)]),
    ]
    time, playing, current = 0_f32, false, nil.as(CUI::TimelineKey?)
    range = nil.as(Range(Float32, Float32)?)
    added = [] of CUI::TimelineKey
    stage = Stage.open(800, 300) do |ui|
      result = ui.timeline_editor("anim", tracks, time, 0..4, current: current, range: 1..3, fps: 24, toggles: true)
      time, current, range = result.time, result.current, result.range
      playing = !playing if result.play_toggled
      result.added.try { |key| added << key }
      GC.collect
    end
    stage.draw
    range.should eq(1_f32..3_f32)
    stage.click(500, 18)
    time.should be > 0
    stage.press(:space)
    playing.should be_true
    row = (30..120).step(6).find do |y|
      2.times { stage.click(500, y) }
      !added.empty?
    end
    row.should_not be_nil
    added[0].track.should eq(1)
    tracks[1].keys.size.should eq(3)
    tracks[1].selected_keys.should_not be_empty
    tracks[2].clips.map(&.name).should eq(["Intro"])
    current.should eq(added[0])
    expect_raises(ArgumentError) { stage.ctx.frame(&.timeline_editor("bad", tracks, 0, fps: 0)) }
  end
end
