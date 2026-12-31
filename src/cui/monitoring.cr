module CUI
  alias HttpMethod = LibCUI::HttpMethod

  # The method to keep after `Frame#request_bar`, and what was clicked.
  record RequestBarResult, method : HttpMethod, send : Bool, cancel : Bool, changed : Bool

  # A service of `Frame#uptime`. *days* are shares from 0 to 1, oldest first, or
  # `nil` without data.
  struct UptimeService
    getter name : String
    getter days : Array(Float64?)

    def initialize(@name : String, days : Enumerable)
      @days = shares = [] of Float64?
      days.each { |share| shares << share.try(&.to_f64) }
    end
  end

  # The day of a service under the pointer, by their indexes.
  record UptimeHover, service : Int32, day : Int32

  # Counts of `Frame#time_histogram`, one per bucket.
  record HistogramSeries, name : String, counts : Array(Float32), tone : Tone = Tone::Neutral do
    def self.new(name : String, counts : Enumerable, tone : Tone = Tone::Neutral)
      new(name, counts.map(&.to_f32).to_a, tone)
    end
  end

  # The selected range to keep after `Frame#time_histogram`, and the index of the
  # bucket under the pointer.
  record TimeHistogramResult, selected : Range(Time, Time)?, hovered : Int32?

  # What tests covered in a file, for `Frame#coverage`. Without *branches* they are
  # not measured.
  record CoverageFile, path : String, lines : Int32, lines_hit : Int32, branches : Int32 = 0,
    branches_hit : Int32 = 0, functions : Int32 = 0, functions_hit : Int32 = 0

  # The file opened in `Frame#coverage`, and the percentage of all lines covered.
  record CoverageResult, activated : Int32?, lines : Float32

  # A commit of a `Blame`.
  record BlameCommit, sha : String, author : String, summary : String, time : Time

  # Lines of code with the commits that changed them last, for `Frame#blame`. Keep
  # the instance while they do not change.
  #
  # *line_commits* has the index of a commit for each line.
  class Blame
    getter lines : Array(String)
    getter commits : Array(BlameCommit)
    getter language : String?
    @text : Array(UInt8*)
    @line_commits : Array(Int32)
    @native : Array(LibCUI::BlameCommit)

    def initialize(@lines : Array(String), line_commits : Array(Int32), @commits : Array(BlameCommit), *,
                   @language : String? = nil)
      raise ArgumentError.new("Expected a commit for each line") unless line_commits.size == lines.size
      unless line_commits.all? { |index| 0 <= index < commits.size }
        raise ArgumentError.new("Invalid commit")
      end
      @text = lines.map(&.to_unsafe)
      @line_commits = line_commits.dup
      @native = commits.map do |commit|
        LibCUI::BlameCommit.new(hash: commit.sha.to_unsafe, author: commit.author.to_unsafe,
          summary: commit.summary.to_unsafe, time: commit.time.to_unix)
      end
    end

    # :nodoc:
    #
    # CUI finds out by the address of the lines whether they changed.
    def draw(context, id : String, opts : LibCUI::BlameOpts*) : LibCUI::BlameResult
      LibCUI.blame_ex(context, id, @text, @line_commits, lines.size, @native, commits.size, opts)
    end
  end

  # The indexes of commits in `Frame#blame`.
  record BlameResult, clicked : Int32?, hovered : Int32?

  # Whether a flag is *on* in an environment, and for which percentage of users,
  # from 1 to 100.
  record FlagState, on : Bool = false, rollout : Int32 = 100

  # A flag of `Frame#feature_flags`, with a state for each environment.
  record FeatureFlag, key : String, states : Array(FlagState), description : String? = nil

  # The flags to keep after `Frame#feature_flags`, and the indexes of the one that
  # changed and of its environment.
  record FeatureFlagsResult, flags : Array(FeatureFlag), changed : {Int32, Int32}?

  # A parameter of an `ApiEndpoint`. *place* is "path", "query", "header" or
  # "body".
  record ApiParam, name : String, place : String = "query", type : String = "string",
    required : Bool = false, description : String? = nil

  # An endpoint of `Frame#api_explorer`, grouped by *tag*.
  record ApiEndpoint, method : String, path : String, summary : String? = nil, tag : String? = nil,
    params : Array(ApiParam) = [] of ApiParam, deprecated : Bool = false

  # The state to keep after `Frame#api_explorer`, and the index of the endpoint to
  # try.
  record ApiExplorerResult, selected : Int32?, try_it : Int32?
