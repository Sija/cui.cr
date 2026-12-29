# Personal finance: top navigation, a balance chart, a painted payment card,
# budgets, savings goals and recent transactions. Dark by default. The cards
# wrap onto new lines as the window narrows; on a phone the tabs get a line of
# their own.
require "../src/cui"
require "./support/canvas"

class Finance < CUI::View
  record Transaction, merchant : String, category : String, icon : CUI::Icon, time : String,
    amount : Float64, tone : CUI::Tone
  record Budget, name : String, icon : CUI::Icon, used : Int32, total : Int32
  record Goal, name : String, progress : String, share : Float64

  TABS   = %w[Overview Accounts Payments Cards Insights]
  RANGES = %w[1M 6M 1Y All]
  MONTHS = %w[Dec Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov]

  BALANCE = CUI::Series.new("Balance", [31.2, 32.8, 32.1, 34.6, 36.0, 35.2, 38.4, 40.1, 39.3, 42.8, 45.1, 48.2])

  SPENDING = {"Housing" => 1850, "Groceries" => 640, "Dining" => 420, "Other" => 310}

  BUDGETS = [
    Budget.new("Groceries", :shopping_cart, used: 640, total: 800),
    Budget.new("Dining out", :gift, used: 420, total: 400),
    Budget.new("Transport", :map_pin, used: 96, total: 250),
    Budget.new("Entertainment", :music, used: 186, total: 200),
  ]

  GOALS = [
    Goal.new("Japan trip", "$3,240 of $4,000", 0.81),
    Goal.new("New laptop", "$1,100 of $2,400", 0.46),
    Goal.new("Emergency", "$9,800 of $10k", 0.98),
  ]

  TRANSACTIONS = [
    Transaction.new("Salary", "Income", :briefcase, "Today, 09:12", 6200.00, :success),
    Transaction.new("Blue Bottle", "Coffee", :gift, "Today, 08:40", -6.50, :warning),
    Transaction.new("Fieldnotes Rent", "Housing", :building2, "Yesterday", -1850.00, :info),
    Transaction.new("Night Market", "Groceries", :shopping_cart, "Yesterday", -84.20, :teal),
    Transaction.new("Cloud Storage", "Subscriptions", :cloud, "Nov 3", -9.99, :violet),
    Transaction.new("Transfer from Sam", "Transfer", :arrow_down, "Nov 2", 120.00, :success),
  ]

  SEND     = CUI::Command.new("Send money", :send, "Actions")
  FREEZE   = CUI::Command.new("Freeze card", :lock, "Actions")
  DOWNLOAD = CUI::Command.new("Download statement", :download, "Actions")

  @tab = 0
  @range = 2
  @frozen = false
  @palette = CUI::Disclosure.new
  @search = CUI::TextBuffer.new(capacity: 63)

  def render(ui : CUI::Frame)
    @palette.open if ui.shortcut?(:k, primary: true)
    ui.column(width: CUI.grow, height: CUI.grow, background: :background) do
      top_bar(ui)
      ui.separator
      gap = compact?(ui) ? 16 : 20
      ui.scroll(id: "main", pad: compact?(ui) ? 16 : 32, gap: gap, fade_edges: true) do
        header(ui)
        ui.row(width: CUI.grow, gap: gap, align: :stretch, wrap: true) do
          balance_card(ui)
          payment_card(ui)
        end
        ui.row(width: CUI.grow, gap: gap, align: :stretch, wrap: true) do
          spending_card(ui)
          budgets_card(ui)
          goals_card(ui)
        end
        ui.row(width: CUI.grow, gap: 20, align: :stretch) { transactions_card(ui) }
      end
    end
    case command = ui.command_palette(@palette, [SEND, FREEZE, DOWNLOAD])
    when FREEZE       then @frozen = !@frozen
    when CUI::Command then ui.toast(command.title, tone: :success)
    end
  end

  private def compact?(ui) : Bool
    ui.viewport.x < 900
  end

  private def top_bar(ui)
    narrow = compact?(ui)
    ui.row(width: CUI.grow, pad_x: narrow ? 16 : 32, pad_top: 14, pad_bottom: 0, gap: narrow ? 12 : 28, align: :center) do
      ui.row(gap: 10, align: :center) do
        ui.stack(width: 26, height: 26, radius: 13, background: :accent, align: :center, justify: :center) do
          ui.text("h", font: :display, size: 15, color: :accent_foreground)
        end
        ui.text("Halden", font: :display, size: 17)
      end
      tabs(ui) unless narrow
      ui.spacer
      ui.box(width: CUI.grow(4), max_width: 220) { ui.search("search", @search, placeholder: "Search") }
      ui.icon_button(:bell, "Notifications")
      ui.avatar("Mara Quinn", size: 32, status: :online)
    end
    ui.box(width: CUI.grow, pad_x: 16, pad_top: 6) { tabs(ui) } if narrow
  end

  private def tabs(ui)
    @tab = ui.tabs("nav", TABS, @tab)
  end

  private def header(ui)
    ui.row(width: CUI.grow, align: :end, wrap: true, gap: 12) do
      ui.column(gap: 4, width: CUI.grow, min_width: 240) do
        ui.text("Overview", font: :display, size: 28)
        ui.text("Four accounts, synced at 6:42 pm", color: :text_secondary)
      end
      ui.row(gap: 8) do
        ui.button("Statements", icon: :file_text, variant: :outline)
        ui.button("Move money", icon: :send, variant: :primary)
      end
    end
  end

  private def balance_card(ui)
    ui.card(gap: 18, width: CUI.grow(2), min_width: 300) do
      ui.row(width: CUI.grow, align: :start, wrap: true, gap: 12) do
        ui.column(gap: 6, width: CUI.grow, min_width: 240) do
          ui.text("Total balance", size: 13, color: :text_secondary)
          ui.row(gap: 12, align: :center) do
            ui.text("$48,250.32", font: :display, size: 38, tabular: true)
            ui.badge("+6.9%", tone: :success, icon: :trending_up)
          end
          ui.text("+$3,104 since last month across 4 accounts", size: 13, color: :text_muted)
        end
        @range = ui.segmented("range", RANGES, @range, size: :sm)
      end
      ui.line_chart("balance", [BALANCE], labels: MONTHS, area: true, smooth: true, height: 236,
        format: "$%.0fk", legend: false)
    end
  end

  private def payment_card(ui)
    ui.card(gap: 18, width: CUI.grow, min_width: 280) do
      ui.row(width: CUI.grow, align: :center) do
        ui.label("My cards")
        ui.spacer
        ui.button("Add", icon: :plus, size: :sm, variant: :ghost)
      end
      ui.canvas("card", CUI.grow, 200) { |canvas, area| paint_card(canvas, area) }
      ui.grid(columns: 3, gap: 10, width: CUI.grow) do
        ui.button("Send", icon: :arrow_up_right, full_width: true)
        ui.button("Request", icon: :arrow_down, full_width: true)
        ui.button("Top up", icon: :plus, full_width: true)
      end
      ui.row(width: CUI.grow, gap: 12, align: :center) do
        ui.column(gap: 2, width: CUI.grow) do
          ui.text("Freeze card", font: :medium, size: 13)
          ui.text("Block new payments instantly", size: 12, color: :text_muted)
        end
        @frozen = ui.switch("##freeze", @frozen)
      end
    end
  end

  WHITE = CUI::Color.parse("#ffffff")
  SOFT  = CUI::Color.parse("#ffffffb0")
  CREST = CUI::Color.parse("#00000040")

  private def paint_card(canvas, area)
    right, bottom = area.x + area.w, area.y + area.h
    canvas.shadow(area, CUI::Color.parse("#00000080"), radius: 18, blur: 32, spread: -6, offset: {0, 16})
    canvas.gradient(area, CUI::Color.parse("#1f6f5c"), CUI::Color.parse("#0b2a24"), radius: 18)
    # Printed rings, like the guilloche on a real card.
    canvas.clip(area) do
      center = {area.x + area.w * 0.92_f32, area.y + area.h * 1.05_f32}
      canvas.arc(center, area.h * 0.75_f32, 0, Math::TAU, CUI::Color.parse("#ffffff1c"))
      canvas.arc(center, area.h * 0.55_f32, 0, Math::TAU, CUI::Color.parse("#ffffff14"))
    end
    canvas.border(area, CUI::Color.parse("#ffffff22"), radius: 18)

    canvas.text("Halden", {area.x + 24, area.y + 22}, WHITE, font: :display, size: 17)
    canvas.icon(:wifi, CUI::Rect.new(x: right - 48, y: area.y + 16, w: 28, h: 28), SOFT, size: 18)
    paint_chip(canvas, area.x + 24, area.y + area.h * 0.40_f32)
    canvas.text("4821  ••••  ••••  0937", {area.x + 24, bottom - 64}, WHITE, font: :mono, size: 17)
    canvas.text("MARA QUINN", {area.x + 24, bottom - 34}, SOFT, size: 12)
    canvas.text("09 / 29", {area.x + area.w * 0.5_f32, bottom - 34}, SOFT, size: 12)
    canvas.text("DEBIT", {right - 66, bottom - 40}, WHITE, font: :medium, size: 13)
    return unless @frozen
    canvas.rect(area, CUI::Color.parse("#0a0f0ec0"), radius: 18)
    canvas.icon(:lock, area, WHITE, size: 28)
  end

  private def paint_chip(canvas, x, y)
    chip = CUI::Rect.new(x: x, y: y, w: 40, h: 30)
    canvas.gradient(chip, CUI::Color.parse("#f3d58a"), CUI::Color.parse("#b8913f"), radius: 6)
    canvas.line({x, y + 15}, {x + 40, y + 15}, CREST)
    canvas.line({x + 14, y}, {x + 14, y + 30}, CREST)
    canvas.line({x + 26, y}, {x + 26, y + 30}, CREST)
  end

  # The title of a card, with an action beside it.
  private def card_header(ui, title, subtitle, *, pad_bottom = 0, &)
    ui.row(width: CUI.grow, pad_bottom: pad_bottom, align: :center) do
      ui.column(gap: 2, width: CUI.grow) do
        ui.label(title)
        ui.text(subtitle, size: 12, color: :text_secondary)
      end
      yield
    end
  end

  private def spending_card(ui)
    ui.card(gap: 20, width: CUI.grow, min_width: 260) do
      card_header(ui, "Spending", "November, by category") do
        ui.menu("Options", icon: :ellipsis, icon_only: true, variant: :ghost, placement: :bottom_end) do
          ui.menu_item("Export CSV", icon: :download)
          ui.menu_item("Edit categories", icon: :tag)
        end
      end
      ui.donut_chart("spend", SPENDING, height: 150, format: "$%.0f")
    end
  end

  private def budgets_card(ui)
    ui.card(gap: 16, width: CUI.grow, min_width: 260) do
      card_header(ui, "Budgets", "12 days left this month") { ui.button("Edit", size: :sm, variant: :ghost) }
      BUDGETS.each_with_index do |budget, index|
        ui.scope(index) { budget_row(ui, budget) }
      end
    end
  end

  private def budget_row(ui, budget)
    share = budget.used / budget.total
    # One rule for every budget: over is red, the last tenth is amber, the rest
    # is plain.
    tone = case share
           when .> 1    then CUI::Tone::Danger
           when .>= 0.9 then CUI::Tone::Warning
           else              CUI::Tone::Neutral
           end
    ui.column(gap: 8, width: CUI.grow) do
      ui.row(width: CUI.grow, gap: 8, align: :center) do
        ui.icon(budget.icon, size: 14, color: :text_secondary)
        ui.text(budget.name, size: 13, width: CUI.grow, wrap: false)
        ui.text("$#{budget.used} / $#{budget.total}", size: 12, tabular: true,
          color: share > 1 ? CUI::Token::Danger : CUI::Token::TextSecondary)
      end
      ui.progress(Math.min(share, 1), height: 6, tone: tone)
    end
  end

  private def goals_card(ui)
    ui.card(gap: 18, width: CUI.grow, min_width: 260) do
      card_header(ui, "Savings goals", "On track for 2 of 3") { ui.icon_button(:plus, "New goal", size: :sm) }
      ui.row(width: CUI.grow, justify: :between) do
        GOALS.each_with_index do |goal, index|
          ui.scope(index) do
            ui.column(gap: 8, align: :center) do
              ui.progress_ring("##goal", goal.share, 72)
              ui.text(goal.name, font: :medium, size: 13)
              ui.text(goal.progress, size: 11, color: :text_muted)
            end
          end
        end
      end
    end
  end

  private def transactions_card(ui)
    ui.card(gap: 6, width: CUI.grow(2)) do
      card_header(ui, "Recent transactions", "Across all accounts", pad_bottom: 8) do
        ui.button("View all", variant: :ghost, size: :sm, icon_right: :arrow_right)
      end
      TRANSACTIONS.each_with_index do |transaction, index|
        ui.scope(index) { transaction_row(ui, transaction) }
      end
    end
  end

  private def transaction_row(ui, transaction)
    amount = transaction.amount
    ui.row(width: CUI.grow, gap: 14, pad_y: 7, align: :center) do
      tone_icon(ui, transaction.icon, transaction.tone)
      ui.column(gap: 1, width: CUI.grow) do
        ui.text(transaction.merchant, font: :medium, wrap: false)
        ui.text(transaction.time, size: 12, color: :text_muted, wrap: false)
      end
      # A phone keeps the merchant and the amount.
      ui.badge(transaction.category) if ui.viewport.x >= 560
      ui.text("%s$%.2f" % {amount < 0 ? '-' : '+', amount.abs}, font: :medium, tabular: true, width: 110, align: :end,
        color: amount > 0 ? CUI::Token::Success : CUI::Token::Foreground)
    end
  end

  private def tone_icon(ui, icon, tone)
    color = ui.style[token(tone)]
    ui.stack(width: 38, height: 38, radius: 12, background: color.fade(0.14), align: :center, justify: :center) do
      ui.icon(icon, size: 16, color: color)
    end
  end

  private def token(tone : CUI::Tone) : CUI::Token
    case tone
    when .info?    then CUI::Token::Info
    when .success? then CUI::Token::Success
    when .warning? then CUI::Token::Warning
    when .danger?  then CUI::Token::Danger
    when .violet?  then CUI::Token::Series2
    when .teal?    then CUI::Token::Series3
    when .rose?    then CUI::Token::Series4
    when .accent?  then CUI::Token::Accent
    else                CUI::Token::TextSecondary
    end
  end
end

finance = Finance.new
CUI.run("Halden", width: 1440, height: 940, theme: :dark, accent: :green) { |ui| finance.render(ui) }
