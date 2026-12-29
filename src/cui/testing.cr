module CUI
  # The phases of a `NetRequest`.
  record NetTiming, queued : Time::Span = Time::Span.zero, dns : Time::Span = Time::Span.zero,
    connect : Time::Span = Time::Span.zero, tls : Time::Span = Time::Span.zero,
    waiting : Time::Span = Time::Span.zero, download : Time::Span = Time::Span.zero

  # A request of `Frame#waterfall`. *start* counts from the start of the page. A
  # *status* of 0 is pending or failed.
  record NetRequest, name : String, timing : NetTiming, start : Time::Span = Time::Span.zero,
    method : String = "GET", status : Int32 = 200, kind : String? = nil, bytes : Int64 = 0_i64

  # A lane of `Frame#trace_view`, such as a thread.
  record TraceTrack, name : String, collapsed : Bool = false

  # A stretch of time in the lane with the index *track*. Times are in seconds.
  # *depth* is 0 for the outermost ones, and those of a depth cannot overlap.
  record TraceSpan, name : String, start : Float64, finish : Float64, track : Int32 = 0,
    depth : Int32 = 0, color_key : UInt32 = 0_u32

  # A moment across all lanes.
  record TraceMarker, name : String, time : Float64, tone : Tone = Tone::Neutral

  # An arrow from the end of a span to the start of another, given by their indexes
  # in `Trace#spans`.
  record TraceLink, from : Int32, to : Int32, tone : Tone = Tone::Neutral, width : Float32 = 0_f32,
    dashed : Bool = false

  # Sorted spans for `Frame#trace_view`. Keep the instance while they do not
  # change.
  class Trace
    # The spans by lane, depth and start. Indexes of the view refer to them.
    getter spans : Array(TraceSpan)
    @native : Array(LibCUI::TraceSpan)

    def initialize(spans : Enumerable(TraceSpan))
      @spans = spans.to_a.sort_by { |span| {span.track, span.depth, span.start, -span.finish} }
      raise ArgumentError.new("Expected nonnegative tracks and depths") if @spans.any? { |span| span.track < 0 || span.depth < 0 }
      @native = @spans.map do |span|
        LibCUI::TraceSpan.new(name: span.name.to_unsafe, start: span.start, end_: span.finish,
          track: span.track, depth: span.depth, color_key: span.color_key)
      end
    end

    # :nodoc:
    def to_unsafe
      @native.to_unsafe
    end
  end

  # The part of a `Trace` in view. Keep the instance across frames.
  class TraceView
    include TimeView

    @view = LibCUI::TraceView.new

    # The range measured with Shift and a drag.
    def measured : Range(Float64, Float64)?
      @view.mark_start..@view.mark_end if @view.mark_end > @view.mark_start
    end

    def measured=(range : Range?) : Nil
      @view.mark_start = range ? range.begin.to_f64 : 0.0
      @view.mark_end = range ? range.end.to_f64 : 0.0
    end

    # :nodoc:
    def to_unsafe
      pointerof(@view)
    end
  end

  # The state after `Frame#trace_view`. Keep *tracks* and *selected* for the next
  # frame. The hovered ones and *time* are under the pointer.
  record TraceResult, tracks : Array(TraceTrack), selected : Int32?, hovered : Int32?,
    hovered_link : Int32?, hovered_track : Int32?, time : Float64?

  # The state of `Frame#regex_tester`. *error* tells why the pattern is not valid.
  record RegexTesterResult, valid : Bool, matches : Int32, error : String?

  # A suite or a test of `Frame#test_explorer`. Tests follow their suite with a
  # greater *depth*. Without a *duration* it has not run.
  record TestItem, name : String, depth : Int32 = 0, status : JobStatus = JobStatus::Pending,
    duration : Time::Span? = nil, message : String? = nil

  # The state after `Frame#test_explorer`. *run* is the index of the test or suite
  # to run. The counts are of tests.
  record TestExplorerResult, selected : Int32?, activated : Int32?, run : Int32?, run_all : Bool,
    passed : Int32, failed : Int32, skipped : Int32, total : Int32

  # A call of `Frame#stack_trace`. *source* has the lines around it, from the number
  # *source_first*. *external* ones are folded.
  record StackFrame, function : String?, file : String, line : Int32 = 0, column : Int32 = 0,
    external : Bool = false, source : Array(String)? = nil, source_first : Int32 = 1
end

