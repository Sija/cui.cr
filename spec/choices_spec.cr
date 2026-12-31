require "./spec_helper"

record Country, name : String

enum ReviewState
  Ready
  Done

  def to_s : String
    ready? ? "awaiting_review" : "closed"
  end
end

describe "choices" do
  it "selects items, enum members and nothing at all" do
    CUI::Context.open do |ctx|
      ctx.frame do |ui|
        countries = [Country.new("Kenya"), Country.new("Japan")]
        ui.select("item", countries, countries[1], label: "Country", searchable: true, &.name).should eq(countries[1])
        ui.select("none", countries, nil, placeholder: "Pick", &.name).should be_nil
        ui.select("gone", countries, Country.new("Peru"), &.name).should eq(Country.new("Peru"))
        ui.select("enum", Fruit::Pear).should eq(Fruit::Pear)
        ui.select("index", %w[a b], nil).should be_nil
        typeof(ui.select("index", %w[a b], 0)).should eq(Int32)
        ui.select("icons", %w[a b], 0, icons: [CUI::Icon::List, nil]).should eq(0)
        expect_raises(ArgumentError) { ui.select("bad", %w[a b], 0, icons: [CUI::Icon::List]) }
        expect_raises(ArgumentError) { ui.segmented("bad", countries, Country.new("Peru"), &.name) }
      end
    end
  end

  it "labels enum members by their name or their own `to_s`" do
    draw = ->(view : CUI::Frame ->) { Stage.open(600, 60, &view).ctx.pixels }
    names = draw.call(->(ui : CUI::Frame) { ui.segmented("id", ["Apple", "Pear", "Dragon fruit"], 0); nil })
    (draw.call(->(ui : CUI::Frame) { ui.segmented("id", Fruit::Apple); nil }) == names).should be_true
    names = draw.call(->(ui : CUI::Frame) { ui.segmented("id", ["Awaiting review", "Closed"], 0); nil })
    (draw.call(->(ui : CUI::Frame) { ui.segmented("id", ReviewState::Ready); nil }) == names).should be_true
  end

  it "picks an enum member from the open list" do
    fruit = Fruit::Apple
    rect = CUI::Rect.new
    stage = Stage.open do |ui|
      fruit = ui.select("fruit", fruit)
      rect = ui.last_rect
    end
    stage.click(rect)
    stage.draw
    stage.press(:down)
    stage.press(:down)
    stage.press(:enter)
    fruit.should eq(Fruit::DragonFruit)
  end

  it "chooses the first item of an empty choice" do
    fruit = nil.as(Fruit?)
    rect = CUI::Rect.new
    stage = Stage.open do |ui|
      fruit = ui.radio_group("fruit", Fruit.values, fruit, &.to_s)
      rect = ui.last_rect
    end
    fruit.should be_nil
    stage.click(rect)
    fruit.should eq(Fruit::DragonFruit)
  end

  it "ignores a disabled radio group" do
    index = 0
    rect = CUI::Rect.new
    stage = Stage.open do |ui|
      index = ui.radio_group("group", %w[a b], index, disabled: true)
      rect = ui.last_rect
    end
    stage.click(rect)
    index.should eq(0)
  end

  it "switches segments of an enum by click" do
    segment = Fruit::Apple
    stage = Stage.open(300, 200) do |ui|
      ui.column(width: 300) do
        segment = ui.segmented("segment", segment, full_width: true)
      end
    end
    stage.click(250, 18)
    segment.should eq(Fruit::DragonFruit)
  end

  it "chooses radio options of any type" do
    fruit = Fruit::Apple
    rect = CUI::Rect.new
    stage = Stage.open do |ui|
      fruit = ui.radio("Apple", fruit, Fruit::Apple)
      fruit = ui.radio("Pear", fruit, Fruit::Pear, description: "Sweet")
      rect = ui.last_rect
    end
    stage.click(rect)
    fruit.should eq(Fruit::Pear)
  end

  it "chooses a radio card" do
    choices = [CUI::Choice.new("Local", "On this computer", icon: :monitor),
               CUI::Choice.new("Server", badge: "Default")]
    index = nil.as(Int32?)
    stage = Stage.open(600, 200) do |ui|
      index = ui.radio_cards("place", choices, index, columns: 2)
    end
    index.should be_nil
    stage.click(450, 20)
    index.should eq(1)
    expect_raises(ArgumentError) { stage.ctx.frame(&.radio_cards("bad", choices, 2)) }
  end

  it "drags a range and keeps it within the bounds" do
    price = 0.1_f32..0.7_f32
    stage = Stage.open(400, 100) do |ui|
      price = ui.range_slider("Price", price, 0.1..0.7)
    end
    price.should eq(0.1_f32..0.7_f32)
    stage.drag({390, 34}, {200, 34})
    price.begin.should eq(0.1_f32)
    price.end.should be_close(0.4, 0.02)
    stage.ctx.frame do |ui|
      expect_raises(ArgumentError) { ui.range_slider("bad", 0..11, 0..10) }
      expect_raises(ArgumentError) { ui.range_slider("bad", 5..1, 0..10) }
    end
  end

  it "leaves untouched sliders exactly as they were" do
    random = Random.new(1)
    CUI::Context.open do |ctx|
      200.times do
        low = random.rand(-3.0..7.0).to_f32
        high = random.rand(low.to_f64..7.0).to_f32
        ctx.frame do |ui|
          ui.slider("One", low, -3..7).should eq(low)
          ui.range_slider("Two", low..high, -3..7).should eq(low..high)
        end
      end
    end
  end

  it "toggles chips and clears a rating" do
    on = false
    stars = 0
    chip = rating = CUI::Rect.new
    stage = Stage.open do |ui|
      on = ui.chip("Design", on, icon: :tag)
      chip = ui.last_rect
      stars = ui.rating("stars", stars, 5)
      rating = ui.last_rect
    end
    stage.click(chip)
    on.should be_true
    stars.should eq(0)
    expect_raises(ArgumentError) { stage.ctx.frame(&.rating("bad", 6)) }
  end

  it "rejects formats that would misread the value" do
    CUI::Context.open do |ctx|
      ctx.frame do |ui|
        ["%.0f%%", "$%.1fk", "%g", "%5.2f"].each do |format|
          ui.slider("Volume##{format}", 1, 0..10, show_value: true, format: format)
        end
        ["%s", "%d", "none", "%f %f", "%*f", "%", "%.1f %n"].each do |format|
          expect_raises(ArgumentError) { ui.slider("Volume", 1, 0..10, format: format) }
        end
      end
    end
  end
end
