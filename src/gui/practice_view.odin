package main

// 1:1 Practice Screen matching:
// - page-practice/lib/practice/{Presenter,Controls,Indicators,KeyExtendedDetails,PracticeTour}.tsx
// - keybr-lesson-ui/lib/{indicators,gauges,Key,KeySet,CurrentKey,KeyDetails,Happiness,StreakList,DailyGoal}.tsx
// - keybr-textinput-ui/lib/{TextArea,TextLines,Cursor,chars,styles}.tsx
// - keybr-widget/lib/components/toast/{Toaster,Award}.tsx

import sa "core:container/small_array"
import "core:fmt"
import "core:math"
import "core:unicode"
import "core:unicode/utf8"
import les "keybr:lesson"
import res "keybr:result"
import cfg "keybr:settings"
import store "keybr:io_store"
import ti "keybr:textinput"
import sati "sati:."

Toast_Kind :: enum {
	New_Letter,
	Top_Speed,
	Top_Score,
	Daily_Goal,
	Info,
	Error,
}

Toast_Item :: struct {
	kind:      Toast_Kind,
	letter:    rune,
	created_s: f64,
	paused:    bool,
	msg:       [128]u8,
	msg_len:   int,
}

Hover_Popup_State :: enum {
	Hidden,
	Visible_In,
	Visible,
	Visible_Out,
}

Zoom_State :: struct {
	x, y:         f32,
	zoom:         f32, // default 1.0
	last_h:       f32,
	hover:        bool,
	was_hovered:  bool,
	hover_until:  f64,
	moving:      bool,
	grab_offset: [2]f32,
}

zoom_state_scale :: proc(z: ^Zoom_State) -> f32 {
	if z.zoom <= 0 do z.zoom = 1.0
	return z.zoom
}

// 1:1 port of keybr-widget/lib/components/zoomer/place.ts fitToScreen().
zoomer_fit_to_screen :: proc(z: ^Zoom_State, base_x, base_y, root_w, root_h: f32) {
	if z.zoom > 3.0 {
		z.zoom = 3.0
		return
	}
	if z.zoom < 0.5 {
		z.zoom = 0.5
		return
	}
	vp := sati.get_viewport_size()
	if root_w <= 0 || root_h <= 0 || vp.x <= 0 || vp.y <= 0 do return
	if z.zoom > 1.0 && (root_w > vp.x || root_h > vp.y) {
		z.zoom = min((vp.x / root_w) * z.zoom, (vp.y / root_h) * z.zoom)
		return
	}
	area_left: f32 = 0
	area_top: f32 = 0
	area_right := vp.x - root_w
	area_bottom := vp.y - root_h
	cur_left := base_x + z.x
	cur_top := base_y + z.y
	if z.x != 0 {
		if cur_left < area_left {
			z.x += area_left - cur_left
		} else if cur_left > area_right {
			z.x -= cur_left - area_right
		}
	}
	if z.y != 0 {
		if cur_top < area_top {
			z.y += area_top - cur_top
		} else if cur_top > area_bottom {
			z.y -= cur_top - area_bottom
		}
	}
}

// 1:1 port of keybr-widget/lib/components/zoomer/Zoomer.tsx.
zoomer_update :: proc(
	z: ^Zoom_State,
	inter: sati.Response,
	other_moving: bool,
	base_x, base_y, root_w, root_h: f32,
) -> bool {
	if z.zoom <= 0 do z.zoom = 1.0
	now_s := sati.get_frame_time()

	if inter.hovered && !z.was_hovered {
		z.hover = !other_moving
		if z.hover do z.hover_until = now_s + 1.0
	} else if !inter.hovered && z.was_hovered {
		z.hover = false
	}
	z.was_hovered = inter.hovered

	if z.hover && now_s >= z.hover_until {
		z.hover = false
	}

	if inter.wheel_delta.y != 0 {
		dir: f32 = inter.wheel_delta.y > 0 ? 1.0 : -1.0
		z.zoom += dir * 0.05
		z.hover = true
		z.hover_until = now_s + 1.0
	}

	if inter.pressed && inter.captured && !z.moving {
		z.moving = true
		z.hover = false
		z.grab_offset = {z.x - inter.press_origin.x, z.y - inter.press_origin.y}
	}

	if z.moving {
		if inter.captured {
			mp := inter.pointer_position
			z.x = mp.x + z.grab_offset.x
			z.y = mp.y + z.grab_offset.y
		} else {
			z.moving = false
			z.hover = true
			z.hover_until = now_s + 1.0
		}
	}

	if inter.activated && .Alt in inter.press_modifiers {
		z.hover = false
		z.moving = false
		z.x = 0
		z.y = 0
		z.zoom = 1.0
	}

	zoomer_fit_to_screen(z, base_x, base_y, root_w, root_h)

	show_chrome := z.hover || z.moving
	if z.hover && !z.moving {
		sati.schedule_frame_in(f32(max(0.05, z.hover_until - now_s)))
	}
	return show_chrome
}

// Exact format.ts formatting: WPM 1dp, CPM 1dp, WPS 2dp, CPS 2dp.
format_speed_val :: proc(cpm: f64, unit: cfg.Speed_Unit) -> string {
	switch unit {
	case .WPM: return fmt.tprintf("%.1fwpm", cpm / 5.0)
	case .CPM: return fmt.tprintf("%.1fcpm", cpm)
	case .WPS: return fmt.tprintf("%.2fwps", cpm / 300.0)
	case .CPS: return fmt.tprintf("%.2fcps", cpm / 60.0)
	}
	return fmt.tprintf("%.1fwpm", cpm / 5.0)
}

format_int_commas :: proc(val: f64) -> string {
	n := i64(math.round(val))
	neg := n < 0
	if neg do n = -n
	raw := fmt.tprintf("%d", n)
	rlen := len(raw)
	if rlen <= 3 {
		return neg ? fmt.tprintf("-%s", raw) : raw
	}
	buf := make([]u8, rlen + (rlen - 1) / 3 + (neg ? 1 : 0), context.temp_allocator)
	oi := 0
	if neg {
		buf[oi] = '-'
		oi += 1
	}
	for i in 0 ..< rlen {
		if i > 0 && (rlen - i) % 3 == 0 {
			buf[oi] = ','
			oi += 1
		}
		buf[oi] = raw[i]
		oi += 1
	}
	return string(buf[:oi])
}

format_speed_delta :: proc(delta_cpm: f64, unit: cfg.Speed_Unit) -> string {
	val := format_speed_val(abs(delta_cpm), unit)
	if delta_cpm > 0.005 do return fmt.tprintf("+%s", val)
	if delta_cpm < -0.005 do return fmt.tprintf("-%s", val)
	return val
}

format_pct_delta :: proc(delta: f64) -> string {
	if delta > 0.00005 do return fmt.tprintf("+%.2f%%", delta * 100.0)
	if delta < -0.00005 do return fmt.tprintf("-%.2f%%", abs(delta) * 100.0)
	return "0.00%"
}

format_score_delta :: proc(delta: f64) -> string {
	if delta > 0.5 do return fmt.tprintf("+%s", format_int_commas(delta))
	if delta < -0.5 do return fmt.tprintf("-%s", format_int_commas(abs(delta)))
	return "0"
}

