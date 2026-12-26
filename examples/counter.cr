require "../src/cui"

class Counter < CUI::View
  @count = 0

  def render(ui : CUI::Frame)
    ui.build do
      heading("Counter: #{@count}")
      row(gap: 8) do
        button("Add", variant: :primary) { @count += 1 }
        button("Reset", disabled: @count.zero?) { @count = 0 }
        tooltip("Set the counter to zero")
      end
    end
  end
end

counter = Counter.new
CUI.run("Counter", width: 360, height: 200) do |frame, window|
  frame.column(pad: 24, gap: 12, width: CUI.grow) do
    frame.render(counter)
    window.quit if frame.button("Close") || frame.shortcut?(:escape)
  end
end
