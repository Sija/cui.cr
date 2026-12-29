module CUI
  # A message shown by `Frame#toast`.
  record Toast, id : Int32

  # A part of `Frame#pattern_meter`.
  struct MeterPart
    getter name : String
    getter value : Float32
    getter color : Color | Token?
    getter density : Float32

    # *density* goes from 0 to 1. By default each part is sparser than the one
    # before it, and takes the next color of the theme's palette.
    def initialize(@name : String, value : Number, *, @color : Color | Token? = nil,
                   density : Number = 0)
      raise ArgumentError.new("Expected a nonnegative value") unless value >= 0
      raise ArgumentError.new("Expected a density between 0 and 1") unless 0 <= density <= 1
      @value = value.to_f32
      @density = density.to_f32
    end
  end

  # Whether a person is available, shown on `Frame#avatar`.
  enum Presence
    Online
    Away
    Busy
    Offline
  end
end

class CUI::Frame
  # A short message in a corner that goes away by itself, four seconds later by
  # default. Call it once, when something happens.
  #
  # *persistent* toasts stay until dismissed. *show_timer* draws the time left.
  # Keep the result to react to the *action* on later frames:
  #
  # ```
  # archived = ui.toast("Message archived", action: "Undo") if archive
  # restore if archived && ui.toast_action?(archived)
  # ```
  def toast(title : String, *, description : String? = nil, tone : Tone = :neutral,
            duration : Time::Span? = nil, persistent : Bool = false,
            action : String? = nil, show_timer : Bool = false) : Toast
    raise ArgumentError.new("Expected a positive duration") if duration && !duration.positive?
    seconds = persistent ? -1_f32 : duration.try(&.total_seconds.to_f32) || 0_f32
    opts = LibCUI::ToastOpts.new(tone: tone, duration: seconds, show_timer: show_timer)
    opts.description = cstr(description)
    opts.action = cstr(action)
    Toast.new(LibCUI.toast_ex(self, title, pointerof(opts)))
  end

  # Was the action of *toast* clicked? True once.
  def toast_action?(toast : Toast) : Bool
    LibCUI.toast_action_clicked(self, toast.id)
  end

  def dismiss_toast(toast : Toast) : Nil
    LibCUI.toast_dismiss(self, toast.id)
  end

  # An inline message. Returns whether it is still shown: CUI remembers by its
  # title that a *dismissible* alert was dismissed.
  def alert(title : String, *, description : String? = nil, tone : Tone = :neutral,
            icon : Icon | String? = nil, dismissible : Bool = false) : Bool
    opts = LibCUI::AlertOpts.new(tone: tone, dismissible: dismissible)
    opts.description = cstr(description)
    opts.icon = glyph(icon)
    LibCUI.alert_ex(self, title, pointerof(opts))
  end

  # A progress bar. *value* goes from 0 to 1, or is `nil` when the progress is
  # not known. *dither* draws the bar in dots.
  def progress(value : Number?, *, label : String? = nil, show_value : Bool = false,
               tone : Tone = :neutral, height : Number = 0,
               width : Size | Number? = nil, dither : Bool = false) : Nil
    fraction = value ? unit_fraction(value) : 0_f32
    opts = LibCUI::ProgressOpts.new(indeterminate: value.nil?, show_value: show_value,
      tone: tone, height: height.to_f32, width: extent(width), dither: dither)
    opts.label = cstr(label)
    LibCUI.progress_ex(self, fraction, pointerof(opts))
  end

  # A ring that fills with *value*, from 0 to 1. *size* is in points.
  def progress_ring(label : String, value : Number, size : Number = 96) : Nil
    LibCUI.progress_ring(self, label, unit_fraction(value), size.to_f32)
  end

  # A dial for *value*, from 0 to 1, that turns amber and red near the end.
  def gauge(label : String, value : Number, size : Number = 140) : Nil
    LibCUI.gauge(self, label, unit_fraction(value), size.to_f32)
  end

  # An amount against a limit, that turns amber and red near it.
  def meter(label : String, value : Number, limit : Number, unit : String = "") : Nil
    LibCUI.meter(self, label, value.to_f32, limit.to_f32, unit)
  end

  # A stacked usage bar whose parts differ in dot density as well as color.
  # Returns the index of the part that is hovered or chosen with the keys.
  #
  # What is left of *total* is free space, named by *free_label*. Without a
  # total the parts fill the bar. *format* is a printf format for one floating
  # point number. Up to 32 parts are drawn.
  def pattern_meter(id : String, parts : Array(MeterPart), *, total : Number = 0,
                    label : String? = nil, unit : String? = nil, format : String? = nil,
                    free_label : String? = nil, legend : Bool = true, grayscale : Bool = false,
                    height : Number = 0, width : Size | Number? = nil) : Int32?
    entries = parts.map do |part|
      LibCUI::MeterPart.new(name: cstr(part.name), value: part.value,
        color: paint(part.color), density: part.density)
    end
    opts = LibCUI::PatternMeterOpts.new(total: total.to_f32, format: number_format(format),
      no_legend: !legend, grayscale: grayscale, height: height.to_f32, width: extent(width))
    opts.label = cstr(label)
    opts.unit = cstr(unit)
    opts.free_label = cstr(free_label)
    index = LibCUI.pattern_meter_ex(self, id, entries, entries.size, pointerof(opts))
    found index
  end

  # An animated wait indicator, *size* points tall.
  def spinner(size : Number = 20, *, style : SpinnerStyle = :arc,
              color : Color | Token? = nil, track : Color | Token? = nil) : Nil
    opts = LibCUI::SpinnerOpts.new(style: style, color: paint(color), track: paint(track))
    LibCUI.spinner_ex(self, size.to_f32, pointerof(opts))
  end

  # A shimmering placeholder for content that is loading.
  def skeleton(width : Size | Number = CUI.grow, height : Number = 14) : Nil
    LibCUI.skeleton(self, extent(width), height.to_f32)
  end

  # Placeholders in the block share one shine. *dither* draws them in dots.
  def skeleton_group(*, gap : Number? = nil, width : Size | Number? = nil, dither : Bool = false, &) : Nil
    opts = LibCUI::SkeletonGroupOpts.new(gap: explicit(gap), width: extent(width), dither: dither)
    LibCUI.skeleton_group_begin_ex(self, pointerof(opts))
    begin
      yield self
    ensure
      LibCUI.skeleton_group_end(self)
    end
  end

  # A small label for a status or a count. *dot* adds a status dot.
  def badge(content : String, *, tone : Tone = :neutral, icon : Icon | String? = nil,
            dot : Bool = false, solid : Bool = false, size : ControlSize = :md) : Nil
    opts = LibCUI::BadgeOpts.new(tone: tone, dot: dot, solid: solid, size: size)
    opts.icon = glyph(icon)
    LibCUI.badge_ex(self, content, pointerof(opts))
  end

  # A person's picture, or their initials on a color picked from the name.
  def avatar(name : String, *, size : Number = 32, image : Image? = nil,
             status : Presence? = nil, square : Bool = false) : Nil
    opts = LibCUI::AvatarOpts.new(size: size.to_f32, square: square)
    opts.image = image.to_unsafe if image
    opts.status = cstr(status.try(&.to_s.downcase))
    LibCUI.avatar_ex(self, name, pointerof(opts))
  end

  # Overlapping avatars, with a count of those beyond *max*.
  def avatar_group(names : Array(String), *, max : Int32 = 4, size : Number = 32) : Nil
    LibCUI.avatar_group(self, names.map(&.to_unsafe), names.size, max, size.to_f32)
  end

  # One number with its change, in percent, and an optional sparkline.
  #
  # The arrow follows the sign of *delta* and the color says whether it is
  # good. Set *lower_is_better* for times, errors and costs.
  def metric(label : String, value : String, *, delta : Number = 0,
             delta_label : String? = nil, lower_is_better : Bool = false,
             spark : Enumerable? = nil, icon : Icon | String? = nil,
             color : Color | Token? = nil, width : Size | Number? = nil) : Nil
    opts = LibCUI::MetricOpts.new(delta: delta.to_f32, lower_is_better: lower_is_better,
      color: paint(color), width: extent(width))
    opts.delta_label = cstr(delta_label)
    opts.icon = glyph(icon)
    if spark
      points = floats(spark)
      opts.spark = points
      opts.spark_count = points.size
    end
    LibCUI.metric_ex(self, label, value, pointerof(opts))
  end

  # What to show where there is nothing yet. Returns true when the button
  # labelled *action* is clicked.
  activatable def empty_state(title : String, *, description : String? = nil,
                              icon : Icon | String? = nil, action : String? = nil) : Bool
    opts = LibCUI::EmptyOpts.new
    opts.description = cstr(description)
    opts.icon = glyph(icon)
    opts.action = cstr(action)
    LibCUI.empty_state_ex(self, title, pointerof(opts))
  end

  # One event of a vertical timeline. Draw them in order inside a column, and
  # pass *last* for the final one to end the line.
  def timeline_item(title : String, *, time : String? = nil, description : String? = nil,
                    icon : Icon | String? = nil, tone : Tone = :neutral,
                    last : Bool = false) : Nil
    opts = LibCUI::TimelineOpts.new(tone: tone, last: last)
    opts.time = cstr(time)
    opts.description = cstr(description)
    opts.icon = glyph(icon)
    LibCUI.timeline_item_ex(self, title, pointerof(opts))
  end

  private def unit_fraction(value : Number) : Float32
    raise ArgumentError.new("Expected a value between 0 and 1") unless 0 <= value <= 1
    value.to_f32
  end
end
