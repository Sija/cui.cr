# A window that draws its own title bar. A sidebar reaches up into it with a
# segment of its own, and the main segment beside it holds navigation, a search
# field, actions and the window buttons. On macOS the system's own buttons stay,
# in the segment on the left. The panel button hides the sidebar, and its segment
# with it.
#
# --system-frame keeps the system's title bar, --fixed-size makes the window not
# resizable and --software draws with the software renderer.
require "../src/cui"
require "./support/native"

class TitleBar < CUI::View
  enum Page
    Home
    Inbox
    Starred

    def icon : CUI::Icon
      case self
      in .home?    then CUI::Icon::House
      in .inbox?   then CUI::Icon::Inbox
      in .starred? then CUI::Icon::Star
      end
    end
  end

  @query = CUI::TextBuffer.new(capacity: 95)
  @page = Page::Home
  @sidebar = true

  property! window : CUI::Window

  def render(ui : CUI::Frame)
    ui.row(width: CUI.grow, height: CUI.grow) do
      sidebar(ui) if @sidebar
      ui.column(width: CUI.grow, height: CUI.grow) do
        main_bar(ui)
        ui.column(pad: 24, gap: 8) do
          ui.text(@page.to_s, size: 22, font: :medium)
          ui.text(@query.empty? ? hint : @query.value, color: :text_muted)
        end
      end
    end
  end

  private def hint
    if window.custom_title_bar?
      "Drag the empty part of either title bar segment to move the window."
    else
      "The system draws the title bar here, and these bars show without window buttons."
    end
  end

  private def sidebar(ui)
    ui.column(width: 240, height: CUI.grow, background: :surface_muted) do
      native ui.title_bar("side", icon: :square_terminal, title: "Workspace", no_window_buttons: true, no_border: true) do
        ui.spacer
        sidebar_button(ui)
      end
      ui.column(pad: 8, gap: 2) do
        Page.each do |page|
          ui.nav_item(page.to_s, icon: page.icon, selected: page == @page) { @page = page }
        end
      end
    end
    ui.separator
  end

  private def main_bar(ui)
    # The icon and the title move into the sidebar's segment while it is open.
    icon, title = @sidebar ? {nil, nil} : {CUI::Icon::SquareTerminal, "Workspace"}
    native ui.title_bar("title", icon: icon, title: title) do
      sidebar_button(ui) unless @sidebar
      ui.icon_button(:arrow_left, "Back", size: :sm, disabled: @page.home?) { @page -= 1 }
      ui.icon_button(:arrow_right, "Forward", size: :sm, disabled: @page.starred?) { @page += 1 }
      ui.spacer
      ui.search("find", @query, placeholder: "Search", size: :sm, width: 280)
      ui.spacer
      dark = ui.theme.dark?
      ui.icon_button(dark ? CUI::Icon::Sun : CUI::Icon::Moon, "Switch theme", size: :sm) do
        ui.theme = dark ? CUI::ThemeMode::Light : CUI::ThemeMode::Dark
      end
    end
  end

  # In the sidebar's segment while it is open, and in the main one while it is not.
  private def sidebar_button(ui)
    ui.icon_button(:panel_left, @sidebar ? "Hide sidebar" : "Show sidebar", size: :sm) { @sidebar = !@sidebar }
  end
end

view = TitleBar.new
CUI.run("Title bar", width: 960, height: 520, min_width: 640,
  custom_title_bar: !ARGV.includes?("--system-frame"),
  resizable: !ARGV.includes?("--fixed-size"),
  renderer: ARGV.includes?("--software") ? CUI::Renderer::Software : CUI::Renderer::Auto) do |ui, window|
  view.window = window
  view.render(ui)
end