draw_practice_screen :: proc(app: ^App, p: Palette, rem: f32) {
	now_s := sati.get_frame_time()
	if app.is_focused && !app.tour_open {
		sati.set_focus({})
	}

	// Update 300ms hover popup state machine (Indicators.tsx)
	switch app.key_hover_state {
	case .Visible_In:
		if now_s - app.key_hover_timer_s >= 0.3 {
			app.key_hover_state = .Visible
		} else {
			sati.schedule_frame_in(f32(0.3 - (now_s - app.key_hover_timer_s)))
		}
	case .Visible_Out:
		if now_s - app.key_hover_timer_s >= 0.3 {
			app.key_hover_state = .Hidden
			app.key_hover_idx = -1
		} else {
			sati.schedule_frame_in(f32(0.3 - (now_s - app.key_hover_timer_s)))
		}
	case .Hidden, .Visible:
	}

	screen_cfg := sati.Box_Config{
		layout_direction = .TopToBottom,
		width            = sati.grow(60.0 * rem, 70.0 * rem),
		padding          = {top = 2.0 * rem, bottom = 2.0 * rem},
	}

	if sati.box(screen_cfg, sati.id("practice_screen")) {
		draw_practice_controls(app, p, rem)

		if app.view_mode != .Bare {
			draw_indicators(app, p, rem)
		}

		ta_top := 3.0 * rem
		if app.view_mode == .Bare do ta_top = 10.0 * rem
		ta_scale := zoom_state_scale(&app.zoom_text)
		if sati.box(sati.Box_Config{height = sati.fixed(ta_top)}) {}
		ta_anchor_prev, ta_anchor_ok := sati.previous_bounds(sati.id("ta_anchor"))
		ta_w: f32 = ta_anchor_ok && ta_anchor_prev.width > 1 ? ta_anchor_prev.width : 60.0 * rem
		ta_h: f32 = app.zoom_text.last_h > 1 ? app.zoom_text.last_h : 10.0 * rem
		ta_anchor := sati.Box_Config{
			layout_direction = .TopToBottom,
			width            = sati.grow(),
			height           = sati.fixed(ta_h),
		}
		if sati.box(ta_anchor, sati.id("ta_anchor")) {
			ta_prev, ta_prev_ok := sati.previous_bounds(sati.id("text_input_wrap"))
			if ta_prev_ok && ta_prev.height > 1 {
				app.zoom_text.last_h = ta_prev.height
			}
			// Open control FIRST and run zoomer_update BEFORE configure_box so floating.offset
			// uses the current frame's pointer position (0-frame lag, glued to cursor).
			if _, zinter, ta_opened := sati.open_control(sati.id("text_input_wrap"), {captures_wheel = true, pointer_only = true, captures_touch_drag = true}); ta_opened {
				show_z := zoomer_update(
					&app.zoom_text,
					zinter,
					app.zoom_kb.moving,
					ta_anchor_prev.x,
					ta_anchor_prev.y,
					ta_prev_ok ? ta_prev.width : ta_w,
					ta_prev_ok ? ta_prev.height : ta_h,
				)
				ta_glass := app.zoom_text.x != 0 || app.zoom_text.y != 0 || app.zoom_text.moving || app.theme_id >= .Garden
				ta_wrap := sati.Rich_Box_Config{
					layout_direction = .TopToBottom,
					width            = sati.fixed(ta_w),
					backdrop_blur    = (!app.settings.disable_blurs && ta_glass) ? 10.0 : 0.0,
					color            = (app.settings.disable_blurs && ta_glass) ? sati.Color(with_alpha(p.bg, 0.78)) : nil,
					floating         = sati.Floating_Config{
						anchor  = .Parent,
						offset  = {math.floor(app.zoom_text.x), math.floor(app.zoom_text.y)},
						z_index = 0,
					},
				}
				if sati.configure_rich_box(ta_wrap) {
					if !app.is_focused && !app.tour_open {
						if zinter.hovered && !app.zoom_text.moving do sati.set_cursor(.Pointer)
						if zinter.activated && !(.Alt in zinter.press_modifiers) {
							app.is_focused = true
							app_reset_lesson(app)
						}
					} else if app.is_focused && !app.tour_open && app.hide_mouse_cursor && zinter.hovered && !app.zoom_text.moving {
						sati.set_cursor(.None)
					}
					if show_z {
						sati.draw_line({0, 0}, {1, 0}, p.separator, 1, false, .Normalized)
						sati.draw_line({0, 1}, {1, 1}, p.separator, 1, false, .Normalized)
						sati.draw_line({0, 0}, {0, 1}, p.separator, 1, false, .Normalized)
						sati.draw_line({1, 0}, {1, 1}, p.separator, 1, false, .Normalized)
						draw_zoomer_icon(p, rem)
					}
					font_size := 2.0 * rem
					if app.view_mode == .Compact do font_size = 3.0 * rem
					if app.view_mode == .Bare do font_size = 4.0 * rem
					draw_text_area(app, p, rem, font_size * ta_scale, &app.editor, app.tour_open || app.is_focused, app.tour_open)
				}
				sati.close_box()
			}
		}

		if app.view_mode == .Normal {
			kb_scale := zoom_state_scale(&app.zoom_kb)
			if sati.box(sati.Box_Config{height = sati.fixed(3.0 * rem)}) {}
			kb_anchor_prev, kb_anchor_ok := sati.previous_bounds(sati.id("kb_anchor"))
			kb_anchor_w: f32 = kb_anchor_ok && kb_anchor_prev.width > 1 ? kb_anchor_prev.width : 60.0 * rem
			kb_h: f32 = app.zoom_kb.last_h > 1 ? app.zoom_kb.last_h : 18.0 * rem * kb_scale
			kb_anchor := sati.Box_Config{
				layout_direction = .TopToBottom,
				width            = sati.grow(),
				height           = sati.fixed(kb_h),
			}
			if sati.box(kb_anchor, sati.id("kb_anchor")) {
				kb_prev, kb_prev_ok := sati.previous_bounds(sati.id("keyboard_wrap"))
				if kb_prev_ok && kb_prev.height > 1 {
					app.zoom_kb.last_h = kb_prev.height
				}
				// Open control FIRST and run zoomer_update BEFORE configure_box so floating.offset
				// uses the current frame's pointer position (0-frame lag, glued to cursor).
				if _, kz, kb_opened := sati.open_control(sati.id("keyboard_wrap"), {captures_wheel = true, pointer_only = true, captures_touch_drag = true}); kb_opened {
					show_kz := zoomer_update(
						&app.zoom_kb,
						kz,
						app.zoom_text.moving,
						kb_anchor_prev.x,
						kb_anchor_prev.y,
						kb_prev_ok ? kb_prev.width : kb_anchor_w,
						kb_prev_ok ? kb_prev.height : kb_h,
					)
					kb_glass := app.zoom_kb.x != 0 || app.zoom_kb.y != 0 || app.zoom_kb.moving || app.theme_id >= .Garden
					kb_wrap := sati.Rich_Box_Config{
						layout_direction = .TopToBottom,
						width            = sati.fixed(kb_anchor_w),
						alignment        = {x = .Center, y = .Start},
						padding          = sati.insets(1.0 * rem),
						backdrop_blur    = (!app.settings.disable_blurs && kb_glass) ? 10.0 : 0.0,
						color            = (app.settings.disable_blurs && kb_glass) ? sati.Color(with_alpha(p.bg, 0.78)) : nil,
						floating         = sati.Floating_Config{
							anchor  = .Parent,
							offset  = {math.floor(app.zoom_kb.x), math.floor(app.zoom_kb.y)},
							z_index = 0,
						},
					}
					if sati.configure_rich_box(kb_wrap) {
						if show_kz {
							sati.draw_line({0, 0}, {1, 0}, p.separator, 1, false, .Normalized)
							sati.draw_line({0, 1}, {1, 1}, p.separator, 1, false, .Normalized)
							sati.draw_line({0, 0}, {0, 1}, p.separator, 1, false, .Normalized)
							sati.draw_line({1, 0}, {1, 1}, p.separator, 1, false, .Normalized)
							draw_zoomer_icon(p, rem)
						}
						pointer_prog: f32 = 0
						next_rune: rune = 0
						pos := ti.text_input_pos(&app.editor)
						if pos < len(app.editor.chars) {
							next_rune = app.editor.chars[pos]
						}
						if app.is_focused && !app.tour_open && app.settings.keyboard.pointers && next_rune != 0 {
							elapsed := now_s - app.pointer_idle_s
							if elapsed >= 1.0 {
								pointer_prog = f32(clamp((elapsed - 1.0) / 0.5, 0.0, 1.0))
								if pointer_prog < 1.0 {
									sati.request_frame()
								}
							} else {
								sati.schedule_frame_in(f32(1.0 - elapsed))
							}
						}

						draw_virtual_keyboard(
							app,
							&app.keyboard,
							p,
							16.0 * rem * kb_scale,
							app.settings.keyboard.colors,
							app.is_focused || app.tour_open,
							app.settings.keyboard.pointers && !app.tour_open,
							&app.depressed_keys,
							next_rune,
							pointer_prog,
							app.last_lesson_ov.valid ? &app.last_lesson_ov : nil,
							"practice_kb",
							false,
							nil,
							app.caps_lock_on,
						)
					}
					sati.close_box()
				}
			}
		}

		if (app.key_hover_state == .Visible || app.key_hover_state == .Visible_Out) &&
		   app.key_hover_idx >= 0 && app.key_hover_idx < sa.len(app.lesson_keys.keys) {
			draw_key_extended_popup(app, p, rem, app.key_hover_idx)
		}

		if app.tour_open {
			draw_practice_tour(app, p, rem)
		}
	}
}

