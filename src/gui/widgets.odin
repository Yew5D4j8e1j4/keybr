package main

// 1:1 keybr-widget primitives in Sati matching keybr-widget/lib/components/*.

import "core:fmt"
import "core:strings"
import sati "sati:."

ui_text :: proc(str: string, font: sati.Font, size: f32, color: sati.RGBA, line_h: f32 = 0) {
	sati.text(str, sati.Text_Config{
		font          = font,
		font_size     = u16(max(1, int(size + 0.5))),
		line_height   = line_h > 0 ? u16(int(line_h + 0.5)) : 0,
		color         = color,
		wrap_mode     = .None,
		unscaled_text = true,
	})
}

ui_text_wrap :: proc(str: string, font: sati.Font, size: f32, color: sati.RGBA, line_h: f32 = 0) {
	sati.text(str, sati.Text_Config{
		font          = font,
		font_size     = u16(max(1, int(size + 0.5))),
		line_height   = line_h > 0 ? u16(int(line_h + 0.5)) : 0,
		color         = color,
		wrap_mode     = .Words,
		unscaled_text = true,
	})
}

// Button.tsx + Button.module.less:
// min-w: 10rem (or size_rem), h: 2rem, px: 1.5rem, radius: 0.25rem, bg: --accent, fg: --primary-l2, 0.85rem UPPERCASE.
keybr_button :: proc(
	app: ^App,
	p: Palette,
	rem: f32,
	id_str: string,
	label: string,
	icon: Maybe(Icon_Kind) = nil,
	min_w_rem: f32 = 10.0,
	disclosure: Maybe(bool) = nil,
) -> bool {
	clicked := false
	id := sati.id(id_str)
	r := 0.25 * rem
	cfg := sati.Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.fit(min_w_rem * rem),
		height           = sati.fixed(2.0 * rem),
		padding          = {left = 1.5 * rem, right = 1.5 * rem},
		child_gap        = 0.4 * rem,
		alignment        = {x = .Center, y = .Center},
		corner_radius    = sati.corners(r),
		color            = p.button_bg,
	}

	if sati.box(cfg, id) {
		inter := sati.interact()
		if inter.hovered {
			sati.set_cursor(.Pointer)
			sati.draw_rect({0, 0, 1, 1}, p.button_focus_bg, sati.corners(r), .Normalized)
		}
		if inter.activated {
			clicked = true
		}
		if open, has_disc := disclosure.?; has_disc {
			draw_disclosure_arrow(0.75 * rem, p.button_fg, open)
		} else if ic, has_ic := icon.?; has_ic {
			draw_icon(ic, 1.4 * rem, p.button_fg, p.button_bg)
		}
		upper := strings.to_upper(label, context.temp_allocator)
		ui_text(upper, app.font_ui, 0.85 * rem, p.button_fg)
	}
	return clicked
}

Disclosure_Arrow_Data :: struct {
	color: sati.RGBA,
	open:  bool,
}

paint_disclosure_arrow :: proc(canvas: ^sati.Paint_Canvas, bounds: sati.Bounds, raw_data: rawptr) {
	data := (^Disclosure_Arrow_Data)(raw_data)^
	w := bounds.width
	h := bounds.height
	if data.open {
		// Downward-pointing triangle (▼)
		p0 := [2]f32{w * 0.12, h * 0.25}
		p1 := [2]f32{w * 0.88, h * 0.25}
		p2 := [2]f32{w * 0.50, h * 0.80}
		sati.paint_canvas_triangle(canvas, p0, p1, p2, data.color)
	} else {
		// Right-pointing triangle (►)
		p0 := [2]f32{w * 0.25, h * 0.12}
		p1 := [2]f32{w * 0.80, h * 0.50}
		p2 := [2]f32{w * 0.25, h * 0.88}
		sati.paint_canvas_triangle(canvas, p0, p1, p2, data.color)
	}
}

draw_disclosure_arrow :: proc(size: f32, color: sati.RGBA, open: bool) {
	acfg := sati.Box_Config{
		width  = sati.fixed(size),
		height = sati.fixed(size),
	}
	if sati.box(acfg) {
		sati.draw_custom(paint_disclosure_arrow, Disclosure_Arrow_Data{color = color, open = open})
	}
}

