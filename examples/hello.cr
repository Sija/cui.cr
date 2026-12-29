# The smallest CUI app.
require "../src/cui"

notifications = true
clicks = 0

CUI.run("Hello", width: 420, height: 300) do |ui|
  ui.column(pad: 32, gap: 16, width: CUI.grow) do
    ui.heading("Hello, CUI", 2)
    ui.secondary("A native window, a few components and no dependencies.")
    notifications = ui.switch("Notifications", notifications)
    ui.row(gap: 8) do
      ui.button("Click me", variant: :primary) { clicks += 1 }
      ui.text("Clicked #{clicks} times")
    end
  end
end
