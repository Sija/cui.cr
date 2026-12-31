# CUI

Crystal views and bindings for [CUI](https://github.com/yappologistic/CUI), an immediate-mode GUI library. Use the same view in a window and in offscreen tests.

## Installation

1. Add the dependency to your `shard.yml`:

   ```yaml
   dependencies:
     cui:
       github: Sija/cui.cr
   ```

2. Install Git, CMake, a C compiler and platform development headers (X11 and OpenGL on Linux; Xcode command line tools on macOS). Run `shards install`. The postinstall script fetches the source of CUI, at a pinned commit after 1.6.0, and builds a static library. No system CUI installation is required. `shards prune` deletes that source and library, since they are not shards: run `sh lib/cui/tools/build.sh` to get them back.

## Usage

```crystal
require "cui"

count = 0

CUI.run("Counter", width: 360, height: 200) do |frame, window|
  frame.column(pad: 16, gap: 8) do
    frame.heading("Count: #{count}")
    count += 1 if frame.button("Add", variant: :primary)
    window.quit if frame.button("Close")
  end
end
```

Run the window loop on the main thread. CUI redraws by calling your block again. Keep mutable state outside it, or subclass `CUI::View` and implement `render(ui : CUI::Frame)`. Use `frame.render(view, key: item.id)` for repeated views with the same labels. Keys are strings or Int32s. See `examples/counter.cr`, and [the other examples](#examples).

Buttons return activation. Controls such as `checkbox`, `slider`, `select` and `tabs` take a value and return the updated one: assign it back to your model. `input` edits a reusable `CUI::TextBuffer` and returns flags such as `changed?` and `submitted?`. Buffer capacity counts UTF-8 bytes.

```crystal
name = CUI::TextBuffer.new(capacity: 80)
enabled = true

CUI::Context.open(320, 180) do |ctx|
  ctx.frame do |frame|
    frame.input("name", name, placeholder: "Name")
    enabled = frame.checkbox("Enabled", enabled)
  end
  pixels = ctx.pixels # independent RGBA bytes
end
```

Feed input between `ctx.frame` calls. After `ctx.semantics = true`, `ctx.semantics` lists the buttons, checkboxes and text fields of the last frame with their names, states and values. Keep the context on one thread. Frames expire when the block exits. For the few functions that have no method here, pass the current frame to `LibCUI`. Browse the bindings by topic in `src/cui/lib_cui/` or see the ordered index in `src/cui/lib_cui.cr`. Native pointers, callbacks and lifetime management are your responsibility there. The bindings exclude the optional GPU backend and the C `va_list` entry point.

## Widgets

| Topic | Methods of `CUI::Frame` |
| --- | --- |
| Layout | `row`, `column`, `box`, `stack`, `grid`, `scroll`, `split`, `virtual_list`, `spacer`, `gap`, `separator` |
| Text | `text`, `heading`, `label`, `secondary`, `muted`, `code`, `kbd`, `icon`, `link`, `expandable_text`, `measure_text` |
| Buttons | `button`, `icon_button`, `button_group`, `copy_button`, `hold_button`, `confirm_button`, `status_button`, `split_button`, `toggle_group`, `speed_dial`, `swipe_item`, `theme_switcher`, `theme_toggle` |
| Choices | `checkbox`, `switch`, `radio`, `radio_group`, `radio_cards`, `select`, `multi_select`, `segmented`, `chip`, `slider`, `range_slider`, `rating` |
| Fields | `input`, `search`, `textarea`, `number`, `date_picker`, `calendar`, `color_picker`, `tag_input`, `one_time_code`, `password_strength`, `inline_edit`, `money_input`, `shortcut_recorder`, `signature_pad` |
| Dates and dials | `date_range_picker`, `range_calendar`, `time_picker`, `time_dial`, `wheel_picker`, `ruler_slider`, `histogram_slider`, `scrub`, `knob`, `fader`, `level_meter` |
| Files | `dropzone`, `avatar_upload`, `path_bar`, `file_browser`, `file_picker` |
| Navigation | `tabs`, `nav_item`, `nav_section`, `breadcrumb`, `pagination`, `stepper`, `toc`, `tour`, `checklist` |
| Overlays | `dialog`, `sheet`, `menu`, `context_menu`, `popover`, `confirm_popover`, `hover_card`, `tooltip`, `command_palette`, `user_menu` |
| App shell | `title_bar`, `menu_bar`, `toolbar`, `status_bar`, `doc_tabs`, `dockspace`, `inspector`, `prop`, `tab_bar`, `dock` |
| Data | `card`, `expandable_card`, `list_item`, `table`, `data_grid`, `tree`, `tree_table`, `filter_bar`, `accordion`, `reorderable` |
| Charts | `line_chart`, `bar_chart`, `donut_chart`, `sparkline`, `scatter_chart`, `radar_chart`, `candlestick`, `heatmap`, `calendar_heatmap`, `treemap`, `sankey`, `funnel`, `waffle`, `split_bar`, `bar_list`, `activity_rings`, `radial_gauge` |
| Instruments | `dot_chart`, `event_track`, `readout`, `dot_display` |
| Feedback | `toast`, `alert`, `banner`, `progress`, `progress_ring`, `gauge`, `meter`, `pattern_meter`, `spinner`, `status_spinner`, `loader`, `skeleton`, `skeleton_group`, `badge`, `avatar`, `avatar_group`, `metric`, `countdown`, `empty_state`, `timeline_item` |
| Motion | `shimmer_text`, `typewriter`, `text_reveal`, `word_rotate`, `number_roll`, `gradient_text`, `spotlight`, `counter`, `ticker`, `veil` |
| Documents | `markdown`, `code_block`, `code_editor`, `rich_editor`, `diff_view`, `json_view`, `hex_view` |
| Images and media | `load_image`, `create_image`, `update_image`, `destroy_image`, `image`, `image_viewer`, `image_compare`, `cropper`, `carousel`, `card_stack`, `waveform`, `now_playing`, `control_tile` |
| Conversation | `chat_message`, `chat_composer`, `typing_indicator`, `comment`, `reactions`, `emoji_picker`, `voice_note`, `voice_wave`, `voice_session` |
| Assistant | `reasoning`, `tool_call`, `agent_plan`, `agent_status`, `source_list`, `citation`, `context_meter`, `response_actions`, `prompt_suggestions`, `model_picker` |
| Collaboration | `presence`, `presence_pill`, `live_cursors`, `selection_ring`, `selection_bar`, `format_bar`, `canvas_controls`, `result_card` |
| Planning | `kanban`, `week_calendar`, `month_calendar`, `gantt`, `schedule_picker` |
| Canvases | `canvas`, `node_editor`, `board`, `graph_view` |
| Creative | `curve_editor`, `gradient_editor`, `timeline_editor`, `gradient_slider`, `step_slider`, `ratio_slider`, `palette_strip`, `aspect_picker`, `option_action`, `seed_field`, `status_tag` |
| Development | `terminal`, `log_view`, `problems`, `pipeline`, `commit_graph`, `blame`, `coverage`, `test_explorer`, `stack_trace`, `regex_tester`, `flame_graph`, `trace_view`, `keymap` |
| Services | `request_bar`, `response_status`, `api_explorer`, `key_value_editor`, `query_builder`, `waterfall`, `uptime`, `time_histogram`, `feature_flags` |

Options take symbols, such as `variant: :primary`, `icon: :trash2` or `color: :danger`. Sizes are points, `:grow`, `CUI.grow(2)` for a larger share, or `CUI.percent(50)`. Colors are theme tokens or a `CUI::Color`, such as `CUI::Color.parse("#7747ff")`. Run `crystal docs` for every option.

### Choices

`select`, `tabs`, `segmented` and `radio_group` choose an index, an item of a list, or an enum member. `select` and `radio_group` also accept `nil` for "nothing chosen yet".

```crystal
priority = ui.segmented("priority", priority) # an enum: UpNext shows as "Up next"
country = ui.select("country", countries, country, placeholder: "Pick one", &.name)
index = ui.tabs("pages", %w[General Billing], index)
```

### Dialogs and other things that open

Keep a `CUI::Disclosure` for the open state, and call the widget on every frame. Its block runs only while it is on screen.

```crystal
confirm = CUI::Disclosure.new

CUI.run("Projects") do |ui|
  ui.button("Delete") { confirm.open }
  ui.dialog("Delete project?", confirm, description: "This cannot be undone.") do
    ui.dialog_footer do
      ui.button("Cancel") { confirm.close }
      ui.button("Delete", variant: :danger) { confirm.close }
    end
  end
end
```

### Tables

Clicks on the headers update the `CUI::TableSort`, and you sort the rows. The third click on a header clears the sorting (`sort.column` is `nil`), unless you pass `clearable: false`.

```crystal
columns = [
  CUI::Column.new("Name", sortable: true),
  CUI::Column.new("Total", width: 100, align: :end),
]
sort = CUI::TableSort.new(0)

ui.table("orders", columns, sort: sort) do
  orders.each do |order|
    ui.table_row do
      ui.table_cell(order.name)
      ui.table_cell { ui.badge(order.total.to_s, tone: :success) }
    end
  end
end
```

### Widgets with more state

The larger widgets work the same way: they take values and return the updated ones, often in a small struct with what else happened. Views and buffers that change on their own, such as `CUI::NodeView`, `CUI::Tree` and `CUI::TerminalBuffer`, are objects to keep.

```crystal
result = ui.markdown("notes", source)
result.link.try { |url| CUI.open_url(url) }
result.task.try { |task| source = task.apply(source) }

calendar = ui.week_calendar("week", monday, events)
events = calendar.events
```

### Custom drawing

`canvas` reserves an area and paints it with the block, which runs when the frame ends. The result tells how the pointer interacts with it.

```crystal
area = ui.canvas("dot", 20, 20) do |canvas, area|
  canvas.circle({area.x + 10, area.y + 10}, 8, :accent)
end
picked = true if area.clicked
```

### Style

`ui.style` holds the sizes and colors of the theme. Set them for good, or for a block:

```crystal
ui.style.radius_control = 18
ui.style.with(control_md: 28, text_body: 12) { ui.button("Small") }
```

What a widget looks up only when the frame is painted stays as it was outside the block. These are the colors of checkboxes, switches, radio buttons, sliders, charts and canvases, and some sizes of charts.

## Window

`CUI.run` takes the size, theme, accent and more. The block's second argument is the `CUI::Window`, with the title, size, state, file dialogs and screenshots. Save `window.placement` and pass it back as `placement:` to reopen a window where it was.

`backdrop:` asks for a system material behind the window, and `backdrop_opacity:` sets how much of the theme's background covers it. With `custom_title_bar: true` the app draws its own title bar, on Windows and macOS. Not every system has them, so check `window.backdrop` and `window.custom_title_bar?` for what the window got. `examples/backdrop.cr` and `examples/titlebar.cr` show both.

Call `window.quit` to close the window from the block, where Crystal does not allow `break`: CUI also calls the block while the user drags an edge of the window, to redraw it at the new size.

Frames come with input and animations. For a clock, call `ui.redraw_in(1.second)` on every frame. Waiting for the next frame blocks the thread, so other fibers of that thread do not run: do background work in another execution context, publish its result safely and call `window.wake`, the only method allowed outside the window's thread. Crystal has execution contexts by default since 1.21.

```crystal
workers = Fiber::ExecutionContext::Parallel.new("workers", 2)
results = Channel(String).new(8)
report = "Not built yet"

CUI.run("Report") do |ui, window|
  # Calls of `wake` before a frame share it, so take all results.
  loop do
    select
    when built = results.receive
      report = built
    else
      break
    end
  end

  ui.text(report)

  if ui.button("Build")
    workers.spawn do
      results.send(build_report)
      window.wake
    end
  end
end
```

A window cannot change threads, but since 1.21 Crystal can continue a program on another thread after a slow file open or DNS lookup. `require "cui"` prevents that for the main thread, and such calls block the window until they return. How it does so depends on Crystal:

- With `Fiber::ExecutionContext.isolate_main_thread!`, [proposed for 1.23](https://github.com/crystal-lang/crystal/pull/18177), it gives the main fiber a context of its own. This applies to the whole program: `spawn` in the main fiber runs in the default context, on another thread and in parallel with the block. Plain `spawn` is then enough for background work, but share data with those fibers only through a `Channel` or a lock.
- Without it, `spawn` in the main fiber stays on the window's thread and waits with it, so use another context as above. Leave the parallelism of `Fiber::ExecutionContext.default` at 1, or the block can still move, and `CUI.run` raises a `CUI::Error`.

For what CUI does not cover, `window.native_handle` and `window.native_display` give the window to calls of the system.

To ask before closing, set `window.intercept_close = true`, check `window.close_requested?` and call `window.quit` when done.

## Optional block syntax

Use `frame.build` for nested layouts. It runs immediately and returns the last expression. No widgets are retained. The methods are the same ones you call on `frame`, so both styles work together. Prefer explicit receivers when a view defines a helper with the same name as a widget. `select` is a Crystal keyword, so it always needs one: `build` also yields the frame.

```crystal
require "cui"

name = CUI::TextBuffer.new

CUI.run("Profile") do |frame, window|
  frame.build do
    column(pad: 24, gap: 8) do
      label("Name")
      input("name", name)
      button("Clear", disabled: name.empty?) { name.clear }
      tooltip("Clear the name field")
      muted("Press Escape to close")
    end
  end
  window.quit if frame.shortcut?(:escape)
end
```

`button` runs its block on activation and still returns a Boolean. Call `tooltip` or `last_hovered?` immediately after the target widget. `gap(12)` inserts fixed space; `spacer` takes up flexible space. `label`, `secondary` and `muted` use the current theme.

Use `key_pressed?` for a press, `key_down?` for a held key, and `shortcut?(:s, ctrl: true)` for an exact modifier match. Extra modifiers prevent a match. `modifiers` returns the ones that are held, such as for a click that extends a selection, and `focused?("name")` tells whether a control has the keyboard focus. `primary: true` means Command on macOS and Ctrl elsewhere, while `super_key: true` is always Command or the Windows key. `CUI.shortcut_label(:s, primary: true)` takes the same arguments and returns the text to show in a tooltip, menu or command palette: "Ctrl S", or "Cmd S" on macOS. These are raw input queries, not focus-aware command handlers.

## Examples

`examples/` has ports of all the CUI examples. Run one with `crystal run examples/gallery.cr`.

| Example | Shows |
| --- | --- |
| `hello`, `counter`, `todo` | The basics: state, input, lists, dialogs |
| `gallery` | Every widget, a page for each group. The command palette finds each page and component |
| `dashboard`, `finance`, `tracker` | Charts, tables and figures |
| `wysiwyg` | The rich text editor beside its HTML |
| `mail`, `notes`, `assistant`, `settings` | Layouts that adapt to the window |
| `music`, `caffeine`, `mindmap` | Custom drawing and direct manipulation |
| `backdrop`, `titlebar` | Window materials and custom title bars |

## Development

From a checkout, run `shards install` and `sh tools/build.sh` before `crystal spec --order random`. With a desktop session, `-Dwindow_specs` also exercises hidden windows. When a run fails, repeat its order with the seed it prints: `--order <seed>`. Run `crystal run examples/counter.cr` for the interactive example.

Regenerate the bindings and `CUI::Icon` with `crystal run tools/generate.cr`, which needs Clang. On macOS or Linux, `crystal run tools/check_abi.cr` links the declared symbols and compares C sizes, field offsets and constants with Crystal. This checks layout, not the types of parameters or the behavior of every upstream widget.

## Contributing

1. Fork it (<https://github.com/Sija/cui.cr/fork>)
2. Create your feature branch (`git checkout -b my-new-feature`)
3. Commit your changes (`git commit -am 'Add some feature'`)
4. Push to the branch (`git push origin my-new-feature`)
5. Create a new Pull Request

## Contributors

- [Sijawusz Pur Rahnama](https://github.com/Sija) - creator and maintainer
