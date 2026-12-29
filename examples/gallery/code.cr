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

  def render(ui : CUI::Frame)
    section(ui, "Code block", "Highlighting for C, C++, JavaScript, TypeScript, Python, Rust, Go, JSON and shell.")
    native ui.code_block("c-sample", COUNTER, lang: "c", title: "counter.c", line_numbers: true, highlight_from: 7)
    ui.row(gap: 16, align: :start, width: CUI.grow) do
      ui.box(width: CUI.grow) { native ui.code_block("py", FIBONACCI, lang: "python", title: "fib.py") }
      ui.box(width: CUI.grow) { native ui.code_block("sh", INSTALL, lang: "shell") }
    end
    section(ui, "JSON viewer", "Collapsible, with counts. Click a brace to fold it.")
    native ui.json_view("json", PACKAGE, expand_depth: 2)
    native ui.json_view("broken", %({"ok": true, "oops": [1, 2,}))
  end
end
