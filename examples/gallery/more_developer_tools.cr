require "./page"

class Gallery::MoreDeveloperTools < Gallery::Page
  title "More developer tools", :bug

  # The page has its own clock, so it looks the same every day.
  NOW       = 1794211200
  LOG_START = 1794240000

  TESTS = [
    native(TestItem.new(name: "layout")),
    native(TestItem.new(name: "row distributes extra space", depth: 1, status: :passed, duration: 0.004)),
    native(TestItem.new(name: "wraps to the next line", depth: 1, status: :passed, duration: 0.006)),
    native(TestItem.new(name: "mirrors under right to left", depth: 1, status: :failed, duration: 0.012,
      message: "expected x = 412, got 388 (padding not mirrored)")),
    native(TestItem.new(name: "text")),
    native(TestItem.new(name: "shapes Persian", depth: 1, status: :passed, duration: 0.21)),
    native(TestItem.new(name: "ellipsis keeps whole characters", depth: 1, status: :passed, duration: 0.003)),
    native(TestItem.new(name: "bidi brackets", depth: 1, status: :skipped, duration: -1)),
    native(TestItem.new(name: "renderer")),
    native(TestItem.new(name: "software", depth: 1)),
    native(TestItem.new(name: "rounded corners", depth: 2, status: :passed, duration: 0.031)),
    native(TestItem.new(name: "soft shadows", depth: 2, status: :running, duration: -1)),
    native(TestItem.new(name: "OpenGL", depth: 1)),
    native(TestItem.new(name: "atlas growth", depth: 2, status: :pending, duration: -1)),
    native(TestItem.new(name: "slow gradient path", depth: 2, status: :passed, duration: 1.42)),
  ]

  CART = [
    "function total(cart) {",
    "  let sum = 0;",
    "  for (const item of cart.items) {",
    "    sum += item.price * item.qty;",
    "  }",
    "  return sum;",
  ]
  CHECKOUT = [
    "export function checkout(user) {",
    "  const cart = carts.get(user.id);",
    "  const amount = total(cart);",
    "  return charge(user, amount);",
  ]
  FRAMES = [
    native(StackFrame.new(function: "total", file: "src/cart.js", line: 3, column: 29, source: CART,
      source_count: CART.size, source_first: 1)),
    native(StackFrame.new(function: "checkout", file: "src/checkout.js", line: 3, column: 18, source: CHECKOUT,
      source_count: CHECKOUT.size, source_first: 1)),
    native(StackFrame.new(function: "handle", file: "node_modules/express/lib/router/layer.js", line: 95, column: 5, external: true)),
    native(StackFrame.new(function: "next", file: "node_modules/express/lib/router/route.js", line: 149, column: 13, external: true)),
    native(StackFrame.new(function: "dispatch", file: "node_modules/express/lib/router/index.js", line: 284, column: 15, external: true)),
    native(StackFrame.new(function: "onRequest", file: "src/server.js", line: 41, column: 9)),
  ]

  SOURCE = <<-C.lines
    #include "cui_internal.h"

    /* the width a component asks for */
    static float measure(cui_node *n) {
        float w = n->pad[1] + n->pad[3];
        for (int c = n->first; c >= 0; c = next(c))
            w += width_of(c) + n->gap;
        return w - n->gap;
    }

    void cui__layout(cui_ctx *ui) {
        for (int i = 0; i < ui->node_count; i++)
            measure(&ui->nodes[i]);
        place(ui, 0);  /* the root */
    }
    C
  # The commit of each line.
  BLAME   = [0, 0, 1, 1, 2, 2, 2, 1, 1, 0, 3, 3, 4, 3, 3]
  COMMITS = [
    native(BlameCommit.new(hash: "a1b2c3d4e5", author: "Maya Okafor", summary: "First layout pass", time: 1730000000)),
    native(BlameCommit.new(hash: "b2c3d4e5f6", author: "Jonas Berg", summary: "Measure: count padding once", time: 1760000000)),
    native(BlameCommit.new(hash: "c3d4e5f6a7", author: "Priya Nair", summary: "Gaps between children", time: 1790000000)),
    native(BlameCommit.new(hash: "d4e5f6a7b8", author: "Omid Saadat", summary: "Layout entry point", time: 1793000000)),
    native(BlameCommit.new(hash: "e5f6a7b8c9", author: "Aiko Tanaka", summary: "Measure every node", time: 1794100000)),
  ]

  COVERAGE = [
    coverage("src/core/layout.c", {1840, 1702}, {620, 541}, {88, 86}),
    coverage("src/core/state.c", {420, 401}, {96, 90}, {31, 31}),
    coverage("src/core/draw.c", {960, 610}, {300, 160}, {54, 40}),
    coverage("src/text/shape.c", {2210, 1490}, {802, 411}, {120, 88}),
    coverage("src/text/atlas.c", {640, 598}, {140, 131}, {30, 30}),
    coverage("src/render/gl.c", {1300, 410}, {260, 60}, {70, 22}),
    coverage("src/render/software.c", {2400, 2210}, {900, 799}, {140, 136}),
    coverage("src/main.c", {120, 120}, {10, 10}, {4, 4}),
  ]

  USER = [
    native(ApiParam.new(name: "id", in_: "path", type_: "string", required: true, description: "The user's id")),
    native(ApiParam.new(name: "fields", in_: "query", type_: "string", description: "Comma separated fields to return")),
  ]
  PAGE = [
    native(ApiParam.new(name: "limit", in_: "query", type_: "integer", description: "At most this many, default 20")),
    native(ApiParam.new(name: "cursor", in_: "query", type_: "string", description: "From a previous page")),
  ]
  ENDPOINTS = [
    native(ApiEndpoint.new(method: "GET", path: "/users", summary: "List users", tag: "Users", params: PAGE, param_count: 2)),
    native(ApiEndpoint.new(method: "POST", path: "/users", summary: "Create a user", tag: "Users")),
    native(ApiEndpoint.new(method: "GET", path: "/users/{id}", summary: "Get a user", tag: "Users", params: USER, param_count: 2)),
    native(ApiEndpoint.new(method: "PATCH", path: "/users/{id}", summary: "Update a user", tag: "Users", params: USER, param_count: 1)),
    native(ApiEndpoint.new(method: "DELETE", path: "/users/{id}", summary: "Delete a user", tag: "Users", params: USER, param_count: 1)),
    native(ApiEndpoint.new(method: "GET", path: "/orders", summary: "List orders", tag: "Orders", params: PAGE, param_count: 2)),
    native(ApiEndpoint.new(method: "PUT", path: "/orders/{id}/status", summary: "Set an order's status", tag: "Orders")),
    native(ApiEndpoint.new(method: "GET", path: "/v1/orders", summary: "List orders (old)", tag: "Orders", deprecated: true)),
  ]

  ENVIRONMENTS = %w[Development Staging Production]
  FLAGS        = [
    flag("new-checkout", "Single-page checkout with saved cards", {true, true, false}, {0, 25, 0}),
    flag("dark-mode-default", "Start new accounts in dark mode", {true, false, false}),
    flag("search-v2", "Ranked search with typo tolerance", {true, true, true}, {0, 100, 5}),
    flag("export-pdf", "Export reports as PDF", {false, false, false}),
  ]

  DAYS = 90
  # The share of each day a service was up, or -1 before it existed.
  UPTIMES = {
    "API"      => Array.new(DAYS) { |day| day == 61 ? 0.962_f32 : day % 17 == 5 ? 0.9985_f32 : 1_f32 },
    "Website"  => Array.new(DAYS) { |day| day == 44 ? 0.93_f32 : 1_f32 },
    "Database" => Array.new(DAYS) { |day| day == 88 ? 0.97_f32 : day % 23 == 9 ? 0.995_f32 : 1_f32 },
    "CDN"      => Array.new(DAYS) { |day| day < 20 ? -1_f32 : 1_f32 },
  }
  SERVICES = UPTIMES.map { |name, days| native UptimeService.new(name: name, days: days, day_count: days.size) }

  # Log lines of each quarter of an hour in a day, with an incident.
  QUARTERS = 96
  INFOS    = Array.new(QUARTERS) { |index| (120 + 80 * Math.sin(index / 96 * 6.28 * 2) + index * 37 % 23).to_f32 }
  WARNINGS = Array.new(QUARTERS) { |index| 12_f32 + index * 13 % 9 + (60 < index < 70 ? 40 : 0) }
  ERRORS   = Array.new(QUARTERS) { |index| 0_f32 + index * 7 % 5 + (62 < index < 67 ? 30 : 0) }
  LOGS     = [
    native(HistogramSeries.new(name: "Info", counts: INFOS, tone: :info)),
    native(HistogramSeries.new(name: "Warning", counts: WARNINGS, tone: :warning)),
    native(HistogramSeries.new(name: "Error", counts: ERRORS, tone: :danger)),
  ]

  MAX_PARAMS = 8

  @pattern = CUI::TextBuffer.new(%q((?<user>[\w.]+)@(?<host>[\w-]+)\.(com|org)), capacity: 127)
  @sample = CUI::TextBuffer.new(<<-TEXT, capacity: 1023)
    Contact maya.okafor@example.com or jonas@cui-lib.org for access.
    Old address: priya@legacy.net (no longer read).
    Support: help@example.com
    TEXT
  @method = 1
  @url = CUI::TextBuffer.new("https://api.example.com/v1/orders?status=open&limit=20", capacity: 255)
  @params = Array(LibCUI::KvPair).new(MAX_PARAMS, LibCUI::KvPair.new)
  @param_count = 0
  @endpoint = 2
  @flags : Array(LibCUI::FeatureFlag) = FLAGS.dup
  @from : Float64 = LOG_START + 3600 * 5.0
  @to : Float64 = LOG_START + 3600 * 7.5

  def initialize(gallery)
    super
    read_params
  end

  # Each pair is how many there are, and how many ran.
  private def self.coverage(path, lines, branches, functions) : LibCUI::CoverageFile
    native CoverageFile.new(path: path, lines: lines[0], lines_hit: lines[1], branches: branches[0],
      branches_hit: branches[1], functions: functions[0], functions_hit: functions[1])
  end

  private def self.flag(key, description, on, rollout = {0, 0, 0}) : LibCUI::FeatureFlag
    native FeatureFlag.new(key: key, description: description,
      on: StaticArray(Bool, 8).new { |environment| on[environment]? || false },
      rollout: StaticArray(Int32, 8).new { |environment| rollout[environment]? || 0 })
  end

  def render(ui : CUI::Frame)
    section(ui, "Test explorer", "Suites fold; hover a row to run it; filter by status or name.")
    ui.column(gap: 10, width: CUI.grow, max_width: 760) do
      native ui.test_explorer("tests", TESTS, TESTS.size, height: 500)
    end
    section(ui, "Stack trace", "Library frames fold; a frame with source opens; copy the trace.")
    ui.column(gap: 10, width: CUI.grow, max_width: 760) do
      native ui.stack_trace("trace", FRAMES, FRAMES.size, title: "TypeError",
        message: "Cannot read properties of undefined (reading 'items')", lang: "js")
    end
    history(ui)
    section(ui, "Regex tester", "Matches and groups are marked as you type.")
    ui.column(gap: 10, width: CUI.grow, max_width: 760) do
      native ui.regex_tester("rx", @pattern, @pattern.capacity + 1, @sample, @sample.capacity + 1, height: 110)
    end
    api(ui)
    services(ui)
  end

  private def history(ui)
    section(ui, "Blame", "Hover the gutter to mark a commit's lines; click it to open the commit.")
    ui.column(gap: 10, width: CUI.grow, max_width: 900) do
      native ui.blame("blame", SOURCE, BLAME, SOURCE.size, COMMITS, COMMITS.size, lang: "c", now: NOW, height: 320,
        first_line: 120)
    end
    section(ui, "Coverage", "Folders sum up their files; click a column to sort.")
    ui.column(gap: 10, width: CUI.grow, max_width: 820) do
      native ui.coverage("cov", COVERAGE, COVERAGE.size, height: 372)
    end
  end

  private def api(ui)
    section(ui, "HTTP request bar", "The parameters table and the URL stay in step.", components: ["HTTP request bar", "Response status"])
    ui.column(gap: 12, width: CUI.grow, max_width: 760) do
      bar = native ui.request_bar("req", pointerof(@method), @url, @url.capacity + 1)
      read_params if bar.changed
      if native ui.kv_editor("params", @params, pointerof(@param_count), MAX_PARAMS)
        LibCUI.url_set_params(@url, @url.capacity + 1, @params, @param_count)
      end
      native ui.response_status(201, 0.142, 18_400)
    end
    section(ui, "API explorer", "Click an endpoint for its parameters.")
    ui.column(gap: 10, width: CUI.grow, max_width: 820) do
      native ui.api_explorer("api", ENDPOINTS, ENDPOINTS.size, selected: pointerof(@endpoint))
    end
  end

  private def read_params
    @param_count = LibCUI.url_params(@url, @params, MAX_PARAMS)
  end

  private def services(ui)
    section(ui, "Feature flags", "A switch per environment; click a share to change it.")
    ui.column(gap: 10, width: CUI.grow, max_width: 860) do
      native ui.feature_flags("flags", @flags, @flags.size, ENVIRONMENTS, ENVIRONMENTS.size)
    end
    section(ui, "Uptime", "One bar per day; hover for the day.")
    ui.column(gap: 10, width: CUI.grow, max_width: 860) do
      native ui.uptime("status", SERVICES, SERVICES.size, last_day: Page.date(2026, 11, 9))
    end
    section(ui, "Time histogram", "Drag to select a range; click to clear it.")
    ui.column(gap: 10, width: CUI.grow, max_width: 900) do
      native ui.time_histogram("logs", LOG_START, 900, QUARTERS, LOGS, LOGS.size, pointerof(@from), pointerof(@to),
        utc: true, height: 150)
    end
  end
end
