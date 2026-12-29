require "./page"
require "./countryside"

class Gallery::Social < Gallery::Page
  title "Social and media", :message_square

  # A comment keeps its likes, which the widget counts.
  class Comment
    getter author : String
    getter content : String
    getter time : String
    getter depth : Int32
    getter badge : String?
    getter? edited : Bool
    @likes : Int32
    @liked : Bool

    def initialize(@author, @content, @time, @likes = 0, @liked = false, @depth = 0, @badge = nil, @edited = false)
    end

    def likes : Int32*
      pointerof(@likes)
    end

    def liked : Bool*
      pointerof(@liked)
    end
  end

  record Slide, title : String, description : String, color : CUI::Color

  VISITORS = {
    "Maya Okafor" => 0x7c5cff, "Jonas Berg" => 0x22c58b, "Priya Nair" => 0xf59e0b, "Lena Fischer" => 0x38bdf8,
    "Aiko Tanaka" => 0xec4899, "Daniel Mensah" => 0x10b981, "Rosa Delgado" => 0xa855f7,
  }.map do |name, color|
    native PresenceUser.new(name: name, color: CUI::Color.rgb(color), idle: name == "Lena Fischer")
  end

  FIGURES = [
    native(TickerItem.new(label: "Revenue", value: "$48.2k", delta: 6.9)),
    native(TickerItem.new(label: "Active users", value: "12,408", delta: 3.1)),
    native(TickerItem.new(label: "Churn", value: "1.7%", delta: -0.6, lower_is_better: true)),
    native(TickerItem.new(label: "Latency", value: "182 ms", delta: -8.4, lower_is_better: true)),
    native(TickerItem.new(label: "Builds", value: "1,204", delta: 12)),
    native(TickerItem.new(label: "Uptime", value: "99.98%")),
  ]

  SLIDES = [
    Slide.new("Faster exports", "A 900 file project now exports in 40 seconds, down from four minutes.", CUI::Color.rgb(0x1f2a37)),
    Slide.new("ARM64 runners", "Linux and macOS jobs can run on ARM64 machines in every plan.", CUI::Color.rgb(0x0f3d3e)),
    Slide.new("Shortcuts everywhere", "Every action in the editor has a key, listed under Help, Shortcuts.", CUI::Color.rgb(0x3a2e22)),
    Slide.new("Smaller downloads", "The desktop app is 38 MB lighter after dropping the bundled browser.", CUI::Color.rgb(0x2b2f3a)),
  ]

  CITIES = {"Kyoto" => 0xc8553d, "Lisbon" => 0x2d3047, "Reykjavik" => 0x5b8e7d, "Oaxaca" => 0xb7791f, "Hanoi" => 0x1f3a5f}
    .map { |name, color| {name, CUI::Color.rgb(color)} }

  WHITE = CUI::Color.rgb(0xffffff)

  @comments = [
    Comment.new("Tomas Rivera", "The new numbers match the staging run. I would still test the import on a large file before Friday.",
      "2h", 12, true, badge: "Author"),
    Comment.new("Priya Nair", "Agreed. I have a 2 GB export we can use.", "1h", 3, depth: 1),
    Comment.new("Maya Okafor", "Scheduled it for 3 pm.", "40m", depth: 1, edited: true),
  ]
  @revenue = 48_210
  @slide = 1
  @view = LibCUI::ImageView.new
  @crop = CUI::Rect.new
  @divider = 0.45_f32
  @city = 0
  @before : CUI::Image?
  @after : CUI::Image?

  def render(ui : CUI::Frame)
    before = @before ||= Countryside.image(ui, color: false)
    after = @after ||= Countryside.image(ui, color: true)
    ui.row(gap: 24, align: :start, width: CUI.grow) do
      ui.column(width: CUI.grow, gap: 10) { chat(ui) }
      ui.column(width: CUI.grow, gap: 10) { comments(ui) }
    end
    presence(ui)
    section(ui, "Ticker", "A continuous strip of figures. It pauses under the pointer.")
    native ui.ticker("tick", FIGURES, FIGURES.size)
    carousel(ui)
    photo_tools(ui, after)
    ui.row(gap: 24, align: :start, width: CUI.grow) do
      ui.column(width: CUI.grow, gap: 10) do
        section(ui, "Before and after", "Drag the divider.")
        native ui.image_compare("cmp", before.to_unsafe, after.to_unsafe, pointerof(@divider), height: 230,
          aspect: after.width / after.height)
      end
      ui.column(width: CUI.grow, gap: 10, align: :center) { card_stack(ui) }
    end
  end

  private def chat(ui)
    section(ui, "Chat", "Grouped bubbles, read receipts and a typing indicator.", components: ["Chat", "Typing indicator"])
    ui.card(pad: 16) do
      native ui.chat_divider("Today")
      native ui.chat_message("Did the data grid make it into 1.1?", author: "Jonas Berg", time: "9:41")
      native ui.chat_message("I need it for the billing page.", author: "Jonas Berg", grouped: true, last_in_group: true)
      native ui.chat_message("It did. 2,000 rows scroll at 60 fps on my laptop.", mine: true)
      native ui.chat_message("Shift and #{PRIMARY_NAME} clicks select like a spreadsheet.", mine: true, grouped: true,
        last_in_group: true, status: "Read", time: "9:43")
      native ui.typing_indicator("Jonas")
    end
  end

  private def comments(ui)
    section(ui, "Comments", "Threads with replies, likes and badges.")
    ui.card(gap: 4, pad: 14) do
      @comments.each_with_index(1) do |comment, number|
        native ui.comment("c#{number}", comment.author, comment.content, time: comment.time, depth: comment.depth,
          likes: comment.likes, liked: comment.liked, badge: comment.badge, edited: comment.edited?)
      end
    end
  end

  private def presence(ui)
    section(ui, "Presence", "Who is here now. Hover to spread them out.", components: ["Presence", "Counter"])
    ui.row(gap: 24, align: :center) do
      native ui.presence("here", VISITORS, VISITORS.size, 5, 30)
      native ui.counter("rev", @revenue, format: "$%.0f", size: 34, group_thousands: true)
      ui.button("Add a sale", size: :sm, icon: :plus) { @revenue += 1287 }
    end
  end

  private def carousel(ui)
    section(ui, "Carousel", "Drag, flick, scroll sideways or use the arrows and dots.")
    native ui.carousel("tour", SLIDES.size, pointerof(@slide), height: 200, auto_advance: 6) do
      SLIDES.each do |slide|
        native ui.carousel_slide do
          ui.box(width: CUI.grow, height: CUI.grow, background: slide.color, radius: 16, pad: 28, gap: 8, justify: :end) do
            ui.text(slide.title, font: :display, size: 24, color: WHITE)
            ui.text(slide.description, color: CUI::Color.parse("#ffffffc0"))
          end
        end
      end
    end
  end

  private def photo_tools(ui, photo)
    ui.row(gap: 24, align: :start, width: CUI.grow, wrap: true) do
      ui.column(width: CUI.grow(3), min_width: 280, gap: 10) do
        section(ui, "Image viewer", "Wheel to zoom around the pointer, drag to pan, double-click for 100%.")
        native ui.image_viewer("viewer", photo.to_unsafe, photo.width, photo.height, pointerof(@view), height: 260)
      end
      ui.column(width: CUI.grow(2), min_width: 240, gap: 10) do
        section(ui, "Cropper", "Drag the corners; the square keeps its shape.")
        native ui.cropper("cropper", photo.to_unsafe, photo.width, photo.height, pointerof(@crop), aspect: 1, height: 260)
      end
    end
  end

  private def card_stack(ui)
    section(ui, "Card stack", "Flick the top card away, left or right.")
    native ui.card_stack_begin("deck", 3, width: 260, height: 200)
    3.times do |depth|
      name, color = CITIES[(@city + depth) % CITIES.size]
      native ui.card_stack_item(depth) do
        ui.box(width: CUI.grow, height: CUI.grow, background: color, pad: 20, justify: :end, gap: 4) do
          ui.text(name, font: :display, size: 22, color: WHITE)
          ui.text("Swipe right to save", size: 13, font: :medium, color: CUI::Color.parse("#fffffff0"))
        end
      end
    end
    direction = native ui.card_stack_end
    return if direction.zero?
    @city = (@city + 1) % CITIES.size
    ui.toast(direction.positive? ? "Saved" : "Skipped")
  end
end
