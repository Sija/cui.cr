module CUI
  alias CanvasResult = LibCUI::CanvasResult

  # Paints an area drawn by `Frame#canvas`. Valid only inside its block.
  #
  # Positions are window points, as `{x, y}` or a `CUI::Vec2`. Areas are a
  # `CUI::Rect` or `{x, y, width, height}`.
  struct Canvas
    # :nodoc:
    def initialize(@context : LibCUI::Ctx*)
    end

    # The current value of a theme color.
    def [](token : Token) : Color
      Color.new(LibCUI.token_color(@context, token))
    end

    # Is the canvas inside a `Frame#disabled` block?
    def disabled? : Bool
      LibCUI.is_disabled(@context)
    end

    # Does the canvas called *id* show the ring of keyboard focus?
    def focus_visible?(id : Id) : Bool
      LibCUI.focus_visible(@context, id)
    end

    def rect(area, color : Color | Token, *, radius : Number = 0) : Nil
      LibCUI.draw_rect(@context, rectangle(area), corners(radius), paint(color))
    end

    # An outline, inside the edges of *area*.
    def border(area, color : Color | Token, *, radius : Number = 0, width : Number = 1) : Nil
      LibCUI.draw_rect_border(@context, rectangle(area), corners(radius), LibCUI::Color.new, paint(color), width.to_f32)
    end

    # A rectangle that blends from *top* to *bottom*.
    def gradient(area, top : Color | Token, bottom : Color | Token, *, radius : Number = 0) : Nil
      LibCUI.draw_rect_gradient(@context, rectangle(area), corners(radius), paint(top), paint(bottom))
    end

    # The shadow that *area* casts. Draw it before what casts it.
    def shadow(area, color : Color | Token, *, radius : Number = 0, blur : Number = 8,
               spread : Number = 0, offset = {0, 0}) : Nil
      LibCUI.draw_shadow(@context, rectangle(area), corners(radius), blur.to_f32, spread.to_f32, point(offset), paint(color))
    end

    def line(from, to, color : Color | Token, *, width : Number = 1) : Nil
      LibCUI.draw_line(@context, point(from), point(to), width.to_f32, paint(color))
    end

    # Joined lines through *points*. *closed* also joins the last to the first.
    def polyline(points : Enumerable, color : Color | Token, *, width : Number = 1, closed : Bool = false) : Nil
      places = points.map { |place| point(place) }.to_a
      LibCUI.draw_polyline(@context, places, places.size, width.to_f32, paint(color), closed)
    end

    # A filled shape, which must be convex.
    def polygon(points : Enumerable, color : Color | Token) : Nil
      places = points.map { |place| point(place) }.to_a
      LibCUI.draw_polygon(@context, places, places.size, paint(color))
    end

    def circle(center, radius : Number, color : Color | Token) : Nil
      LibCUI.draw_circle(@context, point(center), radius.to_f32, paint(color))
    end

    # Part of a ring. Angles are in radians.
    def arc(center, radius : Number, from : Number, to : Number, color : Color | Token, *, width : Number = 1) : Nil
      LibCUI.draw_arc(@context, point(center), radius.to_f32, from.to_f32, to.to_f32, width.to_f32, paint(color))
    end

    # One line of text, with its top left corner at *at*.
    def text(content : String, at, color : Color | Token = :foreground, *, size : Number = 14, font : Font = :body) : Nil
      LibCUI.draw_text(@context, font.value, size.to_f32, point(at), paint(color), content, content.bytesize)
    end

    # An icon in the middle of *area*.
    def icon(icon : Icon | String, area, color : Color | Token = :foreground, *, size : Number = 16) : Nil
      LibCUI.draw_icon(@context, icon.is_a?(Icon) ? icon.glyph : icon, rectangle(area), size.to_f32, paint(color))
    end

    # An image stretched over *area*. *source* is the part of it to show, as
    # fractions from 0 to 1.
    def image(image : Image, area, *, source = {0, 0, 1, 1}, radius : Number = 0, tint : Color = Color.rgb(0xffffff)) : Nil
      LibCUI.draw_image(@context, image, rectangle(area), rectangle(source), corners(radius), tint)
    end

    # Cuts off what the block draws outside *area*.
    def clip(area, &) : Nil
      LibCUI.push_clip(@context, rectangle(area))
      begin
        yield
      ensure
        LibCUI.pop_clip(@context)
      end
    end

    # Lets *area* take the wheel, for `Frame#take_scroll`. *id* must not be the
    # id of the canvas.
    def scroll_region(id : Id, area) : Nil
      LibCUI.wheel_region(@context, id, rectangle(area))
    end

    # Lets *area* take pinches on a trackpad, for `Frame#take_pinch`.
    def pinch_region(id : Id, area) : Nil
      LibCUI.pinch_region(@context, id, rectangle(area))
    end

    private def rectangle(area) : Rect
      return area if area.is_a?(Rect)
      Rect.new(x: area[0].to_f32, y: area[1].to_f32, w: area[2].to_f32, h: area[3].to_f32)
    end

    private def corners(radius : Number) : LibCUI::Corners
      points = radius.to_f32
      LibCUI::Corners.new(tl: points, tr: points, br: points, bl: points)
    end

    private def point(at) : Vec2
      return at if at.is_a?(Vec2)
      Vec2.new(x: at[0].to_f32, y: at[1].to_f32)
    end

    private def paint(color : Color | Token) : LibCUI::Color
      color.is_a?(Token) ? LibCUI.token_color(@context, color) : color.to_unsafe
    end
  end
