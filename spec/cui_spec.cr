require "./spec_helper"

describe "LibCUI" do
  it "round trips a viewport through a native frame" do
    ctx = LibCUI.create(nil)
    ctx.null?.should be_false
    begin
      LibCUI.set_viewport(ctx, 320_f32, 180_f32, 1_f32)
      LibCUI.begin_frame(ctx, 0.016_f32)
      LibCUI.text_ex(ctx, "Hello", nil)
      LibCUI.end_frame(ctx)
      LibCUI.viewport_size(ctx).x.should eq(320)
      LibCUI.get_draw_data(ctx).null?.should be_false
    ensure
      LibCUI.destroy(ctx)
    end
  end
end
