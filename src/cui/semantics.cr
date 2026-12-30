module CUI
  alias Role = LibCUI::Role

  # What `SemanticsNode#state` tells about a component.
  @[Flags]
  enum SemanticsState : UInt32
    Disabled = LibCUI::STATE_DISABLED
    Focused  = LibCUI::STATE_FOCUSED
    Checked  = LibCUI::STATE_CHECKED
    # An indeterminate checkbox, which is not `Checked`.
    Mixed    = LibCUI::STATE_MIXED
    Selected = LibCUI::STATE_SELECTED
    # A loading button. It takes the focus but no click.
    Busy      = LibCUI::STATE_BUSY
    ReadOnly  = LibCUI::STATE_READ_ONLY
    Multiline = LibCUI::STATE_MULTILINE
    Password  = LibCUI::STATE_PASSWORD
    # A field with an error.
    Invalid = LibCUI::STATE_INVALID
    # Scrolled or clipped out of view.
    Offscreen = LibCUI::STATE_OFFSCREEN
  end

  # A component on screen. *name* is its label, or the tooltip of an icon button.
  # *value* is the text of a field, and always `nil` for a password. *bounds* is the
  # part in view, empty when it is offscreen.
  record SemanticsNode, id : Id, role : Role, state : SemanticsState, bounds : Rect,
    name : String?, value : String? do
    # :nodoc:
    def self.all(context : LibCUI::Ctx*) : Array(self)
      Array.new(LibCUI.semantics_count(context)) do |index|
        node = LibCUI.semantics_at(context, index).value
        new(node.id, node.role, SemanticsState.new(node.state), node.bounds,
          node.name ? String.new(node.name) : nil, node.value ? String.new(node.value) : nil)
      end
    end
  end

  class Context
    # Collects `#semantics` from the next frame on. Off by default.
    def semantics=(enabled : Bool)
      LibCUI.semantics_enable(idle, enabled)
    end

    # What is on screen after the last frame, to test a view without looking at
    # pixels. Under an open dialog or sheet only its own components are listed.
    #
    # Buttons, checkboxes and text fields are listed so far, in the order they were
    # built.
    #
    # ```
    # context.semantics = true
    # context.frame { |ui| ui.checkbox("Enabled", true) }
    # context.semantics.first.state.checked? # => true
    # ```
    def semantics : Array(SemanticsNode)
      SemanticsNode.all(idle)
    end
  end

  class Frame
    # Collects `#semantics` from the next frame on. Off by default.
    def semantics=(enabled : Bool)
      LibCUI.semantics_enable(self, enabled)
    end

    # What was on screen in the previous frame. See `Context#semantics`.
    #
    # CUI has no bridge to screen readers, so this alone does not make an app
    # accessible.
    def semantics : Array(SemanticsNode)
      SemanticsNode.all(to_unsafe)
    end
  end
end
