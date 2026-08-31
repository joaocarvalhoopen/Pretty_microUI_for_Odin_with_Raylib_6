/*
An Odin-native source port of [[ rxi's microui ; https://github.com/rxi/microui ]] immediate mode UI.
And a modification to become prietier from the code present in the Odin lib and in the odin examples.

** Original work: Copyright (c) 2020 rxi
** Modified work: Copyright (c) 2020 oskarnp
** Modified work: Copyright (c) 2021 gingerBill
**
** Permission is hereby granted, free of charge, to any person obtaining a copy
** of this software and associated documentation files (the "Software"), to
** deal in the Software without restriction, including without limitation the
** rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
** sell copies of the Software, and to permit persons to whom the Software is
** furnished to do so, subject to the following conditions:
**
** The above copyright notice and this permission notice shall be included in
** all copies or substantial portions of the Software.
**
** THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
** IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
** FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
** AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
** LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
** FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS
** IN THE SOFTWARE.
*/
package microui

import "core:fmt"
import "core:math"
import "core:sort"
import "core:strconv"
import "core:strings"
import textedit "core:text/edit"
import rl "vendor:raylib"

COMMAND_LIST_SIZE :: #config(MICROUI_COMMAND_LIST_SIZE, 2 * 1024 * 1024)
ROOT_LIST_SIZE :: #config(MICROUI_ROOT_LIST_SIZE, 32)
CONTAINER_STACK_SIZE :: #config(MICROUI_CONTAINER_STACK_SIZE, 32)
CLIP_STACK_SIZE :: #config(MICROUI_CLIP_STACK_SIZE, 32)
ID_STACK_SIZE :: #config(MICROUI_ID_STACK_SIZE, 32)
LAYOUT_STACK_SIZE :: #config(MICROUI_LAYOUT_STACK_SIZE, 16)
CONTAINER_POOL_SIZE :: #config(MICROUI_CONTAINER_POOL_SIZE, 48)
TREENODE_POOL_SIZE :: #config(MICROUI_TREENODE_POOL_SIZE, 48)
MAX_WIDTHS :: #config(MICROUI_MAX_WIDTHS, 16)
SLIDER_FMT :: #config(MICROUI_SLIDER_FMT, "%.2f")
MAX_FMT :: #config(MICROUI_MAX_FMT, 127)
MAX_TEXT_STORE :: #config(MICROUI_MAX_TEXT_STORE, 4096)
MAX_FONTS :: 5
MAX_COMPLETIONS :: 32
MAX_COMPLETION_BYTES :: 64

Clip :: enum u32 {
	NONE,
	PART,
	ALL,
}

Color_Type :: enum u32 {
	TEXT,
	TEXT_DIM,
	TEXT_DISABLED,
	SELECTION_BG,
	BORDER,
	BORDER_FOCUS,
	WINDOW_BG,
	WINDOW_SHADOW,
	TITLE_BG,
	TITLE_BG_ACTIVE,
	TITLE_TEXT,
	PANEL_BG,
	BUTTON,
	BUTTON_HOVER = BUTTON + 1,
	BUTTON_FOCUS = BUTTON + 2,
	BASE,
	BASE_HOVER = BASE + 1,
	BASE_FOCUS = BASE + 2,
	ACCENT,
	ACCENT_HOVER,
	ACCENT_TEXT,
	SUCCESS,
	WARNING,
	DANGER,
	SCROLL_BASE,
	SCROLL_THUMB,
	PLOT_GRID,
	PLOT_FILL,
	CODE_BG,
	CODE_GUTTER,
	CODE_TEXT,
	CODE_KEYWORD,
	CODE_TYPE,
	CODE_STRING,
	CODE_NUMBER,
	CODE_COMMENT,
	CODE_PREPROCESSOR,
	CODE_FUNCTION,
	TOOLTIP_BG,
}

Icon :: enum u32 {
	NONE,
	CLOSE,
	CHECK,
	COLLAPSED,
	EXPANDED,
	RESIZE,
	PLUS,
	MINUS,
	SEARCH,
	SETTINGS,
	INFO,
	WARNING,
	ERROR,
	PLAY,
	PAUSE,
	STOP,
	COPY,
	TRASH,
	CHEVRON_LEFT,
	CHEVRON_RIGHT,
	CHEVRON_UP,
	CHEVRON_DOWN,
}

Result :: enum u32 {
	ACTIVE,
	SUBMIT,
	CHANGE,
}
Result_Set :: bit_set[Result;u32]

Opt :: enum u32 {
	ALIGN_CENTER,
	ALIGN_RIGHT,
	NO_INTERACT,
	NO_FRAME,
	NO_RESIZE,
	NO_SCROLL,
	NO_CLOSE,
	NO_TITLE,
	HOLD_FOCUS,
	AUTO_SIZE,
	POPUP,
	CLOSED,
	EXPANDED,
}
Options :: distinct bit_set[Opt;u32]

Mouse :: enum u32 {
	LEFT,
	RIGHT,
	MIDDLE,
}
Mouse_Set :: distinct bit_set[Mouse;u32]

Key :: enum u32 {
	SHIFT,
	CTRL,
	ALT,
	BACKSPACE,
	DELETE,
	RETURN,
	TAB,
	ESCAPE,
	SPACE,
	LEFT,
	RIGHT,
	UP,
	DOWN,
	HOME,
	END,
	PAGE_UP,
	PAGE_DOWN,
	A,
	X,
	C,
	V,
	Z,
	Y,
	F,
}
Key_Set :: distinct bit_set[Key;u32]

Font_Role :: enum u32 {
	BODY,
	MONO,
	HEADING,
	SMALL,
	ICON,
}
Shape_Kind :: enum u8 {
	FILL,
	OUTLINE,
}
Code_Language :: enum u8 {
	C,
	CPP,
	ODIN,
	PYTHON,
}
Theme_Preset :: enum u8 {
	MIDNIGHT,
	LIGHT,
}

Id :: distinct u32
Real :: f32
Font :: distinct rawptr
Vec2 :: distinct [2]i32
Rect :: struct {
	x, y, w, h: i32,
}
Color :: struct {
	r, g, b, a: u8,
}
Frame_Index :: distinct i32
Pool_Item :: struct {
	id:          Id,
	last_update: Frame_Index,
}


Command_Variant :: union {
	^Command_Jump,
	^Command_Clip,
	^Command_Rect,
	^Command_Text,
	^Command_Icon,
	^Command_Line,
	^Command_Circle,
	^Command_Triangle,
	^Command_Image,
}
Command :: struct {
	variant: Command_Variant,
	size:    i32,
}
Command_Jump :: struct {
	using command: Command,
	dst:           rawptr,
}
Command_Clip :: struct {
	using command: Command,
	rect:          Rect,
}
Command_Rect :: struct {
	using command: Command,
	rect:          Rect,
	color:         Color,
	radius:        f32,
	thickness:     f32,
	kind:          Shape_Kind,
}
Command_Text :: struct {
	using command: Command,
	font:          Font,
	pos:           Vec2,
	color:         Color,
	str:           string, /* + string data (VLA) */
}
Command_Icon :: struct {
	using command: Command,
	rect:          Rect,
	id:            Icon,
	color:         Color,
}
Command_Line :: struct {
	using command: Command,
	a, b:          [2]f32,
	thickness:     f32,
	color:         Color,
}
Command_Circle :: struct {
	using command: Command,
	center:        [2]f32,
	radius:        f32,
	color:         Color,
	kind:          Shape_Kind,
	thickness:     f32,
}
Command_Triangle :: struct {
	using command: Command,
	a, b, c:       [2]f32,
	color:         Color,
}
Command_Image :: struct {
	using command: Command,
	texture:       rl.Texture2D,
	source:        rl.Rectangle,
	dest:          rl.Rectangle,
	tint:          Color,
}


Layout_Type :: enum {
	NONE     = 0,
	RELATIVE = 1,
	ABSOLUTE = 2,
}

Layout :: struct {
	body, next:                  Rect,
	position, size, max:         Vec2,
	widths:                      [MAX_WIDTHS]i32,
	items, item_index, next_row: i32,
	next_type:                   Layout_Type,
	indent:                      i32,
}

Container :: struct {
	head, tail:   ^Command,
	rect, body:   Rect,
	content_size: Vec2,
	scroll:       Vec2,
	zindex:       i32,
	open:         b32,
}

Font_Info :: struct {
	font:    rl.Font,
	size:    f32,
	spacing: f32,
	owned:   bool,
}

Raylib_Config :: struct {
	font_size:    f32,
	mono_size:    f32,
	heading_size: f32,
	small_size:   f32,
	font_spacing: f32,
	ui_scale:     f32,
}

default_raylib_config :: proc() -> Raylib_Config {
	return Raylib_Config {
		font_size = 17,
		mono_size = 16,
		heading_size = 22,
		small_size = 13,
		font_spacing = 0.5,
		ui_scale = 1,
	}
}

Style :: struct {
	font:           Font,
	size:           Vec2,
	padding:        i32,
	spacing:        i32,
	indent:         i32,
	title_height:   i32,
	footer_height:  i32,
	scrollbar_size: i32,
	thumb_size:     i32,
	corner_radius:  f32,
	control_radius: f32,
	border_width:   f32,
	shadow_size:    i32,
	colors:         [Color_Type]Color,
}

Context :: struct {
	/* callbacks */
	text_width:                      proc(font: Font, str: string) -> i32,
	text_height:                     proc(font: Font) -> i32,
	draw_frame:                      proc(ctx: ^Context, rect: Rect, colorid: Color_Type),
	/* raylib backend */
	fonts:                           [Font_Role]Font_Info,
	raylib_config:                   Raylib_Config,
	raylib_ready:                    bool,
	/* core state */
	_style:                          Style,
	style:                           ^Style,
	hover_id, focus_id, last_id:     Id,
	last_rect:                       Rect,
	last_zindex:                     i32,
	updated_focus:                   b32,
	frame:                           Frame_Index,
	hover_root, next_hover_root:     ^Container,
	scroll_target:                   ^Container,
	number_edit_buf:                 [MAX_FMT]u8,
	number_edit_len:                 int,
	number_edit_id:                  Id,
	/* stacks */
	command_list:                    Stack(u8, COMMAND_LIST_SIZE),
	root_list:                       Stack(^Container, ROOT_LIST_SIZE),
	container_stack:                 Stack(^Container, CONTAINER_STACK_SIZE),
	clip_stack:                      Stack(Rect, CLIP_STACK_SIZE),
	id_stack:                        Stack(Id, ID_STACK_SIZE),
	layout_stack:                    Stack(Layout, LAYOUT_STACK_SIZE),
	/* retained state pools */
	container_pool:                  [CONTAINER_POOL_SIZE]Pool_Item,
	containers:                      [CONTAINER_POOL_SIZE]Container,
	treenode_pool:                   [TREENODE_POOL_SIZE]Pool_Item,
	/* input state */
	mouse_pos, last_mouse_pos:       Vec2,
	mouse_delta, scroll_delta:       Vec2,
	mouse_down_bits:                 Mouse_Set,
	mouse_pressed_bits:              Mouse_Set,
	mouse_released_bits:             Mouse_Set,
	key_down_bits, key_pressed_bits: Key_Set,
	_text_store:                     [MAX_TEXT_STORE]u8,
	text_input:                      strings.Builder, // uses `_text_store` as backing store with nil_allocator.
	textbox_state:                   textedit.State,
	textbox_offset:                  i32,
}

Stack :: struct($T: typeid, $N: int) {
	idx:   i32,
	items: [N]T,
}
push :: #force_inline proc(stk: ^$T/Stack($V, $N), val: V) {
	assert(stk.idx < len(stk.items))
	stk.items[stk.idx] = val
	stk.idx += 1
}
pop :: #force_inline proc(stk: ^$T/Stack($V, $N)) {
	assert(stk.idx > 0)
	stk.idx -= 1
}

unclipped_rect := Rect{0, 0, 0x1000000, 0x1000000}

default_style := Style {
	font = nil,
	size = {82, 18},
	padding = 8,
	spacing = 6,
	indent = 22,
	title_height = 34,
	footer_height = 18,
	scrollbar_size = 11,
	thumb_size = 20,
	corner_radius = 10,
	control_radius = 7,
	border_width = 1,
	shadow_size = 8,
	colors = {
		.TEXT = {229, 233, 240, 255},
		.TEXT_DIM = {154, 164, 178, 255},
		.TEXT_DISABLED = {94, 103, 116, 255},
		.SELECTION_BG = {59, 130, 246, 150},
		.BORDER = {49, 58, 73, 255},
		.BORDER_FOCUS = {96, 165, 250, 255},
		.WINDOW_BG = {20, 25, 34, 250},
		.WINDOW_SHADOW = {0, 0, 0, 105},
		.TITLE_BG = {27, 34, 46, 255},
		.TITLE_BG_ACTIVE = {31, 41, 55, 255},
		.TITLE_TEXT = {248, 250, 252, 255},
		.PANEL_BG = {17, 22, 30, 210},
		.BUTTON = {42, 51, 66, 255},
		.BUTTON_HOVER = {54, 65, 83, 255},
		.BUTTON_FOCUS = {37, 99, 235, 255},
		.BASE = {14, 19, 27, 255},
		.BASE_HOVER = {23, 30, 41, 255},
		.BASE_FOCUS = {28, 37, 50, 255},
		.ACCENT = {59, 130, 246, 255},
		.ACCENT_HOVER = {96, 165, 250, 255},
		.ACCENT_TEXT = {255, 255, 255, 255},
		.SUCCESS = {52, 211, 153, 255},
		.WARNING = {251, 191, 36, 255},
		.DANGER = {248, 113, 113, 255},
		.SCROLL_BASE = {12, 17, 24, 180},
		.SCROLL_THUMB = {71, 85, 105, 230},
		.PLOT_GRID = {71, 85, 105, 70},
		.PLOT_FILL = {59, 130, 246, 42},
		.CODE_BG = {10, 14, 20, 255},
		.CODE_GUTTER = {17, 23, 32, 255},
		.CODE_TEXT = {220, 226, 236, 255},
		.CODE_KEYWORD = {198, 120, 221, 255},
		.CODE_TYPE = {86, 182, 194, 255},
		.CODE_STRING = {152, 195, 121, 255},
		.CODE_NUMBER = {209, 154, 102, 255},
		.CODE_COMMENT = {92, 112, 130, 255},
		.CODE_PREPROCESSOR = {229, 192, 123, 255},
		.CODE_FUNCTION = {97, 175, 239, 255},
		.TOOLTIP_BG = {3, 7, 18, 245},
	},
}


apply_theme :: proc(ctx: ^Context, preset: Theme_Preset) {
	font := ctx.style.font
	ctx.style^ = default_style
	ctx.style.font = font
	if preset == .LIGHT {
		ctx.style.colors[.TEXT] = {31, 41, 55, 255}
		ctx.style.colors[.TEXT_DIM] = {100, 116, 139, 255}
		ctx.style.colors[.TEXT_DISABLED] = {148, 163, 184, 255}
		ctx.style.colors[.SELECTION_BG] = {96, 165, 250, 120}
		ctx.style.colors[.BORDER] = {203, 213, 225, 255}
		ctx.style.colors[.BORDER_FOCUS] = {37, 99, 235, 255}
		ctx.style.colors[.WINDOW_BG] = {248, 250, 252, 252}
		ctx.style.colors[.WINDOW_SHADOW] = {15, 23, 42, 55}
		ctx.style.colors[.TITLE_BG] = {241, 245, 249, 255}
		ctx.style.colors[.TITLE_BG_ACTIVE] = {226, 232, 240, 255}
		ctx.style.colors[.TITLE_TEXT] = {15, 23, 42, 255}
		ctx.style.colors[.PANEL_BG] = {255, 255, 255, 230}
		ctx.style.colors[.BUTTON] = {226, 232, 240, 255}
		ctx.style.colors[.BUTTON_HOVER] = {203, 213, 225, 255}
		ctx.style.colors[.BUTTON_FOCUS] = {59, 130, 246, 255}
		ctx.style.colors[.BASE] = {255, 255, 255, 255}
		ctx.style.colors[.BASE_HOVER] = {241, 245, 249, 255}
		ctx.style.colors[.BASE_FOCUS] = {239, 246, 255, 255}
		ctx.style.colors[.ACCENT] = {37, 99, 235, 255}
		ctx.style.colors[.ACCENT_HOVER] = {59, 130, 246, 255}
		ctx.style.colors[.ACCENT_TEXT] = {255, 255, 255, 255}
		ctx.style.colors[.SUCCESS] = {5, 150, 105, 255}
		ctx.style.colors[.WARNING] = {217, 119, 6, 255}
		ctx.style.colors[.DANGER] = {220, 38, 38, 255}
		ctx.style.colors[.SCROLL_BASE] = {226, 232, 240, 190}
		ctx.style.colors[.SCROLL_THUMB] = {148, 163, 184, 230}
		ctx.style.colors[.PLOT_GRID] = {100, 116, 139, 55}
		ctx.style.colors[.PLOT_FILL] = {37, 99, 235, 38}
		ctx.style.colors[.CODE_BG] = {248, 250, 252, 255}
		ctx.style.colors[.CODE_GUTTER] = {241, 245, 249, 255}
		ctx.style.colors[.CODE_TEXT] = {30, 41, 59, 255}
		ctx.style.colors[.CODE_KEYWORD] = {126, 34, 206, 255}
		ctx.style.colors[.CODE_TYPE] = {8, 145, 178, 255}
		ctx.style.colors[.CODE_STRING] = {22, 101, 52, 255}
		ctx.style.colors[.CODE_NUMBER] = {180, 83, 9, 255}
		ctx.style.colors[.CODE_COMMENT] = {100, 116, 139, 255}
		ctx.style.colors[.CODE_PREPROCESSOR] = {161, 98, 7, 255}
		ctx.style.colors[.CODE_FUNCTION] = {29, 78, 216, 255}
		ctx.style.colors[.TOOLTIP_BG] = {15, 23, 42, 245}
	}
	// Theme changes replace the style preset, so restore the caller's UI scale.
	set_ui_scale(ctx, ctx.raylib_config.ui_scale)
}

set_ui_scale :: proc(ctx: ^Context, scale: f32) {
	ui_scale := clamp(scale, 0.65, 3.0)
	ctx.raylib_config.ui_scale = ui_scale
	ctx.style.size = {i32(82 * ui_scale), i32(18 * ui_scale)}
	ctx.style.padding = max(3, i32(8 * ui_scale))
	ctx.style.spacing = max(2, i32(6 * ui_scale))
	ctx.style.indent = max(12, i32(22 * ui_scale))
	ctx.style.title_height = max(24, i32(34 * ui_scale))
	ctx.style.footer_height = max(14, i32(18 * ui_scale))
	ctx.style.scrollbar_size = max(8, i32(11 * ui_scale))
	ctx.style.thumb_size = max(14, i32(20 * ui_scale))
	ctx.style.corner_radius = 10 * ui_scale
	ctx.style.control_radius = 7 * ui_scale
	ctx.style.border_width = max(1, ui_scale)
	ctx.style.shadow_size = max(3, i32(8 * ui_scale))
}

expand_rect :: proc(rect: Rect, n: i32) -> Rect {
	return Rect{rect.x - n, rect.y - n, rect.w + n * 2, rect.h + n * 2}
}

intersect_rects :: proc(r1, r2: Rect) -> Rect {
	x1 := max(r1.x, r2.x)
	y1 := max(r1.y, r2.y)
	x2 := min(r1.x + r1.w, r2.x + r2.w)
	y2 := min(r1.y + r1.h, r2.y + r2.h)
	if x2 < x1 {x2 = x1}
	if y2 < y1 {y2 = y1}
	return Rect{x1, y1, x2 - x1, y2 - y1}
}

rect_overlaps_vec2 :: proc(r: Rect, p: Vec2) -> bool {
	return p.x >= r.x && p.x < r.x + r.w && p.y >= r.y && p.y < r.y + r.h
}

