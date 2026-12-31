module CUI
  # The live theme values, reached through `Frame#style`. Changes apply on the
  # next frame. Sizes are in points.
  #
  # Changing the theme mode or accent rebuilds the colors and keeps the rest.
  struct Style
    private SIZES = %w[radius_control radius_panel radius_surface control_sm control_md control_lg
      text_xs text_sm text_body text_lg font_scale spacing motion]

    # :nodoc:
    def initialize(@frame : Frame)
    end

    {% for field, about in {
                             radius_control: "Corner radius of buttons and inputs.",
                             radius_panel:   "Corner radius of menus and popovers.",
                             radius_surface: "Corner radius of cards and dialogs.",
                             control_sm:     "Height of small controls.",
                             control_md:     "Height of controls.",
                             control_lg:     "Height of large controls.",
                             text_xs:        "Size of the smallest text.",
                             text_sm:        "Size of small text.",
                             text_body:      "Size of body text.",
                             text_lg:        "Size of large text.",
                             font_scale:     "Scales all text. 1 is the default.",
                             spacing:        "Scales the padding and gaps inside buttons and property inspectors. 1 is\n# the default, and 0 means the same.",
                             motion:         "Scales the duration of animations. 1 is the default, and 0 reduces motion.",
                           } %}
      # {{ about.id }}
      def {{ field.id }} : Float32
        theme.value.{{ field.id }}
      end

      # :ditto:
      def {{ field.id }}=(value : Number)
        amount = value.to_f32
        raise ArgumentError.new("Expected a nonnegative number") unless amount.finite? && amount >= 0
        theme.value.{{ field.id }} = amount
      end
    {% end %}

    # The current color of a token.
    def [](token : Token) : Color
      Color.new(LibCUI.token_color(@frame, token))
    end

    # Overrides the color of a token, until the theme mode or accent changes.
    def []=(token : Token, color : Color)
      raise ArgumentError.new("Invalid token") if token.none? || token.count?
      colors = pointerof(theme.value.@colors).as(LibCUI::Color*)
      colors[token.value] = color.to_unsafe
    end

    {% begin %}
      # Changes sizes for what the block draws, and puts the old ones back.
      #
      # Charts and some other widgets look up a few of their sizes, such as those of
      # texts, only when the frame is painted. They get the old ones.
      #
      # ```
      # ui.style.with(control_md: 28, text_body: 12) { toolbar(ui) }
      # ```
      def with(*, {% for size in SIZES %} {{ size.id }} : Number? = nil, {% end %} &)
        {% for size in SIZES %}
          old_{{ size.id }} = self.{{ size.id }}
        {% end %}
        begin
          {% for size in SIZES %}
            self.{{ size.id }} = {{ size.id }} if {{ size.id }}
          {% end %}
          yield
        ensure
          {% for size in SIZES %}
            self.{{ size.id }} = old_{{ size.id }} if {{ size.id }}
          {% end %}
        end
      end
    {% end %}

    # Changes the color of a token for what the block draws, and puts the old one
    # back. Yields the old one.
    #
    # It reaches texts, icons, buttons and backgrounds. Checkboxes, switches, radio
    # buttons, sliders, charts and `Frame#canvas` look up colors only when the frame is
    # painted, and get the old one. Set it for the whole frame to change those, or
    # look it up in the block to use it in a canvas:
    #
    # ```
    # ui.style.with(:accent, violet) do
    #   ui.text("Violet", color: :accent)
    #   color = ui.style[:accent]
    #   ui.canvas("dot", 8, 8) { |canvas, area| canvas.rect(area, color) }
    # end
    # ```
    def with(token : Token, color : Color, &)
      old = self[token]
      self[token] = color
      begin
        yield old
      ensure
        self[token] = old
      end
    end

    private def theme : LibCUI::Theme*
      LibCUI.theme_get(@frame)
    end
  end

  class Frame
    # The window's size in points.
    def viewport : Vec2
      LibCUI.viewport_size(self)
    end

    # Pixels per point.
    def dpi_scale : Float32
      LibCUI.dpi_scale(self)
    end

    # The light or dark mode. A change fades between the two.
    def theme : ThemeMode
      LibCUI.get_theme_mode(self)
    end

    def theme=(mode : ThemeMode)
      LibCUI.set_theme(self, mode)
    end

    def accent : Accent
      LibCUI.get_accent(self)
    end

    def accent=(value : Accent)
      raise ArgumentError.new("Invalid accent") if value.count?
      LibCUI.set_accent(self, value)
    end

    # Radii, sizes and colors of the theme, open to change.
    #
    # ```
    # ui.style.radius_control = 18
    # ui.style[:accent] = CUI::Color.rgb(0x7747ff)
    # ```
    def style : Style
      Style.new(self)
    end

    # Snaps animations to their end. Pass on the user's system setting.
    def reduced_motion=(value : Bool)
      LibCUI.set_reduced_motion(self, value)
    end

    # Loads a TrueType or OpenType font. Load it once, not on every frame.
    # Raises `CUI::Error` when it cannot be read.
    #
    # ```
    # ui.set_font(:body, ui.load_font("Brand.ttf")) if ui.frame_count == 1
    # ```
    def load_font(path : Path | String) : Font
      loaded_font(LibCUI.font_load_file(self, path.to_s)) { "Cannot load font #{path}" }
    end

    # Loads the bytes of a font file, which are copied.
    def load_font(data : Bytes) : Font
      font = LibCUI.font_load_memory(self, data, LibC::SizeT.new(data.size), true)
      loaded_font(font) { "Cannot load font" }
    end

    private def loaded_font(font : LibCUI::Font, &) : Font
      raise Error.new(yield) if font < 0
      Font.new(font)
    end

    # Uses *font* wherever the theme uses *role*.
    def set_font(role : Font, font : Font) : Nil
      LibCUI.font_set_role(self, role.value, font.value)
    end

    # Takes glyphs that *font* lacks from *fallback*. A font has up to four.
    def add_font_fallback(font : Font, fallback : Font) : Nil
      LibCUI.font_add_fallback(self, font.value, fallback.value)
    end

    # Loads the system's Chinese, Japanese and Korean font as a fallback, which
    # takes about 20 MB. Returns whether there is one.
    def add_system_font_fallback : Bool
      LibCUI.font_add_system_fallback(self) >= 0
    end
  end
end
