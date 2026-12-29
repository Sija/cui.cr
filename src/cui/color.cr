module CUI
  # An RGBA color. Mixing works in OKLab, like CSS `color-mix(in oklab)`.
  #
  # Prefer a theme token, such as `color: :danger`, where the color has a
  # meaning: tokens follow the light or dark theme and the accent.
  struct Color
    getter r : UInt8
    getter g : UInt8
    getter b : UInt8
    getter a : UInt8

    def initialize(@r : UInt8, @g : UInt8, @b : UInt8, @a : UInt8 = 255_u8)
    end

    # :nodoc:
    def self.new(color : LibCUI::Color)
      new(color.r, color.g, color.b, color.a)
    end

    # An opaque color from a number such as `0x7747ff`.
    def self.rgb(hex : Int) : self
      raise ArgumentError.new("Expected a color from 0x000000 to 0xffffff") unless 0 <= hex <= 0xffffff
      new((hex >> 16).to_u8!, (hex >> 8).to_u8!, hex.to_u8!)
    end

    # Parses `#rgb`, `#rrggbb` or `#rrggbbaa`. The `#` is optional.
    def self.parse(text : String) : self
      parse?(text) || raise ArgumentError.new("Invalid color: #{text.inspect}")
    end

    # Like `.parse`, but returns `nil` for invalid text.
    def self.parse?(text : String) : self?
      digits = text.lchop('#')
      return unless digits.each_char.all?(&.hex?)
      case digits.bytesize
      when 3 then rgb(digits.gsub { |char| "#{char}#{char}" }.to_i(16))
      when 6 then rgb(digits.to_i(16))
      when 8
        value = digits.to_u32(16)
        new((value >> 24).to_u8!, (value >> 16).to_u8!, (value >> 8).to_u8!, value.to_u8!)
      end
    end

    # *lightness* and *alpha* go from 0 to 1, *hue* is in degrees.
    def self.oklch(lightness : Number, chroma : Number, hue : Number, alpha : Number = 1) : self
      new(LibCUI.oklch(lightness.to_f32, chroma.to_f32, hue.to_f32, alpha.to_f32))
    end

    # Blends towards *other*: 0 keeps this color and 1 gives the other.
    def mix(other : Color, amount : Number) : Color
      Color.new(LibCUI.mix(self, other, amount.to_f32))
    end

    # Multiplies the opacity, so `fade(0.5)` makes it half as opaque.
    def fade(amount : Number) : Color
      Color.new(LibCUI.alpha(self, amount.to_f32))
    end

    # Writes `#rrggbb`, or `#rrggbbaa` unless the color is opaque.
    def to_s(io : IO) : Nil
      io << '#'
      {r, g, b}.each(&.to_s(io, 16, precision: 2))
      a.to_s(io, 16, precision: 2) unless a == 255
    end

    # :nodoc:
    def to_unsafe
      LibCUI::Color.new(r: r, g: g, b: b, a: a)
    end
  end
end
