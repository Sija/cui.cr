class CUI::Frame
  # Fills the stack it is in behind the other children when the row they form is
  # hovered or selected. Returns whether it was clicked.
  def row_background(id : String, *, selected : Bool, radius : Number = 10) : Bool
    hovered = false
    result = canvas(id, CUI.grow, CUI.grow) do |canvas, area|
      if selected
        canvas.rect(area, :active, radius: radius)
      elsif hovered
        canvas.rect(area, :hover, radius: radius)
      end
    end
    hovered = result.hovered
    result.clicked
  end
end
