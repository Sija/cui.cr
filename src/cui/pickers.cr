module CUI
  # A key with its modifiers, recorded by `Frame#shortcut_recorder`. Its text
  # suits the *shortcut* of a button or a menu item.
  struct Shortcut
    getter key : Key
    # The held modifiers, as from `CUI.modifiers`.
    getter modifiers : Modifiers

    def initialize(@key : Key, @modifiers : Modifiers)
    end

    # Takes the modifiers of `Frame#shortcut?`.
    def self.new(key : Key, *, primary : Bool = false, ctrl : Bool = false,
                 shift : Bool = false, alt : Bool = false, super_key : Bool = false) : self
      new(key, CUI.modifiers(primary: primary, ctrl: ctrl, shift: shift, alt: alt, super_key: super_key))
    end

    def to_s(io : IO) : Nil
      io << CUI.shortcut_label(key,
        ctrl: modifiers.ctrl?, shift: modifiers.shift?, alt: modifiers.alt?, super_key: modifiers.super?)
    end
  end

  # What happened to a `Frame#dropzone`: the accepted *files* that were dropped,
  # and whether it was clicked, to `browse` for them.
  record DropzoneResult, files : Array(Path), browse : Bool

  # The image to keep after `Frame#avatar_upload`, and whether it was clicked.
  record AvatarUpload, image : Image?, browse : Bool
end

