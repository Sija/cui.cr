# CUI

Crystal views and bindings for [CUI](https://github.com/yappologistic/CUI), an immediate-mode GUI library. Use the same view in a window and in offscreen tests.

## Installation

1. Add the dependency to your `shard.yml`:

   ```yaml
   dependencies:
     cui:
       github: Sija/cui.cr
   ```

2. Install Git, CMake, a C compiler and platform development headers (X11 and OpenGL on Linux; Xcode command line tools on macOS). Run `shards install`. The postinstall script fetches the pinned CUI 1.6.0 source and builds a static library. No system CUI installation is required.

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

Run the window loop on the main thread. CUI redraws by calling your block again. Keep mutable state outside it, or subclass `CUI::View` and implement `render(ui : CUI::Frame)`. Use `frame.render(view, key: item.id)` for repeated views with the same labels. Keys are strings or Int32s. See `examples/counter.cr`.

Buttons return activation. Assign the return values of `checkbox`, `switch`, `slider`, `radio` and `select` back to your model. `input` edits a reusable `CUI::TextBuffer` and returns flags such as `changed?` and `submitted?`. Buffer capacity counts UTF-8 bytes.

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

Feed input between `ctx.frame` calls. Keep the context on one thread. Frames expire when the block exits. To use lower-level widgets, pass the current frame to `LibCUI` functions. Browse the bindings by topic in `src/cui/lib_cui/` or see the ordered index in `src/cui/lib_cui.cr`. Native pointers, callbacks and lifetime management are your responsibility there. The bindings exclude the optional GPU backend and the C `va_list` entry point.

## Development

From a checkout, run `shards install` and `sh tools/build.sh` before `crystal spec`. With a desktop session, `crystal spec -Dwindow_specs` also exercises hidden windows. Run `crystal run examples/counter.cr` for the interactive example.

Regenerate bindings with `python3 tools/generate.py lib/cui-native` using Clang. On macOS or Linux, `python3 tools/check_abi.py` links the declared symbols and compares C sizes and field offsets with Crystal. This checks layout, not the behavior of every upstream widget.

## Contributing

1. Fork it (<https://github.com/Sija/cui.cr/fork>)
2. Create your feature branch (`git checkout -b my-new-feature`)
3. Commit your changes (`git commit -am 'Add some feature'`)
4. Push to the branch (`git push origin my-new-feature`)
5. Create a new Pull Request

## Contributors

- [Sijawusz Pur Rahnama](https://github.com/Sija) - creator and maintainer
