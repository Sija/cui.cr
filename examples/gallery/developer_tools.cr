require "./page"

class Gallery::DeveloperTools < Gallery::Page
  title "Developer tools", :square_terminal

  # Noon on 8 November 2026, so the page looks the same every day.
  NOW = Time.unix(1794211200)

  TRACKS = ["Main thread", "Render", "Worker 1", "Worker 2", "GPU"].map { |name| CUI::TraceTrack.new(name) }

  FRAME_TIME = 0.0166

  # The spans of one frame: the name, its start and end, the track and the depth.
  FRAME = [
    {"Frame", 0.0004, 0.0151, 0, 0}, {"Input", 0.0006, 0.0019, 0, 1}, {"Update", 0.0021, 0.0092, 0, 1},
    {"Physics", 0.0023, 0.0051, 0, 2}, {"Animation", 0.0053, 0.0068, 0, 2}, {"Scripts", 0.0070, 0.0090, 0, 2},
    {"Layout", 0.0094, 0.0121, 0, 1}, {"Measure", 0.0095, 0.0108, 0, 2}, {"Paint", 0.0123, 0.0149, 0, 1},
    {"Record", 0.0124, 0.0139, 0, 2}, {"Submit", 0.0152, 0.0163, 1, 0}, {"Upload", 0.0153, 0.0157, 1, 1},
    {"Encode", 0.0157, 0.0162, 1, 1}, {"Decode image", 0.0012, 0.0074, 2, 0}, {"Inflate", 0.0013, 0.0049, 2, 1},
    {"Parse JSON", 0.0081, 0.0118, 3, 0}, {"Draw", 0.0164, 0.0166 + 0.0105, 4, 0},
  ]

  MARKERS = [
    CUI::TraceMarker.new("vsync", 0.0),
    CUI::TraceMarker.new("vsync", 0.0166),
    CUI::TraceMarker.new("GC pause", 0.0273, :warning),
    CUI::TraceMarker.new("vsync", 0.0332),
  ]

  # The timing is the wait, DNS, connect, TLS, first byte and download.
  REQUESTS = [
    request("https://shop.example.com/", "GET", 200, "document", 18_400, 0, {0.002, 0.018, 0.024, 0.031, 0.142, 0.012}),
    request("https://shop.example.com/assets/app.css", "GET", 200, "stylesheet", 42_100, 0.232, {0.004, 0, 0, 0, 0.061, 0.022}),
    request("https://shop.example.com/assets/app.js", "GET", 200, "script", 186_000, 0.233, {0.005, 0, 0, 0, 0.068, 0.094}),
    request("https://cdn.example.net/fonts/inter.woff2", "GET", 200, "font", 48_200, 0.241, {0.003, 0.021, 0.019, 0.028, 0.044, 0.018}),
    request("https://shop.example.com/api/session", "POST", 401, "fetch", 312, 0.402, {0.002, 0, 0, 0, 0.083, 0.001}),
    request("https://shop.example.com/api/products?page=1", "GET", 200, "fetch", 9_600, 0.404, {0.002, 0, 0, 0, 0.121, 0.006}),
    request("https://shop.example.com/img/hero.avif", "GET", 200, "image", 212_000, 0.410, {0.012, 0, 0, 0, 0.052, 0.188}),
    request("https://shop.example.com/img/p/1042.webp", "GET", 304, "image", 0, 0.538, {0.006, 0, 0, 0, 0.038, 0}),
    request("https://shop.example.com/img/p/1043.webp", "GET", 200, "image", 31_200, 0.540, {0.008, 0, 0, 0, 0.041, 0.024}),
    request("https://analytics.example.org/collect", "POST", 0, "ping", 0, 0.702, {0.004, 0.026, 0.031, 0.036, 0.12, 0}),
  ]

  MODULES = [
    CUI::GraphNode.new("app", "executable", :violet),
    CUI::GraphNode.new("ui", "libcui.a", :info),
    CUI::GraphNode.new("net", "http client", :info),
    CUI::GraphNode.new("storage", "sqlite", :teal),
    CUI::GraphNode.new("render", "software, OpenGL", :info),
    CUI::GraphNode.new("text", "fonts, shaping", :info),
    CUI::GraphNode.new("tls", "mbedtls", :warning),
    CUI::GraphNode.new("zlib"),
    CUI::GraphNode.new("platform", "X11, Win32, Cocoa", :info),
  ]
  DEPENDENCIES = [{0, 1}, {0, 2}, {0, 3}, {1, 4}, {1, 5}, {1, 8}, {2, 6}, {2, 7}, {3, 7}, {5, 7}, {4, 8}]
    .map { |user, used| CUI::GraphEdge.new(user, used) }

  HISTORY = [
    CUI::Commit.new("a91f3c2e", "Merge branch 'feature/trace-viewer'", [1, 4], "Maya Okafor", "2 hours ago", "main, origin/main"),
    CUI::Commit.new("7be04d19", "Docs: the trace viewer and the waterfall", [2], "Maya Okafor", "3 hours ago"),
    CUI::Commit.new("c3d8a7f0", "Fix the ruler's last tick on narrow panels", [3], "Jonas Berg", "5 hours ago"),
    CUI::Commit.new("1f22b9e4", "Release 1.2", [6], "Jonas Berg", "yesterday", "tag: v1.2.0"),
    CUI::Commit.new("e8a0c55b", "Trace viewer: measure a range with Shift+drag", [5], "Priya Nair", "yesterday", "feature/trace-viewer"),
    CUI::Commit.new("4d9e1a77", "Trace viewer: lanes, spans and markers", [6], "Priya Nair", "2 days ago"),
    CUI::Commit.new("90b7f3c1", "Merge pull request #21 from fix/atlas", [7, 8], "Maya Okafor", "3 days ago"),
    CUI::Commit.new("52ce8d0a", "Faster soft shadows in software", [9], "Lena Fischer", "3 days ago"),
    CUI::Commit.new("b6f1e2d3", "Glyph atlas: compact after a zoom", [9], "Aiko Tanaka", "4 days ago", "fix/atlas"),
    CUI::Commit.new("0aa4c9e8", "Right to left layout", [] of Int32, "Omid Saadat", "5 days ago"),
  ]

  STAGES = %w[Build Test Package Deploy]
  JOBS   = [
    CUI::PipelineJob.new("linux-x64", 0, :passed, 142.seconds),
    CUI::PipelineJob.new("macos-arm64", 0, :passed, 201.seconds),
    CUI::PipelineJob.new("windows-x64", 0, :passed, 236.seconds),
    CUI::PipelineJob.new("unit", 1, :passed, 64.seconds),
    CUI::PipelineJob.new("integration", 1, :running, 95.seconds),
    CUI::PipelineJob.new("lint", 1, :failed, 12.seconds, allow_failure: true),
    CUI::PipelineJob.new("docker image", 2, :pending),
    CUI::PipelineJob.new("release notes", 2, :skipped),
    CUI::PipelineJob.new("staging", 3, :pending),
    CUI::PipelineJob.new("production", 3, :pending),
  ]

  PROBLEMS = [
    CUI::Diagnostic.new(:error, "use of undeclared identifier 'frame_time'",
      "src/render/timing.c", 42, 17, "clang", "undeclared-var"),
    CUI::Diagnostic.new(:warning, "unused variable 'scale'",
      "src/render/timing.c", 88, 11, "clang", "-Wunused-variable"),
    CUI::Diagnostic.new(:error, "incompatible pointer types passing 'float *' to 'double *'",
      "src/core/layout.c", 210, 33, "clang", "-Wincompatible-pointer-types"),
    CUI::Diagnostic.new(:warning, "implicit conversion loses floating-point precision",
      "src/core/layout.c", 318, 22, "clang", "-Wfloat-conversion"),
    CUI::Diagnostic.new(:info, "function 'measure' could be declared static",
      "src/core/layout.c", 402, 6, "clang-tidy", "misc-use-internal-linkage"),
    CUI::Diagnostic.new(:hint, "loop variable copied on each iteration; consider a pointer",
      "src/app/main.c", 51, 9, "clang-tidy", "performance-for-range-copy"),
    CUI::Diagnostic.new(:warning, "comparison of integers of different signs",
      "src/app/main.c", 77, 18, "gcc", "-Wsign-compare"),
  ]

  FIELDS = [
    CUI::QueryField.new("Status", :choice, ["Open", "In progress", "Closed"]),
    CUI::QueryField.new("Assignee"),
    CUI::QueryField.new("Priority", :number),
    CUI::QueryField.new("Has PR", :bool),
  ]

  CATEGORIES = ["File", "Navigate", "Edit", "Run and debug"]

  SHIFTED = CUI.modifiers(primary: true, shift: true)
  KEYMAP  = [
    bind(:s, "Save", 0), bind(:o, "Open", 0), bind(:n, "New file", 0), bind(:w, "Close tab", 0),
    bind(:p, "Go to file", 1), bind(:g, "Go to line", 1), bind(:f, "Find", 2), bind(:h, "Replace", 2),
    bind(:z, "Undo", 2), bind(:y, "Redo", 2), bind(:b, "Build", 3), bind(:r, "Run", 3), bind(:d, "Debug", 3),
    bind(:slash, "Comment", 2), bind(:e, "Recent files", 1), bind(:r, "Rename symbol", 2),
    bind(:f5, "Continue", 3, :none), bind(:f9, "Breakpoint", 3, :none), bind(:f10, "Step over", 3, :none),
    bind(:f11, "Step into", 3, :none), bind(:f2, "Rename", 2, :none), bind(:f12, "Definition", 1, :none),
    bind(:p, "Commands", 1, SHIFTED), bind(:f, "Find in files", 2, SHIFTED),
  ]

  @tracks : Array(CUI::TraceTrack) = TRACKS
  @trace : CUI::Trace = record_trace
  @trace_view = CUI::TraceView.new
  @span : Int32?
  @request : Int32? = 2
  @module : Int32? = 1
  @commit : Int32? = 1
  @job : Int32? = 3
  @headers = [
    CUI::KeyValue.new("Authorization", "Bearer 4f9c2e81d0b7a6", secret: true),
    CUI::KeyValue.new("Accept", "application/json"),
    CUI::KeyValue.new("X-Request-Id", "7d1c0a", enabled: false),
    CUI::KeyValue.new("Accept", "text/html"),
  ]
  @query = CUI::Query.new(FIELDS, capacity: 16)
  @schedule = CUI::TextBuffer.new("30 9 * * 1-5", capacity: 63)
  @modifiers : CUI::Modifiers? = PRIMARY

  def initialize(gallery)
    super
    @trace_view.range = 0.0042..0.0418
    @trace_view.measured = 0.0161..0.0236
    # The update of the second frame.
    @span = @trace.spans.index { |span| span.name == "Update" && 0.016 < span.start < 0.03 }
    # Open, and either mine or urgent.
    @query.add(0, "is", "Open")
    @query.group(any: true) do
      @query.add(1, "is", "me")
      @query.add(2, ">", "2")
    end
  end

  private def self.request(url, method, status, kind, bytes, start, timing) : CUI::NetRequest
    queued, dns, connect, tls, waiting, download = timing.map(&.seconds)
    CUI::NetRequest.new(url, CUI::NetTiming.new(queued, dns, connect, tls, waiting, download), start.seconds,
      method, status, kind, bytes.to_i64)
  end

  private def self.bind(key : CUI::Key, action, category, modifiers : CUI::Modifiers = PRIMARY) : CUI::KeyBinding
    CUI::KeyBinding.new(CUI::Shortcut.new(key, modifiers), action, category)
  end

  # Three frames of work.
  private def self.record_trace : CUI::Trace
    spans = Array.new(3, &.* FRAME_TIME).flat_map do |time|
      FRAME.map do |name, start, finish, track, depth|
        CUI::TraceSpan.new(name, time + start, time + finish, track, depth)
      end
    end
    CUI::Trace.new(spans)
  end

  def render(ui : CUI::Frame)
    trace(ui)
    waterfall(ui)
    graphs(ui)
    pipeline(ui)
    section(ui, "Key-value editor", "Type in the empty row to add a pair; the lock hides a value.")
    ui.column(gap: 10, width: CUI.grow, max_width: 680) do
      ui.text("Headers", font: :medium)
      @headers = ui.key_value_editor("headers", @headers, capacity: 12)
    end
    query(ui)
    section(ui, "Schedule picker", "Writes a cron expression and shows the next runs.")
    ui.column(gap: 10, width: CUI.grow, max_width: 560) do
      ui.schedule_picker("backup", @schedule, now: NOW)
    end
    section(ui, "Keymap", "Shortcuts on a keyboard; keys bound twice are marked.")
    ui.column(gap: 10, width: CUI.grow, max_width: 900) do
      @modifiers = ui.keymap("keys", KEYMAP, categories: CATEGORIES, modifiers: @modifiers).modifiers
    end
  end

  private def trace(ui)
    section(ui, "Trace viewer", "Wheel scrolls lanes; wheel on the ruler zooms. Drag pans, Shift+drag measures.")
    ui.column(gap: 10, width: CUI.grow, max_width: 1000) do
      result = ui.trace_view("trace", @tracks, @trace, @trace_view, @span, markers: MARKERS, height: 320)
      @tracks, @span = result.tracks, result.selected
    end
  end

  private def waterfall(ui)
    section(ui, "Network waterfall", "Hover a bar for its timing; Up and Down move the selection.")
    ui.column(gap: 10, width: CUI.grow, max_width: 1000) do
      @request = ui.waterfall("net", REQUESTS, @request, height: 340, dom_loaded: 0.395.seconds,
        loaded: 0.68.seconds).selected
    end
  end

  private def graphs(ui)
    section(ui, "Dependency graph", "Hover a node to light up its neighbours; wheel zooms, F fits.")
    ui.column(gap: 10, width: CUI.grow, max_width: 1000) do
      @module = ui.graph_view("deps", MODULES, DEPENDENCIES, @module, height: 340).selected
    end
    section(ui, "Commit graph", "Branch lanes, merges and refs; only the rows in view are built.")
    ui.column(gap: 10, width: CUI.grow, max_width: 920) do
      @commit = ui.commit_graph("history", HISTORY, @commit, height: 320).selected
    end
  end

  private def pipeline(ui)
    section(ui, "Pipeline", "Stages of jobs; a stage sums up its jobs.")
    ui.column(gap: 10, width: CUI.grow, max_width: 920) do
      @job = ui.pipeline("run", STAGES, JOBS, @job).selected
    end
    section(ui, "Problems", "Grouped by file; filter by severity or text, Enter opens.")
    ui.column(gap: 10, width: CUI.grow, max_width: 760) do
      ui.problems("problems", PROBLEMS, height: 300)
    end
  end

  private def query(ui)
    section(ui, "Query builder", "Nested all and any groups.")
    ui.column(gap: 10, width: CUI.grow, max_width: 720) do
      ui.query_builder("filter", @query)
      ui.text(@query.to_s, size: 12, color: :text_muted)
    end
  end
end
