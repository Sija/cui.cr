module CUI
  # Public names for the option types. Arguments of these types also accept a
  # symbol: `variant: :primary` is `CUI::ButtonVariant::Primary`.

  alias Accent = LibCUI::Accent
  alias Align = LibCUI::Align
  alias ButtonVariant = LibCUI::ButtonVariant
  alias ControlSize = LibCUI::ControlSize
  alias Cursor = LibCUI::Cursor
  alias Direction = LibCUI::Direction
  alias Elevation = LibCUI::Elevation
  alias Id = LibCUI::Id
  alias Justify = LibCUI::Justify
  alias Key = LibCUI::Key
  alias MouseButton = LibCUI::MouseButton
  alias Placement = LibCUI::Placement
  alias Rect = LibCUI::Rect
  alias Renderer = LibCUI::RendererKind
  alias ScrollPhase = LibCUI::ScrollPhase
  alias Side = LibCUI::Side
  # What size options take, besides a plain number of points: `CUI.grow`, `CUI.px`,
  # `CUI.percent`, or `:grow`.
  alias Size = LibCUI::Size | SizeName
  alias SpinnerStyle = LibCUI::SpinnerStyle
  alias TabsVariant = LibCUI::TabsVariant
  alias TextMetrics = LibCUI::TextMetrics
  alias TextAlign = LibCUI::TextAlign
  alias ThemeMode = LibCUI::ThemeMode
  alias Token = LibCUI::Token
  alias Tone = LibCUI::Tone
  alias Vec2 = LibCUI::Vec2
  alias Backdrop = LibCUI::WindowBackdrop

  # A font role, or a font returned by `Frame#load_font`.
  enum Font
    Body    = LibCUI::FONT_BODY
    Medium  = LibCUI::FONT_MEDIUM
    Display = LibCUI::FONT_DISPLAY
    Mono    = LibCUI::FONT_MONO
    Icons   = LibCUI::FONT_ICONS
  end

  # A size with a name, for options such as `width: :grow`.
  enum SizeName
    # The same as `CUI.grow`.
    Grow
  end

  # Take a share of the remaining space, in proportion to *weight*.
  def self.grow(weight : Number = 1) : LibCUI::Size
    LibCUI::Size.new(kind: LibCUI::SizeKind::Grow, value: weight.to_f32)
  end

  # An exact size in points. Size options also take a plain number.
  def self.px(points : Number) : LibCUI::Size
    LibCUI::Size.new(kind: LibCUI::SizeKind::Fixed, value: points.to_f32)
  end

  # A percentage, from 0 to 100, of the parent's inner size.
  def self.percent(value : Number) : LibCUI::Size
    raise ArgumentError.new("Percentage out of range") unless (0..100).includes?(value)
    LibCUI::Size.new(kind: LibCUI::SizeKind::Percent, value: value.to_f32)
  end

  # :nodoc:
  def self.native_size(size : Size | Number) : LibCUI::Size
    case size
    in LibCUI::Size then size
    in SizeName     then grow
    in Number       then px(size)
    end
  end

  # Open state shared between the code that opens something and the widget that
  # shows it. Keep the instance across frames.
  #
  # Unlike a Boolean passed by value, it can be changed inside the widget's own
  # block, such as by a dialog's Cancel button.
  #
  # ```
  # settings = CUI::Disclosure.new
  # ui.button("Settings") { settings.open }
  # ui.dialog("Settings", settings) do
  #   ui.button("Done") { settings.close }
  # end
  # ```
  class Disclosure
    def initialize(@open : Bool = false)
    end

    def open? : Bool
      @open
    end

    def open : Nil
      @open = true
    end

    def close : Nil
      @open = false
    end

    def toggle : Nil
      @open = !@open
    end

    # :nodoc:
    def to_unsafe
      pointerof(@open)
    end
  end
end
