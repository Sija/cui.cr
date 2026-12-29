require "./spec_helper"

describe CUI::Bitmap do
  it "reads pixels and rejects wrong sizes" do
    bitmap = CUI::Bitmap.new(2, 1, Bytes[1, 2, 3, 4, 5, 6, 7, 8])
    bitmap[1, 0].should eq(CUI::Color.new(5, 6, 7, 8))
    expect_raises(IndexError) { bitmap[2, 0] }
    expect_raises(ArgumentError) { CUI::Bitmap.new(2, 2, Bytes.new(4)) }
    expect_raises(ArgumentError) { CUI::Bitmap.new(0, 2) }
    expect_raises(CUI::Error) { bitmap.save("/missing/folder/a.png") }
  end
end

describe CUI::Frame do
  it "draws, updates and destroys images" do
    red, blue = CUI::Color.rgb(0xff0000), CUI::Color.rgb(0x0000ff)
    pixels = Bytes.new(4 * 2 * 4) { |index| index % 4 == 0 || index % 4 == 3 ? 255_u8 : 0_u8 }
    source = CUI::Bitmap.new(4, 2, pixels)
    path = File.tempname("cui", ".png")
    source.save(path)
    begin
      CUI::Context.open(80, 40) do |ctx|
        photo = ctx.frame(&.load_image(path))
        {photo.width, photo.height}.should eq({4, 2})
        copy = ctx.frame(&.load_image(File.read(path).to_slice))
        made = ctx.frame(&.create_image(source))
        rect = CUI::Rect.new
        [photo, copy, made].each do |image|
          3.times do
            ctx.frame do |ui|
              ui.image(image, width: 40)
              rect = ui.last_rect
            end
          end
          ctx.bitmap[20, 10].should eq(red)
          ctx.bitmap[20, 30].should_not eq(red)
        end
        patch = CUI::Bitmap.new(4, 2, Bytes.new(32) { |index| index % 4 >= 2 ? 255_u8 : 0_u8 })
        ctx.frame(&.update_image(made, patch))
        ctx.frame(&.image(made, height: 40, radius: 4))
        ctx.bitmap[40, 20].should eq(blue)
        ctx.frame do |ui|
          expect_raises(ArgumentError) { ui.update_image(made, patch, x: 1) }
          ui.image(copy, tint: :accent)
        end
        ctx.frame do |ui|
          ui.destroy_image(photo)
          ui.destroy_image(photo)
          photo.destroyed?.should be_true
          expect_raises(CUI::Error) { ui.image(photo) }
          expect_raises(CUI::Error) { ui.load_image("missing.png") }
          expect_raises(CUI::Error) { ui.load_image(Bytes[1, 2, 3]) }
        end
      end
    ensure
      File.delete?(path)
    end
  end
end
