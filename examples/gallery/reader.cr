require "./page"

# A document with a table of contents.
class Gallery::Reader < Gallery::Page
  title "Reader", :file_text

  CHAPTERS = [
    CUI::TocItem.new("Introduction", "intro"), CUI::TocItem.new("Install", "install"),
    CUI::TocItem.new("With CMake", "cmake", 1), CUI::TocItem.new("Without CMake", "nocmake", 1),
    CUI::TocItem.new("First window", "window"), CUI::TocItem.new("Immediate mode", "imm"),
    CUI::TocItem.new("Layout", "layout"), CUI::TocItem.new("Next steps", "next"),
  ]

  PARAGRAPH = "Components are functions. They draw themselves, handle input and return what happened. Your variables are " \
              "the source of truth, so there is nothing to keep in sync, and conditional interface is just an if statement. "

  # The whole page is one component, without a section of its own.
  def components : Array(Component)
    [Component.new("Table of contents")]
  end

  def render(ui : CUI::Frame)
    ui.row(gap: 28, align: :start, width: CUI.grow) do
      ui.scroll(id: "reader", height: 560, width: CUI.grow, gap: 14, fade_edges: true) do
        CHAPTERS.each do |chapter|
          ui.toc_anchor(chapter.anchor)
          ui.heading(chapter.title, chapter.level.zero? ? 3 : 4)
          3.times { ui.text(PARAGRAPH, color: :text_secondary) }
        end
        ui.gap(200)
      end
      ui.column(width: 200, gap: 10) do
        ui.text("On this page", size: 12, font: :medium, color: :text_muted)
        ui.toc("reader", CHAPTERS)
      end
    end
  end
end