// IconButton.tsx + IconButton.module.less:
// min-w: 2rem, min-h: 2rem, transparent bg, 1.8rem icon fill --accent.
keybr_icon_button :: proc(
	p: Palette,
	rem: f32,
	id_str: string,
	icon: Icon_Kind,
	icon_color: sati.RGBA = {},
	tooltip: string = "",
) -> (clicked: bool, hovered: bool) {
	id := sati.id(id_str)
	cfg := sati.Box_Config{
		width     = sati.fixed(2.0 * rem),
		height    = sati.fixed(2.0 * rem),
		alignment = {x = .Center, y = .Center},
	}
	if sati.box(cfg, id) {
		inter := sati.interact()
		hovered = inter.hovered
		if hovered do sati.set_cursor(.Pointer)
		clicked = inter.activated
		col := icon_color.a > 0 ? icon_color : (hovered ? p.accent_l2 : p.button_bg)
		draw_icon(icon, 1.8 * rem, col, p.bg)

		if hovered && len(tooltip) > 0 {
			borders := []sati.Border{{width = sati.insets(1), color = p.separator}}
			shadows := []sati.Shadow{{offset = {0, 0.25 * rem}, blur = 0.75 * rem, color = p.shadow}}
			tcfg := sati.Rich_Box_Config{
				padding  = {left = 0.6 * rem, right = 0.6 * rem, top = 0.3 * rem, bottom = 0.3 * rem},
				color    = p.popup_bg,
				border   = borders,
				shadow   = shadows,
				floating = sati.Floating_Config{
					anchor           = .Parent,
					target_alignment = {x = .Center, y = .End},
					self_alignment   = {x = .Center, y = .Start},
					offset           = {0, 6},
					z_index          = 380,
				},
			}
			if sati.rich_box(tcfg) {
				ui_text(tooltip, g_app.font_ui, 0.85 * rem, p.popup_fg)
			}
		}
	}
	return
}

// CheckBox.tsx + CheckBox.module.less:
// h: 2rem, 2rem x 2rem outlined icon in --accent, 0.5rem gap, label.
keybr_checkbox :: proc(
	app: ^App,
	p: Palette,
	rem: f32,
	id_str: string,
	label: string,
	checked: ^bool,
	disabled: bool = false,
) -> bool {
	changed := false
	id := sati.id(id_str)
	cfg := sati.Rich_Box_Config{
		layout_direction = .LeftToRight,
		height           = sati.fixed(2.0 * rem),
		child_gap        = 0.5 * rem,
		alignment        = {x = .Start, y = .Center},
	}
	if disabled {
		cfg.opacity = f32(0.7)
	}
	if sati.rich_box(cfg, id) {
		inter := sati.interact()
		if !disabled {
			if inter.hovered do sati.set_cursor(.Pointer)
			if inter.activated {
				checked^ = !checked^
				changed = true
			}
		}
		draw_icon(checked^ ? .Checkbox_Checked : .Checkbox_Unchecked, 1.6 * rem, p.button_bg, p.bg)
		ui_text(label, app.font_ui, 1.0 * rem, p.text)
	}
	return changed
}

// RadioBox.tsx + RadioBox.module.less:
// h: 2rem, 2rem x 2rem radio icon in --accent, 0.5rem gap, label.
keybr_radiobox :: proc(
	app: ^App,
	p: Palette,
	rem: f32,
	id_str: string,
	label: string,
	selected: bool,
) -> bool {
	clicked := false
	id := sati.id(id_str)
	cfg := sati.Box_Config{
		layout_direction = .LeftToRight,
		height           = sati.fixed(2.0 * rem),
		child_gap        = 0.5 * rem,
		alignment        = {x = .Start, y = .Center},
	}
	if sati.box(cfg, id) {
		inter := sati.interact()
		if inter.hovered do sati.set_cursor(.Pointer)
		if inter.activated {
			clicked = true
		}
		draw_icon(selected ? .Radio_Checked : .Radio_Unchecked, 1.6 * rem, p.button_bg, p.bg)
		ui_text(label, app.font_ui, 1.0 * rem, p.text)
	}
	return clicked
}

Range_Draw_Data :: struct {
	t:          f32,
	color:      sati.RGBA,
	thumb_diam: f32,
}

