module CUI
  def self.grow(weight : Number = 1)
    LibCUI::Size.new(kind: LibCUI::SizeKind::Grow, value: weight.to_f32)
  end

  def self.px(points : Number)
    LibCUI::Size.new(kind: LibCUI::SizeKind::Fixed, value: points.to_f32)
  end

  def self.percent(value : Number)
    raise ArgumentError.new("Percentage out of range") unless (0..100).includes?(value)
    LibCUI::Size.new(kind: LibCUI::SizeKind::Percent, value: value.to_f32)
  end

  class Frame
    {% for kind in [:row, :column, :box] %}
      def {{ kind.id }}(*, gap : Number = 0, pad : Number = 0,
                      width : LibCUI::Size = LibCUI::Size.new,
                      height : LibCUI::Size = LibCUI::Size.new,
                      align : LibCUI::Align = :default, justify : LibCUI::Justify = :start,
                      wrap : Bool = false, &)
        opts = LibCUI::Box.new(gap: gap.to_f32, pad: pad.to_f32, width: width,
          height: height, align: align, justify: justify, wrap: wrap)
        LibCUI.{{ kind.id }}_begin(self, pointerof(opts))
        begin
          yield self
        ensure
          LibCUI.box_end(self)
        end
      end
    {% end %}

    def scroll(*, horizontal = false, height = LibCUI::Size.new, &)
      opts = LibCUI::ScrollOpts.new(horizontal: horizontal, height: height)
      LibCUI.scroll_begin(self, pointerof(opts))
      begin
        yield self
      ensure
        LibCUI.scroll_end(self)
      end
    end

    def spacer
      LibCUI.spacer(self)
    end

    # Insert a fixed amount of space along the current layout axis.
    def gap(points : Number)
      size = points.to_f32
      raise ArgumentError.new("Invalid gap") unless size.finite? && size >= 0
      LibCUI.gap(self, size)
    end

    def separator
      LibCUI.separator(self)
    end
  end
end