draw_practice_controls :: proc(app: ^App, p: Palette, rem: f32) {
	ccfg := sati.Rich_Box_Config{
		layout_direction = .LeftToRight,
		alignment        = {x = .Start, y = .Center},
		child_gap        = 0.25 * rem,
		floating         = sati.Floating_Config{
			anchor           = .Parent,
			target_alignment = {x = .End, y = .Start},
			self_alignment   = {x = .End, y = .Start},
			offset           = {0, 2.0 * rem},
			z_index          = 20,
		},
	}
	if sati.rich_box(ccfg, sati.id("practice_controls")) {
		if clicked, _ := keybr_icon_button(p, rem, "ctrl_help", .Help_Circle, {}, "Show a guided tour with help slides."); clicked {
			app.view_mode = .Normal
			app.tour_open = true
			app.tour_slide = 0
			app.is_focused = false
			app_reset_lesson(app)
		}
		if clicked, _ := keybr_icon_button(p, rem, "ctrl_reset", .Undo, {}, "Reset the current lesson (Ctrl + Left Arrow)."); clicked {
			app_reset_lesson(app)
			app.is_focused = true
		}
		if clicked, _ := keybr_icon_button(p, rem, "ctrl_skip", .Redo, {}, "Skip the current lesson (Ctrl + Right Arrow)."); clicked {
			app_new_lesson(app)
			app.is_focused = true
		}
		if clicked, _ := keybr_icon_button(p, rem, "ctrl_view", .Aspect_Ratio, {}, "Switch the current interface layout."); clicked {
			switch app.view_mode {
			case .Normal:  app.view_mode = .Compact
			case .Compact: app.view_mode = .Bare
			case .Bare:    app.view_mode = .Normal
			}
			app.settings.practice_view = u8(app.view_mode)
			_ = store.settings_save(app.paths.settings_path, app.settings)
			app_reset_lesson(app)
			app.is_focused = true
		}
		if app.is_new_user {
			if keybr_button(app, p, rem, "ctrl_settings", "Settings", .Cog, 0) {
				app.draft_settings = app.settings
				app.active_page = .Settings
				app.is_focused = false
			}
		} else {
			if clicked, _ := keybr_icon_button(p, rem, "ctrl_settings", .Cog, {}, "Change lesson settings, configure language, keyboard layout, etc."); clicked {
				app.draft_settings = app.settings
				app.active_page = .Settings
				app.is_focused = false
			}
		}
	}
}

// Zoomer.tsx:108-110 + Zoomer.module.less:12-16 + Icon.module.less:6-8:
// bare mdiCursorMove icon (1.8rem, --Button__background-color) at bottom-right.
draw_zoomer_icon :: proc(p: Palette, rem: f32) {
	icfg := sati.Rich_Box_Config{
		floating = sati.Floating_Config{
			anchor           = .Parent,
			target_alignment = {x = .End, y = .End},
			self_alignment   = {x = .End, y = .End},
			z_index          = 25,
		},
	}
	if sati.rich_box(icfg) {
		draw_icon(.Cursor_Move, 1.8 * rem, p.button_bg, p.bg)
	}
}

draw_indicators :: proc(app: ^App, p: Palette, rem: f32) {
	icfg := sati.Box_Config{
		layout_direction = .TopToBottom,
		width            = sati.grow(),
		padding          = {top = 1.0 * rem},
	}

	if sati.box(icfg, sati.id("indicators")) {
		// Row 1: Metrics
		if sati.box(indicator_row_cfg(rem)) {
			draw_indicator_label(app, p, rem, "Metrics")
			gcfg := sati.Box_Config{
				layout_direction = .LeftToRight,
				child_gap        = 1.0 * rem,
				alignment        = {x = .Start, y = .Center},
			}
			if sati.box(gcfg) {
				sum := &app.practice_fold.all_time
				unit := app.settings.speed_unit
				draw_gauge(app, p, rem, "gauge_speed", "Speed", format_speed_val(sum.speed.last, unit), format_speed_delta(sum.speed.delta, unit), sum.speed.delta, "Typing speed in the last lesson.")
				draw_gauge(app, p, rem, "gauge_accuracy", "Accuracy", fmt.tprintf("%.2f%%", sum.accuracy.last * 100.0), format_pct_delta(sum.accuracy.delta), sum.accuracy.delta, "The percentage of characters typed without errors in the last lesson.")
				draw_gauge(app, p, rem, "gauge_score", "Score", format_int_commas(sum.score.last), format_score_delta(sum.score.delta), sum.score.delta, "Score of the last lesson in abstract points. Scores are greater when you type faster and with fewer errors.")
			}
		}

		// Row 2: All keys
		if sati.box(indicator_row_cfg(rem)) {
			draw_indicator_label(app, p, rem, "All keys")
			kcfg := sati.Box_Config{
				layout_direction = .LeftToRight,
				child_gap        = 1,
				alignment        = {x = .Start, y = .Center},
			}
			any_hovered := false
			if sati.box(kcfg, sati.id("all_keys_row")) {
				for i in 0 ..< sa.len(app.lesson_keys.keys) {
					lk := app.lesson_keys.keys.data[i]
					hovered, clicked, elem := draw_lesson_key_tile(app, p, rem, lk, fmt.tprintf("allkey_%d", i), 1.5 * rem, lk.is_included)
					app.key_tile_elems[i] = elem
					if clicked && lk.is_included {
						app.forced_key = app.forced_key == lk.letter.code_point ? 0 : lk.letter.code_point
						app_new_lesson(app)
					}
					if hovered {
						any_hovered = true
						if app.key_hover_idx != i {
							app.key_hover_idx = i
							app.key_hover_state = .Visible_In
							app.key_hover_timer_s = sati.get_frame_time()
						} else if app.key_hover_state == .Visible_Out {
							app.key_hover_state = .Visible
						}
					}
				}
			}
			if !any_hovered && !app.key_popup_hovered {
				if app.key_hover_state == .Visible_In {
					app.key_hover_state = .Hidden
					app.key_hover_idx = -1
				} else if app.key_hover_state == .Visible {
					app.key_hover_state = .Visible_Out
					app.key_hover_timer_s = sati.get_frame_time()
				}
			}
		}

		// Row 3: Current key
		if sati.box(indicator_row_cfg(rem)) {
			draw_indicator_label(app, p, rem, "Current key")
			ccfg := sati.Box_Config{
				layout_direction = .LeftToRight,
				child_gap        = 0.5 * rem,
				alignment        = {x = .Start, y = .Center},
			}
			if sati.box(ccfg, sati.id("current_key_row")) {
				focused_idx := -1
				for i in 0 ..< sa.len(app.lesson_keys.keys) {
					if app.lesson_keys.keys.data[i].is_focused {
						focused_idx = i
						break
					}
				}
				if focused_idx >= 0 {
					fk := app.lesson_keys.keys.data[focused_idx]
					_, _, _ = draw_lesson_key_tile(app, p, rem, fk, "curkey_tile", 1.5 * rem, false)
					draw_key_details_inline(app, p, rem, fk)
				} else {
					ui_text("All keys are unlocked.", app.font_ui, 1.0 * rem, p.text)
				}
			}
		}

		// Row 4: Accuracy (streaks)
		if sati.box(indicator_row_cfg(rem)) {
			draw_indicator_label(app, p, rem, "Accuracy")
			draw_streak_list(app, p, rem)
		}

		// Row 5: Daily goal
		if app.settings.lesson.daily_goal > 0 {
			if sati.box(indicator_row_cfg(rem)) {
				draw_indicator_label(app, p, rem, "Daily goal")
				draw_daily_goal(app, p, rem)
			}
		}
	}
}

