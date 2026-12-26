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
    def render(view : View, *, key : String | Int32 | Nil = nil)
      return view.render(self) unless key
      scope(key) { view.render(self) }
    end

    def scope(key : String | Int32, &)
      ctx = to_unsafe
      key.is_a?(String) ? LibCUI.push_id(ctx, key) : LibCUI.push_id_int(ctx, key)
      begin
        yield self
      ensure
        LibCUI.pop_id(ctx)
      end
    end

    def disabled(value : Bool = true, &)
      ctx = to_unsafe
      LibCUI.push_disabled(ctx, value)
      begin
        yield self
      ensure
        LibCUI.pop_disabled(ctx)
      end
    end

    def disabled?
      LibCUI.is_disabled(to_unsafe)
    end

    def last_rect
      LibCUI.last_rect(to_unsafe)
    end

    {% for kind in [:row, :column, :box] %}
      def {{kind.id}}(*, gap : Number = 0, pad : Number = 0,
                      width : LibCUI::Size = LibCUI::Size.new,
                      height : LibCUI::Size = LibCUI::Size.new,
                      align : LibCUI::Align = :default, justify : LibCUI::Justify = :start,
                      wrap : Bool = false, &)
        opts = LibCUI::Box.new(gap: gap.to_f32, pad: pad.to_f32, width: width,
          height: height, align: align, justify: justify, wrap: wrap)
        ctx = to_unsafe
        LibCUI.{{kind.id}}_begin(ctx, pointerof(opts))
        begin
          yield self
        ensure
          LibCUI.box_end(ctx)
        end
      end
    {% end %}

    def scroll(*, horizontal = false, height = LibCUI::Size.new, &)
      opts = LibCUI::ScrollOpts.new(horizontal: horizontal, height: height)
      ctx = to_unsafe
      LibCUI.scroll_begin(ctx, pointerof(opts))
      begin
        yield self
      ensure
        LibCUI.scroll_end(ctx)
      end
    end

    def spacer
      LibCUI.spacer(to_unsafe)
    end

    def separator
      LibCUI.separator(to_unsafe)
    end

    def text(content : String, *, size : Number = 0, align : LibCUI::TextAlign = :start)
      opts = LibCUI::TextOpts.new(size: size.to_f32, align: align)
      LibCUI.text_ex(to_unsafe, content, pointerof(opts))
    end

    def heading(content : String, level : Int32 = 1)
      LibCUI.heading(to_unsafe, content, level)
    end

    # True only on activation.
    def button(label : String, *, variant : LibCUI::ButtonVariant = :default,
               disabled : Bool = false, full_width : Bool = false)
      opts = LibCUI::ButtonOpts.new(variant: variant, disabled: disabled, full_width: full_width)
      LibCUI.button_ex(to_unsafe, label, pointerof(opts))
    end
  end
end