class CUI::Frame
  # Requests with a bar for the phases of each. *dom_loaded* and *loaded* mark
  # moments of the page.
  #
  # ```
  # selected = ui.waterfall("network", requests, selected).selected
  # ```
  def waterfall(id : String, requests : Array(NetRequest), selected : Int32? = nil, *,
                dom_loaded : Time::Span? = nil, loaded : Time::Span? = nil,
                width : Size | Number? = nil, height : Number = 0) : ListResult
    check_choice(requests, selected)
    entries = requests.map do |request|
      timing = request.timing
      entry = LibCUI::NetRequest.new(name: cstr(request.name), method: cstr(request.method),
        status: request.status, type_: cstr(request.kind), size: request.bytes.to_f64,
        start: request.start.total_seconds)
      entry.timing = StaticArray[timing.queued, timing.dns, timing.connect, timing.tls, timing.waiting,
        timing.download].map(&.total_seconds.to_f32)
      entry
    end
    index = selected || -1
    opts = LibCUI::WaterfallOpts.new(width: extent(width), height: height.to_f32, selected: pointerof(index))
    opts.dom_loaded = dom_loaded.total_seconds if dom_loaded
    opts.loaded = loaded.total_seconds if loaded
    result = LibCUI.waterfall_ex(self, id, kept(entries), entries.size, pointerof(opts))
    ListResult.new(found(index), found(result.clicked), found(result.activated), found(result.hovered))
  end

  # Spans of time in lanes, to pan, zoom and measure. With *epoch*, the time of
  # second 0, its ruler shows the clock.
  #
  # ```
  # result = ui.trace_view("trace", tracks, trace, view, selected)
  # tracks, selected = result.tracks, result.selected
  # ```
  def trace_view(id : String, tracks : Array(TraceTrack), trace : Trace, view : TraceView,
                 selected : Int32? = nil, *, markers : Array(TraceMarker)? = nil,
                 links : Array(TraceLink)? = nil, colors : Array(Color)? = nil, epoch : Time? = nil,
                 row_height : Number = 0, gutter_width : Number = 0, width : Size | Number? = nil,
                 height : Number = 0) : TraceResult
    check_choice(trace.spans, selected)
    lanes = kept(tracks.map { |track| LibCUI::TraceTrack.new(name: cstr(track.name), collapsed: track.collapsed) })
    index = selected || -1
    opts = LibCUI::TraceOpts.new(width: extent(width), height: height.to_f32, row_height: row_height.to_f32,
      gutter_width: gutter_width.to_f32)
    if markers
      opts.markers = kept(markers.map do |marker|
        LibCUI::TraceMarker.new(name: cstr(marker.name), time: marker.time, tone: marker.tone)
      end)
      opts.marker_count = markers.size
    end
    if links
      opts.links = kept(links.map do |link|
        check_choice(trace.spans, link.from)
        check_choice(trace.spans, link.to)
        LibCUI::TraceLink.new(from: link.from, to: link.to, tone: link.tone, width: link.width, dashed: link.dashed)
      end)
      opts.link_count = links.size
    end
    if colors
      opts.colors = kept(paints(colors, colors.size))
      opts.color_count = colors.size
    end
    if epoch
      opts.clock_epoch = epoch.to_unix_f
      opts.utc = epoch.utc?
    end
    result = LibCUI.trace_view_ex(self, id, lanes, tracks.size, trace, trace.spans.size, view,
      pointerof(index), pointerof(opts))
    if tracks.each_with_index.any? { |track, lane| track.collapsed != lanes[lane].collapsed }
      tracks = tracks.map_with_index { |track, lane| track.copy_with(collapsed: lanes[lane].collapsed) }
    end
    TraceResult.new(tracks, found(index), found(result.hovered), found(result.hovered_link),
      found(result.hovered_track), result.has_hover_time ? result.hover_time : nil)
  end

  # Where a span of a `#trace_view` was drawn, or `nil` when it is out of view.
  # *view* is the `#last_id` after its call.
  def trace_span_rect(view : Id, trace : Trace, index : Int32) : Rect?
    check_choice(trace.spans, index)
    area = LibCUI.trace_span_rect(self, view, trace.to_unsafe + index)
    area unless area.w.zero?
  end

  # A pattern over a text to test it on, both edited in place. The syntax is the
  # one of CUI, which has no lookaround and no references back.
  def regex_tester(id : String, pattern : TextBuffer, text : TextBuffer, *,
                   width : Size | Number? = nil, height : Number = 0) : RegexTesterResult
    opts = LibCUI::RegexTesterOpts.new(width: extent(width), height: height.to_f32)
    result = LibCUI.regex_tester_ex(self, id, pattern, LibC::SizeT.new(pattern.capacity + 1),
      text, LibC::SizeT.new(text.capacity + 1), pointerof(opts))
    RegexTesterResult.new(result.valid, result.matches, result.error.null? ? nil : String.new(result.error))
  end

  # The results of tests in a tree, with buttons to run them.
  def test_explorer(id : String, items : Array(TestItem), *, width : Size | Number? = nil,
                    height : Number = 0) : TestExplorerResult
    entries = items.map do |item|
      LibCUI::TestItem.new(name: cstr(item.name), depth: item.depth, status: item.status,
        duration: item.duration.try(&.total_seconds.to_f32) || -1_f32, message: cstr(item.message))
    end
    opts = LibCUI::TestExplorerOpts.new(width: extent(width), height: height.to_f32)
    result = LibCUI.test_explorer_ex(self, id, kept(entries), entries.size, pointerof(opts))
    TestExplorerResult.new(found(result.selected), found(result.activated), found(result.run),
      result.run_all, result.passed, result.failed, result.skipped, result.total)
  end

  # An error with its calls, which open to show their source. *language* highlights
  # it, as in `#code_block`. Returns the index of a clicked call.
  def stack_trace(id : String, frames : Array(StackFrame), *, title : String? = nil,
                  message : String? = nil, language : String? = nil,
                  width : Size | Number? = nil) : Int32?
    entries = frames.map do |frame|
      source = frame.source || [] of String
      LibCUI::StackFrame.new(function: cstr(frame.function), file: cstr(frame.file), line: frame.line,
        column: frame.column, external: frame.external, source: kept_labels(source),
        source_count: source.size, source_first: frame.source_first)
    end
    opts = LibCUI::StackTraceOpts.new(width: extent(width))
    opts.title = cstr(title)
    opts.message = cstr(message)
    opts.lang = cstr(language)
    found LibCUI.stack_trace_ex(self, id, kept(entries), entries.size, pointerof(opts)).clicked
  end
end
