require "./page"

# A document with a table of contents.
class Gallery::Reader < Gallery::Page
  title "Reader", :file_text

  record Chapter, title : String, anchor : String, level : Int32 = 0

  CHAPTERS = [
    Chapter.new("Introduction", "intro"), Chapter.new("Install", "install"),
    Chapter.new("With CMake", "cmake", 1), Chapter.new("Without CMake", "nocmake", 1),
    Chapter.new("First window", "window"), Chapter.new("Immediate mode", "imm"),
    Chapter.new("Layout", "layout"), Chapter.new("Next steps", "next"),
  ]

  PARAGRAPH = "Components are functions. They draw themselves, handle input and return what happened. Your variables are " \
              "the source of truth, so there is nothing to keep in sync, and conditional interface is just an if statement. "

  CONTENTS = CHAPTERS.map do |chapter|
    native TocItem.new(title: chapter.title, anchor: chapter.anchor, level: chapter.level)
  end

  # The whole page is one component, without a section of its own.
  def components : Array(Component)
    [Component.new("Table of contents")]
  end

  def render(ui : CUI::Frame)
    ui.row(gap: 28, align: :start, width: CUI.grow) do
      ui.scroll(id: "reader", height: 560, width: CUI.grow, gap: 14, fade_edges: true) do
        CHAPTERS.each do |chapter|
          native ui.toc_anchor(chapter.anchor)
          ui.heading(chapter.title, chapter.level.zero? ? 3 : 4)
          3.times { ui.text(PARAGRAPH, color: :text_secondary) }
        end
        ui.gap(200)
      end
      ui.column(width: 200, gap: 10) do
        ui.text("On this page", size: 12, font: :medium, color: :text_muted)
        native ui.toc("reader", CONTENTS, CONTENTS.size)
      end
    end
  end
end
