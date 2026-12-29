require "./spec_helper"

describe CUI::Frame do
  it "switches tabs of an enum by click" do
    tab = Fruit::Apple
    stage = Stage.open(300, 200) do |ui|
      ui.column(width: 300) do
        tab = ui.tabs("tab", tab, full_width: true, icons: {nil, CUI::Icon::Star, nil},
          badges: ["1", nil, "3"], &.to_s.upcase)
      end
    end
    stage.click(150, 18)
    tab.should eq(Fruit::Pear)
    expect_raises(ArgumentError) { stage.ctx.frame(&.tabs("bad", %w[a b], 2)) }
  end

  it "navigates with sidebar items, breadcrumbs and pages" do
    rects = {} of String => CUI::Rect
    clicked = nil.as(String?)
    crumb = nil.as(Int32?)
    page = 0
    stage = Stage.open do |ui|
      ui.nav_section("Library")
      ui.nav_item("Songs", icon: :list, badge: "3", selected: true, group: "nav") { clicked = "Songs" }
      ui.nav_item("Albums", group: "nav") { clicked = "Albums" }
      rects["Albums"] = ui.last_rect
      ui.box(id: "crumbs") { ui.breadcrumb(%w[Home Music Albums]).try { |index| crumb = index } }
      rects["crumbs"] = ui.rect("crumbs")
      ui.box(id: "pages") { page = ui.pagination("pages", page, 3) }
      rects["pages"] = ui.rect("pages")
      ui.stepper(%w[Cart Pay Done], 1)
      ui.stepper(%w[Cart Pay Done], 3)
    end
    stage.click(rects["Albums"])
    clicked.should eq("Albums")
    area = rects["crumbs"]
    stage.click(area.x + 10, area.y + area.h / 2)
    crumb.should eq(0)
    area = rects["pages"]
    stage.click(area.x + 94, area.y + area.h / 2)
    page.should eq(1)
    stage.ctx.frame do |ui|
      ui.pagination("empty", 0, 0).should eq(0)
      expect_raises(ArgumentError) { ui.pagination("bad", 3, 3) }
      expect_raises(ArgumentError) { ui.stepper(%w[a], 2) }
    end
  end
end
