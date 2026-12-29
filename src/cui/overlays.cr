class CUI::Frame
  # Attach a tooltip immediately after drawing the target widget.
  def tooltip(message : String)
    LibCUI.tooltip(self, message)
  end
end
