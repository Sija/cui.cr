module CUI
  class Frame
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
  end
end
