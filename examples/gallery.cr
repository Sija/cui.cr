# The component gallery: every component in the library, a page for each group.
require "../src/cui"
require "./support/canvas"
require "./gallery/*"

class Gallery < CUI::View
  # The accents as the buttons under the page list show them.
  SWATCHES = {
    CUI::Accent::Neutral => 0x555555, CUI::Accent::Violet => 0x7747ff, CUI::Accent::Blue => 0x0562ef,
    CUI::Accent::Green => 0x00864b, CUI::Accent::Amber => 0xf3ad20, CUI::Accent::Orange => 0xc25300,
    CUI::Accent::Coral => 0xd1403a, CUI::Accent::Rose => 0xd23286,
  }.transform_values { |color| CUI::Color.rgb(color) }

  THEMES = {"Light" => CUI::Icon::Sun, "Dark" => CUI::Icon::Moon}

  DARK     = CUI::Command.new("Toggle dark mode", :moon, "Preferences", CUI.shortcut_label(:j, primary: true))
  ACCENT   = CUI::Command.new("Change accent color", :palette, "Preferences")
  CREATE   = CUI::Command.new("New project", :plus, "Actions", CUI.shortcut_label(:n, primary: true))
  INVITE   = CUI::Command.new("Invite teammate", :user_plus, "Actions")
  SETTINGS = CUI::Command.new("Open settings", :settings, "Actions", CUI.shortcut_label(:comma, primary: true))

  COMMANDS = [DARK, ACCENT, CREATE, INVITE, SETTINGS]

  # What more than one page or dialog shows.
  getter name = CUI::TextBuffer.new("Maya Okafor", capacity: 63)
  getter email = CUI::TextBuffer.new("maya@fieldwork.studio", capacity: 95)
  property? terms = false
  property? newsletter = true
  property? marketing = false
  property? wifi = true
  property? bluetooth = false
  property brightness = 40_f32

  getter profile = CUI::Disclosure.new
  getter notifications = CUI::Disclosure.new
  getter palette = CUI::Disclosure.new
  getter confirm = CUI::Disclosure.new

  @drawer = CUI::Disclosure.new # The page list on a narrow window.
  @accent : CUI::Accent = :neutral
  @scroll_to_top = false

  # The section to scroll to, until the page is there.
  getter target : String?
  # Where that section is: with no size before its first layout, and `nil` when
  # the page has not drawn it.
  property target_area : CUI::Rect?
  @target_offset = Float32::NAN

  getter components : Array(Page) do
    [Overview, Buttons, Inputs, Selection, Navigation, Overlays, Feedback, DataDisplay, Charts].map(&.new(self).as(Page))
  end

  getter extended : Array(Page) do
    [Actions, SmartInputs, Pickers, Capture, Disclosures, Reader, DataGrid, Code, Social, Planning, MoreCharts,
     Motion, Assistant, Audio, Files, DeveloperTools, MoreDeveloperTools, Instruments, Creative, Canvases,
     Voice].map(&.new(self).as(Page))
  end

  getter page : Page { components.first }

  # The commands that turn to a page, and those that also scroll to a component.
  private getter destinations : Hash(CUI::Command, {Page, String?}) do
    pages = components + extended
    found = pages.to_h { |page| {CUI::Command.new("Go to #{page.name}", page.icon, "Pages"), {page, nil.as(String?)}} }
    pages.each do |page|
      page.components.each do |component|
        found[CUI::Command.new(component.name, page.icon, page.name)] = {page, component.section}
      end
    end
    found
  end

  # What the command palette lists: the pages, the other commands, the components.
  private getter commands : Array(CUI::Command) do
    pages, parts = destinations.keys.partition { |command| command.group == "Pages" }
    pages + COMMANDS + parts
  end

  property! window : CUI::Window

  # Whether the theme is the one of the system, until another is picked.
  getter? system_theme = false

  def system_theme=(@system_theme : Bool)
    window.follow_system_theme = system_theme?
  end

  # Turns to the page of the given class.
  def open(page : Page.class) : Nil
    show(components.find! { |component| component.class == page })
  end

  # Turns to the *page*, and scrolls to its top or to the *section*.
  private def show(page, section = nil)
    @page = page
    @drawer.close
    @scroll_to_top = section.nil?
    @target = section
    @target_offset = Float32::NAN
  end

  def render(ui : CUI::Frame)
    unless ui.wants_keyboard?
      palette.toggle if ui.shortcut?(:k, primary: true)
      toggle_theme(ui) if ui.shortcut?(:j, primary: true)
    end
    # The page list moves into a drawer behind a menu button.
    narrow = ui.viewport.x < 760
    @drawer.close unless narrow

    ui.row(width: CUI.grow, height: CUI.grow, align: :stretch, background: :background) do
      unless narrow
        sidebar(ui)
        ui.separator
      end
      ui.scroll(id: "main", width: CUI.grow, fade_edges: true) do
        ui.row(justify: :center, align: :start) do
          ui.column(width: CUI.grow, max_width: 920, pad_x: narrow ? 16 : 40, pad_top: narrow ? 12 : 36,
            pad_bottom: 64, gap: 20, id: "page") do
            menu_bar(ui) if narrow
            content(ui)
          end
        end
      end
      follow_target(ui)
    end
    ui.sheet("CUI", @drawer, side: :left, size: 280) do
      ui.column(width: CUI.grow, height: CUI.grow, gap: 2) { navigation(ui) }
    end
    dialogs(ui)
  end

  # Scrolls to the page's target once its layout is known. That takes a frame or
  # two after the page turned, and one more tells that it stayed in its place.
  private def follow_target(ui)
    if @scroll_to_top
      ui.scroll_to("main", 0)
      @scroll_to_top = false
    end
    return unless target
    ui.request_redraw
    area, @target_area = target_area, nil
    return @target = nil unless area
    return if area.h.zero?
    offset = area.y - ui.rect("page").y - 16
    ui.scroll_to("main", offset)
    @target = nil if offset == @target_offset
    @target_offset = offset
  end

  private def menu_bar(ui)
    ui.row(gap: 8, width: CUI.grow) do
      ui.icon_button(:menu, "Components") { @drawer.open }
      ui.text("CUI", font: :medium, size: 15)
    end
  end

  private def content(ui)
    page = self.page
    unless page.is_a?(Overview)
      ui.column(gap: 6, pad_bottom: 8) { ui.heading(page.name, 2) }
    end
    if page.in?(extended)
      ui.render(page, key: page.name) # Ids on different pages never meet.
    else
      ui.render(page)
    end
  end

  private def sidebar(ui)
    ui.column(width: 240, height: CUI.grow, background: :surface_muted, pad: 12, gap: 2) do
      ui.row(gap: 10, pad_x: 8, pad_top: 6, pad_bottom: 18) do
        ui.stack(width: 28, height: 28, radius: 9, background: :foreground, align: :center, justify: :center) do
          ui.text("C", font: :display, size: 16, color: :background, line_height: 1)
        end
        ui.text("CUI", font: :medium, size: 15, wrap: false)
        ui.spacer
        ui.badge("v1.6", size: :sm)
      end
      navigation(ui)
    end
  end

  private def navigation(ui)
    ui.scroll(id: "nav", height: CUI.grow, gap: 2) do
      ui.nav_section("Components")
      page_links(ui, components)
      ui.gap(10)
      ui.nav_section("Extended")
      page_links(ui, extended)
    end
    ui.column(gap: 12, pad: 8) do
      theme_picker(ui)
      ui.row(justify: :between) do
        SWATCHES.each { |accent, color| swatch(ui, accent, color) }
      end
    end
  end

  # Light or dark. The theme of the system shows as a third choice while it is
  # followed, so that picking the one in use stops that too. Three labels do not
  # fit here, so then there are only icons.
  private def theme_picker(ui)
    labels, icons = THEMES.keys, THEMES.values
    current = ui.theme.dark? ? 1 : 0
    if system_theme?
      labels, icons, current = ["", "", ""], icons + [CUI::Icon::Monitor], 2
    end
    choice = ui.segmented("theme", labels, current, full_width: true, icons: icons, size: :sm)
    use_theme(ui, choice == 1 ? CUI::ThemeMode::Dark : CUI::ThemeMode::Light) if choice != current
  end

  private def page_links(ui, pages)
    pages.each do |page|
      ui.nav_item(page.name, icon: page.icon, selected: page == self.page, group: "pages") do
        show(page)
      end
    end
  end

  private def swatch(ui, accent, color)
    selected = accent == @accent
    area = ui.canvas("accent-#{accent.value}", 22, 22) do |canvas, area|
      center = {area.x + area.w / 2, area.y + area.h / 2}
      canvas.circle(center, area.w / 2, :foreground) if selected
      canvas.circle(center, area.w / 2 - (selected ? 2 : 0), :surface_muted)
      canvas.circle(center, area.w / 2 - 4, color)
    end
    ui.tooltip(accent.to_s.downcase)
    ui.accent = @accent = accent if area.clicked
  end

  private def toggle_theme(ui)
    use_theme(ui, ui.theme.dark? ? CUI::ThemeMode::Light : CUI::ThemeMode::Dark)
  end

  private def use_theme(ui, theme)
    self.system_theme = false
    ui.theme = theme
  end

  private def dialogs(ui)
    profile_dialog(ui)
    confirm_dialog(ui)
    notifications_sheet(ui)
    run(ui, ui.command_palette(palette, commands))
  end

  private def profile_dialog(ui)
    ui.dialog("Edit profile", profile, description: "Changes are visible to your team.", draggable: true, resizable: true) do
      ui.input("dlg-name", name, label: "Name")
      ui.input("dlg-email", email, label: "Email", icon: :mail)
      @wifi = ui.switch("Public profile", wifi?)
      ui.dialog_footer do
        ui.button("Cancel") { profile.close }
        ui.button("Save changes", variant: :primary) do
          profile.close
          ui.toast("Profile updated", tone: :success)
        end
      end
    end
  end

  private def confirm_dialog(ui)
    ui.dialog("Delete this project?", confirm, width: 400,
      description: "This removes the project and its history for everyone. You cannot undo this.") do
      ui.dialog_footer do
        ui.button("Cancel##confirm") { confirm.close }
        ui.button("Delete project", variant: :danger) do
          confirm.close
          ui.toast("Project deleted", tone: :danger, action: "Undo")
        end
      end
    end
  end

  private def notifications_sheet(ui)
    ui.sheet("Notifications", notifications, description: "Choose what we tell you about.") do
      @newsletter = ui.switch("Comments", newsletter?, description: "When someone replies to you.")
      @wifi = ui.switch("Mentions", wifi?, description: "When someone mentions you.")
      @bluetooth = ui.switch("Weekly digest", bluetooth?, description: "A summary every Monday.")
      ui.separator
      ui.label("Recent")
      ui.list_item("Jonas commented on Release 1.0", avatar: "Jonas Berg", subtitle: "2 minutes ago")
      ui.list_item("Priya invited you to Engines", avatar: "Priya Nair", subtitle: "1 hour ago")
    end
  end

  private def run(ui, command)
    destinations[command]?.try { |page, section| show(page, section) } if command
    case command
    when CREATE   then open(Feedback)
    when DARK     then toggle_theme(ui)
    when ACCENT   then ui.accent = @accent = CUI::Accent.new((@accent.value + 1) % SWATCHES.size)
    when INVITE   then profile.open
    when SETTINGS then notifications.open
    end
  end
end

gallery = Gallery.new
CUI.run("CUI Gallery", width: 1240, height: 820, min_width: 720, min_height: 480) do |ui, window|
  gallery.window = window
  gallery.render(ui)
end
