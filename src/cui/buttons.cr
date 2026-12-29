module CUI
  class Frame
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
