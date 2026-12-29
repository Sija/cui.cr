require "./page"

class Gallery::Capture < Gallery::Page
  title "Capture", :upload

  @avatar = LibCUI::Texture.new(0)
  @dropped : Path?

  def render(ui : CUI::Frame)
    dropzones(ui)
    section(ui, "Avatar upload", "Drop an image on the avatar.")
    ui.row(gap: 20, align: :center) do
      native ui.avatar_upload("avatar", "Maya Okafor", pointerof(@avatar), 88)
      ui.column(gap: 4) do
        ui.label("Profile photo")
        ui.secondary("At least 256 by 256 pixels.")
      end
    end
    section(ui, "Signature", "Draw with the mouse or a pen. Faster strokes are thinner, like ink.")
    ui.box(width: 520) { native ui.signature_pad("signature", height: 180) }
  end

  private def dropzones(ui)
    section(ui, "Dropzone", "Drop files from your desktop, or click to browse.")
    files = native ui.dropzone("files", description: "PNG, JPG or PDF, up to 25 MB", accept: "png;jpg;jpeg;pdf")
    @dropped = Path[String.new(LibCUI.dropped_file(ui, 0))] if files > 0
    ui.row(gap: 12, wrap: true) do
      ui.box(width: CUI.grow) do
        native ui.dropzone("compact", compact: true, title: "Attach a file", description: "Any type")
      end
      ui.box(width: CUI.grow) do
        native ui.dropzone("images", compact: true, title: "Add images", description: "PNG or JPG", icon: :image,
          accept: "png;jpg;jpeg")
      end
    end
    @dropped.try { |path| ui.muted(path.to_s) }
  end
end