indicator_row_cfg :: proc(rem: f32) -> sati.Box_Config {
	return sati.Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.grow(),
		padding          = {top = 0.4 * rem},
		alignment        = {x = .Start, y = .Center},
	}
}

draw_indicator_label :: proc(app: ^App, p: Palette, rem: f32, name: string) {
	ncfg := sati.Box_Config{
		width     = sati.fixed(10.0 * rem),
		padding   = {right = 1.0 * rem},
		alignment = {x = .End, y = .Center},
	}
	if sati.box(ncfg) {
		ui_text(fmt.tprintf("%s:", name), app.font_ui, 1.0 * rem, p.name_color)
	}
}

draw_gauge_tooltip :: proc(app: ^App, p: Palette, rem: f32, msg: string) {
	borders := []sati.Border{{width = sati.insets(1), color = p.separator}}
	shadows := []sati.Shadow{{offset = {0, 0.25 * rem}, blur = 0.75 * rem, color = p.shadow}}
	tcfg := sati.Rich_Box_Config{
		padding  = {left = 0.6 * rem, right = 0.6 * rem, top = 0.35 * rem, bottom = 0.35 * rem},
		color    = p.popup_bg,
		border   = borders,
		shadow   = shadows,
		floating = sati.Floating_Config{
			anchor           = .Parent,
			target_alignment = {x = .Start, y = .End},
			self_alignment   = {x = .Start, y = .Start},
			offset           = {0, 4},
			z_index          = 310,
		},
	}
	if sati.rich_box(tcfg) {
		ui_text(msg, app.font_ui, 0.85 * rem, p.popup_fg)
	}
}

draw_gauge :: proc(app: ^App, p: Palette, rem: f32, id_str, name, val, delta_str: string, delta: f64, tooltip: string) {
	gcfg := sati.Box_Config{
		layout_direction = .LeftToRight,
		child_gap        = 0.35 * rem,
		alignment        = {x = .Start, y = .Center},
	}
	if sati.box(gcfg, sati.id(id_str)) {
		g_inter := sati.interact(config = {pointer_only = true})
		ui_text(fmt.tprintf("%s:", name), app.font_ui, 1.0 * rem, p.name_color)
		ui_text(val, app.font_mono, 1.0 * rem, p.value_color)
		dcol := p.value_color
		if delta > 0.00005 do dcol = p.value_more
		if delta < -0.00005 do dcol = p.value_less
		d_hovered := false
		dwrap := sati.Box_Config{
			layout_direction = .LeftToRight,
			child_gap        = 0,
			alignment        = {x = .Start, y = .Center},
		}
		if sati.box(dwrap, sati.id(fmt.tprintf("%s_delta", id_str))) {
			d_inter := sati.interact(config = {pointer_only = true})
			d_hovered = d_inter.hovered
			ui_text("(", app.font_mono, 1.0 * rem, p.text)
			if delta > 0.00005 {
				draw_icon(.Arrow_Up, 0.85 * rem, dcol)
			} else if delta < -0.00005 {
				draw_icon(.Arrow_Down, 0.85 * rem, dcol)
			}
			ui_text(delta_str, app.font_mono, 1.0 * rem, dcol)
			ui_text(")", app.font_mono, 1.0 * rem, p.text)
			if d_hovered {
				draw_gauge_tooltip(app, p, rem, "The difference from the average value.")
			}
		}
		if g_inter.hovered && !d_hovered && len(tooltip) > 0 {
			draw_gauge_tooltip(app, p, rem, tooltip)
		}
	}
}

draw_lesson_key_tile :: proc(
	app: ^App,
	p: Palette,
	rem: f32,
	lk: les.Lesson_Key,
	id_str: string,
	size_px: f32,
	selectable: bool = false,
) -> (hovered: bool, clicked: bool, elem_id: sati.Element_ID) {
	bg := p.primary_d1
	if lk.is_included && lk.has_time {
		bg = confidence_color(p, lk.confidence)
	}
	outline := []sati.Border{{inset = -1, width = sati.insets(1), color = p.secondary_l2}}
	forced_outline := []sati.Border{{inset = -1, width = sati.insets(1), color = p.accent}}
	tcfg := sati.Box_Config{
		width     = sati.fixed(size_px),
		height    = sati.fixed(size_px),
		alignment = {x = .Center, y = .Center},
		color     = bg,
	}
	if lk.is_included && lk.is_forced {
		tcfg.border = forced_outline
	} else if lk.is_included && lk.is_focused {
		tcfg.border = outline
	}
	id := sati.id(id_str)
	if sati.box(tcfg, id) {
		elem_id = sati.get_element_id()
		inter := sati.interact(config = {pointer_only = true})
		hovered = inter.hovered
		clicked = inter.activated
		if selectable && hovered {
			sati.set_cursor(.Pointer)
		}
		if !lk.is_included {
			sati.draw_line({0, size_px}, {size_px, 0}, p.secondary_d1, 1.0)
		}
		if lk.is_included && lk.is_forced {
			sati.draw_line({size_px * 0.2, size_px - 3}, {size_px * 0.8, size_px - 3}, p.secondary_d1, 1.0)
		}
		up_cp := unicode.to_upper(lk.letter.code_point)
		buf, n := utf8.encode_rune(up_cp)
		font_sz := size_px > 2.0 * rem ? size_px * 0.66 : 1.0 * rem
		ui_text(string(buf[:n]), app.font_mono, font_sz, p.secondary_d1)
	}
	return
}

draw_key_details_inline :: proc(app: ^App, p: Palette, rem: f32, lk: les.Lesson_Key) {
	if !lk.has_time {
		ui_text("Not calibrated, need more samples.", app.font_ui, 1.0 * rem, p.text)
		return
	}
	unit := app.settings.speed_unit
	last_cpm := res.time_to_speed(lk.time_to_type)
	best_cpm := res.time_to_speed(lk.best_time_to_type)

	dcfg := sati.Box_Config{
		layout_direction = .LeftToRight,
		child_gap        = 0.6 * rem,
		alignment        = {x = .Start, y = .Center},
	}
	if sati.box(dcfg) {
		ui_text("Last speed:", app.font_ui, 1.0 * rem, p.name_color)
		ui_text(fmt.tprintf("%s (%.0f%%)", format_speed_val(last_cpm, unit), lk.confidence * 100.0), app.font_mono, 1.0 * rem, p.value_color)

		ui_text("Top speed:", app.font_ui, 1.0 * rem, p.name_color)
		ui_text(fmt.tprintf("%s (%.0f%%)", format_speed_val(best_cpm, unit), lk.best_confidence * 100.0), app.font_mono, 1.0 * rem, p.value_color)

		ui_text("Learning rate:", app.font_ui, 1.0 * rem, p.name_color)
		if entry, ok := res.key_stats_map_get(&app.practice_fold.key_stats, lk.letter.code_point); ok {
			samples_buf: [res.RECENT_SAMPLES_MAX]res.Key_Sample
			recent := res.key_stats_recent_samples(entry, &samples_buf)
			lr := les.compute_learning_rate(recent, app.settings.lesson.target_speed)
			if lr.valid {
				lr_col := p.value_color
				if lr.rate_cpm > 0 do lr_col = p.value_more
				if lr.rate_cpm < 0 do lr_col = p.value_less
				sign := lr.rate_cpm > 0 ? "+" : (lr.rate_cpm < 0 ? "-" : "")
				lr_str := fmt.tprintf("%s%s/lesson", sign, format_speed_val(abs(lr.rate_cpm), unit))
				ui_text(lr_str, app.font_mono, 1.0 * rem, lr_col)
				lr_wpm := lr.rate_cpm / 5.0
				if lr_wpm > 0 {
					draw_icon(.Emoticon_Happy, 1.0 * rem, p.value_more)
					if lr_wpm >= 5 do draw_icon(.Emoticon_Happy, 1.0 * rem, p.value_more)
					if lr_wpm >= 10 do draw_icon(.Emoticon_Happy, 1.0 * rem, p.value_more)
				} else if lr_wpm < 0 {
					draw_icon(.Emoticon_Sad, 1.0 * rem, p.value_less)
					if lr_wpm <= -5 do draw_icon(.Emoticon_Sad, 1.0 * rem, p.value_less)
					if lr_wpm <= -10 do draw_icon(.Emoticon_Sad, 1.0 * rem, p.value_less)
				}
			} else {
				ui_text("Uncertain", app.font_mono, 1.0 * rem, p.value_color)
			}
		} else {
			ui_text("Uncertain", app.font_mono, 1.0 * rem, p.value_color)
		}
	}
}

