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
      # The board returns another one when the idea is moved or resized.
      property area : CUI::Rect

      # A height of zero follows the content.
      def initialize(@id, title : String, x : Float32, y : Float32, width : Float32 = 160_f32, *, @note = nil, @tone = :neutral)
        @title = CUI::TextBuffer.new(title, capacity: 47)
        @area = CUI::Rect.new(x: x, y: y, w: width)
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
    @view = CUI::NodeView.new(10, 10)
    @boots = true
    @jacket = false
    @camera = false

    def initialize
      reset
    end

    def render(ui : CUI::Frame)
      ui.button("Start over", variant: :outline, icon: :rotate_ccw) { reset }
      ui.stack(width: CUI.grow, height: HEIGHT) do
        ui.board("board-trip", @view, height: HEIGHT) { |changes| board(ui, changes) }
        ui.board_menu("board-trip") { |target| menu(ui, target) }
        ui.canvas_controls("board-trip-zoom", @view, content: bounds)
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

    private def board(ui, changes)
      # Deletions first, so a deleted idea is not built in this frame.
      changes.deleted.each { |id| @ideas.delete(id) }
      changes.unlinked.each { |id| @links.reject! { |link| link.id == id } }
      @ideas.each_value { |idea| item(ui, idea) }
      @links.each { |link| line(ui, link) }
      changes.linked.each { |ends| link(*ends) }
      # A line dropped on empty space: a new idea, joined to where it came from.
      changes.dropped.each do |place|
        from = place.item
        next if full? || from.nil?
        idea = add("New idea", place.x - 80, place.y - 20, tone: @ideas[from]?.try(&.tone) || CUI::Tone::Neutral)
        link(from, idea.id)
      end
      # A double click on an idea opens nothing here.
      changes.activated.each do |place|
        add("New idea", place.x - 80, place.y - 20) if place.item.nil? && !full?
      end
    end

    private def full? : Bool
      @idea_count == MAX_IDEAS
    end

    private def item(ui, idea)
      idea.area = ui.board_item(idea.id, idea.area, tone: idea.tone, radius: idea.id == CABIN ? -1 : 0) do
        ui.inline_edit("##title", idea.title, width: CUI.grow)
        idea.note.try { |note| ui.text(note, size: 12, color: :text_secondary) }
        if idea.id == PACKING
          @boots = ui.checkbox("Hiking boots", @boots)
          @jacket = ui.checkbox("Rain jacket", @jacket)
          @camera = ui.checkbox("Camera", @camera)
        end
      end
    end

    private def line(ui, link)
      ui.board_link(link.id, link.from, link.to, tone: @ideas[link.to]?.try(&.tone) || CUI::Tone::Neutral,
        end_cap: :arrow, dash: link.id == 4 ? CUI::BoardDash::Dashed : CUI::BoardDash::Solid, label: link.label)
    end

    private def menu(ui, target)
      if item = target.item
        ui.menu_item("Delete idea", icon: :trash2) do
          @ideas.delete(item)
          @links.reject!(&.joins?(item))
        end
      elsif target.link
        ui.menu_item("Delete line", icon: :trash2) { @links.reject! { |link| link.id == target.link } }
      else
        ui.menu_item("New idea here", icon: :plus) { add("New idea", target.x - 80, target.y - 20) unless full? }
      end
    end

    # Around the ideas where they are now. One whose height follows its content
    # counts as 90 tall.
    private def bounds : CUI::Rect
      areas = @ideas.values.map(&.area)
      return CUI::Rect.new if areas.empty?
      left, top = areas.min_of(&.x), areas.min_of(&.y)
      right = areas.max_of { |area| area.x + area.w }
      bottom = areas.max_of { |area| area.y + (area.h > 0 ? area.h : 90) }
      CUI::Rect.new(x: left, y: top, w: right - left, h: bottom - top)
    end
  end
end
