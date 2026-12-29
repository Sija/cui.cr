module CUI
  class Frame
    def viewport
      LibCUI.viewport_size(self)
    end

    def theme
      LibCUI.get_theme_mode(self)
    end

    def theme=(mode : LibCUI::ThemeMode)
      LibCUI.set_theme(self, mode)
    end

    def accent
      LibCUI.get_accent(self)
    end

    def accent=(value : LibCUI::Accent)
      raise ArgumentError.new("Invalid accent") if value.count?
      LibCUI.set_accent(self, value)
    end
  end
end