draw_streak_list :: proc(app: ^App, p: Palette, rem: f32) {
	scfg := sati.Box_Config{
		layout_direction = .LeftToRight,
		child_gap        = 0.5 * rem,
		alignment        = {x = .Start, y = .Center},
	}
	if sati.box(scfg) {
		any := false
		st := app.practice_fold.streaks
		levels := [3]struct{ count: int, pct: string }{
			{int(st.cur[0]), "100%"},
			{int(st.cur[1]), "97%"},
			{int(st.cur[2]), "95%"},
		}
		for lv in levels {
			if lv.count > 0 {
				any = true
				prefix := lv.count == 1 ? "One lesson with " : fmt.tprintf("%d lessons with ", lv.count)
				ui_text(prefix, app.font_ui, 1.0 * rem, p.text)
				ui_text(lv.pct, app.font_mono, 1.0 * rem, p.value_color)
				ui_text(" accuracy.", app.font_ui, 1.0 * rem, p.text)
			}
		}
		if !any {
			ui_text("No accuracy streaks.", app.font_ui, 1.0 * rem, p.text)
		}
	}
}

draw_daily_goal :: proc(app: ^App, p: Palette, rem: f32) {
	goal_min := app.settings.lesson.daily_goal
	today_ms := f64(app.practice_fold.today.total_time)
	ratio := today_ms / (f64(goal_min) * 60_000.0)
	if ratio < 0 do ratio = 0

	dcfg := sati.Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.grow(0, 40.0 * rem),
		child_gap        = 1.0 * rem,
		alignment        = {x = .Start, y = .Center},
	}
	if sati.box(dcfg) {
		unit_word := goal_min == 1 ? "minute" : "minutes"
		ui_text(fmt.tprintf("%.0f%%/%d %s", ratio * 100.0, goal_min, unit_word), app.font_mono, 1.0 * rem, p.value_color)

		bar_w := f32(ratio > 1.0 ? 1.0 : ratio)
		frame_w := f32(ratio > 1.0 ? 1.0 / ratio : 1.0)
		gcfg := sati.Box_Config{
			width  = sati.grow(),
			height = sati.fixed(8),
		}
		if sati.box(gcfg) {
			if bar_w > 0 {
				sati.draw_rect({0, 0, bar_w, 1}, p.daily_goal_bar, {}, .Normalized)
			}
			sati.draw_line({0, 0}, {frame_w, 0}, p.daily_goal_frame, 1, false, .Normalized)
			sati.draw_line({0, 1}, {frame_w, 1}, p.daily_goal_frame, 1, false, .Normalized)
			sati.draw_line({0, 0}, {0, 1}, p.daily_goal_frame, 1, false, .Normalized)
			sati.draw_line({frame_w, 0}, {frame_w, 1}, p.daily_goal_frame, 1, false, .Normalized)
		}
	}
}

Key_Chart_Data :: struct {
	samples:    [res.RECENT_SAMPLES_MAX]f64,
	count:      int,
	target_cpm: f64,
	p:          Palette,
}

paint_key_details_chart :: proc(canvas: ^sati.Paint_Canvas, bounds: sati.Bounds, raw_data: rawptr) {
	d := (^Key_Chart_Data)(raw_data)^
	pad := f32(12)
	iw := bounds.width - pad * 2
	ih := bounds.height - pad * 2
	max_cpm := max(d.target_cpm * 1.25, 200.0)
	for i in 0 ..< d.count {
		if d.samples[i] > max_cpm do max_cpm = d.samples[i]
	}
	// Target speed threshold line
	ty := pad + ih * (1.0 - f32(d.target_cpm / max_cpm))
	sati.paint_canvas_line(canvas, {pad, ty}, {pad + iw, ty}, d.p.chart_threshold, 1.5)

	if d.count < 2 do return
	prev: [2]f32
	for i in 0 ..< d.count {
		x := pad + (f32(i) / f32(d.count - 1)) * iw
		y := pad + ih * (1.0 - f32(d.samples[i] / max_cpm))
		cur := [2]f32{x, y}
		if i > 0 {
			sati.paint_canvas_line(canvas, prev, cur, d.p.chart_speed, 2.0)
		}
		sati.paint_canvas_circle(canvas, cur, 2.5, d.p.chart_speed)
		prev = cur
	}
}

draw_key_extended_popup :: proc(app: ^App, p: Palette, rem: f32, idx: int) {
	anchor_elem := app.key_tile_elems[idx]
	if anchor_elem.id == 0 do return
	lk := app.lesson_keys.keys.data[idx]

	borders := []sati.Border{{width = sati.insets(1), color = p.separator}}
	shadows := []sati.Shadow{{offset = {0, 0.5 * rem}, blur = 3.0 * rem, color = p.shadow}}
	pcfg := sati.Rich_Box_Config{
		layout_direction = .TopToBottom,
		width            = sati.fixed(42.0 * rem),
		padding          = sati.insets(rem + 1),
		child_gap        = 0.75 * rem,
		color            = p.popup_bg,
		border           = borders,
		shadow           = shadows,
		floating         = sati.Floating_Config{
			anchor           = .Element,
			target           = anchor_elem,
			target_alignment = {x = .Center, y = .End},
			self_alignment   = {x = .Center, y = .Start},
			offset           = {0, 12},
			z_index          = 300,
		},
	}
	if sati.rich_box(pcfg, sati.id("key_ext_popup")) {
		inter := sati.interact(config = {pointer_only = true})
		app.key_popup_hovered = inter.hovered
		hcfg := sati.Box_Config{
			layout_direction = .LeftToRight,
			child_gap        = 0.75 * rem,
			alignment        = {x = .Start, y = .Center},
		}
		if sati.box(hcfg) {
			_, _, _ = draw_lesson_key_tile(app, p, rem, lk, "popup_large_key", 3.0 * rem)
			draw_key_details_inline(app, p, rem, lk)
		}

		// LearningRateDescription.tsx verbatim status line
		cd := Key_Chart_Data{target_cpm = app.settings.lesson.target_speed, p = p}
		lr: les.Learning_Rate
		if entry, ok := res.key_stats_map_get(&app.practice_fold.key_stats, lk.letter.code_point); ok {
			sbuf: [res.RECENT_SAMPLES_MAX]res.Key_Sample
			rec := res.key_stats_recent_samples(entry, &sbuf)
			lr = les.compute_learning_rate(rec, app.settings.lesson.target_speed)
			cd.count = len(rec)
			for s, si in rec {
				cd.samples[si] = res.time_to_speed(s.filtered_time_to_type)
			}
		}
		lr_msg := "Need more data to compute the remaining lessons to unlock this letter."
		if lk.best_confidence >= 1.0 {
			lr_msg = "This letter is already unlocked."
		} else if lr.valid && lr.has_remaining && lr.remaining_lessons > 0 && lr.certainty > 0 {
			lr_msg = fmt.tprintf("Approximately %d lessons remaining to unlock the next letter (%.0f%% certainty).", lr.remaining_lessons, lr.certainty * 100.0)
		}
		lrcfg := sati.Box_Config{width = sati.grow(), alignment = {x = .Center, y = .Center}}
		if sati.box(lrcfg) {
			ui_text_wrap(lr_msg, app.font_ui, 0.9 * rem, p.name_color, 1.3 * rem)
		}

		// KeyDetailsChart (last 30 samples + target speed threshold + label)
		chart_borders := []sati.Border{{width = sati.insets(1), color = p.chart_frame}}
		ccfg := sati.Box_Config{
			width  = sati.grow(),
			height = sati.fixed(12.0 * rem),
			border = chart_borders,
		}
		if sati.box(ccfg) {
			sati.draw_custom(paint_key_details_chart, cd)
			tlabel := sati.Rich_Box_Config{
				floating = sati.Floating_Config{
					anchor           = .Parent,
					target_alignment = {x = .End, y = .Start},
					self_alignment   = {x = .End, y = .Start},
					offset           = {-6, 4},
					z_index          = 2,
				},
			}
			if sati.rich_box(tlabel) {
				ui_text(fmt.tprintf("Target: %s", format_speed_val(app.settings.lesson.target_speed, app.settings.speed_unit)), app.font_mono, 0.75 * rem, p.chart_threshold)
			}
		}
	}
}

