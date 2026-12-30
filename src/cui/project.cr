module CUI
  alias Severity = LibCUI::Severity
  alias JobStatus = LibCUI::JobStatus
  alias QueryType = LibCUI::QueryType
  alias GraphEdgeStyle = LibCUI::GraphEdgeStyle

  # A pair of `Frame#key_value_editor`. A *secret* value shows as dots.
  record KeyValue, key : String, value : String = "", enabled : Bool = true, secret : Bool = false

  # A message of a compiler or linter, for `Frame#problems`. Lines and columns
  # start at 1, and 0 leaves them out.
  record Diagnostic, severity : Severity, message : String, file : String? = nil, line : Int32 = 0,
    column : Int32 = 0, source : String? = nil, code : String? = nil

  # The state of `Frame#problems`. *activated* was opened in this frame, and *shown*
  # counts the ones that pass its filters.
  record ProblemsResult, selected : Int32?, activated : Int32?, shown : Int32

  # A job of `Frame#pipeline`. *stage* is the index of its stage. Without a
  # *duration* it has not run.
  record PipelineJob, name : String, stage : Int32, status : JobStatus = JobStatus::Pending,
    duration : Time::Span? = nil, allow_failure : Bool = false

  # The state after a list whose rows can be opened. Pass *selected* to the next
  # frame. *clicked* and *activated*, by a double click or Enter, happened in this
  # one.
  record ListResult, selected : Int32?, clicked : Int32?, activated : Int32?, hovered : Int32?

  # A field that rules of a `Query` can test. *choices* are for
  # `QueryType::Choice`.
  record QueryField, name : String, type : QueryType = QueryType::Text, choices : Array(String)? = nil

  # Conditions in nested groups, edited by `Frame#query_builder`. Keep the instance
  # across frames.
  #
  # ```
  # query = CUI::Query.new([CUI::QueryField.new("Title"), CUI::QueryField.new("Votes", :number)])
  # ui.query_builder("filter", query)
  # posts.select { |post| query.matches?([post.title, post.votes.to_s]) }
  # ```
  class Query
    getter fields : Array(QueryField)
    # The most groups and rules that it holds.
    getter capacity : Int32
    @count = 0
    @depth = 1
    @names : Array(Array(UInt8*))
    @native : Array(LibCUI::QueryField)
    @nodes : Array(LibCUI::QueryNode)

    def initialize(@fields : Array(QueryField), *, @capacity : Int32 = 64)
      raise ArgumentError.new("Expected fields and a positive capacity") if fields.empty? || capacity <= 0
      @names = fields.map { |field| (field.choices || [] of String).map(&.to_unsafe) }
      @native = fields.map_with_index do |field, index|
        LibCUI::QueryField.new(name: field.name.to_unsafe, type_: field.type,
          choices: @names[index].to_unsafe, choice_count: @names[index].size)
      end
      @nodes = Array(LibCUI::QueryNode).new(capacity, LibCUI::QueryNode.new)
      clear
    end

    # Removes all rules.
    def clear : Nil
      @nodes.fill(LibCUI::QueryNode.new)
      @nodes[0] = LibCUI::QueryNode.new(group: true)
      @count = 1
      @depth = 1
    end

    # Adds a rule to the outer group, or to the `#group` it is in. *operator* is
    # one of `.operators` for the type of the *field*, which is an index.
    def add(field : Int32, operator : String, value : String = "") : Nil
      raise ArgumentError.new("Invalid field") unless 0 <= field < fields.size
      index = Query.operators(fields[field].type).index(operator)
      raise ArgumentError.new("Invalid operator #{operator.inspect}") unless index
      node = LibCUI::QueryNode.new(depth: @depth, field: field, op: index)
      node.value = CUI.chars(value, node.value)
      append(node)
    end

    # Puts the rules that the block adds in a group of their own, of which all have
    # to match, or *any*.
    #
    # ```
    # query.add(0, "is", "Open")
    # query.group(any: true) do
    #   query.add(1, "contains", "me")
    #   query.add(2, ">", "2")
    # end
    # ```
    def group(*, any : Bool = false, &) : Nil
      depth = @depth
      append(LibCUI::QueryNode.new(depth: depth, group: true, any: any))
      @depth += 1
      begin
        yield
      ensure
        # The block can clear the query, which leaves the group.
        @depth = Math.min(@depth, depth)
      end
    end

    private def append(node) : Nil
      raise ArgumentError.new("The query is full") if @count == capacity
      @nodes[@count] = node
      @count += 1
    end

    # The number of rules, without the groups.
    def size : Int32
      @nodes.first(@count).count { |node| !node.group }
    end

    # The operators for values of a type, such as `"contains"` or `">="`.
    def self.operators(type : QueryType) : Array(String)
      (0..).each.map { |index| LibCUI.query_op_name(type, index) }.take_while { |name| !name.null? }
        .map { |name| String.new(name) }.to_a
    end

    # Does a record match, given its value of each field as text?
    def matches?(values : Array(String)) : Bool
      raise ArgumentError.new("Expected #{fields.size} values, got #{values.size}") unless values.size == fields.size
      LibCUI.query_match(@native, @native.size, @nodes, @count, values.map(&.to_unsafe))
    end

    # The query as a sentence.
    def to_s(io : IO) : Nil
      text = Bytes.new(capacity * 256)
      LibCUI.query_text(@native, @native.size, @nodes, @count, text, LibC::SizeT.new(text.size))
      io << String.new(text.to_unsafe)
    end

    # :nodoc:
    def edit(&) : Bool
      yield @native.to_unsafe, @native.size, @nodes.to_unsafe, pointerof(@count), capacity
    end
  end

  # The state after `Frame#schedule_picker`. *next_run* is the time of the next
  # run.
  record ScheduleResult, changed : Bool, valid : Bool, next_run : Time?

  # An action of `Frame#keymap`. *category* is the index of its category.
  record KeyBinding, shortcut : Shortcut, action : String, category : Int32 = 0

  # The *clicked* key of `Frame#keymap`, the number of bindings that repeat the
  # shortcut of another, and the *modifiers* to keep when they were given.
  record KeymapResult, clicked : Key?, conflicts : Int32, modifiers : Modifiers?

  # A row of `Frame#commit_graph`. *parents* has the rows of up to two parents,
  # which come later. *refs* are names separated by commas.
  record Commit, sha : String, message : String, parents : Array(Int32) = [] of Int32,
    author : String? = nil, date : String? = nil, refs : String? = nil

  # A node of `Frame#graph_view`.
  record GraphNode, label : String, detail : String? = nil, tone : Tone = Tone::Neutral

  # An arrow of `Frame#graph_view` between two nodes, given by their indexes.
  # *weight* multiplies its width.
  record GraphEdge, from : Int32, to : Int32, label : String? = nil, weight : Float64 | Int32 = 1,
    style : GraphEdgeStyle = GraphEdgeStyle::Solid, tone : Tone = Tone::Neutral

  # The first time after *time* that matches a cron expression, in the zone of
  # *time*. `nil` when it is invalid or has no run within five years.
  #
  # When the clock goes back, an expression for every hour, or with a step such as
  # `*/2`, also runs in the repeated hour, and one with fixed hours runs once. A
  # fixed time that the clock skips runs as much after the change.
  def self.next_cron_run(expression : String, after time : Time) : Time?
    zone = time.location
    if expression.split[1]?.try(&.starts_with?('*'))
      seconds = elapsed_cron_run(expression, time.to_unix, zone)
    else
      seconds = clock_cron_run(expression, time.to_unix, zone)
    end
    Time.unix(seconds).in(zone) if seconds
  end

  # CUI counts with one offset, so the search starts again at each change of it.
  private def self.elapsed_cron_run(expression : String, after : Int64, zone : Time::Location) : Int64?
    offset = offset_at(after, zone)
    loop do
      return unless LibCUI.cron_next(expression, after, offset // 60, out run)
      return run if offset_at(run, zone) == offset
      change = (after + 1..run).bsearch { |second| offset_at(second, zone) != offset } || run
      after, offset = change - 1, offset_at(change, zone)
    end
  end

  # Searches the times that a clock on the wall shows.
  private def self.clock_cron_run(expression : String, after : Int64, zone : Time::Location) : Int64?
    # A time skipped within the last day can still be due.
    wall = after + Math.min(offset_at(after, zone), offset_at(after - 86_400, zone))
    while LibCUI.cron_next(expression, wall, 0, out following)
      run = clock_to_unix(following, zone)
      return run if run > after
      wall = following
    end
  end

  # The first moment when the clock shows *wall*, given as if it was in UTC.
  private def self.clock_to_unix(wall : Int64, zone : Time::Location) : Int64
    before = offset_at(wall - 86_400, zone)
    later = offset_at(wall + 86_400, zone)
    {before, later}.each do |offset|
      return wall - offset if offset_at(wall - offset, zone) == offset
    end
    wall - before
  end

  private def self.offset_at(seconds : Int64, zone : Time::Location) : Int32
    zone.lookup(seconds).offset
  end

  # :nodoc:
  #
  # Text in the fixed size of a C field, which ends with a zero.
  def self.chars(text : String, field : StaticArray(UInt8, N)) : StaticArray(UInt8, N) forall N
    if text.bytesize >= N || text.includes?('\0')
      raise ArgumentError.new("Expected text of up to #{N - 1} bytes without NUL")
    end
    field.fill(0_u8)
    text.to_slice.copy_to(field.to_slice)
    field
  end

  # :nodoc:
  def self.text(field : StaticArray(UInt8, N)) : String forall N
    bytes = field.to_slice
    String.new(bytes[0, bytes.index(0_u8) || N])
  end
end

class CUI::Frame
  # Rows of keys and values, such as the headers of a request. Typing in the empty
  # row at the end adds a pair, up to *capacity*. Returns the pairs to keep for the
  # next frame.
  #
  # Keys have up to 63 bytes and values up to 255.
  def key_value_editor(id : String, pairs : Array(KeyValue), *, capacity : Int32 = 64,
                       toggles : Bool = true, secrets : Bool = true, read_only : Bool = false,
                       key_placeholder : String? = nil, value_placeholder : String? = nil,
                       width : Size | Number? = nil) : Array(KeyValue)
    entries = pairs.map do |pair|
      entry = LibCUI::KvPair.new(enabled: pair.enabled, secret: pair.secret)
      entry.key = CUI.chars(pair.key, entry.key)
      entry.value = CUI.chars(pair.value, entry.value)
      entry
    end
    room = Math.max(pairs.size, Math.min(pairs.size + 1, capacity))
    slots = roomy(entries, room)
    count = pairs.size
    opts = LibCUI::KvEditorOpts.new(no_toggles: !toggles, no_secrets: !secrets, read_only: read_only,
      width: extent(width))
    opts.key_placeholder = cstr(key_placeholder)
    opts.value_placeholder = cstr(value_placeholder)
    return pairs unless LibCUI.kv_editor_ex(self, id, slots, pointerof(count), room, pointerof(opts))
    Array.new(count) do |index|
      slot = slots[index]
      KeyValue.new(CUI.text(slot.key), CUI.text(slot.value), slot.enabled, slot.secret)
    end
  end

  # Messages of compilers and linters by file, with filters. A negative *height*
  # fills the space.
  def problems(id : String, diagnostics : Array(Diagnostic), *, toolbar : Bool = true,
               width : Size | Number? = nil, height : Number = 0) : ProblemsResult
    entries = diagnostics.map do |entry|
      LibCUI::Diagnostic.new(severity: entry.severity, message: cstr(entry.message), file: cstr(entry.file),
        line: entry.line, column: entry.column, source: cstr(entry.source), code: cstr(entry.code))
    end
    opts = LibCUI::ProblemsOpts.new(width: extent(width), height: height.to_f32, no_toolbar: !toolbar)
    result = LibCUI.problems_ex(self, id, kept(entries), entries.size, pointerof(opts))
    ProblemsResult.new(found(result.selected), found(result.activated), result.shown)
  end

  # The jobs of a build in columns by stage. Its result has no activated one.
  #
  # ```
  # selected = ui.pipeline("build", %w[Test Deploy], jobs, selected).selected
  # ```
  def pipeline(id : String, stages : Array(String), jobs : Array(PipelineJob), selected : Int32? = nil, *,
               width : Size | Number? = nil) : ListResult
    check_choice(jobs, selected)
    entries = jobs.map do |job|
      check_choice(stages, job.stage)
      LibCUI::PipelineJob.new(name: cstr(job.name), stage: job.stage, status: job.status,
        duration: job.duration.try(&.total_seconds.to_f32) || -1_f32, allow_failure: job.allow_failure)
    end
    index = selected || -1
    opts = LibCUI::PipelineOpts.new(width: extent(width), selected: pointerof(index))
    result = LibCUI.pipeline_ex(self, id, kept_labels(stages), stages.size, kept(entries), entries.size, pointerof(opts))
    ListResult.new(found(index), found(result.clicked), nil, found(result.hovered))
  end

  # Edits a query in place. Returns true when it changed.
  activatable def query_builder(id : String, query : Query, *, max_depth : Int32 = 3,
                                read_only : Bool = false, width : Size | Number? = nil) : Bool
    raise ArgumentError.new("Expected a positive depth") unless max_depth > 0
    opts = LibCUI::QueryOpts.new(width: extent(width), max_depth: max_depth, read_only: read_only)
    query.edit do |fields, field_count, nodes, count, capacity|
      LibCUI.query_builder_ex(self, id, fields, field_count, nodes, count, capacity, pointerof(opts))
    end
  end

  # Edits a cron expression of five fields in *buffer* and lists the *upcoming*
  # runs after *now*, which also gives the time zone: UTC or the local one. The
  # buffer needs a capacity of at least 11 bytes.
  #
  # ```
  # schedule = CUI::TextBuffer.new("30 9 * * 1-5")
  # ui.schedule_picker("backup", schedule)
  # ```
  def schedule_picker(id : String, buffer : TextBuffer, *, now : Time = Time.local, upcoming : Int32 = 3,
                      width : Size | Number? = nil) : ScheduleResult
    raise ArgumentError.new("Expected a capacity of at least 11 bytes") if buffer.capacity < 11
    opts = LibCUI::ScheduleOpts.new(width: extent(width), now: now.to_unix, utc: now.utc?, next_count: upcoming)
    result = LibCUI.schedule_picker_ex(self, id, buffer, LibC::SizeT.new(buffer.capacity + 1), pointerof(opts))
    unless result.next_.zero?
      clock = now.utc? ? now : now.to_local
      following = CUI.next_cron_run(buffer.value, clock).try(&.in(now.location))
    end
    ScheduleResult.new(result.changed, result.valid, following)
  end

  # A cron expression in words, such as "Every weekday at 09:30", or `nil` when it
  # is invalid.
  def describe_cron(expression : String) : String?
    text = LibCUI.cron_describe(self, expression)
    String.new(text) unless text.null?
  end

  # A keyboard that shows the actions bound to its keys, in the colors of their
  # *categories*. It shows the keys for the held *modifiers*, as in a `Shortcut`,
  # which can be switched above it. The widget keeps them without a value.
  def keymap(id : String, bindings : Array(KeyBinding), *, categories : Array(String)? = nil,
             modifiers : Modifiers? = nil, function_row : Bool = true, width : Size | Number? = nil) : KeymapResult
    entries = bindings.map do |binding|
      combo = LibCUI::KeyCombo.new(mods: binding.shortcut.modifiers.value, key: binding.shortcut.key)
      LibCUI::KeymapBinding.new(combo: combo, action: cstr(binding.action), category: binding.category)
    end
    opts = LibCUI::KeymapOpts.new(width: extent(width), no_function_row: !function_row)
    if categories
      bindings.each { |binding| check_choice(categories, binding.category) }
      opts.categories = kept_labels(categories)
      opts.category_count = categories.size
    end
    shown = modifiers.try(&.value) || 0
    opts.mods = pointerof(shown) if modifiers
    result = LibCUI.keymap_ex(self, id, kept(entries), entries.size, pointerof(opts))
    KeymapResult.new(result.clicked.none? ? nil : result.clicked, result.conflicts, (Modifiers.new(shown) if modifiers))
  end

  # The history of a repository, newest first, with its branches as lines.
  #
  # ```
  # selected = ui.commit_graph("log", commits, selected).selected
  # ```
  def commit_graph(id : String, commits : Array(Commit), selected : Int32? = nil, *,
                   width : Size | Number? = nil, height : Number = 0) : ListResult
    check_choice(commits, selected)
    entries = commits.map do |commit|
      raise ArgumentError.new("Expected up to two parents") if commit.parents.size > 2
      commit.parents.each { |parent| check_choice(commits, parent) }
      entry = LibCUI::Commit.new(hash: cstr(commit.sha), message: cstr(commit.message),
        author: cstr(commit.author), date: cstr(commit.date), refs: cstr(commit.refs))
      entry.parent = StaticArray[commit.parents[0]? || -1, commit.parents[1]? || -1]
      entry
    end
    index = selected || -1
    opts = LibCUI::CommitGraphOpts.new(width: extent(width), height: height.to_f32, selected: pointerof(index))
    result = LibCUI.commit_graph_ex(self, id, kept(entries), entries.size, pointerof(opts))
    ListResult.new(found(index), found(result.clicked), found(result.activated), found(result.hovered))
  end

  # Nodes and arrows in layers, for what depends on what. It pans and zooms.
  # *top_down* stacks the layers.
  def graph_view(id : String, nodes : Array(GraphNode), edges : Array(GraphEdge), selected : Int32? = nil, *,
                 top_down : Bool = false, plain : Bool = false, width : Size | Number? = nil,
                 height : Number = 0) : ListResult
    check_choice(nodes, selected)
    boxes = nodes.map do |node|
      LibCUI::GraphNode.new(label: cstr(node.label), detail: cstr(node.detail), tone: node.tone)
    end
    arrows = edges.map do |edge|
      check_choice(nodes, edge.from)
      check_choice(nodes, edge.to)
      LibCUI::GraphEdge.new(from: edge.from, to: edge.to, weight: edge.weight.to_f32,
        label: cstr(edge.label), style: edge.style, tone: edge.tone)
    end
    index = selected || -1
    opts = LibCUI::GraphOpts.new(width: extent(width), height: height.to_f32, top_down: top_down,
      selected: pointerof(index), plain: plain)
    result = LibCUI.graph_view_ex(self, id, kept(boxes), boxes.size, kept(arrows), arrows.size, pointerof(opts))
    ListResult.new(found(index), found(result.clicked), found(result.activated), found(result.hovered))
  end
end
