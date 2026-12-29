class Gallery < CUI::View
  # A picture made here: a sky, a low sun and soft hills.
  module Landscape
    WIDTH  = 288
    HEIGHT = 360

    record Hill, x : Float32, y : Float32, width : Float32, height : Float32, color : {Float32, Float32, Float32} do
      def covers?(x : Float32, y : Float32) : Bool
        across = (x - self.x) / width
        down = (y - self.y) / height
        across * across + down * down < 1
      end
    end

    HILLS = [
      Hill.new(0.18_f32, 1.04_f32, 0.54_f32, 0.26_f32, {238_f32, 143_f32, 120_f32}),
      Hill.new(0.92_f32, 1.08_f32, 0.53_f32, 0.26_f32, {184_f32, 96_f32, 106_f32}),
      Hill.new(0.5_f32, 1.18_f32, 0.64_f32, 0.28_f32, {122_f32, 63_f32, 82_f32}),
    ]

    @@image : CUI::Image?

    # The picture, uploaded once.
    def self.image(ui : CUI::Frame) : CUI::Image
      @@image ||= ui.create_image(bitmap)
    end

    private def self.bitmap : CUI::Bitmap
      pixels = Bytes.new(WIDTH * HEIGHT * 4, 255_u8)
      HEIGHT.times do |y|
        WIDTH.times do |x|
          # Four samples a pixel, for smooth edges.
          samples = StaticArray(typeof(sample(0, 0)), 4).new do |index|
            sample(x + 0.25_f32 + 0.5_f32 * (index & 1), y + 0.25_f32 + 0.5_f32 * (index >> 1))
          end
          offset = (y * WIDTH + x) * 4
          3.times { |channel| pixels[offset + channel] = samples.sum(0_f32) { |color| color[channel] * 0.25_f32 }.to_u8 }
        end
      end
      CUI::Bitmap.new(WIDTH, HEIGHT, pixels)
    end

    private def self.sample(x : Number, y : Number) : {Float32, Float32, Float32}
      down = y.to_f32 / HEIGHT
      hill = HILLS.reverse_each.find(&.covers?(x.to_f32 / WIDTH, down))
      return hill.color if hill
      sun = sunlight(x.to_f32, y.to_f32)
      red, green, blue = sky(down)
      {red + (255 - red) * sun, green + (247 - green) * sun, blue + (236 - blue) * sun}
    end

    private def self.sky(down : Float32) : {Float32, Float32, Float32}
      if down < 0.48_f32
        share = down / 0.48_f32
        {118 + 67 * share, 169 + 43 * share, 236 + 10 * share}
      else
        share = (down - 0.48_f32) / 0.52_f32
        {185 + 57 * share, 212 + 5 * share, 246 - 43 * share}
      end
    end

    # How white the sun makes the sky: a disc with a glow around it.
    private def self.sunlight(x : Float32, y : Float32) : Float32
      x -= WIDTH * 0.66_f32
      y -= HEIGHT * 0.32_f32
      distance = Math.sqrt(x * x + y * y) / WIDTH
      if distance < 0.08_f32
        1_f32
      elsif distance < 0.24_f32
        Math.min(0.55_f32 * (1 - (distance - 0.09_f32) / 0.15_f32), 1_f32)
      else
        0_f32
      end
    end
  end
end
