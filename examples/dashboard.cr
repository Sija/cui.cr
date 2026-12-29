# Metrics dashboard: sidebar, top bar, KPIs, charts and a table. Below 760 points
# the sidebar becomes a drawer and the panels stack.
require "../src/cui"
require "./support/native"

class Dashboard < CUI::View
  record Order, id : String, customer : String, email : String, date : String,
    status : String, tone : CUI::Tone, amount : Float64

  # The figures of one time range.
  record Report, revenue : String, revenue_change : String, orders : String, orders_change : String,
    conversion : String, conversion_change : String, refunds : String, refunds_change : String

  enum Page
    Overview
    Orders
    Customers
    Products
    Analytics
    Settings

    def icon : CUI::Icon
      case self
      in .overview?  then CUI::Icon::LayoutDashboard
      in .orders?    then CUI::Icon::ShoppingCart
      in .customers? then CUI::Icon::Users
      in .products?  then CUI::Icon::Package
      in .analytics? then CUI::Icon::ChartBar
      in .settings?  then CUI::Icon::Settings
      end
    end
  end

  RANGES  = ["7 days", "30 days", "12 months"]
  REPORTS = [
    Report.new("$15,830", "+3.1% on last week", "318", "+1.9% on last week",
      "4.3%", "+0.2 pts", "1.5%", "-0.2 pts, fewer returns"),
    Report.new("$64,210", "+12.4% on October", "1,286", "+7.3% on October",
      "4.1%", "+0.4 pts", "1.7%", "-0.6 pts, fewer returns"),
    Report.new("$702,480", "+31.0% on last year", "14,903", "+22.6% on last year",
      "3.8%", "+0.6 pts", "2.0%", "-0.3 pts, fewer returns"),
  ]

  MONTHS  = %w[Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec]
  REVENUE = [
    CUI::Series.new("This year", [31, 34, 33, 38, 42, 40, 46, 52, 49, 55, 61, 64]),
    CUI::Series.new("Last year", [24, 26, 27, 29, 31, 30, 34, 36, 35, 39, 41, 44]),
  ]
  SOURCES = {"Search" => 42, "Direct" => 26, "Social" => 18, "Email" => 14}

  ORDERS = [
    Order.new("#3021", "Nora Lindqvist", "nora@lindqvist.se", "Nov 5", "Paid", :success, 184.20),
    Order.new("#3020", "Kwame Asante", "kwame@asante.co", "Nov 5", "Pending", :warning, 42.75),
    Order.new("#3019", "Hana Novak", "hana@novak.cz", "Nov 4", "Paid", :success, 318.40),
    Order.new("#3018", "Felix Moreau", "felix@moreau.fr", "Nov 4", "Refunded", :danger, 96.00),
    Order.new("#3017", "Iris Coleman", "iris@coleman.org", "Nov 3", "Paid", :success, 471.15),
    Order.new("#3016", "Ravi Shah", "ravi@shah.in", "Nov 3", "Paid", :success, 1236.80),
  ]
  COLUMNS = [
    CUI::Column.new("Order", width: 90, sortable: true),
    CUI::Column.new("Customer", sortable: true),
    CUI::Column.new("Date", width: 90),
    CUI::Column.new("Status", width: 120, sortable: true),
    CUI::Column.new("Amount", width: 110, align: :right, sortable: true),
  ]

  COMMANDS = [
    CUI::Command.new("Create order", :plus, "Actions", CUI.shortcut_label(:n, primary: true)),
    CUI::Command.new("Add customer", :user_plus, "Actions"),
    CUI::Command.new("Export report", :download, "Actions"),
    CUI::Command.new("Go to analytics", :chart_bar, "Navigation"),
  ]

  @page = Page::Overview
  @range = 1
  @search = CUI::TextBuffer.new(capacity: 63)
  @sort = CUI::TableSort.new(0, descending: true)
  @selected : Order = ORDERS.first
  @table_page = 0
  @palette = CUI::Disclosure.new
  @drawer = CUI::Disclosure.new

  def render(ui : CUI::Frame)
    @palette.open if ui.shortcut?(:k, primary: true)
    narrow = compact?(ui)
    @drawer.close unless narrow

    ui.row(width: CUI.grow, height: CUI.grow, align: :stretch, background: :background) do
      unless narrow
        sidebar(ui)
        ui.separator
      end
      ui.column(width: CUI.grow) do
        top_bar(ui)
        ui.separator
        ui.scroll(id: "content", pad: narrow ? 16 : 32, gap: narrow ? 16 : 24, fade_edges: true) do
          header(ui)
          figures(ui)
          ui.row(gap: 16, align: :stretch, wrap: true, width: CUI.grow) do
            revenue_card(ui)
            sources_card(ui)
          end
          orders_card(ui)
        end
      end
    end
    ui.sheet("Larkspur Supply", @drawer, side: :left, size: 280) { navigation(ui) }
    if command = ui.command_palette(@palette, COMMANDS)
      ui.toast(command.title, tone: :success)
    end
  end

  private def compact?(ui) : Bool
    ui.viewport.x < 760
  end

  private def navigation(ui)
    Page.each do |page|
      badge = "12" if page.orders?
      ui.nav_item(page.to_s, icon: page.icon, selected: page == @page, badge: badge) do
        @page = page
        @drawer.close
      end
    end
  end

  private def sidebar(ui)
    ui.column(width: 232, height: CUI.grow, background: :surface_muted, pad: 12, gap: 2) do
      ui.row(gap: 10, pad_x: 8, pad_top: 6, pad_bottom: 16) do
        ui.stack(width: 26, height: 26, radius: 7, background: :foreground, align: :center, justify: :center) do
          ui.text("L", font: :display, size: 14, color: :background)
        end
        ui.text("Larkspur Supply", font: :medium, size: 15, wrap: false)
      end
      navigation(ui)
      ui.spacer
      ui.card(pad: 16, gap: 10) do
        ui.text("Next payout", size: 12, color: :text_secondary)
        ui.text("$4,812.30", font: :display, size: 20, tabular: true)
        ui.text("To the account ending 4417 on Nov 8.", size: 12, color: :text_secondary)
      end
    end
  end

  private def top_bar(ui)
    narrow = compact?(ui)
    ui.row(gap: narrow ? 8 : 12, pad_x: narrow ? 12 : 32, pad_y: 14, width: CUI.grow) do
      ui.icon_button(:menu, "Menu") { @drawer.open } if narrow
      ui.box(width: CUI.grow(4), max_width: 320) do
        ui.search("search", @search, placeholder: "Search orders, customers")
      end
      ui.spacer
      dark = ui.theme.dark?
      ui.icon_button(dark ? CUI::Icon::Sun : CUI::Icon::Moon, "Toggle theme") do
        ui.theme = dark ? CUI::ThemeMode::Light : CUI::ThemeMode::Dark
      end
      ui.icon_button(:bell, "Notifications")
      account_menu(ui)
    end
  end

  private def account_menu(ui)
    ui.menu("Account", icon: :circle_user, variant: :ghost, placement: :bottom_end) do
      ui.menu_label("nora@larkspur.co")
      ui.menu_item("Profile", icon: :user)
      ui.menu_item("Billing", icon: :credit_card)
      ui.menu_item("Keyboard shortcuts", icon: :keyboard, shortcut: "?")
      ui.menu_separator
      ui.menu_item("Log out", icon: :log_out)
    end
  end

  private def header(ui)
    ui.row(gap: 12, wrap: true, width: CUI.grow) do
      ui.column(gap: 4, width: CUI.grow, min_width: 220) do
        ui.heading("Overview", 2)
        ui.secondary("November 1 to 30, all channels")
      end
      @range = ui.segmented("range", RANGES, @range, size: :sm)
      ui.button("Export", icon: :download, size: :sm)
    end
  end

  # One strip of figures rather than four look-alike cards; the chart below
  # carries the trend. Without room for four figures in a strip, two per line and
  # no hairlines.
  private def figures(ui)
    room = ui.viewport.x - (compact?(ui) ? 32 : 297)
    ui.card(horizontal: true) do
      if room < 720
        ui.grid(columns: 2, width: CUI.grow, gap: 20, pad_y: 4) { each_figure { |*figure| figure(ui, *figure) } }
      else
        ui.row(width: CUI.grow) do
          each_figure do |label, value, change|
            ui.separator unless label == "Revenue"
            figure(ui, label, value, change)
          end
        end
      end
    end
  end

  private def each_figure(&)
    report = REPORTS[@range]
    yield "Revenue", report.revenue, report.revenue_change
    yield "Orders", report.orders, report.orders_change
    yield "Conversion", report.conversion, report.conversion_change
    yield "Refund rate", report.refunds, report.refunds_change
  end

  private def figure(ui, label, value, change)
    ui.column(width: CUI.grow, pad_x: 22, gap: 6) do
      ui.text(label, size: 13, color: :text_secondary)
      # The figures roll when the range changes.
      native ui.number_roll(label, value, font: :display, size: 26)
      ui.text(change, size: 12, color: :success)
    end
  end

  private def card_title(ui, title, subtitle, *, width = nil)
    ui.column(gap: 2, width: width) do
      ui.label(title)
      ui.text(subtitle, size: 12, color: :text_secondary)
    end
  end

  private def revenue_card(ui)
    ui.card(gap: 16, width: CUI.grow(2), min_width: 300) do
      ui.row do
        card_title(ui, "Revenue", "Compared with last year", width: CUI.grow)
        ui.badge("+18%", tone: :success, icon: :trending_up)
      end
      ui.line_chart("rev", REVENUE, labels: MONTHS, area: true, smooth: true, height: 230, format: "$%.0fk")
    end
  end

  private def sources_card(ui)
    ui.card(gap: 16, width: CUI.grow, min_width: 260) do
      card_title(ui, "Where orders come from", "Share of November orders")
      ui.column(width: CUI.grow, height: CUI.grow, justify: :center) do
        ui.donut_chart("src", SOURCES, height: 170, format: "%.0f%%")
      end
    end
  end

  private def orders_card(ui)
    ui.card(gap: 14) do
      ui.row do
        card_title(ui, "Recent orders", "Newest first", width: CUI.grow)
        ui.button("View all", variant: :ghost, icon_right: :arrow_right, size: :sm)
      end
      ui.table("orders", COLUMNS, sort: @sort, selectable: true) do
        query = @search.value
        ORDERS.each do |order|
          order_row(ui, order) if order.customer.includes?(query) || order.id.includes?(query)
        end
      end
      ui.row(wrap: true, gap: 8, width: CUI.grow) do
        ui.box(width: CUI.grow, min_width: 200) do
          ui.text("Showing 1 to 6 of 1,286 orders", size: 12, color: :text_secondary)
        end
        @table_page = ui.pagination("pages", @table_page, 215)
      end
    end
  end

  private def order_row(ui, order)
    clicked = ui.table_row(selected: order == @selected) do
      ui.table_cell(order.id)
      ui.table_cell do
        ui.avatar(order.customer, size: 28)
        ui.column(width: CUI.grow) do
          ui.text(order.customer, font: :medium, wrap: false)
          ui.text(order.email, size: 12, color: :text_secondary, wrap: false)
        end
      end
      ui.table_cell(order.date)
      ui.table_cell { ui.badge(order.status, tone: order.tone, dot: true) }
      ui.table_cell("$%.2f" % order.amount)
    end
    @selected = order if clicked
  end
end

dashboard = Dashboard.new
CUI.run("Larkspur Dashboard", width: 1360, height: 900, accent: :blue) { |ui| dashboard.render(ui) }