draw_text_area :: proc(
	app: ^App,
	p: Palette,
	rem: f32,
	font_size: f32,
	editor: ^ti.Text_Input,
	focused: bool,
	demo: bool,
) {
	line_h := font_size * 1.2
	char_w := font_size * 0.5

	root_cfg := sati.Box_Config{
		layout_direction = .TopToBottom,
		width            = sati.grow(),
		padding          = sati.insets(rem),
	}

	if sati.box(root_cfg, sati.id("text_area")) {
		max_cols := max(20, int((60.0 * rem) / max(1.0, char_w)))
		lines_cfg := sati.Rich_Box_Config{
			layout_direction = .TopToBottom,
			width            = sati.grow(),
		}
		if !focused {
			if app.settings.disable_blurs {
				lines_cfg.opacity = 0.35
			} else {
				lines_cfg.blur = 3.0
			}
		}

		if sati.rich_box(lines_cfg, sati.id("text_lines")) {
			// Build rendered stream matching textinput.ts #update():
			// typed chars [0..<pos] + inline garbage chars ONLY when !stop_on_error + remaining chars [pos..<len].
			Render_Char :: struct {
				cp:      rune,
				hit:     bool,
				miss:    bool,
				garbage: bool,
				is_cur:  bool,
			}
			pos := ti.text_input_pos(editor)
			g_len := !editor.settings.stop_on_error ? sa.len(editor.garbage) : 0
			total_n := len(editor.chars) + g_len
			rchars := make([]Render_Char, total_n, context.temp_allocator)
			ri := 0
			for ci in 0 ..< pos {
				rchars[ri] = {
					cp   = editor.chars[ci],
					hit  = !editor.steps[ci].typo,
					miss = editor.steps[ci].typo,
				}
				ri += 1
			}
			for gi in 0 ..< g_len {
				rchars[ri] = {
					cp      = editor.garbage.data[gi].code_point,
					garbage = true,
				}
				ri += 1
			}
			for ci in pos ..< len(editor.chars) {
				rchars[ri] = {
					cp     = editor.chars[ci],
					miss   = (ci == pos && editor.typo),
					is_cur = (ci == pos && focused && !demo),
				}
				ri += 1
			}

			cursor_found := false
			cursor_target_x: f32 = 0
			cursor_target_y: f32 = 0
			cursor_disp_rune: rune = ' '

			i := 0
			line_idx := 0
			for i < total_n {
				end := min(total_n, i + max_cols)
				if end < total_n {
					bk := end
					for bk > i && rchars[bk - 1].cp != ' ' {
						bk -= 1
					}
					if bk > i do end = bk
				}

				lcfg := sati.Box_Config{
					layout_direction = .LeftToRight,
					height           = sati.fixed(line_h),
					alignment        = {x = .Start, y = .Center},
				}
				if sati.box(lcfg) {
					for ci := i; ci < end; ci += 1 {
						rc := rchars[ci]
						cp := rc.cp
						is_ws := cp <= ' '

						disp_rune := cp
						if cp == ' ' {
							switch app.settings.text_display.whitespace {
							case .Bar:    disp_rune = '\uE001'
							case .Bullet: disp_rune = '\uE000'
							case .Space:  disp_rune = '\u00A0'
							}
						} else if cp == '\t' {
							disp_rune = '\uE002'
						} else if cp == '\n' {
							disp_rune = '\uE003'
						}

						if rc.is_cur {
							cursor_found = true
							cursor_target_x = f32(ci - i) * char_w
							cursor_target_y = f32(line_idx) * line_h
							cursor_disp_rune = disp_rune
						}

						fg := is_ws ? p.textinput_special : p.textinput
						bg := sati.RGBA{}
						if rc.garbage {
							fg = p.textinput
							bg = p.textinput_miss
						} else if rc.miss {
							fg = p.textinput_miss
						} else if rc.hit {
							fg = p.textinput_hit
						}

						ccfg := sati.Box_Config{
							width     = sati.fixed(char_w),
							height    = sati.fixed(line_h),
							alignment = {x = .Center, y = .Center},
						}
						if bg.a > 0 {
							ccfg.color = bg
						}
						if sati.box(ccfg) {
							buf, nb := utf8.encode_rune(disp_rune)
							ui_text(string(buf[:nb]), app.font_mono, font_size, fg, line_h)
						}
					}
				}
				i = end
				line_idx += 1
			}

			// Cursor overlay matching Cursor.tsx (wpmToDuration(120) = 100ms linear animation for Smooth).
			if cursor_found {
				now_s := sati.get_frame_time()
				if !app.caret_valid || app.settings.text_display.caret_movement != .Smooth {
					app.caret_valid = true
					app.caret_animating = false
					app.caret_from_x = cursor_target_x
					app.caret_from_y = cursor_target_y
					app.caret_to_x = cursor_target_x
					app.caret_to_y = cursor_target_y
				} else if cursor_target_x != app.caret_to_x || cursor_target_y != app.caret_to_y {
					if app.caret_animating {
						app.caret_animating = false
						app.caret_from_x = cursor_target_x
						app.caret_from_y = cursor_target_y
					} else {
						app.caret_from_x = app.caret_to_x
						app.caret_from_y = app.caret_to_y
						app.caret_anim_start = now_s
						app.caret_animating = true
					}
					app.caret_to_x = cursor_target_x
					app.caret_to_y = cursor_target_y
				}

				cx := app.caret_to_x
				cy := app.caret_to_y
				if app.caret_animating {
					elapsed := now_s - app.caret_anim_start
					if elapsed >= 0.1 {
						app.caret_animating = false
					} else {
						t := f32(clamp(elapsed / 0.1, 0.0, 1.0))
						cx = app.caret_from_x + (app.caret_to_x - app.caret_from_x) * t
						cy = app.caret_from_y + (app.caret_to_y - app.caret_from_y) * t
						sati.request_frame()
					}
				}

				switch app.settings.text_display.caret_shape {
				case .Block:
					cur_cfg := sati.Rich_Box_Config{
						width     = sati.fixed(char_w),
						height    = sati.fixed(line_h),
						alignment = {x = .Center, y = .Center},
						color     = p.cursor_bg,
						floating  = sati.Floating_Config{
							anchor  = .Parent,
							offset  = {cx, cy},
							z_index = 5,
						},
					}
					if sati.rich_box(cur_cfg) {
						buf, nb := utf8.encode_rune(cursor_disp_rune)
						ui_text(string(buf[:nb]), app.font_mono, font_size, p.cursor_fg, line_h)
					}
				case .Box:
					box_border := []sati.Border{{width = sati.insets(1), color = p.cursor_bg}}
					cur_cfg := sati.Rich_Box_Config{
						width    = sati.fixed(char_w + 4),
						height   = sati.fixed(line_h + 4),
						border   = box_border,
						floating = sati.Floating_Config{
							anchor  = .Parent,
							offset  = {cx - 2, cy - 2},
							z_index = 5,
						},
					}
					if sati.rich_box(cur_cfg) {}
				case .Line:
					cur_cfg := sati.Rich_Box_Config{
						width    = sati.fixed(2),
						height   = sati.fixed(line_h),
						color    = p.cursor_bg,
						floating = sati.Floating_Config{
							anchor  = .Parent,
							offset  = {cx - 2, cy},
							z_index = 5,
						},
					}
					if sati.rich_box(cur_cfg) {}
				case .Underline:
					cur_cfg := sati.Rich_Box_Config{
						width    = sati.fixed(char_w),
						height   = sati.fixed(2),
						color    = p.cursor_bg,
						floating = sati.Floating_Config{
							anchor  = .Parent,
							offset  = {cx, cy + line_h - 2},
							z_index = 5,
						},
					}
					if sati.rich_box(cur_cfg) {}
				}
			} else {
				app.caret_valid = false
				app.caret_animating = false
			}
		}

		if !focused && !demo {
			draw_textarea_banner(app, p, rem, "Click or press Enter to activate...")
		} else if focused && !demo && app.caps_lock_on {
			draw_textarea_banner(app, p, rem, "Caps Lock is on")
		}
	}
}

