require "./page"

class Gallery::Inputs < Gallery::Page
  title "Inputs", :type

  COUNTRIES = ["Canada", "Denmark", "Germany", "Iran", "Japan", "Kenya", "Netherlands", "Portugal", "United States"]
  LANGUAGES = %w[C99 C11 C17 C23 C++17 Objective-C Zig Odin Rust]

  @password = CUI::TextBuffer.new(capacity: 63)
  @new_password = CUI::TextBuffer.new(capacity: 63)
  @search = CUI::TextBuffer.new(capacity: 63)
  @about = CUI::TextBuffer.new("Mathematician and writer. I like engines that compute and interfaces that stay out of the way.",
    capacity: 511)
  @topics = %w[design c99 native]
  @code = CUI::TextBuffer.new("418", capacity: 7)
  @country = "Germany"
  @language : String?
  @due : Time? = Time.utc(2026, 11, 14)
  @seats = 3
  @color = CUI::Color.rgb(0x7747ff)

  def render(ui : CUI::Frame)
    fields(ui)
    codes(ui)
    pickers(ui)
  end

  private def fields(ui)
    section(ui, "Text fields", "Labels above, hints and errors below.",
      components: ["Text field", "Password field", "Search field", "Text area"])
    ui.card(gap: 16) do
      pair(ui) do
        ui.input("name", gallery.name, label: "Full name", placeholder: "Maya Okafor")
        verified = gallery.email.value.includes?('@')
        ui.input("email", gallery.email, label: "Email", icon: :at_sign, hint: "We never share your email.",
          badge: verified ? "Verified" : "Optional", badge_tone: verified ? CUI::Tone::Success : CUI::Tone::Neutral)
        ui.input("password", @password, label: "Password", password: true, placeholder: "At least 8 characters",
          error: ("Use 8 or more characters." if 0 < @password.value.bytesize < 8))
        ui.search("search", @search, label: "Search", placeholder: "Search projects")
      end
      ui.textarea("bio", @about, label: "About", height: 96, hint: "Markdown is supported.")
    end
  end

  private def codes(ui)
    section(ui, "Tags, codes and password strength", components: ["Tag input", "One-time code", "Password strength"])
    ui.card(gap: 16) do
      @topics = ui.tag_input("tags", @topics, label: "Topics", placeholder: "Add a topic")
      ui.column(gap: 8) do
        ui.label("Verification code")
        ui.toast("Code entered", tone: :success) if ui.one_time_code("otp", @code)
      end
      ui.column(gap: 8) do
        ui.input("new-pw", @new_password, label: "New password", password: true, placeholder: "Try a long passphrase")
        ui.password_strength(@new_password)
      end
    end
  end

  private def pickers(ui)
    section(ui, "Pickers", components: ["Select", "Date picker", "Number field", "Color picker"])
    ui.card(gap: 16) do
      pair(ui) do
        @country = ui.select("country", COUNTRIES, @country, label: "Country", &.itself)
        @language = ui.select("framework", LANGUAGES, @language, label: "Language", searchable: true,
          placeholder: "Pick a language", &.itself)
        @due = ui.date_picker("due", @due, label: "Due date")
        @seats = ui.number("qty", @seats, 0..99, label: "Seats", width: CUI.grow)
      end
      ui.column(gap: 6) do
        ui.label("Brand color")
        @color = ui.color_picker("brand", @color)
      end
    end
  end
end
