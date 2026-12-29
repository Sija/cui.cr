module CUI
  class Frame
    def progress(value : Number)
      raise ArgumentError.new("Expected progress between 0 and 1") unless 0 <= value <= 1
      LibCUI.progress_ex(self, value.to_f32, nil)
    end
  end
end
