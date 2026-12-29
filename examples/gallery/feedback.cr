require "./page"

class Gallery::Feedback < Gallery::Page
  title "Feedback", :bell

  SPINNERS = CUI::SpinnerStyle.values - [CUI::SpinnerStyle::Arc, CUI::SpinnerStyle::Upload, CUI::SpinnerStyle::Download]
  TEAM     = ["Kwame Asante", "Hana Novak", "Elif Kaya", "Ben Carter", "Omar Haddad", "Felix Moreau", "Iris Coleman"]

  @upload_started : Time::Span?
  @uploads = 0

  def render(ui : CUI::Frame)
    alerts(ui)
    pair(ui) do
      progress(ui)
      skeletons(ui)
      ui.card(gap: 14) do
        heading(ui, "Dither spinners", components: ["Dither spinners", "Status spinner"])
        ui.row(gap: 20, wrap: true, align: :center) do
          SPINNERS.each { |style| ui.spinner(40, style: style) }
        end
        busy_labels(ui)
        upload(ui)
      end
    end
    pair(ui) do
      activity(ui)
      ui.card(gap: 14) do
        heading(ui, "Goals", components: ["Progress ring"])
        ui.row(gap: 24, justify: :around) do
          ui.progress_ring("Onboarding", 0.72, 104)
          ui.progress_ring("Quota", 0.35, 104)
        end
      end
    end
    badges(ui)
    ui.card do
      ui.empty_state("No projects yet", icon: :folder_open, action: "New project",
        description: "A project holds your screens, their builds and who can see them.") do
        ui.toast("Project created", tone: :success)
      end
    end
  end

  private def alerts(ui)
    section(ui, "Alerts", "Color only when something succeeded, needs attention or failed.")
    ui.column(gap: 10) do
      ui.alert("A new version is available", description: "Restart to update to 1.1.")
      ui.alert("Payment received", description: "Your invoice was paid on November 5.", tone: :success)
      ui.alert("Storage almost full", description: "You have used 92% of your plan.", tone: :warning, dismissible: true)
      ui.alert("Build failed", description: "Missing symbol cui_frame in main.c line 42.", tone: :danger)
    end
  end

  private def progress(ui)
    ui.card(gap: 18) do
      heading(ui, "Progress", components: ["Progress bar", "Meter", "Spinner"])
      ui.progress(0.68, label: "Uploading assets", show_value: true)
      ui.progress(nil, label: "Indexing")
      ui.progress(0.42, label: "Exporting clip.mp4", show_value: true, dither: true)
      ui.progress(nil, label: "Syncing library", dither: true)
      ui.meter("Storage", 18.4, 20, "GB")
      ui.row(gap: 16, wrap: true) do
        {16, 22, 28}.each { |size| ui.spinner(size) }
      end
    end
  end

  private def skeletons(ui)
    ui.card(gap: 14) do
      heading(ui, "Loading", components: ["Skeleton"])
      ui.row(gap: 12, wrap: true) do
        ui.skeleton(40, 40)
        ui.column(gap: 8, width: CUI.grow) do
          ui.skeleton(CUI.percent(70), 12)
          ui.skeleton(CUI.percent(45), 12)
        end
      end
      ui.skeleton(height: 88)
      ui.skeleton(CUI.percent(90), 12)
      ui.skeleton(CUI.percent(60), 12)
      native ui.skeleton_group(dither: true, gap: 10) do
        ui.row(gap: 12, align: :center, width: CUI.grow) do
          ui.skeleton(32, 32)
          ui.column(gap: 8, width: CUI.grow) do
            ui.skeleton(CUI.percent(60), 8)
            ui.skeleton(CUI.percent(40), 8)
          end
        end
        ui.skeleton(height: 8)
      end
    end
  end

  private def busy_labels(ui)
    ui.row(gap: 10, wrap: true, align: :center) do
      ui.row(gap: 8, align: :center, pad_x: 14, pad_y: 8, radius: 10, background: :foreground) do
        ui.spinner(14, style: :comet, color: :background)
        ui.text("Saving…", font: :medium, color: :background)
      end
      busy_pill(ui, "Syncing 24 files", :orbit)
      busy_pill(ui, "Connecting", :ripple)
    end
  end

  private def busy_pill(ui, label, style : CUI::SpinnerStyle)
    ui.row(gap: 8, align: :center, pad_x: 11, pad_y: 6, radius: 999, border: 1, background: :surface) do
      ui.spinner(14, style: style)
      ui.text(label, color: :text_secondary)
    end
  end

  # A job that takes two seconds and then succeeds or fails, in turn.
  private def upload(ui)
    status, label = upload_status(ui.time)
    ui.row(gap: 10, align: :center) do
      ui.button("Upload", size: :sm, disabled: status.busy?) do
        @upload_started = ui.time
        @uploads += 1
      end
      native ui.status_spinner("upload", status, size: 18)
      ui.text(label, color: :text_secondary)
    end
  end

  private def upload_status(now) : {LibCUI::Status, String}
    started = @upload_started
    case
    when started.nil?              then {LibCUI::Status::Idle, ""}
    when now - started < 2.seconds then {LibCUI::Status::Busy, "Uploading"}
    when @uploads.odd?             then {LibCUI::Status::Success, "Uploaded"}
    else                                {LibCUI::Status::Error, "Upload failed"}
    end
  end

  private def activity(ui)
    ui.card(gap: 14) do
      heading(ui, "Activity", components: ["Timeline"])
      ui.timeline_item("Deployed to production", time: "2m ago", description: "Release 1.0.3 is live in all regions.",
        icon: :rocket, tone: :success)
      ui.timeline_item("Review requested", time: "1h ago", description: "Jonas asked you to review the theming changes.",
        icon: :message_square, tone: :info)
      ui.timeline_item("Build failed", time: "3h ago", icon: :circle_alert, tone: :danger, last: true)
    end
  end

  private def badges(ui)
    section(ui, "Badges and avatars", components: ["Badge", "Avatar", "Empty state"])
    ui.card(gap: 16) do
      ui.row(gap: 8, wrap: true) do
        ui.badge("Draft")
        ui.badge("Recommended", tone: :accent)
        ui.badge("Active", tone: :success, dot: true)
        ui.badge("Pending", tone: :warning, dot: true)
        ui.badge("Overdue", tone: :danger, dot: true)
        ui.badge("Beta", tone: :violet)
        ui.badge("New", tone: :info, solid: true)
      end
      ui.row(gap: 16, wrap: true) do
        ui.avatar("Sam Whitfield", size: 40, status: :online)
        ui.avatar("Daniel Mensah", size: 40, status: :busy)
        ui.avatar("Rosa Delgado", size: 40, square: true)
        ui.avatar_group(TEAM)
      end
    end
  end
end
