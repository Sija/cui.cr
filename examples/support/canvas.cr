require "./native"

# Draws the custom parts of the examples.
#
# ```
# ui.canvas("dot", 20, 20) do |canvas, area|
#   canvas.circle({area.x + 10, area.y + 10}, 8, :accent)
# end
# ```
class CUI::Frame
  # Reserves an area and paints it with the block, which runs when the frame
  # ends. The result tells how the pointer interacts with the area.
  def canvas(id : String, width : Size | Number, height : Size | Number,
             &paint : Canvas, Rect ->) : LibCUI::CanvasResult
    painter = Box.box(paint)
    LibCUI.canvas(self, id, Native.size(width), Native.size(height),
      ->(context : LibCUI::Ctx*, area : Rect, data : Void*) {
        Box(Canvas, Rect ->).unbox(data.as(Void**).value).call(Canvas.new(context), area)
      }, Canvas.retain(painter, frame_count), LibC::SizeT.new(sizeof(Void*)))
  end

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

# Rectangles are given as a `CUI::Rect` or as `{x, y, width, height}`.
struct CUI::Canvas
  # CUI copies the pointer to memory that the garbage collector does not scan,
  # so the painters of a frame are kept here until the next one.
  @@painters = [] of Void*
  @@frame = 0_u64

  # :nodoc:
  def self.retain(painter : Void*, frame : UInt64) : Void*
    @@painters.clear if frame != @@frame
    @@frame = frame
    @@painters << painter
    pointerof(@@last).tap(&.value = painter).as(Void*)
  end

  @@last = Pointer(Void).null

  def initialize(@context : LibCUI::Ctx*)
  end

  # The current value of a theme color.
  def [](token : Token) : Color
    Color.new(LibCUI.token_color(@context, token))
  end

  def rect(area, color : Color | Token, *, radius : Number = 0) : Nil
    LibCUI.draw_rect(@context, rectangle(area), corners(radius), paint(color))
  end

  def border(area, color : Color | Token, *, radius : Number = 0, width : Number = 1) : Nil
    LibCUI.draw_rect_border(@context, rectangle(area), corners(radius), LibCUI::Color.new, paint(color), width.to_f32)
  end

  def gradient(area, top : Color, bottom : Color, *, radius : Number = 0) : Nil
    LibCUI.draw_rect_gradient(@context, rectangle(area), corners(radius), top, bottom)
  end

  def shadow(area, color : Color, *, radius : Number, blur : Number, spread : Number, offset : Tuple) : Nil
    LibCUI.draw_shadow(@context, rectangle(area), corners(radius), blur.to_f32, spread.to_f32, point(offset), color)
  end

  def line(from : Tuple, to : Tuple, color : Color | Token, *, width : Number = 1) : Nil
    LibCUI.draw_line(@context, point(from), point(to), width.to_f32, paint(color))
  end

  def polygon(points : Enumerable, color : Color | Token) : Nil
    corners = points.map { |corner| point(corner) }.to_a
    LibCUI.draw_polygon(@context, corners, corners.size, paint(color))
  end

  def circle(center : Tuple, radius : Number, color : Color | Token) : Nil
    LibCUI.draw_circle(@context, point(center), radius.to_f32, paint(color))
  end

  # Angles are in radians.
  def arc(center : Tuple, radius : Number, from : Number, to : Number, color : Color | Token, *, width : Number = 1) : Nil
    LibCUI.draw_arc(@context, point(center), radius.to_f32, from.to_f32, to.to_f32, width.to_f32, paint(color))
  end

  def text(content : String, at : Tuple, color : Color | Token, *, size : Number, font : Font = :body) : Nil
    LibCUI.draw_text(@context, font.value, size.to_f32, point(at), paint(color), content, -1)
  end

  def icon(icon : Icon, area, color : Color | Token, *, size : Number) : Nil
    LibCUI.draw_icon(@context, icon.glyph, rectangle(area), size.to_f32, paint(color))
  end

  # Cuts off what the block draws outside *area*.
  def clip(area, &) : Nil
    LibCUI.push_clip(@context, rectangle(area))
    yield
    LibCUI.pop_clip(@context)
  end

  private def rectangle(area) : Rect
    return area if area.is_a?(Rect)
    Rect.new(x: area[0].to_f32, y: area[1].to_f32, w: area[2].to_f32, h: area[3].to_f32)
  end

  private def corners(radius : Number) : LibCUI::Corners
    points = radius.to_f32
    LibCUI::Corners.new(tl: points, tr: points, br: points, bl: points)
  end

  private def point(at : Tuple) : Vec2
    Vec2.new(x: at[0].to_f32, y: at[1].to_f32)
  end

  private def paint(color : Color | Token) : LibCUI::Color
    color.is_a?(Token) ? self[color].to_unsafe : color.to_unsafe
  end
end
