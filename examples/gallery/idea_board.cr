class Gallery < CUI::View
  # Ideas placed freely and joined by lines.
  class IdeaBoard < CUI::View
    HEIGHT    = 360
    MAX_IDEAS =  16
    MAX_LINKS =  32

    class Idea
      getter id : Int32
      getter title : CUI::TextBuffer
      getter note : String?
      getter tone : CUI::Tone
      @area : CUI::Rect

      # A height of zero follows the content.
      def initialize(@id, title : String, x : Float32, y : Float32, width : Float32 = 160_f32, *, @note = nil, @tone = :neutral)
        @title = CUI::TextBuffer.new(title, capacity: 47)
        @area = CUI::Rect.new(x: x, y: y, w: width)
      end

      # The board writes to it when the idea is moved or resized.
      def area : CUI::Rect*
        pointerof(@area)
      end
    end

    class Link
      getter id : Int32
      getter from : Int32
      getter to : Int32
      getter label : CUI::TextBuffer

      def initialize(@id, @from, @to, label = "")
        @label = CUI::TextBuffer.new(label, capacity: 31)
      end

      def joins?(idea : Int32) : Bool
        idea.in?(from, to)
      end
    end

    TRIP    = 0
    PACKING = 2
    CABIN   = 4

    @ideas = {} of Int32 => Idea
    @idea_count = 0 # Includes the deleted ones, whose ids are not used again.
    @links = [] of Link
    @next_link = 1
    @view = LibCUI::NodeView.new
    @boots = true
    @jacket = false
    @camera = false

    def initialize
      reset
      @view = LibCUI::NodeView.new(x: 10, y: 10, zoom: 1)
    end

    def render(ui : CUI::Frame)
      ui.button("Start over", variant: :outline, icon: :rotate_ccw) { reset }
      ui.stack(width: CUI.grow, height: HEIGHT) do
        native ui.board("board-trip", pointerof(@view), height: HEIGHT) { board(ui) }
        target = LibCUI::BoardTarget.new
        native ui.board_menu("board-trip", pointerof(target)) { menu(ui, target) }
        native ui.canvas_controls("board-trip-zoom", pointerof(@view), content: bounds)
      end
    end

    private def reset
      @ideas.clear
      @idea_count = 0
      add("Weekend trip", 250, 120, 180, note: "Two nights, by train", tone: :accent)
      add("Where", 20, 24, 170, note: "Lake or mountains?", tone: :info)
      add("Packing", 20, 220, 170, tone: :teal)
      add("Budget", 500, 24, 170, note: "About 400 for two", tone: :warning)
      add("Ask Kate about the cabin", 480, 230, 230)
      @links.clear
      @next_link = 1
      link(TRIP, 1, "decide first")
      link(TRIP, PACKING)
      link(TRIP, 3)
      link(3, CABIN)
    end

    private def add(title, x, y, width = 160, *, note = nil, tone : CUI::Tone = :neutral) : Idea
      idea = Idea.new(@idea_count, title, x.to_f32, y.to_f32, width.to_f32, note: note, tone: tone)
      @idea_count += 1
      @ideas[idea.id] = idea
    end

    private def link(from, to, label = "")
      return if @links.size == MAX_LINKS || @next_link > MAX_LINKS
      @links << Link.new(@next_link, from, to, label)
      @next_link += 1
    end

    private def board(ui)
      # Deletions first, so a deleted idea is not built in this frame.
      delete_requested(ui)
      @ideas.each_value { |idea| item(ui, idea) }
      @links.each { |link| line(ui, link) }
      from = to = 0
      while native ui.board_link_created(pointerof(from), pointerof(to))
        link(from, to)
      end
      add_requested(ui)
    end

    private def delete_requested(ui)
      id = 0
      while native ui.board_item_deleted(pointerof(id))
        @ideas.delete(id)
      end
      while native ui.board_link_removed(pointerof(id))
        @links.reject! { |link| link.id == id }
      end
    end

    # A line dropped on empty space, or a double click there: a new idea, joined
    # to where the line came from.
    private def add_requested(ui)
      from = item = 0
      x = y = 0_f32
      loop do
        if native ui.board_link_dropped(pointerof(from), pointerof(x), pointerof(y))
          next if full?
          idea = add("New idea", x - 80, y - 20, tone: @ideas[from]?.try(&.tone) || CUI::Tone::Neutral)
          link(from, idea.id)
        elsif native ui.board_activated(pointerof(item), pointerof(x), pointerof(y))
          # A double click on an idea opens nothing here.
          add("New idea", x - 80, y - 20) if item < 0 && !full?
        else
          break
        end
      end
    end

    private def full? : Bool
      @idea_count == MAX_IDEAS
    end

    private def item(ui, idea)
      native ui.board_item(idea.id, idea.area, tone: idea.tone, radius: idea.id == CABIN ? -1 : 0) do
        native ui.inline_edit("##title", idea.title, idea.title.capacity + 1, width: CUI.grow)
        idea.note.try { |note| ui.text(note, size: 12, color: :text_secondary) }
        if idea.id == PACKING
          @boots = ui.checkbox("Hiking boots", @boots)
          @jacket = ui.checkbox("Rain jacket", @jacket)
          @camera = ui.checkbox("Camera", @camera)
        end
      end
    end

    private def line(ui, link)
      native ui.board_link(link.id, link.from, link.to, tone: @ideas[link.to]?.try(&.tone) || CUI::Tone::Neutral,
        end_cap: :arrow, dash: link.id == 4 ? LibCUI::BoardDash::Dashed : LibCUI::BoardDash::Solid,
        label_edit: link.label, label_cap: link.label.capacity + 1)
    end

    private def menu(ui, target)
      if target.item >= 0
        ui.menu_item("Delete idea", icon: :trash2) do
          @ideas.delete(target.item)
          @links.reject!(&.joins?(target.item))
        end
      end
      if target.link >= 0
        ui.menu_item("Delete line", icon: :trash2) { @links.reject! { |link| link.id == target.link } }
      end
      if target.item < 0 && target.link < 0
        ui.menu_item("New idea here", icon: :plus) { add("New idea", target.x - 80, target.y - 20) unless full? }
      end
    end

    # Around the ideas where they are now. One whose height follows its content
    # counts as 90 tall.
    private def bounds : CUI::Rect
      areas = @ideas.values.map(&.area.value)
      return CUI::Rect.new if areas.empty?
      left, top = areas.min_of(&.x), areas.min_of(&.y)
      right = areas.max_of { |area| area.x + area.w }
      bottom = areas.max_of { |area| area.y + (area.h > 0 ? area.h : 90) }
      CUI::Rect.new(x: left, y: top, w: right - left, h: bottom - top)
    end
  end
end