end

class CUI::Frame
  # Reserves an area and paints it with the block, which runs when the frame
  # ends and so sees later changes of the variables it uses.
  #
  # The result tells how the pointer interacts with the area: `rect`, `hovered`,
  # `pressed`, `clicked` and `mouse`, relative to its corner. A *focusable*
  # canvas is also clicked with the keyboard.
  #
  # ```
  # ui.canvas("dot", 20, 20) do |canvas, area|
  #   canvas.circle({area.x + 10, area.y + 10}, 8, :accent)
  # end
  # ```
  def canvas(id : String, width : Size | Number, height : Size | Number, *,
             focusable : Bool = false, &paint : Canvas, Rect ->) : CanvasResult
    painter = Box.box(paint)
    # CUI holds the painter in memory that the garbage collector does not scan.
    FrameState[to_unsafe].keep(painter)
    opts = LibCUI::CanvasOpts.new(focusable: focusable)
    LibCUI.canvas_ex(self, id, extent(width), extent(height),
      ->(context : LibCUI::Ctx*, area : Rect, data : Void*) {
        begin
          Box(Proc(Canvas, Rect, Nil)).unbox(data.as(Void**).value).call(Canvas.new(context), area)
        rescue error
          FrameState[context].fail(error)
        end
      }, pointerof(painter), LibC::SizeT.new(sizeof(Void*)), pointerof(opts))
  end

  # Moves a value towards *target* over several frames, and returns where it is
  # now. It starts at the target. *bounce* above 0 overshoots.
  #
  # ```
  # width = ui.animate("sidebar", open ? 240 : 0)
  # ```
  def animate(id : String, target : Number, *, duration : Time::Span? = nil, bounce : Number = 0) : Float32
    key = self.id(id)
    return LibCUI.animate(self, key, target.to_f32) if duration.nil? && bounce.zero?
    seconds = (duration || 0.35.seconds).total_seconds
    raise ArgumentError.new("Expected a positive duration") unless seconds > 0
    LibCUI.animate_spring(self, key, target.to_f32, seconds.to_f32, bounce.to_f32)
  end

  # The wheel turned over a `Canvas#scroll_region`, in lines, or `nil`. Taking it
  # clears it, so call this once per frame.
  def take_scroll(id : Id) : Vec2?
    delta = Vec2.new
    delta if LibCUI.wheel_take(self, id, pointerof(delta))
  end

  # The factor of a pinch over a `Canvas#pinch_region`, or `nil`.
  def take_pinch(id : Id) : Float32?
    scale = 1_f32
    scale if LibCUI.pinch_take(self, id, pointerof(scale))
  end
end
