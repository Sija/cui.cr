# Grove: a mind map. Ideas sit freely on a board that pans and zooms, hold notes,
# checklists, a picture or a video link, and are joined by lines you style and
# label. Pull a line from an idea's handle onto another idea to join them, or onto
# empty space for a new idea; double-click empty space for one too, right-click
# for a menu, and Alt with the arrows walks along the lines. The panel on the
# right edits what is selected. It shows the board with its lines, labels and
# context menu, and the components hosted inside its items.
require "../src/cui"
require "./support/native"

class MindMap < CUI::View
  # What an idea holds besides its title and note.
  enum Content
    Text
    List
    Image
    Video
  end

  enum Color
    Plain
    Accent
    Sky
    Violet
    Teal
    Rose
    Amber

    def tone : CUI::Tone
      case self
      in .plain?  then CUI::Tone::Neutral
      in .accent? then CUI::Tone::Accent
      in .sky?    then CUI::Tone::Info
      in .violet? then CUI::Tone::Violet
      in .teal?   then CUI::Tone::Teal
      in .rose?   then CUI::Tone::Rose
      in .amber?  then CUI::Tone::Warning
      end
    end
  end

  class Task
    getter name : String
    property? done : Bool

    def initialize(@name, @done = false)
    end
  end

  class Idea
    MAX_TASKS = 6

    getter title : CUI::TextBuffer
    getter note : CUI::TextBuffer
    getter tasks : Array(Task)
    property content : Content
    property color : Color
    # A video's page, opened in the browser.
    getter url : String

    def initialize(x, y, title : String, @color = Color::Plain, *, width = 180, note = "",
                   @content = Content::Text, @tasks = [] of Task, @url = "https://www.youtube.com/")
      # No height follows the content.
      @rect = CUI::Rect.new(x: x.to_f32, y: y.to_f32, w: width.to_f32, h: 0_f32)
      @title = CUI::TextBuffer.new(title, capacity: 47)
      @note = CUI::TextBuffer.new(note, capacity: 159)
    end

    def right : Float32
      @rect.x + @rect.w
    end

    def top : Float32
      @rect.y
    end

    # The board moves and resizes the idea through this.
    def rect_pointer : CUI::Rect*
      pointerof(@rect)
    end
  end

  class Line
    getter from : Int32
    getter to : Int32
    getter label : CUI::TextBuffer
    property path = LibCUI::BoardPath::Curve
    property stroke : LibCUI::BoardDash
    property? arrow : Bool

    def initialize(@from, @to, label = "", *, @stroke = LibCUI::BoardDash::Solid, @arrow = true)
      @label = CUI::TextBuffer.new(label, capacity: 31)
    end
  end

  TIPS = [
    "Pull a line from an idea's handle onto another idea, or onto empty space for a new one",
    "Double-click empty space for a new idea",
    "Click a title or a label to rename it",
    "Right-click for a menu",
    "Drag empty space to pan, Shift and drag to select several",
    "Alt and the arrows walk along the lines",
  ]

  # Ideas and lines by the ids that the board knows them by.
  @ideas = {
    0 => Idea.new(290, 210, "Summer festival", :accent, note: "Two days in the park, end of July"),
    1 => Idea.new(30, 30, "Program", :sky, content: :list,
      tasks: [Task.new("Book two bands", done: true), Task.new("Open mic on Sunday"), Task.new("Kids' corner")]),
    2 => Idea.new(540, 20, "Venue", :teal, content: :image, note: "The meadow by the lake"),
    3 => Idea.new(540, 280, "Teaser video", :rose, content: :video,
      url: "https://www.youtube.com/results?search_query=summer+festival"),
    4 => Idea.new(30, 330, "Food", :amber, note: "Three trucks, one of them vegan"),
    5 => Idea.new(250, 440, "Ask the city about permits", width: 250),
  }
  @lines = {
    1 => Line.new(0, 1, "first"),
    2 => Line.new(0, 2),
    3 => Line.new(0, 3, "after the venue"),
    4 => Line.new(0, 4),
    5 => Line.new(4, 5, stroke: :dashed, arrow: false),
  }
  @next_id = 6

  @name = CUI::TextBuffer.new("Summer festival", capacity: 47)
  @view = LibCUI::NodeView.new
  @selected_idea : Int32? # Unless several are.
  @selected_line : Int32?
  @minimap = true
  @panel = true
  @picture : CUI::Image?
  @video : CUI::Image?

  def render(ui : CUI::Frame)
    narrow = ui.viewport.x < 800 # A phone or a small window: the board alone.
    ui.column(width: CUI.grow, height: CUI.grow, background: :background) do
      top_bar(ui, narrow)
      ui.separator
      ui.row(width: CUI.grow, height: CUI.grow) do
        ui.stack(width: CUI.grow, height: CUI.grow, pad: 12) do
          board(ui)
          board_menu(ui)
          native ui.canvas_controls("zoom", pointerof(@view), content: CUI::Rect.new(x: 30, y: 20, w: 690, h: 500))
        end
        if @panel && !narrow
          ui.separator
          ui.scroll(id: "panel", width: 320, height: CUI.grow, pad: 16, gap: 10) { panel(ui) }
        end
      end
    end
  end

  private def top_bar(ui, narrow)
    ui.row(width: CUI.grow, pad_x: 16, pad_y: 10, gap: 10, align: :center) do
      ui.icon(:sparkles, size: 18, color: :accent)
      ui.text("Grove", font: :medium)
      ui.box(width: CUI.grow) { native ui.inline_edit("name", @name, @name.capacity + 1) }
      ui.button("New idea", icon: :plus, variant: :primary) do
        zoom = @view.zoom > 0 ? @view.zoom : 1
        add_idea((300 - @view.x) / zoom, (200 - @view.y) / zoom)
      end
      ui.icon_button(:compass, "Minimap", selected: @minimap) { @minimap = !@minimap }
      ui.icon_button(:panel_left, "Panel", selected: @panel) { @panel = !@panel } unless narrow
    end
  end

  # Adds an idea, joined to the one it comes from.
  private def add_idea(x, y, *, from : Int32? = nil)
    id = next_id
    @ideas[id] = Idea.new(x, y, "New idea", from ? @ideas[from].color : Color::Plain)
    join(from, id) if from
  end

  private def join(from, to)
    @lines[next_id] = Line.new(from, to)
  end

  private def next_id : Int32
    @next_id.tap { @next_id += 1 }
  end

  private def remove_idea(id)
    @ideas.delete(id)
    @lines.reject! { |_, line| line.from == id || line.to == id }
  end

  private def board(ui)
    native ui.board("map", pointerof(@view), height: CUI.grow, minimap: @minimap, snap: 4) do
      # First what the person did, so that a deleted idea is not built.
      apply_changes(ui)
      selected = [] of Int32
      @ideas.each do |id, idea|
        plain = idea.content.text? && idea.note.empty?
        native ui.board_item(id, idea.rect_pointer, tone: idea.color.tone, radius: plain ? -1 : 0) do
          ui.scope(id) { idea_content(ui, idea) }
        end
        selected << id if native ui.board_selected(id)
      end
      @selected_idea = selected.first if selected.size == 1
      @selected_idea = nil unless selected.size == 1

      @selected_line = nil
      @lines.each do |id, line|
        clicked = native ui.board_link(id, line.from, line.to, path: line.path, dash: line.stroke,
          end_cap: line.arrow? ? LibCUI::BoardCap::Arrow : LibCUI::BoardCap::None,
          tone: @ideas[line.to].color.tone, label_edit: line.label, label_cap: line.label.capacity + 1)
        @selected_line = id if clicked
      end
    end
  end

  # The board reports changes, and the app makes them.
  private def apply_changes(ui)
    id = from = to = 0
    x = y = 0_f32
    while native ui.board_item_deleted(pointerof(id))
      remove_idea(id)
    end
    while native ui.board_link_removed(pointerof(id))
      @lines.delete(id)
    end
    while native ui.board_link_created(pointerof(from), pointerof(to))
      join(from, to)
    end
    while native ui.board_link_dropped(pointerof(from), pointerof(x), pointerof(y))
      add_idea(x - 90, y - 20, from: from)
    end
    while native ui.board_activated(pointerof(id), pointerof(x), pointerof(y))
      add_idea(x - 90, y - 20) if id < 0
    end
  end

  # An idea's title, then what it holds.
  private def idea_content(ui, idea)
    native ui.inline_edit("##title", idea.title, idea.title.capacity + 1, width: CUI.grow)
    case idea.content
    in .text?
    in .list?
      idea.tasks.each_with_index do |task, index|
        ui.scope(index) { task.done = ui.checkbox(task.name, task.done?) }
      end
    in .image?
      ui.image(picture(ui), width: CUI.grow, height: 88, radius: 6)
    in .video?
      ui.stack(width: CUI.grow, height: 88, align: :center, justify: :center) do
        ui.image(video(ui), width: CUI.grow, height: 88, radius: 6)
        ui.box(pad: 8, radius: 18, background: CUI::Color.parse("#00000096")) do
          ui.icon(:play, size: 18, color: CUI::Color.rgb(0xffffff))
        end
      end
      ui.button("Watch on YouTube", size: :sm, icon: :external_link, variant: :outline) { CUI.open_url(idea.url) }
    end
    ui.text(idea.note.value, size: 12, color: :text_secondary) unless idea.note.empty?
  end

  private def board_menu(ui)
    target = uninitialized LibCUI::BoardTarget
    native ui.board_menu("map", pointerof(target)) do
      if idea = @ideas[target.item]?
        ui.menu_item("Add an idea joined to it", icon: :plus) do
          add_idea(idea.right + 60, idea.top, from: target.item)
        end
        ui.menu_item("Delete idea", icon: :trash2, danger: true) { remove_idea(target.item) }
      elsif target.link >= 0
        ui.menu_item("Delete line", icon: :trash2, danger: true) { @lines.delete(target.link) }
      else
        ui.menu_item("New idea here", icon: :plus) { add_idea(target.x - 90, target.y - 20) }
      end
    end
  end

  # What is selected, or how to use the board.
  private def panel(ui)
    if (id = @selected_idea) && (idea = @ideas[id]?)
      idea_panel(ui, id, idea)
    elsif (id = @selected_line) && (line = @lines[id]?)
      line_panel(ui, id, line)
    else
      ui.heading("Map", 4)
      ui.secondary("#{@ideas.size} ideas, #{@lines.size} lines")
      ui.separator
      TIPS.each { |tip| ui.text(tip, size: 13, color: :text_secondary) }
    end
  end

  private def idea_panel(ui, id, idea)
    ui.heading("Idea", 4)
    ui.input("title", idea.title, label: "Title")
    ui.textarea("note", idea.note, label: "Note", placeholder: "A line or two")
    ui.label("Holds")
    idea.content = ui.segmented("kind", idea.content, full_width: true)
    if idea.content.list?
      idea.tasks << Task.new("First step") if idea.tasks.empty?
      if idea.tasks.size < Idea::MAX_TASKS
        ui.button("Add a task", icon: :plus, size: :sm) { idea.tasks << Task.new("Next step") }
      end
    end
    ui.label("Color")
    ui.row(gap: 6, wrap: true) do
      Color.each do |color|
        ui.button(color.to_s, size: :sm, selected: color == idea.color, variant: :outline) { idea.color = color }
      end
    end
    ui.button("Delete idea", icon: :trash2, variant: :ghost) { remove_idea(id) }
  end

  private def line_panel(ui, id, line)
    ui.heading("Line", 4)
    ui.input("label", line.label, label: "Label", placeholder: "What joins them")
    ui.label("Path")
    line.path = ui.segmented("path", line.path, full_width: true)
    ui.label("Stroke")
    line.stroke = ui.segmented("dash", line.stroke, full_width: true)
    line.arrow = ui.checkbox("Arrowhead", line.arrow?)
    ui.button("Delete line", icon: :trash2, variant: :ghost) { @lines.delete(id) }
  end

  private def picture(ui) : CUI::Image
    @picture ||= ui.create_image(landscape(night: false))
  end

  private def video(ui) : CUI::Image
    @video ||= ui.create_image(landscape(night: true))
  end

  # A small picture drawn in code, so the example needs no files: a sky, a sun or
  # a moon, and two hills.
  private def landscape(*, night) : CUI::Bitmap
    width, height = 160, 90
    pixels = IO::Memory.new(width * height * 4)
    height.times do |y|
      width.times do |x|
        red, green, blue = landscape_color(x, y, y / height, night)
        pixels.write(Bytes[red, green, blue, 255])
      end
    end
    CUI::Bitmap.new(width, height, pixels.to_slice)
  end

  private def landscape_color(x, y, depth, night)
    if y > 70 + 8 * (x - 120) ** 2 / 1600
      night ? {20, 45, 30} : {60, 120, 60}
    elsif y > 62 + 10 * (x - 40) ** 2 / 1600
      night ? {30, 60, 40} : {90, 150, 80}
    elsif (x - 118) ** 2 + (y - 26) ** 2 < 120
      night ? {255, 240, 200} : {255, 210, 90}
    elsif night
      {(30 + 40 * depth).to_i, (30 + 30 * depth).to_i, (70 + 40 * depth).to_i}
    else
      {(120 + 100 * depth).to_i, (170 + 60 * depth).to_i, 235}
    end
  end
end

mind_map = MindMap.new
CUI.run("Grove", width: 1280, height: 800) { |ui| mind_map.render(ui) }
