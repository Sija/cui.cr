module CUI
  class Frame
    def text(content : String, *, size : Number = 0, align : LibCUI::TextAlign = :start)
      opts = LibCUI::TextOpts.new(size: size.to_f32, align: align)
      LibCUI.text_ex(self, content, pointerof(opts))
    end

    def heading(content : String, level : Int32 = 1)
      LibCUI.heading(self, content, level)
    end

    {% for style in [:label, :muted, :secondary] %}
      def {{ style.id }}(content : String)
        LibCUI.{{ style.id }}(self, content)
      end
    {% end %}
  end
end