end

class CUI::Frame
  # The method and address of a request with a button to send it, which cancels it
  # while *loading*. It edits *url* in place.
  #
  # ```
  # bar = ui.request_bar("request", method, url, loading: loading)
  # method = bar.method
  # fetch(method, url.value) if bar.send
  # ```
  def request_bar(id : String, method : HttpMethod, url : TextBuffer, *, loading : Bool = false,
                  placeholder : String? = nil, width : Size | Number? = nil) : RequestBarResult
    index = method.value
    opts = LibCUI::RequestBarOpts.new(width: extent(width), loading: loading)
    opts.placeholder = cstr(placeholder)
    result = LibCUI.request_bar_ex(self, id, pointerof(index), url, LibC::SizeT.new(url.capacity + 1), pointerof(opts))
    RequestBarResult.new(HttpMethod.new(index), result.send, result.cancel, result.changed)
  end

  # The status of a response with its time and size, in one line.
  def response_status(status : Int32, elapsed : Time::Span, bytes : Int) : Nil
    LibCUI.response_status(self, status, elapsed.total_seconds, bytes.to_f64)
  end

  # The state of services with a bar for each day. *last_day* is the date of their
  # last value.
  def uptime(id : String, services : Array(UptimeService), *, last_day : Time? = nil,
             width : Size | Number? = nil) : UptimeHover?
    entries = services.map do |service|
      days = service.days.map { |share| share ? share.to_f32 : -1_f32 }
      LibCUI::UptimeService.new(name: cstr(service.name), days: kept(days), day_count: days.size)
    end
    opts = LibCUI::UptimeOpts.new(width: extent(width))
    opts.last_day = native_date(last_day) if last_day
    result = LibCUI.uptime_ex(self, id, kept(entries), entries.size, pointerof(opts))
    UptimeHover.new(result.service, result.day) if result.service >= 0 && result.day >= 0
  end

  # Stacked counts of events since *start*, in buckets of the length *bucket*. A
  # drag selects a range of time and a click clears it.
  #
  # ```
  # counts = [CUI::HistogramSeries.new("Errors", [3, 0, 5], :danger)]
  # range = ui.time_histogram("events", start, 1.minute, counts, range).selected
  # ```
  def time_histogram(id : String, start : Time, bucket : Time::Span, series : Array(HistogramSeries),
                     selected : Range(Time, Time)? = nil, *, width : Size | Number? = nil,
                     height : Number = 0) : TimeHistogramResult
    raise ArgumentError.new("Expected a positive bucket") unless bucket.positive?
    size = series.first?.try(&.counts.size) || 0
    raise ArgumentError.new("Expected series of the same size") unless series.all?(&.counts.size.== size)
    entries = series.map do |line|
      LibCUI::HistogramSeries.new(name: cstr(line.name), counts: kept(line.counts), tone: line.tone)
    end
    first = selected ? selected.begin.to_unix_f : 0.0
    last = selected ? selected.end.to_unix_f : 0.0
    opts = LibCUI::TimeHistogramOpts.new(width: extent(width), height: height.to_f32, utc: start.utc?)
    result = LibCUI.time_histogram_ex(self, id, start.to_unix_f, bucket.total_seconds, size, kept(entries),
      entries.size, pointerof(first), pointerof(last), pointerof(opts))
    if result.selection_changed
      zone = start.location
      selected = last > first ? unix_time(first, zone)..unix_time(last, zone) : nil
    end
    TimeHistogramResult.new(selected, found(result.hovered))
  end

  private def unix_time(seconds : Float64, zone : Time::Location) : Time
    Time.unix_ms((seconds * 1000).round.to_i64).in(zone)
  end

  # What tests cover, by folder and file. Lines below *low* percent are red, and
  # above *high* green.
  def coverage(id : String, files : Array(CoverageFile), *, low : Number = 50, high : Number = 80,
               plain : Bool = false, width : Size | Number? = nil, height : Number = 0) : CoverageResult
    opts = LibCUI::CoverageOpts.new(width: extent(width), height: height.to_f32, low: explicit(low),
      high: explicit(high), plain: plain)
    # CUI builds a tree with the names in the paths, and keeps it over frames. An
    # invalid option must raise before this lets go of the old ones.
    paths = FrameState[to_unsafe].last_equal(self.id(id), files.map(&.path))
    entries = files.map_with_index do |file, index|
      LibCUI::CoverageFile.new(path: paths[index].to_unsafe, lines: file.lines, lines_hit: file.lines_hit,
        branches: file.branches, branches_hit: file.branches_hit, functions: file.functions,
        functions_hit: file.functions_hit)
    end
    result = LibCUI.coverage_ex(self, id, kept(entries), entries.size, pointerof(opts))
    CoverageResult.new(found(result.activated), result.lines)
  end

  # Code beside the commits that changed it last. Ages count up to *now*.
  def blame(id : String, blame : Blame, *, now : Time? = nil, first_line : Int32 = 1,
            width : Size | Number? = nil, height : Number = 0) : BlameResult
    # The frame reads the lines when it ends.
    FrameState[to_unsafe].keep(blame.as(Void*))
    opts = LibCUI::BlameOpts.new(width: extent(width), height: height.to_f32, first_line: positive(first_line))
    opts.lang = blame.language.try(&.to_unsafe) || Pointer(UInt8).null
    opts.now = now.to_unix if now
    result = blame.draw(self, id, pointerof(opts))
    BlameResult.new(found(result.clicked), found(result.hovered))
  end

  # Switches for flags in up to 8 environments, with the share of users.
  #
  # ```
  # flags = ui.feature_flags("flags", flags, %w[Staging Production]).flags
  # ```
  def feature_flags(id : String, flags : Array(FeatureFlag), environments : Array(String), *,
                    width : Size | Number? = nil, height : Number = 0) : FeatureFlagsResult
    raise ArgumentError.new("Expected 1 to 8 environments") unless 1 <= environments.size <= 8
    slots = kept(flags.map do |flag|
      raise ArgumentError.new("Expected #{environments.size} states") unless flag.states.size == environments.size
      raise ArgumentError.new("Expected rollouts from 1 to 100") unless flag.states.all? { |state| 1 <= state.rollout <= 100 }
      entry = LibCUI::FeatureFlag.new(key: cstr(flag.key), description: cstr(flag.description))
      entry.on = StaticArray(Bool, 8).new { |index| flag.states[index]?.try(&.on) || false }
      entry.rollout = StaticArray(Int32, 8).new { |index| flag.states[index]?.try(&.rollout) || 0 }
      entry
    end)
    opts = LibCUI::FeatureFlagsOpts.new(width: extent(width), height: height.to_f32)
    result = LibCUI.feature_flags_ex(self, id, slots, flags.size, kept_labels(environments),
      environments.size, pointerof(opts))
    return FeatureFlagsResult.new(flags, nil) if result.flag < 0
    states = flags[result.flag].states.map_with_index do |_, index|
      FlagState.new(slots[result.flag].on[index], slots[result.flag].rollout[index])
    end
    flags = flags.dup
    flags[result.flag] = flags[result.flag].copy_with(states: states)
    FeatureFlagsResult.new(flags, {result.flag, result.env})
  end

  # The endpoints of an API with their parameters and a button to try them.
  #
  # ```
  # result = ui.api_explorer("api", endpoints, selected)
  # selected = result.selected
  # ```
  def api_explorer(id : String, endpoints : Array(ApiEndpoint), selected : Int32? = nil, *,
                   width : Size | Number? = nil, height : Number = 0) : ApiExplorerResult
    check_choice(endpoints, selected)
    entries = endpoints.map do |endpoint|
      params = endpoint.params.map do |param|
        LibCUI::ApiParam.new(name: cstr(param.name), in_: cstr(param.place), type_: cstr(param.type),
          required: param.required, description: cstr(param.description))
      end
      LibCUI::ApiEndpoint.new(method: cstr(endpoint.method), path: cstr(endpoint.path),
        summary: cstr(endpoint.summary), tag: cstr(endpoint.tag), deprecated: endpoint.deprecated,
        params: kept(params), param_count: params.size)
    end
    index = selected || -1
    opts = LibCUI::ApiExplorerOpts.new(width: extent(width), height: height.to_f32, selected: pointerof(index))
    result = LibCUI.api_explorer_ex(self, id, kept(entries), entries.size, pointerof(opts))
    ApiExplorerResult.new(found(index), found(result.try_it))
  end
end
