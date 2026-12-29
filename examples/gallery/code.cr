require "./page"

class Gallery::Code < Gallery::Page
  title "Code", :code

  COUNTER = <<-C
    #include <cui/cui.h>

    /* A counter with a button */
    static int clicks = 0;

    void frame(cui_ctx *ui) {
        if (cui_button(ui, "Click me", .variant = CUI_BUTTON_PRIMARY)) clicks++;
        cui_textf(ui, "Clicked %d times", clicks);
        float ratio = clicks / 10.0f;   // grows with each click
    }

    C

  FIBONACCI = <<-PYTHON
    def fib(n: int) -> int:
        # the slow way, on purpose
        if n < 2:
            return n
        return fib(n - 1) + fib(n - 2)

    print([fib(k) for k in range(10)])

    PYTHON

  INSTALL = <<-SHELL
    git clone https://github.com/yappologistic/CUI.git
    cmake -S CUI -B build
    cmake --build build
    ./build/examples/gallery  # run it

    SHELL

  PACKAGE = <<-JSON
    {"name": "cui", "version": "1.1.0", "private": false, "downloads": 128400,
     "platforms": ["windows", "macos", "linux"],
     "renderer": {"backend": "opengl", "fallback": "software", "vsync": true, "msaa": null},
     "authors": [{"name": "Maya", "commits": 412}, {"name": "Jonas", "commits": 388}]}
    JSON

  NOTES = <<-MARKDOWN
    ## Release notes

    The **data grid** now sorts *two million* rows, and `cui_table` keeps its [column widths](https://example.com).

    - [x] Virtualized rows
    - [ ] Pinned columns

    > Upgrade before Friday.
    MARKDOWN

  OLD = <<-C
    int total(int *items, int count) {
        int sum = 0;
        for (int i = 0; i <= count; i++) sum += items[i];
        return sum;
    }

    C
  NEW = <<-C
    int total(const int *items, int count) {
        int sum = 0;
        for (int i = 0; i < count; i++) sum += items[i];
        return sum;
    }

    C

  @notes : String = NOTES
  @source = CUI::TextBuffer.new(COUNTER, capacity: 4095)
  @change : Int32?

  def render(ui : CUI::Frame)
    markdown(ui)
    section(ui, "Code block", "Highlighting for C, C++, JavaScript, TypeScript, Python, Rust, Go, JSON and shell.")
    ui.code_block("c-sample", COUNTER, language: "c", title: "counter.c", line_numbers: true, highlight: 7)
    ui.row(gap: 16, align: :start, width: CUI.grow) do
      ui.box(width: CUI.grow) { ui.code_block("py", FIBONACCI, language: "python", title: "fib.py") }
      ui.box(width: CUI.grow) { ui.code_block("sh", INSTALL, language: "shell") }
    end
    section(ui, "JSON viewer", "Collapsible, with counts. Click a brace to fold it.")
    ui.json_view("json", PACKAGE, depth: 2)
    ui.json_view("broken", %({"ok": true, "oops": [1, 2,}))
    section(ui, "Code editor", "Line numbers, undo, find with #{PRIMARY_NAME}+F.")
    ui.code_editor("editor", @source, language: "c", height: 220)
    section(ui, "Diff", "Side by side, or inline where it is narrow.")
    @change = ui.diff_view("diff", OLD, NEW, current: @change, language: "c", old_title: "Before", new_title: "After").current
  end

  private def markdown(ui)
    section(ui, "Markdown", "Click a task to tick it.")
    ui.card(pad: 18, width: CUI.grow) do
      result = ui.markdown("notes", @notes)
      result.task.try { |task| @notes = task.apply(@notes) }
      result.link.try { |url| ui.toast("Clicked a link", description: url) }
    end
  end
end