// Range.tsx + Range.module.less:
// h: 2rem, 1px track in --accent, 1.8rem circular thumb in --accent.
keybr_range :: proc(
	p: Palette,
	rem: f32,
	id_str: string,
	val: ^f64,
	min_v, max_v, step: f64,
	width_rem: f32 = 16.0,
) -> bool {
	changed := false
	id := sati.id(id_str)
	cfg := sati.Box_Config{
		width  = sati.fixed(width_rem * rem),
		height = sati.fixed(2.0 * rem),
	}

	t := f32(0)
	if max_v > min_v {
		t = f32(clamp((val^ - min_v) / (max_v - min_v), 0, 1))
	}

	if sati.box(cfg, id) {
		inter := sati.interact()
		if inter.hovered do sati.set_cursor(.Pointer)
		if inter.pressed || inter.held {
			if rect, ok := sati.previous_bounds(); ok && rect.width > 1 {
				mp := sati.get_pointer_position()
				nt := clamp((mp.x - rect.x) / rect.width, 0, 1)
				raw := min_v + f64(nt) * (max_v - min_v)
				if step > 0 {
					steps := f64(int((raw - min_v) / step + 0.5))
					raw = clamp(min_v + steps * step, min_v, max_v)
				}
				if raw != val^ {
					val^ = raw
					changed = true
					t = f32(clamp((val^ - min_v) / (max_v - min_v), 0, 1))
				}
			}
		}
		sati.draw_custom(paint_range, Range_Draw_Data{
			t          = t,
			color      = p.button_bg,
			thumb_diam = 1.6 * rem,
		})
	}
	return changed
}

paint_range :: proc(canvas: ^sati.Paint_Canvas, bounds: sati.Bounds, raw_data: rawptr) {
	data := (^Range_Draw_Data)(raw_data)^
	cy := bounds.height * 0.5
	r := data.thumb_diam * 0.5
	sati.paint_canvas_line(canvas, {0, cy + 0.5}, {bounds.width, cy + 0.5}, data.color, 1.0)
	cx := r + data.t * max(0, bounds.width - data.thumb_diam)
	sati.paint_canvas_circle(canvas, {cx, cy}, r, data.color)
}

// OptionList.tsx + OptionListButton + OptionListMenu:
// Button: min-w 20rem, h 2rem, px 1.5rem, bg --accent, fg --primary-l2, arrow ► / ▼.
// Floating menu: max-h 20rem scrollable, items h 2rem px 1.5rem, bg --accent-l1, hover --accent-l2, selected --accent-d1.
keybr_option_list :: proc(
	app: ^App,
	p: Palette,
	rem: f32,
	id_str: string,
	options: []string,
	selected_idx: ^int,
	open_id: ^string,
	min_w_rem: f32 = 20.0,
) -> bool {
	changed := false
	is_open := open_id^ == id_str
	btn_id := sati.id(id_str)

	current_label := "-"
	if selected_idx^ >= 0 && selected_idx^ < len(options) {
		current_label = options[selected_idx^]
	}

	bcfg := sati.Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.fixed(min_w_rem * rem),
		height           = sati.fixed(2.0 * rem),
		padding          = {left = 1.5 * rem, right = 1.5 * rem},
		alignment        = {x = .Start, y = .Center},
		color            = is_open ? p.button_focus_bg : p.button_bg,
	}

	btn_elem: sati.Element_ID
	if sati.box(bcfg, btn_id) {
		btn_elem = sati.get_element_id()
		inter := sati.interact()
		if inter.hovered do sati.set_cursor(.Pointer)
		if inter.activated {
			open_id^ = is_open ? "" : id_str
			is_open = open_id^ == id_str
		}
		lcfg := sati.Box_Config{width = sati.grow()}
		if sati.box(lcfg) {
			ui_text(current_label, app.font_ui, 1.0 * rem, p.button_fg)
		}
		draw_disclosure_arrow(0.75 * rem, p.button_fg, is_open)
	}

	if is_open && btn_elem.id != 0 {
		shadows := []sati.Shadow{{offset = {0, 0.35 * rem}, blur = 1.25 * rem, color = with_alpha(p.shadow, min(p.shadow.a, 0.42))}}
		mcfg := sati.Rich_Box_Config{
			layout_direction = .TopToBottom,
			width            = sati.fixed(min_w_rem * rem),
			height           = sati.fit(0, 20.0 * rem),
			clip             = {vertical = true},
			scroll           = {vertical = true},
			color            = p.menu_bg,
			shadow           = shadows,
			floating         = sati.Floating_Config{
				anchor           = .Element,
				target           = btn_elem,
				target_alignment = {x = .Start, y = .End},
				self_alignment   = {x = .Start, y = .Start},
				z_index          = 250,
			},
		}
		menu_id := sati.id(fmt.tprintf("%s_menu", id_str))
		if sati.rich_box(mcfg, menu_id) {
			for opt, idx in options {
				icfg := sati.Box_Config{
					width     = sati.grow(),
					height    = sati.fixed(2.0 * rem),
					padding   = {left = 1.5 * rem, right = 1.5 * rem},
					alignment = {x = .Start, y = .Center},
					color     = idx == selected_idx^ ? p.menu_selected_bg : p.menu_bg,
				}
				item_id := sati.id(fmt.tprintf("%s_opt_%d", id_str, idx))
				if sati.box(icfg, item_id) {
					inter := sati.interact()
					if inter.hovered {
						sati.set_cursor(.Pointer)
						if idx != selected_idx^ {
							sati.draw_rect({0, 0, 1, 1}, p.menu_hover_bg, {}, .Normalized)
						}
					}
					if inter.activated {
						if selected_idx^ != idx {
							selected_idx^ = idx
							changed = true
						}
						open_id^ = ""
					}
					ui_text(opt, app.font_ui, 1.0 * rem, p.menu_fg)
				}
			}
		}
	}
	return changed
}

