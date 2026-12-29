require "./spec_helper"

describe CUI::Frame do
  it "reports the action of a toast once" do
    toast = nil.as(CUI::Toast?)
    hits = 0
    stage = Stage.open do |ui|
      toast ||= ui.toast("Archived", description: "One message", tone: :success, persistent: true, action: "Undo")
      hits += 1 if toast.try { |shown| ui.toast_action?(shown) }
    end
    stage.draw
    # Toasts sit in the bottom right corner, their action at the right.
    (440..780).step(12) { |x| (500..585).step(12) { |y| stage.click(x, y) if hits == 0 } }
    hits.should eq(1)
    stage.ctx.frame do |ui|
      again = ui.toast("Saved", duration: 2.seconds, show_timer: true)
      again.should_not eq(toast)
      ui.dismiss_toast(again)
      expect_raises(ArgumentError) { ui.toast("Bad", duration: 0.seconds) }
    end
  end

  it "remembers a dismissed alert" do
    shown = true
    rect = CUI::Rect.new
    stage = Stage.open do |ui|
      ui.column(id: "area", width: 400) do
        shown = ui.alert("Trial ends", description: "Soon", tone: :warning, icon: :zap, dismissible: true)
      end
      rect = ui.rect("area")
    end
    shown.should be_true
    stage.click(rect.x + rect.w - 24, rect.y + 24)
    stage.draw
    shown.should be_false
  end

  it "draws progress and meters within their limits" do
    CUI::Context.open do |ctx|
      ctx.frame do |ui|
        ui.progress(0.5, label: "Upload", show_value: true, tone: :success, height: 8, width: 200, dither: true)
        ui.progress(nil)
        ui.progress_ring("Disk", 0.5)
        ui.gauge("Load", 1)
        ui.meter("Storage", 7.5, 10, "GB")
        expect_raises(ArgumentError) { ui.progress(1.1) }
        expect_raises(ArgumentError) { ui.gauge("Bad", -1) }
        expect_raises(ArgumentError) { ui.progress(Float64::NAN) }
        ui.spinner(24, style: :orbit, color: :accent, track: CUI::Color.rgb(0xeeeeee))
        ui.spinner
        ui.skeleton
        ui.skeleton(100, 10)
        ui.badge("New", tone: :info, icon: :star, solid: true, size: :sm)
        ui.badge("Live", dot: true)
        ui.avatar("Ada Lovelace", size: 40, status: :online, square: true)
        ui.avatar("Bob", image: ui.create_image(CUI::Bitmap.new(2, 2)))
        ui.avatar_group(%w[Ada Bob Cy Di Ed], max: 3)
        ui.metric("Revenue", "$48k", delta: 12.4, delta_label: "this month", lower_is_better: true,
          spark: [1, 2, 3], icon: :zap, color: :series1, width: 200)
        ui.timeline_item("Shipped", time: "09:00", description: "By post", icon: :check, tone: :success)
        ui.timeline_item("Delivered", last: true)
      end
      ctx.pixels.any? { |byte| byte != 255 }.should be_true
    end
  end

  it "names the hovered part of a pattern meter" do
    parts = [CUI::MeterPart.new("Photos", 30), CUI::MeterPart.new("Mail", 30, color: :danger, density: 0.5)]
    hovered = nil.as(Int32?)
    stage = Stage.open(400, 200) do |ui|
      hovered = ui.pattern_meter("disk", parts, total: 100, label: "Disk", unit: "GB",
        format: "%.0f", free_label: "Free", legend: false, height: 40, width: 400)
    end
    hovered.should be_nil
    stage.ctx.mouse_move(180, 50)
    stage.draw 5
    hovered.should eq(1)
    expect_raises(ArgumentError) { CUI::MeterPart.new("Bad", -1) }
    expect_raises(ArgumentError) { CUI::MeterPart.new("Bad", 1, density: 2) }
  end

  it "activates the action of an empty state" do
    hits = 0
    stage = Stage.open(400, 300) do |ui|
      ui.empty_state("No files", description: "Add one", icon: :folder, action: "Upload") { hits += 1 }
    end
    (20..290).step(10) { |y| stage.click(200, y) if hits == 0 }
    hits.should eq(1)
  end

  it "shares the shine of placeholders" do
    inside = false
    Stage.open do |ui|
      ui.skeleton_group(gap: 8, width: 200, dither: true) do
        inside = true
        ui.skeleton
        ui.skeleton(120)
      end
    end
    inside.should be_true
  end
end
