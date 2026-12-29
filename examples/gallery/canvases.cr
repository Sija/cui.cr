require "./page"
require "./idea_board"
require "./landscape"

class Gallery::Canvases < Gallery::Page
  title "Canvas and bars", :layers

  # A node of the shared canvas, which moves it.
  class Node
    getter title : String
    getter content : String
    @x : Float32
    @y : Float32

    def initialize(@title, @content, @x, @y)
    end

    def x : Float32*
      pointerof(@x)
    end

    def y : Float32*
      pointerof(@y)
    end
  end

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
    native(SelectionAction.new(icon: :move, label: "Move")),
    native(SelectionAction.new(icon: :copy, label: "Copy")),
    native(SelectionAction.new(icon: :trash2, label: "Delete", tone: :danger)),
  ]

  @numbers = true
  @bold = false
  @italic = false
  @mode = 0
  @format = LibCUI::TextFormat.new(color: LibCUI::Tone::Rose, bold: true, size: 44)
  @deletions = 0
  @nodes = [
    Node.new("Positive", "A black bear, minimalist style, soft gradients", 36, 64),
    Node.new("Negative", "No text, no people", 36, 206),
    Node.new("Generate", "Steps 30 · dpm++ 2M", 330, 124),
  ]
  @view = LibCUI::NodeView.new(x: 10, y: 6, zoom: 1)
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
    native ui.toolbar("canvas-tools", style: :grouped) do
      native ui.toolbar_group do
        native ui.toolbar_button(:undo2, tooltip: "Undo", shortcut: CUI.shortcut_label(:z, primary: true))
        native ui.toolbar_button(:redo2, tooltip: "Redo", shortcut: CUI.shortcut_label(:z, primary: true, shift: true))
      end
      native ui.toolbar_group do
        native ui.toolbar_button(nil, label: "123", tooltip: "Numbers", toggle: pointerof(@numbers))
        native ui.toolbar_button(:bold, tooltip: "Bold", toggle: pointerof(@bold))
        native ui.toolbar_button(:italic, tooltip: "Italic", toggle: pointerof(@italic))
        native ui.toolbar_radio("mode", MODES.values, MODES.size, pointerof(@mode), labels: MODES.keys)
      end
      native ui.toolbar_primary(:sparkles, tooltip: "Generate")
    end
  end

  private def format_bar(ui)
    section(ui, "Format bar", "Color, bold, underline, link, the text style (each previewed at its size), alignment and lists. " \
                              "Delete asks first.")
    events = native ui.format_bar("format", pointerof(@format))
    @deletions += 1 if events.bits_set?(LibCUI::FORMAT_DELETE)
    @format.link = !@format.link if events.bits_set?(LibCUI::FORMAT_LINK)
    if @deletions > 0
      ui.muted("Deleted #{@deletions} time#{"s" unless @deletions == 1}.")
    else
      ui.muted("The bar edits one struct; the app applies it to the selection.")
    end
  end

  private def shared_canvas(ui)
    section(ui, "Live cursors and canvas controls", "Three people on one canvas: their pointers glide to where they move, one " \
                                                    "talks, one has a node selected. The rail zooms in steps; click the percentage to reset.",
      components: ["Live cursors", "Canvas controls", "Node editor", "Presence pill"])
    people = visitors(ui.time.total_seconds)
    ui.redraw_in(0.4.seconds)
    ui.stack(width: CUI.grow, height: CANVAS_HEIGHT, radius: 14, clip: true) do
      if native ui.node_editor_begin("canvas-graph", pointerof(@view), height: CANVAS_HEIGHT, no_grid: !@grid)
        nodes(ui)
        native ui.node_editor_end
      end
      canvas_controls(ui)
      native ui.live_cursors("canvas-people", people, people.size, view: pointerof(@view))
      ui.box(pad: 12) { native ui.presence_pill("canvas-here", people, people.size) }
    end
  end

  # An app would get the positions from the network. Here everyone picks a new
  # spot every couple of seconds.
  private def visitors(now)
    steps = {1.6, 2.0, 2.4}.map { |period| (now / period).to_u32 }
    people = [
      native(LiveUser.new(name: "Paul", tone: :warning, speaking: true)),
      native(LiveUser.new(name: "Kate", tone: :info, says: ("Bumping steps to 40?" unless steps[1].divisible_by?(3)))),
      native(LiveUser.new(name: "Mario", tone: :rose)),
    ]
    people.map_with_index! do |person, index|
      hash = steps[index] &* 2654435761_u32 &+ index.to_u32 * 40503
      person.x = 60_f32 + hash % 420
      person.y = 60_f32 + (hash >> 12) % 220
      person
    end
  end

  private def nodes(ui)
    @nodes.each_with_index do |node, index|
      native ui.node_begin(index, node.x, node.y, node.title, width: NODE_WIDTH)
      case index
      when 0 then native ui.node_output(1, "Prompt", type_: 1)
      when 1 then native ui.node_output(2, "Avoid", type_: 1)
      else
        native ui.node_input(3, "Prompt", type_: 1)
        native ui.node_input(4, "Avoid", type_: 1)
      end
      native ui.node_content { ui.text(node.content, size: 12, color: :text_secondary) }
      native ui.node_end
    end
    # Paul has the last node selected.
    native ui.selection_ring(ui.style[:warning], name: "Paul")
    native ui.node_link(1, 1, 3)
    native ui.node_link(2, 2, 4)
  end

  private def canvas_controls(ui)
    toggles = [
      native(CanvasToggle.new(icon: :eye, label: "Show grid", on: pointerof(@grid))),
      native(CanvasToggle.new(icon: :layers, label: "Layers", on: pointerof(@layers))),
    ]
    first, last = @nodes.first, @nodes.last
    content = CUI::Rect.new(x: first.x.value, y: first.y.value, w: last.x.value + NODE_WIDTH - first.x.value, h: 290)
    native ui.canvas_controls("canvas-zoom", pointerof(@view), content: content, toggles: toggles, toggle_count: toggles.size)
  end

  private def results(ui)
    section(ui, "Result card and selection bar", "A picture with its status and caption, and its actions in a floating toolbar. " \
                                                 "Tick files and a bar slides up; Esc clears.",
      components: ["Result card", "Selection bar"])
    ui.row(gap: 28, wrap: true, align: :start, width: CUI.grow, pad_bottom: 60) do
      # Room for the whole action bar.
      ui.column(gap: 10, align: :center, min_width: 360) do
        picture = Landscape.image(ui)
        native ui.result_card("canvas-result", picture.to_unsafe, "Final result", badge: "Done in 4.2 s", width: 344,
          caption: "Minimal illustration, soft gradients and smooth shapes against a clear sky",
          image_w: picture.width, image_h: picture.height)
        result_actions(ui)
      end
      files(ui)
      native ui.selection_bar("canvas-bulk", 0, FILE_ACTIONS, FILE_ACTIONS.size, selected: @picked,
        item_count: @picked.size, anchor: ui.id("canvas-files"))
    end
  end

  private def result_actions(ui)
    native ui.toolbar("canvas-result-actions", style: :floating) do
      native ui.toolbar_button(:maximize2, tooltip: "Expand")
      native ui.toolbar_button(:bookmark, tooltip: "Save", toggle: pointerof(@saved), tone: :warning)
      native ui.toolbar_button(:copy, tooltip: "Copy")
      native ui.toolbar_button(:panel_left, tooltip: "Compare")
      native ui.toolbar_separator
      native ui.toolbar_cycle("scale", SCALES, SCALES.size, pointerof(@scale), tooltip: "Scale")
      native ui.toolbar_cycle("type", TYPES, TYPES.size, pointerof(@type), tooltip: "Format")
      native ui.toolbar_separator
      native ui.toolbar_button(:download, tooltip: "Download")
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