// TabList.tsx + TabList.module.less
keybr_tab_list :: proc(
	app: ^App,
	p: Palette,
	rem: f32,
	id_prefix: string,
	labels: []string,
	selected: ^int,
) -> bool {
	changed := false
	rcfg := sati.Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.grow(),
		height           = sati.fixed(3.0 * rem),
	}
	if sati.box(rcfg) {
		// spacer_first (3rem, bottom border)
		s1 := sati.Box_Config{width = sati.fixed(3.0 * rem), height = sati.fixed(3.0 * rem)}
		if sati.box(s1) {
			sati.draw_line({0, 3.0 * rem - 0.5}, {3.0 * rem, 3.0 * rem - 0.5}, p.separator, 1)
		}

		for lbl, idx in labels {
			if idx > 0 {
				sm := sati.Box_Config{width = sati.fixed(1.0 * rem), height = sati.fixed(3.0 * rem)}
				if sati.box(sm) {
					sati.draw_line({0, 3.0 * rem - 0.5}, {1.0 * rem, 3.0 * rem - 0.5}, p.separator, 1)
				}
			}
			active := idx == selected^
			tcfg := sati.Box_Config{
				width     = sati.fit(10.0 * rem),
				height    = sati.fixed(3.0 * rem),
				padding   = {left = 1.0 * rem, right = 1.0 * rem},
				alignment = {x = .Center, y = .Center},
			}
			tid := sati.id(fmt.tprintf("%s_tab_%d", id_prefix, idx))
			if sati.box(tcfg, tid) {
				inter := sati.interact()
				if inter.hovered do sati.set_cursor(.Pointer)
				if inter.activated && !active {
					selected^ = idx
					changed = true
				}
				sati.draw_line({0, 0}, {1, 0}, p.separator, 1, false, .Normalized)
				sati.draw_line({0, 0}, {0, 1}, p.separator, 1, false, .Normalized)
				sati.draw_line({1, 0}, {1, 1}, p.separator, 1, false, .Normalized)
				if !active {
					sati.draw_line({0, 1}, {1, 1}, p.separator, 1, false, .Normalized)
				}
				ui_text(lbl, app.font_ui, 1.0 * rem, active ? p.text : p.text_f2)
			}
		}

		// spacer_last (flex: 1, bottom border)
		sl := sati.Box_Config{width = sati.grow(), height = sati.fixed(3.0 * rem)}
		if sati.box(sl) {
			sati.draw_line({0, 1}, {1, 1}, p.separator, 1, false, .Normalized)
		}
	}
	return changed
}

// FieldSet + Legend (Form.tsx + Form.module.less) — direct sati.box config helpers.
draw_fieldset_legend :: proc(app: ^App, p: Palette, rem: f32, legend: string) {
	if len(legend) > 0 {
		lcfg := sati.Box_Config{padding = {bottom = 0.25 * rem}}
		if sati.box(lcfg) {
			ui_text(legend, app.font_ui, 1.0 * rem, p.text_f1)
		}
	}
}

fieldset_cfg :: proc(p: Palette, rem: f32) -> sati.Box_Config {
	borders := make([]sati.Border, 1, context.temp_allocator)
	borders[0] = {width = sati.insets(1), color = p.separator}
	return sati.Box_Config{
		layout_direction = .TopToBottom,
		width            = sati.grow(),
		padding          = sati.insets(rem + 1),
		child_gap        = 1.0 * rem,
		border           = borders,
	}
}
