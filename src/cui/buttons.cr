class CUI::Frame
  # Starts an action. Returns true only on activation.
  #
  # *loading* shows a spinner and ignores clicks. *shortcut* is a hint shown in
  # the tooltip: name it with `CUI.shortcut_label`, and bind the key itself with
  # `#shortcut?`.
  #
  # ```
  # ui.button("Save", variant: :primary, icon: :check) { save }
  # ```
  activatable def button(label : String, *, variant : ButtonVariant = :default,
                         size : ControlSize = :md, icon : Icon | String? = nil,
                         icon_right : Icon | String? = nil, disabled : Bool = false,
                         loading : Bool = false, selected : Bool = false, full_width : Bool = false,
                         width : Size | Number? = nil, color : Color | Token? = nil,
                         tooltip : String? = nil, shortcut : String? = nil) : Bool
    opts = LibCUI::ButtonOpts.new(variant: variant, size: size, disabled: disabled,
      loading: loading, selected: selected, full_width: full_width,
      width: extent(width), color: paint(color))
    opts.icon = glyph(icon)
    opts.icon_right = glyph(icon_right)
    opts.tooltip = cstr(tooltip)
    opts.shortcut = cstr(shortcut)
    LibCUI.button_ex(self, label, pointerof(opts))
  end

  # A round button with only an icon. The tooltip is its name, and together
  # with the icon its identity: repeat it inside a `#scope` per row.
  activatable def icon_button(icon : Icon | String, tooltip : String, *,
                              variant : ButtonVariant = :default, size : ControlSize = :md,
                              disabled : Bool = false, loading : Bool = false,
                              selected : Bool = false, color : Color | Token? = nil,
                              shortcut : String? = nil) : Bool
    opts = LibCUI::ButtonOpts.new(variant: variant, size: size, disabled: disabled,
      loading: loading, selected: selected, color: paint(color), tooltip: tooltip)
    opts.shortcut = cstr(shortcut)
    LibCUI.icon_button_ex(self, glyph(icon), pointerof(opts))
  end

  # Joins the buttons in the block into one outlined group.
  def button_group(&)
    LibCUI.button_group_begin(self)
    begin
      yield self
    ensure
      LibCUI.button_group_end(self)
    end
  end

  # Copies *text* to the clipboard and confirms with a check mark.
  activatable def copy_button(id : String, text : String) : Bool
    LibCUI.copy_button(self, id, text)
  end

  # Fires once after being held for *duration*. Use it where a slip would cost
  # something.
  activatable def hold_button(label : String, *, duration : Time::Span = 1.2.seconds,
                              variant : ButtonVariant = :danger,
                              icon : Icon | String? = nil) : Bool
    raise ArgumentError.new("Expected a positive duration") unless duration.positive?
    opts = LibCUI::HoldOpts.new(duration: duration.total_seconds.to_f32, variant: variant)
    opts.icon = glyph(icon)
    LibCUI.hold_button_ex(self, label, pointerof(opts))
  end
end
