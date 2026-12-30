module CUI
  # A person shown by `Frame#presence`. *idle* dims someone who is away.
  record PresenceUser, name : String, color : Color | Token? = nil,
    avatar : Image? = nil, idle : Bool = false

  # A figure of `Frame#ticker`. *delta* is a change in percent, shown green when
  # it rises, or when it falls with *lower_is_better*.
  record TickerItem, label : String, value : String? = nil, delta : Float64 | Int32 = 0,
    lower_is_better : Bool = false

  # The updated likes of `Frame#comment`, and whether Reply was clicked.
  record CommentResult, liked : Bool, likes : Int32, reply : Bool
end

class CUI::Frame
  # A bubble of a conversation. Yours, with *mine*, are at the end.
  #
  # Set *grouped* on messages that continue the one before, and *last_in_group*
  # on the last, which shows the avatar, or the *status* of your own. *markdown*
  # formats the text, and returns what `#markdown` does.
  def chat_message(content : String, *, mine : Bool = false, author : String? = nil,
                   time : String? = nil, status : String? = nil, grouped : Bool = false,
                   last_in_group : Bool = false, avatar : Image? = nil,
                   markdown : Bool = false) : MarkdownResult?
    result = LibCUI::MarkdownResult.new(task_offset: -1)
    opts = LibCUI::ChatOpts.new(mine: mine, grouped: grouped, last_in_group: last_in_group,
      markdown: markdown, markdown_result: pointerof(result))
    opts.author = cstr(author)
    opts.time = cstr(time)
    opts.status = cstr(status)
    opts.avatar = avatar.to_unsafe if avatar
    LibCUI.chat_message_ex(self, cstr(content), pointerof(opts))
    MarkdownResult.new(result) if markdown
  end

  # A line between messages, such as "Today".
  def chat_divider(label : String) : Nil
    LibCUI.chat_divider(self, label)
  end

  # Moving dots that say *name* is typing.
  def typing_indicator(name : String) : Nil
    LibCUI.typing_indicator(self, name)
  end

  # A comment with a like and a reply button. *depth* indents a reply. Returns the
  # likes to keep for the next frame.
  #
  # ```
  # result = ui.comment("c1", "Ada", "Looks good.", liked: liked, likes: likes)
  # liked, likes = result.liked, result.likes
  # ```
  def comment(id : String, author : String, content : String, *, liked : Bool = false,
              likes : Int32 = 0, time : String? = nil, depth : Int32 = 0,
              edited : Bool = false, badge : String? = nil) : CommentResult
    opts = LibCUI::CommentOpts.new(depth: depth, liked: pointerof(liked),
      likes: pointerof(likes), edited: edited)
    opts.time = cstr(time)
    opts.badge = cstr(badge)
    flags = LibCUI.comment_ex(self, id, author, content, pointerof(opts))
    CommentResult.new(liked, likes, flags.bits_set?(LibCUI::COMMENT_REPLY))
  end

  # Who is here: overlapping avatars that spread out under the pointer.
  def presence(id : String, users : Array(PresenceUser), *, max : Int32 = 5, size : Number = 30) : Nil
    entries = users.map do |user|
      LibCUI::PresenceUser.new(name: cstr(user.name), color: paint(user.color),
        avatar: user.avatar.try(&.to_unsafe) || LibCUI::Texture.zero, idle: user.idle)
    end
    LibCUI.presence(self, id, entries, entries.size, positive(max), positive(size).to_f32)
  end

  # Slides to swipe or page through. Yields the index of each slide, and returns
  # the current one to keep for the next frame.
  #
  # *auto_advance* moves on after a while, and *loop* starts over at the end.
  #
  # ```
  # slide = ui.carousel("tour", 3, slide, height: 220) { |index| draw_slide(index) }
  # ```
  def carousel(id : String, count : Int32, index : Int32 = 0, *, height : Number = 0,
               auto_advance : Time::Span? = nil, gap : Number = 0, arrows : Bool = true,
               dots : Bool = true, loop : Bool = false, & : Int32 ->) : Int32
    raise ArgumentError.new("Expected a slide below the count") unless 0 <= index < Math.max(count, 1)
    opts = LibCUI::CarouselOpts.new(height: height.to_f32,
      auto_advance: auto_advance ? auto_advance.total_seconds.to_f32 : 0_f32,
      gap: gap.to_f32, no_arrows: !arrows, no_dots: !dots, loop: loop)
    LibCUI.carousel_begin(self, id, count, pointerof(index), pointerof(opts))
    begin
      count.times do |slide|
        LibCUI.carousel_slide_begin(self)
        begin
          yield slide
        ensure
          LibCUI.carousel_slide_end(self)
        end
      end
    ensure
      LibCUI.carousel_end(self)
    end
    index
  end

  # A deck whose top card is flicked away. Yields the depth of the *visible* cards
  # and the next one, zero for the top one. Returns the side that the top one left
  # to: then move on to the next card.
  def card_stack(id : String, count : Int32, *, width : Size | Number? = nil,
                 height : Number = 0, visible : Int32 = 3, & : Int32 ->) : Side?
    raise ArgumentError.new("Expected a nonnegative count") if count < 0
    opts = LibCUI::CardStackOpts.new(width: extent(width), height: height.to_f32, visible: positive(visible))
    LibCUI.card_stack_begin(self, id, count, pointerof(opts))
    begin
      # The others are covered. One more is ready to move up.
      0.upto(Math.min(count - 1, visible)) do |depth|
        LibCUI.card_stack_item_begin(self, depth)
        begin
          yield depth
        ensure
          LibCUI.card_stack_item_end(self)
        end
      end
    ensure
      left = LibCUI.card_stack_end(self)
    end
    left.zero? ? nil : left < 0 ? Side::Left : Side::Right
  end

  # Two images with a divider to drag between them. *position* goes from 0 to 1.
  # Returns the one to keep for the next frame.
  def image_compare(id : String, before : Image, after : Image, position : Number = 0.5, *,
                    width : Size | Number? = nil, height : Number = 0,
                    before_label : String? = nil, after_label : String? = nil) : Float32
    share = position.to_f32
    raise ArgumentError.new("Expected a position between 0 and 1") unless 0 <= share <= 1
    opts = LibCUI::CompareOpts.new(width: extent(width), height: height.to_f32,
      aspect: (after.width / after.height).to_f32)
    opts.before_label = cstr(before_label)
    opts.after_label = cstr(after_label)
    LibCUI.image_compare_ex(self, id, before, after, pointerof(share), pointerof(opts))
    share
  end

  # A number whose digits roll to a new value. *font* cannot be `:body`.
  def counter(id : String, value : Number, *, format : String? = nil, size : Number = 0,
              font : Font = :display, color : Color | Token? = nil,
              group_thousands : Bool = false) : Nil
    opts = LibCUI::CounterOpts.new(format: number_format(format), size: size.to_f32,
      font: style_font(font), color: paint(color), group_thousands: group_thousands)
    LibCUI.counter_ex(self, id, value.to_f64, pointerof(opts))
  end

  # Figures that scroll by, and pause under the pointer. *speed* is in points per
  # second.
  def ticker(id : String, items : Array(TickerItem), *, speed : Number = 40, height : Number = 40) : Nil
    entries = items.map do |item|
      LibCUI::TickerItem.new(label: cstr(item.label), value: cstr(item.value),
        delta: item.delta.to_f32, lower_is_better: item.lower_is_better)
    end
    opts = LibCUI::TickerOpts.new(speed: explicit(speed), height: positive(height).to_f32)
    LibCUI.ticker_ex(self, id, entries, entries.size, pointerof(opts))
  end
end
