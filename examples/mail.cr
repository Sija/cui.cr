# Mail: a three pane inbox with folders, search, a reading pane and a compose
# dialog. Narrower windows drop to two panes with the folders in a drawer, and a
# phone shows one pane at a time.
require "../src/cui"
require "./support/canvas"

class Mail < CUI::View
  enum Folder
    Inbox
    Starred
    Sent
    Archive

    def icon : CUI::Icon
      case self
      in .inbox?   then CUI::Icon::Inbox
      in .starred? then CUI::Icon::Star
      in .sent?    then CUI::Icon::Send
      in .archive? then CUI::Icon::Archive
      end
    end

    def include?(message : Message) : Bool
      starred? ? message.starred? : message.folder == self
    end
  end

  enum Label
    Work
    Personal
    Urgent
    Merged

    def tone : CUI::Tone
      case self
      in .work?     then CUI::Tone::Info
      in .personal? then CUI::Tone::Violet
      in .urgent?   then CUI::Tone::Warning
      in .merged?   then CUI::Tone::Success
      end
    end
  end

  class Message
    getter from : String
    getter email : String
    getter subject : String
    getter preview : String
    getter time : String
    getter body : String
    getter label : Label?
    property folder : Folder
    property? unread : Bool
    property? starred : Bool

    def initialize(@from, @email, @subject, @preview, @time, @body, *, @label = nil,
                   @folder = Folder::Inbox, @unread = false, @starred = false)
    end

    def matches?(query : String) : Bool
      "#{from} #{subject} #{preview}".downcase.includes?(query.downcase)
    end
  end

  @messages = [
    Message.new("Jonas Berg", "jonas@northlight.io", "Review of the onboarding flow",
      "I went through all six screens on a 13 inch laptop. Step three scrolls before the button is visible.",
      "9:41", <<-TEXT, label: :work, starred: true),
        Hi Maya,

        I went through all six screens on a 13 inch laptop. Step three scrolls before the button is visible, and the skip link reads like an error.

        Could we look at it together on Thursday at 10?

        Jonas
        TEXT
    Message.new("Priya Nair", "priya@harbor.dev", "Invoice 2024-118",
      "The October invoice is attached. Payment terms are 30 days as usual.",
      "8:15", <<-TEXT, unread: true),
        Hi,

        The October invoice is attached. Payment terms are 30 days as usual. Let me know if the purchase order number needs to change.

        Priya
        TEXT
    Message.new("Tomas Rivera", "tomas@kiln.app", "Export is slow for large projects",
      "A 900 file project takes about four minutes to export on my machine.",
      "Yesterday", <<-TEXT, label: :urgent, starred: true),
        A 900 file project takes about four minutes to export on my machine, most of it in the thumbnail step. I attached a trace.

        Tomas
        TEXT
    Message.new("Lena Fischer", "lena@fischer.dev", "Re: Release notes draft",
      "Looks good. I tightened the second paragraph and fixed two links.",
      "Yesterday", <<-TEXT, label: :merged),
        Looks good. I tightened the second paragraph and fixed two links that pointed at the old docs.

        Lena
        TEXT
    Message.new("Aiko Tanaka", "aiko@tanaka.design", "Icons for the settings page",
      "Here are the twelve icons at 16 and 20 px, outline only.",
      "Mon", <<-TEXT, label: :personal),
        Here are the twelve icons at 16 and 20 px, outline only, on the same 1.5 px stroke as the rest of the set.

        Aiko
        TEXT
    Message.new("Sam Whitfield", "sam@whitfield.co", "Office closed on Friday",
      "The building is closed for maintenance. Work from home if you can.",
      "Mon", <<-TEXT, folder: :archive, starred: true),
        The building is closed for maintenance on Friday. Work from home if you can; the server room stays reachable over the VPN.

        Sam
        TEXT
  ]

  @folder = Folder::Inbox
  @selected : Message?
  @query = CUI::TextBuffer.new(capacity: 63)
  @folders_share = 0.2_f32
  @list_share = 0.38_f32

  @compose = CUI::Disclosure.new
  @to = CUI::TextBuffer.new(capacity: 95)
  @subject = CUI::TextBuffer.new(capacity: 127)
  @body = CUI::TextBuffer.new(capacity: 1023)

  @panes = 3                    # 3, 2 or 1, from the window width.
  @reading = false              # With one pane: the message is open.
  @drawer = CUI::Disclosure.new # The folders, below three panes.

  def initialize
    @selected = @messages.first
  end

  def render(ui : CUI::Frame)
    @compose.open if !ui.wants_keyboard? && ui.key_pressed?(:c)
    @panes = case ui.viewport.x
             when .< 720  then 1
             when .< 1100 then 2
             else              3
             end
    @drawer.close if @panes == 3

    ui.box(width: CUI.grow, height: CUI.grow, background: :background) do
      case @panes
      when 3
        @folders_share = ui.split("outer", @folders_share, min_first: 200, min_second: 600) do
          folders(ui)
          ui.split_next
          list_and_reader(ui, min_list: 280)
        end
      when 2
        list_and_reader(ui, min_list: 260)
      else
        @reading && @selected ? reading_pane(ui) : message_list(ui)
      end
    end
    ui.sheet("Mail", @drawer, side: :left, size: 280) { folders(ui, drawer: true) }
    compose_dialog(ui)
  end

  private def list_and_reader(ui, min_list)
    @list_share = ui.split("inner", @list_share, min_first: min_list, min_second: 320) do
      message_list(ui)
      ui.split_next
      reading_pane(ui)
    end
  end

  private def folders(ui, drawer = false)
    ui.column(width: CUI.grow, height: CUI.grow, background: drawer ? nil : CUI::Token::SurfaceMuted,
      pad: drawer ? 0 : 12, gap: 2) do
      ui.row(pad_x: 6, pad_bottom: 12, gap: 10) do
        ui.avatar("Maya Okafor", size: 28)
        ui.column(width: CUI.grow) do
          ui.text("Maya Okafor", font: :medium, wrap: false)
          ui.text("maya@fieldwork.studio", size: 12, color: :text_secondary, wrap: false)
        end
      end
      ui.button("Compose", variant: :primary, icon: :square_pen, full_width: true) do
        @compose.open
        @drawer.close
      end
      ui.gap(10)
      Folder.each { |folder| folder_item(ui, folder) }
      ui.spacer
      ui.nav_section("Labels")
      {Label::Work, Label::Personal, Label::Urgent}.each do |label|
        ui.row(gap: 10, pad_x: 10, pad_y: 6) { ui.badge(label.to_s, tone: label.tone) }
      end
    end
  end

  private def folder_item(ui, folder)
    unread = @messages.count { |message| message.unread? && folder.include?(message) }
    ui.nav_item(folder.to_s, icon: folder.icon, selected: folder == @folder,
      badge: unread.zero? ? nil : unread.to_s) do
      @folder = folder
      @selected = nil
      @reading = false
      @drawer.close
    end
  end

  private def message_list(ui)
    ui.column(width: CUI.grow, height: CUI.grow, gap: 10, pad: 12) do
      ui.row(pad_x: 4, pad_top: 4, gap: 6, width: CUI.grow) do
        ui.icon_button(:menu, "Folders") { @drawer.open } if @panes < 3
        ui.box(width: CUI.grow) { ui.heading(@folder.to_s, 4) }
        ui.icon_button(:square_pen, "Compose") { @compose.open } if @panes < 3
      end
      ui.search("search", @query, placeholder: "Search mail", size: :sm)
      ui.scroll(id: "list", fade_edges: true) do
        query = @query.value
        shown = @messages.select { |message| @folder.include?(message) && message.matches?(query) }
        shown.each_with_index do |message, index|
          ui.scope(@messages.index!(message)) { message_row(ui, message, shown[index + 1]?) }
        end
        if shown.empty?
          ui.empty_state("No messages", icon: :inbox, description: "You are all caught up.")
        end
      end
    end
  end

  private def message_row(ui, message, following)
    ui.stack(width: CUI.grow) do
      row_background(ui, message, following)
      # Every row keeps the dot's gutter, so names line up read or unread.
      ui.row(width: CUI.grow, pad_y: 12, pad_right: 12, pad_left: 0, align: :start) do
        ui.box(width: 26, pad_top: 6, align: :center) do
          ui.box(width: 7, height: 7, radius: 4, background: :accent) { } if message.unread?
        end
        ui.column(gap: 3, width: CUI.grow) do
          ui.row(gap: 8, width: CUI.grow) do
            ui.text(message.from, font: message.unread? ? CUI::Font::Medium : CUI::Font::Body, wrap: false, width: CUI.grow)
            ui.text(message.time, size: 12, color: :text_muted, wrap: false)
          end
          ui.text(message.subject, font: :medium, size: 12.5, wrap: false)
          ui.text(message.preview, size: 12, color: :text_secondary, wrap: false)
        end
      end
    end
    ui.context_menu("row-menu") do
      ui.menu_item(message.unread? ? "Mark as read" : "Mark as unread", icon: :mail) do
        message.unread = !message.unread?
      end
      ui.menu_item(message.starred? ? "Unstar" : "Star", icon: :star) { message.starred = !message.starred? }
      ui.menu_item("Archive", icon: :archive) { message.folder = :archive }
    end
  end

  # A quiet fill when selected or hovered, a hairline between the others.
  private def row_background(ui, message, following)
    selected = message == @selected
    divided = following && following != @selected
    hovered = false
    result = ui.canvas("bg", CUI.grow, CUI.grow) do |canvas, area|
      if selected
        canvas.rect(area, :active, radius: 10)
      elsif hovered
        canvas.rect(area, :hover, radius: 10)
      elsif divided
        canvas.rect({area.x + 26, area.y + area.h - 1, area.w - 38, 1}, :border_subtle)
      end
    end
    hovered = result.hovered
    return unless result.clicked
    @selected = message
    @reading = true
    message.unread = false
  end

  private def reading_pane(ui)
    ui.column(width: CUI.grow, height: CUI.grow) do
      if message = @selected
        reader_actions(ui, message)
        ui.separator
        reader(ui, message) if @selected
      else
        ui.column(width: CUI.grow, height: CUI.grow, justify: :center) do
          ui.empty_state("No message selected", icon: :mail, description: "Choose a message to read it here.")
        end
      end
    end
  end

  private def reader_actions(ui, message)
    ui.row(gap: 4, pad_x: @panes == 1 ? 12 : 20, pad_y: 10) do
      ui.icon_button(:chevron_left, "Back to the list") { @reading = false } if @panes == 1
      ui.icon_button(:archive, "Archive", shortcut: "E") do
        message.folder = :archive
        @selected = nil
        ui.toast("Archived", action: "Undo")
      end
      ui.icon_button(:trash2, "Delete")
      ui.icon_button(:star, message.starred? ? "Unstar" : "Star", selected: message.starred?,
        color: message.starred? ? CUI::Token::Warning : nil) { message.starred = !message.starred? }
      ui.spacer
      ui.button("Reply", icon: :undo2, size: :sm) do
        @compose.open
        @to.value = message.email
        @subject.value = "Re: #{message.subject}"
      end
    end
  end

  private def reader(ui, message)
    ui.scroll(id: "reader", pad: @panes == 1 ? 16 : 28, gap: 18, fade_edges: true) do
      ui.heading(message.subject, 3)
      ui.row(gap: 12) do
        ui.avatar(message.from, size: 36)
        ui.column(gap: 1, width: CUI.grow) do
          ui.text(message.from, font: :medium, wrap: false)
          ui.text(message.email, size: 12, color: :text_secondary, wrap: false)
        end
        if label = message.label
          ui.badge(label.to_s, tone: label.tone)
        end
        ui.text(message.time, size: 12, color: :text_muted, wrap: false)
      end
      ui.text(message.body, line_height: 1.6)
    end
  end

  private def compose_dialog(ui)
    ui.dialog("New message", @compose, width: 560) do
      ui.input("to", @to, label: "To", icon: :at_sign, autofocus: true)
      ui.input("subject", @subject, label: "Subject")
      ui.textarea("body", @body, height: 180, placeholder: "Write your message")
      ui.dialog_footer do
        ui.button("Discard", variant: :ghost) { close_draft }
        ui.button("Send", variant: :primary, icon: :send, disabled: @to.empty?) do
          ui.toast("Message sent", description: @subject.empty? ? "No subject" : @subject.value, tone: :success)
          close_draft
        end
      end
    end
  end

  private def close_draft
    @compose.close
    {@to, @subject, @body}.each(&.clear)
  end
end

mail = Mail.new
CUI.run("Mail", width: 1280, height: 800, accent: :blue) { |ui| mail.render(ui) }
