require "./page"

class Gallery::DeveloperTools < Gallery::Page
  title "Developer tools", :square_terminal

  # Noon on 8 November 2026, so the page looks the same every day.
  NOW = 1794211200

  TRACKS = ["Main thread", "Render", "Worker 1", "Worker 2", "GPU"].map { |name| native TraceTrack.new(name: name) }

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
    native(TraceMarker.new(name: "vsync", time: 0)),
    native(TraceMarker.new(name: "vsync", time: 0.0166)),
    native(TraceMarker.new(name: "GC pause", time: 0.0273, tone: :warning)),
    native(TraceMarker.new(name: "vsync", time: 0.0332)),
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
    native(GraphNode.new(label: "app", detail: "executable", tone: :violet)),
    native(GraphNode.new(label: "ui", detail: "libcui.a", tone: :info)),
    native(GraphNode.new(label: "net", detail: "http client", tone: :info)),
    native(GraphNode.new(label: "storage", detail: "sqlite", tone: :teal)),
    native(GraphNode.new(label: "render", detail: "software, OpenGL", tone: :info)),
    native(GraphNode.new(label: "text", detail: "fonts, shaping", tone: :info)),
    native(GraphNode.new(label: "tls", detail: "mbedtls", tone: :warning)),
    native(GraphNode.new(label: "zlib")),
    native(GraphNode.new(label: "platform", detail: "X11, Win32, Cocoa", tone: :info)),
  ]
  DEPENDENCIES = [{0, 1}, {0, 2}, {0, 3}, {1, 4}, {1, 5}, {1, 8}, {2, 6}, {2, 7}, {3, 7}, {5, 7}, {4, 8}]
    .map { |user, used| native GraphEdge.new(from: user, to: used) }

  HISTORY = [
    commit("a91f3c2e", "Merge branch 'feature/trace-viewer'", "Maya Okafor", "2 hours ago", {1, 4}, "main, origin/main"),
    commit("7be04d19", "Docs: the trace viewer and the waterfall", "Maya Okafor", "3 hours ago", {2, -1}),
    commit("c3d8a7f0", "Fix the ruler's last tick on narrow panels", "Jonas Berg", "5 hours ago", {3, -1}),
    commit("1f22b9e4", "Release 1.2", "Jonas Berg", "yesterday", {6, -1}, "tag: v1.2.0"),
    commit("e8a0c55b", "Trace viewer: measure a range with Shift+drag", "Priya Nair", "yesterday", {5, -1}, "feature/trace-viewer"),
    commit("4d9e1a77", "Trace viewer: lanes, spans and markers", "Priya Nair", "2 days ago", {6, -1}),
    commit("90b7f3c1", "Merge pull request #21 from fix/atlas", "Maya Okafor", "3 days ago", {7, 8}),
    commit("52ce8d0a", "Faster soft shadows in software", "Lena Fischer", "3 days ago", {9, -1}),
    commit("b6f1e2d3", "Glyph atlas: compact after a zoom", "Aiko Tanaka", "4 days ago", {9, -1}, "fix/atlas"),
    commit("0aa4c9e8", "Right to left layout", "Omid Saadat", "5 days ago", {-1, -1}),
  ]

  STAGES = %w[Build Test Package Deploy]
  JOBS   = [
    native(PipelineJob.new(name: "linux-x64", stage: 0, status: :passed, duration: 142)),
    native(PipelineJob.new(name: "macos-arm64", stage: 0, status: :passed, duration: 201)),
    native(PipelineJob.new(name: "windows-x64", stage: 0, status: :passed, duration: 236)),
    native(PipelineJob.new(name: "unit", stage: 1, status: :passed, duration: 64)),
    native(PipelineJob.new(name: "integration", stage: 1, status: :running, duration: 95)),
    native(PipelineJob.new(name: "lint", stage: 1, status: :failed, duration: 12, allow_failure: true)),
    native(PipelineJob.new(name: "docker image", stage: 2, status: :pending, duration: -1)),
    native(PipelineJob.new(name: "release notes", stage: 2, status: :skipped, duration: -1)),
    native(PipelineJob.new(name: "staging", stage: 3, status: :pending, duration: -1)),
    native(PipelineJob.new(name: "production", stage: 3, status: :pending, duration: -1)),
  ]

  PROBLEMS = [
    native(Diagnostic.new(severity: :error, message: "use of undeclared identifier 'frame_time'",
      file: "src/render/timing.c", line: 42, column: 17, source: "clang", code: "undeclared-var")),
    native(Diagnostic.new(severity: :warning, message: "unused variable 'scale'",
      file: "src/render/timing.c", line: 88, column: 11, source: "clang", code: "-Wunused-variable")),
    native(Diagnostic.new(severity: :error, message: "incompatible pointer types passing 'float *' to 'double *'",
      file: "src/core/layout.c", line: 210, column: 33, source: "clang", code: "-Wincompatible-pointer-types")),
    native(Diagnostic.new(severity: :warning, message: "implicit conversion loses floating-point precision",
      file: "src/core/layout.c", line: 318, column: 22, source: "clang", code: "-Wfloat-conversion")),
    native(Diagnostic.new(severity: :info, message: "function 'measure' could be declared static",
      file: "src/core/layout.c", line: 402, column: 6, source: "clang-tidy", code: "misc-use-internal-linkage")),
    native(Diagnostic.new(severity: :hint, message: "loop variable copied on each iteration; consider a pointer",
      file: "src/app/main.c", line: 51, column: 9, source: "clang-tidy", code: "performance-for-range-copy")),
    native(Diagnostic.new(severity: :warning, message: "comparison of integers of different signs",
      file: "src/app/main.c", line: 77, column: 18, source: "gcc", code: "-Wsign-compare")),
  ]

  FIELDS = [
    native(QueryField.new(name: "Status", type_: :choice, choices: ["Open", "In progress", "Closed"], choice_count: 3)),
    native(QueryField.new(name: "Assignee", type_: :text)),
    native(QueryField.new(name: "Priority", type_: :number)),
    native(QueryField.new(name: "Has PR", type_: :bool)),
  ]
  MAX_CONDITIONS = 16

  CATEGORIES = ["File", "Navigate", "Edit", "Run and debug"]

  SHIFT  = LibCUI::Mod::Shift.value
  KEYMAP = [
    bind(:s, "Save", 0), bind(:o, "Open", 0), bind(:n, "New file", 0), bind(:w, "Close tab", 0),
    bind(:p, "Go to file", 1), bind(:g, "Go to line", 1), bind(:f, "Find", 2), bind(:h, "Replace", 2),
    bind(:z, "Undo", 2), bind(:y, "Redo", 2), bind(:b, "Build", 3), bind(:r, "Run", 3), bind(:d, "Debug", 3),
    bind(:slash, "Comment", 2), bind(:e, "Recent files", 1), bind(:r, "Rename symbol", 2),
    bind(:f5, "Continue", 3, 0), bind(:f9, "Breakpoint", 3, 0), bind(:f10, "Step over", 3, 0),
    bind(:f11, "Step into", 3, 0), bind(:f2, "Rename", 2, 0), bind(:f12, "Definition", 1, 0),
    bind(:p, "Commands", 1, PRIMARY | SHIFT), bind(:f, "Find in files", 2, PRIMARY | SHIFT),
  ]

  MAX_HEADERS = 12

  @spans : Array(LibCUI::TraceSpan) = trace
  @trace_view = LibCUI::TraceView.new(start: 0.0042, end_: 0.0418, mark_start: 0.0161, mark_end: 0.0236)
  @span = -1
  @request = 2
  @module = 1
  @commit = 1
  @job = 3
  @headers = Array(LibCUI::KvPair).new(MAX_HEADERS, LibCUI::KvPair.new)
  @header_count = 4
  @conditions = Array(LibCUI::QueryNode).new(MAX_CONDITIONS, LibCUI::QueryNode.new)
  @condition_count = 5
  @schedule = CUI::TextBuffer.new("30 9 * * 1-5", capacity: 63)
  @modifiers : Int32 = PRIMARY

  def initialize(gallery)
    super
    @headers[0] = Page.pair("Authorization", "Bearer 4f9c2e81d0b7a6", secret: true)
    @headers[1] = Page.pair("Accept", "application/json")
    @headers[2] = Page.pair("X-Request-Id", "7d1c0a", enabled: false)
    @headers[3] = Page.pair("Accept", "text/html")
    # Open, and either mine or urgent.
    @conditions[0] = LibCUI::QueryNode.new(group: true)
    @conditions[1] = condition(1, field: 0, value: "Open")
    @conditions[2] = LibCUI::QueryNode.new(depth: 1, group: true, any: true)
    @conditions[3] = condition(2, field: 1, value: "me")
    @conditions[4] = condition(2, field: 2, op: 2, value: "2")
  end

  private def self.request(url, method, status, type, size, start, timing) : LibCUI::NetRequest
    native NetRequest.new(name: url, method: method, status: status, type_: type, size: size, start: start,
      timing: StaticArray(Float32, 6).new { |phase| timing[phase].to_f32 })
  end

  private def self.commit(hash, message, author, date, parents, refs = nil) : LibCUI::Commit
    native Commit.new(hash: hash, message: message, author: author, date: date, refs: refs,
      parent: StaticArray(Int32, 2).new { |index| parents[index] })
  end

  private def self.bind(key : CUI::Key, action, category, modifiers = PRIMARY) : LibCUI::KeymapBinding
    native KeymapBinding.new(combo: LibCUI::KeyCombo.new(mods: modifiers, key: key), action: action, category: category)
  end

  # Three frames of work.
  private def self.trace : Array(LibCUI::TraceSpan)
    spans = Array.new(3, &.* FRAME_TIME).flat_map do |time|
      FRAME.map do |name, start, finish, track, depth|
        native TraceSpan.new(name: name, start: time + start, end_: time + finish, track: track, depth: depth)
      end
    end
    LibCUI.trace_sort(spans, spans.size)
    spans
  end

  private def condition(depth, field, value, op = 0) : LibCUI::QueryNode
    LibCUI::QueryNode.new(depth: depth, field: field, op: op, value: Page.chars(value, StaticArray(UInt8, 64)))
  end

  def render(ui : CUI::Frame)
    trace(ui)
    waterfall(ui)
    graphs(ui)
    pipeline(ui)
    section(ui, "Key-value editor", "Type in the empty row to add a pair; the lock hides a value.")
    ui.column(gap: 10, width: CUI.grow, max_width: 680) do
      ui.text("Headers", font: :medium)
      native ui.kv_editor("headers", @headers, pointerof(@header_count), MAX_HEADERS)
    end
    query(ui)
    section(ui, "Schedule picker", "Writes a cron expression and shows the next runs.")
    ui.column(gap: 10, width: CUI.grow, max_width: 560) do
      native ui.schedule_picker("backup", @schedule, @schedule.capacity + 1, now: NOW, utc: true, next_count: 3)
    end
    section(ui, "Keymap", "Shortcuts on a keyboard; keys bound twice are marked.")
    ui.column(gap: 10, width: CUI.grow, max_width: 900) do
      native ui.keymap("keys", KEYMAP, KEYMAP.size, categories: CATEGORIES, category_count: CATEGORIES.size,
        mods: pointerof(@modifiers))
    end
  end

  private def trace(ui)
    section(ui, "Trace viewer", "Wheel scrolls lanes; wheel on the ruler zooms. Drag pans, Shift+drag measures.")
    @span = second_update if @span < 0
    ui.column(gap: 10, width: CUI.grow, max_width: 1000) do
      native ui.trace_view("trace", TRACKS, TRACKS.size, @spans, @spans.size, pointerof(@trace_view), pointerof(@span),
        markers: MARKERS, marker_count: MARKERS.size, height: 320)
    end
  end

  # The span of the update in the second frame.
  private def second_update : Int32
    @spans.index! { |span| String.new(span.name) == "Update" && 0.016 < span.start < 0.03 }
  end

  private def waterfall(ui)
    section(ui, "Network waterfall", "Hover a bar for its timing; Up and Down move the selection.")
    ui.column(gap: 10, width: CUI.grow, max_width: 1000) do
      native ui.waterfall("net", REQUESTS, REQUESTS.size, selected: pointerof(@request), height: 340,
        dom_loaded: 0.395, loaded: 0.68)
    end
  end

  private def graphs(ui)
    section(ui, "Dependency graph", "Hover a node to light up its neighbours; wheel zooms, F fits.")
    ui.column(gap: 10, width: CUI.grow, max_width: 1000) do
      native ui.graph_view("deps", MODULES, MODULES.size, DEPENDENCIES, DEPENDENCIES.size, selected: pointerof(@module),
        height: 340)
    end
    section(ui, "Commit graph", "Branch lanes, merges and refs; only the rows in view are built.")
    ui.column(gap: 10, width: CUI.grow, max_width: 920) do
      native ui.commit_graph("history", HISTORY, HISTORY.size, selected: pointerof(@commit), height: 320)
    end
  end

  private def pipeline(ui)
    section(ui, "Pipeline", "Stages of jobs; a stage sums up its jobs.")
    ui.column(gap: 10, width: CUI.grow, max_width: 920) do
      native ui.pipeline("run", STAGES, STAGES.size, JOBS, JOBS.size, selected: pointerof(@job))
    end
    section(ui, "Problems", "Grouped by file; filter by severity or text, Enter opens.")
    ui.column(gap: 10, width: CUI.grow, max_width: 760) do
      native ui.problems("problems", PROBLEMS, PROBLEMS.size, height: 300)
    end
  end

  private def query(ui)
    section(ui, "Query builder", "Nested all and any groups.")
    ui.column(gap: 10, width: CUI.grow, max_width: 720) do
      native ui.query_builder("filter", FIELDS, FIELDS.size, @conditions, pointerof(@condition_count), MAX_CONDITIONS)
      text = CUI::TextBuffer.new(capacity: 255)
      LibCUI.query_text(FIELDS, FIELDS.size, @conditions, @condition_count, text, text.capacity + 1)
      ui.text(text.value, size: 12, color: :text_muted)
    end
  end
end