@(private)
default_draw_frame :: proc(ctx: ^Context, rect: Rect, colorid: Color_Type) {
	radius := ctx.style.control_radius
	if colorid == .WINDOW_BG ||
	   colorid == .TITLE_BG ||
	   colorid == .TITLE_BG_ACTIVE ||
	   colorid == .PANEL_BG {
		radius = ctx.style.corner_radius
	}
	if colorid == .WINDOW_BG && ctx.style.colors[.WINDOW_SHADOW].a > 0 {
		shadow := Rect{rect.x + 2, rect.y + ctx.style.shadow_size / 2, rect.w, rect.h}
		draw_rounded_rect(ctx, shadow, ctx.style.colors[.WINDOW_SHADOW], radius + 2)
	}
	draw_rounded_rect(ctx, rect, ctx.style.colors[colorid], radius)
	if colorid == .SCROLL_BASE ||
	   colorid == .SCROLL_THUMB ||
	   colorid == .TITLE_BG ||
	   colorid == .TITLE_BG_ACTIVE {
		return
	}
	border := ctx.style.colors[.BORDER]
	if border.a != 0 {
		draw_rounded_outline(ctx, rect, border, radius, ctx.style.border_width)
	}
}

init :: proc(
	ctx: ^Context,
	set_clipboard: proc(user_data: rawptr, text: string) -> (ok: bool) = nil,
	get_clipboard: proc(user_data: rawptr) -> (text: string, ok: bool) = nil,
	clipboard_user_data: rawptr = nil,
) {
	ctx^ = {} // zero memory
	ctx.draw_frame = default_draw_frame
	ctx._style = default_style
	ctx.style = &ctx._style
	ctx.text_input = strings.builder_from_bytes(ctx._text_store[:])

	ctx.textbox_state.set_clipboard = set_clipboard
	ctx.textbox_state.get_clipboard = get_clipboard
	ctx.textbox_state.clipboard_user_data = clipboard_user_data
}

begin :: proc(ctx: ^Context) {
	assert(ctx.text_width != nil, "ctx.text_width is not set")
	assert(ctx.text_height != nil, "ctx.text_height is not set")
	ctx.command_list.idx = 0
	ctx.root_list.idx = 0
	ctx.scroll_target = nil
	ctx.hover_root = ctx.next_hover_root
	ctx.next_hover_root = nil
	ctx.mouse_delta.x = ctx.mouse_pos.x - ctx.last_mouse_pos.x
	ctx.mouse_delta.y = ctx.mouse_pos.y - ctx.last_mouse_pos.y
	ctx.frame += 1
}

end :: proc(ctx: ^Context) {
	/* check stacks */
	assert(ctx.container_stack.idx == 0)
	assert(ctx.clip_stack.idx == 0)
	assert(ctx.id_stack.idx == 0)
	assert(ctx.layout_stack.idx == 0)

	/* handle scroll input */
	if ctx.scroll_target != nil {
		ctx.scroll_target.scroll.x += ctx.scroll_delta.x
		ctx.scroll_target.scroll.y += ctx.scroll_delta.y
	}

	/* unset focus if focus id was not touched this frame */
	if !ctx.updated_focus {
		ctx.focus_id = 0
	}
	ctx.updated_focus = false

	/* bring hover root to front if mouse was pressed */
	if mouse_pressed(ctx) &&
	   ctx.next_hover_root != nil &&
	   ctx.next_hover_root.zindex < ctx.last_zindex &&
	   ctx.next_hover_root.zindex >= 0 {
		bring_to_front(ctx, ctx.next_hover_root)
	}

	/* reset input state */
	ctx.key_pressed_bits = {} // clear
	strings.builder_reset(&ctx.text_input)
	ctx.mouse_pressed_bits = {} // clear
	ctx.mouse_released_bits = {} // clear
	ctx.scroll_delta = Vec2{0, 0}
	ctx.last_mouse_pos = ctx.mouse_pos

	/* sort root containers by zindex */
	n := ctx.root_list.idx
	sort.quick_sort_proc(ctx.root_list.items[:n], proc(a, b: ^Container) -> int {
		return int(a.zindex) - int(b.zindex)
	})

	/* set root container jump commands */
	for i: i32 = 0; i < n; i += 1 {
		cnt := ctx.root_list.items[i]
		/* if this is the first container then make the first command jump to it.
		** otherwise set the previous container's tail to jump to this one */
		if i == 0 {
			cmd := (^Command_Jump)(&ctx.command_list.items[0])
			cmd.dst = rawptr(uintptr(cnt.head) + size_of(Command_Jump))
		} else {
			prev := ctx.root_list.items[i - 1]
			prev.tail.variant.(^Command_Jump).dst = rawptr(
				uintptr(cnt.head) + size_of(Command_Jump),
			)
		}
		/* make the last container's tail jump to the end of command list */
		if i == n - 1 {
			cnt.tail.variant.(^Command_Jump).dst = rawptr(
				&ctx.command_list.items[ctx.command_list.idx],
			)
		}
	}
}

set_focus :: proc(ctx: ^Context, id: Id) {
	ctx.focus_id = id
	ctx.updated_focus = true
}


get_id :: proc {
	get_id_string,
	get_id_bytes,
	get_id_rawptr,
	get_id_uintptr,
}
get_id_string :: #force_inline proc(ctx: ^Context, str: string) -> Id {return get_id_bytes(
		ctx,
		transmute([]byte)str,
	)}
get_id_rawptr :: #force_inline proc(
	ctx: ^Context,
	data: rawptr,
	size: int,
) -> Id {return get_id_bytes(ctx, ([^]u8)(data)[:size])}
get_id_uintptr :: #force_inline proc(ctx: ^Context, ptr: uintptr) -> Id {
	value := ptr
	return get_id_bytes(ctx, ([^]u8)(&value)[:size_of(value)])
}
get_id_bytes :: proc(ctx: ^Context, bytes: []byte) -> Id {
	/* 32bit fnv-1a hash */
	HASH_INITIAL :: 2166136261
	hash :: proc(hash: ^Id, data: []byte) {
		size := len(data)
		cptr := ([^]u8)(raw_data(data))
		for ; size > 0; size -= 1 {
			hash^ = Id(u32(hash^) ~ u32(cptr[0])) * 16777619
			cptr = cptr[1:]
		}
	}

	idx := ctx.id_stack.idx
	res := ctx.id_stack.items[idx - 1] if idx > 0 else HASH_INITIAL
	hash(&res, bytes)
	ctx.last_id = res
	return res
}

push_id :: proc {
	push_id_string,
	push_id_bytes,
	push_id_rawptr,
	push_id_uintptr,
}
push_id_string :: #force_inline proc(ctx: ^Context, str: string) {push(
		&ctx.id_stack,
		get_id(ctx, str),
	)}
push_id_rawptr :: #force_inline proc(ctx: ^Context, data: rawptr, size: int) {push(
		&ctx.id_stack,
		get_id(ctx, data, size),
	)}
push_id_uintptr :: #force_inline proc(ctx: ^Context, ptr: uintptr) {push(
		&ctx.id_stack,
		get_id(ctx, ptr),
	)}
push_id_bytes :: #force_inline proc(ctx: ^Context, bytes: []byte) {push(
		&ctx.id_stack,
		get_id(ctx, bytes),
	)}

pop_id :: proc(ctx: ^Context) {
	pop(&ctx.id_stack)
}

push_clip_rect :: proc(ctx: ^Context, rect: Rect) {
	last := get_clip_rect(ctx)
	push(&ctx.clip_stack, intersect_rects(rect, last))
}

pop_clip_rect :: proc(ctx: ^Context) {
	pop(&ctx.clip_stack)
}

get_clip_rect :: proc(ctx: ^Context) -> Rect {
	assert(ctx.clip_stack.idx > 0)
	return ctx.clip_stack.items[ctx.clip_stack.idx - 1]
}

check_clip :: proc(ctx: ^Context, r: Rect) -> Clip {
	cr := get_clip_rect(ctx)
	if r.x > cr.x + cr.w || r.x + r.w < cr.x || r.y > cr.y + cr.h || r.y + r.h < cr.y {
		return .ALL
	}
	if r.x >= cr.x && r.x + r.w <= cr.x + cr.w && r.y >= cr.y && r.y + r.h <= cr.y + cr.h {
		return .NONE
	}
	return .PART
}

get_layout :: proc(ctx: ^Context) -> ^Layout {
	return &ctx.layout_stack.items[ctx.layout_stack.idx - 1]
}

@(private)
push_layout :: proc(ctx: ^Context, body: Rect, scroll: Vec2) {
	layout: Layout
	layout.body = Rect{body.x - scroll.x, body.y - scroll.y, body.w, body.h}
	layout.max = Vec2{-0x1000000, -0x1000000}
	push(&ctx.layout_stack, layout)
	layout_row(ctx, {0})
}

@(private)
pop_container :: proc(ctx: ^Context) {
	cnt := get_current_container(ctx)
	layout := get_layout(ctx)
	cnt.content_size.x = layout.max.x - layout.body.x
	cnt.content_size.y = layout.max.y - layout.body.y
	/* pop container, layout and id */
	pop(&ctx.container_stack)
	pop(&ctx.layout_stack)
	pop_id(ctx)
}

get_current_container :: proc(ctx: ^Context) -> ^Container {
	assert(ctx.container_stack.idx > 0)
	return ctx.container_stack.items[ctx.container_stack.idx - 1]
}

@(private)
internal_get_container :: proc(ctx: ^Context, id: Id, opt: Options) -> ^Container {
	/* try to get existing container from pool */
	idx, ok := pool_get(ctx, ctx.container_pool[:], id)
	if ok {
		if ctx.containers[idx].open || .CLOSED not_in opt {
			pool_update(ctx, &ctx.container_pool[idx])
		}
		return &ctx.containers[idx]
	}
	if .CLOSED in opt {return nil}
	/* container not found in pool: init new container */
	idx = pool_init(ctx, ctx.container_pool[:], id)
	cnt := &ctx.containers[idx]
	cnt^ = {} // clear memory
	cnt.open = true
	bring_to_front(ctx, cnt)
	return cnt
}

get_container :: proc(ctx: ^Context, name: string, opt := Options{}) -> ^Container {
	id := get_id(ctx, name)
	return internal_get_container(ctx, id, opt)
}

bring_to_front :: proc(ctx: ^Context, cnt: ^Container) {
	ctx.last_zindex += 1
	cnt.zindex = ctx.last_zindex
}

/*============================================================================
** pool
**============================================================================*/

pool_init :: proc(ctx: ^Context, items: []Pool_Item, id: Id) -> int {
	f := ctx.frame
	n := -1
	for _, i in items {
		if items[i].last_update < f {
			f = items[i].last_update
			n = i
		}
	}
	assert(n > -1)
	items[n].id = id
	pool_update(ctx, &items[n])
	return n
}

pool_get :: proc(ctx: ^Context, items: []Pool_Item, id: Id) -> (int, bool) {
	for _, i in items {
		if items[i].id == id {
			return i, true
		}
	}
	return -1, false
}

pool_update :: proc(ctx: ^Context, item: ^Pool_Item) {
	item.last_update = ctx.frame
}

/*============================================================================
** input handlers
**============================================================================*/

input_mouse_move :: proc(ctx: ^Context, x, y: i32) {
	ctx.mouse_pos = Vec2{x, y}
}

input_mouse_down :: proc(ctx: ^Context, x, y: i32, btn: Mouse) {
	input_mouse_move(ctx, x, y)
	ctx.mouse_down_bits += {btn}
	ctx.mouse_pressed_bits += {btn}
}

input_mouse_up :: proc(ctx: ^Context, x, y: i32, btn: Mouse) {
	input_mouse_move(ctx, x, y)
	ctx.mouse_down_bits -= {btn}
	ctx.mouse_released_bits += {btn}
}

input_scroll :: proc(ctx: ^Context, x, y: i32) {
	ctx.scroll_delta.x += x
	ctx.scroll_delta.y += y
}

input_key_down :: proc(ctx: ^Context, key: Key) {
	ctx.key_pressed_bits += {key}
	ctx.key_down_bits += {key}
}

input_key_up :: proc(ctx: ^Context, key: Key) {
	ctx.key_down_bits -= {key}
}

input_text :: proc(ctx: ^Context, text: string) {
	strings.write_string(&ctx.text_input, text)
}

/*============================================================================
** commandlist
**============================================================================*/

push_command :: proc(ctx: ^Context, $Type: typeid, extra_size := 0) -> ^Type {
	size := i32(size_of(Type) + extra_size)
	cmd := transmute(^Type)&ctx.command_list.items[ctx.command_list.idx]
	assert(ctx.command_list.idx + size < COMMAND_LIST_SIZE)
	ctx.command_list.idx += size
	cmd.variant = cmd
	cmd.size = size
	return cmd
}

next_command :: proc "contextless" (ctx: ^Context, pcmd: ^^Command) -> bool {
	cmd := pcmd^
	defer pcmd^ = cmd
	if cmd != nil {
		cmd = (^Command)(uintptr(cmd) + uintptr(cmd.size))
	} else {
		cmd = (^Command)(&ctx.command_list.items[0])
	}
	invalid_command :: #force_inline proc "contextless" (ctx: ^Context) -> ^Command {
		return (^Command)(&ctx.command_list.items[ctx.command_list.idx])
	}
	for cmd != invalid_command(ctx) {
		if jmp, ok := cmd.variant.(^Command_Jump); ok {
			cmd = (^Command)(jmp.dst)
			continue
		}
		return true
	}
	return false
}

next_command_iterator :: proc "contextless" (
	ctx: ^Context,
	pcm: ^^Command,
) -> (
	Command_Variant,
	bool,
) {
	if next_command(ctx, pcm) {
		return pcm^.variant, true
	}
	return nil, false
}

@(private)
push_jump :: proc(ctx: ^Context, dst: ^Command) -> ^Command {
	cmd := push_command(ctx, Command_Jump)
	cmd.dst = dst
	return cmd
}

set_clip :: proc(ctx: ^Context, rect: Rect) {
	cmd := push_command(ctx, Command_Clip)
	cmd.rect = rect
}

draw_rect :: proc(ctx: ^Context, rect: Rect, color: Color) {
	clipped_rect := intersect_rects(rect, get_clip_rect(ctx))
	if clipped_rect.w > 0 && clipped_rect.h > 0 {
		cmd := push_command(ctx, Command_Rect)
		cmd.rect = clipped_rect
		cmd.color = color
		cmd.radius = 0
		cmd.thickness = 0
		cmd.kind = .FILL
	}
}

draw_rounded_rect :: proc(ctx: ^Context, rect: Rect, color: Color, radius: f32 = 6) {
	clipped := check_clip(ctx, rect)
	if clipped == .ALL do return
	if clipped == .PART do set_clip(ctx, get_clip_rect(ctx))
	cmd := push_command(ctx, Command_Rect)
	cmd.rect = rect
	cmd.color = color
	cmd.radius = max(radius, 0)
	cmd.thickness = 0
	cmd.kind = .FILL
	if clipped == .PART do set_clip(ctx, unclipped_rect)
}

draw_rounded_outline :: proc(
	ctx: ^Context,
	rect: Rect,
	color: Color,
	radius: f32 = 6,
	thickness: f32 = 1,
) {
	clipped := check_clip(ctx, rect)
	if clipped == .ALL do return
	if clipped == .PART do set_clip(ctx, get_clip_rect(ctx))
	cmd := push_command(ctx, Command_Rect)
	cmd.rect = rect
	cmd.color = color
	cmd.radius = max(radius, 0)
	cmd.thickness = max(thickness, 1)
	cmd.kind = .OUTLINE
	if clipped == .PART do set_clip(ctx, unclipped_rect)
}

draw_line :: proc(ctx: ^Context, a, b: [2]f32, color: Color, thickness: f32 = 1) {
	bounds := Rect {
		i32(min(a.x, b.x)),
		i32(min(a.y, b.y)),
		i32(abs(b.x - a.x)) + 2,
		i32(abs(b.y - a.y)) + 2,
	}
	clipped := check_clip(ctx, bounds)
	if clipped == .ALL do return
	if clipped == .PART do set_clip(ctx, get_clip_rect(ctx))
	cmd := push_command(ctx, Command_Line)
	cmd.a, cmd.b = a, b
	cmd.color = color
	cmd.thickness = max(thickness, 1)
	if clipped == .PART do set_clip(ctx, unclipped_rect)
}

draw_circle :: proc(ctx: ^Context, center: [2]f32, radius: f32, color: Color) {
	r := Rect{i32(center.x - radius), i32(center.y - radius), i32(radius * 2), i32(radius * 2)}
	clipped := check_clip(ctx, r)
	if clipped == .ALL do return
	if clipped == .PART do set_clip(ctx, get_clip_rect(ctx))
	cmd := push_command(ctx, Command_Circle)
	cmd.center = center
	cmd.radius = radius
	cmd.color = color
	cmd.kind = .FILL
	cmd.thickness = 0
	if clipped == .PART do set_clip(ctx, unclipped_rect)
}

draw_circle_outline :: proc(
	ctx: ^Context,
	center: [2]f32,
	radius: f32,
	color: Color,
	thickness: f32 = 1,
) {
	r := Rect{i32(center.x - radius), i32(center.y - radius), i32(radius * 2), i32(radius * 2)}
	clipped := check_clip(ctx, r)
	if clipped == .ALL do return
	if clipped == .PART do set_clip(ctx, get_clip_rect(ctx))
	cmd := push_command(ctx, Command_Circle)
	cmd.center = center
	cmd.radius = radius
	cmd.color = color
	cmd.kind = .OUTLINE
	cmd.thickness = max(thickness, 1)
	if clipped == .PART do set_clip(ctx, unclipped_rect)
}

draw_triangle :: proc(ctx: ^Context, a, b, c: [2]f32, color: Color) {
	min_x := min(a.x, min(b.x, c.x))
	min_y := min(a.y, min(b.y, c.y))
	max_x := max(a.x, max(b.x, c.x))
	max_y := max(a.y, max(b.y, c.y))
	bounds := Rect{i32(min_x), i32(min_y), i32(max_x - min_x) + 2, i32(max_y - min_y) + 2}
	clipped := check_clip(ctx, bounds)
	if clipped == .ALL do return
	if clipped == .PART do set_clip(ctx, get_clip_rect(ctx))
	cmd := push_command(ctx, Command_Triangle)
	cmd.a, cmd.b, cmd.c = a, b, c
	cmd.color = color
	if clipped == .PART do set_clip(ctx, unclipped_rect)
}

draw_image :: proc(
	ctx: ^Context,
	texture: rl.Texture2D,
	source, dest: rl.Rectangle,
	tint: Color = {255, 255, 255, 255},
) {
	r := Rect{i32(dest.x), i32(dest.y), i32(dest.width), i32(dest.height)}
	clipped := check_clip(ctx, r)
	if clipped == .ALL do return
	if clipped == .PART do set_clip(ctx, get_clip_rect(ctx))
	cmd := push_command(ctx, Command_Image)
	cmd.texture = texture
	cmd.source = source
	cmd.dest = dest
	cmd.tint = tint
	if clipped == .PART do set_clip(ctx, unclipped_rect)
}

draw_box :: proc(ctx: ^Context, rect: Rect, color: Color) {
	draw_rect(ctx, Rect{rect.x + 1, rect.y, rect.w - 2, 1}, color)
	draw_rect(ctx, Rect{rect.x + 1, rect.y + rect.h - 1, rect.w - 2, 1}, color)
	draw_rect(ctx, Rect{rect.x, rect.y, 1, rect.h}, color)
	draw_rect(ctx, Rect{rect.x + rect.w - 1, rect.y, 1, rect.h}, color)
}

draw_text :: proc(ctx: ^Context, font: Font, str: string, pos: Vec2, color: Color) {
	rect := Rect{pos.x, pos.y, ctx.text_width(font, str), ctx.text_height(font)}
	clipped := check_clip(ctx, rect)
	switch clipped {
	case .NONE: // okay
	case .ALL:
		return
	case .PART:
		set_clip(ctx, get_clip_rect(ctx))
	}
	/* Add a trailing NUL so the Raylib renderer can pass command text directly
	   without allocating a temporary C string for every label every frame. */
	text_cmd := push_command(ctx, Command_Text, len(str) + 1)
	text_cmd.pos = pos
	text_cmd.color = color
	text_cmd.font = font
	dst_bytes := ([^]byte)(text_cmd)[size_of(Command_Text):][:len(str) + 1]
	copy(dst_bytes[:len(str)], str)
	dst_bytes[len(str)] = 0
	text_cmd.str = string(dst_bytes[:len(str)])
	/* reset clipping if it was set */
	if clipped != .NONE {
		set_clip(ctx, unclipped_rect)
	}
}

