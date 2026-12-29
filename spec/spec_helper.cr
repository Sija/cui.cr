require "spec"
require "../src/cui"

# Repeats a view across the frames of an offscreen context, as a window would.
class Stage
  getter ctx : CUI::Context

  def initialize(@ctx, &@view : CUI::Frame ->)
    draw 2
  end

  def self.open(width = 800, height = 600, &view : CUI::Frame ->)
    new(CUI::Context.new(width, height), &view)
  end

  # Enough frames for animations to settle by default.
  def draw(frames = 60)
    frames.times { ctx.frame { |ui| @view.call(ui) } }
  end

  def click(rect : CUI::Rect, button : CUI::MouseButton = :left)
    click(rect.x + rect.w / 2, rect.y + rect.h / 2, button)
  end

  def click(x : Number, y : Number, button : CUI::MouseButton = :left)
    ctx.mouse_move(x, y)
    draw 1
    ctx.mouse_button(true, button)
    draw 1
    ctx.mouse_button(false, button)
    draw 1
  end

  def drag(from : {Number, Number}, to : {Number, Number})
    ctx.mouse_move(*from)
    draw 1
    ctx.mouse_button(true)
    draw 1
    8.times do |step|
      part = (step + 1) / 8
      ctx.mouse_move(from[0] + (to[0] - from[0]) * part, from[1] + (to[1] - from[1]) * part)
      draw 1
    end
    ctx.mouse_button(false)
    draw 1
  end

  def press(key : CUI::Key, modifiers = 0)
    ctx.key(key, true, modifiers)
    draw 1
    ctx.key(key, false)
    # Modifiers stay held until another key event says otherwise.
    ctx.key(:none, false)
    draw 1
  end

  def type(text : String)
    ctx.text_input(text)
    draw 1
  end
end

enum Fruit
  Apple
  Pear
  DragonFruit
end
