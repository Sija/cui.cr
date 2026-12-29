module CUI
  class Frame
    # Returns the zero-based index to keep for the next frame.
    def tabs(id : String, items : Array(String), index : Int32 = 0, *,
             variant : LibCUI::TabsVariant = :underline, full_width : Bool = false) : Int32
      pointers = choice_labels(items, index)
      opts = LibCUI::TabsOpts.new(variant: variant, full_width: full_width)
      LibCUI.tabs_ex(self, id, pointers, items.size, pointerof(index), pointerof(opts))
      index
    end
  end
end