draw_icon :: proc(ctx: ^Context, id: Icon, rect: Rect, color: Color) {
	/* do clip command if the rect isn't fully contained within the cliprect */
	clipped := check_clip(ctx, rect)
	switch clipped {
	case .NONE: // okay
	case .ALL:
		return
	case .PART:
		set_clip(ctx, get_clip_rect(ctx))
	}
	/* do icon command */
	cmd := push_command(ctx, Command_Icon)
	cmd.id = id
	cmd.rect = rect
	cmd.color = color
	/* reset clipping if it was set */
	if clipped != .NONE {
		set_clip(ctx, unclipped_rect)
	}
}

/*============================================================================
** layout
**============================================================================*/

layout_begin_column :: proc(ctx: ^Context) {
	push_layout(ctx, layout_next(ctx), Vec2{0, 0})
}

layout_end_column :: proc(ctx: ^Context) {
	b := get_layout(ctx)
	pop(&ctx.layout_stack)
	/* inherit position/next_row/max from child layout if they are greater */
	a := get_layout(ctx)
	a.position.x = max(a.position.x, b.position.x + b.body.x - a.body.x)
	a.next_row = max(a.next_row, b.next_row + b.body.y - a.body.y)
	a.max.x = max(a.max.x, b.max.x)
	a.max.y = max(a.max.y, b.max.y)
}

@(deferred_in = layout_end_column)
layout_column :: proc(ctx: ^Context) -> bool {
	layout_begin_column(ctx)
	return true
}

layout_row :: proc(ctx: ^Context, widths: []i32, height: i32 = 0) {
	layout := get_layout(ctx)
	items := len(widths)
	if len(widths) > 0 {
		items = copy(layout.widths[:], widths[:])
	}
	layout.items = i32(items)
	layout.position = Vec2{layout.indent, layout.next_row}
	layout.size.y = height
	layout.item_index = 0
}

layout_row_items :: proc(ctx: ^Context, items: i32, height: i32 = 0) {
	layout := get_layout(ctx)
	layout.items = items
	layout.position = Vec2{layout.indent, layout.next_row}
	layout.size.y = height
	layout.item_index = 0
}


layout_width :: proc(ctx: ^Context, width: i32) {
	get_layout(ctx).size.x = width
}

layout_height :: proc(ctx: ^Context, height: i32) {
	get_layout(ctx).size.y = height
}

layout_set_next :: proc(ctx: ^Context, r: Rect, relative: bool) {
	layout := get_layout(ctx)
	layout.next = r
	layout.next_type = .RELATIVE if relative else .ABSOLUTE
}

layout_next :: proc(ctx: ^Context) -> (res: Rect) {
	layout := get_layout(ctx)
	style := ctx.style
	defer ctx.last_rect = res

	if layout.next_type != .NONE {
		/* handle rect set by `layout_set_next` */
		type := layout.next_type
		layout.next_type = .NONE
		res = layout.next
		if type == .ABSOLUTE {
			return
		}
	} else {
		/* handle next row */
		if layout.item_index == layout.items {
			layout_row_items(ctx, layout.items, layout.size.y)
		}

		/* position */
		res.x = layout.position.x
		res.y = layout.position.y

		/* size */
		res.w = layout.items > 0 ? layout.widths[layout.item_index] : layout.size.x
		res.h = layout.size.y
		if res.w == 0 {res.w = style.size.x + style.padding * 2}
		if res.h == 0 {res.h = style.size.y + style.padding * 2}
		if res.w < 0 {res.w += layout.body.w - res.x + 1}
		if res.h < 0 {res.h += layout.body.h - res.y + 1}

		layout.item_index += 1
	}

	/* update position */
	layout.position.x += res.w + style.spacing
	layout.next_row = max(layout.next_row, res.y + res.h + style.spacing)

	/* apply body offset */
	res.x += layout.body.x
	res.y += layout.body.y

	/* update max position */
	layout.max.x = max(layout.max.x, res.x + res.w)
	layout.max.y = max(layout.max.y, res.y + res.h)
	return
}

/*============================================================================
** controls
**============================================================================*/

@(private)
in_hover_root :: proc(ctx: ^Context) -> bool {
	for i := ctx.container_stack.idx - 1; i >= 0; i -= 1 {
		if ctx.container_stack.items[i] == ctx.hover_root {
			return true
		}
		/* only root containers have their `head` field set; stop searching if we've
		** reached the current root container */
		if ctx.container_stack.items[i].head != nil {
			break
		}
	}
	return false
}

draw_control_frame :: proc(
	ctx: ^Context,
	id: Id,
	rect: Rect,
	colorid: Color_Type,
	opt := Options{},
) {
	if .NO_FRAME in opt {
		return
	}
	assert(colorid == .BUTTON || colorid == .BASE)
	frame_color := Color_Type(
		int(colorid) + int((ctx.focus_id == id) ? 2 : (ctx.hover_id == id) ? 1 : 0),
	)
	ctx.draw_frame(ctx, rect, frame_color)
}

draw_control_text :: proc(
	ctx: ^Context,
	str: string,
	rect: Rect,
	colorid: Color_Type,
	opt := Options{},
) {
	pos: Vec2
	font := ctx.style.font
	tw := ctx.text_width(font, str)
	push_clip_rect(ctx, rect)
	pos.y = rect.y + (rect.h - ctx.text_height(font)) / 2
	if .ALIGN_CENTER in opt {
		pos.x = rect.x + (rect.w - tw) / 2
	} else if .ALIGN_RIGHT in opt {
		pos.x = rect.x + rect.w - tw - ctx.style.padding
	} else {
		pos.x = rect.x + ctx.style.padding
	}
	draw_text(ctx, font, str, pos, ctx.style.colors[colorid])
	pop_clip_rect(ctx)
}

mouse_over :: proc(ctx: ^Context, rect: Rect) -> bool {
	return(
		rect_overlaps_vec2(rect, ctx.mouse_pos) &&
		rect_overlaps_vec2(get_clip_rect(ctx), ctx.mouse_pos) &&
		in_hover_root(ctx) \
	)
}

update_control :: proc(ctx: ^Context, id: Id, rect: Rect, opt := Options{}) {
	mouseover := mouse_over(ctx, rect)

	if ctx.focus_id == id {
		ctx.updated_focus = true
	}
	if .NO_INTERACT in opt {
		return
	}
	if mouseover && !mouse_down(ctx) {
		ctx.hover_id = id
	}

	if ctx.focus_id == id {
		if mouse_pressed(ctx) && !mouseover {
			set_focus(ctx, 0)
		}
		if !mouse_down(ctx) && .HOLD_FOCUS not_in opt {
			set_focus(ctx, 0)
		}
	}

	if ctx.hover_id == id {
		if mouse_pressed(ctx) {
			set_focus(ctx, id)
		} else if !mouseover {
			ctx.hover_id = 0
		}
	}
}

text :: proc(ctx: ^Context, text: string) {
	remaining := text
	font := ctx.style.font
	color := ctx.style.colors[.TEXT]
	layout_begin_column(ctx)
	layout_row(ctx, {-1}, ctx.text_height(font))
	for len(remaining) > 0 {
		w: i32
		start: int
		end := len(remaining)
		r := layout_next(ctx)
		for ch, i in remaining {
			if ch == ' ' || ch == '\n' {
				word := remaining[start:i]
				w += ctx.text_width(font, word)
				if w > r.w && start != 0 {
					end = start
					break
				}
				w += ctx.text_width(font, remaining[i:i + 1])
				if ch == '\n' {
					end = i + 1
					break
				}
				start = i + 1
			}
		}
		draw_text(ctx, font, remaining[:end], Vec2{r.x, r.y}, color)
		remaining = remaining[end:]
	}
	layout_end_column(ctx)
}

label :: proc(ctx: ^Context, text: string) {
	draw_control_text(ctx, text, layout_next(ctx), .TEXT)
}

button :: proc(
	ctx: ^Context,
	label: string,
	icon: Icon = .NONE,
	opt: Options = {.ALIGN_CENTER},
) -> (
	res: Result_Set,
) {
	id := len(label) > 0 ? get_id(ctx, label) : get_id(ctx, uintptr(icon))
	r := layout_next(ctx)
	update_control(ctx, id, r, opt)
	/* handle click */
	if ctx.mouse_pressed_bits == {.LEFT} && ctx.focus_id == id {
		res += {.SUBMIT}
	}
	/* draw */
	draw_control_frame(ctx, id, r, .BUTTON, opt)
	if len(label) > 0 {
		draw_control_text(ctx, label, r, .TEXT, opt)
	}
	if icon != .NONE {
		draw_icon(ctx, icon, r, ctx.style.colors[.TEXT])
	}
	return
}

checkbox :: proc(ctx: ^Context, label: string, state: ^bool) -> (res: Result_Set) {
	id := get_id(ctx, uintptr(state))
	r := layout_next(ctx)
	box := Rect{r.x, r.y, r.h, r.h}
	update_control(ctx, id, r, {})
	/* handle click */
	if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
		res += {.CHANGE}
		state^ = !state^
	}
	/* draw */
	draw_control_frame(ctx, id, box, .BASE, {})
	if state^ {
		draw_icon(ctx, .CHECK, box, ctx.style.colors[.TEXT])
	}
	r = Rect{r.x + box.w, r.y, r.w - box.w, r.h}
	draw_control_text(ctx, label, r, .TEXT)
	return
}

textbox_raw :: proc(
	ctx: ^Context,
	textbuf: []u8,
	textlen: ^int,
	id: Id,
	r: Rect,
	opt := Options{},
) -> (
	res: Result_Set,
) {
	update_control(ctx, id, r, opt | {.HOLD_FOCUS})

	font := ctx.style.font

	if ctx.focus_id == id {
		/* create a builder backed by the user's buffer */
		builder := strings.builder_from_bytes(textbuf)
		non_zero_resize(&builder.buf, textlen^)
		ctx.textbox_state.builder = &builder
		if ctx.textbox_state.id != u64(id) {
			ctx.textbox_state.id = u64(id)
			ctx.textbox_state.selection = {}
		}

		/* check selection bounds */
		if ctx.textbox_state.selection[0] > textlen^ || ctx.textbox_state.selection[1] > textlen^ {
			ctx.textbox_state.selection = {}
		}

		/* handle text input */
		if strings.builder_len(ctx.text_input) > 0 {
			if textedit.input_text(&ctx.textbox_state, strings.to_string(ctx.text_input)) > 0 {
				textlen^ = strings.builder_len(builder)
				res += {.CHANGE}
			}
		}
		/* handle ctrl+a */
		if .A in ctx.key_pressed_bits &&
		   .CTRL in ctx.key_down_bits &&
		   .ALT not_in ctx.key_down_bits {
			ctx.textbox_state.selection = {textlen^, 0}
		}
		/* handle ctrl+x */
		if .X in ctx.key_pressed_bits &&
		   .CTRL in ctx.key_down_bits &&
		   .ALT not_in ctx.key_down_bits {
			if textedit.cut(&ctx.textbox_state) {
				textlen^ = strings.builder_len(builder)
				res += {.CHANGE}
			}
		}
		/* handle ctrl+c */
		if .C in ctx.key_pressed_bits &&
		   .CTRL in ctx.key_down_bits &&
		   .ALT not_in ctx.key_down_bits {
			textedit.copy(&ctx.textbox_state)
		}
		/* handle ctrl+v */
		if .V in ctx.key_pressed_bits &&
		   .CTRL in ctx.key_down_bits &&
		   .ALT not_in ctx.key_down_bits {
			if textedit.paste(&ctx.textbox_state) {
				textlen^ = strings.builder_len(builder)
				res += {.CHANGE}
			}
		}
		/* handle left/right */
		if .LEFT in ctx.key_pressed_bits {
			move: textedit.Translation = .Word_Left if .CTRL in ctx.key_down_bits else .Left
			if .SHIFT in ctx.key_down_bits {
				textedit.select_to(&ctx.textbox_state, move)
			} else {
				textedit.move_to(&ctx.textbox_state, move)
			}
		}
		if .RIGHT in ctx.key_pressed_bits {
			move: textedit.Translation = .Word_Right if .CTRL in ctx.key_down_bits else .Right
			if .SHIFT in ctx.key_down_bits {
				textedit.select_to(&ctx.textbox_state, move)
			} else {
				textedit.move_to(&ctx.textbox_state, move)
			}
		}
		/* handle home/end */
		if .HOME in ctx.key_pressed_bits {
			if .SHIFT in ctx.key_down_bits {
				textedit.select_to(&ctx.textbox_state, .Start)
			} else {
				textedit.move_to(&ctx.textbox_state, .Start)
			}
		}
		if .END in ctx.key_pressed_bits {
			if .SHIFT in ctx.key_down_bits {
				textedit.select_to(&ctx.textbox_state, .End)
			} else {
				textedit.move_to(&ctx.textbox_state, .End)
			}
		}
		/* handle backspace/delete */
		if .BACKSPACE in ctx.key_pressed_bits && textlen^ > 0 {
			move: textedit.Translation = .Word_Left if .CTRL in ctx.key_down_bits else .Left
			textedit.delete_to(&ctx.textbox_state, move)
			textlen^ = strings.builder_len(builder)
			res += {.CHANGE}
		}
		if .DELETE in ctx.key_pressed_bits && textlen^ > 0 {
			move: textedit.Translation = .Word_Right if .CTRL in ctx.key_down_bits else .Right
			textedit.delete_to(&ctx.textbox_state, move)
			textlen^ = strings.builder_len(builder)
			res += {.CHANGE}
		}
		/* handle return */
		if .RETURN in ctx.key_pressed_bits {
			set_focus(ctx, 0)
			res += {.SUBMIT}
		}

		/* handle click/drag */
		if .LEFT in ctx.mouse_down_bits {
			idx := textlen^
			for i in 0 ..< textlen^ {
				/* skip continuation bytes */
				if textbuf[i] >= 0x80 && textbuf[i] < 0xc0 {
					continue
				}
				if ctx.mouse_pos.x <
				   r.x + ctx.textbox_offset + ctx.text_width(font, string(textbuf[:i])) {
					idx = i
					break
				}
			}
			ctx.textbox_state.selection[0] = idx
			if .LEFT in ctx.mouse_pressed_bits && .SHIFT not_in ctx.key_down_bits {
				ctx.textbox_state.selection[1] = idx
			}
		}
	}

	textstr := string(textbuf[:textlen^])

	/* draw */
	draw_control_frame(ctx, id, r, .BASE, opt)
	if ctx.focus_id == id {
		text_color := ctx.style.colors[.TEXT]
		sel_color := ctx.style.colors[.SELECTION_BG]
		textw := ctx.text_width(font, textstr)
		texth := ctx.text_height(font)
		headx := ctx.text_width(font, textstr[:ctx.textbox_state.selection[0]])
		tailx := ctx.text_width(font, textstr[:ctx.textbox_state.selection[1]])
		ofmin := max(ctx.style.padding - headx, r.w - textw - ctx.style.padding)
		ofmax := min(r.w - headx - ctx.style.padding, ctx.style.padding)
		ctx.textbox_offset = clamp(ctx.textbox_offset, ofmin, ofmax)
		textx := r.x + ctx.textbox_offset
		texty := r.y + (r.h - texth) / 2
		push_clip_rect(ctx, r)
		draw_rect(
			ctx,
			Rect{textx + min(headx, tailx), texty, abs(headx - tailx), texth},
			sel_color,
		)
		draw_text(ctx, font, textstr, Vec2{textx, texty}, text_color)
		draw_rect(ctx, Rect{textx + headx, texty, 1, texth}, text_color)
		pop_clip_rect(ctx)
	} else {
		draw_control_text(ctx, textstr, r, .TEXT, opt)
	}

	return
}

@(private)
parse_real :: #force_inline proc(s: string) -> (Real, bool) {
	f, ok := strconv.parse_f64(s)
	return Real(f), ok
}

number_textbox :: proc(ctx: ^Context, value: ^Real, r: Rect, id: Id, fmt_string: string) -> bool {
	if .LEFT in ctx.mouse_pressed_bits && .SHIFT in ctx.key_down_bits && mouse_over(ctx, r) {
		set_focus(ctx, id)
		ctx.hover_id = id
		ctx.number_edit_id = id
		nstr := fmt.bprintf(ctx.number_edit_buf[:], fmt_string, value^)
		ctx.number_edit_len = len(nstr)
	}
	if ctx.number_edit_id == id {
		res := textbox_raw(ctx, ctx.number_edit_buf[:], &ctx.number_edit_len, id, r, {})
		if .SUBMIT in res || ctx.focus_id != id {
			value^, _ = parse_real(string(ctx.number_edit_buf[:ctx.number_edit_len]))
			ctx.number_edit_id = 0
		} else {
			return true
		}
	}
	return false
}

textbox :: proc(ctx: ^Context, buf: []u8, textlen: ^int, opt := Options{}) -> Result_Set {
	id := get_id(ctx, uintptr(&buf[0]))
	r := layout_next(ctx)
	return textbox_raw(ctx, buf, textlen, id, r, opt)
}

slider :: proc(
	ctx: ^Context,
	value: ^Real,
	low, high: Real,
	step: Real = 0.0,
	fmt_string: string = SLIDER_FMT,
	opt: Options = {.ALIGN_CENTER},
) -> (
	res: Result_Set,
) {
	last := value^
	v := last
	id := get_id(ctx, uintptr(value))
	base := layout_next(ctx)

	/* handle text input mode */
	if number_textbox(ctx, &v, base, id, fmt_string) {
		return
	}

	/* handle normal mode */
	update_control(ctx, id, base, opt)

	/* Capture immediately on press. Relying only on hover_id makes a slider miss
	   presses which begin before the previous frame had marked it as hovered. */
	if .LEFT in ctx.mouse_pressed_bits && mouse_over(ctx, base) && .NO_INTERACT not_in opt {
		set_focus(ctx, id)
		ctx.hover_id = id
	}

	/* Keep the control captured for the whole drag, even when the pointer leaves
	   the track. The pointer is mapped to the thumb centre for intuitive dragging. */
	thumb_w := min(ctx.style.thumb_size, max(base.w, 1))
	travel := max(base.w - thumb_w, 1)
	value_range := high - low
	if ctx.focus_id == id && .LEFT in ctx.mouse_down_bits && value_range != 0 {
		thumb_x := clamp(ctx.mouse_pos.x - base.x - thumb_w / 2, 0, travel)
		v = low + Real(thumb_x) * value_range / Real(travel)
		if step > 0.0 {
			v = math.floor((v - low + step / 2) / step) * step + low
		}
	}

	/* clamp and store value, update res */
	if low <= high {
		v = clamp(v, low, high)
	} else {
		v = clamp(v, high, low)
	}
	value^ = v
	if last != v {
		res += {.CHANGE}
	}

	/* draw base */
	draw_control_frame(ctx, id, base, .BASE, opt)
	/* draw thumb */
	x: i32 = 0
	if value_range != 0 {
		x = i32((v - low) * Real(travel) / value_range)
	}
	thumb := Rect{base.x + clamp(x, 0, travel), base.y, thumb_w, base.h}
	draw_control_frame(ctx, id, thumb, .BUTTON, opt)
	/* draw text */
	text_buf: [4096]byte
	draw_control_text(ctx, fmt.bprintf(text_buf[:], fmt_string, v), base, .TEXT, opt)

	return
}

number :: proc(
	ctx: ^Context,
	value: ^Real,
	step: Real,
	fmt_string: string = SLIDER_FMT,
	opt: Options = {.ALIGN_CENTER},
) -> (
	res: Result_Set,
) {
	id := get_id(ctx, uintptr(value))
	base := layout_next(ctx)
	last := value^

	/* handle text input mode */
	if number_textbox(ctx, value, base, id, fmt_string) {
		return
	}

	/* handle normal mode */
	update_control(ctx, id, base, opt)
	if .LEFT in ctx.mouse_pressed_bits && mouse_over(ctx, base) && .NO_INTERACT not_in opt {
		set_focus(ctx, id)
		ctx.hover_id = id
	}

	/* handle input */
	if ctx.focus_id == id && .LEFT in ctx.mouse_down_bits {
		value^ += Real(ctx.mouse_delta.x) * step
	}
	/* set flag if value changed */
	if value^ != last {
		res += {.CHANGE}
	}

	/* draw base */
	draw_control_frame(ctx, id, base, .BASE, opt)
	/* draw text  */
	text_buf: [4096]byte
	draw_control_text(ctx, fmt.bprintf(text_buf[:], fmt_string, value^), base, .TEXT, opt)

	return
}

