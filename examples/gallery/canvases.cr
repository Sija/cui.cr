require "./page"
require "./idea_board"
require "./landscape"

class Gallery::Canvases < Gallery::Page
  title "Canvas and bars", :layers

  # A node of the shared canvas, which moves it.
  record Node, title : String, content : String, position : CUI::Vec2

  NODE_WIDTH    = 184
  CANVAS_HEIGHT = 360

  MODES  = {"Move" => CUI::Icon::Move, "Draw" => CUI::Icon::SquarePen, "Text" => CUI::Icon::Type}
  SCALES = %w[1x 2x 4x]
  TYPES  = %w[PNG JPG WEBP]

  FILES = {
    "hero-dark.png" => "2.4 MB", "hero-light.png" => "2.3 MB", "social-card.png" => "812 KB",
    "icon-512.png" => "96 KB", "thumb@2x.png" => "140 KB",
  }
  FILE_ACTIONS = [
    CUI::SelectionAction.new("Move", :move),
    CUI::SelectionAction.new("Copy", :copy),
    CUI::SelectionAction.new("Delete", :trash2, :danger),
  ]

  @numbers = true
  @bold = false
  @italic = false
  @mode = 0
  @format = CUI::TextFormat.new(color: :rose, bold: true, size: 44)
  @deletions = 0
  @nodes = [
    Node.new("Positive", "A black bear, minimalist style, soft gradients", CUI::Vec2.new(x: 36, y: 64)),
    Node.new("Negative", "No text, no people", CUI::Vec2.new(x: 36, y: 206)),
    Node.new("Generate", "Steps 30 · dpm++ 2M", CUI::Vec2.new(x: 330, y: 124)),
  ]
  @view = CUI::NodeView.new(10, 6)
  @grid = true
  @layers = false
  @board = IdeaBoard.new
  @saved = false
  @scale = 1
  @type = 0
  @picked = [true, true, true, false, false]

  def render(ui : CUI::Frame)
    toolbar(ui)
    format_bar(ui)
    shared_canvas(ui)
    section(ui, "Board", "Ideas placed freely and joined by lines. Drag an idea to move it, its edges to resize it; drag the " \
                         "empty canvas to pan, Shift and drag to select several. Pull a line from the handles of an idea onto " \
                         "another, or onto empty space for a new idea; double-click empty space for one too. Click a title or " \
                         "a line's label to edit it (select a line to label it); right-click for a menu, Alt and the arrows " \
                         "walk along the lines, Delete removes the selection.")
    ui.render(@board)
    results(ui)
  end

  private def toolbar(ui)
    section(ui, "Grouped toolbar", "Raised groups in one pill, an inset set of modes and a primary action. Narrow the window and " \
                                   "the end folds into the “more” menu.")
    ui.toolbar("canvas-tools", style: :grouped) do
      ui.toolbar_group do
        ui.toolbar_button(:undo2, "Undo", shortcut: CUI.shortcut_label(:z, primary: true))
        ui.toolbar_button(:redo2, "Redo", shortcut: CUI.shortcut_label(:z, primary: true, shift: true))
      end
      ui.toolbar_group do
        @numbers = ui.toolbar_toggle(nil, @numbers, "Numbers", label: "123")
        @bold = ui.toolbar_toggle(:bold, @bold, "Bold")
        @italic = ui.toolbar_toggle(:italic, @italic, "Italic")
        @mode = ui.toolbar_radio("mode", MODES.keys, @mode, icons: MODES.values)
      end
      ui.toolbar_primary(:sparkles, "Generate")
    end
  end

  private def format_bar(ui)
    section(ui, "Format bar", "Color, bold, underline, link, the text style (each previewed at its size), alignment and lists. " \
                              "Delete asks first.")
    result = ui.format_bar("format", @format)
    @format = result.format
    @deletions += 1 if result.delete
    @format = @format.copy_with(link: !@format.link) if result.link
    if @deletions > 0
      ui.muted("Deleted #{@deletions} time#{"s" unless @deletions == 1}.")
    else
      ui.muted("The bar edits one value; the app applies it to the selection.")
    end
  end

  private def shared_canvas(ui)
    section(ui, "Live cursors and canvas controls", "Three people on one canvas: their pointers glide to where they move, one " \
                                                    "talks, one has a node selected. The rail zooms in steps; click the percentage to reset.",
      components: ["Live cursors", "Canvas controls", "Node editor", "Presence pill"])
    people = visitors(ui.time.total_seconds)
    ui.redraw_in(0.4.seconds)
    ui.stack(width: CUI.grow, height: CANVAS_HEIGHT, radius: 14, clip: true) do
      ui.node_editor("canvas-graph", @view, height: CANVAS_HEIGHT, grid: @grid) { nodes(ui) }
      canvas_controls(ui)
      ui.live_cursors("canvas-people", people, view: @view)
      ui.box(pad: 12) { ui.presence_pill("canvas-here", people) }
    end
  end

  # An app would get the positions from the network. Here everyone picks a new
  # spot every couple of seconds.
  private def visitors(now)
    steps = {1.6, 2.0, 2.4}.map { |period| (now / period).to_u32 }
    people = [
      CUI::LiveUser.new("Paul", tone: :warning, speaking: true),
      CUI::LiveUser.new("Kate", tone: :info, says: ("Bumping steps to 40?" unless steps[1].divisible_by?(3))),
      CUI::LiveUser.new("Mario", tone: :rose),
    ]
    people.map_with_index do |person, index|
      hash = steps[index] &* 2654435761_u32 &+ index.to_u32 * 40503
      person.copy_with(x: 60_f32 + hash % 420, y: 60_f32 + (hash >> 12) % 220)
    end
  end

  private def nodes(ui)
    @nodes = @nodes.map_with_index do |node, index|
      state = ui.node(index, node.title, node.position, width: NODE_WIDTH) do
        case index
        when 0 then ui.node_output(1, "Prompt", type: 1)
        when 1 then ui.node_output(2, "Avoid", type: 1)
        else
          ui.node_input(3, "Prompt", type: 1)
          ui.node_input(4, "Avoid", type: 1)
        end
        ui.node_content { ui.text(node.content, size: 12, color: :text_secondary) }
      end
      node.copy_with(position: state.position)
    end
    # Paul has the last node selected.
    ui.selection_ring(:warning, name: "Paul")
    ui.node_link(1, 1, 3)
    ui.node_link(2, 2, 4)
  end

  private def canvas_controls(ui)
    toggles = [
      CUI::CanvasToggle.new("Show grid", :eye, @grid),
      CUI::CanvasToggle.new("Layers", :layers, @layers),
    ]
    first, last = @nodes.first.position, @nodes.last.position
    content = CUI::Rect.new(x: first.x, y: first.y, w: last.x + NODE_WIDTH - first.x, h: 290)
    @grid, @layers = ui.canvas_controls("canvas-zoom", @view, content: content, toggles: toggles).toggles.map(&.on)
  end

  private def results(ui)
    section(ui, "Result card and selection bar", "A picture with its status and caption, and its actions in a floating toolbar. " \
                                                 "Tick files and a bar slides up; Esc clears.",
      components: ["Result card", "Selection bar"])
    ui.row(gap: 28, wrap: true, align: :start, width: CUI.grow, pad_bottom: 60) do
      # Room for the whole action bar.
      ui.column(gap: 10, align: :center, min_width: 360) do
        ui.result_card("canvas-result", Landscape.image(ui), "Final result", badge: "Done in 4.2 s", width: 344,
          caption: "Minimal illustration, soft gradients and smooth shapes against a clear sky")
        result_actions(ui)
      end
      files(ui)
      bar = ui.selection_bar("canvas-bulk", @picked.count(true), FILE_ACTIONS, anchor: ui.id("canvas-files"))
      @picked.fill(false) if bar.cleared
    end
  end

  private def result_actions(ui)
    ui.toolbar("canvas-result-actions", style: :floating) do
      ui.toolbar_button(:maximize2, "Expand")
      @saved = ui.toolbar_toggle(:bookmark, @saved, "Save", tone: :warning)
      ui.toolbar_button(:copy, "Copy")
      ui.toolbar_button(:panel_left, "Compare")
      ui.toolbar_separator
      @scale = ui.toolbar_cycle("scale", SCALES, @scale, tooltip: "Scale")
      @type = ui.toolbar_cycle("type", TYPES, @type, tooltip: "Format")
      ui.toolbar_separator
      ui.toolbar_button(:download, "Download")
    end
  end

  private def files(ui)
    ui.column(id: "canvas-files", width: CUI.grow, min_width: 280, max_width: 520, pad: 4, gap: 2, background: :surface,
      border: 1, radius: 14) do
      FILES.each_with_index do |(name, size), index|
        ui.scope(index) do
          ui.row(width: CUI.grow, height: 44, pad_x: 10, gap: 12, align: :center, radius: 10,
            background: @picked[index] ? CUI::Token::AccentSubtle : nil) do
            @picked[index] = ui.checkbox("##pick", @picked[index])
            ui.icon(:image, size: 15, color: :text_muted)
            ui.box(width: CUI.grow) { ui.label(name) }
            ui.text(size, size: 12, color: :text_muted, tabular: true)
          end
        end
      end
    end
  end
end