draw_textarea_banner :: proc(app: ^App, p: Palette, rem: f32, msg: string) {
	borders := []sati.Border{{width = sati.insets(1), color = p.separator}}
	shadows := []sati.Shadow{{offset = {0, 0}, blur = 1.0 * rem, color = p.shadow}}
	bcfg := sati.Rich_Box_Config{
		padding  = {left = 2.0 * rem + 1, right = 2.0 * rem + 1, top = 0.5 * rem + 1, bottom = 0.5 * rem + 1},
		color    = p.popup_bg,
		border   = borders,
		shadow   = shadows,
		floating = sati.Floating_Config{
			anchor           = .Parent,
			target_alignment = {x = .Center, y = .Center},
			self_alignment   = {x = .Center, y = .Center},
			z_index          = 15,
		},
	}
	if sati.rich_box(bcfg) {
		ui_text(msg, app.font_ui, 1.0 * rem, p.popup_fg)
	}
}

Tour_Slide :: struct {
	title:       string,
	body:        string,
	anchor_id:   string,
	place_above: bool, // true = block-start (above anchor), false = block-end (below anchor)
}

TOUR_SLIDES := [12]Tour_Slide{
	{"Learn to Type Faster", "This web application will help you to learn touch typing which means typing through muscle memory without using your eyesight to find the keys. It can improve your typing speed and accuracy dramatically. The opposite is hunt and peck typing, a method of typing in which you look at the keyboard instead of the screen, and use only the index fingers.\n\nThis is a short tutorial that will explain how this application works. You can use the left and right arrow keys to navigate through these slides.", "", false},
	{"Teaching Principles", "No boring repetitive exercises. Unlike most other typing tutors, this application does not force you to repeat the same lessons like 'jjf jjk jjf jjk' over and over again.\n\nThis application uses a sophisticated computer algorithm to generate typing lessons that match your skill level. These lessons consist of random words generated using a subset of the full alphabet of letters.", "", false},
	{"Adaptive Letter Subset", "Initially it starts generating words from a small subset of the most frequent letters in the alphabet. When you are typing these words, the application measures the time-to-type metric for every letter in that subset.\n\nOnce you familiarize yourself with the entire current subset of letters, the algorithm expands it by adding more and more letters to the subset.", "", false},
	{"Focus Letter", "When the algorithm includes a new letter to the current subset, the frequency of this letter is artificially increased so that it will be included in every generated word of a lesson.\n\nThe algorithm can also artificially rearrange letter frequencies, placing an emphasis on the letters with the worst time-to-type metric. This means you will always be typing the letters that you are least familiar with.", "", false},
	{"The Text Board", "This is the text board. It displays the text to type out. The text changes for each new lesson. The text is generated automatically from the current subset of letters using the phonetic rules of your language so they sound natural and should be easy to pronounce.", "text_input_wrap", false},
	{"The Virtual Keyboard", "This is the virtual keyboard. It helps you memorize key positions. Use it to find the keys and try not to look at your physical keyboard. There are small bumps on the F and J keys of your keyboard. Use these to correctly position your index fingers without having to look at the keys.", "keyboard_wrap", true},
	{"Typing Speed", "This is the typing speed indicator and the difference from the average value. Your goal is to increase this metric, meaning higher values are better. Typing speed is measured in Words per Minute (WPM) or Characters per Minute (CPM), where 1 word = 5 characters.", "gauge_speed", false},
	{"Typing Accuracy", "This is the accuracy indicator and the difference from the average value. Your goal is to increase this metric, meaning higher values are better. Accuracy is computed as the percentage of characters typed without errors.", "gauge_accuracy", false},
	{"Typing Score", "This is the typing score indicator in abstract points and the difference from the average value. The score is calculated from your typing speed, error count, and the current size of the letter set.", "gauge_score", false},
	{"All Keys Indicator", "This indicator shows the current subset of letters used to generate the lessons, and your confidence level for every letter in the subset (gray = uncalibrated, red = slow, green = fast, outlined = focus key, crossed = excluded).", "all_keys_row", false},
	{"Key Progress Charts", "Hover over any letter tile in All keys to inspect its speed history chart and predicted remaining number of lessons needed to fully unlock a letter.", "all_keys_row", false},
	{"Current Key Details", "This indicator shows details about the letter with increased frequency, which is currently included in every generated word: Best typing speed, Confidence level (0 to 1), and Learning rate.", "current_key_row", false},
}