@(private)
_header :: proc(ctx: ^Context, label: string, is_treenode: bool, opt := Options{}) -> Result_Set {
	id := get_id(ctx, label)
	idx, active := pool_get(ctx, ctx.treenode_pool[:], id)
	expanded := .EXPANDED in opt ? !active : active
	layout_row(ctx, {-1})
	r := layout_next(ctx)
	update_control(ctx, id, r, {})
	/* handle click */
	if ctx.mouse_pressed_bits == {.LEFT} && ctx.focus_id == id {
		active = !active
	}
	/* update pool ref */
	if idx >= 0 {
		if active {
			pool_update(ctx, &ctx.treenode_pool[idx])
		} else {
			ctx.treenode_pool[idx] = {}
		}
	} else if active {
		pool_init(ctx, ctx.treenode_pool[:], id)
	}
	/* draw */
	if is_treenode {
		if ctx.hover_id == id {
			ctx.draw_frame(ctx, r, .BUTTON_HOVER)
		}
	} else {
		draw_control_frame(ctx, id, r, .BUTTON)
	}
	draw_icon(
		ctx,
		expanded ? .EXPANDED : .COLLAPSED,
		Rect{r.x, r.y, r.h, r.h},
		ctx.style.colors[.TEXT],
	)
	r.x += r.h - ctx.style.padding
	r.w -= r.h - ctx.style.padding
	draw_control_text(ctx, label, r, .TEXT)
	return expanded ? {.ACTIVE} : {}
}

header :: proc(ctx: ^Context, label: string, opt := Options{}) -> Result_Set {
	return _header(ctx, label, false, opt)
}

begin_treenode :: proc(ctx: ^Context, label: string, opt := Options{}) -> Result_Set {
	res := _header(ctx, label, true, opt)
	if .ACTIVE in res {
		get_layout(ctx).indent += ctx.style.indent
		push(&ctx.id_stack, ctx.last_id)
	}
	return res
}

end_treenode :: proc(ctx: ^Context) {
	get_layout(ctx).indent -= ctx.style.indent
	pop_id(ctx)
}


scoped_end_treenode :: proc(ctx: ^Context, _: string, _: Options, result_set: Result_Set) {
	if result_set != nil {
		end_treenode(ctx)
	}
}

/* This is scoped and is intended to be use in the condition of a if-statement */
@(deferred_in_out = scoped_end_treenode)
treenode :: proc(ctx: ^Context, label: string, opt := Options{}) -> Result_Set {
	return begin_treenode(ctx, label, opt)
}


@(private)
scrollbar :: proc(ctx: ^Context, cnt: ^Container, _b: ^Rect, cs: Vec2, id_string: string, i: int) {
	b := (^struct {
			pos, size: [2]i32,
		})(_b)
	#assert(size_of(b^) == size_of(_b^))

	/* only add scrollbar if content size is larger than body */
	maxscroll := cs[i] - b.size[i]
	contentsize := b.size[i]
	if maxscroll > 0 && contentsize > 0 {
		id := get_id(ctx, id_string)

		/* get sizing / positioning */
		base := b^
		base.pos[1 - i] = b.pos[1 - i] + b.size[1 - i]
		base.size[1 - i] = ctx.style.scrollbar_size

		/* handle input */
		update_control(ctx, id, transmute(Rect)base)
		if ctx.focus_id == id && .LEFT in ctx.mouse_down_bits {
			cnt.scroll[i] += ctx.mouse_delta[i] * cs[i] / base.size[i]
		}
		/* clamp scroll to limits */
		cnt.scroll[i] = clamp(cnt.scroll[i], 0, maxscroll)

		/* draw base and thumb */
		ctx.draw_frame(ctx, transmute(Rect)base, .SCROLL_BASE)
		thumb := base
		thumb.size[i] = max(ctx.style.thumb_size, base.size[i] * b.size[i] / cs[i])
		thumb.pos[i] += cnt.scroll[i] * (base.size[i] - thumb.size[i]) / maxscroll
		ctx.draw_frame(ctx, transmute(Rect)thumb, .SCROLL_THUMB)

		/* set this as the scroll_target (will get scrolled on mousewheel) */
		/* if the mouse is over it */
		if mouse_over(ctx, transmute(Rect)b^) {
			ctx.scroll_target = cnt
		}
	} else {
		cnt.scroll[i] = 0
	}
}

@(private)
scrollbars :: proc(ctx: ^Context, cnt: ^Container, body: ^Rect) {
	sz := ctx.style.scrollbar_size
	cs := cnt.content_size
	cs.x += ctx.style.padding * 2
	cs.y += ctx.style.padding * 2
	push_clip_rect(ctx, body^)
	/* resize body to make room for scrollbars */
	if cs.y > cnt.body.h {body.w -= sz}
	if cs.x > cnt.body.w {body.h -= sz}
	/* to create a horizontal or vertical scrollbar almost-identical code is
	** used; only the references to `x|y` `w|h` need to be switched */
	scrollbar(ctx, cnt, body, cs, "!scrollbarv", 1) // 1 = y,h
	scrollbar(ctx, cnt, body, cs, "!scrollbarh", 0) // 0 = x,w
	pop_clip_rect(ctx)
}

@(private)
push_container_body :: proc(ctx: ^Context, cnt: ^Container, body: Rect, opt := Options{}) {
	mutable_body := body
	if .NO_SCROLL not_in opt {
		scrollbars(ctx, cnt, &mutable_body)
	}
	push_layout(ctx, expand_rect(mutable_body, -ctx.style.padding), cnt.scroll)
	cnt.body = mutable_body
}

@(private)
begin_root_container :: proc(ctx: ^Context, cnt: ^Container) {
	push(&ctx.container_stack, cnt)
	/* push container to roots list and push head command */
	push(&ctx.root_list, cnt)
	cnt.head = push_jump(ctx, nil)
	/* set as hover root if the mouse is overlapping this container and it has a
	** higher zindex than the current hover root */
	if rect_overlaps_vec2(cnt.rect, ctx.mouse_pos) &&
	   (ctx.next_hover_root == nil || cnt.zindex > ctx.next_hover_root.zindex) {
		ctx.next_hover_root = cnt
	}
	/* clipping is reset here in case a root-container is made within
	** another root-containers's begin/end block; this prevents the inner
	** root-container being clipped to the outer */
	push(&ctx.clip_stack, unclipped_rect)
}

@(private)
end_root_container :: proc(ctx: ^Context) {
	/* push tail 'goto' jump command and set head 'skip' command. the final steps
	** on initing these are done in end() */
	cnt := get_current_container(ctx)
	cnt.tail = push_jump(ctx, nil)
	cnt.head.variant.(^Command_Jump).dst = &ctx.command_list.items[ctx.command_list.idx]
	/* pop base clip rect and container */
	pop_clip_rect(ctx)
	pop_container(ctx)
}

begin_window :: proc(ctx: ^Context, title: string, rect: Rect, opt := Options{}) -> bool {
	assert(title != "", "missing window title")
	id := get_id(ctx, title)
	cnt := internal_get_container(ctx, id, opt)
	if cnt == nil || !cnt.open {
		return false
	}
	push(&ctx.id_stack, id)

	if cnt.rect.w == 0 {
		cnt.rect = rect
	}
	begin_root_container(ctx, cnt)
	window_rect := cnt.rect
	body := cnt.rect

	/* draw frame */
	if .NO_FRAME not_in opt {
		ctx.draw_frame(ctx, window_rect, .WINDOW_BG)
	}

	/* do title bar */
	if .NO_TITLE not_in opt {
		tr := window_rect
		tr.h = ctx.style.title_height
		ctx.draw_frame(ctx, tr, cnt == ctx.hover_root ? .TITLE_BG_ACTIVE : .TITLE_BG)

		/* do title text */
		if .NO_TITLE not_in opt {
			tid := get_id(ctx, "!title")
			update_control(ctx, tid, tr, opt)
			draw_control_text(ctx, title, tr, .TITLE_TEXT, opt)
			if tid == ctx.focus_id && ctx.mouse_down_bits == {.LEFT} {
				cnt.rect.x += ctx.mouse_delta.x
				cnt.rect.y += ctx.mouse_delta.y
			}
			body.y += tr.h
			body.h -= tr.h
		}

		/* do `close` button */
		if .NO_CLOSE not_in opt {
			cid := get_id(ctx, "!close")
			r := Rect{tr.x + tr.w - tr.h, tr.y, tr.h, tr.h}
			tr.w -= r.w
			draw_icon(ctx, .CLOSE, r, ctx.style.colors[.TITLE_TEXT])
			update_control(ctx, cid, r, opt)
			if .LEFT in ctx.mouse_released_bits && cid == ctx.hover_id {
				cnt.open = false
			}
		}
	}

	/* do `resize` handle */
	if .NO_RESIZE not_in opt {
		sz := ctx.style.footer_height
		rid := get_id(ctx, "!resize")
		r := Rect{window_rect.x + window_rect.w - sz, window_rect.y + window_rect.h - sz, sz, sz}
		draw_icon(ctx, .RESIZE, r, ctx.style.colors[.TEXT])
		update_control(ctx, rid, r, opt)
		if rid == ctx.focus_id && .LEFT in ctx.mouse_down_bits {
			cnt.rect.w = max(96, cnt.rect.w + ctx.mouse_delta.x)
			cnt.rect.h = max(64, cnt.rect.h + ctx.mouse_delta.y)
		}
		body.h -= sz
	}

	push_container_body(ctx, cnt, body, opt)

	/* resize to content size */
	if .AUTO_SIZE in opt {
		r := get_layout(ctx).body
		cnt.rect.w = cnt.content_size.x + (cnt.rect.w - r.w)
		cnt.rect.h = cnt.content_size.y + (cnt.rect.h - r.h)
	}

	/* close if this is a popup window and elsewhere was clicked */
	if .POPUP in opt && mouse_pressed(ctx) && ctx.hover_root != cnt {
		cnt.open = false
	}

	push_clip_rect(ctx, cnt.body)
	return true
}

end_window :: proc(ctx: ^Context) {
	pop_clip_rect(ctx)
	end_root_container(ctx)
}


/* This is scoped and is intended to be use in the condition of a if-statement */
@(deferred_in_out = scoped_end_window)
window :: proc(ctx: ^Context, title: string, rect: Rect, opt := Options{}) -> bool {
	return begin_window(ctx, title, rect, opt)
}

scoped_end_window :: proc(ctx: ^Context, _: string, _: Rect, _: Options, ok: bool) {
	if ok {
		end_window(ctx)
	}
}

open_popup :: proc(ctx: ^Context, name: string) {
	cnt := get_container(ctx, name)
	/* set as hover root so popup isn't closed in begin_window()  */
	ctx.hover_root = cnt
	ctx.next_hover_root = cnt
	/* position at mouse cursor, open and bring-to-front */
	cnt.rect = Rect{ctx.mouse_pos.x, ctx.mouse_pos.y, 1, 1}
	cnt.open = true
	bring_to_front(ctx, cnt)
}

begin_popup :: proc(ctx: ^Context, name: string) -> bool {
	opt := Options{.POPUP, .AUTO_SIZE, .NO_RESIZE, .NO_SCROLL, .NO_TITLE, .CLOSED}
	return begin_window(ctx, name, Rect{}, opt)
}

end_popup :: proc(ctx: ^Context) {
	end_window(ctx)
}


/* This is scoped and is intended to be use in the condition of a if-statement */
@(deferred_in_out = scoped_end_popup)
popup :: proc(ctx: ^Context, name: string) -> bool {
	return begin_popup(ctx, name)
}

scoped_end_popup :: proc(ctx: ^Context, _: string, ok: bool) {
	if ok {
		end_popup(ctx)
	}
}

begin_panel :: proc(ctx: ^Context, name: string, opt := Options{}) {
	assert(name != "", "missing panel name")
	push_id(ctx, name)
	cnt := internal_get_container(ctx, ctx.last_id, opt)
	cnt.rect = layout_next(ctx)
	if .NO_FRAME not_in opt {
		ctx.draw_frame(ctx, cnt.rect, .PANEL_BG)
	}
	push(&ctx.container_stack, cnt)
	push_container_body(ctx, cnt, cnt.rect, opt)
	push_clip_rect(ctx, cnt.body)
}

end_panel :: proc(ctx: ^Context) {
	pop_clip_rect(ctx)
	pop_container(ctx)
}

@(private)
mouse_released :: #force_inline proc(ctx: ^Context) -> bool {return ctx.mouse_released_bits != nil}
@(private)
mouse_pressed :: #force_inline proc(ctx: ^Context) -> bool {return ctx.mouse_pressed_bits != nil}
@(private)
mouse_down :: #force_inline proc(ctx: ^Context) -> bool {return ctx.mouse_down_bits != nil}

/*============================================================================
** Raylib 6 backend (renderer, input and font management)
**============================================================================*/

color_to_raylib :: #force_inline proc(color: Color) -> rl.Color {
	return rl.Color{color.r, color.g, color.b, color.a}
}

font_from_role :: #force_inline proc(ctx: ^Context, role: Font_Role) -> Font {
	return Font(rawptr(&ctx.fonts[role]))
}

font_info :: #force_inline proc(font: Font) -> ^Font_Info {
	return (^Font_Info)(rawptr(font))
}

raylib_text_width :: proc(font: Font, text: string) -> i32 {
	if font == nil || len(text) == 0 do return 0
	info := font_info(font)
	c_text := strings.clone_to_cstring(text)
	defer delete(c_text)
	size := rl.MeasureTextEx(info.font, c_text, info.size, info.spacing)
	return i32(math.ceil(size.x))
}

raylib_text_height :: proc(font: Font) -> i32 {
	if font == nil do return 0
	return i32(math.ceil(font_info(font).size))
}

init_raylib :: proc(
	ctx: ^Context,
	config: Raylib_Config = Raylib_Config {
		font_size = 17,
		mono_size = 16,
		heading_size = 22,
		small_size = 13,
		font_spacing = 0.5,
		ui_scale = 1,
	},
) {
	init(ctx, set_clipboard = proc(user_data: rawptr, text: string) -> (ok: bool) {
			c_text := strings.clone_to_cstring(text)
			defer delete(c_text)
			rl.SetClipboardText(c_text)
			return true
		}, get_clipboard = proc(user_data: rawptr) -> (text: string, ok: bool) {
			c_text := rl.GetClipboardText()
			if c_text != nil {
				text = string(c_text)
				ok = true
			}
			return
		})

	ctx.raylib_config = config
	default_font := rl.GetFontDefault()
	scale := max(config.ui_scale, 0.65)
	ctx.fonts[.BODY] = {
		font    = default_font,
		size    = config.font_size * scale,
		spacing = config.font_spacing,
	}
	ctx.fonts[.MONO] = {
		font    = default_font,
		size    = config.mono_size * scale,
		spacing = config.font_spacing,
	}
	ctx.fonts[.HEADING] = {
		font    = default_font,
		size    = config.heading_size * scale,
		spacing = config.font_spacing,
	}
	ctx.fonts[.SMALL] = {
		font    = default_font,
		size    = config.small_size * scale,
		spacing = config.font_spacing,
	}
	ctx.fonts[.ICON] = {
		font    = default_font,
		size    = config.font_size * scale,
		spacing = config.font_spacing,
	}
	ctx.style.font = font_from_role(ctx, .BODY)
	set_ui_scale(ctx, scale)
	ctx.text_width = raylib_text_width
	ctx.text_height = raylib_text_height
	ctx.raylib_ready = true

	when ODIN_OS == .Linux {
		_ = load_linux_system_fonts(ctx)
	}
	when ODIN_OS == .Darwin {
		_ = load_macos_library_fonts(ctx)
	}
}

load_font_role :: proc(
	ctx: ^Context,
	role: Font_Role,
	path: string,
	pixel_size: f32,
	spacing: f32 = 0.5,
) -> bool {
	if !ctx.raylib_ready || len(path) == 0 do return false
	c_path := strings.clone_to_cstring(path)
	defer delete(c_path)
	if !rl.FileExists(c_path) do return false
	loaded := rl.LoadFontEx(c_path, i32(pixel_size), nil, 0)
	if !rl.IsFontValid(loaded) do return false
	idx := role
	if ctx.fonts[idx].owned {
		rl.UnloadFont(ctx.fonts[idx].font)
	}
	ctx.fonts[idx] = {
		font    = loaded,
		size    = pixel_size,
		spacing = spacing,
		owned   = true,
	}
	if role == .BODY {
		ctx.style.font = font_from_role(ctx, .BODY)
	}
	return true
}

@(private)
load_first_available_font :: proc(
	ctx: ^Context,
	role: Font_Role,
	paths: []string,
	size, spacing: f32,
) -> bool {
	for path in paths {
		if load_font_role(ctx, role, path, size, spacing) {
			return true
		}
	}
	return false
}

when ODIN_OS == .Darwin {
	load_macos_library_fonts :: proc(ctx: ^Context) -> bool {
		// If need installing download from here: https://www.jetbrains.com/lp/mono/#how-to-install
		// and follow the instructions	
		if !ctx.raylib_ready do return false
		scale := max(ctx.raylib_config.ui_scale, 0.65)
		body_paths := [?]string {
			"~/Library/Fonts/JetBrainsMono-Regular.ttf",
			"/Library/Fonts/JetBrainsMono-Regular.ttf",
			"/Library/Fonts/Barlow-Regular.ttf",
		}
		heading_paths := [?]string {
			"~/Library/Fonts/JetBrainsMono-Bold.ttf",
			"/Library/Fonts/JetBrainsMono-Bold.ttf",
			"/Library/Fonts/Barlow-Bold.ttf",
		}
		mono_paths := [?]string {
			"~/Library/Fonts/JetBrainsMono-Regular.ttf",
			"/Library/Fonts/JetBrainsMono-Regular.ttf",
			"/Library/Fonts/Barlow-Regular.ttf",
		}

		body_loaded := load_first_available_font(
			ctx,
			.BODY,
			body_paths[:],
			ctx.raylib_config.font_size * scale,
			ctx.raylib_config.font_spacing,
		)
		small_loaded := load_first_available_font(
			ctx,
			.SMALL,
			body_paths[:],
			ctx.raylib_config.small_size * scale,
			ctx.raylib_config.font_spacing,
		)
		heading_loaded := load_first_available_font(
			ctx,
			.HEADING,
			heading_paths[:],
			ctx.raylib_config.heading_size * scale,
			ctx.raylib_config.font_spacing,
		)
		mono_loaded := load_first_available_font(
			ctx,
			.MONO,
			mono_paths[:],
			ctx.raylib_config.mono_size * scale,
			0,
		)
		return body_loaded || small_loaded || heading_loaded || mono_loaded
	}
}

