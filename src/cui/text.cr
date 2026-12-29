class CUI::Frame
  # Body text, wrapped to the available width.
  #
  # Without *wrap*, the text stays on one line that ends in an ellipsis when it
  # does not fit. *tabular* aligns digits, for numbers that change in place.
  def text(content : String, *, size : Number = 0, font : Font = :body,
           color : Color | Token? = nil, align : TextAlign = :start,
           wrap : Bool = true, tabular : Bool = false, selectable : Bool = false,
           width : Size | Number? = nil, line_height : Number = 0,
           direction : Direction = :inherit) : Nil
    opts = LibCUI::TextOpts.new(size: size.to_f32, font: font.value, color: paint(color),
      align: align, nowrap: !wrap, tabular: tabular, selectable: selectable,
      width: extent(width), line_height: line_height.to_f32, direction: direction)
    LibCUI.text_ex(self, content, pointerof(opts))
  end

  # The size of one line of text, without showing it.
  def measure_text(content : String, *, size : Number = 14, font : Font = :body) : TextMetrics
    LibCUI.measure_text(self, font.value, size.to_f32, content, content.bytesize)
  end

  # A heading, from level 1, the largest, to 4.
  def heading(content : String, level : Int32 = 1) : Nil
    LibCUI.heading(self, content, level)
  end

  {% for style, about in {
                           label:     "Medium weight text, such as the name of a field.",
                           secondary: "Supporting text in the secondary color.",
                           muted:     "Small, muted text, such as a hint.",
                           code:      "Inline code in the mono font.",
                         } %}
    # {{ about.id }}
    def {{ style.id }}(content : String) : Nil
      LibCUI.{{ style.id }}(self, content)
    end
  {% end %}

  # A keycap for each key in a space-separated list, such as `"Ctrl Shift P"`.
  # `CUI.shortcut_label` names the keys as the platform does.
  def kbd(keys : String) : Nil
    LibCUI.kbd(self, keys)
  end

  # An icon on its own. *icon* is a member of `CUI::Icon`, or a glyph of the
  # icon font as a string.
  def icon(icon : Icon | String, *, size : Number = 16, color : Color | Token? = nil) : Nil
    LibCUI.icon(self, glyph(icon), size.to_f32, paint(color))
  end

  # Underlined text that returns true when followed.
  activatable def link(label : String) : Bool
    LibCUI.link(self, label)
  end
end
