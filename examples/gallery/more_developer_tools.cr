require "uri"
require "./page"

class Gallery::MoreDeveloperTools < Gallery::Page
  title "More developer tools", :bug

  # The page has its own clock, so it looks the same every day.
  NOW       = Time.unix(1794211200)
  LOG_START = Time.unix(1794240000)

  TESTS = [
    CUI::TestItem.new("layout"),
    CUI::TestItem.new("row distributes extra space", 1, :passed, 0.004.seconds),
    CUI::TestItem.new("wraps to the next line", 1, :passed, 0.006.seconds),
    CUI::TestItem.new("mirrors under right to left", 1, :failed, 0.012.seconds, "expected x = 412, got 388 (padding not mirrored)"),
    CUI::TestItem.new("text"),
    CUI::TestItem.new("shapes Persian", 1, :passed, 0.21.seconds),
    CUI::TestItem.new("ellipsis keeps whole characters", 1, :passed, 0.003.seconds),
    CUI::TestItem.new("bidi brackets", 1, :skipped),
    CUI::TestItem.new("renderer"),
    CUI::TestItem.new("software", 1),
    CUI::TestItem.new("rounded corners", 2, :passed, 0.031.seconds),
    CUI::TestItem.new("soft shadows", 2, :running),
    CUI::TestItem.new("OpenGL", 1),
    CUI::TestItem.new("atlas growth", 2, :pending),
    CUI::TestItem.new("slow gradient path", 2, :passed, 1.42.seconds),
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
    CUI::StackFrame.new("total", "src/cart.js", 3, 29, source: CART),
    CUI::StackFrame.new("checkout", "src/checkout.js", 3, 18, source: CHECKOUT),
    CUI::StackFrame.new("handle", "node_modules/express/lib/router/layer.js", 95, 5, external: true),
    CUI::StackFrame.new("next", "node_modules/express/lib/router/route.js", 149, 13, external: true),
    CUI::StackFrame.new("dispatch", "node_modules/express/lib/router/index.js", 284, 15, external: true),
    CUI::StackFrame.new("onRequest", "src/server.js", 41, 9),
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
  LINE_COMMITS = [0, 0, 1, 1, 2, 2, 2, 1, 1, 0, 3, 3, 4, 3, 3]
  COMMITS      = [
    CUI::BlameCommit.new("a1b2c3d4e5", "Maya Okafor", "First layout pass", Time.unix(1730000000)),
    CUI::BlameCommit.new("b2c3d4e5f6", "Jonas Berg", "Measure: count padding once", Time.unix(1760000000)),
    CUI::BlameCommit.new("c3d4e5f6a7", "Priya Nair", "Gaps between children", Time.unix(1790000000)),
    CUI::BlameCommit.new("d4e5f6a7b8", "Omid Saadat", "Layout entry point", Time.unix(1793000000)),
    CUI::BlameCommit.new("e5f6a7b8c9", "Aiko Tanaka", "Measure every node", Time.unix(1794100000)),
  ]

  BLAME = CUI::Blame.new(SOURCE, LINE_COMMITS, COMMITS, language: "c")

  COVERAGE = [
    CUI::CoverageFile.new("src/core/layout.c", 1840, 1702, 620, 541, 88, 86),
    CUI::CoverageFile.new("src/core/state.c", 420, 401, 96, 90, 31, 31),
    CUI::CoverageFile.new("src/core/draw.c", 960, 610, 300, 160, 54, 40),
    CUI::CoverageFile.new("src/text/shape.c", 2210, 1490, 802, 411, 120, 88),
    CUI::CoverageFile.new("src/text/atlas.c", 640, 598, 140, 131, 30, 30),
    CUI::CoverageFile.new("src/render/gl.c", 1300, 410, 260, 60, 70, 22),
    CUI::CoverageFile.new("src/render/software.c", 2400, 2210, 900, 799, 140, 136),
    CUI::CoverageFile.new("src/main.c", 120, 120, 10, 10, 4, 4),
  ]

  USER = [
    CUI::ApiParam.new("id", "path", "string", true, "The user's id"),
    CUI::ApiParam.new("fields", "query", "string", false, "Comma separated fields to return"),
  ]
  PAGE = [
    CUI::ApiParam.new("limit", "query", "integer", false, "At most this many, default 20"),
    CUI::ApiParam.new("cursor", "query", "string", false, "From a previous page"),
  ]
  ENDPOINTS = [
    CUI::ApiEndpoint.new("GET", "/users", "List users", "Users", PAGE),
    CUI::ApiEndpoint.new("POST", "/users", "Create a user", "Users"),
    CUI::ApiEndpoint.new("GET", "/users/{id}", "Get a user", "Users", USER),
    CUI::ApiEndpoint.new("PATCH", "/users/{id}", "Update a user", "Users", USER.first(1)),
    CUI::ApiEndpoint.new("DELETE", "/users/{id}", "Delete a user", "Users", USER.first(1)),
    CUI::ApiEndpoint.new("GET", "/orders", "List orders", "Orders", PAGE),
    CUI::ApiEndpoint.new("PUT", "/orders/{id}/status", "Set an order's status", "Orders"),
    CUI::ApiEndpoint.new("GET", "/v1/orders", "List orders (old)", "Orders", deprecated: true),
  ]

  ENVIRONMENTS = %w[Development Staging Production]
  FLAGS        = [
    flag("new-checkout", "Single-page checkout with saved cards", {true, true, false}, {100, 25, 100}),
    flag("dark-mode-default", "Start new accounts in dark mode", {true, false, false}),
    flag("search-v2", "Ranked search with typo tolerance", {true, true, true}, {100, 100, 5}),
    flag("export-pdf", "Export reports as PDF", {false, false, false}),
  ]

  DAYS = 90
  # The share of each day a service was up, or `nil` before it existed.
  SERVICES = {
    "API"      => Array.new(DAYS) { |day| day == 61 ? 0.962 : day % 17 == 5 ? 0.9985 : 1.0 },
    "Website"  => Array.new(DAYS) { |day| day == 44 ? 0.93 : 1.0 },
    "Database" => Array.new(DAYS) { |day| day == 88 ? 0.97 : day % 23 == 9 ? 0.995 : 1.0 },
    "CDN"      => Array.new(DAYS) { |day| day < 20 ? nil : 1.0 },
  }.map { |name, days| CUI::UptimeService.new(name, days.map(&.as(Float64?))) }

  # Log lines of each quarter of an hour in a day, with an incident.
  QUARTERS = 96
  INFOS    = Array.new(QUARTERS) { |index| (120 + 80 * Math.sin(index / 96 * 6.28 * 2) + index * 37 % 23).to_f32 }
  WARNINGS = Array.new(QUARTERS) { |index| 12_f32 + index * 13 % 9 + (60 < index < 70 ? 40 : 0) }
  ERRORS   = Array.new(QUARTERS) { |index| 0_f32 + index * 7 % 5 + (62 < index < 67 ? 30 : 0) }
  LOGS     = [
    CUI::HistogramSeries.new("Info", INFOS, :info),
    CUI::HistogramSeries.new("Warning", WARNINGS, :warning),
    CUI::HistogramSeries.new("Error", ERRORS, :danger),
  ]

  @pattern = CUI::TextBuffer.new(%q((?<user>[\w.]+)@(?<host>[\w-]+)\.(com|org)), capacity: 127)
  @sample = CUI::TextBuffer.new(<<-TEXT, capacity: 1023)
    Contact maya.okafor@example.com or jonas@cui-lib.org for access.
    Old address: priya@legacy.net (no longer read).
    Support: help@example.com
    TEXT
  @method = CUI::HttpMethod::Post
  @url = CUI::TextBuffer.new("https://api.example.com/v1/orders?status=open&limit=20", capacity: 255)
  @params = [] of CUI::KeyValue
  @endpoint : Int32? = 2
  @flags : Array(CUI::FeatureFlag) = FLAGS
  @range : Range(Time, Time)? = (LOG_START + 5.hours)..(LOG_START + 7.5.hours)

  def initialize(gallery)
    super
    read_params
  end

  private def self.flag(key, description, on, rollout = {100, 100, 100}) : CUI::FeatureFlag
    CUI::FeatureFlag.new(key, on.map_with_index { |state, index| CUI::FlagState.new(state, rollout[index]) }.to_a, description)
  end

  def render(ui : CUI::Frame)
    section(ui, "Test explorer", "Suites fold; hover a row to run it; filter by status or name.")
    ui.column(gap: 10, width: CUI.grow, max_width: 760) do
      ui.test_explorer("tests", TESTS, height: 500)
    end
    section(ui, "Stack trace", "Library frames fold; a frame with source opens; copy the trace.")
    ui.column(gap: 10, width: CUI.grow, max_width: 760) do
      ui.stack_trace("trace", FRAMES, title: "TypeError",
        message: "Cannot read properties of undefined (reading 'items')", language: "js")
    end
    history(ui)
    section(ui, "Regex tester", "Matches and groups are marked as you type.")
    ui.column(gap: 10, width: CUI.grow, max_width: 760) do
      ui.regex_tester("rx", @pattern, @sample, height: 110)
    end
    api(ui)
    services(ui)
  end

  private def history(ui)
    section(ui, "Blame", "Hover the gutter to mark a commit's lines; click it to open the commit.")
    ui.column(gap: 10, width: CUI.grow, max_width: 900) do
      ui.blame("blame", BLAME, now: NOW, height: 320, first_line: 120)
    end
    section(ui, "Coverage", "Folders sum up their files; click a column to sort.")
    ui.column(gap: 10, width: CUI.grow, max_width: 820) do
      ui.coverage("cov", COVERAGE, height: 372)
    end
  end

  private def api(ui)
    section(ui, "HTTP request bar", "The parameters table and the URL stay in step.", components: ["HTTP request bar", "Response status"])
    ui.column(gap: 12, width: CUI.grow, max_width: 760) do
      bar = ui.request_bar("req", @method, @url)
      @method = bar.method
      read_params if bar.changed
      params = ui.key_value_editor("params", @params, capacity: 8)
      if params != @params
        @params = params
        write_params
      end
      ui.response_status(201, 0.142.seconds, 18_400)
    end
    section(ui, "API explorer", "Click an endpoint for its parameters.")
    ui.column(gap: 10, width: CUI.grow, max_width: 820) do
      @endpoint = ui.api_explorer("api", ENDPOINTS, @endpoint).selected
    end
  end

  private def read_params
    query = @url.value.partition('?').last
    @params = URI::Params.parse(query).map { |key, value| CUI::KeyValue.new(key, value) }
  end

  private def write_params
    query = URI::Params.build do |form|
      @params.each { |pair| form.add(pair.key, pair.value) if pair.enabled && !pair.key.empty? }
    end
    url = @url.value.partition('?').first
    url = "#{url}?#{query}" unless query.empty?
    @url.value = url if url.bytesize <= @url.capacity
  end

  private def services(ui)
    section(ui, "Feature flags", "A switch per environment; click a share to change it.")
    ui.column(gap: 10, width: CUI.grow, max_width: 860) do
      @flags = ui.feature_flags("flags", @flags, ENVIRONMENTS).flags
    end
    section(ui, "Uptime", "One bar per day; hover for the day.")
    ui.column(gap: 10, width: CUI.grow, max_width: 860) do
      ui.uptime("status", SERVICES, last_day: Time.utc(2026, 11, 9))
    end
    section(ui, "Time histogram", "Drag to select a range; click to clear it.")
    ui.column(gap: 10, width: CUI.grow, max_width: 900) do
      @range = ui.time_histogram("logs", LOG_START, 15.minutes, LOGS, @range, height: 150).selected
    end
  end
end