// Loads a polished Linux font set without bundling font files. Omarchy is
// prioritised first (JetBrainsMono Nerd Font), followed by common Arch,
// Debian/Ubuntu, Fedora and general desktop-Linux locations. Raylib's default
// font remains active for any role for which no installed font can be found.
when ODIN_OS == .Linux {
	load_linux_system_fonts :: proc(ctx: ^Context) -> bool {
		if !ctx.raylib_ready do return false

		scale := max(ctx.raylib_config.ui_scale, 0.65)
		body_paths := [?]string {
			// Omarchy / Arch Linux: proportional Nerd Font is pleasant for UI text.
			"/usr/share/fonts/TTF/JetBrainsMonoNerdFontPropo-Regular.ttf",
			"/usr/share/fonts/TTF/JetBrainsMonoNLNerdFontPropo-Regular.ttf",
			"/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Regular.ttf",
			"/usr/share/fonts/TTF/JetBrainsMonoNLNerdFont-Regular.ttf",
			"/usr/share/fonts/TTF/JetBrainsMono-Regular.ttf",
			"/usr/share/fonts/truetype/jetbrains-mono/JetBrainsMono-Regular.ttf",
			// Broad desktop-Linux fallbacks.
			"/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf",
			"/usr/share/fonts/opentype/noto/NotoSans-Regular.ttf",
			"/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
			"/usr/share/fonts/TTF/DejaVuSans.ttf",
			"/usr/share/fonts/truetype/liberation2/LiberationSans-Regular.ttf",
			"/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
		}
		heading_paths := [?]string {
			"/usr/share/fonts/TTF/JetBrainsMonoNerdFontPropo-SemiBold.ttf",
			"/usr/share/fonts/TTF/JetBrainsMonoNerdFontPropo-Bold.ttf",
			"/usr/share/fonts/TTF/JetBrainsMonoNLNerdFontPropo-SemiBold.ttf",
			"/usr/share/fonts/TTF/JetBrainsMonoNerdFont-SemiBold.ttf",
			"/usr/share/fonts/TTF/JetBrainsMono-Bold.ttf",
			"/usr/share/fonts/truetype/jetbrains-mono/JetBrainsMono-Bold.ttf",
			"/usr/share/fonts/truetype/noto/NotoSans-SemiBold.ttf",
			"/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf",
			"/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
			"/usr/share/fonts/TTF/DejaVuSans-Bold.ttf",
			"/usr/share/fonts/truetype/liberation2/LiberationSans-Bold.ttf",
		}
		mono_paths := [?]string {
			"/usr/share/fonts/TTF/JetBrainsMonoNerdFontMono-Regular.ttf",
			"/usr/share/fonts/TTF/JetBrainsMonoNLNerdFontMono-Regular.ttf",
			"/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Regular.ttf",
			"/usr/share/fonts/TTF/JetBrainsMono-Regular.ttf",
			"/usr/share/fonts/truetype/jetbrains-mono/JetBrainsMono-Regular.ttf",
			"/usr/share/fonts/truetype/noto/NotoSansMono-Regular.ttf",
			"/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
			"/usr/share/fonts/TTF/DejaVuSansMono.ttf",
			"/usr/share/fonts/truetype/liberation2/LiberationMono-Regular.ttf",
		}

		body_loaded := load_first_available_font(
			ctx,
			.BODY,
			body_paths[:],
			ctx.raylib_config.font_size * scale,
			ctx.raylib_config.font_spacing,
		)
		small_loaded := load_first_available_font(
			ctx,
			.SMALL,
			body_paths[:],
			ctx.raylib_config.small_size * scale,
			ctx.raylib_config.font_spacing,
		)
		heading_loaded := load_first_available_font(
			ctx,
			.HEADING,
			heading_paths[:],
			ctx.raylib_config.heading_size * scale,
			ctx.raylib_config.font_spacing,
		)
		mono_loaded := load_first_available_font(
			ctx,
			.MONO,
			mono_paths[:],
			ctx.raylib_config.mono_size * scale,
			0,
		)
		return body_loaded || small_loaded || heading_loaded || mono_loaded
	}
}
set_font_size :: proc(ctx: ^Context, role: Font_Role, pixel_size: f32, spacing: f32 = -1) {
	ctx.fonts[role].size = max(pixel_size, 6)
	if spacing >= 0 {
		ctx.fonts[role].spacing = spacing
	}
}

shutdown_raylib :: proc(ctx: ^Context) {
	for &font in ctx.fonts {
		if font.owned {
			rl.UnloadFont(font.font)
			font.owned = false
		}
	}
	ctx.raylib_ready = false
}

raylib_poll_input :: proc(ctx: ^Context) {
	rl.SetMouseCursor(.DEFAULT)
	mouse := rl.GetMousePosition()
	mx, my := i32(mouse.x), i32(mouse.y)
	input_mouse_move(ctx, mx, my)

	wheel := rl.GetMouseWheelMoveV()
	if wheel.x != 0 || wheel.y != 0 {
		input_scroll(ctx, i32(-wheel.x * 36), i32(-wheel.y * 36))
	}

	mouse_map := [Mouse]rl.MouseButton {
		.LEFT   = .LEFT,
		.RIGHT  = .RIGHT,
		.MIDDLE = .MIDDLE,
	}
	for mapped, button in mouse_map {
		if rl.IsMouseButtonPressed(mapped) do input_mouse_down(ctx, mx, my, button)
		if rl.IsMouseButtonReleased(mapped) do input_mouse_up(ctx, mx, my, button)
	}

	key_map := [Key][2]rl.KeyboardKey {
		.SHIFT     = {.LEFT_SHIFT, .RIGHT_SHIFT},
		.CTRL      = {.LEFT_CONTROL, .RIGHT_CONTROL},
		.ALT       = {.LEFT_ALT, .RIGHT_ALT},
		.BACKSPACE = {.BACKSPACE, .KEY_NULL},
		.DELETE    = {.DELETE, .KEY_NULL},
		.RETURN    = {.ENTER, .KP_ENTER},
		.TAB       = {.TAB, .KEY_NULL},
		.ESCAPE    = {.ESCAPE, .KEY_NULL},
		.SPACE     = {.SPACE, .KEY_NULL},
		.LEFT      = {.LEFT, .KEY_NULL},
		.RIGHT     = {.RIGHT, .KEY_NULL},
		.UP        = {.UP, .KEY_NULL},
		.DOWN      = {.DOWN, .KEY_NULL},
		.HOME      = {.HOME, .KEY_NULL},
		.END       = {.END, .KEY_NULL},
		.PAGE_UP   = {.PAGE_UP, .KEY_NULL},
		.PAGE_DOWN = {.PAGE_DOWN, .KEY_NULL},
		.A         = {.A, .KEY_NULL},
		.X         = {.X, .KEY_NULL},
		.C         = {.C, .KEY_NULL},
		.V         = {.V, .KEY_NULL},
		.Z         = {.Z, .KEY_NULL},
		.Y         = {.Y, .KEY_NULL},
		.F         = {.F, .KEY_NULL},
	}
	for mapped_keys, key in key_map {
		for mapped in mapped_keys {
			if mapped == .KEY_NULL do continue
			if rl.IsKeyPressed(mapped) || rl.IsKeyPressedRepeat(mapped) {
				input_key_down(ctx, key)
			}
			if rl.IsKeyReleased(mapped) {
				input_key_up(ctx, key)
			}
		}
	}

	buffer: [1024]u8
	count := 0
	for count < len(buffer) - 4 {
		r := rl.GetCharPressed()
		if r == 0 do break
		codepoint := u32(r)
		width := 0
		if codepoint <= 0x7f {
			buffer[count] = u8(codepoint)
			width = 1
		} else if codepoint <= 0x7ff {
			buffer[count + 0] = u8(0xc0 | (codepoint >> 6))
			buffer[count + 1] = u8(0x80 | (codepoint & 0x3f))
			width = 2
		} else if codepoint <= 0xffff {
			buffer[count + 0] = u8(0xe0 | (codepoint >> 12))
			buffer[count + 1] = u8(0x80 | ((codepoint >> 6) & 0x3f))
			buffer[count + 2] = u8(0x80 | (codepoint & 0x3f))
			width = 3
		} else {
			buffer[count + 0] = u8(0xf0 | (codepoint >> 18))
			buffer[count + 1] = u8(0x80 | ((codepoint >> 12) & 0x3f))
			buffer[count + 2] = u8(0x80 | ((codepoint >> 6) & 0x3f))
			buffer[count + 3] = u8(0x80 | (codepoint & 0x3f))
			width = 4
		}
		count += width
	}
	if count > 0 {
		input_text(ctx, string(buffer[:count]))
	}
}

render_icon_raylib :: proc(id: Icon, rect: Rect, color: rl.Color) {
	cx := f32(rect.x) + f32(rect.w) * 0.5
	cy := f32(rect.y) + f32(rect.h) * 0.5
	s := f32(min(rect.w, rect.h)) * 0.24
	thick := max(1.5, f32(min(rect.w, rect.h)) * 0.085)

	switch id {
	case .CLOSE:
		rl.DrawLineEx({cx - s, cy - s}, {cx + s, cy + s}, thick, color)
		rl.DrawLineEx({cx + s, cy - s}, {cx - s, cy + s}, thick, color)
	case .CHECK:
		rl.DrawLineEx({cx - s, cy}, {cx - s * 0.25, cy + s * 0.75}, thick, color)
		rl.DrawLineEx({cx - s * 0.25, cy + s * 0.75}, {cx + s, cy - s * 0.75}, thick, color)
	case .COLLAPSED, .CHEVRON_RIGHT:
		rl.DrawLineEx({cx - s * 0.5, cy - s}, {cx + s * 0.5, cy}, thick, color)
		rl.DrawLineEx({cx + s * 0.5, cy}, {cx - s * 0.5, cy + s}, thick, color)
	case .EXPANDED, .CHEVRON_DOWN:
		rl.DrawLineEx({cx - s, cy - s * 0.45}, {cx, cy + s * 0.55}, thick, color)
		rl.DrawLineEx({cx, cy + s * 0.55}, {cx + s, cy - s * 0.45}, thick, color)
	case .CHEVRON_LEFT:
		rl.DrawLineEx({cx + s * 0.5, cy - s}, {cx - s * 0.5, cy}, thick, color)
		rl.DrawLineEx({cx - s * 0.5, cy}, {cx + s * 0.5, cy + s}, thick, color)
	case .CHEVRON_UP:
		rl.DrawLineEx({cx - s, cy + s * 0.45}, {cx, cy - s * 0.55}, thick, color)
		rl.DrawLineEx({cx, cy - s * 0.55}, {cx + s, cy + s * 0.45}, thick, color)
	case .RESIZE:
		for i in 0 ..< 3 {
			d := f32(i) * s * 0.45
			rl.DrawLineEx({cx + s - d, cy + s}, {cx + s, cy + s - d}, 1.2, color)
		}
	case .PLUS:
		rl.DrawLineEx({cx - s, cy}, {cx + s, cy}, thick, color)
		rl.DrawLineEx({cx, cy - s}, {cx, cy + s}, thick, color)
	case .MINUS:
		rl.DrawLineEx({cx - s, cy}, {cx + s, cy}, thick, color)
	case .SEARCH:
		rl.DrawCircleLinesV({cx - s * 0.25, cy - s * 0.25}, s * 0.72, color)
		rl.DrawLineEx({cx + s * 0.28, cy + s * 0.28}, {cx + s, cy + s}, thick, color)
	case .INFO:
		rl.DrawCircleLinesV({cx, cy}, s * 1.1, color)
		rl.DrawCircleV({cx, cy - s * 0.45}, thick * 0.55, color)
		rl.DrawLineEx({cx, cy - s * 0.05}, {cx, cy + s * 0.55}, thick, color)
	case .WARNING:
		rl.DrawTriangle({cx, cy - s * 1.2}, {cx - s * 1.1, cy + s}, {cx + s * 1.1, cy + s}, color)
	case .ERROR:
		rl.DrawCircleLinesV({cx, cy}, s * 1.1, color)
		rl.DrawLineEx({cx - s * 0.45, cy - s * 0.45}, {cx + s * 0.45, cy + s * 0.45}, thick, color)
		rl.DrawLineEx({cx + s * 0.45, cy - s * 0.45}, {cx - s * 0.45, cy + s * 0.45}, thick, color)
	case .PLAY:
		rl.DrawTriangle({cx - s * 0.65, cy - s}, {cx - s * 0.65, cy + s}, {cx + s, cy}, color)
	case .PAUSE:
		rl.DrawRectangle(i32(cx - s * 0.7), i32(cy - s), i32(s * 0.48), i32(s * 2), color)
		rl.DrawRectangle(i32(cx + s * 0.22), i32(cy - s), i32(s * 0.48), i32(s * 2), color)
	case .STOP:
		rl.DrawRectangle(i32(cx - s * 0.8), i32(cy - s * 0.8), i32(s * 1.6), i32(s * 1.6), color)
	case .COPY:
		rl.DrawRectangleLinesEx({cx - s * 0.8, cy - s * 0.55, s * 1.25, s * 1.35}, 1.2, color)
		rl.DrawRectangleLinesEx({cx - s * 0.35, cy - s, s * 1.25, s * 1.35}, 1.2, color)
	case .TRASH:
		rl.DrawRectangleLinesEx({cx - s * 0.65, cy - s * 0.45, s * 1.3, s * 1.35}, 1.2, color)
		rl.DrawLineEx({cx - s * 0.85, cy - s * 0.62}, {cx + s * 0.85, cy - s * 0.62}, thick, color)
	case .SETTINGS:
		rl.DrawCircleLinesV({cx, cy}, s, color)
		rl.DrawCircleLinesV({cx, cy}, s * 0.35, color)
	case .NONE:
	}
}

render_raylib :: proc(ctx: ^Context) {
	command: ^Command
	scissor_active := false
	for variant in next_command_iterator(ctx, &command) {
		switch cmd in variant {
		case ^Command_Clip:
			if scissor_active do rl.EndScissorMode()
			if cmd.rect != unclipped_rect {
				rl.BeginScissorMode(cmd.rect.x, cmd.rect.y, max(cmd.rect.w, 0), max(cmd.rect.h, 0))
				scissor_active = true
			} else {
				scissor_active = false
			}
		case ^Command_Rect:
			rec := rl.Rectangle{f32(cmd.rect.x), f32(cmd.rect.y), f32(cmd.rect.w), f32(cmd.rect.h)}
			color := color_to_raylib(cmd.color)
			if cmd.radius <= 0 {
				if cmd.kind == .FILL {
					rl.DrawRectangleRec(rec, color)
				} else {
					rl.DrawRectangleLinesEx(rec, cmd.thickness, color)
				}
			} else {
				denom := max(1.0, f32(min(cmd.rect.w, cmd.rect.h)))
				roundness := clamp(cmd.radius * 2 / denom, 0, 1)
				if cmd.kind == .FILL {
					rl.DrawRectangleRounded(rec, roundness, 12, color)
				} else {
					rl.DrawRectangleRoundedLinesEx(rec, roundness, 12, cmd.thickness, color)
				}
			}
		case ^Command_Text:
			if cmd.font == nil do continue
			info := font_info(cmd.font)
			c_text := strings.unsafe_string_to_cstring(cmd.str)
			rl.DrawTextEx(
				info.font,
				c_text,
				{f32(cmd.pos.x), f32(cmd.pos.y)},
				info.size,
				info.spacing,
				color_to_raylib(cmd.color),
			)
		case ^Command_Icon:
			render_icon_raylib(cmd.id, cmd.rect, color_to_raylib(cmd.color))
		case ^Command_Line:
			rl.DrawLineEx(cmd.a, cmd.b, cmd.thickness, color_to_raylib(cmd.color))
		case ^Command_Circle:
			if cmd.kind == .FILL {
				rl.DrawCircleV(cmd.center, cmd.radius, color_to_raylib(cmd.color))
			} else {
				rl.DrawRing(
					cmd.center,
					max(0, cmd.radius - cmd.thickness),
					cmd.radius,
					0,
					360,
					36,
					color_to_raylib(cmd.color),
				)
			}
		case ^Command_Triangle:
			rl.DrawTriangle(cmd.a, cmd.b, cmd.c, color_to_raylib(cmd.color))
		case ^Command_Image:
			rl.DrawTexturePro(
				cmd.texture,
				cmd.source,
				cmd.dest,
				{0, 0},
				0,
				color_to_raylib(cmd.tint),
			)
		case ^Command_Jump:
			unreachable()
		}
	}
	if scissor_active do rl.EndScissorMode()
}

frame_begin :: proc(ctx: ^Context) {
	raylib_poll_input(ctx)
	begin(ctx)
}

frame_end :: proc(ctx: ^Context, clear_color: Color = {8, 12, 18, 255}) {
	end(ctx)
	rl.BeginDrawing()
	rl.ClearBackground(color_to_raylib(clear_color))
	render_raylib(ctx)
	rl.EndDrawing()
}

/*============================================================================
** Extended widgets
**============================================================================*/

heading :: proc(ctx: ^Context, label_text: string) {
	r := layout_next(ctx)
	font := font_from_role(ctx, .HEADING)
	y := r.y + (r.h - ctx.text_height(font)) / 2
	draw_text(ctx, font, label_text, {r.x, y}, ctx.style.colors[.TITLE_TEXT])
}

muted_label :: proc(ctx: ^Context, label_text: string) {
	r := layout_next(ctx)
	font := font_from_role(ctx, .SMALL)
	y := r.y + (r.h - ctx.text_height(font)) / 2
	draw_text(ctx, font, label_text, {r.x, y}, ctx.style.colors[.TEXT_DIM])
}

separator :: proc(ctx: ^Context, label_text: string = "") {
	r := layout_next(ctx)
	cy := f32(r.y + r.h / 2)
	color := ctx.style.colors[.BORDER]
	if len(label_text) == 0 {
		draw_line(ctx, {f32(r.x), cy}, {f32(r.x + r.w), cy}, color)
		return
	}
	font := font_from_role(ctx, .SMALL)
	tw := ctx.text_width(font, label_text)
	gap: i32 = 8
	draw_line(ctx, {f32(r.x), cy}, {f32(r.x + max(0, (r.w - tw) / 2 - gap)), cy}, color)
	draw_text(
		ctx,
		font,
		label_text,
		{r.x + (r.w - tw) / 2, r.y + (r.h - ctx.text_height(font)) / 2},
		ctx.style.colors[.TEXT_DIM],
	)
	draw_line(ctx, {f32(r.x + (r.w + tw) / 2 + gap), cy}, {f32(r.x + r.w), cy}, color)
}

spacer :: proc(ctx: ^Context) {
	_ = layout_next(ctx)
}

icon_button :: proc(
	ctx: ^Context,
	id_label: string,
	icon: Icon,
	accent: bool = false,
	opt: Options = {.ALIGN_CENTER},
) -> (
	res: Result_Set,
) {
	id := get_id(ctx, id_label)
	r := layout_next(ctx)
	update_control(ctx, id, r, opt)
	if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
		res += {.SUBMIT}
	}
	base: Color_Type = .BUTTON
	if accent {
		color := ctx.style.colors[ctx.hover_id == id ? .ACCENT_HOVER : .ACCENT]
		draw_rounded_rect(ctx, r, color, ctx.style.control_radius)
	} else {
		draw_control_frame(ctx, id, r, base, opt)
	}
	draw_icon(ctx, icon, r, accent ? ctx.style.colors[.ACCENT_TEXT] : ctx.style.colors[.TEXT])
	return
}

toggle :: proc(ctx: ^Context, label_text: string, state: ^bool) -> (res: Result_Set) {
	id := get_id(ctx, uintptr(state))
	r := layout_next(ctx)
	update_control(ctx, id, r, {})
	if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
		state^ = !state^
		res += {.CHANGE}
	}
	track_w := min(46, max(34, r.w / 3))
	track_h := min(24, max(18, r.h - 4))
	track := Rect{r.x + r.w - track_w, r.y + (r.h - track_h) / 2, track_w, track_h}
	track_color :=
		ctx.style.colors[state^ ? .ACCENT : (ctx.hover_id == id ? .BUTTON_HOVER : .BUTTON)]
	draw_rounded_rect(ctx, track, track_color, f32(track_h) / 2)
	knob_r := f32(track_h - 6) / 2
	knob_x := f32(track.x) + 3 + knob_r
	if state^ {
		knob_x = f32(track.x + track.w) - 3 - knob_r
	}
	draw_circle(
		ctx,
		{knob_x, f32(track.y) + f32(track.h) / 2},
		knob_r,
		ctx.style.colors[.ACCENT_TEXT],
	)
	text_rect := Rect{r.x, r.y, max(0, r.w - track_w - 10), r.h}
	draw_control_text(ctx, label_text, text_rect, .TEXT)
	return
}

radio_button :: proc(ctx: ^Context, label_text: string, selected: bool) -> (res: Result_Set) {
	id := get_id(ctx, label_text)
	r := layout_next(ctx)
	update_control(ctx, id, r, {})
	if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
		res += {.SUBMIT}
	}
	diameter := min(r.h - 4, 20)
	center := [2]f32{f32(r.x + diameter / 2 + 2), f32(r.y + r.h / 2)}
	draw_circle_outline(
		ctx,
		center,
		f32(diameter) / 2,
		selected ? ctx.style.colors[.ACCENT] : ctx.style.colors[.TEXT_DIM],
		2,
	)
	if selected {
		draw_circle(ctx, center, f32(diameter) / 2 - 5, ctx.style.colors[.ACCENT])
	}
	draw_control_text(
		ctx,
		label_text,
		Rect{r.x + diameter + 8, r.y, r.w - diameter - 8, r.h},
		.TEXT,
	)
	return
}

