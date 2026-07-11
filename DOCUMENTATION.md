# Pretty microUI for Odin and Raylib 6.0 - Complete Documentation

This document describes the **fix3** single-file edition of Pretty microUI. It covers the architecture, lifecycle, types, widgets, plotting, code editor, Linux fonts, Raylib 6.0 integration, custom-backend integration, and every procedure defined in `microui/microui.odin`.

> **Scope and stability:** Functions marked **Recommended public API** are intended for normal applications. **Advanced API** functions are useful for custom renderers, input adapters, and custom widgets. **Internal implementation detail** functions are documented for completeness but can change without compatibility guarantees.

## Table of contents

1. [Project goals](#project-goals)
2. [Project layout](#project-layout)
3. [Architecture](#architecture)
4. [Immediate-mode lifecycle](#immediate-mode-lifecycle)
5. [State ownership](#state-ownership)
6. [IDs and identity](#ids-and-identity)
7. [Layout system](#layout-system)
8. [Windows, panels, popups, and scrolling](#windows-panels-popups-and-scrolling)
9. [Themes, style, colors, and scaling](#themes-style-colors-and-scaling)
10. [Fonts on Linux and Omarchy](#fonts-on-linux-and-omarchy)
11. [Raylib 6.0 integration](#raylib-60-integration)
12. [Widgets](#widgets)
13. [Plot widget](#plot-widget)
14. [Code editor](#code-editor)
15. [Custom renderer or non-Raylib backend](#custom-renderer-or-non-raylib-backend)
16. [Type reference](#type-reference)
17. [Configuration constants](#configuration-constants)
18. [Complete function reference](#complete-function-reference)
19. [Practical limitations](#practical-limitations)

## Project goals

Pretty microUI keeps the small and predictable character of rxi-style immediate-mode UI while making it suitable for modern Odin tools on Linux:

- one library source file;
- direct use of Odin's `vendor:raylib` Raylib 6 bindings;
- no generated bitmap atlas;
- rounded vector rendering and vector icons;
- semantic themes and font roles;
- caller-owned widget state;
- fixed-capacity command and retained-state storage in `Context`;
- plot and sparkline widgets;
- multiline source editor with syntax highlighting and lexical completion;
- an optional backend-independent core for custom rendering or input.

## Project layout

```text
microui_pretty_raylib6_documented/
├── microui/
│   └── microui.odin      # complete library: core + renderer + widgets + editor
├── demo.odin             # gallery, plot, and code-editor example
├── DOCUMENTATION.md      # this complete reference
├── README.md             # installation and quick-start guide
├── Makefile
└── LICENSE
```

Import the local package with:

```odin
import mu "microui"
```

## Architecture

### 1. Application layer

The application owns durable state: selected indices, Boolean values, scalar values, plot sample arrays, textures, and the `Code_Editor` backing buffer. Every frame it calls widget procedures with pointers to that state.

### 2. Immediate-mode control layer

Widgets are procedures. A widget:

1. obtains a stable `Id`;
2. consumes a rectangle from the current layout;
3. updates hover/focus state from the current input snapshot;
4. mutates caller state when an interaction occurs;
5. emits drawing commands into the context command buffer;
6. returns `Result_Set` flags such as `.SUBMIT` or `.CHANGE`.

Widgets are reconstructed every frame. This keeps control flow visible in application code and avoids a retained widget-object tree.

### 3. Layout and container layer

`Layout` records are stored on a stack. Rows define item widths and heights; widgets call `layout_next` to consume rectangles. Windows, panels, columns, tree nodes, and popups push additional layout, ID, container, or clip scopes.

Root windows retain only the state that must survive frames: position, size, open state, scroll position, z-index, and content size. The retained container pool is fixed-capacity and uses frame age to recycle inactive slots.

### 4. Command-generation layer

The library does not call Raylib while ordinary widgets are being declared. Instead, it serializes typed commands into `Context.command_list`, a fixed byte stack. Commands include:

- clip changes;
- filled or outlined rectangles;
- text;
- vector icons;
- lines;
- circles;
- triangles;
- textures;
- jump commands used internally to reorder root windows by z-index.

Text bytes are copied directly after `Command_Text`, including a trailing NUL, so the Raylib renderer can pass text to `DrawTextEx` without allocating one C string for every draw call.

### 5. Root ordering

Each root window produces a command substream. At `end`, root containers are sorted by z-index and internal jump commands are linked so iteration visits the backmost root first and the frontmost root last. This gives movable overlapping windows without rebuilding or copying their command ranges.

### 6. Raylib backend

The Raylib backend has three responsibilities:

- `raylib_poll_input` converts Raylib events into backend-independent microUI input;
- `render_raylib` translates command variants into Raylib drawing calls;
- font functions maintain named `Font_Role` records and own loaded `rl.Font` resources.

The convenience procedures `frame_begin` and `frame_end` combine these responsibilities with the core `begin`/`end` lifecycle.

### 7. Extended modules in the same file

The plot uses the same command API as ordinary widgets. The code editor has retained `Code_Editor` state owned by the caller, but all editor drawing and interaction is immediate and uses the same focus, clipping, layout, font, and command systems.

## Immediate-mode lifecycle

The simplest lifecycle is:

```odin
mu.frame_begin(&ctx)
// declare windows and widgets
mu.frame_end(&ctx, background)
```

Internally:

```text
frame_begin
├── raylib_poll_input
└── begin
    ├── reset command/root lists
    ├── resolve previous hover root
    ├── calculate mouse delta
    └── advance frame index

application emits UI
└── widgets update state and append commands

frame_end
├── end
│   ├── validate balanced stacks
│   ├── apply wheel scrolling
│   ├── resolve focus
│   ├── update z-order
│   ├── clear transient input
│   ├── sort roots
│   └── link root jump commands
├── rl.BeginDrawing
├── rl.ClearBackground
├── render_raylib
└── rl.EndDrawing
```

All successful `begin_*` calls must be paired with their `end_*` call. Scoped helpers (`window`, `popup`, `treenode`, and `layout_column`) use Odin deferred attributes to make the common `if` form safe.

## State ownership

### Application-owned

- Boolean and numeric widget values;
- textbox bytes and active length;
- selected list/combo/tab/radio indices;
- plot arrays;
- textures;
- `Code_Editor` and its byte buffer;
- completion dictionary memory;
- application models and commands.

### Context-owned

- current and previous input state;
- hover/focus IDs;
- command bytes;
- layout/container/clip/ID stacks;
- window and tree expansion pools;
- Raylib font resources loaded by the library;
- semantic style and colors.

### Important lifetime rule

Pointers passed as widget identity—such as `^bool`, `^Real`, or textbox storage—must remain stable while the widget is expected to preserve interaction identity. Avoid passing a pointer to memory that moves between frames.

## IDs and identity

IDs are 32-bit FNV-1a hashes. The current ID-stack top seeds the next hash, producing hierarchical identities.

Use visible stable labels when they are unique:

```odin
if .SUBMIT in mu.button(&ctx, "Save") {
    save_document()
}
```

Use `push_id` when the same visible label appears repeatedly:

```odin
for item, index in items {
    mu.push_id(&ctx, uintptr(index))
    if .SUBMIT in mu.button(&ctx, "Open") {
        open_item(index)
    }
    mu.pop_id(&ctx)
}
```

Some controls deliberately derive IDs from state pointers (`checkbox`, `slider`, `knob`, `toggle`) so labels can change without losing capture. `icon_button` uses `id_label` because its visible content is only an icon.

## Layout system

### Rows

```odin
mu.layout_row(&ctx, {120, -1}, 30)
mu.label(&ctx, "Name")
_ = mu.textbox(&ctx, buffer[:], &length)
```

Width rules:

- positive width: exact pixels;
- zero width: style default;
- negative width: fill remaining row width after applying the negative offset;
- `-1` is the usual fill-the-rest value.

Height rules:

- positive height: exact pixels;
- zero: style default height plus padding;
- negative: fill remaining container height.

A row cycles when all row items have been consumed. Calling `layout_row` starts a new row immediately.

### Columns

Manual form:

```odin
mu.layout_begin_column(&ctx)
mu.layout_row(&ctx, {-1}, 28)
mu.label(&ctx, "Inside column")
mu.layout_end_column(&ctx)
```

Scoped form:

```odin
if mu.layout_column(&ctx) {
    mu.layout_row(&ctx, {-1}, 28)
    mu.label(&ctx, "Inside column")
}
```

### Exact placement

`layout_set_next` overrides one rectangle. With `relative = true`, the rectangle is relative to the active layout body; with `false`, it is absolute screen space. Use this sparingly because it bypasses normal row flow.

## Windows, panels, popups, and scrolling

### Window

```odin
if mu.window(&ctx, "Inspector", {30, 30, 500, 600}) {
    mu.layout_row(&ctx, {-1}, 30)
    mu.heading(&ctx, "Inspector")
}
```

The title is both the visible title and stable ID. Default windows have a title bar, close button, resize handle, scrolling, frame, and shadow.

Common options:

```odin
mu.Options{.NO_CLOSE, .NO_RESIZE}
mu.Options{.NO_TITLE, .AUTO_SIZE}
mu.Options{.NO_SCROLL}
```

### Panel

A panel consumes the next layout rectangle and creates a clipped child container:

```odin
mu.layout_row(&ctx, {-1}, 240)
mu.begin_panel(&ctx, "Properties")
mu.layout_row(&ctx, {-1}, 28)
mu.label(&ctx, "Panel contents")
mu.end_panel(&ctx)
```

### Popup

```odin
if .SUBMIT in mu.button(&ctx, "Actions") {
    mu.open_popup(&ctx, "actions-popup")
}

if mu.popup(&ctx, "actions-popup") {
    mu.layout_row(&ctx, {180}, 28)
    _ = mu.button(&ctx, "Rename")
    _ = mu.button(&ctx, "Delete")
}
```

A popup opens at the current pointer, auto-sizes, has no title/resize/scroll, and closes when clicking another root.

### Scrolling

Content size is measured from layout extents. Scrollbars appear when content exceeds the body. Wheel input is assigned to the container under the pointer. `.NO_SCROLL` disables this behavior.

## Themes, style, colors, and scaling

### Presets

```odin
mu.apply_theme(&ctx, .MIDNIGHT)
mu.apply_theme(&ctx, .LIGHT)
```

Theme application resets the semantic style palette and dimensions, preserves the body font handle, then reapplies the current `ui_scale`.

### Scaling

```odin
mu.set_ui_scale(&ctx, 1.25)
```

The scale is clamped to `0.65 ... 3.0`. It affects control dimensions and decoration. Font sizes are separate values stored in the font roles; initialize them through `Raylib_Config`, reload system fonts after changing scale, or call `set_font_size` explicitly.

### Custom style

The active style is writable:

```odin
ctx.style.corner_radius = 14
ctx.style.control_radius = 9
ctx.style.colors[.ACCENT] = {124, 58, 237, 255}
ctx.style.colors[.ACCENT_HOVER] = {139, 92, 246, 255}
```

`Color_Type` is semantic. Widgets select roles such as `.BUTTON`, `.BASE`, `.ACCENT`, `.CODE_STRING`, and `.PLOT_GRID` instead of embedding colors.

## Fonts on Linux and Omarchy

There is no single font file guaranteed on every Linux distribution. The library therefore follows an ordered fallback strategy and retains Raylib's built-in font whenever no file loads.

`init_raylib` automatically calls `load_linux_system_fonts`. The search prioritizes:

1. JetBrainsMono Nerd Font Proportional and Mono variants commonly installed by Omarchy/Arch;
2. JetBrains Mono;
3. Noto Sans / Noto Sans Mono;
4. DejaVu Sans / DejaVu Sans Mono;
5. Liberation Sans / Liberation Mono;
6. Raylib's built-in default font.

Named roles:

| Role | Intended use |
|---|---|
| `.BODY` | labels and ordinary controls |
| `.HEADING` | section and window content headings |
| `.SMALL` | muted labels, plot labels, status text |
| `.MONO` | source editor and code-like data |
| `.ICON` | reserved role; current built-in icons are vector primitives |

Override roles explicitly:

```odin
_ = mu.load_font_role(&ctx, .BODY, "/home/me/.local/share/fonts/Inter-Regular.ttf", 17)
_ = mu.load_font_role(&ctx, .HEADING, "/home/me/.local/share/fonts/Inter-SemiBold.ttf", 22)
_ = mu.load_font_role(&ctx, .MONO, "/home/me/.local/share/fonts/JetBrainsMono-Regular.ttf", 16, 0)
```

The library owns fonts loaded by `load_font_role`; `shutdown_raylib` unloads them. Do not unload those `rl.Font` values yourself.

## Raylib 6.0 integration

This section explains both the convenience lifecycle and manual integration with an existing Raylib application.

### 1. Import and initialize Raylib first

Raylib must have an initialized window/OpenGL context before the library requests `GetFontDefault` or loads font textures.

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

    for !rl.WindowShouldClose() {
        mu.frame_begin(&ctx)

        if mu.window(&ctx, "Hello", {30, 30, 480, 320}) {
            mu.layout_row(&ctx, {-1}, 36)
            mu.heading(&ctx, "Odin + Raylib 6")
            mu.layout_row(&ctx, {-1}, 28)
            mu.label(&ctx, "Renderer and input are integrated.")
        }

        mu.frame_end(&ctx, {8, 12, 18, 255})
    }
}
```

Initialization order:

```text
SetConfigFlags (optional)
InitWindow
init_raylib
main loop
shutdown_raylib
CloseWindow
```

With Odin `defer`, declare `defer rl.CloseWindow()` before `defer mu.shutdown_raylib(&ctx)` only if the execution order keeps font unloading before the OpenGL context closes. In the example above, `shutdown_raylib` is registered later, so it runs first.

### 2. Configure font sizes and scaling

Use the constructor so omitted fields retain intended values:

```odin
config := mu.default_raylib_config()
config.font_size = 18
config.heading_size = 24
config.mono_size = 16
config.small_size = 13
config.font_spacing = 0.5
config.ui_scale = 1.25
mu.init_raylib(&ctx, config)
```

`init_raylib(&ctx)` is equivalent to using the default configuration.

### 3. What `frame_begin` does

`frame_begin` calls:

```odin
mu.raylib_poll_input(ctx)
mu.begin(ctx)
```

The input translator maps:

- left/right/middle mouse buttons;
- pointer position;
- two-axis wheel motion;
- Shift, Control, Alt;
- Backspace, Delete, Enter, Tab, Escape, Space;
- arrows, Home, End, Page Up, Page Down;
- A, X, C, V, Z, Y, F logical shortcut keys;
- Raylib key-repeat events;
- all queued character code points from `GetCharPressed`, encoded as UTF-8.

Because input is snapshotted once per UI frame, call `frame_begin` exactly once before declaring widgets.

### 4. What `frame_end` does

`frame_end` owns the complete Raylib draw pass:

```odin
mu.end(ctx)
rl.BeginDrawing()
rl.ClearBackground(...)
mu.render_raylib(ctx)
rl.EndDrawing()
```

Therefore, do **not** surround `frame_end` with another `BeginDrawing`/`EndDrawing` pair.

### 5. Manual render order for games, 2D scenes, and 3D scenes

When an application already owns the drawing pass, use the lower-level sequence:

```odin
mu.raylib_poll_input(&ctx)
mu.begin(&ctx)

// Declare UI here.
if mu.window(&ctx, "Overlay", {20, 20, 360, 240}, {.NO_CLOSE}) {
    mu.layout_row(&ctx, {-1}, 28)
    mu.label(&ctx, "Rendered after the world")
}

mu.end(&ctx)

rl.BeginDrawing()
rl.ClearBackground(rl.BLACK)

// Draw game/scene first.
draw_world()
draw_debug_geometry()

// Draw UI last so it appears above the scene.
mu.render_raylib(&ctx)
rl.EndDrawing()
```

For a 3D scene:

```odin
rl.BeginDrawing()
rl.ClearBackground(rl.BLACK)
rl.BeginMode3D(camera)
draw_3d_world()
rl.EndMode3D()
mu.render_raylib(&ctx)
rl.EndDrawing()
```

`render_raylib` must run outside `BeginMode3D`, because UI coordinates are 2D screen pixels.

### 6. Mixing custom Raylib drawing with UI commands

There are two valid strategies:

**Draw before/after the entire UI:** use manual rendering and place your Raylib calls before or after `render_raylib`.

**Embed a texture inside UI layout:** render content to `rl.RenderTexture2D`, then display its texture using `image_widget` or `draw_image`.

```odin
mu.layout_row(&ctx, {-1}, 260)
mu.image_widget(&ctx, preview.texture, preserve_aspect = true)
```

Raylib render textures are vertically flipped when sampled in the conventional OpenGL path. Supply a negative source height with low-level `draw_image` when required:

```odin
r := mu.layout_next(&ctx)
source := rl.Rectangle{0, 0, f32(preview.texture.width), -f32(preview.texture.height)}
dest := rl.Rectangle{f32(r.x), f32(r.y), f32(r.w), f32(r.h)}
mu.draw_image(&ctx, preview.texture, source, dest)
```

### 7. Resizable windows

The UI uses current pixel coordinates from Raylib each frame. Root windows retain their own rectangles; resizing the OS window does not automatically reposition them. Use `rl.GetScreenWidth()` and `rl.GetScreenHeight()` to compute responsive rectangles or set `Container.rect` deliberately.

For DPI-aware applications, choose an application scale and call `set_ui_scale`. When changing the scale after font initialization, update/reload role sizes too:

```odin
mu.set_ui_scale(&ctx, scale)
mu.set_font_size(&ctx, .BODY, 17*scale)
mu.set_font_size(&ctx, .HEADING, 22*scale)
mu.set_font_size(&ctx, .SMALL, 13*scale)
mu.set_font_size(&ctx, .MONO, 16*scale, 0)
```

Alternatively update `ctx.raylib_config.ui_scale` and call `load_linux_system_fonts` again, which replaces owned role fonts safely.

### 8. Clipboard behavior

`init_raylib` installs clipboard callbacks using `rl.SetClipboardText` and `rl.GetClipboardText`. The single-line textbox and code editor use those callbacks for Ctrl+C/X/V. The returned clipboard string is consumed during the current call; application code should clone it if it needs to keep it independently.

### 9. Text and font rendering

`draw_text` records a `Font` handle, UTF-8 bytes, position, and semantic color. `render_raylib` calls `rl.DrawTextEx`. Measurement uses `rl.MeasureTextEx` through `raylib_text_width`.

Use a stable named role rather than storing raw `Font_Info` pointers yourself:

```odin
font := mu.font_from_role(&ctx, .MONO)
mu.draw_text(&ctx, font, "0xDEADBEEF", {20, 20}, ctx.style.colors[.TEXT])
```

### 10. Scissor/clipping behavior

`Command_Clip` maps to `rl.BeginScissorMode`/`rl.EndScissorMode`. The renderer closes an active scissor before changing rectangles and guarantees it is closed at the end. If you manually call `render_raylib`, avoid leaving your own scissor mode active across the call.

### 11. Textures

`image_widget` and `draw_image` do not own textures. The application must keep textures valid through rendering and unload them after the UI is no longer using them.

```odin
texture := rl.LoadTexture("logo.png")
defer rl.UnloadTexture(texture)
```

### 12. Multiple UI contexts

Multiple `Context` values are possible. Each context owns separate input, windows, command bytes, and loaded fonts. Polling the same Raylib input into multiple contexts may cause both to react. For docked tools, usually keep one context; for isolated render targets, feed input only to the active context.

### 13. Error handling and resource cleanup

- Check the Boolean return from `load_font_role`.
- Always call `shutdown_raylib` before closing the Raylib window/context.
- Keep command/pool capacities large enough for the frame; capacity violations use assertions.
- Keep begin/end stacks balanced.
- Keep textures alive until after `render_raylib`.

### 14. Recommended complete Raylib loop

```odin
for !rl.WindowShouldClose() {
    free_all(context.temp_allocator)

    update_application()

    mu.frame_begin(&ctx)
    draw_application_ui(&ctx)
    mu.frame_end(&ctx, background)
}
```

The demo uses this arrangement and updates animated plot data before `frame_begin`.

## Widgets

Every widget consumes the next layout rectangle unless its name ends in `_raw` or it is a low-level drawing function.

### Result flags

```odin
res := mu.button(&ctx, "Compile")
if .SUBMIT in res {
    compile_project()
}
```

- `.SUBMIT`: a discrete action was activated;
- `.CHANGE`: caller-owned data changed;
- `.ACTIVE`: a collapsible scope is open/active.

### Text and structure

```odin
mu.heading(&ctx, "Settings")
mu.muted_label(&ctx, "Changes are applied immediately")
mu.separator(&ctx, "Rendering")
mu.label(&ctx, "Ordinary label")
mu.text(&ctx, "A longer paragraph which wraps to the available width.")
mu.spacer(&ctx)
```

### Buttons and Boolean controls

```odin
_ = mu.button(&ctx, "Save", .CHECK)
_ = mu.icon_button(&ctx, "play-command", .PLAY, accent = true)
_ = mu.checkbox(&ctx, "Show grid", &show_grid)
_ = mu.toggle(&ctx, "Live updates", &live_updates)

if .SUBMIT in mu.radio_button(&ctx, "High quality", quality == 2) {
    quality = 2
}
```

### Textbox

```odin
name_buffer: [256]u8
name_length := 0

mu.layout_row(&ctx, {-1}, 30)
result := mu.textbox(&ctx, name_buffer[:], &name_length)
if .CHANGE in result {
    name := string(name_buffer[:name_length])
    _ = name
}
```

The buffer is not NUL-terminated by contract. Use `textlen` to create a string view.

### Slider and number drag

```odin
exposure: mu.Real = 1
mu.layout_row(&ctx, {-1}, 30)
_ = mu.slider(&ctx, &exposure, 0, 4, 0.01, "%.2f")

mu.layout_row(&ctx, {-1}, 30)
_ = mu.number(&ctx, &exposure, 0.01, "%.2f")
```

- slider: horizontal absolute positioning;
- number: horizontal relative dragging;
- Shift-click: numeric textbox mode;
- `step == 0` on slider: continuous;
- slider capture continues while dragging outside its rectangle.

### Selection widgets

```odin
_ = mu.list_box(&ctx, "files", file_names, &selected_file)
_ = mu.combo_box(&ctx, "mode", mode_names, &selected_mode)
_ = mu.tab_bar(&ctx, tab_names, &active_tab)
_ = mu.selectable(&ctx, "Row", selected)
```

`list_box` currently lays rows from the top and clips them; it does not maintain an independent list scroll offset. Put it in a scrolling panel/window or implement virtualized rows for very large data sets.

### Status and display widgets

```odin
mu.progress_bar(&ctx, fraction)
mu.badge(&ctx, "CONNECTED", .SUCCESS)
mu.callout(&ctx, "Compilation succeeded", .CHECK, .SUCCESS)
mu.spinner(&ctx)
mu.sparkline(&ctx, samples)
```

### Images

```odin
mu.layout_row(&ctx, {-1}, 220)
mu.image_widget(&ctx, texture, preserve_aspect = true)
```

## Plot widget

### Basic use

```odin
mu.layout_row(&ctx, {-1}, 260)
hovered_index, hovered_value := mu.plot(&ctx, "Signal", samples[:])
if hovered_index >= 0 {
    // Use hovered_value in an inspector.
}
```

### Options

```odin
options := mu.default_plot_options()
options.show_grid = true
options.show_fill = true
options.show_points = false
options.show_tooltip = true
options.grid_lines = 5
options.line_thickness = 2.25
options.line_color = {52, 211, 153, 255}
options.fill_color = {52, 211, 153, 40}

_, _ = mu.plot(&ctx, "Amplitude", samples[:], options)
```

For a fixed y range:

```odin
options.auto_range = false
options.min_value = -1
options.max_value = 1
```

If `auto_range` is true or `min_value == max_value`, the widget calculates range from samples and adds an 8% margin. Transparent (`a == 0`) custom line/fill colors select theme defaults.

Samples are evenly distributed across x. The returned hover index is nearest to the pointer x coordinate.

## Code editor

### Create editor state

```odin
buffer: [256 * 1024]u8
editor: mu.Code_Editor

mu.code_editor_init(&editor, buffer[:], source, .ODIN)
```

The editor does not allocate storage for source text. Capacity is the length of `backing_buffer`. Initial text, replacement text, clipboard text, and typed insertions are limited by that capacity. Low-level insertion currently copies as many bytes as fit, so applications should choose a sufficiently large buffer and monitor `editor.length`.

### Draw the editor

```odin
mu.layout_row(&ctx, {-1}, -1)
result := mu.code_editor(&ctx, &editor)
if .CHANGE in result {
    current_source := mu.code_editor_text(&editor)
    _ = current_source
}
```

### Language selection

```odin
editor.language = .C
editor.language = .CPP
editor.language = .ODIN
editor.language = .PYTHON
```

Highlighting is a lightweight lexer. It recognizes comments, strings, numbers, preprocessor-like forms, keywords, known types, builtins, and likely function identifiers. It is designed for embedded tooling, not compiler-grade parsing.

### Completion

```odin
completion_words := [?]string{
    "application_state",
    "render_dashboard",
    "compile_project",
}
mu.code_editor_set_completion_dictionary(&editor, completion_words[:])
```

Completion sources:

1. language keywords;
2. known language types;
3. known language builtins;
4. identifiers scanned from the current document;
5. application-provided dictionary.

Completion is lexical, not semantic. It does not query Odin's compiler, clangd, pylsp, or an LSP server. An application can rebuild the dictionary from an external service.

### Editor fields commonly customized

```odin
editor.show_line_numbers = true
editor.read_only = false
editor.tab_width = 4
```

### Keyboard controls

| Input | Action |
|---|---|
| Arrow keys | Move by code point/line |
| Ctrl+Left / Ctrl+Right | Move by identifier boundary |
| Shift + navigation | Extend selection |
| Home / End | Start/end of current line |
| Page Up / Page Down | Move by visible page |
| Ctrl+A | Select all |
| Ctrl+C / Ctrl+X / Ctrl+V | Clipboard copy/cut/paste |
| Backspace / Delete | Delete selection, code point, or Ctrl-word |
| Enter | Insert newline with inherited indentation |
| Tab | Insert configured spaces |
| Ctrl+Space | Rebuild/open completion |
| Up / Down in completion | Change selected completion |
| Tab / Enter in completion | Accept completion |
| Escape | Close completion |

### UTF-8 behavior

Caret left/right movement respects UTF-8 leading/continuation bytes. Identifier classification and syntax vocabularies are ASCII-oriented; non-ASCII text remains editable and renderable but is not treated as an identifier for completion/highlighting.

## Custom renderer or non-Raylib backend

Although this edition includes Raylib directly, the core remains separable.

### Initialize the core

```odin
mu.init(&ctx, set_clipboard, get_clipboard, user_data)
ctx.text_width = my_text_width
ctx.text_height = my_text_height
ctx.style.font = my_body_font_handle
```

### Feed input

Call `input_mouse_move`, `input_mouse_down`, `input_mouse_up`, `input_scroll`, `input_key_down`, `input_key_up`, and `input_text` from the platform backend.

### Build a frame

```odin
mu.begin(&ctx)
build_ui(&ctx)
mu.end(&ctx)
```

### Render commands

```odin
command: ^mu.Command
for variant in mu.next_command_iterator(&ctx, &command) {
    switch cmd in variant {
    case ^mu.Command_Clip:
        // Set scissor.
    case ^mu.Command_Rect:
        // Draw fill or outline.
    case ^mu.Command_Text:
        // Draw cmd.str with cmd.font.
    case ^mu.Command_Icon:
        // Draw icon.
    case ^mu.Command_Line:
    case ^mu.Command_Circle:
    case ^mu.Command_Triangle:
    case ^mu.Command_Image:
    case ^mu.Command_Jump:
        // Jump commands are consumed by the iterator and should be unreachable.
    }
}
```

`Command_Image` contains `rl.Texture2D`, so a fully Raylib-free fork must replace that field/type and the corresponding drawing API.

## Type reference

### Primitive and geometry types

```odin
Id    :: distinct u32
Real  :: f32
Font  :: distinct rawptr
Vec2  :: distinct [2]i32
Rect  :: struct { x, y, w, h: i32 }
Color :: struct { r, g, b, a: u8 }
```

- `Rect` uses top-left origin and pixel dimensions.
- `Color` is straight 8-bit RGBA.
- `Font` points to a `Font_Info` record in the Raylib backend.
- `Real` is the scalar type used by sliders, numbers, and knobs.

### `Result` and `Result_Set`

| Value | Meaning |
|---|---|
| `.ACTIVE` | collapsible/tree scope is open |
| `.SUBMIT` | discrete action activated |
| `.CHANGE` | caller-owned value or buffer changed |

### `Options`

| Option | Effect |
|---|---|
| `.ALIGN_CENTER` | center control text |
| `.ALIGN_RIGHT` | right-align control text |
| `.NO_INTERACT` | disable hover/focus/input |
| `.NO_FRAME` | suppress normal frame drawing |
| `.NO_RESIZE` | disable window resize handle |
| `.NO_SCROLL` | disable container scrollbars |
| `.NO_CLOSE` | remove window close button |
| `.NO_TITLE` | remove window title bar |
| `.HOLD_FOCUS` | retain focus after mouse release |
| `.AUTO_SIZE` | resize a window to measured content |
| `.POPUP` | popup close behavior |
| `.CLOSED` | create/keep a container initially absent/closed |
| `.EXPANDED` | initial/default expanded state for headers/tree nodes |

### `Icon`

`NONE`, `CLOSE`, `CHECK`, `COLLAPSED`, `EXPANDED`, `RESIZE`, `PLUS`, `MINUS`, `SEARCH`, `SETTINGS`, `INFO`, `WARNING`, `ERROR`, `PLAY`, `PAUSE`, `STOP`, `COPY`, `TRASH`, `CHEVRON_LEFT`, `CHEVRON_RIGHT`, `CHEVRON_UP`, `CHEVRON_DOWN`.

### `Color_Type`

| Group | Values |
|---|---|
| Text | `TEXT`, `TEXT_DIM`, `TEXT_DISABLED`, `TITLE_TEXT`, `ACCENT_TEXT` |
| Selection/border | `SELECTION_BG`, `BORDER`, `BORDER_FOCUS` |
| Window/container | `WINDOW_BG`, `WINDOW_SHADOW`, `TITLE_BG`, `TITLE_BG_ACTIVE`, `PANEL_BG` |
| Controls | `BUTTON`, `BUTTON_HOVER`, `BUTTON_FOCUS`, `BASE`, `BASE_HOVER`, `BASE_FOCUS` |
| Semantic | `ACCENT`, `ACCENT_HOVER`, `SUCCESS`, `WARNING`, `DANGER` |
| Scrolling/plot | `SCROLL_BASE`, `SCROLL_THUMB`, `PLOT_GRID`, `PLOT_FILL` |
| Editor | `CODE_BG`, `CODE_GUTTER`, `CODE_TEXT`, `CODE_KEYWORD`, `CODE_TYPE`, `CODE_STRING`, `CODE_NUMBER`, `CODE_COMMENT`, `CODE_PREPROCESSOR`, `CODE_FUNCTION` |
| Overlay | `TOOLTIP_BG` |

### `Mouse` and `Key`

`Mouse`: `LEFT`, `RIGHT`, `MIDDLE`.

`Key`: `SHIFT`, `CTRL`, `ALT`, `BACKSPACE`, `DELETE`, `RETURN`, `TAB`, `ESCAPE`, `SPACE`, `LEFT`, `RIGHT`, `UP`, `DOWN`, `HOME`, `END`, `PAGE_UP`, `PAGE_DOWN`, `A`, `X`, `C`, `V`, `Z`, `Y`, `F`.

### Other enums

| Type | Values |
|---|---|
| `Clip` | `NONE`, `PART`, `ALL` |
| `Font_Role` | `BODY`, `MONO`, `HEADING`, `SMALL`, `ICON` |
| `Shape_Kind` | `FILL`, `OUTLINE` |
| `Code_Language` | `C`, `CPP`, `ODIN`, `PYTHON` |
| `Theme_Preset` | `MIDNIGHT`, `LIGHT` |
| `Layout_Type` | `NONE`, `RELATIVE`, `ABSOLUTE` |

### `Raylib_Config`

| Field | Meaning | Recommended default |
|---|---|---:|
| `font_size` | body and icon role size | 17 |
| `mono_size` | code-editor role size | 16 |
| `heading_size` | heading role size | 22 |
| `small_size` | small/status role size | 13 |
| `font_spacing` | Raylib glyph spacing | 0.5 |
| `ui_scale` | style/layout scale | 1.0 |

Use `default_raylib_config()` before overriding fields.

### `Font_Info`

| Field | Meaning |
|---|---|
| `font` | Raylib font resource |
| `size` | logical draw/measure size |
| `spacing` | glyph spacing passed to Raylib |
| `owned` | true when microUI must unload this font |

### `Style`

`Style` stores the active font, default item size, padding, spacing, indentation, title/footer dimensions, scrollbar dimensions, corner radii, border/shadow dimensions, and the complete semantic color array.

### `Context`

`Context` is intentionally a large value. Allocate it statically, globally, or inside a long-lived application state; avoid copying it after initialization. Major groups:

- measurement and frame callbacks;
- Raylib font/backend state;
- style pointer and storage;
- hover/focus/frame state;
- command/root/container/clip/ID/layout stacks;
- fixed retained container/tree pools;
- mouse/key/text input;
- single-line textbox edit state.

### `Plot_Options`

| Field | Meaning |
|---|---|
| `min_value`, `max_value` | fixed range when auto range is disabled |
| `auto_range` | derive min/max from samples |
| `show_grid` | draw horizontal grid and labels |
| `show_fill` | fill area under the line |
| `show_points` | draw sample dots |
| `show_tooltip` | draw hovered index/value tooltip |
| `grid_lines` | horizontal grid subdivisions |
| `line_thickness` | line width |
| `line_color` | custom line color; alpha zero uses theme accent |
| `fill_color` | custom area color; alpha zero uses theme plot fill |

### `Code_Editor`

| Field | Meaning |
|---|---|
| `buffer`, `length` | caller storage and active byte count |
| `cursor`, `anchor` | byte indices for caret and selection anchor |
| `language` | syntax/completion language |
| `scroll_x`, `scroll_y` | viewport offsets in pixels |
| `preferred_column` | visual column retained during vertical movement |
| `show_line_numbers` | display gutter line numbers |
| `read_only` | disable mutation while preserving navigation/copy |
| `tab_width` | visual tab width and spaces inserted by Tab |
| completion fields | fixed popup state and copied candidate storage |
| `completion_dictionary` | non-owning caller-provided vocabulary slice |

The dictionary slice and every string it references must remain valid while the editor uses it.

### Command types

`Command_Variant` can contain pointers to `Command_Jump`, `Command_Clip`, `Command_Rect`, `Command_Text`, `Command_Icon`, `Command_Line`, `Command_Circle`, `Command_Triangle`, or `Command_Image`. Applications normally interact with these only when writing a custom renderer.

## Configuration constants

The following capacities can be overridden through Odin `#config` values at compile time:

| Constant | Default | Purpose |
|---|---:|---|
| `MICROUI_COMMAND_LIST_SIZE` | 2 MiB | serialized command bytes |
| `MICROUI_ROOT_LIST_SIZE` | 32 | root containers per frame |
| `MICROUI_CONTAINER_STACK_SIZE` | 32 | nested container depth |
| `MICROUI_CLIP_STACK_SIZE` | 32 | nested clip depth |
| `MICROUI_ID_STACK_SIZE` | 32 | nested ID depth |
| `MICROUI_LAYOUT_STACK_SIZE` | 16 | nested layout depth |
| `MICROUI_CONTAINER_POOL_SIZE` | 48 | retained container slots |
| `MICROUI_TREENODE_POOL_SIZE` | 48 | retained expanded-node slots |
| `MICROUI_MAX_WIDTHS` | 16 | widths copied into one layout row |
| `MICROUI_SLIDER_FMT` | `"%.2f"` | default numeric format |
| `MICROUI_MAX_FMT` | 127 | numeric edit buffer capacity |
| `MICROUI_MAX_TEXT_STORE` | 4096 | per-frame text input storage |

Non-configurable editor limits in this version:

- `MAX_COMPLETIONS = 32`;
- `MAX_COMPLETION_BYTES = 64`;
- `MAX_FONTS = 5`.

## Complete function reference

The signatures below are copied from the fix3 source. Default arguments are part of the API. Functions marked internal are documented to explain architecture and enable source modification, not as a compatibility promise.

### Core initialization, style, and geometry

#### `default_raylib_config`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:308`.

```odin
default_raylib_config :: proc() -> Raylib_Config
```

Returns the recommended Raylib backend configuration used by the library.

**Parameters:** none, or selected through the overload group.

**Return:** Returns a fully initialized `Raylib_Config`.

#### `push`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:386`.

```odin
push :: #force_inline proc(stk: ^$T/Stack($V,$N), val: V)
```

Appends a value to a fixed-capacity generic stack and advances its index.

| Parameter | Declaration | Meaning |
|---|---|---|
| `stk` | `^$T/Stack($V,$N)` | Pointer to a fixed-capacity generic stack. |
| `val` | `V` | Value appended to the stack. |

**Return:** No return value.

#### `pop`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:391`.

```odin
pop  :: #force_inline proc(stk: ^$T/Stack($V,$N))
```

Removes the most recent value from a fixed-capacity generic stack by decrementing its index.

| Parameter | Declaration | Meaning |
|---|---|---|
| `stk` | `^$T/Stack($V,$N)` | Pointer to a fixed-capacity generic stack. |

**Return:** No return value.

#### `apply_theme`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:449`.

```odin
apply_theme :: proc(ctx: ^Context, preset: Theme_Preset)
```

Replaces the active style with the Midnight or Light preset while preserving the active body font and UI scale.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `preset` | `Theme_Preset` | Theme preset to apply (`.MIDNIGHT` or `.LIGHT`). |

**Return:** No return value.

#### `set_ui_scale`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:498`.

```odin
set_ui_scale :: proc(ctx: ^Context, scale: f32)
```

Clamps and applies UI scaling to sizes, padding, spacing, radii, borders, scrollbars, and shadows.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `scale` | `f32` | Requested UI scale; clamped to the supported range. |

**Return:** No return value.

#### `expand_rect`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:515`.

```odin
expand_rect :: proc(rect: Rect, n: i32) -> Rect
```

Expands or contracts a rectangle uniformly on every side.

| Parameter | Declaration | Meaning |
|---|---|---|
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |
| `n` | `i32` | Signed number of pixels added to every rectangle side. |

**Return:** Returns the adjusted rectangle.

#### `intersect_rects`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:519`.

```odin
intersect_rects :: proc(r1, r2: Rect) -> Rect
```

Computes the rectangular intersection of two rectangles.

| Parameter | Declaration | Meaning |
|---|---|---|
| `r1` | `Rect` | First rectangle. |
| `r2` | `Rect` | Second rectangle. |

**Return:** Returns a non-negative intersection rectangle.

#### `rect_overlaps_vec2`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:529`.

```odin
rect_overlaps_vec2 :: proc(r: Rect, p: Vec2) -> bool
```

Tests whether an integer point lies inside a rectangle.

| Parameter | Declaration | Meaning |
|---|---|---|
| `r` | `Rect` | Rectangle used by the operation. |
| `p` | `Vec2` | Point to test. |

**Return:** Returns true when the point is inside.

#### `default_draw_frame`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:534`.

```odin
default_draw_frame :: proc(ctx: ^Context, rect: Rect, colorid: Color_Type)
```

Default semantic frame callback used for windows, panels, controls, shadows, rounded fills, and borders.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |
| `colorid` | `Color_Type` | Semantic color/style slot. |

**Return:** No return value.

#### `init`

**Status:** Advanced API.  
**Defined near:** `microui.odin:553`.

```odin
init :: proc( ctx: ^Context, set_clipboard: proc(user_data: rawptr, text: string) -> (ok: bool) = nil, get_clipboard: proc(user_data: rawptr) -> (text: string, ok: bool) = nil, clipboard_user_data: rawptr = nil, )
```

Initializes the renderer-independent microUI core and optional clipboard callbacks.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `set_clipboard` | `proc(user_data: rawptr, text: string) -> (ok: bool) = nil` | Optional callback used to place UTF-8 text on the platform clipboard. |
| `get_clipboard` | `proc(user_data: rawptr) -> (text: string, ok: bool) = nil` | Optional callback used to read UTF-8 text from the platform clipboard. |
| `clipboard_user_data` | `rawptr = nil` | Opaque pointer forwarded to clipboard callbacks. |

**Return:** No return value.

#### `begin`

**Status:** Advanced API.  
**Defined near:** `microui.odin:570`.

```odin
begin :: proc(ctx: ^Context)
```

Starts a core UI frame, resets transient command/root state, calculates mouse delta, and advances the frame index.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `end`

**Status:** Advanced API.  
**Defined near:** `microui.odin:583`.

```odin
end :: proc(ctx: ^Context)
```

Finishes a core UI frame, applies scrolling, resolves focus and z-order, clears transient input, and links root command streams.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `set_focus`

**Status:** Advanced API.  
**Defined near:** `microui.odin:642`.

```odin
set_focus :: proc(ctx: ^Context, id: Id)
```

Sets the focused control ID and records that focus was touched during the frame.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `id` | `Id` | Stable widget/container/command identifier. |

**Return:** No return value.


### Identity, clipping, containers, and retained pools

#### `get_id`

**Status:** Advanced API.  
**Defined near:** `microui.odin:649`.

```odin
get_id         :: proc{get_id_string, get_id_bytes, get_id_rawptr, get_id_uintptr}
```

Overload group that creates an ID from a string, byte slice, pointer plus size, or integer pointer value.

**Parameters:** none, or selected through the overload group.

**Return:** An overload group; the selected overload returns the value documented by that overload.

#### `get_id_string`

**Status:** Advanced API.  
**Defined near:** `microui.odin:650`.

```odin
get_id_string  :: #force_inline proc(ctx: ^Context, str: string)             -> Id
```

Hashes a string in the current hierarchical ID scope.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `str` | `string` | UTF-8 string. |

**Return:** Returns the generated `Id`.

#### `get_id_rawptr`

**Status:** Advanced API.  
**Defined near:** `microui.odin:651`.

```odin
get_id_rawptr  :: #force_inline proc(ctx: ^Context, data: rawptr, size: int) -> Id
```

Hashes a caller-supplied memory region in the current hierarchical ID scope.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `data` | `rawptr` | Pointer to the first byte of caller-owned data. |
| `size` | `int` | Size or pixel size, depending on the procedure. |

**Return:** Returns the generated `Id`.

#### `get_id_uintptr`

**Status:** Advanced API.  
**Defined near:** `microui.odin:652`.

```odin
get_id_uintptr :: #force_inline proc(ctx: ^Context, ptr: uintptr) -> Id
```

Hashes an integer-sized pointer value in the current hierarchical ID scope.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `ptr` | `uintptr` | Integer-sized pointer value. |

**Return:** Returns the generated `Id`.

#### `get_id_bytes`

**Status:** Advanced API.  
**Defined near:** `microui.odin:656`.

```odin
get_id_bytes   :: proc(ctx: ^Context, bytes: []byte) -> Id
```

Computes a 32-bit FNV-1a ID seeded by the current ID stack and stores it as the last generated ID.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `bytes` | `[]byte` | Byte slice consumed or inserted by the operation. |

**Return:** Returns the generated `Id`.

#### `hash (nested in get_id_bytes)`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:659`.

```odin
hash :: proc(hash: ^Id, data: []byte)
```

Applies the FNV-1a byte update used by hierarchical ID generation.

| Parameter | Declaration | Meaning |
|---|---|---|
| `hash` | `^Id` | Argument used by `hash (nested in get_id_bytes)`; see its declaration type and subsystem description. |
| `data` | `[]byte` | Pointer to the first byte of caller-owned data. |

**Return:** No return value.

#### `push_id`

**Status:** Advanced API.  
**Defined near:** `microui.odin:675`.

```odin
push_id         :: proc{push_id_string, push_id_bytes, push_id_rawptr, push_id_uintptr}
```

Overload group that creates an ID and pushes it as a new hierarchical scope.

**Parameters:** none, or selected through the overload group.

**Return:** An overload group; the selected overload returns the value documented by that overload.

#### `push_id_string`

**Status:** Advanced API.  
**Defined near:** `microui.odin:676`.

```odin
push_id_string  :: #force_inline proc(ctx: ^Context, str: string)
```

Pushes a string-derived ID scope.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `str` | `string` | UTF-8 string. |

**Return:** No return value.

#### `push_id_rawptr`

**Status:** Advanced API.  
**Defined near:** `microui.odin:677`.

```odin
push_id_rawptr  :: #force_inline proc(ctx: ^Context, data: rawptr, size: int)
```

Pushes an ID scope derived from raw memory.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `data` | `rawptr` | Pointer to the first byte of caller-owned data. |
| `size` | `int` | Size or pixel size, depending on the procedure. |

**Return:** No return value.

#### `push_id_uintptr`

**Status:** Advanced API.  
**Defined near:** `microui.odin:678`.

```odin
push_id_uintptr :: #force_inline proc(ctx: ^Context, ptr: uintptr)
```

Pushes an ID scope derived from an integer pointer value.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `ptr` | `uintptr` | Integer-sized pointer value. |

**Return:** No return value.

#### `push_id_bytes`

**Status:** Advanced API.  
**Defined near:** `microui.odin:679`.

```odin
push_id_bytes   :: #force_inline proc(ctx: ^Context, bytes: []byte)
```

Pushes a byte-slice-derived ID scope.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `bytes` | `[]byte` | Byte slice consumed or inserted by the operation. |

**Return:** No return value.

#### `pop_id`

**Status:** Advanced API.  
**Defined near:** `microui.odin:681`.

```odin
pop_id :: proc(ctx: ^Context)
```

Ends the current hierarchical ID scope.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `push_clip_rect`

**Status:** Advanced API.  
**Defined near:** `microui.odin:685`.

```odin
push_clip_rect :: proc(ctx: ^Context, rect: Rect)
```

Intersects a rectangle with the current clip and pushes the result.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |

**Return:** No return value.

#### `pop_clip_rect`

**Status:** Advanced API.  
**Defined near:** `microui.odin:690`.

```odin
pop_clip_rect :: proc(ctx: ^Context)
```

Restores the previous clip rectangle.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `get_clip_rect`

**Status:** Advanced API.  
**Defined near:** `microui.odin:694`.

```odin
get_clip_rect :: proc(ctx: ^Context) -> Rect
```

Returns the clip rectangle at the top of the clip stack.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** Returns `Rect`.

#### `check_clip`

**Status:** Advanced API.  
**Defined near:** `microui.odin:699`.

```odin
check_clip :: proc(ctx: ^Context, r: Rect) -> Clip
```

Classifies a rectangle as fully visible, partially clipped, or fully clipped.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `r` | `Rect` | Rectangle used by the operation. |

**Return:** Returns `.NONE`, `.PART`, or `.ALL`.

#### `get_layout`

**Status:** Advanced API.  
**Defined near:** `microui.odin:712`.

```odin
get_layout :: proc(ctx: ^Context) -> ^Layout
```

Returns the active layout at the top of the layout stack.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** Returns the active layout pointer.

#### `push_layout`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:717`.

```odin
push_layout :: proc(ctx: ^Context, body: Rect, scroll: Vec2)
```

Creates an internal layout for a container body, applying its scroll offset.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `body` | `Rect` | Container or layout body rectangle. |
| `scroll` | `Vec2` | Scroll offset applied to layout coordinates. |

**Return:** No return value.

#### `pop_container`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:726`.

```odin
pop_container :: proc(ctx: ^Context)
```

Finalizes a container content size and pops its container, layout, and ID scopes.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `get_current_container`

**Status:** Advanced API.  
**Defined near:** `microui.odin:737`.

```odin
get_current_container :: proc(ctx: ^Context) -> ^Container
```

Returns the active container at the top of the container stack.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** Returns the active container pointer.

#### `internal_get_container`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:743`.

```odin
internal_get_container :: proc(ctx: ^Context, id: Id, opt: Options) -> ^Container
```

Finds or creates retained container state by ID, respecting closed-container options.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `id` | `Id` | Stable widget/container/command identifier. |
| `opt` | `Options` | Behavior and presentation flags from `Options`. |

**Return:** Returns retained container state or nil when a closed container must remain absent.

#### `get_container`

**Status:** Advanced API.  
**Defined near:** `microui.odin:762`.

```odin
get_container :: proc(ctx: ^Context, name: string, opt := Options{}) -> ^Container
```

Finds or creates retained container state by name.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `name` | `string` | Stable container, panel, or popup name. |
| `opt` | `inferred, default Options{}` | Behavior and presentation flags from `Options`. |

**Return:** Returns retained container state.

#### `bring_to_front`

**Status:** Advanced API.  
**Defined near:** `microui.odin:767`.

```odin
bring_to_front :: proc(ctx: ^Context, cnt: ^Container)
```

Assigns a new highest z-index to a root container.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `cnt` | `^Container` | Pointer to container state. |

**Return:** No return value.

#### `pool_init`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:776`.

```odin
pool_init :: proc(ctx: ^Context, items: []Pool_Item, id: Id) -> int
```

Chooses the least recently updated retained-state slot, assigns an ID, and marks it current.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `items` | `[]Pool_Item` | Retained-state pool to allocate from. |
| `id` | `Id` | Stable widget/container/command identifier. |

**Return:** Returns the selected pool index.

#### `pool_get`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:791`.

```odin
pool_get :: proc(ctx: ^Context, items: []Pool_Item, id: Id) -> (int, bool)
```

Searches a retained-state pool for an ID.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `items` | `[]Pool_Item` | Retained-state pool to search. |
| `id` | `Id` | Stable widget/container/command identifier. |

**Return:** Returns `(index, found)`.

#### `pool_update`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:800`.

```odin
pool_update :: proc(ctx: ^Context, item: ^Pool_Item)
```

Marks a retained-state slot as used in the current frame.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `item` | `^Pool_Item` | Pointer to a retained pool slot. |

**Return:** No return value.


### Backend-independent input injection

#### `input_mouse_move`

**Status:** Advanced API.  
**Defined near:** `microui.odin:808`.

```odin
input_mouse_move :: proc(ctx: ^Context, x, y: i32)
```

Feeds an absolute mouse position into the core input state.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `x` | `i32` | Absolute mouse x position in window coordinates. |
| `y` | `i32` | Absolute mouse y position in window coordinates. |

**Return:** No return value.

#### `input_mouse_down`

**Status:** Advanced API.  
**Defined near:** `microui.odin:812`.

```odin
input_mouse_down :: proc(ctx: ^Context, x, y: i32, btn: Mouse)
```

Feeds a mouse-button press and associated pointer position into the core.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `x` | `i32` | Absolute mouse x position at press. |
| `y` | `i32` | Absolute mouse y position at press. |
| `btn` | `Mouse` | Logical mouse button. |

**Return:** No return value.

#### `input_mouse_up`

**Status:** Advanced API.  
**Defined near:** `microui.odin:818`.

```odin
input_mouse_up :: proc(ctx: ^Context, x, y: i32, btn: Mouse)
```

Feeds a mouse-button release and associated pointer position into the core.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `x` | `i32` | Absolute mouse x position at release. |
| `y` | `i32` | Absolute mouse y position at release. |
| `btn` | `Mouse` | Logical mouse button. |

**Return:** No return value.

#### `input_scroll`

**Status:** Advanced API.  
**Defined near:** `microui.odin:824`.

```odin
input_scroll :: proc(ctx: ^Context, x, y: i32)
```

Accumulates horizontal and vertical scroll deltas for the frame.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `x` | `i32` | Horizontal scroll delta accumulated for the current frame. |
| `y` | `i32` | Vertical scroll delta accumulated for the current frame. |

**Return:** No return value.

#### `input_key_down`

**Status:** Advanced API.  
**Defined near:** `microui.odin:829`.

```odin
input_key_down :: proc(ctx: ^Context, key: Key)
```

Marks a logical microUI key as pressed and held.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `key` | `Key` | Logical keyboard key. |

**Return:** No return value.

#### `input_key_up`

**Status:** Advanced API.  
**Defined near:** `microui.odin:834`.

```odin
input_key_up :: proc(ctx: ^Context, key: Key)
```

Marks a logical microUI key as released.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `key` | `Key` | Logical keyboard key. |

**Return:** No return value.

#### `input_text`

**Status:** Advanced API.  
**Defined near:** `microui.odin:838`.

```odin
input_text :: proc(ctx: ^Context, text: string)
```

Appends UTF-8 text input to the current frame text buffer.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `text` | `string` | UTF-8 text. |

**Return:** No return value.


### Command buffer and drawing primitives

#### `push_command`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:846`.

```odin
push_command :: proc(ctx: ^Context, $Type: typeid, extra_size := 0) -> ^Type
```

Allocates a typed command and optional trailing payload in the fixed command buffer.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `$Type` | `typeid` | Command type selected at compile time. |
| `extra_size` | `inferred, default 0` | Number of trailing bytes reserved after the typed command. |

**Return:** Returns a pointer to the newly reserved typed command.

#### `next_command`

**Status:** Advanced API.  
**Defined near:** `microui.odin:856`.

```odin
next_command :: proc "contextless" (ctx: ^Context, pcmd: ^^Command) -> bool
```

Advances through the linked command stream, following jump commands and skipping non-rendered regions.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `pcmd` | `^^Command` | Pointer to the caller command cursor. |

**Return:** Returns true when a renderable command was produced.

#### `invalid_command (nested in next_command)`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:864`.

```odin
invalid_command :: #force_inline proc "contextless" (ctx: ^Context) -> ^Command
```

Returns the command-buffer end sentinel used by command iteration.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** Returns `^Command`.

#### `next_command_iterator`

**Status:** Advanced API.  
**Defined near:** `microui.odin:877`.

```odin
next_command_iterator :: proc "contextless" (ctx: ^Context, pcm: ^^Command) -> (Command_Variant, bool)
```

Iterator adapter that yields command union variants for Odin range loops.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `pcm` | `^^Command` | Pointer to the caller command cursor. |

**Return:** Returns `(variant, true)` while iteration continues, otherwise `(nil, false)`.

#### `push_jump`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:884`.

```odin
push_jump :: proc(ctx: ^Context, dst: ^Command) -> ^Command
```

Adds an internal jump command used to splice and reorder root-container command streams.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `dst` | `^Command` | Jump destination or image destination rectangle, according to the type. |

**Return:** Returns `^Command`.

#### `set_clip`

**Status:** Advanced API.  
**Defined near:** `microui.odin:890`.

```odin
set_clip :: proc(ctx: ^Context, rect: Rect)
```

Emits a clip command for the renderer.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |

**Return:** No return value.

#### `draw_rect`

**Status:** Advanced API.  
**Defined near:** `microui.odin:895`.

```odin
draw_rect :: proc(ctx: ^Context, rect: Rect, color: Color)
```

Emits a clipped, filled, square-corner rectangle command.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |
| `color` | `Color` | RGBA color. |

**Return:** No return value.

#### `draw_rounded_rect`

**Status:** Advanced API.  
**Defined near:** `microui.odin:907`.

```odin
draw_rounded_rect :: proc(ctx: ^Context, rect: Rect, color: Color, radius: f32 = 6)
```

Emits a filled rounded rectangle command with clip handling.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |
| `color` | `Color` | RGBA color. |
| `radius` | `f32 = 6` | Radius in pixels. |

**Return:** No return value.

#### `draw_rounded_outline`

**Status:** Advanced API.  
**Defined near:** `microui.odin:920`.

```odin
draw_rounded_outline :: proc(ctx: ^Context, rect: Rect, color: Color, radius: f32 = 6, thickness: f32 = 1)
```

Emits a rounded rectangle outline command.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |
| `color` | `Color` | RGBA color. |
| `radius` | `f32 = 6` | Radius in pixels. |
| `thickness` | `f32 = 1` | Stroke thickness in pixels. |

**Return:** No return value.

#### `draw_line`

**Status:** Advanced API.  
**Defined near:** `microui.odin:933`.

```odin
draw_line :: proc(ctx: ^Context, a, b: [2]f32, color: Color, thickness: f32 = 1)
```

Emits a thick line command between two floating-point points.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `a` | `[2]f32` | First geometric point. |
| `b` | `[2]f32` | Second geometric point. |
| `color` | `Color` | RGBA color. |
| `thickness` | `f32 = 1` | Stroke thickness in pixels. |

**Return:** No return value.

#### `draw_circle`

**Status:** Advanced API.  
**Defined near:** `microui.odin:945`.

```odin
draw_circle :: proc(ctx: ^Context, center: [2]f32, radius: f32, color: Color)
```

Emits a filled circle command.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `center` | `[2]f32` | Circle center. |
| `radius` | `f32` | Radius in pixels. |
| `color` | `Color` | RGBA color. |

**Return:** No return value.

#### `draw_circle_outline`

**Status:** Advanced API.  
**Defined near:** `microui.odin:959`.

```odin
draw_circle_outline :: proc(ctx: ^Context, center: [2]f32, radius: f32, color: Color, thickness: f32 = 1)
```

Emits a circular outline command.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `center` | `[2]f32` | Circle center. |
| `radius` | `f32` | Radius in pixels. |
| `color` | `Color` | RGBA color. |
| `thickness` | `f32 = 1` | Stroke thickness in pixels. |

**Return:** No return value.

#### `draw_triangle`

**Status:** Advanced API.  
**Defined near:** `microui.odin:973`.

```odin
draw_triangle :: proc(ctx: ^Context, a, b, c: [2]f32, color: Color)
```

Emits a filled triangle command.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `a` | `[2]f32` | First geometric point. |
| `b` | `[2]f32` | Second geometric point. |
| `c` | `[2]f32` | Third geometric point. |
| `color` | `Color` | RGBA color. |

**Return:** No return value.

#### `draw_image`

**Status:** Advanced API.  
**Defined near:** `microui.odin:988`.

```odin
draw_image :: proc(ctx: ^Context, texture: rl.Texture2D, source, dest: rl.Rectangle, tint: Color = {255,255,255,255})
```

Emits a Raylib texture command with source rectangle, destination rectangle, and tint.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `texture` | `rl.Texture2D` | Raylib texture handle. |
| `source` | `rl.Rectangle` | Source rectangle in texture coordinates. |
| `dest` | `rl.Rectangle` | Destination rectangle in screen coordinates. |
| `tint` | `Color = {255,255,255,255}` | RGBA color multiplied with the texture. |

**Return:** No return value.

#### `draw_box`

**Status:** Advanced API.  
**Defined near:** `microui.odin:1001`.

```odin
draw_box :: proc(ctx: ^Context, rect: Rect, color: Color)
```

Draws a one-pixel rectangular box using four filled rectangle commands.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |
| `color` | `Color` | RGBA color. |

**Return:** No return value.

#### `draw_text`

**Status:** Advanced API.  
**Defined near:** `microui.odin:1008`.

```odin
draw_text :: proc(ctx: ^Context, font: Font, str: string, pos: Vec2, color: Color)
```

Copies text into the command buffer and emits a text command using the selected font handle.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `font` | `Font` | Opaque microUI font handle. |
| `str` | `string` | UTF-8 string. |
| `pos` | `Vec2` | Top-left text position. |
| `color` | `Color` | RGBA color. |

**Return:** No return value.

#### `draw_icon`

**Status:** Advanced API.  
**Defined near:** `microui.odin:1032`.

```odin
draw_icon :: proc(ctx: ^Context, id: Icon, rect: Rect, color: Color)
```

Emits a vector-icon command.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `id` | `Icon` | Stable widget/container/command identifier. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |
| `color` | `Color` | RGBA color. |

**Return:** No return value.


### Layout and control interaction

#### `layout_begin_column`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1055`.

```odin
layout_begin_column :: proc(ctx: ^Context)
```

Starts a nested column using the next rectangle from the parent layout.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `layout_end_column`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1059`.

```odin
layout_end_column :: proc(ctx: ^Context)
```

Ends a nested column and propagates its consumed extent back to the parent layout.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `layout_column`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1071`.

```odin
layout_column :: proc(ctx: ^Context) -> bool
```

Scoped/deferred column helper intended for use in an if statement.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** Returns true so it can be used as an if-condition scope.

#### `layout_row`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1076`.

```odin
layout_row :: proc(ctx: ^Context, widths: []i32, height: i32 = 0)
```

Defines widths and height for the next row of controls.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `widths` | `[]i32` | Per-item widths for the row. |
| `height` | `i32 = 0` | Row/item height; zero uses the style default and negative values fill remaining space. |

**Return:** No return value.

#### `layout_row_items`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1088`.

```odin
layout_row_items :: proc(ctx: ^Context, items: i32, height: i32 = 0)
```

Defines a row by item count while reusing the current/default width behavior.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `items` | `i32` | Number of items in the row. |
| `height` | `i32 = 0` | Row/item height; zero uses the style default and negative values fill remaining space. |

**Return:** No return value.

#### `layout_width`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1097`.

```odin
layout_width :: proc(ctx: ^Context, width: i32)
```

Sets the default width used by subsequent layout items.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `width` | `i32` | Default item width. |

**Return:** No return value.

#### `layout_height`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1101`.

```odin
layout_height :: proc(ctx: ^Context, height: i32)
```

Sets the default height used by subsequent layout items.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `height` | `i32` | Row/item height; zero uses the style default and negative values fill remaining space. |

**Return:** No return value.

#### `layout_set_next`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1105`.

```odin
layout_set_next :: proc(ctx: ^Context, r: Rect, relative: bool)
```

Forces the next widget rectangle to an absolute or container-relative rectangle.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `r` | `Rect` | Rectangle used by the operation. |
| `relative` | `bool` | When true, the forced rectangle is relative to the active layout body. |

**Return:** No return value.

#### `layout_next`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1111`.

```odin
layout_next :: proc(ctx: ^Context) -> (res: Rect)
```

Consumes and returns the next rectangle from the active layout.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** Returns the consumed rectangle.

#### `in_hover_root`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1164`.

```odin
in_hover_root :: proc(ctx: ^Context) -> bool
```

Reports whether the current container stack belongs to the root under the pointer.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** Returns true when interaction belongs to the current hover root.

#### `draw_control_frame`

**Status:** Advanced API.  
**Defined near:** `microui.odin:1178`.

```odin
draw_control_frame :: proc(ctx: ^Context, id: Id, rect: Rect, colorid: Color_Type, opt := Options{})
```

Draws a standard button/base frame with hover and focus semantic colors.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `id` | `Id` | Stable widget/container/command identifier. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |
| `colorid` | `Color_Type` | Semantic color/style slot. |
| `opt` | `inferred, default Options{}` | Behavior and presentation flags from `Options`. |

**Return:** No return value.

#### `draw_control_text`

**Status:** Advanced API.  
**Defined near:** `microui.odin:1187`.

```odin
draw_control_text :: proc(ctx: ^Context, str: string, rect: Rect, colorid: Color_Type, opt := Options{})
```

Draws aligned and clipped text inside a control rectangle.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `str` | `string` | UTF-8 string. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |
| `colorid` | `Color_Type` | Semantic color/style slot. |
| `opt` | `inferred, default Options{}` | Behavior and presentation flags from `Options`. |

**Return:** No return value.

#### `mouse_over`

**Status:** Advanced API.  
**Defined near:** `microui.odin:1204`.

```odin
mouse_over :: proc(ctx: ^Context, rect: Rect) -> bool
```

Tests pointer overlap against both a rectangle and the current clip in the active hover root.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |

**Return:** Returns true when the pointer is interactively over the rectangle.

#### `update_control`

**Status:** Advanced API.  
**Defined near:** `microui.odin:1210`.

```odin
update_control :: proc(ctx: ^Context, id: Id, rect: Rect, opt := Options{})
```

Updates hover/focus capture for a control according to input and options.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `id` | `Id` | Stable widget/container/command identifier. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |
| `opt` | `inferred, default Options{}` | Behavior and presentation flags from `Options`. |

**Return:** No return value.


### Classic controls and tree widgets

#### `text`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1241`.

```odin
text :: proc(ctx: ^Context, text: string)
```

Word-wraps a paragraph into layout rows and emits text commands.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `text` | `string` | UTF-8 text. |

**Return:** No return value.

#### `label`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1274`.

```odin
label :: proc(ctx: ^Context, text: string)
```

Draws a single-line body-font label in the next layout rectangle.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `text` | `string` | UTF-8 text. |

**Return:** No return value.

#### `button`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1278`.

```odin
button :: proc(ctx: ^Context, label: string, icon: Icon = .NONE, opt: Options = {.ALIGN_CENTER}) -> (res: Result_Set)
```

Draws an optional text/icon button and reports submit events.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label` | `string` | Visible label and often the widget identity. |
| `icon` | `Icon = .NONE` | Vector icon. |
| `opt` | `Options = {.ALIGN_CENTER}` | Behavior and presentation flags from `Options`. |

**Return:** Returns `.SUBMIT` on activation.

#### `checkbox`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1297`.

```odin
checkbox :: proc(ctx: ^Context, label: string, state: ^bool) -> (res: Result_Set)
```

Draws and mutates a Boolean checkbox.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label` | `string` | Visible label and often the widget identity. |
| `state` | `^bool` | Pointer to caller-owned Boolean widget state. |

**Return:** Returns `.CHANGE` when state toggles.

#### `textbox_raw`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1317`.

```odin
textbox_raw :: proc(ctx: ^Context, textbuf: []u8, textlen: ^int, id: Id, r: Rect, opt := Options{}) -> (res: Result_Set)
```

Implements a single-line text box in an explicit rectangle with caller-owned storage and explicit ID.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `textbuf` | `[]u8` | Caller-owned textbox byte storage. |
| `textlen` | `^int` | Pointer to the number of active bytes in textbox storage. |
| `id` | `Id` | Stable widget/container/command identifier. |
| `r` | `Rect` | Rectangle used by the operation. |
| `opt` | `inferred, default Options{}` | Behavior and presentation flags from `Options`. |

**Return:** Returns `.CHANGE` for edits and `.SUBMIT` when Return commits.

#### `parse_real`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1466`.

```odin
parse_real :: #force_inline proc(s: string) -> (Real, bool)
```

Parses a string as the library Real type.

| Parameter | Declaration | Meaning |
|---|---|---|
| `s` | `string` | Argument used by `parse_real`; see its declaration type and subsystem description. |

**Return:** Returns `(value, parsed_ok)`.

#### `number_textbox`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1471`.

```odin
number_textbox :: proc(ctx: ^Context, value: ^Real, r: Rect, id: Id, fmt_string: string) -> bool
```

Implements Shift-click numeric text-entry mode shared by sliders and number drags.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `value` | `^Real` | Value or pointer to caller-owned scalar data. |
| `r` | `Rect` | Rectangle used by the operation. |
| `id` | `Id` | Stable widget/container/command identifier. |
| `fmt_string` | `string` | `fmt` format string used to display/parse a numeric value. |

**Return:** Returns true while numeric text mode owns rendering/input.

#### `textbox`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1491`.

```odin
textbox :: proc(ctx: ^Context, buf: []u8, textlen: ^int, opt := Options{}) -> Result_Set
```

Places a single-line textbox in the layout using caller-owned storage.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `buf` | `[]u8` | Caller-owned textbox byte storage. |
| `textlen` | `^int` | Pointer to the number of active bytes in textbox storage. |
| `opt` | `inferred, default Options{}` | Behavior and presentation flags from `Options`. |

**Return:** Returns textbox result flags.

#### `slider`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1497`.

```odin
slider :: proc(ctx: ^Context, value: ^Real, low, high: Real, step: Real = 0.0, fmt_string: string = SLIDER_FMT, opt: Options = {.ALIGN_CENTER}) -> (res: Result_Set)
```

Draws a draggable scalar slider with range clamping, optional quantization, and Shift-click numeric editing.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `value` | `^Real` | Value or pointer to caller-owned scalar data. |
| `low` | `Real` | Lower endpoint of a numeric range. |
| `high` | `Real` | Upper endpoint of a numeric range. |
| `step` | `Real = 0.0` | Quantization or drag increment; zero disables quantization where supported. |
| `fmt_string` | `string = SLIDER_FMT` | `fmt` format string used to display/parse a numeric value. |
| `opt` | `Options = {.ALIGN_CENTER}` | Behavior and presentation flags from `Options`. |

**Return:** Returns `.CHANGE` when the numeric value changes.

#### `number`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1558`.

```odin
number :: proc(ctx: ^Context, value: ^Real, step: Real, fmt_string: string = SLIDER_FMT, opt: Options = {.ALIGN_CENTER}) -> (res: Result_Set)
```

Draws a drag-to-change numeric field with optional Shift-click text editing.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `value` | `^Real` | Value or pointer to caller-owned scalar data. |
| `step` | `Real` | Scalar change per horizontal mouse pixel. |
| `fmt_string` | `string = SLIDER_FMT` | `fmt` format string used to display/parse a numeric value. |
| `opt` | `Options = {.ALIGN_CENTER}` | Behavior and presentation flags from `Options`. |

**Return:** Returns `.CHANGE` when the numeric value changes.

#### `_header`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1594`.

```odin
_header :: proc(ctx: ^Context, label: string, is_treenode: bool, opt := Options{}) -> Result_Set
```

Shared implementation for collapsible headers and tree nodes.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label` | `string` | Visible label and often the widget identity. |
| `is_treenode` | `bool` | Selects tree-node rather than plain-header behavior. |
| `opt` | `inferred, default Options{}` | Behavior and presentation flags from `Options`. |

**Return:** Returns `.ACTIVE` while expanded.

#### `header`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1630`.

```odin
header :: proc(ctx: ^Context, label: string, opt := Options{}) -> Result_Set
```

Draws a collapsible header and returns ACTIVE while expanded.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label` | `string` | Visible label and often the widget identity. |
| `opt` | `inferred, default Options{}` | Behavior and presentation flags from `Options`. |

**Return:** Returns `.ACTIVE` while expanded.

#### `begin_treenode`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1634`.

```odin
begin_treenode :: proc(ctx: ^Context, label: string, opt := Options{}) -> Result_Set
```

Begins an indented tree-node scope when the node is expanded.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label` | `string` | Visible label and often the widget identity. |
| `opt` | `inferred, default Options{}` | Behavior and presentation flags from `Options`. |

**Return:** Returns `.ACTIVE` while expanded.

#### `end_treenode`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1643`.

```odin
end_treenode :: proc(ctx: ^Context)
```

Ends an expanded tree-node scope and restores indentation and ID scope.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `scoped_end_treenode`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1650`.

```odin
scoped_end_treenode :: proc(ctx: ^Context, _: string, _: Options, result_set: Result_Set)
```

Deferred cleanup hook used by the scoped treenode helper.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `_` | `string` | Argument used by `scoped_end_treenode`; see its declaration type and subsystem description. |
| `_` | `Options` | Argument used by `scoped_end_treenode`; see its declaration type and subsystem description. |
| `result_set` | `Result_Set` | Result returned by the scoped tree-node begin call. |

**Return:** No return value.

#### `treenode`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1658`.

```odin
treenode :: proc(ctx: ^Context, label: string, opt := Options{}) -> Result_Set
```

Scoped tree-node helper intended for an if condition.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label` | `string` | Visible label and often the widget identity. |
| `opt` | `inferred, default Options{}` | Behavior and presentation flags from `Options`. |

**Return:** Returns `.ACTIVE` while expanded.


### Windows, panels, popups, scrolling, and mouse helpers

#### `scrollbar`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1664`.

```odin
scrollbar :: proc(ctx: ^Context, cnt: ^Container, _b: ^Rect, cs: Vec2, id_string: string, i: int)
```

Internal implementation of one horizontal or vertical scrollbar.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `cnt` | `^Container` | Pointer to container state. |
| `_b` | `^Rect` | Rectangle reinterpreted internally as position/size arrays. |
| `cs` | `Vec2` | Content size. |
| `id_string` | `string` | Internal ID suffix. |
| `i` | `int` | Axis selector or loop/index value, depending on the procedure. |

**Return:** No return value.

#### `scrollbars`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1705`.

```odin
scrollbars :: proc(ctx: ^Context, cnt: ^Container, body: ^Rect)
```

Adds required scrollbars to a container body and reduces the usable body area.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `cnt` | `^Container` | Pointer to container state. |
| `body` | `^Rect` | Container or layout body rectangle. |

**Return:** No return value.

#### `push_container_body`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1723`.

```odin
push_container_body :: proc(ctx: ^Context, cnt: ^Container, body: Rect, opt := Options{})
```

Creates a padded, optionally scrollable layout for a container body.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `cnt` | `^Container` | Pointer to container state. |
| `body` | `Rect` | Container or layout body rectangle. |
| `opt` | `inferred, default Options{}` | Behavior and presentation flags from `Options`. |

**Return:** No return value.

#### `begin_root_container`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1733`.

```odin
begin_root_container :: proc(ctx: ^Context, cnt: ^Container)
```

Begins command generation, clipping, stacking, and hover-root tracking for a root container.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `cnt` | `^Container` | Pointer to container state. |

**Return:** No return value.

#### `end_root_container`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1751`.

```odin
end_root_container :: proc(ctx: ^Context)
```

Closes a root command stream and pops its base clip/container state.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `begin_window`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1762`.

```odin
begin_window :: proc(ctx: ^Context, title: string, rect: Rect, opt := Options{}) -> bool
```

Begins a movable, resizable, closable, scrollable root window.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `title` | `string` | Stable, non-empty window title and ID. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |
| `opt` | `inferred, default Options{}` | Behavior and presentation flags from `Options`. |

**Return:** Returns true when the window is open and its contents should be emitted.

#### `end_window`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1847`.

```odin
end_window :: proc(ctx: ^Context)
```

Ends the current window.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `window`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1855`.

```odin
window :: proc(ctx: ^Context, title: string, rect: Rect, opt := Options{}) -> bool
```

Scoped window helper intended for use as an if condition.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `title` | `string` | Stable, non-empty window title and ID. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |
| `opt` | `inferred, default Options{}` | Behavior and presentation flags from `Options`. |

**Return:** Returns true when the window is open.

#### `scoped_end_window`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1859`.

```odin
scoped_end_window :: proc(ctx: ^Context, _: string, _: Rect, _: Options, ok: bool)
```

Deferred cleanup hook used by the scoped window helper.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `_` | `string` | Argument used by `scoped_end_window`; see its declaration type and subsystem description. |
| `_` | `Rect` | Argument used by `scoped_end_window`; see its declaration type and subsystem description. |
| `_` | `Options` | Argument used by `scoped_end_window`; see its declaration type and subsystem description. |
| `ok` | `bool` | Whether the corresponding scoped begin call succeeded. |

**Return:** No return value.

#### `open_popup`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1865`.

```odin
open_popup :: proc(ctx: ^Context, name: string)
```

Positions, opens, focuses, and raises a named popup at the current mouse position.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `name` | `string` | Stable container, panel, or popup name. |

**Return:** No return value.

#### `begin_popup`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1876`.

```odin
begin_popup :: proc(ctx: ^Context, name: string) -> bool
```

Begins an auto-sized, titleless popup window.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `name` | `string` | Stable container, panel, or popup name. |

**Return:** Returns true while the popup is open.

#### `end_popup`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1881`.

```odin
end_popup :: proc(ctx: ^Context)
```

Ends the current popup.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `popup`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1888`.

```odin
popup :: proc(ctx: ^Context, name: string) -> bool
```

Scoped popup helper intended for use as an if condition.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `name` | `string` | Stable container, panel, or popup name. |

**Return:** Returns true while the popup is open.

#### `scoped_end_popup`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1892`.

```odin
scoped_end_popup :: proc(ctx: ^Context, _: string, ok: bool)
```

Deferred cleanup hook used by the scoped popup helper.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `_` | `string` | Argument used by `scoped_end_popup`; see its declaration type and subsystem description. |
| `ok` | `bool` | Whether the corresponding scoped begin call succeeded. |

**Return:** No return value.

#### `begin_panel`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1898`.

```odin
begin_panel :: proc(ctx: ^Context, name: string, opt := Options{})
```

Begins a child panel in the next layout rectangle.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `name` | `string` | Stable container, panel, or popup name. |
| `opt` | `inferred, default Options{}` | Behavior and presentation flags from `Options`. |

**Return:** No return value.

#### `end_panel`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1911`.

```odin
end_panel :: proc(ctx: ^Context)
```

Ends the current child panel.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `mouse_released`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1916`.

```odin
mouse_released :: #force_inline proc(ctx: ^Context) -> bool
```

Reports whether any mouse button was released this frame.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** Returns `bool`.

#### `mouse_pressed`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1917`.

```odin
mouse_pressed  :: #force_inline proc(ctx: ^Context) -> bool
```

Reports whether any mouse button was pressed this frame.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** Returns `bool`.

#### `mouse_down`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1918`.

```odin
mouse_down     :: #force_inline proc(ctx: ^Context) -> bool
```

Reports whether any mouse button is currently held.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** Returns `bool`.


### Raylib 6 backend, fonts, input, and rendering

#### `color_to_raylib`

**Status:** Advanced API.  
**Defined near:** `microui.odin:1924`.

```odin
color_to_raylib :: #force_inline proc(color: Color) -> rl.Color
```

Converts the library Color structure to rl.Color.

| Parameter | Declaration | Meaning |
|---|---|---|
| `color` | `Color` | RGBA color. |

**Return:** Returns `rl.Color`.

#### `font_from_role`

**Status:** Advanced API.  
**Defined near:** `microui.odin:1928`.

```odin
font_from_role :: #force_inline proc(ctx: ^Context, role: Font_Role) -> Font
```

Returns the opaque microUI font handle for a named font role.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `role` | `Font_Role` | Named font role. |

**Return:** Returns `Font`.

#### `font_info`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:1932`.

```odin
font_info :: #force_inline proc(font: Font) -> ^Font_Info
```

Converts an opaque microUI font handle back to its Font_Info record.

| Parameter | Declaration | Meaning |
|---|---|---|
| `font` | `Font` | Opaque microUI font handle. |

**Return:** Returns `^Font_Info`.

#### `raylib_text_width`

**Status:** Advanced API.  
**Defined near:** `microui.odin:1936`.

```odin
raylib_text_width :: proc(font: Font, text: string) -> i32
```

Measures UTF-8 text using the Raylib font stored in a microUI Font handle.

| Parameter | Declaration | Meaning |
|---|---|---|
| `font` | `Font` | Opaque microUI font handle. |
| `text` | `string` | UTF-8 text. |

**Return:** Returns `i32`.

#### `raylib_text_height`

**Status:** Advanced API.  
**Defined near:** `microui.odin:1945`.

```odin
raylib_text_height :: proc(font: Font) -> i32
```

Returns the configured pixel height of a microUI Font handle.

| Parameter | Declaration | Meaning |
|---|---|---|
| `font` | `Font` | Opaque microUI font handle. |

**Return:** Returns `i32`.

#### `init_raylib`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1950`.

```odin
init_raylib :: proc( ctx: ^Context, config: Raylib_Config = Raylib_Config{ font_size    = 17, mono_size    = 16, heading_size = 22, small_size   = 13, font_spacing = 0.5, ui_scale     = 1, }, )
```

Initializes the core, clipboard integration, default fonts, scaling, Raylib measurement callbacks, and Linux font discovery.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `config` | `Raylib_Config = Raylib_Config{ font_size    = 17, mono_size    = 16, heading_size = 22, small_size   = 13, font_spacing = 0.5, ui_scale     = 1, }` | Raylib backend font and scale configuration. |

**Return:** No return value.

#### `load_font_role`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:1995`.

```odin
load_font_role :: proc(ctx: ^Context, role: Font_Role, path: string, pixel_size: f32, spacing: f32 = 0.5) -> bool
```

Loads a TTF/OTF file through Raylib and assigns it to a named font role.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `role` | `Font_Role` | Named font role. |
| `path` | `string` | Filesystem path to a TTF or OTF font. |
| `pixel_size` | `f32` | Requested logical font size in pixels. |
| `spacing` | `f32 = 0.5` | Additional glyph spacing passed to Raylib for this loaded role. |

**Return:** Returns true only when the file exists and Raylib loads a valid font.

#### `load_first_available_font`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2014`.

```odin
load_first_available_font :: proc(ctx: ^Context, role: Font_Role, paths: []string, size, spacing: f32) -> bool
```

Tries font paths in order and assigns the first successfully loaded file.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `role` | `Font_Role` | Named font role. |
| `paths` | `[]string` | Ordered candidate font paths. |
| `size` | `f32` | Requested font pixel size. |
| `spacing` | `f32` | Additional Raylib glyph spacing; a negative value means keep the existing spacing in `set_font_size`. |

**Return:** Returns true when one candidate loads.

#### `load_linux_system_fonts`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2027`.

```odin
load_linux_system_fonts :: proc(ctx: ^Context) -> bool
```

Discovers a polished installed Linux font set from known Omarchy/Arch and common distro paths.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** Returns true when at least one role was replaced.

#### `set_font_size`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2079`.

```odin
set_font_size :: proc(ctx: ^Context, role: Font_Role, pixel_size: f32, spacing: f32 = -1)
```

Changes the logical draw size and optionally spacing for a font role without reloading its glyph atlas.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `role` | `Font_Role` | Named font role. |
| `pixel_size` | `f32` | New logical draw size; clamped to at least 6 pixels. |
| `spacing` | `f32 = -1` | Additional Raylib glyph spacing; a negative value means keep the existing spacing in `set_font_size`. |

**Return:** No return value.

#### `shutdown_raylib`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2086`.

```odin
shutdown_raylib :: proc(ctx: ^Context)
```

Unloads fonts owned by the library and marks the backend inactive.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `raylib_poll_input`

**Status:** Advanced API.  
**Defined near:** `microui.odin:2096`.

```odin
raylib_poll_input :: proc(ctx: ^Context)
```

Translates Raylib mouse, wheel, keyboard, repeat, modifier, and UTF-8 character input into core events.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `render_icon_raylib`

**Status:** Advanced API.  
**Defined near:** `microui.odin:2188`.

```odin
render_icon_raylib :: proc(id: Icon, rect: Rect, color: rl.Color)
```

Draws one vector icon immediately using Raylib primitives.

| Parameter | Declaration | Meaning |
|---|---|---|
| `id` | `Icon` | Stable widget/container/command identifier. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |
| `color` | `rl.Color` | RGBA color. |

**Return:** No return value.

#### `render_raylib`

**Status:** Advanced API.  
**Defined near:** `microui.odin:2256`.

```odin
render_raylib :: proc(ctx: ^Context)
```

Consumes the microUI command stream and renders it using Raylib 6 primitives and scissor mode.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `frame_begin`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2313`.

```odin
frame_begin :: proc(ctx: ^Context)
```

Convenience frame start: polls Raylib input and calls begin.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `frame_end`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2318`.

```odin
frame_end :: proc(ctx: ^Context, clear_color: Color = {8, 12, 18, 255})
```

Convenience frame end: calls end, opens a Raylib drawing pass, clears, renders the UI, and closes the drawing pass.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `clear_color` | `Color = {8, 12, 18, 255}` | Background color passed to `rl.ClearBackground`. |

**Return:** No return value.


### Extended widgets

#### `heading`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2330`.

```odin
heading :: proc(ctx: ^Context, label_text: string)
```

Draws a heading-font label in the next layout rectangle.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label_text` | `string` | Visible label/caption. |

**Return:** No return value.

#### `muted_label`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2337`.

```odin
muted_label :: proc(ctx: ^Context, label_text: string)
```

Draws a small, dimmed label.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label_text` | `string` | Visible label/caption. |

**Return:** No return value.

#### `separator`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2344`.

```odin
separator :: proc(ctx: ^Context, label_text: string = "")
```

Draws a horizontal separator, optionally split around a centered caption.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label_text` | `string = ""` | Visible label/caption. |

**Return:** No return value.

#### `spacer`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2360`.

```odin
spacer :: proc(ctx: ^Context)
```

Consumes one layout rectangle without drawing.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |

**Return:** No return value.

#### `icon_button`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2364`.

```odin
icon_button :: proc(ctx: ^Context, id_label: string, icon: Icon, accent: bool = false, opt: Options = {.ALIGN_CENTER}) -> (res: Result_Set)
```

Draws a vector-icon button, optionally with accent styling.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `id_label` | `string` | Stable ID label; it may be hidden from the visual content. |
| `icon` | `Icon` | Vector icon. |
| `accent` | `bool = false` | Use accent styling when true. |
| `opt` | `Options = {.ALIGN_CENTER}` | Behavior and presentation flags from `Options`. |

**Return:** Returns `.SUBMIT` on activation.

#### `toggle`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2382`.

```odin
toggle :: proc(ctx: ^Context, label_text: string, state: ^bool) -> (res: Result_Set)
```

Draws and mutates an on/off switch.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label_text` | `string` | Visible label/caption. |
| `state` | `^bool` | Pointer to caller-owned Boolean widget state. |

**Return:** Returns `.CHANGE` when the Boolean changes.

#### `radio_button`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2406`.

```odin
radio_button :: proc(ctx: ^Context, label_text: string, selected: bool) -> (res: Result_Set)
```

Draws one radio choice and reports a submit event when selected.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label_text` | `string` | Visible label/caption. |
| `selected` | `bool` | Current selection Boolean or pointer to selected index, according to the type. |

**Return:** Returns `.SUBMIT` when clicked.

#### `progress_bar`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2423`.

```odin
progress_bar :: proc(ctx: ^Context, fraction: f32, overlay: string = "")
```

Draws a clamped progress fill and optional overlay text.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `fraction` | `f32` | Progress fraction; values outside 0–1 are clamped for drawing. |
| `overlay` | `string = ""` | Optional text drawn over a progress bar. |

**Return:** No return value.

#### `badge`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2439`.

```odin
badge :: proc(ctx: ^Context, text_value: string, color_id: Color_Type = .ACCENT)
```

Draws a compact pill-shaped status label.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `text_value` | `string` | Visible text. |
| `color_id` | `Color_Type = .ACCENT` | Semantic color/style slot. |

**Return:** No return value.

#### `selectable`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2449`.

```odin
selectable :: proc(ctx: ^Context, label_text: string, selected: bool = false) -> (res: Result_Set)
```

Draws a selectable row and reports submit events.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label_text` | `string` | Visible label/caption. |
| `selected` | `bool = false` | Current selection Boolean or pointer to selected index, according to the type. |

**Return:** Returns `.SUBMIT` when clicked.

#### `list_box`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2465`.

```odin
list_box :: proc(ctx: ^Context, id_label: string, items: []string, selected: ^int, row_height: i32 = 26) -> (res: Result_Set)
```

Draws a fixed-height list and mutates the selected item index.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `id_label` | `string` | Stable ID label; it may be hidden from the visual content. |
| `items` | `[]string` | Visible string items. |
| `selected` | `^int` | Current selection Boolean or pointer to selected index, according to the type. |
| `row_height` | `i32 = 26` | Height of each list row in pixels. |

**Return:** Returns `.CHANGE` when the selected index changes.

#### `combo_box`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2492`.

```odin
combo_box :: proc(ctx: ^Context, label_text: string, items: []string, selected: ^int) -> (res: Result_Set)
```

Draws a dropdown selector backed by a popup window.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label_text` | `string` | Visible label/caption. |
| `items` | `[]string` | Visible string choices. |
| `selected` | `^int` | Current selection Boolean or pointer to selected index, according to the type. |

**Return:** Returns `.CHANGE` when the selected index changes.

#### `tab_bar`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2521`.

```odin
tab_bar :: proc(ctx: ^Context, labels: []string, active: ^int) -> (res: Result_Set)
```

Draws equal-width tabs and mutates the active tab index.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `labels` | `[]string` | Tab labels. |
| `active` | `^int` | Pointer to the active tab index. |

**Return:** Returns `.CHANGE` when the active tab changes.

#### `knob`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2545`.

```odin
knob :: proc(ctx: ^Context, label_text: string, value: ^Real, low, high: Real, step: Real = 0) -> (res: Result_Set)
```

Draws a vertical-drag rotary knob with range and optional step quantization.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label_text` | `string` | Visible label/caption. |
| `value` | `^Real` | Value or pointer to caller-owned scalar data. |
| `low` | `Real` | Lower endpoint of a numeric range. |
| `high` | `Real` | Upper endpoint of a numeric range. |
| `step` | `Real = 0` | Quantization or drag increment; zero disables quantization where supported. |

**Return:** Returns `.CHANGE` when the value changes.

#### `spinner`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2577`.

```odin
spinner :: proc(ctx: ^Context, color_id: Color_Type = .ACCENT)
```

Draws an animated eight-dot activity indicator using Raylib time.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `color_id` | `Color_Type = .ACCENT` | Semantic color/style slot. |

**Return:** No return value.

#### `callout`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2592`.

```odin
callout :: proc(ctx: ^Context, text_value: string, icon: Icon = .INFO, color_id: Color_Type = .ACCENT)
```

Draws a bordered message panel with a vector icon and semantic accent color.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `text_value` | `string` | Visible text. |
| `icon` | `Icon = .INFO` | Vector icon. |
| `color_id` | `Color_Type = .ACCENT` | Semantic color/style slot. |

**Return:** No return value.

#### `image_widget`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2602`.

```odin
image_widget :: proc(ctx: ^Context, texture: rl.Texture2D, tint: Color = {255,255,255,255}, preserve_aspect: bool = true)
```

Fits and draws a Raylib texture into the next layout rectangle.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `texture` | `rl.Texture2D` | Raylib texture handle. |
| `tint` | `Color = {255,255,255,255}` | RGBA color multiplied with the texture. |
| `preserve_aspect` | `bool = true` | Fit the image without changing its aspect ratio. |

**Return:** No return value.


### Plotting

#### `default_plot_options`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2633`.

```odin
default_plot_options :: proc() -> Plot_Options
```

Returns recommended plot behavior and line settings.

**Parameters:** none, or selected through the overload group.

**Return:** Returns a fully initialized `Plot_Options`.

#### `plot_point`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2645`.

```odin
plot_point :: #force_inline proc(values: []f32, index: int, rect: Rect, min_v, max_v: f32) -> [2]f32
```

Maps a sample index/value to a point in plot coordinates.

| Parameter | Declaration | Meaning |
|---|---|---|
| `values` | `[]f32` | Sample values. |
| `index` | `int` | Index of the sample to map. |
| `rect` | `Rect` | Rectangle in screen or active-container coordinates as required by the procedure. |
| `min_v` | `f32` | Minimum plot value. |
| `max_v` | `f32` | Maximum plot value. |

**Return:** Returns screen-space `{x, y}`.

#### `plot`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2655`.

```odin
plot :: proc( ctx: ^Context, label_text: string, values: []f32, options: Plot_Options = Plot_Options{ auto_range     = true, show_grid      = true, show_fill      = true, show_points    = false, show_tooltip   = true, grid_lines     = 4, line_thickness = 2, }, ) -> (hovered_index: int, hovered_value: f32)
```

Draws an interactive line/area plot with grid, points, hover marker, labels, and tooltip.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `label_text` | `string` | Visible label/caption. |
| `values` | `[]f32` | Ordered y samples; x coordinates are distributed evenly. |
| `options` | `Plot_Options = Plot_Options{ auto_range     = true, show_grid      = true, show_fill      = true, show_points    = false, show_tooltip   = true, grid_lines     = 4, line_thickness = 2, }` | Plot rendering and range options. |

**Return:** Returns `(-1, 0)` when nothing is hovered, otherwise nearest sample index and value.

#### `sparkline`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2761`.

```odin
sparkline :: proc(ctx: ^Context, values: []f32, color_id: Color_Type = .ACCENT)
```

Draws a compact auto-ranged line plot without axes or interaction.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `values` | `[]f32` | Ordered y samples; range is calculated automatically. |
| `color_id` | `Color_Type = .ACCENT` | Semantic color/style slot. |

**Return:** No return value.


### Code editor and syntax/completion engine

#### `code_editor_init`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2823`.

```odin
code_editor_init :: proc(editor: ^Code_Editor, backing_buffer: []u8, initial_text: string = "", language: Code_Language = .ODIN)
```

Initializes an editor over caller-owned fixed storage and copies initial source text.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `backing_buffer` | `[]u8` | Caller-owned fixed-capacity editor storage. |
| `initial_text` | `string = ""` | Initial source copied into the backing buffer. |
| `language` | `Code_Language = .ODIN` | Syntax-highlighting/completion language. |

**Return:** No return value.

#### `code_editor_text`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2836`.

```odin
code_editor_text :: #force_inline proc(editor: ^Code_Editor) -> string
```

Returns a string view of the active bytes in the editor buffer.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |

**Return:** Returns a non-owning string view valid while the editor buffer remains unchanged.

#### `code_editor_set_text`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2840`.

```odin
code_editor_set_text :: proc(editor: ^Code_Editor, text_value: string)
```

Replaces editor contents, clamps the cursor, resets selection/scroll, and closes completion.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `text_value` | `string` | Visible text. |

**Return:** No return value.

#### `code_editor_set_completion_dictionary`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:2850`.

```odin
code_editor_set_completion_dictionary :: proc(editor: ^Code_Editor, words: []string)
```

Assigns an application-owned list of extra completion candidates.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `words` | `[]string` | Application or language completion vocabulary. |

**Return:** No return value.

#### `editor_utf8_width`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2854`.

```odin
editor_utf8_width :: #force_inline proc(ch: u8) -> int
```

Returns the byte width implied by a UTF-8 leading byte.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ch` | `u8` | Single byte being classified. |

**Return:** Returns 1–4 bytes.

#### `editor_prev_codepoint`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2862`.

```odin
editor_prev_codepoint :: proc(editor: ^Code_Editor, index: int) -> int
```

Moves a byte index to the beginning of the previous UTF-8 code point.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `index` | `int` | Byte or sample index. |

**Return:** Returns a clamped byte index.

#### `editor_next_codepoint`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2870`.

```odin
editor_next_codepoint :: proc(editor: ^Code_Editor, index: int) -> int
```

Moves a byte index to the beginning of the next UTF-8 code point.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `index` | `int` | Byte or sample index. |

**Return:** Returns a clamped byte index.

#### `editor_is_ident_start`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2876`.

```odin
editor_is_ident_start :: #force_inline proc(ch: u8) -> bool
```

Tests whether an ASCII byte can begin a highlighted/completed identifier.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ch` | `u8` | Single byte being classified. |

**Return:** Returns a Boolean classification.

#### `editor_is_ident`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2880`.

```odin
editor_is_ident :: #force_inline proc(ch: u8) -> bool
```

Tests whether an ASCII byte can continue an identifier.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ch` | `u8` | Single byte being classified. |

**Return:** Returns a Boolean classification.

#### `editor_is_digit`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2884`.

```odin
editor_is_digit :: #force_inline proc(ch: u8) -> bool
```

Tests whether an ASCII byte is a decimal digit.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ch` | `u8` | Single byte being classified. |

**Return:** Returns a Boolean classification.

#### `editor_starts_with`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2888`.

```odin
editor_starts_with :: proc(value, prefix: string) -> bool
```

Tests a string prefix without allocation.

| Parameter | Declaration | Meaning |
|---|---|---|
| `value` | `string` | Value or pointer to caller-owned scalar data. |
| `prefix` | `string` | Completion/string prefix. |

**Return:** Returns true on prefix match.

#### `editor_has_selection`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2893`.

```odin
editor_has_selection :: #force_inline proc(editor: ^Code_Editor) -> bool
```

Reports whether cursor and anchor differ.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |

**Return:** Returns true when a selection exists.

#### `editor_selection`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2897`.

```odin
editor_selection :: #force_inline proc(editor: ^Code_Editor) -> (start, end: int)
```

Returns selection bounds in ascending byte-index order.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |

**Return:** Returns ordered `(start, end)` byte indices.

#### `editor_line_start`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2901`.

```odin
editor_line_start :: proc(editor: ^Code_Editor, index: int) -> int
```

Finds the first byte of the line containing an index.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `index` | `int` | Byte or sample index. |

**Return:** Returns a byte index.

#### `editor_line_end`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2909`.

```odin
editor_line_end :: proc(editor: ^Code_Editor, index: int) -> int
```

Finds the newline or end-of-buffer byte index for a line.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `index` | `int` | Byte or sample index. |

**Return:** Returns a byte index.

#### `editor_line_and_column`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2917`.

```odin
editor_line_and_column :: proc(editor: ^Code_Editor, index: int) -> (line, column: int)
```

Converts a byte index into zero-based line and visual column.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `index` | `int` | Byte or sample index. |

**Return:** Returns zero-based `(line, visual_column)`.

#### `editor_visual_column_between`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2938`.

```odin
editor_visual_column_between :: proc(editor: ^Code_Editor, start, end: int) -> int
```

Counts visual columns between two byte indices, expanding tabs.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `start` | `int` | Start byte index. |
| `end` | `int` | End byte index. |

**Return:** Returns a visual-column count.

#### `editor_line_count`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2954`.

```odin
editor_line_count :: proc(editor: ^Code_Editor) -> int
```

Counts logical lines in the editor.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |

**Return:** Returns at least 1.

#### `editor_index_for_line_column`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2962`.

```odin
editor_index_for_line_column :: proc(editor: ^Code_Editor, target_line, target_column: int) -> int
```

Maps a zero-based line and visual column back to a byte index.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `target_line` | `int` | Zero-based target line. |
| `target_column` | `int` | Zero-based visual target column. |

**Return:** Returns the closest byte index.

#### `editor_set_cursor`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2988`.

```odin
editor_set_cursor :: proc(editor: ^Code_Editor, index: int, selecting: bool)
```

Moves the cursor, optionally extending the selection from the existing anchor.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `index` | `int` | Byte or sample index. |
| `selecting` | `bool` | Extend the selection when true; otherwise collapse it. |

**Return:** No return value.

#### `editor_delete_range`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:2993`.

```odin
editor_delete_range :: proc(editor: ^Code_Editor, start, end: int) -> bool
```

Deletes a byte range in place and collapses the selection.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `start` | `int` | Start byte index. |
| `end` | `int` | End byte index. |

**Return:** Returns true when bytes were removed.

#### `editor_delete_selection`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3008`.

```odin
editor_delete_selection :: proc(editor: ^Code_Editor) -> bool
```

Deletes the active selection if present.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |

**Return:** Returns true when a selection was removed.

#### `editor_insert_bytes`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3014`.

```odin
editor_insert_bytes :: proc(editor: ^Code_Editor, at: int, bytes: []u8) -> bool
```

Inserts as many bytes as fit at an index in the fixed backing buffer.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `at` | `int` | Insertion byte index. |
| `bytes` | `[]u8` | Byte slice consumed or inserted by the operation. |

**Return:** Returns true when at least one byte is inserted; the input is truncated to remaining capacity.

#### `editor_insert_string`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3029`.

```odin
editor_insert_string :: proc(editor: ^Code_Editor, value: string) -> bool
```

Deletes the current selection, then inserts as much of a string as fits at the cursor.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `value` | `string` | Value or pointer to caller-owned scalar data. |

**Return:** Returns true when at least one byte is inserted; a prior selection is deleted before insertion is attempted.

#### `editor_word_left`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3034`.

```odin
editor_word_left :: proc(editor: ^Code_Editor, index: int) -> int
```

Finds the previous identifier/word boundary.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `index` | `int` | Byte or sample index. |

**Return:** Returns a byte index.

#### `editor_word_right`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3041`.

```odin
editor_word_right :: proc(editor: ^Code_Editor, index: int) -> int
```

Finds the next identifier/word boundary.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `index` | `int` | Byte or sample index. |

**Return:** Returns a byte index.

#### `editor_move_vertical`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3048`.

```odin
editor_move_vertical :: proc(editor: ^Code_Editor, delta_lines: int, selecting: bool)
```

Moves the cursor by logical lines while preserving a preferred visual column.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `delta_lines` | `int` | Signed number of lines to move. |
| `selecting` | `bool` | Extend the selection when true; otherwise collapse it. |

**Return:** No return value.

#### `editor_copy`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3055`.

```odin
editor_copy :: proc(ctx: ^Context, editor: ^Code_Editor) -> bool
```

Copies the active selection through the context clipboard callback.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |

**Return:** Returns true when selected text is sent to the clipboard callback.

#### `editor_cut`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3061`.

```odin
editor_cut :: proc(ctx: ^Context, editor: ^Code_Editor) -> bool
```

Copies then deletes the active selection.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |

**Return:** Returns true when a selection is copied and deleted.

#### `editor_paste`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3069`.

```odin
editor_paste :: proc(ctx: ^Context, editor: ^Code_Editor) -> bool
```

Reads clipboard text and inserts it at the cursor.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |

**Return:** Returns true when clipboard text is inserted.

#### `editor_indent_string`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3076`.

```odin
editor_indent_string :: proc(editor: ^Code_Editor, out: []u8) -> int
```

Builds the indentation prefix for a new line from the current line.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `out` | `[]u8` | Output buffer used to build indentation. |

**Return:** Returns the number of indentation bytes written.

#### `editor_insert_newline`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3087`.

```odin
editor_insert_newline :: proc(editor: ^Code_Editor) -> bool
```

Inserts a newline plus inherited indentation.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |

**Return:** Returns true when insertion succeeds.

#### `editor_prefix_bounds`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3114`.

```odin
editor_prefix_bounds :: proc(editor: ^Code_Editor) -> (start,end: int)
```

Returns the identifier prefix immediately before the cursor.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |

**Return:** Returns `(start, end)` for the identifier before the cursor.

#### `editor_completion_exists`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3121`.

```odin
editor_completion_exists :: proc(editor: ^Code_Editor, candidate: string) -> bool
```

Checks whether a completion candidate is already in the current list.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `candidate` | `string` | Completion candidate. |

**Return:** Returns true for a duplicate.

#### `editor_add_completion`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3128`.

```odin
editor_add_completion :: proc(editor: ^Code_Editor, candidate, prefix: string)
```

Adds a matching, non-duplicate completion candidate to fixed completion storage.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `candidate` | `string` | Candidate copied into fixed completion storage when valid. |
| `prefix` | `string` | Current identifier prefix that the candidate must match. |

**Return:** No return value.

#### `editor_add_completion_source`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3140`.

```odin
editor_add_completion_source :: proc(editor: ^Code_Editor, words: []string, prefix: string)
```

Adds candidates from one source list using the current prefix.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `words` | `[]string` | Application or language completion vocabulary. |
| `prefix` | `string` | Completion/string prefix. |

**Return:** No return value.

#### `editor_rebuild_completions`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3147`.

```odin
editor_rebuild_completions :: proc(editor: ^Code_Editor)
```

Rebuilds completions from language vocabularies, document identifiers, and the caller dictionary.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |

**Return:** No return value.

#### `editor_accept_completion`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3194`.

```odin
editor_accept_completion :: proc(editor: ^Code_Editor) -> bool
```

Replaces the current prefix with the selected completion.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |

**Return:** Returns true when the selected completion is inserted.

#### `editor_contains_word`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3204`.

```odin
editor_contains_word :: proc(words: []string, token: string) -> bool
```

Checks exact token membership in a string list.

| Parameter | Declaration | Meaning |
|---|---|---|
| `words` | `[]string` | Application or language completion vocabulary. |
| `token` | `string` | Source token. |

**Return:** Returns true on exact membership.

#### `editor_token_is_keyword`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3211`.

```odin
editor_token_is_keyword :: proc(language: Code_Language, token: string) -> bool
```

Checks whether a token is a keyword in the selected language.

| Parameter | Declaration | Meaning |
|---|---|---|
| `language` | `Code_Language` | Syntax-highlighting/completion language. |
| `token` | `string` | Source token. |

**Return:** Returns true when classified as a keyword.

#### `editor_token_is_type`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3221`.

```odin
editor_token_is_type :: proc(language: Code_Language, token: string) -> bool
```

Checks whether a token is a known type in the selected language.

| Parameter | Declaration | Meaning |
|---|---|---|
| `language` | `Code_Language` | Syntax-highlighting/completion language. |
| `token` | `string` | Source token. |

**Return:** Returns true when classified as a type.

#### `editor_token_is_builtin`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3231`.

```odin
editor_token_is_builtin :: proc(language: Code_Language, token: string) -> bool
```

Checks whether a token is a known builtin in the selected language.

| Parameter | Declaration | Meaning |
|---|---|---|
| `language` | `Code_Language` | Syntax-highlighting/completion language. |
| `token` | `string` | Source token. |

**Return:** Returns true when classified as a builtin.

#### `editor_language_name`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3241`.

```odin
editor_language_name :: proc(language: Code_Language) -> string
```

Returns the display name for a code-language enum.

| Parameter | Declaration | Meaning |
|---|---|---|
| `language` | `Code_Language` | Syntax-highlighting/completion language. |

**Return:** Returns `C`, `C++`, `Odin`, or `Python`.

#### `editor_draw_token`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3251`.

```odin
editor_draw_token :: proc(ctx: ^Context, font: Font, token: string, x: ^f32, y: i32, color: Color)
```

Draws one highlighted token and advances the floating x coordinate.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `font` | `Font` | Opaque microUI font handle. |
| `token` | `string` | Source token. |
| `x` | `^f32` | Pointer to the current floating horizontal draw position; advanced after drawing. |
| `y` | `i32` | Vertical coordinate. |
| `color` | `Color` | RGBA color. |

**Return:** No return value.

#### `editor_draw_code_line`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3257`.

```odin
editor_draw_code_line :: proc( ctx: ^Context, editor: ^Code_Editor, font: Font, line_text: string, x_start: f32, y: i32, char_width: f32, draw_line_text: bool, in_block_comment: ^bool, )
```

Lexes and optionally draws one source line while carrying block-comment state.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `font` | `Font` | Opaque microUI font handle. |
| `line_text` | `string` | One source line without its newline. |
| `x_start` | `f32` | Initial horizontal draw position. |
| `y` | `i32` | Vertical coordinate. |
| `char_width` | `f32` | Approximate monospace character width. |
| `draw_line_text` | `bool` | When false, lex only to maintain state without emitting text. |
| `in_block_comment` | `^bool` | Pointer to block-comment state carried between lines. |

**Return:** No return value.

#### `editor_index_from_mouse`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3397`.

```odin
editor_index_from_mouse :: proc(editor: ^Code_Editor, code_rect: Rect, gutter_width: i32, char_width, line_height: f32, mouse: Vec2) -> int
```

Maps a mouse position in the editor viewport to a byte index.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `code_rect` | `Rect` | Editor code viewport. |
| `gutter_width` | `i32` | Line-number gutter width. |
| `char_width` | `f32` | Approximate monospace character width. |
| `line_height` | `f32` | Editor line height. |
| `mouse` | `Vec2` | Mouse position. |

**Return:** Returns the closest byte index.

#### `editor_ensure_cursor_visible`

**Status:** Internal implementation detail.  
**Defined near:** `microui.odin:3403`.

```odin
editor_ensure_cursor_visible :: proc(editor: ^Code_Editor, visible_width, visible_height, char_width, line_height: f32)
```

Adjusts editor scroll offsets so the caret remains visible.

| Parameter | Declaration | Meaning |
|---|---|---|
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `visible_width` | `f32` | Visible text viewport width. |
| `visible_height` | `f32` | Visible text viewport height. |
| `char_width` | `f32` | Approximate monospace character width. |
| `line_height` | `f32` | Editor line height. |

**Return:** No return value.

#### `code_editor`

**Status:** Recommended public API.  
**Defined near:** `microui.odin:3415`.

```odin
code_editor :: proc(ctx: ^Context, editor: ^Code_Editor, opt: Options = {}) -> (res: Result_Set)
```

Draws and operates the multiline syntax-highlighted editor, completion popup, selection, scrolling, and status bar.

| Parameter | Declaration | Meaning |
|---|---|---|
| `ctx` | `^Context` | Pointer to the active microUI context. |
| `editor` | `^Code_Editor` | Pointer to caller-owned editor state. |
| `opt` | `Options = {}` | Behavior and presentation flags from `Options`. |

**Return:** Returns `.CHANGE` when the source buffer changes.


## Practical limitations

- The source editor is single-buffer and does not provide undo/redo history despite logical Z/Y key definitions being present in the core key enum.
- Completion is lexical and local, not compiler/LSP semantic completion.
- Syntax highlighting is intentionally lightweight and may not exactly match all language edge cases.
- The editor uses fixed completion counts and candidate lengths.
- Root/container/layout stacks and command memory are fixed-capacity and assert when exceeded.
- `Command_Image` couples the command union to `rl.Texture2D`; a truly renderer-neutral fork must abstract that handle.
- Linux font discovery uses known filesystem paths rather than Fontconfig queries in this version.
- Font role resizing changes draw size but does not regenerate a font atlas at a different base size; reload a font for materially different glyph quality.
- There is no gamepad navigation, accessibility tree, IME composition API, docking system, or multi-viewport support.
- `list_box` is clipped but not independently virtualized or scrolled.
- `frame_end` owns `BeginDrawing`/`EndDrawing`; use manual rendering when integrating with an existing draw pass.

## License and lineage

The library retains the MIT license and attribution for rxi's original microUI and the Odin ports/modifications named in the source header. See `LICENSE` and the header of `microui/microui.odin`.
