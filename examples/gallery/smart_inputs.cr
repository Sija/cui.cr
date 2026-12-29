require "./page"

class Gallery::SmartInputs < Gallery::Page
  title "Smart inputs", :square_pen

  @title = CUI::TextBuffer.new("Q3 roadmap", capacity: 127)
  @owner = CUI::TextBuffer.new("Jonas Berg", capacity: 63)
  @opacity = 80_f32
  @radius = 12_f32
  @blur = 24_f32
  @amount = 1249.5
  @salary = 98_000.0
  @url = CUI::TextBuffer.new("cui.dev", capacity: 95)
  @weight = CUI::TextBuffer.new("72", capacity: 15)
  @palette_keys : CUI::Shortcut? = CUI::Shortcut.new(:p, primary: true, shift: true)
  @search_keys : CUI::Shortcut?
  @message = CUI::TextBuffer.new("Release notes are up ", capacity: 159)
  @emoji = CUI::EmojiMemory.new

  def render(ui : CUI::Frame)
    section(ui, "Inline edit", "Click the text to edit it in place. Enter saves, Esc cancels.")
    ui.column(gap: 6) do
      ui.inline_edit("title", @title, font: :display, size: 26)
      ui.inline_edit("owner", @owner, placeholder: "Add an owner")
    end
    section(ui, "Scrub fields", "Drag sideways to change the value, Shift for fine steps, click to type.")
    ui.row(gap: 12, wrap: true) do
      @opacity = ui.scrub("Opacity", @opacity, 0..100, suffix: "%")
      @radius = ui.scrub("Radius", @radius, 0..48, step: 0.5, format: "%.1f", suffix: "px")
      @blur = ui.scrub("Blur", @blur, 0..80, suffix: "px", width: 140)
    end
    money(ui)
    section(ui, "Prefix and suffix", "Any text field can carry muted text before and after the value.")
    ui.row(gap: 12, wrap: true) do
      ui.input("url", @url, prefix: "https://", width: 260)
      ui.input("weight", @weight, suffix: "kg", width: 120)
    end
    section(ui, "Shortcut recorder", "Click, then press a combination. Backspace clears.")
    ui.row(gap: 12, wrap: true) do
      @palette_keys = ui.shortcut_recorder("palette-key", @palette_keys)
      @search_keys = ui.shortcut_recorder("search-key", @search_keys, placeholder: "Record shortcut")
    end
    emoji(ui)
  end

  private def money(ui)
    section(ui, "Money", "Grouped digits at rest, plain digits while typing.")
    ui.row(gap: 12, align: :start) do
      ui.box(width: 240) do
        @amount = ui.money_input("amount", @amount, label: "Amount", code: "USD")
      end
      ui.box(width: 240) do
        @salary = ui.money_input("salary", @salary, label: "Salary", symbol: "€", code: "EUR", decimals: 0,
          hint: "Gross per year")
      end
    end
  end

  private def emoji(ui)
    section(ui, "Emoji picker", "Search by name, jump by group, pick a skin tone. Recent emoji come first.")
    ui.row(gap: 8, align: :center, width: CUI.grow, max_width: 480) do
      ui.input("message", @message, width: CUI.grow)
      ui.icon_button(:smile, "Emoji") { ui.toggle_popover("emoji-pop") }
      ui.popover("emoji-pop", placement: :bottom_end, width: 340) do
        ui.emoji_picker("emoji", @emoji, height: 260).try { |picked| append(ui, picked) }
      end
    end
  end

  private def append(ui, emoji)
    message = @message.value + emoji
    return if message.bytesize > @message.capacity
    @message.value = message
    ui.close_popover("emoji-pop")
  end
end
