# A to-do list, with the things most apps need: your own data as the state, a
# list that grows, a filter, a confirmation dialog and saving to a file.
require "../src/cui"

class Todo < CUI::View
  class Task
    getter title : String
    property? done : Bool

    def initialize(@title, @done = false)
    end
  end

  enum Filter
    All
    Open
    Done

    def shows?(task : Task) : Bool
      all? || done? == task.done?
    end
  end

  @tasks = [] of Task
  @draft = CUI::TextBuffer.new(capacity: 95)
  @filter = Filter::All
  @confirm = CUI::Disclosure.new

  def initialize(@path : Path)
    load if File.exists?(@path)
  end

  def render(ui : CUI::Frame)
    done = @tasks.count(&.done?)
    ui.column(width: CUI.grow, height: CUI.grow, align: :center, background: :background) do
      ui.column(width: CUI.grow, max_width: 560, height: CUI.grow, pad: 24, gap: 16) do
        ui.row(gap: 12, align: :end) do
          ui.heading("To do", 2)
          ui.spacer
          ui.text("#{@tasks.size - done} open, #{done} done")
        end
        draft_row(ui)
        ui.row(gap: 8, align: :center) do
          @filter = ui.segmented("filter", @filter)
          ui.spacer
          ui.button("Clear done", variant: :ghost, disabled: done.zero?) { @confirm.open }
        end
        task_list(ui)
      end
    end
    confirm_dialog(ui)
  end

  # Enter in the field adds the task, and so does the button.
  private def draft_row(ui)
    ui.row(gap: 8) do
      edit = ui.input("new-task", @draft, placeholder: "Add a task", width: CUI.grow)
      clicked = ui.button("Add", variant: :primary, icon: :plus, disabled: @draft.empty?)
      add_task if edit.submitted? || clicked
    end
  end

  private def task_list(ui)
    visible = @tasks.each_with_index.select { |task, _| @filter.shows?(task) }.to_a
    removed = nil
    ui.scroll(id: "tasks", width: CUI.grow, height: CUI.grow, gap: 2) do
      visible.each do |task, index|
        # A scope per row lets two tasks have the same title.
        ui.scope(index) do
          ui.row(gap: 8, align: :center, width: CUI.grow) do
            done = ui.checkbox(task.title, task.done?)
            if done != task.done?
              task.done = done
              save
            end
            ui.spacer
            ui.icon_button(:x, "Delete", variant: :ghost, size: :sm) { removed = index }
          end
        end
      end
      if visible.empty?
        ui.empty_state(@tasks.empty? ? "No tasks yet" : "Nothing here", icon: :list_checks,
          description: @tasks.empty? ? "Type one above and press Enter." : "No task matches this filter.")
      end
    end
    if index = removed
      @tasks.delete_at(index)
      save
    end
  end

  private def confirm_dialog(ui)
    ui.dialog("Clear finished tasks?", @confirm, width: 380,
      description: "They are removed from the list and from the file.") do
      ui.dialog_footer do
        ui.button("Cancel") { @confirm.close }
        ui.button("Clear", variant: :danger) do
          @tasks.reject!(&.done?)
          save
          @confirm.close
          ui.toast("Finished tasks cleared")
        end
      end
    end
  end

  private def add_task
    return if @draft.empty?
    @tasks << Task.new(@draft.value)
    @draft.clear
    save
  end

  # One task a line: "x Buy milk" when done, "- Buy milk" when not.
  private def save
    File.write(@path, @tasks.join { |task| "#{task.done? ? 'x' : '-'} #{task.title}\n" })
  end

  private def load
    File.each_line(@path) do |line|
      @tasks << Task.new(line[2..], line.starts_with?('x')) if line.size > 2
    end
  end
end

# Saved beside where the app is started.
todo = Todo.new(Path["todo.txt"])
CUI.run("To do", width: 520, height: 640) { |ui| todo.render(ui) }