progress_bar :: proc(ctx: ^Context, fraction: f32, overlay: string = "") {
	r := layout_next(ctx)
	fraction := clamp(fraction, 0, 1)
	draw_rounded_rect(ctx, r, ctx.style.colors[.BASE], ctx.style.control_radius)
	if fraction > 0 {
		fill := r
		fill.w = i32(f32(r.w) * fraction)
		draw_rounded_rect(ctx, fill, ctx.style.colors[.ACCENT], ctx.style.control_radius)
	}
	text := overlay
	if len(text) == 0 {
		text = fmt.tprintf("%.0f%%", fraction * 100)
	}
	draw_control_text(ctx, text, r, .ACCENT_TEXT, {.ALIGN_CENTER})
}

badge :: proc(ctx: ^Context, text_value: string, color_id: Color_Type = .ACCENT) {
	r := layout_next(ctx)
	font := font_from_role(ctx, .SMALL)
	text_w := ctx.text_width(font, text_value)
	badge_w := min(r.w, text_w + 18)
	br := Rect{r.x, r.y + (r.h - min(r.h, 22)) / 2, badge_w, min(r.h, 22)}
	draw_rounded_rect(ctx, br, ctx.style.colors[color_id], f32(br.h) / 2)
	draw_text(
		ctx,
		font,
		text_value,
		{br.x + (br.w - text_w) / 2, br.y + (br.h - ctx.text_height(font)) / 2},
		ctx.style.colors[.ACCENT_TEXT],
	)
}

selectable :: proc(
	ctx: ^Context,
	label_text: string,
	selected: bool = false,
) -> (
	res: Result_Set,
) {
	id := get_id(ctx, label_text)
	r := layout_next(ctx)
	update_control(ctx, id, r, {})
	if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
		res += {.SUBMIT}
	}
	if selected {
		draw_rounded_rect(ctx, r, ctx.style.colors[.ACCENT], ctx.style.control_radius)
	} else if ctx.hover_id == id {
		draw_rounded_rect(ctx, r, ctx.style.colors[.BUTTON_HOVER], ctx.style.control_radius)
	}
	draw_control_text(ctx, label_text, r, selected ? .ACCENT_TEXT : .TEXT)
	return
}

list_box :: proc(
	ctx: ^Context,
	id_label: string,
	items: []string,
	selected: ^int,
	row_height: i32 = 26,
) -> (
	res: Result_Set,
) {
	id := get_id(ctx, id_label)
	r := layout_next(ctx)
	update_control(ctx, id, r, {})
	draw_rounded_rect(ctx, r, ctx.style.colors[.BASE], ctx.style.control_radius)
	draw_rounded_outline(
		ctx,
		r,
		ctx.style.colors[ctx.focus_id == id ? .BORDER_FOCUS : .BORDER],
		ctx.style.control_radius,
		1,
	)
	push_clip_rect(ctx, expand_rect(r, -1))
	for item, index in items {
		y := r.y + i32(index) * row_height
		if y + row_height < r.y || y > r.y + r.h do continue
		row := Rect{r.x + 3, y + 2, r.w - 6, row_height - 3}
		hovered := rect_overlaps_vec2(row, ctx.mouse_pos)
		if index == selected^ {
			draw_rounded_rect(ctx, row, ctx.style.colors[.ACCENT], ctx.style.control_radius - 2)
		} else if hovered {
			draw_rounded_rect(
				ctx,
				row,
				ctx.style.colors[.BUTTON_HOVER],
				ctx.style.control_radius - 2,
			)
		}
		draw_control_text(
			ctx,
			item,
			Rect{row.x + 6, row.y, row.w - 12, row.h},
			index == selected^ ? .ACCENT_TEXT : .TEXT,
		)
		if hovered && .LEFT in ctx.mouse_released_bits {
			selected^ = index
			res += {.CHANGE}
		}
	}
	pop_clip_rect(ctx)
	return
}

combo_box :: proc(
	ctx: ^Context,
	label_text: string,
	items: []string,
	selected: ^int,
) -> (
	res: Result_Set,
) {
	id := get_id(ctx, label_text)
	r := layout_next(ctx)
	update_control(ctx, id, r, {})
	draw_control_frame(ctx, id, r, .BASE)
	value := ""
	if selected^ >= 0 && selected^ < len(items) {
		value = items[selected^]
	}
	draw_control_text(ctx, value, Rect{r.x + 4, r.y, r.w - r.h - 4, r.h}, .TEXT)
	draw_icon(
		ctx,
		.CHEVRON_DOWN,
		Rect{r.x + r.w - r.h, r.y, r.h, r.h},
		ctx.style.colors[.TEXT_DIM],
	)
	popup_name := fmt.tprintf("!combo_%08x", u32(id))
	if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
		open_popup(ctx, popup_name)
	}
	if begin_popup(ctx, popup_name) {
		layout_row(ctx, {max(150, r.w)}, 28)
		for item, index in items {
			if .SUBMIT in button(ctx, item, .NONE, {}) {
				selected^ = index
				res += {.CHANGE}
				get_current_container(ctx).open = false
			}
		}
		end_popup(ctx)
	}
	return
}

tab_bar :: proc(ctx: ^Context, labels: []string, active: ^int) -> (res: Result_Set) {
	r := layout_next(ctx)
	if len(labels) == 0 do return
	w := r.w / i32(len(labels))
	for label_text, index in labels {
		i := i32(index)
		tab := Rect{r.x + i * w, r.y, index == len(labels) - 1 ? r.w - i * w : w, r.h}
		id := get_id(ctx, fmt.tprintf("%s##tab%d", label_text, index))
		update_control(ctx, id, tab, {})
		is_active := active^ == index
		if is_active {
			draw_rounded_rect(ctx, tab, ctx.style.colors[.BUTTON_FOCUS], ctx.style.control_radius)
		} else if ctx.hover_id == id {
			draw_rounded_rect(ctx, tab, ctx.style.colors[.BUTTON_HOVER], ctx.style.control_radius)
		}
		draw_control_text(
			ctx,
			label_text,
			tab,
			is_active ? .ACCENT_TEXT : .TEXT_DIM,
			{.ALIGN_CENTER},
		)
		if .LEFT in ctx.mouse_released_bits && ctx.hover_id == id {
			active^ = index
			res += {.CHANGE}
		}
	}
	return
}

knob :: proc(
	ctx: ^Context,
	label_text: string,
	value: ^Real,
	low, high: Real,
	step: Real = 0,
) -> (
	res: Result_Set,
) {
	id := get_id(ctx, uintptr(value))
	r := layout_next(ctx)
	update_control(ctx, id, r, {})
	old := value^
	if ctx.focus_id == id && .LEFT in ctx.mouse_down_bits {
		value^ -= Real(ctx.mouse_delta.y) * (high - low) / 120
		if step > 0 {
			value^ = math.floor((value^ + step / 2) / step) * step
		}
		value^ = clamp(value^, low, high)
	}
	if value^ != old do res += {.CHANGE}
	center := [2]f32{f32(r.x + r.w / 2), f32(r.y + min(r.h, r.w) / 2)}
	radius := f32(min(r.w, r.h)) * 0.32
	draw_circle(ctx, center, radius, ctx.style.colors[ctx.focus_id == id ? .BASE_FOCUS : .BASE])
	draw_circle_outline(ctx, center, radius, ctx.style.colors[.BORDER], 2)
	range_value := high - low
	t := f32(0)
	if range_value != 0 do t = f32((value^ - low) / range_value)
	angle := (-135.0 + 270.0 * t) * math.PI / 180
	needle := [2]f32 {
		center.x + math.cos(angle) * radius * 0.72,
		center.y + math.sin(angle) * radius * 0.72,
	}
	draw_line(ctx, center, needle, ctx.style.colors[.ACCENT], 3)
	font := font_from_role(ctx, .SMALL)
	value_text := fmt.tprintf("%.2f", value^)
	draw_text(
		ctx,
		font,
		value_text,
		{r.x + (r.w - ctx.text_width(font, value_text)) / 2, i32(center.y + radius + 4)},
		ctx.style.colors[.TEXT],
	)
	if len(label_text) > 0 {
		draw_text(
			ctx,
			font,
			label_text,
			{
				r.x + (r.w - ctx.text_width(font, label_text)) / 2,
				r.y + r.h - ctx.text_height(font) / 2,
			},
			ctx.style.colors[.TEXT_DIM],
		)
	}
	return
}

spinner :: proc(ctx: ^Context, color_id: Color_Type = .ACCENT) {
	r := layout_next(ctx)
	center := [2]f32{f32(r.x + r.w / 2), f32(r.y + r.h / 2)}
	radius := f32(min(r.w, r.h)) * 0.3
	phase := f32(rl.GetTime()) * 4
	for i in 0 ..< 8 {
		a := phase + f32(i) * math.PI / 4
		alpha := u8(40 + i * 26)
		color := ctx.style.colors[color_id]
		color.a = alpha
		p := [2]f32{center.x + math.cos(a) * radius, center.y + math.sin(a) * radius}
		draw_circle(ctx, p, max(1.5, radius * 0.12), color)
	}
}

callout :: proc(
	ctx: ^Context,
	text_value: string,
	icon: Icon = .INFO,
	color_id: Color_Type = .ACCENT,
) {
	r := layout_next(ctx)
	bg := ctx.style.colors[.BASE]
	draw_rounded_rect(ctx, r, bg, ctx.style.control_radius)
	draw_rounded_outline(ctx, r, ctx.style.colors[color_id], ctx.style.control_radius, 1.5)
	icon_rect := Rect{r.x + 6, r.y, r.h, r.h}
	draw_icon(ctx, icon, icon_rect, ctx.style.colors[color_id])
	draw_control_text(ctx, text_value, Rect{r.x + r.h + 6, r.y, r.w - r.h - 12, r.h}, .TEXT)
}

image_widget :: proc(
	ctx: ^Context,
	texture: rl.Texture2D,
	tint: Color = {255, 255, 255, 255},
	preserve_aspect: bool = true,
) {
	r := layout_next(ctx)
	dest := rl.Rectangle{f32(r.x), f32(r.y), f32(r.w), f32(r.h)}
	if preserve_aspect && texture.width > 0 && texture.height > 0 {
		scale := min(f32(r.w) / f32(texture.width), f32(r.h) / f32(texture.height))
		dest.width = f32(texture.width) * scale
		dest.height = f32(texture.height) * scale
		dest.x += (f32(r.w) - dest.width) / 2
		dest.y += (f32(r.h) - dest.height) / 2
	}
	draw_image(ctx, texture, {0, 0, f32(texture.width), f32(texture.height)}, dest, tint)
}

/*============================================================================
** Plot widgets
**============================================================================*/

Plot_Options :: struct {
	min_value:      f32,
	max_value:      f32,
	auto_range:     bool,
	show_grid:      bool,
	show_fill:      bool,
	show_points:    bool,
	show_tooltip:   bool,
	grid_lines:     i32,
	line_thickness: f32,
	line_color:     Color,
	fill_color:     Color,
}

default_plot_options :: proc() -> Plot_Options {
	return Plot_Options {
		auto_range = true,
		show_grid = true,
		show_fill = true,
		show_points = false,
		show_tooltip = true,
		grid_lines = 4,
		line_thickness = 2,
	}
}

plot_point :: #force_inline proc(
	values: []f32,
	index: int,
	rect: Rect,
	min_v, max_v: f32,
) -> [2]f32 {
	x := f32(rect.x)
	if len(values) > 1 {
		x += f32(index) * f32(rect.w) / f32(len(values) - 1)
	}
	t := (values[index] - min_v) / (max_v - min_v)
	y := f32(rect.y + rect.h) - clamp(t, 0, 1) * f32(rect.h)
	return {x, y}
}

plot :: proc(
	ctx: ^Context,
	label_text: string,
	values: []f32,
	options: Plot_Options = Plot_Options {
		auto_range = true,
		show_grid = true,
		show_fill = true,
		show_points = false,
		show_tooltip = true,
		grid_lines = 4,
		line_thickness = 2,
	},
) -> (
	hovered_index: int,
	hovered_value: f32,
) {
	r := layout_next(ctx)
	draw_rounded_rect(ctx, r, ctx.style.colors[.BASE], ctx.style.control_radius)
	draw_rounded_outline(ctx, r, ctx.style.colors[.BORDER], ctx.style.control_radius, 1)
	if len(values) == 0 do return -1, 0

	pad_left, pad_right, pad_top, pad_bottom: i32 = 44, 10, 12, 24
	plot_rect := Rect {
		r.x + pad_left,
		r.y + pad_top,
		max(1, r.w - pad_left - pad_right),
		max(1, r.h - pad_top - pad_bottom),
	}
	min_v, max_v := options.min_value, options.max_value
	if options.auto_range || min_v == max_v {
		min_v, max_v = values[0], values[0]
		for value in values {
			min_v = min(min_v, value)
			max_v = max(max_v, value)
		}
		if min_v == max_v {
			min_v -= 1
			max_v += 1
		}
		margin := (max_v - min_v) * 0.08
		min_v -= margin
		max_v += margin
	}

	font := font_from_role(ctx, .SMALL)
	if len(label_text) > 0 {
		draw_text(ctx, font, label_text, {plot_rect.x, r.y + 2}, ctx.style.colors[.TEXT_DIM])
	}
	if options.show_grid {
		lines := max(options.grid_lines, 1)
		for i in 0 ..= lines {
			t := f32(i) / f32(lines)
			y := f32(plot_rect.y + plot_rect.h) - t * f32(plot_rect.h)
			draw_line(
				ctx,
				{f32(plot_rect.x), y},
				{f32(plot_rect.x + plot_rect.w), y},
				ctx.style.colors[.PLOT_GRID],
			)
			value := min_v + t * (max_v - min_v)
			text_value := fmt.tprintf("%.2g", value)
			draw_text(
				ctx,
				font,
				text_value,
				{r.x + 2, i32(y) - ctx.text_height(font) / 2},
				ctx.style.colors[.TEXT_DIM],
			)
		}
	}

	line_color := options.line_color
	if line_color.a == 0 do line_color = ctx.style.colors[.ACCENT]
	fill_color := options.fill_color
	if fill_color.a == 0 do fill_color = ctx.style.colors[.PLOT_FILL]


	if options.show_fill && len(values) > 1 {
		base_y := f32(plot_rect.y + plot_rect.h)
		for i in 0 ..< len(values) - 1 {
			a := plot_point(values, i, plot_rect, min_v, max_v)
			b := plot_point(values, i + 1, plot_rect, min_v, max_v)
			draw_triangle(ctx, {a.x, base_y}, b, a, fill_color)
			draw_triangle(ctx, {a.x, base_y}, {b.x, base_y}, b, fill_color)
		}
	}
	for i in 0 ..< len(values) - 1 {
		a, b :=
			plot_point(values, i, plot_rect, min_v, max_v),
			plot_point(values, i + 1, plot_rect, min_v, max_v)
		draw_line(ctx, a, b, line_color, options.line_thickness)
	}
	if options.show_points || len(values) <= 16 {
		for _, i in values {
			point := plot_point(values, i, plot_rect, min_v, max_v)
			draw_circle(ctx, point, 3.2, line_color)
		}
	}

	hovered_index = -1
	if rect_overlaps_vec2(plot_rect, ctx.mouse_pos) {
		if len(values) == 1 {
			hovered_index = 0
		} else {
			hovered_index = clamp(
				int(
					math.round(
						f32(ctx.mouse_pos.x - plot_rect.x) *
						f32(len(values) - 1) /
						f32(plot_rect.w),
					),
				),
				0,
				len(values) - 1,
			)
		}
		hovered_value = values[hovered_index]
		point := plot_point(values, hovered_index, plot_rect, min_v, max_v)
		draw_line(
			ctx,
			{point.x, f32(plot_rect.y)},
			{point.x, f32(plot_rect.y + plot_rect.h)},
			ctx.style.colors[.TEXT_DIM],
		)
		draw_circle(ctx, point, 5, ctx.style.colors[.ACCENT_TEXT])
		draw_circle(ctx, point, 3.2, line_color)
		if options.show_tooltip {
			tooltip_text := fmt.tprintf("%d: %.4g", hovered_index, values[hovered_index])
			tw := ctx.text_width(font, tooltip_text) + 14
			th := ctx.text_height(font) + 10
			tx := min(r.x + r.w - tw - 4, max(r.x + 4, ctx.mouse_pos.x + 12))
			ty := max(r.y + 4, ctx.mouse_pos.y - th - 10)
			tip := Rect{tx, ty, tw, th}
			draw_rounded_rect(ctx, tip, ctx.style.colors[.TOOLTIP_BG], 6)
			draw_rounded_outline(ctx, tip, ctx.style.colors[.BORDER], 6, 1)
			draw_text(ctx, font, tooltip_text, {tip.x + 7, tip.y + 5}, ctx.style.colors[.TEXT])
		}
	}
	return
}

sparkline :: proc(ctx: ^Context, values: []f32, color_id: Color_Type = .ACCENT) {
	r := layout_next(ctx)
	if len(values) == 0 do return
	min_v, max_v := values[0], values[0]
	for value in values {
		min_v = min(min_v, value)
		max_v = max(max_v, value)
	}
	if min_v == max_v do max_v += 1
	for i in 0 ..< len(values) - 1 {
		draw_line(
			ctx,
			plot_point(values, i, r, min_v, max_v),
			plot_point(values, i + 1, r, min_v, max_v),
			ctx.style.colors[color_id],
			2,
		)
	}
}

/*============================================================================
** Code editor: multiline editing, syntax highlighting and local completion
**============================================================================*/

Code_Editor :: struct {
	buffer:                []u8,
	length:                int,
	cursor:                int,
	anchor:                int,
	language:              Code_Language,
	scroll_x:              f32,
	scroll_y:              f32,
	preferred_column:      int,
	show_line_numbers:     bool,
	read_only:             bool,
	tab_width:             int,
	completion_open:       bool,
	completion_index:      int,
	completion_count:      int,
	completion_items:      [MAX_COMPLETIONS]string,
	completion_storage:    [MAX_COMPLETIONS][MAX_COMPLETION_BYTES]u8,
	completion_dictionary: []string,
}

c_keywords := [?]string {
	"auto",
	"break",
	"case",
	"char",
	"const",
	"continue",
	"default",
	"do",
	"double",
	"else",
	"enum",
	"extern",
	"float",
	"for",
	"goto",
	"if",
	"inline",
	"int",
	"long",
	"register",
	"restrict",
	"return",
	"short",
	"signed",
	"sizeof",
	"static",
	"struct",
	"switch",
	"typedef",
	"union",
	"unsigned",
	"void",
	"volatile",
	"while",
	"_Alignas",
	"_Alignof",
	"_Atomic",
	"_Bool",
	"_Complex",
	"_Generic",
	"_Imaginary",
	"_Noreturn",
	"_Static_assert",
	"_Thread_local",
}
c_types := [?]string {
	"bool",
	"size_t",
	"ptrdiff_t",
	"int8_t",
	"int16_t",
	"int32_t",
	"int64_t",
	"uint8_t",
	"uint16_t",
	"uint32_t",
	"uint64_t",
	"FILE",
	"va_list",
}
c_builtins := [?]string {
	"printf",
	"fprintf",
	"snprintf",
	"malloc",
	"calloc",
	"realloc",
	"free",
	"memcpy",
	"memmove",
	"memset",
	"strlen",
	"strcmp",
	"strcpy",
	"fopen",
	"fclose",
	"fread",
	"fwrite",
	"assert",
	"NULL",
	"true",
	"false",
}

cpp_keywords := [?]string {
	"alignas",
	"alignof",
	"and",
	"and_eq",
	"asm",
	"auto",
	"bitand",
	"bitor",
	"bool",
	"break",
	"case",
	"catch",
	"char",
	"char8_t",
	"char16_t",
	"char32_t",
	"class",
	"compl",
	"concept",
	"const",
	"consteval",
	"constexpr",
	"constinit",
	"const_cast",
	"continue",
	"co_await",
	"co_return",
	"co_yield",
	"decltype",
	"default",
	"delete",
	"do",
	"double",
	"dynamic_cast",
	"else",
	"enum",
	"explicit",
	"export",
	"extern",
	"false",
	"float",
	"for",
	"friend",
	"goto",
	"if",
	"inline",
	"int",
	"long",
	"mutable",
	"namespace",
	"new",
	"noexcept",
	"not",
	"not_eq",
	"nullptr",
	"operator",
	"or",
	"or_eq",
	"private",
	"protected",
	"public",
	"register",
	"reinterpret_cast",
	"requires",
	"return",
	"short",
	"signed",
	"sizeof",
	"static",
	"static_assert",
	"static_cast",
	"struct",
	"switch",
	"template",
	"this",
	"thread_local",
	"throw",
	"true",
	"try",
	"typedef",
	"typeid",
	"typename",
	"union",
	"unsigned",
	"using",
	"virtual",
	"void",
	"volatile",
	"wchar_t",
	"while",
	"xor",
	"xor_eq",
}
cpp_types := [?]string {
	"string",
	"vector",
	"array",
	"span",
	"map",
	"unordered_map",
	"set",
	"optional",
	"variant",
	"tuple",
	"unique_ptr",
	"shared_ptr",
	"weak_ptr",
	"size_t",
	"ptrdiff_t",
	"uint8_t",
	"uint16_t",
	"uint32_t",
	"uint64_t",
	"int8_t",
	"int16_t",
	"int32_t",
	"int64_t",
}
cpp_builtins := [?]string {
	"std",
	"cout",
	"cin",
	"cerr",
	"endl",
	"move",
	"forward",
	"make_unique",
	"make_shared",
	"printf",
	"malloc",
	"free",
	"nullptr",
	"true",
	"false",
}

