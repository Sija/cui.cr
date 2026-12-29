class Gallery < CUI::View
  # A photo made here: fields and hazy hills under a clear sky, in color or as an
  # old print.
  module Countryside
    WIDTH  = 640
    HEIGHT = 400

    def self.image(ui : CUI::Frame, *, color : Bool) : CUI::Image
      pixels = Bytes.new(WIDTH * HEIGHT * 4, 255_u8)
      HEIGHT.times do |y|
        WIDTH.times do |x|
          channels = landscape(x.to_f32 / WIDTH, y.to_f32 / HEIGHT)
          channels = faded(*channels) unless color
          offset = (y * WIDTH + x) * 4
          channels.each_with_index { |channel, index| pixels[offset + index] = (channel.clamp(0_f32, 1_f32) * 255).to_u8 }
        end
      end
      ui.create_image(CUI::Bitmap.new(WIDTH, HEIGHT, pixels))
    end

    private def self.landscape(x : Float32, y : Float32) : {Float32, Float32, Float32}
      hills = 0.5_f32 + 0.1_f32 * Math.sin(x * 6 + 0.6_f32) + 0.03_f32 * Math.sin(x * 23)
      fields = 0.68_f32 + 0.06_f32 * Math.sin(x * 4 + 2.1_f32) + 0.02_f32 * Math.sin(x * 31)
      if y > fields
        depth = y - fields
        {0.3_f32 - depth * 0.2_f32, 0.45_f32 - depth * 0.25_f32, 0.3_f32}
      elsif y > hills
        {0.5_f32, 0.6_f32, 0.62_f32 - y * 0.08_f32}
      elsif sun?(x, y)
        {1_f32, 0.97_f32, 0.86_f32}
      else
        {0.56_f32 + y * 0.34_f32, 0.72_f32 + y * 0.2_f32, 0.88_f32 + y * 0.06_f32}
      end
    end

    # Round at the 1.6 aspect of the picture.
    private def self.sun?(x : Float32, y : Float32) : Bool
      x -= 0.72_f32
      y -= 0.24_f32
      x * x * 15.4_f32 + y * y * 6 < 0.024_f32
    end

    private def self.faded(red : Float32, green : Float32, blue : Float32) : {Float32, Float32, Float32}
      light = (red * 0.3_f32 + green * 0.59_f32 + blue * 0.11_f32) * 0.85_f32 + 0.05_f32
      {light, light, light}
    end
  end
end
