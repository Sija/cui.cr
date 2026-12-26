require "../src/cui"

class Counter < CUI::View
  @count = 0

  def render(ui : CUI::Frame)
    ui.column(pad: 24, gap: 12, width: CUI.grow) do
      ui.heading("Counter: #{@count}")
      ui.row(gap: 8) do
        @count += 1 if ui.button("Add", variant: :primary)
        @count = 0 if ui.button("Reset", disabled: @count.zero?)
      end
    end
  end
end

counter = Counter.new
CUI.run("Counter", width: 360, height: 200) do |frame, window|
  frame.render(counter)
  window.quit if frame.button("Close")
end
