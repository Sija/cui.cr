module CUI
  # The zoom of `Frame#image_viewer`, in points per pixel, and the pixel in its
  # middle. Zero zoom fits the image.
  alias ImageView = LibCUI::ImageView

  # RGBA pixels, four bytes each, in rows from the top.
  class Bitmap
    getter width : Int32
    getter height : Int32
    getter pixels : Bytes

    def initialize(@width : Int32, @height : Int32, @pixels : Bytes)
      unless @width > 0 && @height > 0 && @width.to_i64 * @height * 4 == @pixels.size
        raise ArgumentError.new("Expected width * height * 4 bytes")
      end
    end

    # A blank, transparent bitmap.
    def self.new(width : Int32, height : Int32)
      unless width > 0 && height > 0 && width.to_i64 * height <= Int32::MAX // 4
        raise ArgumentError.new("Invalid RGBA dimensions")
      end
      new(width, height, Bytes.new(width * height * 4))
    end

    # The color of a pixel.
    def [](x : Int32, y : Int32) : Color
      raise IndexError.new unless 0 <= x < width && 0 <= y < height
      offset = (y * width + x) * 4
      Color.new(pixels[offset], pixels[offset + 1], pixels[offset + 2], pixels[offset + 3])
    end

    # Writes a PNG file.
    def save(path : Path | String) : Nil
      return if LibCUI.write_png(path.to_s, pixels, width, height, width * 4)
      raise Error.new("Cannot write #{path}")
    end
  end

  # A picture uploaded to the renderer by `Frame#load_image` or
  # `Frame#create_image`. Keep it for as long as it is drawn. It is freed with
  # its window or context, or earlier by `Frame#destroy_image`.
  class Image
    getter width : Int32
    getter height : Int32

    # :nodoc:
    def initialize(@texture : LibCUI::Texture, @width : Int32, @height : Int32)
    end

    def destroyed? : Bool
      @texture.zero?
    end

    protected def invalidate
      @texture = LibCUI::Texture.zero
    end

    # :nodoc:
    def to_unsafe
      raise Error.new("Image is destroyed") if destroyed?
      @texture
    end
  end
end

class CUI::Frame
  # Loads a PNG or JPEG file. Load an image once, not on every frame. Raises
  # `CUI::Error` when it cannot be read or decoded.
  #
  # ```
  # photo ||= ui.load_image("photo.jpg")
  # ui.image(photo, width: 240)
  # ```
  def load_image(path : Path | String) : Image
    width = height = 0
    texture = LibCUI.image_load(self, path.to_s, pointerof(width), pointerof(height))
    raise Error.new("Cannot load image #{path}") if texture.zero?
    Image.new(texture, width, height)
  end

  # Loads the bytes of a PNG or JPEG file.
  def load_image(data : Bytes) : Image
    width = height = 0
    texture = LibCUI.image_load_memory(self, data, LibC::SizeT.new(data.size),
      pointerof(width), pointerof(height))
    raise Error.new("Cannot decode image") if texture.zero?
    Image.new(texture, width, height)
  end

  # Uploads pixels as an image.
  def create_image(bitmap : Bitmap) : Image
    texture = LibCUI.image_create(self, bitmap.width, bitmap.height, bitmap.pixels)
    raise Error.new("Cannot create image") if texture.zero?
    Image.new(texture, bitmap.width, bitmap.height)
  end

  # Replaces the pixels of *image* with *bitmap*, placed at *x* and *y*.
  def update_image(image : Image, bitmap : Bitmap, *, x : Int32 = 0, y : Int32 = 0) : Nil
    unless 0 <= x <= image.width - bitmap.width && 0 <= y <= image.height - bitmap.height
      raise ArgumentError.new("The bitmap does not fit in the image")
    end
    LibCUI.image_update(self, image, x, y, bitmap.width, bitmap.height, bitmap.pixels, 0)
  end

  # Frees the image. Do not destroy an image already drawn in this frame.
  def destroy_image(image : Image) : Nil
    return if image.destroyed?
    LibCUI.image_destroy(self, image)
    image.invalidate
  end

  # Draws an image. Given only a width or a height in points, it keeps the
  # proportions; given neither, one pixel takes one point.
  def image(image : Image, *, width : Size | Number? = nil,
            height : Size | Number? = nil, radius : Number = 0,
            tint : Color | Token? = nil) : Nil
    if width.nil? && height.nil?
      width, height = image.width, image.height
    elsif height.nil? && width.is_a?(Number)
      height = width * image.height / image.width
    elsif width.nil? && height.is_a?(Number)
      width = height * image.width / image.height
    end
    opts = LibCUI::ImageOpts.new(width: extent(width), height: extent(height),
      radius: radius.to_f32, tint: paint(tint))
    LibCUI.image_ex(self, image, pointerof(opts))
  end

  # An image to zoom and drag. Returns the view to keep for the next frame, and an
  # empty view fits the image.
  #
  # ```
  # view = ui.image_viewer("photo", photo, view) # starts as CUI::ImageView.new
  # ```
  def image_viewer(id : String, image : Image, view : ImageView, *, width : Size | Number? = nil,
                   height : Size | Number? = nil, max_zoom : Number = 16, toolbar : Bool = true,
                   checkerboard : Bool = false) : ImageView
    opts = LibCUI::ImageViewerOpts.new(width: extent(width), height: extent(height),
      max_zoom: positive(max_zoom).to_f32, no_toolbar: !toolbar, checkerboard: checkerboard)
    LibCUI.image_viewer_ex(self, id, image, image.width, image.height, pointerof(view), pointerof(opts))
    view
  end

  # Picks a part of an image, in its pixels. Returns the area to keep for the next
  # frame, and an empty one starts in the middle.
  #
  # *aspect* is a fixed width divided by height, and *round* a mask for avatars.
  def cropper(id : String, image : Image, area : Rect, *, aspect : Number = 0, round : Bool = false,
              min_size : Number = 16, width : Size | Number? = nil, height : Size | Number? = nil) : Rect
    opts = LibCUI::CropperOpts.new(width: extent(width), height: extent(height),
      aspect: aspect.to_f32, round: round, min_size: positive(min_size).to_f32)
    LibCUI.cropper_ex(self, id, image, image.width, image.height, pointerof(area), pointerof(opts))
    area
  end
end
