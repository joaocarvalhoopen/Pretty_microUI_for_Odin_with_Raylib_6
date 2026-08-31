# Pretty microUI for Odin with Raylib 6
A expanded more prettier version of microUI.

## Description
A heavily expanded, single-file immediate-mode UI library for Odin on Linux. The core, Raylib 6.0 renderer, input translation, themes, Linux font discovery, widgets, plot, and syntax-aware code editor all live in:

```text
microui/microui.odin
```

Note: This prettier version should be truouth tested before usage.
This is a prettier version made with chatgpt on the browser when given the microUI present on the lib that comes with dev_odin_2026.07a and the example from example list made by Jeroen.

![./images/microUI_prettier.png](./images/microUI_prettier.png)

## Highlights

- Direct `vendor:raylib` Raylib 6.0 rendering and input
- Rounded rectangles, borders, shadows, clipping, textures, and vector icons
- Midnight and Light themes with a semantic color palette
- Automatic Omarchy/Arch and general Linux font discovery
- Body, heading, small, monospace, and icon font roles
- DPI/UI scaling
- Windows, panels, popups, scrolling, columns, rows, and tree nodes
- Reliable captured-drag sliders, buttons, checkbox, toggle, radio, number drag, textbox, tabs, combo, list, knob, badges, callouts, spinner, progress bar, images, and more
- Interactive line/area plot and sparklines
- Multiline code editor for C, C++, Odin, and Python
- UTF-8 caret movement, selection, clipboard, indentation, line numbers, scrolling, syntax highlighting, and lexical completion
- Caller-owned state and fixed command storage

## Documentation

Read [DOCUMENTATION.md](DOCUMENTATION.md) for:

- complete architecture;
- Raylib 6 integration patterns;
- every type and configuration constant;
- examples for every widget family;
- plot and editor guides;
- complete procedure reference, including parameters and internal helpers.

## Requirements

- Linux / MacOs
- a current Odin compiler with `vendor:raylib` Raylib 6 bindings
- OpenGL support required by Raylib

The project does not bundle font files.
If needed, the JetBrainsMono font can be downloaded [at this link](https://www.jetbrains.com/lp/mono/#how-to-install), and following the instructions.
On Linux it tries installed JetBrainsMono Nerd Font paths first on Omarchy/Arch, then JetBrains Mono, Noto, DejaVu, and Liberation.
On MacOs it tries installed JetBrainsMono Nerd Font paths first on ~/Library/Fonts then on /Library/Fonts, then Barlow.
Raylib's built-in font is the final fallback.

## Project layout

```text
.
├── microui/
│   └── microui.odin
├── demo.odin
├── DOCUMENTATION.md
├── README.md
├── Makefile
└── LICENSE
```

## Build and run

```bash
make
```

or:

```bash
odin run . -debug
```

Compiler check only:

```bash
make check
```

Optimized build:

```bash
make build
```

## Minimal application

```odin
package main

import rl "vendor:raylib"
import mu "microui"

main :: proc() {
    rl.SetConfigFlags({.WINDOW_RESIZABLE, .VSYNC_HINT, .MSAA_4X_HINT})
    rl.InitWindow(1280, 720, "Pretty microUI")
    defer rl.CloseWindow()

    ctx: mu.Context
    mu.init_raylib(&ctx)
    defer mu.shutdown_raylib(&ctx)

    enabled := true
    gain: mu.Real = 0.5

    for !rl.WindowShouldClose() {
        mu.frame_begin(&ctx)

        if mu.window(&ctx, "Controls", {30, 30, 480, 360}) {
            mu.layout_row(&ctx, {-1}, 38)
            mu.heading(&ctx, "Odin + Raylib 6")

            mu.layout_row(&ctx, {-1}, 30)
            _ = mu.toggle(&ctx, "Enabled", &enabled)

            mu.layout_row(&ctx, {90, -1}, 30)
            mu.label(&ctx, "Gain")
            _ = mu.slider(&ctx, &gain, 0, 1, 0.01, "%.2f")
        }

        mu.frame_end(&ctx, {8, 12, 18, 255})
    }
}
```

## Raylib lifecycle

`frame_begin` polls Raylib input and starts the microUI frame. `frame_end` finishes the core frame and owns `rl.BeginDrawing`, background clearing, UI rendering, and `rl.EndDrawing`.

When your game or tool already owns the Raylib drawing pass, use manual rendering:

```odin
mu.raylib_poll_input(&ctx)
mu.begin(&ctx)
build_ui(&ctx)
mu.end(&ctx)

rl.BeginDrawing()
rl.ClearBackground(rl.BLACK)
draw_scene()
mu.render_raylib(&ctx)
rl.EndDrawing()
```

Draw the UI after the scene and outside `BeginMode3D`.

## Configuration

```odin
config := mu.default_raylib_config()
config.ui_scale = 1.25
config.font_size = 18
config.heading_size = 24
mu.init_raylib(&ctx, config)
```

Themes:

```odin
mu.apply_theme(&ctx, .MIDNIGHT)
mu.apply_theme(&ctx, .LIGHT)
```

Custom fonts:

```odin
_ = mu.load_font_role(&ctx, .BODY, "/path/to/Inter-Regular.ttf", 17)
_ = mu.load_font_role(&ctx, .MONO, "/path/to/JetBrainsMono-Regular.ttf", 16, 0)
```

## Plot

```odin
options := mu.default_plot_options()
options.grid_lines = 5
options.show_fill = true

mu.layout_row(&ctx, {-1}, 260)
index, value := mu.plot(&ctx, "Signal", samples[:], options)
_ = index
_ = value
```

## Code editor

```odin
buffer: [256 * 1024]u8
editor: mu.Code_Editor
mu.code_editor_init(&editor, buffer[:], source, .ODIN)

completion_words := [?]string{"application_state", "render_dashboard"}
mu.code_editor_set_completion_dictionary(&editor, completion_words[:])

// In a window:
mu.layout_row(&ctx, {-1}, -1)
if .CHANGE in mu.code_editor(&ctx, &editor) {
    source_view := mu.code_editor_text(&editor)
    _ = source_view
}
```

Completion combines language vocabularies, identifiers found in the document, and the supplied dictionary. It is lexical rather than compiler/LSP semantic completion.

## Important ownership rules

- Widget values and selections belong to the application.
- Textboxes and the editor use caller-owned buffers.
- Plot data and textures belong to the application.
- The library owns fonts successfully loaded through `load_font_role`; release them with `shutdown_raylib`.
- Call `shutdown_raylib` before `CloseWindow` destroys the Raylib/OpenGL context.
- Keep every begin/end scope balanced.

## License

MIT. Original microUI lineage and attribution are retained in the source and `LICENSE`.

## Have fun
Best regards, <br>
Joao Carvalho
