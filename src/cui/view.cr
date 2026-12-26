module CUI
  # Keep a view instance across frames to preserve application state.
  abstract class View
    abstract def render(ui : Frame)
  end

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
    # Pass a stable key when repeating a view containing identical labels.
    def render(view : View, *, key : String | Int32? = nil)
      return view.render(self) unless key
      scope(key) { view.render(self) }
    end

    def scope(key : String | Int32, &)
      key.is_a?(String) ? LibCUI.push_id(self, key) : LibCUI.push_id_int(self, key)
      begin
        yield self
      ensure
        LibCUI.pop_id(self)
      end
    end

    def disabled(value : Bool = true, &)
      LibCUI.push_disabled(self, value)
      begin
        yield self
      ensure
        LibCUI.pop_disabled(self)
      end
    end

    def disabled?
      LibCUI.is_disabled(self)
    end

    def last_rect
      LibCUI.last_rect(self)
    end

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

    # Always draws its contents. A hoverable card returns true on activation.
    def card(*, id : String? = nil, hoverable : Bool = false, selected : Bool = false,
             gap : Number = 0, pad : Number = 0, &)
      opts = LibCUI::CardOpts.new(hoverable: hoverable, selected: selected,
        gap: gap.to_f32, pad: pad.to_f32)
      opts.id = id if id
      clicked = LibCUI.card_begin(self, pointerof(opts))
      begin
        yield self
      ensure
        LibCUI.card_end(self)
      end
      clicked
    end

    # Assign the result back to the branch's open state for the next frame.
    def tree(label : String, open : Bool, *, selected : Bool = false, &)
      opts = LibCUI::TreeOpts.new(selected: selected)
      if LibCUI.tree_begin(self, label, pointerof(open), pointerof(opts))
        begin
          yield self
        ensure
          LibCUI.tree_end(self)
        end
      end
      open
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

    # True only on activation.
    def button(label : String, *, variant : LibCUI::ButtonVariant = :default,
               disabled : Bool = false, full_width : Bool = false)
      opts = LibCUI::ButtonOpts.new(variant: variant, disabled: disabled, full_width: full_width)
      LibCUI.button_ex(self, label, pointerof(opts))
    end

    # Run the action immediately on activation, preserving the Boolean result.
    def button(label : String, *, variant : LibCUI::ButtonVariant = :default,
               disabled : Bool = false, full_width : Bool = false, &) : Bool
      clicked = button(label, variant: variant, disabled: disabled, full_width: full_width)
      yield if clicked
      clicked
    end
  end
end
