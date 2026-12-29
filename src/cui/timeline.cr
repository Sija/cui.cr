module CUI
  alias TimelineRuler = LibCUI::TimelineRuler

  # A stretch of media on a `TimelineTrack`, in seconds. *offset* is where it starts
  # in the media.
  record TimelineClip, name : String, start : Float32, finish : Float32, offset : Float32 = 0_f32,
    selected : Bool = false

  # A row of `Frame#timeline_editor`, which changes it. Keep the instance across
  # frames.
  #
  # Tracks with a greater *depth* belong to the one before them. In its *keys*, x is
  # the time in seconds. Without any it is a group or a track of *clips*, which take
  # no keys. Clips cannot overlap.
  class TimelineTrack
    property name : String
    property icon : Icon | String?
    property depth : Int32
    # A color of the theme's palette, from 1 to 6. 0 picks one.
    property color : Int32
    property? collapsed : Bool
    property? muted = false
    property? locked = false
    property keys : Array(CurveKey)
    # The indexes of the selected keys.
    property selected_keys = Set(Int32).new
    property clips : Array(TimelineClip)

    # Can a double click add keys?
    property? keyed : Bool

    def initialize(@name : String, keys : Array(CurveKey)? = nil, *,
                   @clips : Array(TimelineClip) = [] of TimelineClip, @icon : Icon | String? = nil,
                   @depth : Int32 = 0, @color : Int32 = 0, @collapsed : Bool = false)
      @keys = keys || [] of CurveKey
      @keyed = !keys.nil?
    end
  end

  # A key of `Frame#timeline_editor`: the indexes of its *track* and of the *key*.
  record TimelineKey, track : Int32, key : Int32

  # The state after `Frame#timeline_editor`. Keep *time*, *range* and *current*, the
  # key clicked last, for the next frame. *play_toggled* asks to start or stop.
  record TimelineResult, time : Float32, range : Range(Float32, Float32)?, current : TimelineKey?,
    changed : Bool, scrubbing : Bool, play_toggled : Bool, added : TimelineKey?, hovered : TimelineKey?
end

class CUI::Frame
  # Tracks of keys and clips over time, with a playhead at *time* in seconds. It
  # edits the tracks in place. Double click a row with keys to
  # add one.
  #
  # *range* is a part to play, with marks to drag. *toggles* adds buttons to mute and
  # lock tracks. Keys and clips snap to frames of *fps*, unless *free* is on.
  #
  # ```
  # result = ui.timeline_editor("animation", tracks, time, 0..4, fps: 24)
  # time = result.time
  # angle = CUI.curve_value(tracks[0].keys, time)
  # ```
  def timeline_editor(id : String, tracks : Array(TimelineTrack), time : Number, bounds : Range = 0..10, *,
                      current : TimelineKey? = nil, range : Range? = nil, fps : Number = 30,
                      ruler : TimelineRuler = :frames, toggles : Bool = false, free : Bool = false,
                      row_height : Number = 0, track_width : Number = 0,
                      width : Size | Number? = nil, height : Number = 0) : TimelineResult
    start, finish = slider_bounds(bounds)
    raise ArgumentError.new("Expected a positive frame rate") unless fps > 0
    rows = kept(tracks.map { |track| timeline_row(track) })
    playhead = time.to_f32
    track_index = current.try(&.track) || -1
    key_index = current.try(&.key) || -1
    opts = LibCUI::TimelineEditorOpts.new(start: start, end_: finish, fps: fps.to_f32, ruler: ruler.value,
      current_track: pointerof(track_index), current_key: pointerof(key_index), width: extent(width),
      height: height.to_f32, row_height: row_height.to_f32, track_width: track_width.to_f32,
      toggles: toggles, free_drag: free)
    first = last = 0_f32
    if range
      first, last = slider_bounds(range)
      opts.in_ = pointerof(first)
      opts.out_ = pointerof(last)
    end
    result = LibCUI.timeline_editor_ex(self, id, rows, tracks.size, pointerof(playhead), pointerof(opts))
    if result.changed || result.selection_changed
      tracks.each_with_index { |track, index| update_track(track, rows[index]) }
    end
    TimelineResult.new(playhead, range ? first..last : nil, timeline_key(track_index, key_index),
      result.changed, result.scrubbing, result.play_toggled,
      timeline_key(result.added_track, result.added_key), timeline_key(result.hovered_track, result.hovered_key))
  end

  # A double click adds one key, so there is room for it.
  private def timeline_row(track : TimelineTrack) : LibCUI::TimelineTrack
    raise ArgumentError.new("Expected a color from 0 to 6") unless 0 <= track.color <= 6
    capacity = track.keys.size + (track.keyed? ? 1 : 0)
    flags = Array.new(capacity) { |index| track.selected_keys.includes?(index) }
    clips = track.clips.map do |clip|
      LibCUI::TimelineClip.new(start: clip.start, end_: clip.finish, offset: clip.offset,
        name: cstr(clip.name), selected: clip.selected)
    end
    row = LibCUI::TimelineTrack.new(depth: track.depth, collapsed: track.collapsed?, muted: track.muted?,
      locked: track.locked?, color: track.color.to_u8, keys: roomy(track.keys.map(&.to_unsafe), capacity),
      key_count: track.keys.size, key_capacity: capacity, key_selected: kept(flags), clips: kept(clips),
      clip_count: clips.size)
    row.name = cstr(track.name)
    row.icon = glyph(track.icon)
    row
  end

  private def update_track(track : TimelineTrack, row : LibCUI::TimelineTrack) : Nil
    track.collapsed = row.collapsed
    track.muted = row.muted
    track.locked = row.locked
    track.keys = Array.new(row.key_count) { |index| CurveKey.new(row.keys[index]) }
    track.selected_keys = (0...row.key_count).select { |index| row.key_selected[index] }.to_set
    track.clips = Array.new(row.clip_count) do |index|
      clip = row.clips[index]
      TimelineClip.new(String.new(clip.name), clip.start, clip.end_, clip.offset, clip.selected)
    end
  end

  private def timeline_key(track : Int32, key : Int32) : TimelineKey?
    TimelineKey.new(track, key) if track >= 0 && key >= 0
  end
end