odin_keywords := [?]string {
	"package",
	"import",
	"foreign",
	"where",
	"when",
	"if",
	"else",
	"for",
	"switch",
	"case",
	"break",
	"continue",
	"fallthrough",
	"defer",
	"return",
	"proc",
	"struct",
	"union",
	"enum",
	"bit_set",
	"map",
	"dynamic",
	"distinct",
	"using",
	"or_else",
	"or_return",
	"in",
	"not_in",
	"do",
	"context",
	"cast",
	"transmute",
	"auto_cast",
	"typeid_of",
	"size_of",
	"align_of",
	"offset_of",
	"len",
	"cap",
	"make",
	"new",
	"delete",
	"append",
	"clear",
	"resize",
	"reserve",
	"soa_zip",
	"soa_unzip",
	"matrix",
	"quaternion",
	"complex",
	"try",
	"assert",
}
odin_types := [?]string {
	"bool",
	"b8",
	"b16",
	"b32",
	"b64",
	"int",
	"i8",
	"i16",
	"i32",
	"i64",
	"i128",
	"uint",
	"u8",
	"u16",
	"u32",
	"u64",
	"u128",
	"uintptr",
	"f16",
	"f32",
	"f64",
	"complex64",
	"complex128",
	"quaternion128",
	"string",
	"cstring",
	"rawptr",
	"rune",
	"byte",
	"typeid",
	"any",
}
odin_builtins := [?]string {
	"fmt",
	"mem",
	"os",
	"strings",
	"math",
	"time",
	"true",
	"false",
	"nil",
	"context",
	"allocator",
	"temp_allocator",
	"proc",
	"struct",
	"enum",
	"union",
}

python_keywords := [?]string {
	"False",
	"None",
	"True",
	"and",
	"as",
	"assert",
	"async",
	"await",
	"break",
	"case",
	"class",
	"continue",
	"def",
	"del",
	"elif",
	"else",
	"except",
	"finally",
	"for",
	"from",
	"global",
	"if",
	"import",
	"in",
	"is",
	"lambda",
	"match",
	"nonlocal",
	"not",
	"or",
	"pass",
	"raise",
	"return",
	"try",
	"while",
	"with",
	"yield",
}
python_types := [?]string {
	"bool",
	"int",
	"float",
	"complex",
	"str",
	"bytes",
	"bytearray",
	"list",
	"tuple",
	"dict",
	"set",
	"frozenset",
	"range",
	"memoryview",
	"object",
	"type",
}
python_builtins := [?]string {
	"abs",
	"all",
	"any",
	"bin",
	"callable",
	"chr",
	"compile",
	"dir",
	"divmod",
	"enumerate",
	"eval",
	"exec",
	"filter",
	"format",
	"getattr",
	"globals",
	"hasattr",
	"hash",
	"help",
	"hex",
	"id",
	"input",
	"isinstance",
	"issubclass",
	"iter",
	"len",
	"locals",
	"map",
	"max",
	"min",
	"next",
	"oct",
	"open",
	"ord",
	"pow",
	"print",
	"property",
	"repr",
	"reversed",
	"round",
	"setattr",
	"slice",
	"sorted",
	"sum",
	"super",
	"vars",
	"zip",
	"__name__",
	"self",
	"cls",
}

code_editor_init :: proc(
	editor: ^Code_Editor,
	backing_buffer: []u8,
	initial_text: string = "",
	language: Code_Language = .ODIN,
) {
	editor^ = {}
	editor.buffer = backing_buffer
	editor.language = language
	editor.show_line_numbers = true
	editor.tab_width = 4
	editor.length = min(len(initial_text), len(backing_buffer))
	copy(editor.buffer[:editor.length], initial_text[:editor.length])
	editor.cursor = editor.length
	editor.anchor = editor.cursor
	editor.preferred_column = -1
}

code_editor_text :: #force_inline proc(editor: ^Code_Editor) -> string {
	return string(editor.buffer[:editor.length])
}

code_editor_set_text :: proc(editor: ^Code_Editor, text_value: string) {
	editor.length = min(len(text_value), len(editor.buffer))
	copy(editor.buffer[:editor.length], text_value[:editor.length])
	editor.cursor = clamp(editor.cursor, 0, editor.length)
	editor.anchor = editor.cursor
	editor.scroll_x, editor.scroll_y = 0, 0
	editor.preferred_column = -1
	editor.completion_open = false
}

code_editor_set_completion_dictionary :: proc(editor: ^Code_Editor, words: []string) {
	editor.completion_dictionary = words
}

editor_utf8_width :: #force_inline proc(ch: u8) -> int {
	if ch < 0x80 do return 1
	if (ch & 0xe0) == 0xc0 do return 2
	if (ch & 0xf0) == 0xe0 do return 3
	if (ch & 0xf8) == 0xf0 do return 4
	return 1
}

editor_prev_codepoint :: proc(editor: ^Code_Editor, index: int) -> int {
	i := clamp(index, 0, editor.length)
	if i == 0 do return 0
	i -= 1
	for i > 0 && (editor.buffer[i] & 0xc0) == 0x80 do i -= 1
	return i
}

editor_next_codepoint :: proc(editor: ^Code_Editor, index: int) -> int {
	i := clamp(index, 0, editor.length)
	if i >= editor.length do return editor.length
	return min(editor.length, i + editor_utf8_width(editor.buffer[i]))
}

editor_is_ident_start :: #force_inline proc(ch: u8) -> bool {
	return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_'
}

editor_is_ident :: #force_inline proc(ch: u8) -> bool {
	return editor_is_ident_start(ch) || (ch >= '0' && ch <= '9')
}

editor_is_digit :: #force_inline proc(ch: u8) -> bool {
	return ch >= '0' && ch <= '9'
}

editor_starts_with :: proc(value, prefix: string) -> bool {
	if len(prefix) > len(value) do return false
	return value[:len(prefix)] == prefix
}

editor_has_selection :: #force_inline proc(editor: ^Code_Editor) -> bool {
	return editor.cursor != editor.anchor
}

editor_selection :: #force_inline proc(editor: ^Code_Editor) -> (start, end: int) {
	return min(editor.cursor, editor.anchor), max(editor.cursor, editor.anchor)
}

editor_line_start :: proc(editor: ^Code_Editor, index: int) -> int {
	i := clamp(index, 0, editor.length)
	for i > 0 && editor.buffer[i - 1] != '\n' {
		i -= 1
	}
	return i
}

editor_line_end :: proc(editor: ^Code_Editor, index: int) -> int {
	i := clamp(index, 0, editor.length)
	for i < editor.length && editor.buffer[i] != '\n' {
		i += 1
	}
	return i
}

editor_line_and_column :: proc(editor: ^Code_Editor, index: int) -> (line, column: int) {
	limit := clamp(index, 0, editor.length)
	i := 0
	tab_width := max(editor.tab_width, 1)
	for i < limit {
		if editor.buffer[i] == '\n' {
			line += 1
			column = 0
			i += 1
			continue
		}
		if editor.buffer[i] == '\t' {
			column += tab_width
		} else {
			column += 1
		}
		i = min(limit, i + editor_utf8_width(editor.buffer[i]))
	}
	return
}

editor_visual_column_between :: proc(editor: ^Code_Editor, start, end: int) -> int {
	first := clamp(start, 0, editor.length)
	last := clamp(end, first, editor.length)
	column := 0
	tab_width := max(editor.tab_width, 1)
	for i := first; i < last; {
		if editor.buffer[i] == '\t' {
			column += tab_width
		} else {
			column += 1
		}
		i = min(last, i + editor_utf8_width(editor.buffer[i]))
	}
	return column
}

editor_line_count :: proc(editor: ^Code_Editor) -> int {
	count := 1
	for i in 0 ..< editor.length {
		if editor.buffer[i] == '\n' do count += 1
	}
	return count
}

editor_index_for_line_column :: proc(
	editor: ^Code_Editor,
	target_line, target_column: int,
) -> int {
	line := 0
	start := 0
	for i in 0 ..< editor.length {
		if line == target_line do break
		if editor.buffer[i] == '\n' {
			line += 1
			start = i + 1
		}
	}
	if line < target_line do return editor.length
	end := editor_line_end(editor, start)
	index := start
	column := 0
	tab_width := max(editor.tab_width, 1)
	for index < end && column < max(target_column, 0) {
		if editor.buffer[index] == '\t' {
			column += tab_width
		} else {
			column += 1
		}
		index = min(end, index + editor_utf8_width(editor.buffer[index]))
	}
	return index
}

editor_set_cursor :: proc(editor: ^Code_Editor, index: int, selecting: bool) {
	editor.cursor = clamp(index, 0, editor.length)
	if !selecting do editor.anchor = editor.cursor
}

editor_delete_range :: proc(editor: ^Code_Editor, start, end: int) -> bool {
	if editor.read_only do return false
	first := clamp(start, 0, editor.length)
	last := clamp(end, 0, editor.length)
	if last <= first do return false
	count := last - first
	for i := last; i < editor.length; i += 1 {
		editor.buffer[i - count] = editor.buffer[i]
	}
	editor.length -= count
	editor.cursor = first
	editor.anchor = first
	return true
}

editor_delete_selection :: proc(editor: ^Code_Editor) -> bool {
	if !editor_has_selection(editor) do return false
	start, end := editor_selection(editor)
	return editor_delete_range(editor, start, end)
}

editor_insert_bytes :: proc(editor: ^Code_Editor, at: int, bytes: []u8) -> bool {
	if editor.read_only || len(bytes) == 0 do return false
	insert_at := clamp(at, 0, editor.length)
	count := min(len(bytes), len(editor.buffer) - editor.length)
	if count <= 0 do return false
	for i := editor.length; i > insert_at; i -= 1 {
		editor.buffer[i + count - 1] = editor.buffer[i - 1]
	}
	copy(editor.buffer[insert_at:insert_at + count], bytes[:count])
	editor.length += count
	editor.cursor = insert_at + count
	editor.anchor = editor.cursor
	return true
}

editor_insert_string :: proc(editor: ^Code_Editor, value: string) -> bool {
	editor_delete_selection(editor)
	return editor_insert_bytes(editor, editor.cursor, transmute([]byte)value)
}

editor_word_left :: proc(editor: ^Code_Editor, index: int) -> int {
	i := clamp(index, 0, editor.length)
	for i > 0 && !editor_is_ident(editor.buffer[i - 1]) do i -= 1
	for i > 0 && editor_is_ident(editor.buffer[i - 1]) do i -= 1
	return i
}

editor_word_right :: proc(editor: ^Code_Editor, index: int) -> int {
	i := clamp(index, 0, editor.length)
	for i < editor.length && !editor_is_ident(editor.buffer[i]) do i += 1
	for i < editor.length && editor_is_ident(editor.buffer[i]) do i += 1
	return i
}

editor_move_vertical :: proc(editor: ^Code_Editor, delta_lines: int, selecting: bool) {
	line, column := editor_line_and_column(editor, editor.cursor)
	if editor.preferred_column < 0 do editor.preferred_column = column
	line = clamp(line + delta_lines, 0, editor_line_count(editor) - 1)
	editor_set_cursor(
		editor,
		editor_index_for_line_column(editor, line, editor.preferred_column),
		selecting,
	)
}

editor_copy :: proc(ctx: ^Context, editor: ^Code_Editor) -> bool {
	if !editor_has_selection(editor) || ctx.textbox_state.set_clipboard == nil do return false
	start, end := editor_selection(editor)
	return ctx.textbox_state.set_clipboard(
		ctx.textbox_state.clipboard_user_data,
		string(editor.buffer[start:end]),
	)
}

editor_cut :: proc(ctx: ^Context, editor: ^Code_Editor) -> bool {
	if editor.read_only do return false
	if editor_copy(ctx, editor) {
		return editor_delete_selection(editor)
	}
	return false
}

editor_paste :: proc(ctx: ^Context, editor: ^Code_Editor) -> bool {
	if editor.read_only || ctx.textbox_state.get_clipboard == nil do return false
	text_value, ok := ctx.textbox_state.get_clipboard(ctx.textbox_state.clipboard_user_data)
	if !ok do return false
	return editor_insert_string(editor, text_value)
}

editor_indent_string :: proc(editor: ^Code_Editor, out: []u8) -> int {
	line_start := editor_line_start(editor, editor.cursor)
	count := 0
	for i := line_start; i < editor.cursor && count < len(out); i += 1 {
		if editor.buffer[i] != ' ' && editor.buffer[i] != '\t' do break
		out[count] = editor.buffer[i]
		count += 1
	}
	return count
}

editor_insert_newline :: proc(editor: ^Code_Editor) -> bool {
	if editor.read_only do return false
	indent: [128]u8
	indent_count := editor_indent_string(editor, indent[:])
	extra := false
	before := editor.cursor - 1
	for before >= 0 && (editor.buffer[before] == ' ' || editor.buffer[before] == '\t') {
		before -= 1
	}
	if before >= 0 {
		ch := editor.buffer[before]
		extra = ch == '{' || ch == ':'
	}
	insert: [256]u8
	count := 0
	insert[count] = '\n'; count += 1
	count += copy(insert[count:], indent[:indent_count])
	if extra {
		spaces := max(editor.tab_width, 1)
		for _ in 0 ..< spaces {
			insert[count] = ' '
			count += 1
		}
	}
	return editor_insert_string(editor, string(insert[:count]))
}

editor_prefix_bounds :: proc(editor: ^Code_Editor) -> (start, end: int) {
	end = editor.cursor
	start = end
	for start > 0 && editor_is_ident(editor.buffer[start - 1]) do start -= 1
	return
}

editor_completion_exists :: proc(editor: ^Code_Editor, candidate: string) -> bool {
	for i in 0 ..< editor.completion_count {
		if editor.completion_items[i] == candidate do return true
	}
	return false
}

editor_add_completion :: proc(editor: ^Code_Editor, candidate, prefix: string) {
	if editor.completion_count >= MAX_COMPLETIONS || len(candidate) == 0 do return
	if !editor_starts_with(candidate, prefix) || candidate == prefix do return
	if editor_completion_exists(editor, candidate) do return
	index := editor.completion_count
	count := min(len(candidate), MAX_COMPLETION_BYTES - 1)
	copy(editor.completion_storage[index][:count], candidate[:count])
	editor.completion_storage[index][count] = 0
	editor.completion_items[index] = string(editor.completion_storage[index][:count])
	editor.completion_count += 1
}

editor_add_completion_source :: proc(editor: ^Code_Editor, words: []string, prefix: string) {
	for word in words {
		editor_add_completion(editor, word, prefix)
		if editor.completion_count >= MAX_COMPLETIONS do return
	}
}

editor_rebuild_completions :: proc(editor: ^Code_Editor) {
	editor.completion_count = 0
	editor.completion_index = 0
	start, end := editor_prefix_bounds(editor)
	prefix := string(editor.buffer[start:end])
	if len(prefix) == 0 {
		editor.completion_open = false
		return
	}

	switch editor.language {
	case .C:
		editor_add_completion_source(editor, c_keywords[:], prefix)
		editor_add_completion_source(editor, c_types[:], prefix)
		editor_add_completion_source(editor, c_builtins[:], prefix)
	case .CPP:
		editor_add_completion_source(editor, cpp_keywords[:], prefix)
		editor_add_completion_source(editor, cpp_types[:], prefix)
		editor_add_completion_source(editor, cpp_builtins[:], prefix)
	case .ODIN:
		editor_add_completion_source(editor, odin_keywords[:], prefix)
		editor_add_completion_source(editor, odin_types[:], prefix)
		editor_add_completion_source(editor, odin_builtins[:], prefix)
	case .PYTHON:
		editor_add_completion_source(editor, python_keywords[:], prefix)
		editor_add_completion_source(editor, python_types[:], prefix)
		editor_add_completion_source(editor, python_builtins[:], prefix)
	}

	editor_add_completion_source(editor, editor.completion_dictionary, prefix)

	// Add identifiers already present in the current document.
	i := 0
	for i < editor.length && editor.completion_count < MAX_COMPLETIONS {
		if !editor_is_ident_start(editor.buffer[i]) {
			i += 1
			continue
		}
		word_start := i
		i += 1
		for i < editor.length && editor_is_ident(editor.buffer[i]) do i += 1
		word := string(editor.buffer[word_start:i])
		editor_add_completion(editor, word, prefix)
	}
	editor.completion_open = editor.completion_count > 0
}

editor_accept_completion :: proc(editor: ^Code_Editor) -> bool {
	if !editor.completion_open || editor.completion_count == 0 do return false
	index := clamp(editor.completion_index, 0, editor.completion_count - 1)
	start, end := editor_prefix_bounds(editor)
	editor_delete_range(editor, start, end)
	ok := editor_insert_string(editor, editor.completion_items[index])
	editor.completion_open = false
	return ok
}

editor_contains_word :: proc(words: []string, token: string) -> bool {
	for word in words {
		if word == token do return true
	}
	return false
}

editor_token_is_keyword :: proc(language: Code_Language, token: string) -> bool {
	switch language {
	case .C:
		return editor_contains_word(c_keywords[:], token)
	case .CPP:
		return editor_contains_word(cpp_keywords[:], token)
	case .ODIN:
		return editor_contains_word(odin_keywords[:], token)
	case .PYTHON:
		return editor_contains_word(python_keywords[:], token)
	}
	return false
}

editor_token_is_type :: proc(language: Code_Language, token: string) -> bool {
	switch language {
	case .C:
		return editor_contains_word(c_types[:], token)
	case .CPP:
		return editor_contains_word(cpp_types[:], token)
	case .ODIN:
		return editor_contains_word(odin_types[:], token)
	case .PYTHON:
		return editor_contains_word(python_types[:], token)
	}
	return false
}

editor_token_is_builtin :: proc(language: Code_Language, token: string) -> bool {
	switch language {
	case .C:
		return editor_contains_word(c_builtins[:], token)
	case .CPP:
		return editor_contains_word(cpp_builtins[:], token)
	case .ODIN:
		return editor_contains_word(odin_builtins[:], token)
	case .PYTHON:
		return editor_contains_word(python_builtins[:], token)
	}
	return false
}

editor_language_name :: proc(language: Code_Language) -> string {
	switch language {
	case .C:
		return "C"
	case .CPP:
		return "C++"
	case .ODIN:
		return "Odin"
	case .PYTHON:
		return "Python"
	}
	return "Text"
}

editor_draw_token :: proc(
	ctx: ^Context,
	font: Font,
	token: string,
	x: ^f32,
	y: i32,
	color: Color,
) {
	if len(token) == 0 do return
	draw_text(ctx, font, token, {i32(x^), y}, color)
	x^ += f32(ctx.text_width(font, token))
}

