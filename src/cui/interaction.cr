class CUI::Frame
  # Was the most recent widget under the pointer?
  def last_hovered? : Bool
    LibCUI.last_hovered(self)
  end

  def key_pressed?(key : LibCUI::Key) : Bool
    LibCUI.key_pressed(self, key)
  end

  def key_down?(key : LibCUI::Key) : Bool
    LibCUI.key_down(self, key)
  end

  # Matches the exact set of modifiers. Super is Command on macOS.
  def shortcut?(key : LibCUI::Key, *, ctrl : Bool = false, shift : Bool = false,
                alt : Bool = false, super_key : Bool = false) : Bool
    mods = 0
    mods |= LibCUI::Mod::Ctrl.value if ctrl
    mods |= LibCUI::Mod::Shift.value if shift
    mods |= LibCUI::Mod::Alt.value if alt
    mods |= LibCUI::Mod::Super.value if super_key
    LibCUI.shortcut(self, mods, key)
  end
end