draw_practice_tour :: proc(app: ^App, p: Palette, rem: f32) {
	slide := TOUR_SLIDES[clamp(app.tour_slide, 0, len(TOUR_SLIDES) - 1)]
	vp := sati.get_viewport_size()
	dim := srgb_hex(0x000000, 0.35)

	has_spot := false
	spot: sati.Bounds
	if len(slide.anchor_id) > 0 {
		if b, ok := sati.previous_bounds(sati.id(slide.anchor_id)); ok && b.width > 0 && b.height > 0 {
			pad := f32(8)
			spot = {max(0, b.x - pad), max(0, b.y - pad), b.width + pad * 2, b.height + pad * 2}
			has_spot = true
		}
	}

	// 4-rect spotlight cutout when anchored, full backdrop when centered
	if has_spot {
		// Top dim bar
		if spot.y > 0 {
			if sati.rich_box(sati.Rich_Box_Config{
				width = sati.fixed(vp.x), height = sati.fixed(spot.y), color = dim,
				floating = {anchor = .Viewport, offset = {0, 0}, z_index = 400},
			}) {}
		}
		// Bottom dim bar
		by := spot.y + spot.height
		if by < vp.y {
			if sati.rich_box(sati.Rich_Box_Config{
				width = sati.fixed(vp.x), height = sati.fixed(vp.y - by), color = dim,
				floating = {anchor = .Viewport, offset = {0, by}, z_index = 400},
			}) {}
		}
		// Left dim bar
		if spot.x > 0 {
			if sati.rich_box(sati.Rich_Box_Config{
				width = sati.fixed(spot.x), height = sati.fixed(spot.height), color = dim,
				floating = {anchor = .Viewport, offset = {0, spot.y}, z_index = 400},
			}) {}
		}
		// Right dim bar
		rx := spot.x + spot.width
		if rx < vp.x {
			if sati.rich_box(sati.Rich_Box_Config{
				width = sati.fixed(vp.x - rx), height = sati.fixed(spot.height), color = dim,
				floating = {anchor = .Viewport, offset = {rx, spot.y}, z_index = 400},
			}) {}
		}
		// Subtle highlight ring around spotlight cutout
		spot_border := []sati.Border{{width = sati.insets(2), color = p.accent}}
		if sati.rich_box(sati.Rich_Box_Config{
			width = sati.fixed(spot.width), height = sati.fixed(spot.height), border = spot_border,
			floating = {anchor = .Viewport, offset = {spot.x, spot.y}, z_index = 401},
		}) {}
	} else {
		if sati.rich_box(sati.Rich_Box_Config{
			width = sati.fixed(vp.x), height = sati.fixed(vp.y), color = dim,
			floating = {anchor = .Viewport, offset = {0, 0}, z_index = 400},
		}) {}
	}

	card_w := has_spot ? 34.0 * rem : 38.0 * rem
	card_x := (vp.x - card_w) * 0.5
	card_y := vp.y * 0.3
	if has_spot {
		card_x = clamp(spot.x + (spot.width - card_w) * 0.5, rem, max(rem, vp.x - card_w - rem))
		if slide.place_above {
			card_y = max(rem, spot.y - 16.0 * rem)
		} else {
			card_y = min(vp.y - 16.0 * rem, spot.y + spot.height + 1.0 * rem)
		}
	}

	shadows := []sati.Shadow{{offset = {0, 0.5 * rem}, blur = 3.0 * rem, color = p.shadow}}
	card := sati.Rich_Box_Config{
		layout_direction = .TopToBottom,
		width            = sati.fixed(card_w),
		padding          = {left = 2.0 * rem, right = 2.0 * rem, top = 2.0 * rem, bottom = 1.5 * rem},
		child_gap        = 1.0 * rem,
		color            = p.popup_bg,
		shadow           = shadows,
		floating         = sati.Floating_Config{
			anchor  = .Viewport,
			offset  = {card_x, card_y},
			z_index = 410,
		},
	}
	if sati.rich_box(card, sati.id("tour_card")) {
		hdr := sati.Box_Config{
			layout_direction = .LeftToRight,
			width            = sati.grow(),
			alignment        = {x = .Start, y = .Center},
		}
		if sati.box(hdr) {
			tbox := sati.Box_Config{width = sati.grow()}
			if sati.box(tbox) {
				ui_text(slide.title, app.font_ui_bold, 1.4 * rem, p.popup_fg)
			}
			if clicked, _ := keybr_icon_button(p, rem, "tour_close_x", .Close); clicked {
				app.tour_open = false
				app_reset_lesson(app)
				app.is_focused = true
			}
		}

		ui_text_wrap(slide.body, app.font_ui, 1.0 * rem, p.popup_fg, 1.5 * rem)

		ftr := sati.Box_Config{
			layout_direction = .LeftToRight,
			width            = sati.grow(),
			alignment        = {x = .Start, y = .Center},
			child_gap        = 0.75 * rem,
		}
		if sati.box(ftr) {
			mcfg := sati.Box_Config{
				layout_direction = .LeftToRight,
				width            = sati.grow(),
				child_gap        = 0.35 * rem,
				alignment        = {x = .Start, y = .Center},
			}
			if sati.box(mcfg) {
				for i in 0 ..< len(TOUR_SLIDES) {
					d := sati.Box_Config{
						width         = sati.fixed(0.5 * rem),
						height        = sati.fixed(0.5 * rem),
						corner_radius = sati.corners(0.25 * rem),
						color         = i == app.tour_slide ? p.accent : p.separator,
					}
					if sati.box(d) {}
				}
			}
			if app.tour_slide > 0 {
				if keybr_button(app, p, rem, "tour_prev", "Previous", nil, 6.0) {
					app.tour_slide -= 1
				}
			}
			if app.tour_slide < len(TOUR_SLIDES) - 1 {
				if keybr_button(app, p, rem, "tour_next", "Next", nil, 6.0) {
					app.tour_slide += 1
				}
			} else {
				if keybr_button(app, p, rem, "tour_done", "Close", nil, 6.0) {
					app.tour_open = false
					app_reset_lesson(app)
					app.is_focused = true
				}
			}
		}
	}
}

draw_toaster :: proc(app: ^App, p: Palette, rem: f32) {
	if app.toast_count == 0 do return
	now_s := sati.get_frame_time()

	w := 0
	for i in 0 ..< app.toast_count {
		t := app.toasts[i]
		dur: f64 = t.kind == .Error ? 5.0 : 3.0
		if !t.paused && now_s - t.created_s >= dur {
			continue
		}
		if !t.paused {
			sati.schedule_frame_in(f32(max(0.05, dur - (now_s - t.created_s))))
		}
		app.toasts[w] = t
		w += 1
	}
	app.toast_count = w
	if app.toast_count == 0 do return

	tcfg := sati.Rich_Box_Config{
		layout_direction = .TopToBottom,
		alignment        = {x = .Center, y = .End},
		child_gap        = 1.0 * rem,
		padding          = {bottom = 3.0 * rem},
		floating         = sati.Floating_Config{
			anchor           = .Viewport,
			target_alignment = {x = .Center, y = .End},
			self_alignment   = {x = .Center, y = .End},
			z_index          = 350,
		},
	}
	if sati.rich_box(tcfg, sati.id("toaster")) {
		for i := app.toast_count - 1; i >= 0; i -= 1 {
			t := &app.toasts[i]
			acfg := sati.Box_Config{
				layout_direction = .TopToBottom,
				alignment        = {x = .Center, y = .Center},
				child_gap        = 1.0 * rem,
			}
			aid := sati.id(fmt.tprintf("toast_%d", i))
			if sati.box(acfg, aid) {
				inter := sati.interact(config = {pointer_only = true})
				t.paused = inter.hovered
				if inter.hovered do sati.set_cursor(.Pointer)
				if inter.activated {
					t.created_s = -100
				}
				switch t.kind {
				case .New_Letter:
					lk := les.Lesson_Key{
						letter      = {code_point = t.letter},
						is_included = true,
						has_time    = false,
					}
					_, _, _ = draw_lesson_key_tile(app, p, rem, lk, fmt.tprintf("toast_key_%d", i), 5.0 * rem)
				case .Top_Speed, .Top_Score:
					draw_icon(.Trophy, 5.0 * rem, p.accent)
				case .Daily_Goal:
					draw_icon(.Check_Circle, 5.0 * rem, p.value_more)
				case .Info:
					draw_icon(.Check_Circle, 2.5 * rem, p.value_more)
				case .Error:
					draw_icon(.Delete_Forever, 2.5 * rem, p.value_less)
				}
				shadows := []sati.Shadow{{offset = {0, 0.5 * rem}, blur = 3.0 * rem, color = p.shadow}}
				mcfg := sati.Rich_Box_Config{
					padding = sati.insets(rem),
					color   = p.popup_bg,
					shadow  = shadows,
				}
				if sati.rich_box(mcfg) {
					msg := ""
					switch t.kind {
					case .New_Letter: msg = "New letter unlocked!"
					case .Top_Speed:  msg = "Top speed!"
					case .Top_Score:  msg = "Top score!"
					case .Daily_Goal: msg = "Daily goal reached!"
					case .Info, .Error:
						msg = string(t.msg[:t.msg_len])
					}
					ui_text(msg, app.font_ui, 1.0 * rem, t.kind == .Error ? p.value_less : p.popup_fg)
				}
			}
		}
	}
}