editor_draw_code_line :: proc(
	ctx: ^Context,
	editor: ^Code_Editor,
	font: Font,
	line_text: string,
	x_start: f32,
	y: i32,
	char_width: f32,
	draw_line_text: bool,
	in_block_comment: ^bool,
) {
	x := x_start
	i := 0
	first_non_space := 0
	for first_non_space < len(line_text) &&
	    (line_text[first_non_space] == ' ' || line_text[first_non_space] == '\t') {
		first_non_space += 1
	}
	if !in_block_comment^ &&
	   first_non_space < len(line_text) &&
	   line_text[first_non_space] == '#' {
		if editor.language == .PYTHON {
			if draw_line_text do editor_draw_token(ctx, font, line_text, &x, y, ctx.style.colors[.CODE_COMMENT])
			return
		}
		if editor.language == .C || editor.language == .CPP {
			if draw_line_text do editor_draw_token(ctx, font, line_text, &x, y, ctx.style.colors[.CODE_PREPROCESSOR])
			return
		}
	}

	for i < len(line_text) {
		if in_block_comment^ {
			start := i
			for i < len(line_text) {
				if i + 1 < len(line_text) && line_text[i] == '*' && line_text[i + 1] == '/' {
					i += 2
					in_block_comment^ = false
					break
				}
				i += 1
			}
			if draw_line_text do editor_draw_token(ctx, font, line_text[start:i], &x, y, ctx.style.colors[.CODE_COMMENT])
			continue
		}

		ch := line_text[i]
		if ch == '\t' {
			x += char_width * f32(max(editor.tab_width, 1))
			i += 1
			continue
		}
		if ch == ' ' {
			start := i
			for i < len(line_text) && line_text[i] == ' ' do i += 1
			if draw_line_text do editor_draw_token(ctx, font, line_text[start:i], &x, y, ctx.style.colors[.CODE_TEXT])
			continue
		}

		if editor.language != .PYTHON &&
		   i + 1 < len(line_text) &&
		   ch == '/' &&
		   line_text[i + 1] == '/' {
			if draw_line_text do editor_draw_token(ctx, font, line_text[i:], &x, y, ctx.style.colors[.CODE_COMMENT])
			return
		}
		if editor.language != .PYTHON &&
		   i + 1 < len(line_text) &&
		   ch == '/' &&
		   line_text[i + 1] == '*' {
			start := i
			i += 2
			in_block_comment^ = true
			for i < len(line_text) {
				if i + 1 < len(line_text) && line_text[i] == '*' && line_text[i + 1] == '/' {
					i += 2
					in_block_comment^ = false
					break
				}
				i += 1
			}
			if draw_line_text do editor_draw_token(ctx, font, line_text[start:i], &x, y, ctx.style.colors[.CODE_COMMENT])
			continue
		}
		if editor.language == .PYTHON && ch == '#' {
			if draw_line_text do editor_draw_token(ctx, font, line_text[i:], &x, y, ctx.style.colors[.CODE_COMMENT])
			return
		}

		if ch == '"' || ch == '\'' {
			quote := ch
			start := i
			i += 1
			for i < len(line_text) {
				if line_text[i] == '\\' {
					i = min(i + 2, len(line_text))
					continue
				}
				if line_text[i] == quote {
					i += 1
					break
				}
				i += 1
			}
			if draw_line_text do editor_draw_token(ctx, font, line_text[start:i], &x, y, ctx.style.colors[.CODE_STRING])
			continue
		}

		if editor_is_digit(ch) ||
		   (ch == '.' && i + 1 < len(line_text) && editor_is_digit(line_text[i + 1])) {
			start := i
			i += 1
			for i < len(line_text) {
				c0 := line_text[i]
				if !(editor_is_digit(c0) || (c0 >= 'a' && c0 <= 'f') || (c0 >= 'A' && c0 <= 'F') || c0 == 'x' || c0 == 'X' || c0 == '.' || c0 == '_' || c0 == 'e' || c0 == 'E' || c0 == '+' || c0 == '-') do break
				i += 1
			}
			if draw_line_text do editor_draw_token(ctx, font, line_text[start:i], &x, y, ctx.style.colors[.CODE_NUMBER])
			continue
		}

		if editor_is_ident_start(ch) {
			start := i
			i += 1
			for i < len(line_text) && editor_is_ident(line_text[i]) do i += 1
			token := line_text[start:i]
			color := ctx.style.colors[.CODE_TEXT]
			if editor_token_is_keyword(editor.language, token) {
				color = ctx.style.colors[.CODE_KEYWORD]
			} else if editor_token_is_type(editor.language, token) {
				color = ctx.style.colors[.CODE_TYPE]
			} else if editor_token_is_builtin(editor.language, token) {
				color = ctx.style.colors[.CODE_FUNCTION]
			} else {
				next := i
				for next < len(line_text) && (line_text[next] == ' ' || line_text[next] == '\t') do next += 1
				if next < len(line_text) && line_text[next] == '(' {
					color = ctx.style.colors[.CODE_FUNCTION]
				}
			}
			if draw_line_text do editor_draw_token(ctx, font, token, &x, y, color)
			continue
		}

		width := min(editor_utf8_width(line_text[i]), len(line_text) - i)
		if draw_line_text do editor_draw_token(ctx, font, line_text[i:i + width], &x, y, ctx.style.colors[.CODE_TEXT])
		i += width
	}
}

editor_index_from_mouse :: proc(
	editor: ^Code_Editor,
	code_rect: Rect,
	gutter_width: i32,
	char_width, line_height: f32,
	mouse: Vec2,
) -> int {
	line := max(0, int((f32(mouse.y - code_rect.y) + editor.scroll_y) / line_height))
	column := max(
		0,
		int(
			(f32(mouse.x - (code_rect.x + gutter_width)) + editor.scroll_x + char_width * 0.5) /
			char_width,
		),
	)
	return editor_index_for_line_column(editor, line, column)
}

editor_ensure_cursor_visible :: proc(
	editor: ^Code_Editor,
	visible_width, visible_height, char_width, line_height: f32,
) {
	line, column := editor_line_and_column(editor, editor.cursor)
	x := f32(column) * char_width
	y := f32(line) * line_height
	if x - editor.scroll_x < 0 do editor.scroll_x = x
	if x - editor.scroll_x > visible_width - char_width do editor.scroll_x = x - visible_width + char_width
	if y - editor.scroll_y < 0 do editor.scroll_y = y
	if y - editor.scroll_y > visible_height - line_height do editor.scroll_y = y - visible_height + line_height
	editor.scroll_x = max(editor.scroll_x, 0)
	editor.scroll_y = max(editor.scroll_y, 0)
}

code_editor :: proc(ctx: ^Context, editor: ^Code_Editor, opt: Options = {}) -> (res: Result_Set) {
	id := get_id(ctx, uintptr(editor))
	r := layout_next(ctx)
	update_control(ctx, id, r, opt | {.HOLD_FOCUS})

	font := font_from_role(ctx, .MONO)
	small_font := font_from_role(ctx, .SMALL)
	char_width := f32(max(1, ctx.text_width(font, "M")))
	line_height := f32(ctx.text_height(font) + 5)
	status_height: i32 = 24
	code_rect := Rect{r.x + 1, r.y + 1, max(1, r.w - 2), max(1, r.h - status_height - 2)}
	total_lines := editor_line_count(editor)
	line_digits := ctx.text_width(small_font, fmt.tprintf("%d", total_lines))
	gutter_width := editor.show_line_numbers ? max(42, line_digits + 18) : 8
	text_rect := Rect {
		code_rect.x + gutter_width,
		code_rect.y,
		max(1, code_rect.w - gutter_width),
		code_rect.h,
	}
	changed := false
	accepted_completion := false

	if rect_overlaps_vec2(code_rect, ctx.mouse_pos) &&
	   (ctx.scroll_delta.x != 0 || ctx.scroll_delta.y != 0) {
		if .SHIFT in ctx.key_down_bits {
			editor.scroll_x += f32(ctx.scroll_delta.y)
		} else {
			editor.scroll_y += f32(ctx.scroll_delta.y)
		}
		ctx.scroll_delta = {}
	}

	if rect_overlaps_vec2(code_rect, ctx.mouse_pos) {
		rl.SetMouseCursor(.IBEAM)
	}

	if .LEFT in ctx.mouse_pressed_bits && rect_overlaps_vec2(code_rect, ctx.mouse_pos) {
		set_focus(ctx, id)
		index := editor_index_from_mouse(
			editor,
			code_rect,
			gutter_width,
			char_width,
			line_height,
			ctx.mouse_pos,
		)
		editor.cursor = index
		if .SHIFT not_in ctx.key_down_bits do editor.anchor = index
		editor.preferred_column = -1
		editor.completion_open = false
	} else if ctx.focus_id == id &&
	   .LEFT in ctx.mouse_down_bits &&
	   rect_overlaps_vec2(code_rect, ctx.mouse_pos) {
		editor.cursor = editor_index_from_mouse(
			editor,
			code_rect,
			gutter_width,
			char_width,
			line_height,
			ctx.mouse_pos,
		)
		editor.preferred_column = -1
	}

	if ctx.focus_id == id {
		selecting := .SHIFT in ctx.key_down_bits
		ctrl := .CTRL in ctx.key_down_bits

		if ctrl && .SPACE in ctx.key_pressed_bits {
			editor_rebuild_completions(editor)
		}

		if editor.completion_open {
			if .UP in ctx.key_pressed_bits {
				editor.completion_index =
					(editor.completion_index - 1 + editor.completion_count) %
					editor.completion_count
			}
			if .DOWN in ctx.key_pressed_bits {
				editor.completion_index = (editor.completion_index + 1) % editor.completion_count
			}
			if .ESCAPE in ctx.key_pressed_bits {
				editor.completion_open = false
			}
			if .TAB in ctx.key_pressed_bits || .RETURN in ctx.key_pressed_bits {
				if editor_accept_completion(editor) {
					changed = true
					accepted_completion = true
				}
			}
		}

		if ctrl && .A in ctx.key_pressed_bits {
			editor.anchor = 0
			editor.cursor = editor.length
		}
		if ctrl && .C in ctx.key_pressed_bits do _ = editor_copy(ctx, editor)
		if ctrl && .X in ctx.key_pressed_bits && editor_cut(ctx, editor) do changed = true
		if ctrl && .V in ctx.key_pressed_bits && editor_paste(ctx, editor) do changed = true

		if !accepted_completion {
			if .LEFT in ctx.key_pressed_bits {
				if editor_has_selection(editor) && !selecting && !ctrl {
					start, _ := editor_selection(editor)
					editor_set_cursor(editor, start, false)
				} else {
					next :=
						ctrl ? editor_word_left(editor, editor.cursor) : editor_prev_codepoint(editor, editor.cursor)
					editor_set_cursor(editor, next, selecting)
				}
				editor.preferred_column = -1
				editor.completion_open = false
			}
			if .RIGHT in ctx.key_pressed_bits {
				if editor_has_selection(editor) && !selecting && !ctrl {
					_, end := editor_selection(editor)
					editor_set_cursor(editor, end, false)
				} else {
					next :=
						ctrl ? editor_word_right(editor, editor.cursor) : editor_next_codepoint(editor, editor.cursor)
					editor_set_cursor(editor, next, selecting)
				}
				editor.preferred_column = -1
				editor.completion_open = false
			}
			if !editor.completion_open {
				if .UP in ctx.key_pressed_bits do editor_move_vertical(editor, -1, selecting)
				if .DOWN in ctx.key_pressed_bits do editor_move_vertical(editor, 1, selecting)
			}
			if .HOME in ctx.key_pressed_bits {
				editor_set_cursor(editor, editor_line_start(editor, editor.cursor), selecting)
				editor.preferred_column = -1
			}
			if .END in ctx.key_pressed_bits {
				editor_set_cursor(editor, editor_line_end(editor, editor.cursor), selecting)
				editor.preferred_column = -1
			}
			page_lines := max(1, int(f32(code_rect.h) / line_height) - 1)
			if .PAGE_UP in ctx.key_pressed_bits do editor_move_vertical(editor, -page_lines, selecting)
			if .PAGE_DOWN in ctx.key_pressed_bits do editor_move_vertical(editor, page_lines, selecting)

			if .BACKSPACE in ctx.key_pressed_bits && !editor.read_only {
				if editor_delete_selection(editor) {
					changed = true
				} else if editor.cursor > 0 {
					start :=
						ctrl ? editor_word_left(editor, editor.cursor) : editor_prev_codepoint(editor, editor.cursor)
					changed = editor_delete_range(editor, start, editor.cursor)
				}
			}
			if .DELETE in ctx.key_pressed_bits && !editor.read_only {
				if editor_delete_selection(editor) {
					changed = true
				} else if editor.cursor < editor.length {
					end :=
						ctrl ? editor_word_right(editor, editor.cursor) : editor_next_codepoint(editor, editor.cursor)
					changed = editor_delete_range(editor, editor.cursor, end)
				}
			}
			if .RETURN in ctx.key_pressed_bits && !editor.completion_open {
				if editor_insert_newline(editor) do changed = true
				editor.completion_open = false
			}
			if .TAB in ctx.key_pressed_bits && !editor.completion_open && !editor.read_only {
				spaces: [16]u8
				count := min(max(editor.tab_width, 1), len(spaces))
				for i in 0 ..< count do spaces[i] = ' '
				if editor_insert_string(editor, string(spaces[:count])) do changed = true
			}
		}

		if !ctrl &&
		   .ALT not_in ctx.key_down_bits &&
		   strings.builder_len(ctx.text_input) > 0 &&
		   !editor.read_only {
			input := strings.to_string(ctx.text_input)
			if len(input) > 0 && editor_insert_string(editor, input) {
				changed = true
			}
		}

		if changed && !accepted_completion {
			start, end := editor_prefix_bounds(editor)
			if end - start >= 2 && end > 0 && editor_is_ident(editor.buffer[end - 1]) {
				editor_rebuild_completions(editor)
			} else {
				editor.completion_open = false
			}
		}
	}

	max_scroll_y := max(0, f32(total_lines) * line_height - f32(code_rect.h))
	editor.scroll_y = clamp(editor.scroll_y, 0, max_scroll_y)
	editor.scroll_x = max(editor.scroll_x, 0)
	if ctx.focus_id == id {
		editor_ensure_cursor_visible(
			editor,
			f32(text_rect.w - 8),
			f32(text_rect.h),
			char_width,
			line_height,
		)
	}

	// Frame and editor background.
	draw_rounded_rect(ctx, r, ctx.style.colors[.CODE_BG], ctx.style.control_radius)
	draw_rounded_outline(
		ctx,
		r,
		ctx.style.colors[ctx.focus_id == id ? .BORDER_FOCUS : .BORDER],
		ctx.style.control_radius,
		ctx.focus_id == id ? 1.5 : 1,
	)
	draw_rect(
		ctx,
		Rect{code_rect.x, code_rect.y, gutter_width, code_rect.h},
		ctx.style.colors[.CODE_GUTTER],
	)
	draw_line(
		ctx,
		{f32(code_rect.x + gutter_width), f32(code_rect.y)},
		{f32(code_rect.x + gutter_width), f32(code_rect.y + code_rect.h)},
		ctx.style.colors[.BORDER],
	)

	push_clip_rect(ctx, code_rect)
	cursor_line, _ := editor_line_and_column(editor, editor.cursor)
	selection_start, selection_end := editor_selection(editor)
	line_start := 0
	line_number := 0
	in_block_comment := false
	for {
		line_end := line_start
		for line_end < editor.length && editor.buffer[line_end] != '\n' do line_end += 1
		y_f := f32(code_rect.y) + f32(line_number) * line_height - editor.scroll_y
		y := i32(y_f)
		visible := y_f + line_height >= f32(code_rect.y) && y_f <= f32(code_rect.y + code_rect.h)
		if visible {
			if line_number == cursor_line && ctx.focus_id == id {
				current_color := ctx.style.colors[.BASE_HOVER]
				current_color.a = 120
				draw_rect(ctx, Rect{text_rect.x, y, text_rect.w, i32(line_height)}, current_color)
			}
			if editor_has_selection(editor) {
				overlap_start := max(selection_start, line_start)
				overlap_end := min(selection_end, line_end)
				if overlap_end > overlap_start ||
				   (selection_end > line_end && overlap_start <= line_end) {
					col_start := editor_visual_column_between(editor, line_start, overlap_start)
					col_end := editor_visual_column_between(editor, line_start, overlap_end)
					if selection_end > line_end do col_end += 1
					sx := f32(text_rect.x) + f32(col_start) * char_width - editor.scroll_x
					sw := max(char_width, f32(col_end - col_start) * char_width)
					draw_rect(
						ctx,
						Rect{i32(sx), y, i32(sw), i32(line_height)},
						ctx.style.colors[.SELECTION_BG],
					)
				}
			}
			if editor.show_line_numbers {
				line_text_num := fmt.tprintf("%d", line_number + 1)
				num_x := code_rect.x + gutter_width - 8 - ctx.text_width(small_font, line_text_num)
				draw_text(
					ctx,
					small_font,
					line_text_num,
					{num_x, y + 2},
					line_number == cursor_line ? ctx.style.colors[.TEXT] : ctx.style.colors[.TEXT_DIM],
				)
			}
		}
		line_text := string(editor.buffer[line_start:line_end])
		editor_draw_code_line(
			ctx,
			editor,
			font,
			line_text,
			f32(text_rect.x + 6) - editor.scroll_x,
			y + 1,
			char_width,
			visible,
			&in_block_comment,
		)
		if line_end >= editor.length do break
		line_start = line_end + 1
		line_number += 1
	}

	if ctx.focus_id == id && !editor_has_selection(editor) && int(rl.GetTime() * 2) % 2 == 0 {
		line, column := editor_line_and_column(editor, editor.cursor)
		caret_x := f32(text_rect.x + 6) + f32(column) * char_width - editor.scroll_x
		caret_y := f32(code_rect.y) + f32(line) * line_height - editor.scroll_y
		draw_rect(
			ctx,
			Rect{i32(caret_x), i32(caret_y + 2), 2, ctx.text_height(font) + 1},
			ctx.style.colors[.TEXT],
		)
	}
	pop_clip_rect(ctx)

	// Completion popup.
	if editor.completion_open && editor.completion_count > 0 && ctx.focus_id == id {
		line, column := editor_line_and_column(editor, editor.cursor)
		popup_rows := min(editor.completion_count, 8)
		popup_w := min(260, max(170, text_rect.w - 10))
		popup_h := i32(popup_rows * 24 + 8)
		popup_x := i32(f32(text_rect.x + 6) + f32(column) * char_width - editor.scroll_x)
		popup_y := i32(f32(code_rect.y) + f32(line + 1) * line_height - editor.scroll_y)
		popup_x = clamp(popup_x, r.x + 4, r.x + r.w - popup_w - 4)
		if popup_y + popup_h > r.y + r.h - status_height do popup_y -= popup_h + i32(line_height)
		popup := Rect{popup_x, popup_y, popup_w, popup_h}
		draw_rounded_rect(ctx, popup, ctx.style.colors[.TOOLTIP_BG], 7)
		draw_rounded_outline(ctx, popup, ctx.style.colors[.BORDER_FOCUS], 7, 1)
		first := clamp(
			editor.completion_index - 3,
			0,
			max(0, editor.completion_count - popup_rows),
		)
		for row in 0 ..< popup_rows {
			item_index := first + row
			item_rect := Rect{popup.x + 4, popup.y + 4 + i32(row) * 24, popup.w - 8, 23}
			hovered := rect_overlaps_vec2(item_rect, ctx.mouse_pos)
			if item_index == editor.completion_index || hovered {
				draw_rounded_rect(
					ctx,
					item_rect,
					ctx.style.colors[item_index == editor.completion_index ? .ACCENT : .BUTTON_HOVER],
					5,
				)
			}
			draw_text(
				ctx,
				font,
				editor.completion_items[item_index],
				{item_rect.x + 7, item_rect.y + 3},
				ctx.style.colors[item_index == editor.completion_index ? .ACCENT_TEXT : .TEXT],
			)
			if hovered && .LEFT in ctx.mouse_released_bits {
				editor.completion_index = item_index
				if editor_accept_completion(editor) {
					changed = true
					res += {.CHANGE}
				}
			}
		}
	}

	// Status bar.
	status := Rect{r.x + 1, r.y + r.h - status_height, r.w - 2, status_height - 1}
	draw_rect(ctx, status, ctx.style.colors[.TITLE_BG])
	line, column := editor_line_and_column(editor, editor.cursor)
	status_text := fmt.tprintf(
		"%s   Ln %d, Col %d   %d bytes%s",
		editor_language_name(editor.language),
		line + 1,
		column + 1,
		editor.length,
		editor.read_only ? "   read-only" : "",
	)
	draw_text(
		ctx,
		small_font,
		status_text,
		{status.x + 8, status.y + (status.h - ctx.text_height(small_font)) / 2},
		ctx.style.colors[.TEXT_DIM],
	)

	if changed {
		res += {.CHANGE}
	}
	return
}