class CUI::Frame
  # Picks any number of items from a list with checkboxes. Takes and returns the
  # indexes of the chosen ones, in order.
  #
  # The field shows up to *max_chips* of them.
  def multi_select(id : String, items : Array(String), chosen : Array(Int32), *,
                   label : String? = nil, placeholder : String? = nil, icons : Enumerable? = nil,
                   searchable : Bool = false, max_chips : Int32 = 3,
                   width : Size | Number? = nil) : Array(Int32)
    flags = Array.new(items.size, false)
    chosen.each do |index|
      check_choice(items, index)
      flags[index] = true
    end
    opts = LibCUI::MultiSelectOpts.new(searchable: searchable, max_chips: positive(max_chips),
      width: extent(width), icons: cstrs(icons, items.size))
    opts.label = cstr(label)
    opts.placeholder = cstr(placeholder)
    changed = LibCUI.multi_select_ex(self, id, kept_labels(items), items.size, flags, pointerof(opts))
    changed ? flags.each_index.select { |index| flags[index] }.to_a : chosen
  end

  # Chooses any of *items*, labelled by the block, and returns the chosen ones.
  # Takes the options of the index form.
  #
  # ```
  # people = ui.multi_select("team", everyone, people, label: "Team", &.name)
  # ```
  def multi_select(id : String, items : Indexable(T), chosen : Array(T), *,
                   label : String? = nil, placeholder : String? = nil, icons : Enumerable? = nil,
                   searchable : Bool = false, max_chips : Int32 = 3,
                   width : Size | Number? = nil, & : T -> String) : Array(T) forall T
    labels = Array(String).new(items.size) { |index| yield items[index] }
    before = chosen.map { |item| items.index(item) || raise ArgumentError.new("A value is not among the items") }
    after = multi_select(id, labels, before, label: label, placeholder: placeholder, icons: icons,
      searchable: searchable, max_chips: max_chips, width: width)
    after.same?(before) ? chosen : after.map { |index| items[index] }
  end

  # A field that picks the first and the last day of a range, both included.
  # `nil` shows *placeholder*. Returns the range to keep for the next frame.
  def date_range_picker(id : String, range : Range(Time, Time)?, *, label : String? = nil,
                        placeholder : String? = nil, presets : Bool = true,
                        width : Size | Number? = nil) : Range(Time, Time)?
    opts = LibCUI::DateRangeOpts.new(width: extent(width), no_presets: !presets)
    opts.label = cstr(label)
    opts.placeholder = cstr(placeholder)
    pick_dates(range) { |value| LibCUI.date_range_picker_ex(self, id, value, pointerof(opts)) }
  end

  # An inline calendar of one or two months that picks a range of days. Click the
  # first and the last.
  def range_calendar(id : String, range : Range(Time, Time)?, *, months : Int32 = 1) : Range(Time, Time)?
    raise ArgumentError.new("Expected one or two months") unless 1 <= months <= 2
    pick_dates(range) { |value| LibCUI.range_calendar(self, id, value, months) }
  end

  private def pick_dates(range : Range(Time, Time)?, &) : Range(Time, Time)?
    value = LibCUI::DateRange.new
    if range
      raise ArgumentError.new("Use an inclusive range") if range.excludes_end?
      value.start = native_date(range.begin)
      value.end_ = native_date(range.end)
    end
    return range unless yield pointerof(value)
    return if value.start.year.zero?
    zone = range.try(&.begin.location) || Time::Location.local
    first = Time.local(value.start.year, value.start.month, value.start.day, location: zone)
    # Only the first day is chosen until the second click.
    return first..first if value.end_.year.zero?
    first..Time.local(value.end_.year, value.end_.month, value.end_.day, location: zone)
  end

  private def native_date(time : Time)
    LibCUI::Date.new(year: time.year, month: time.month, day: time.day)
  end

  # A field that picks a time of day, given as the time since midnight. Returns
  # the one to keep for the next frame.
  def time_picker(id : String, time : Time::Span, *, label : String? = nil,
                  twelve_hour : Bool = false, minute_step : Int32 = 5,
                  width : Size | Number? = nil) : Time::Span
    raise ArgumentError.new("Expected a step from 1 to 60") unless 1 <= minute_step <= 60
    opts = LibCUI::TimeOpts.new(twelve_hour: twelve_hour, minute_step: minute_step, width: extent(width))
    opts.label = cstr(label)
    pick_time(time) { |hour, minute| LibCUI.time_picker_ex(self, id, hour, minute, pointerof(opts)) }
  end

  # A clock face with a hand to drag. See `#time_picker`.
  def time_dial(id : String, time : Time::Span, *, size : Number = 0) : Time::Span
    pick_time(time) { |hour, minute| LibCUI.time_dial(self, id, hour, minute, size.to_f32) }
  end

  private def pick_time(time : Time::Span, &) : Time::Span
    raise ArgumentError.new("Expected a time of day") unless Time::Span.zero <= time < 1.day
    hour, minute = time.hours, time.minutes
    changed = yield pointerof(hour), pointerof(minute)
    changed ? Time::Span.new(hours: hour, minutes: minute) : time
  end

  # A drum of options to drag or scroll. Returns the index to keep for the next
  # frame. *join_left* and *join_right* connect it to the wheel beside it.
  choosable def wheel_picker(id : String, items : Array(String), index : Int32 = 0, *,
                             rows : Int32 = 5, loop : Bool = false, join_left : Bool = false,
                             join_right : Bool = false, width : Size | Number? = nil) : Int32
    check_choice(items, index)
    opts = LibCUI::WheelOpts.new(rows: positive(rows), loop: loop, join_left: join_left,
      join_right: join_right, width: extent(width))
    LibCUI.wheel_picker_ex(self, id, kept_labels(items), items.size, pointerof(index), pointerof(opts))
    index
  end

  # A tape measure that slides under a marker. *bounds* is inclusive, with up to
  # 16 million steps. *major_every* counts the ticks between two labels.
  def ruler_slider(label : String, value : Number, bounds : Range, *, step : Number = 1,
                   major_every : Int32 = 10, spacing : Number = 9, format : String? = nil,
                   unit : String? = nil, width : Size | Number? = nil) : Float32
    raise ArgumentError.new("Expected a positive step") unless step > 0
    # CUI counts ticks with a `Float32`, which stops at 2 ** 24 and never ends.
    first, last = slider_bounds(bounds)
    raise ArgumentError.new("Expected up to 16 million steps") unless (last - first) / step.to_f32 <= 16_000_000
    opts = LibCUI::RulerOpts.new(step: step.to_f32, major_every: positive(major_every),
      spacing: positive(spacing).to_f32, format: number_format(format), width: extent(width))
    opts.unit = cstr(unit)
    slide(value, bounds) { |current, min, max| LibCUI.ruler_slider_ex(self, label, current, min, max, pointerof(opts)) }
  end

  # A `#range_slider` under a histogram of the data that it filters. *bins* are
  # the heights of the bars.
  def histogram_slider(label : String, value : Range, bounds : Range, bins : Enumerable, *,
                       height : Number = 0, format : String? = nil) : Range(Float32, Float32)
    min, max = slider_bounds(bounds)
    low, high = value.begin.to_f32, value.end.to_f32
    raise ArgumentError.new("Use inclusive bounds") if value.excludes_end?
    raise ArgumentError.new("Expected a range within the bounds") unless min <= low <= high <= max
    bars = floats(bins)
    opts = LibCUI::HistogramOpts.new(height: height.to_f32, format: number_format(format))
    LibCUI.histogram_slider_ex(self, label, kept(bars), bars.size, pointerof(low), pointerof(high), min, max, pointerof(opts))
    moved(value.begin.to_f32, low, min, max)..moved(value.end.to_f32, high, min, max)
  end

  # A field that changes a number when dragged sideways, or edits it when clicked.
  # *bounds* is inclusive.
  def scrub(label : String, value : Number, bounds : Range, *, step : Number = 0,
            format : String? = nil, suffix : String? = nil, icon : Icon | String? = nil,
            width : Size | Number? = nil) : Float32
    opts = LibCUI::ScrubOpts.new(step: step.to_f32, format: number_format(format), width: extent(width))
    opts.suffix = cstr(suffix)
    opts.icon = glyph(icon)
    slide(value, bounds) { |current, min, max| LibCUI.scrub_ex(self, label, current, min, max, pointerof(opts)) }
  end

  # A knob, turned by dragging up and down. *bounds* is inclusive.
  #
  # A double click goes back to *reset*. *bipolar* draws the value from the
  # middle, as for pan, and *log_scale* suits frequencies.
  def knob(id : String, value : Number, bounds : Range, *, label : String? = nil,
           format : String? = nil, unit : String? = nil, size : Number = 48, step : Number = 0,
           reset : Number = 0, bipolar : Bool = false, log_scale : Bool = false,
           show_value : Bool = true, disabled : Bool = false,
           color : Color | Token? = nil) : Float32
    raise ArgumentError.new("Expected bounds above zero for a log scale") if log_scale && bounds.begin <= 0
    opts = LibCUI::KnobOpts.new(format: number_format(format), size: positive(size).to_f32, step: step.to_f32,
      reset: reset.to_f32, bipolar: bipolar, log_scale: log_scale, hide_value: !show_value,
      disabled: disabled, color: paint(color))
    opts.label = cstr(label)
    opts.unit = cstr(unit)
    slide(value, bounds) { |current, min, max| LibCUI.knob_ex(self, id, current, min, max, pointerof(opts)) }
  end

  # A fader of a mixer. *ticks* are up to 32 values to mark beside the track, and
  # *meter* the levels of up to 8 channels, as for `#level_meter`.
  def fader(id : String, value : Number, bounds : Range, *, label : String? = nil,
            format : String? = nil, unit : String? = nil, length : Number = 160,
            horizontal : Bool = false, step : Number = 0, reset : Number = 0,
            ticks : Enumerable? = nil, meter : Enumerable? = nil, show_value : Bool = true,
            disabled : Bool = false) : Float32
    opts = LibCUI::FaderOpts.new(format: number_format(format), length: positive(length).to_f32,
      horizontal: horizontal, step: step.to_f32, reset: reset.to_f32,
      hide_value: !show_value, disabled: disabled)
    opts.label = cstr(label)
    opts.unit = cstr(unit)
    if ticks
      marks = floats(ticks)
      raise ArgumentError.new("Expected up to 32 ticks") if marks.size > 32
      opts.ticks = kept(marks)
      opts.tick_count = marks.size
    end
    if meter
      levels = channels(meter)
      opts.meter = kept(levels)
      opts.meter_channels = levels.size
    end
    slide(value, bounds) { |current, min, max| LibCUI.fader_ex(self, id, current, min, max, pointerof(opts)) }
  end

  # The levels of up to 8 channels, as linear peaks where 1.0 is 0 dBFS. Returns
  # true when its clip light was clicked.
  #
  # *hold* is how long a peak stays marked, and *decay* how many decibels the
  # bars fall in a second.
  def level_meter(id : String, levels : Enumerable, *, min_db : Number = -60, max_db : Number = 6,
                  length : Number = 160, thickness : Number = 6, horizontal : Bool = false,
                  scale : Bool = false, segmented : Bool = false,
                  hold : Time::Span = 1.5.seconds, decay : Number = 20) : Bool
    raise ArgumentError.new("Expected min_db below zero and max_db") unless min_db < 0 && min_db < max_db
    peaks = channels(levels)
    opts = LibCUI::LevelMeterOpts.new(min_db: min_db.to_f32, max_db: max_db.zero? ? explicit(0) : max_db.to_f32,
      length: positive(length).to_f32, thickness: positive(thickness).to_f32, horizontal: horizontal, scale: scale,
      segmented: segmented, hold: hold.positive? ? hold.total_seconds.to_f32 : -1_f32, decay: explicit(decay))
    LibCUI.level_meter_ex(self, id, kept(peaks), peaks.size, pointerof(opts))
  end

  private def channels(levels : Enumerable) : Array(Float32)
    peaks = floats(levels)
    raise ArgumentError.new("Expected 1 to 8 channels") unless 1 <= peaks.size <= 8
    peaks
  end

  private def slide(value : Number, bounds : Range, &) : Float32
    min, max = slider_bounds(bounds)
    current = value.to_f32
    raise ArgumentError.new("Expected a value within the bounds") unless min <= current <= max
    yield pointerof(current), min, max
    moved(value.to_f32, current, min, max)
  end

  # A pad to sign on. Returns true while the strokes change: read them with
  # `#signature`.
  def signature_pad(id : String, *, placeholder : String? = nil, ink : Color | Token? = nil,
                    width : Size | Number? = nil, height : Number = 0) : Bool
    opts = LibCUI::SignatureOpts.new(width: extent(width), height: height.to_f32, ink: paint(ink))
    opts.placeholder = cstr(placeholder)
    LibCUI.signature_pad_ex(self, id, pointerof(opts))
  end

  # The strokes of a `#signature_pad`, as points relative to its corner.
  def signature(id : String) : Array(Array(Vec2))
    points = Pointer(Vec2).null
    ends = Pointer(LibC::Int).null
    strokes = 0
    count = LibCUI.signature_points(self, id, pointerof(points), pointerof(ends), pointerof(strokes))
    start = 0
    lines = Array.new(strokes) do |index|
      finish = ends[index]
      Array.new(finish - start) { |offset| points[start + offset] }.tap { start = finish }
    end
    # A stroke has no end until the next one starts.
    lines << Array.new(count - start) { |offset| points[start + offset] } if start < count
    lines
  end

  def clear_signature(id : String) : Nil
    LibCUI.signature_clear(self, id)
  end

  # An area to drop files on. *extensions* limits what it takes.
  #
  # ```
  # result = ui.dropzone("photos", extensions: %w[png jpg])
  # result.files.each { |path| add(path) }
  # window.open_file.try { |path| add(path) } if result.browse
  # ```
  def dropzone(id : String, *, title : String? = nil, description : String? = nil,
               icon : Icon | String? = nil, extensions : Array(String) = [] of String,
               width : Size | Number? = nil, height : Number = 0,
               compact : Bool = false) : DropzoneResult
    opts = LibCUI::DropzoneOpts.new(width: extent(width), height: height.to_f32, compact: compact)
    opts.title = cstr(title)
    opts.description = cstr(description)
    opts.icon = glyph(icon)
    opts.accept = cstr(extensions.map(&.lchop('.')).join(';')) unless extensions.empty?
    count = LibCUI.dropzone_ex(self, id, pointerof(opts))
    files = count > 0 ? claimed_files(count) : [] of Path
    DropzoneResult.new(files, count < 0)
  end

  # A widget that takes a drop hides it from `#dropped_files`, and leaves the files
  # that it accepts at the start.
  private def claimed_files(count : Int32) : Array(Path)
    Array.new(count) { |index| Path[String.new(LibCUI.dropped_file(self, index))] }
  end

  # A round avatar that takes a dropped picture. Keep the returned image: a new
  # one replaces and frees the old one.
  #
  # ```
  # result = ui.avatar_upload("me", "Ada Lovelace", photo)
  # photo = result.image
  # ```
  def avatar_upload(id : String, name : String, image : Image?, *, size : Number = 88) : AvatarUpload
    texture = image.try(&.to_unsafe) || LibCUI::Texture.zero
    result = LibCUI.avatar_upload(self, id, name, pointerof(texture), size.to_f32)
    return AvatarUpload.new(image, result < 0) unless result > 0
    # CUI does not tell the size of the picture that it loaded.
    # It already freed the old one.
    image.try(&.invalidate)
    probe = load_image(claimed_files(1).first)
    replacement = Image.new(texture, probe.width, probe.height)
    destroy_image(probe)
    AvatarUpload.new(replacement, false)
  end

  # Text that becomes a field when clicked. Returns true when an edit is saved,
  # with Enter or a click elsewhere. Escape reverts it. *font* cannot be `:body`.
  def inline_edit(id : String, buffer : TextBuffer, *, placeholder : String? = nil,
                  size : Number = 0, font : Font = :medium, width : Size | Number? = nil) : Bool
    opts = LibCUI::InlineEditOpts.new(font: style_font(font), size: size.to_f32, width: extent(width))
    opts.placeholder = cstr(placeholder)
    events = LibCUI.inline_edit_ex(self, id, buffer, LibC::SizeT.new(buffer.capacity + 1), pointerof(opts))
    events.bits_set?(LibCUI::CHANGED)
  end

  # A field for an amount of money, shown with separators. Returns the updated
  # amount. *code* follows it, such as `"USD"`. *decimals* can be zero.
  def money_input(id : String, amount : Number, *, label : String? = nil, symbol : String? = nil,
                  code : String? = nil, decimals : Int32 = 2, hint : String? = nil,
                  width : Size | Number? = nil) : Float64
    raise ArgumentError.new("Expected a nonnegative number of decimals") if decimals < 0
    # C takes zero for its default of 2, and -1 for none.
    opts = LibCUI::MoneyOpts.new(decimals: decimals.zero? ? -1 : decimals, width: extent(width))
    opts.label = cstr(label)
    opts.symbol = cstr(symbol)
    opts.code = cstr(code)
    opts.hint = cstr(hint)
    value = amount.to_f64
    LibCUI.money_input_ex(self, id, pointerof(value), pointerof(opts))
    value
  end

  # Records a key combination. Backspace clears it, which returns `nil`.
  #
  # ```
  # save_key = ui.shortcut_recorder("save", save_key)
  # save if save_key.try { |shortcut| ui.shortcut?(shortcut) }
  # ```
  def shortcut_recorder(id : String, shortcut : Shortcut?, *, placeholder : String? = nil,
                        width : Size | Number? = nil) : Shortcut?
    combo = LibCUI::KeyCombo.new(key: shortcut.try(&.key) || Key::None, mods: shortcut.try(&.modifiers.value) || 0)
    opts = LibCUI::ShortcutRecorderOpts.new(width: extent(width))
    opts.placeholder = cstr(placeholder)
    return shortcut unless LibCUI.shortcut_recorder_ex(self, id, pointerof(combo), pointerof(opts))
    Shortcut.new(combo.key, Modifiers.new(combo.mods)) unless combo.key.none?
  end

  # Was this combination pressed, with no other modifier?
  def shortcut?(shortcut : Shortcut) : Bool
    LibCUI.shortcut(self, shortcut.modifiers.value, shortcut.key)
  end
end
