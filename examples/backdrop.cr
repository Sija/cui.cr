# Window backdrops: the platform's window, sidebar and popover materials, a blur
# that follows focus, one that stays when unfocused, and a translucent
# background. Press 1-7 or click a button to switch. CUI_BACKDROP picks one at
# startup: window, sidebar, popover, blur, blur-always, translucent or none.
#
# Press D to switch themes, or T to switch title bars on Windows and
# macOS. Set CUI_CUSTOM_TITLE_BAR=1 to start with the app-drawn title bar.
require "../src/cui"
require "./support/native"

class BackdropDemo < CUI::View
  KEYS = {
    CUI::Key::N1 => CUI::Backdrop::Window,
    CUI::Key::N2 => CUI::Backdrop::Sidebar,
    CUI::Key::N3 => CUI::Backdrop::Popover,
    CUI::Key::N4 => CUI::Backdrop::Translucent,
    CUI::Key::N5 => CUI::Backdrop::None,
    CUI::Key::N6 => CUI::Backdrop::BlurAlways,
    CUI::Key::N7 => CUI::Backdrop::Blur,
  }

  ROWS = [
    [CUI::Backdrop::Window, CUI::Backdrop::Sidebar, CUI::Backdrop::Popover],
    [CUI::Backdrop::Blur, CUI::Backdrop::BlurAlways, CUI::Backdrop::Translucent],
  ]

  @caption_unavailable = false
  @opacity = 191_f32

  getter requested : CUI::Backdrop
  property! window : CUI::Window

  def initialize(@requested)
  end

  def render(ui : CUI::Frame)
    current = window.backdrop # It can change once the window shows.
    custom = window.custom_title_bar?
    native ui.title_bar("title", title: "CUI backdrop") { } if custom

    shortcuts(ui)

    ui.column(pad: 24, gap: 12, width: CUI.grow) do
      ui.heading("Window backdrop", 2)
      ui.secondary("The platform material shows through the window's background.")
      ROWS.each do |backdrops|
        ui.row(gap: 8) { backdrops.each { |backdrop| backdrop_button(ui, backdrop, current) } }
      end
      ui.row(gap: 8) do
        backdrop_button(ui, :none, current)
        ui.button("Dark theme", selected: ui.theme.dark?, tooltip: "Toggle light or dark theme", shortcut: "D") { toggle_theme(ui) }
        if switches_caption?
          ui.button("Custom title bar", selected: custom, tooltip: "Toggle native or custom title bar", shortcut: "T") { toggle_caption(ui) }
        end
      end
      ui.text("Current: #{name(current)} (press 1-7)")
      ui.secondary("The native title bar is unavailable in this mode.") if @caption_unavailable
      ui.text("Requested: #{name(requested)} (not active)") if requested != current
      if current.translucent?
        @opacity = ui.slider("Opacity", @opacity, 0..255, format: "%.0f")
        window.backdrop_opacity = @opacity / 255
      end
      if CUI.backend == "win32" && !custom && (current.translucent? || current.blur_always?)
        ui.secondary("Alt+F4 closes the window, including when a fallback has no system title bar.")
      end
    end
  end

  private def shortcuts(ui)
    toggle_theme(ui) if ui.key_pressed?(:d)
    toggle_caption(ui) if switches_caption? && ui.key_pressed?(:t)
    KEYS.each { |key, backdrop| request(backdrop) if ui.key_pressed?(key) }
  end

  private def backdrop_button(ui, backdrop : CUI::Backdrop, current)
    ui.button(name(backdrop), variant: backdrop == current ? CUI::ButtonVariant::Primary : CUI::ButtonVariant::Default) do
      request(backdrop)
    end
  end

  private def name(backdrop)
    case backdrop
    when .none?        then "Opaque"
    when .blur_always? then "Blur (always)"
    else                    backdrop.to_s
    end
  end

  private def request(backdrop)
    @requested = backdrop
    window.request_backdrop(backdrop)
    @caption_unavailable = false
  end

  private def toggle_theme(ui)
    window.follow_system_theme = false
    ui.theme = ui.theme.dark? ? CUI::ThemeMode::Light : CUI::ThemeMode::Dark
  end

  private def toggle_caption(ui)
    @caption_unavailable = !window.request_custom_title_bar(!window.custom_title_bar?)
    ui.request_redraw if @caption_unavailable
  end

  private def switches_caption? : Bool
    CUI.backend.in?("win32", "cocoa")
  end
end

# The Windows names of the materials work too.
requested = case ENV["CUI_BACKDROP"]?
            when "sidebar", "mica-alt"           then CUI::Backdrop::Sidebar
            when "popover", "acrylic"            then CUI::Backdrop::Popover
            when "blur"                          then CUI::Backdrop::Blur
            when "blur-always", "acrylic-legacy" then CUI::Backdrop::BlurAlways
            when "translucent", "transparent"    then CUI::Backdrop::Translucent
            when "none"                          then CUI::Backdrop::None
            else                                      CUI::Backdrop::Window
            end
demo = BackdropDemo.new(requested)
CUI.run("CUI backdrop", width: 540, height: 420, follow_system_theme: true, backdrop: requested,
  custom_title_bar: ENV["CUI_CUSTOM_TITLE_BAR"]? == "1") do |ui, window|
  demo.window = window
  demo.render(ui)
end
