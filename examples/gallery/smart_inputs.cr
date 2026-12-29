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
  @palette_keys = LibCUI::KeyCombo.new(mods: PRIMARY | LibCUI::Mod::Shift.value, key: CUI::Key::P)
  @search_keys = LibCUI::KeyCombo.new
  @message = CUI::TextBuffer.new("Release notes are up ", capacity: 159)
  @recent_emoji = CUI::TextBuffer.new(capacity: 255)
  @skin_tone = 0

  def render(ui : CUI::Frame)
    section(ui, "Inline edit", "Click the text to edit it in place. Enter saves, Esc cancels.")
    ui.column(gap: 6) do
      native ui.inline_edit("title", @title, @title.capacity + 1, font: :display, size: 26)
      native ui.inline_edit("owner", @owner, @owner.capacity + 1, placeholder: "Add an owner")
    end
    section(ui, "Scrub fields", "Drag sideways to change the value, Shift for fine steps, click to type.")
    ui.row(gap: 12, wrap: true) do
      native ui.scrub("Opacity", pointerof(@opacity), 0, 100, suffix: "%")
      native ui.scrub("Radius", pointerof(@radius), 0, 48, step: 0.5, format: "%.1f", suffix: "px")
      native ui.scrub("Blur", pointerof(@blur), 0, 80, suffix: "px", width: 140)
    end
    money(ui)
    section(ui, "Prefix and suffix", "Any text field can carry muted text before and after the value.")
    ui.row(gap: 12, wrap: true) do
      ui.input("url", @url, prefix: "https://", width: 260)
      ui.input("weight", @weight, suffix: "kg", width: 120)
    end
    section(ui, "Shortcut recorder", "Click, then press a combination. Backspace clears.")
    ui.row(gap: 12, wrap: true) do
      native ui.shortcut_recorder("palette-key", pointerof(@palette_keys))
      native ui.shortcut_recorder("search-key", pointerof(@search_keys), placeholder: "Record shortcut")
    end
    emoji(ui)
  end

  private def money(ui)
    section(ui, "Money", "Grouped digits at rest, plain digits while typing.")
    ui.row(gap: 12, align: :start) do
      ui.box(width: 240) do
        native ui.money_input("amount", pointerof(@amount), label: "Amount", code: "USD")
      end
      ui.box(width: 240) do
        native ui.money_input("salary", pointerof(@salary), label: "Salary", symbol: "€", code: "EUR", decimals: -1,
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
        picked = native ui.emoji_picker("emoji", recent: @recent_emoji, recent_cap: @recent_emoji.capacity + 1,
          tone: pointerof(@skin_tone), height: 260)
        append(ui, String.new(picked)) if picked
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
