package main

// 1:1 keybr.com Native Desktop App (Sati + 18 decoupled Odin packages).
// Shell matches Template.bodyAlt (12rem left spacer | 1fr centered main | 12rem right NavMenu),
// ThemeSwitcher (color & font popovers + fullscreen), responsive rem, and Controller input lifecycle.

import sa "core:container/small_array"
import "core:fmt"
import "core:mem/virtual"
import "core:path/filepath"
import "core:time"
import "core:unicode/utf8"
import inp "keybr:input_events"
import gsync "keybr:io_google"
import store "keybr:io_store"
import kb "keybr:keyboard"
import lang "keybr:language"
import les "keybr:lesson"
import phon "keybr:phonetic"
import prof "keybr:profile"
import krand "keybr:rand"
import res "keybr:result"
import cfg "keybr:settings"
import ti "keybr:textinput"
import ttest "keybr:typing_test"
import sati "sati:."

@(rodata) FONT_OPEN_SANS_400     := #load("../../assets/fonts/open-sans-400.latin.ttf")
@(rodata) FONT_OPEN_SANS_700     := #load("../../assets/fonts/open-sans-700.latin.ttf")
@(rodata) FONT_ROBOTO_400        := #load("../../assets/fonts/roboto-400.latin.ttf")
@(rodata) FONT_ROBOTO_700        := #load("../../assets/fonts/roboto-700.latin.ttf")
@(rodata) FONT_RUBIK_400         := #load("../../assets/fonts/rubik-400.latin.ttf")
@(rodata) FONT_RUBIK_700         := #load("../../assets/fonts/rubik-700.latin.ttf")
@(rodata) FONT_SHANTELL_SANS_400 := #load("../../assets/fonts/shantell-sans-400.latin.ttf")
@(rodata) FONT_SHANTELL_SANS_700 := #load("../../assets/fonts/shantell-sans-700.latin.ttf")
@(rodata) FONT_SPECTRAL_400      := #load("../../assets/fonts/spectral-400.latin.ttf")
@(rodata) FONT_SPECTRAL_700      := #load("../../assets/fonts/spectral-700.latin.ttf")
@(rodata) FONT_NUNITO_400        := #load("../../assets/fonts/nunito-400.latin.ttf")
@(rodata) FONT_NUNITO_700        := #load("../../assets/fonts/nunito-700.latin.ttf")
@(rodata) FONT_UBUNTU_400        := #load("../../assets/fonts/ubuntu-400.latin.ttf")
@(rodata) FONT_UBUNTU_700        := #load("../../assets/fonts/ubuntu-700.latin.ttf")
@(rodata) FONT_CORMORANT_400     := #load("../../assets/fonts/cormorant-400.latin.ttf")
@(rodata) FONT_CORMORANT_700     := #load("../../assets/fonts/cormorant-700.latin.ttf")
@(rodata) FONT_MONO_TTF          := #load("../../assets/fonts/ubuntu-mono-400.latin.ttf")
@(rodata) FONT_MONO_B_TTF        := #load("../../assets/fonts/ubuntu-mono-700.latin.ttf")
@(rodata) FONT_WS_TTF            := #load("../../assets/fonts/Whitespace-em1000.ttf")

@(rodata) BG_GARDEN_SVG          := #load("../../assets/themes/bg-garden.svg", string)
@(rodata) BG_COFFEE_SVG          := #load("../../assets/themes/bg-coffee.svg", string)
@(rodata) BG_CHOCOLATE_SVG       := #load("../../assets/themes/bg-chocolate.svg", string)
@(rodata) BG_HONEY_SVG           := #load("../../assets/themes/bg-honey.svg", string)

App :: struct {
	arena:             virtual.Arena,
	lesson_arena:      virtual.Arena,
	paths:             store.Store_Paths,
	settings:          cfg.Settings,
	draft_settings:    cfg.Settings,
	theme_id:          Color_Theme_Id,
	font_theme_id:     Font_Theme_Id,
	active_page:       Page_Id,
	view_mode:         Practice_View_Mode,
	show_explainers:   bool,
	layouts_page_lang: lang.Language_Id,

	theme_menu_open:   bool,
	font_menu_open:    bool,
	is_maximized:      bool,
	open_option_id:    string,

	font_ui:           sati.Font,
	font_ui_bold:      sati.Font,
	font_mono:         sati.Font,
	font_mono_bold:    sati.Font,
	font_ws:           sati.Font,
	ui_fonts:          [Font_Theme_Id]sati.Font,
	ui_fonts_bold:     [Font_Theme_Id]sati.Font,

	// Smooth 100ms caret animation state (Cursor.tsx wpmToDuration(120))
	caret_valid:       bool,
	caret_animating:   bool,
	caret_anim_start:  f64,
	caret_from_x:      f32,
	caret_from_y:      f32,
	caret_to_x:        f32,
	caret_to_y:        f32,

	keyboard:          kb.Keyboard,
	model:             phon.Phonetic_Model,
	words_buf:         [lang.WORD_LIST_MAX]string,
	words:             []string,
	ordered_buf:       [res.KEY_STATS_MAX]phon.Letter,
	ordered_letters:   []phon.Letter,

	practice_fold:     prof.Profile_Fold,
	lesson_keys:       les.Lesson_Keys,
	rng:               krand.Rng,
	editor:            ti.Text_Input,
	ttt:               inp.Time_To_Type,
	last_lesson_ov:    Last_Lesson_Overlay,

	// Hover popup (300ms enter/leave state machine)
	key_tile_elems:    [res.KEY_STATS_MAX]sati.Element_ID,
	key_hover_idx:     int,
	key_hover_state:   Hover_Popup_State,
	key_hover_timer_s: f64,
	key_popup_hovered: bool,

	// Tour, Toasts & Zoomer
	tour_open:         bool,
	tour_slide:        int,
	toasts:            [8]Toast_Item,
	toast_count:       int,
	zoom_text:         Zoom_State,
	zoom_kb:           Zoom_State,

	// Typing Test state
	typing_test:       ttest.Typing_Test,
	test_duration_ms:  f64,
	test_ready:        bool,

	// Input & Focus lifecycle
	depressed_keys:    [kb.Key_Id]bool,
	is_focused:        bool,
	prev_win_focused:  bool,
	caps_lock_on:      bool,
	is_new_user:       bool,
	last_key_s:        f64,
	pointer_idle_s:    f64,

	// Google Drive automatic sync
	sync_session:       gsync.Sync_Session,
	signed_in:          bool,
	sync_status_msg:    string,
	google_client_path: string,
	google_token_path:  string,

	// Native file dialog handles for Profile JSON Import / Export
	import_dialog:      sati.Dialog_Handle,
	export_dialog:      sati.Dialog_Handle,
	profile_status_msg: string,
	profile_smoothness: f64,

	// Cached ZonesLayer.tsx verbatim multi-path SVG hand illustrations
	left_hand_img:      sati.Image_Handle,
	right_hand_img:     sati.Image_Handle,

	// Cached verbatim theme SVG background illustrations (Garden, Coffee, Chocolate, Honey)
	theme_bg_imgs:      [Color_Theme_Id]sati.Image_Handle,

	// Mouse auto-hide while typing (TextArea.tsx cursor: none -> mousemove restores default)
	hide_mouse_cursor:  bool,
	last_mouse_pos:     [2]f32,

	// Native audio playback via sati_multimedia (@keybr/textinput-sounds 1:1)
	sounds:             Sound_Player,
	sound_test_playing: bool,
	sound_test_next_s:  f64,

	// User-clicked forced focus key in All keys row (0 = auto)
	forced_key:         rune,

	// Profile calendar hovered/selected day index (-1 = none)
	cal_selected_day:   int,

	// Typing Test post-test replay state
	replay_playing:     bool,
	replay_start_s:     f64,
	replay_cursor:      int,

	// Editable buffer for Settings -> Custom text
	custom_text_buf:    [dynamic]u8,

	// Window persistence & desktop launcher state
	window_state_path:  string,
	win_state:          Window_State,
	audio_warned:       bool,
	sati_theme_synced:  bool,
	last_sati_theme:    Color_Theme_Id,
	last_sati_font:     Font_Theme_Id,
}

g_app: App

app_push_toast :: proc(app: ^App, kind: Toast_Kind, letter: rune = 0) {
	if app.toast_count >= len(app.toasts) {
		for i in 1 ..< len(app.toasts) {
			app.toasts[i - 1] = app.toasts[i]
		}
		app.toast_count = len(app.toasts) - 1
	}
	app.toasts[app.toast_count] = Toast_Item{
		kind      = kind,
		letter    = letter,
		created_s = sati.get_frame_time(),
	}
	app.toast_count += 1
}

app_push_message_toast :: proc(app: ^App, kind: Toast_Kind, msg: string) {
	app_push_toast(app, kind, 0)
	t := &app.toasts[app.toast_count - 1]
	n := min(len(msg), len(t.msg))
	copy(t.msg[:n], msg[:n])
	t.msg_len = n
	sati.request_frame()
}

app_init_language_and_history :: proc(app: ^App) {
	alloc := virtual.arena_allocator(&app.arena)
	app.keyboard = kb.keyboard_make(app.settings.keyboard.layout, app.settings.keyboard.geometry, alloc)

	m, merr := phon.model_load_embedded(app.settings.keyboard.language, alloc)
	if merr != .None {
		fmt.eprintln("keybr: failed to load phonetic model:", merr)
		return
	}
	app.model = m
	app.words, _ = lang.load_words_into(app.settings.keyboard.language, app.words_buf[:])
	app.ordered_letters = les.ordered_letters_for_settings(app.settings.lesson, &app.model, &app.keyboard, &app.ordered_buf)

	now_ms := u64(time.to_unix_nanoseconds(time.now()) / 1_000_000)
	app.practice_fold = prof.profile_fold_make(
		app.settings.keyboard.layout,
		true,
		app.ordered_letters,
		now_ms,
		0,
		alloc,
	)

	_ = store.history_stream_read(app.paths.history_path, &app.practice_fold, proc(r: ^res.Result, ud: rawptr) {
		pf := (^prof.Profile_Fold)(ud)
		prof.profile_fold_append(pf, r)
	})

	app.lesson_keys = les.guided_update(app.settings.lesson, app.ordered_letters, &app.practice_fold.key_stats)
	app_new_lesson(app)
}

app_new_lesson :: proc(app: ^App) {
	virtual.arena_free_all(&app.lesson_arena)
	lalloc := virtual.arena_allocator(&app.lesson_arena)

	app.lesson_keys = les.guided_update(app.settings.lesson, app.ordered_letters, &app.practice_fold.key_stats)
	if app.forced_key != 0 {
		found_forced := false
		for i in 0 ..< sa.len(app.lesson_keys.keys) {
			if app.lesson_keys.keys.data[i].letter.code_point == app.forced_key && app.lesson_keys.keys.data[i].is_included {
				found_forced = true
				break
			}
		}
		if found_forced {
			for i in 0 ..< sa.len(app.lesson_keys.keys) {
				k := &app.lesson_keys.keys.data[i]
				if k.letter.code_point == app.forced_key {
					k.is_focused = true
					k.is_forced = true
				} else {
					k.is_focused = false
				}
			}
		} else {
			app.forced_key = 0
		}
	}
	frag := ""
	switch app.settings.lesson.type {
	case .Guided:
		frag = les.generate_guided_fragment(
			app.settings.lesson,
			&app.model,
			app.words,
			&app.lesson_keys,
			&app.rng,
			lalloc,
		)
	case .Word_List:
		frag = les.generate_word_list_fragment(
			app.settings.lesson,
			app.settings.keyboard.language,
			app.words,
			&app.rng,
			lalloc,
		)
	case .Numbers:
		frag = les.generate_numbers_fragment(
			app.settings.lesson.numbers.benford,
			&app.rng,
			lalloc,
		)
	case .Books, .Custom_Text, .Code:
		frag = app.settings.lesson.custom_text.content
		if len(frag) == 0 {
			frag = "The quick brown fox jumps over the lazy dog."
		}
	}
	app.editor = ti.text_input_make(frag, app.settings.text_input, lalloc)
	app.ttt = {}
	app.last_key_s = 0
	app.pointer_idle_s = sati.get_frame_time()
	app.depressed_keys = {}
	app.caret_valid = false
	app.caret_animating = false
}

app_reset_lesson :: proc(app: ^App) {
	ti.text_input_reset(&app.editor)
	app.ttt = {}
	app.last_key_s = 0
	app.pointer_idle_s = sati.get_frame_time()
	app.depressed_keys = {}
	app.caret_valid = false
	app.caret_animating = false
}

app_start_typing_test :: proc(app: ^App) {
	alloc := virtual.arena_allocator(&app.arena)
	frag := les.generate_word_list_fragment(
		app.settings.lesson,
		app.settings.keyboard.language,
		app.words,
		&app.rng,
		alloc,
	)
	app.typing_test = ttest.typing_test_make(frag, app.test_duration_ms, app.settings.text_input, alloc)
	app.test_ready = true
	app.replay_playing = false
	app.replay_cursor = 0
}

app_save_settings_and_refresh :: proc(app: ^App) {
	cfg.settings_validate(&app.settings)
	_ = store.settings_save(app.paths.settings_path, app.settings)
	app.ordered_letters = les.ordered_letters_for_settings(app.settings.lesson, &app.model, &app.keyboard, &app.ordered_buf)
	app_new_lesson(app)
}

process_input_events :: proc(app: ^App) {
	now_s := sati.get_frame_time()

	win_focused := sati.is_window_focused()
	if win_focused != app.prev_win_focused {
		app.prev_win_focused = win_focused
		if win_focused {
			if app.active_page == .Practice && !app.tour_open {
				app.is_focused = true
			}
		} else {
			app.is_focused = false
		}
		app_reset_lesson(app)
	}

	if app.active_page == .Practice && app.is_focused && app.last_key_s > 0 {
		elapsed := now_s - app.last_key_s
		if elapsed >= 10.0 {
			app_reset_lesson(app)
		} else {
			sati.schedule_frame_in(f32(10.0 - elapsed))
		}
	}

	raw_buf: [64]sati.Raw_Key_Event
	n := sati.raw_key_events(raw_buf[:])
	for i in 0 ..< n {
		ev := raw_buf[i]
		ts_ms := f64(ev.timestamp_ns) / 1_000_000.0
		switch ev.kind {
		case .Key_Down:
			app.caps_lock_on = .Caps_Lock in ev.modifiers
			if ev.repeat do continue

			if app.tour_open {
				#partial switch ev.key {
				case .Left, .Up, .Page_Up, .Backspace:
					if app.tour_slide > 0 do app.tour_slide -= 1
				case .Right, .Down, .Page_Down, .Space:
					if app.tour_slide < len(TOUR_SLIDES) - 1 do app.tour_slide += 1
				case .Escape:
					app.tour_open = false
					app_reset_lesson(app)
					app.is_focused = true
				}
				continue
			}

			if !app.is_focused && ev.key == .Enter {
				if app.active_page == .Practice {
					app.is_focused = true
					app_reset_lesson(app)
					continue
				} else if app.active_page == .Typing_Test {
					if app.typing_test.finished {
						app_start_typing_test(app)
					}
					app.is_focused = true
					continue
				}
			}

			if app.active_page == .Practice {
				if ev.key == .Escape {
					app_reset_lesson(app)
					continue
				}
				if .Ctrl in ev.modifiers && ev.key == .Left {
					app_reset_lesson(app)
					app.is_focused = true
					continue
				}
				if .Ctrl in ev.modifiers && ev.key == .Right {
					app_new_lesson(app)
					app.is_focused = true
					continue
				}
			}

			kid := scancode_to_key_id(u32(ev.scancode))
			ev_mods := inp.Modifier_Set{}
			if .Shift in ev.modifiers     do ev_mods += {.Shift}
			if .Ctrl in ev.modifiers      do ev_mods += {.Control}
			if .Alt in ev.modifiers       do ev_mods += {.Alt}
			if .Super in ev.modifiers     do ev_mods += {.Meta}
			if .Caps_Lock in ev.modifiers do ev_mods += {.Caps_Lock}

			ke := inp.Key_Event{
				kind       = .Key_Down,
				time_stamp = ts_ms,
				code       = kid,
				modifiers  = ev_mods,
				key_kind   = .Normal,
			}
			linfo := kb.layout_info(app.keyboard.layout)
			fwd_emulate := linfo.emulate && app.settings.keyboard.emulation == .Forward

			if kid != .None {
				app.depressed_keys[kid] = true
				inp.time_to_type_add(&app.ttt, ke)
			}
			if app.is_focused && ev.key == .Backspace {
				if .Ctrl in ev.modifiers {
					handle_step_input(app, .Clear_Word, ts_ms, 0, 0)
				} else {
					handle_step_input(app, .Clear_Char, ts_ms, 0, 0)
				}
			} else if app.is_focused && ev.key == .Enter {
				ttt_ms := inp.time_to_type_measure(&app.ttt, ts_ms)
				handle_step_input(app, .Append_Line_Break, ts_ms, 0, ttt_ms)
			} else if app.is_focused && fwd_emulate && kid != .None && !(.Ctrl in ev.modifiers) && !(.Super in ev.modifiers) {
				_, emitted_cp := inp.emulate_event(.Forward, &app.keyboard, ke)
				if emitted_cp >= 0x20 {
					ttt_ms := inp.time_to_type_measure(&app.ttt, ts_ms)
					handle_step_input(app, .Append_Char, ts_ms, emitted_cp, ttt_ms)
				}
			}

		case .Key_Up:
			app.caps_lock_on = .Caps_Lock in ev.modifiers
			kid := scancode_to_key_id(u32(ev.scancode))
			if kid != .None {
				app.depressed_keys[kid] = false
				inp.time_to_type_add(&app.ttt, inp.Key_Event{
					kind       = .Key_Up,
					time_stamp = ts_ms,
					code       = kid,
					key_kind   = .Normal,
				})
			}

		case .Text_Commit:
			if app.tour_open || !app.is_focused do continue
			linfo := kb.layout_info(app.keyboard.layout)
			if linfo.emulate && app.settings.keyboard.emulation == .Forward {
				continue
			}
			r, _ := utf8.decode_rune_in_string(ev.text)
			if r >= 0x20 {
				if linfo.emulate && app.settings.keyboard.emulation == .Reverse {
					if combo, ok := kb.keyboard_get_combo(&app.keyboard, r); ok {
						app.depressed_keys[combo.key] = true
					}
				}
				ttt_ms := inp.time_to_type_measure(&app.ttt, ts_ms)
				handle_step_input(app, .Append_Char, ts_ms, r, ttt_ms)
			}
		}
	}
}

handle_step_input :: proc(app: ^App, kind: ti.Input_Type, ts_ms: f64, cp: rune, ttt_ms: f64) {
	app.hide_mouse_cursor = true
	if app.active_page == .Practice {
		app.last_lesson_ov.valid = false
		app.last_key_s = sati.get_frame_time()
		app.pointer_idle_s = app.last_key_s

		fb := ti.text_input_on_input(&app.editor, kind, ts_ms, cp, ttt_ms)
		sound_player_play_feedback(&app.sounds, app.settings.sound, fb, &app.rng)
		if ti.text_input_completed(&app.editor) {
			stats := ti.make_stats(app.editor.steps[:])
			now_ms := u64(time.to_unix_nanoseconds(time.now()) / 1_000_000)
			text_type := res.Text_Type.Generated
			switch app.settings.lesson.type {
			case .Guided:      text_type = app.settings.lesson.guided.natural_words ? .Natural : .Generated
			case .Word_List, .Books, .Custom_Text: text_type = .Natural
			case .Numbers:     text_type = .Numbers
			case .Code:        text_type = .Code
			}
			r := res.result_from_stats(
				app.settings.keyboard.layout,
				text_type,
				now_ms,
				stats,
			)
			step_runes := make([]rune, len(app.editor.steps), context.temp_allocator)
			for s, idx in app.editor.steps {
				step_runes[idx] = s.code_point
			}
			app.last_lesson_ov = build_last_lesson_overlay(&app.keyboard, &r, step_runes)

			if res.result_validate(&r) {
				prev_top_speed := app.practice_fold.all_time.speed.max
				prev_top_score := app.practice_fold.all_time.score.max
				prev_goal_ms := f64(app.practice_fold.today.total_time)
				prev_included_mask: [64]bool
				for i in 0 ..< min(sa.len(app.lesson_keys.keys), len(prev_included_mask)) {
					prev_included_mask[i] = app.lesson_keys.keys.data[i].is_included
				}

				prof.profile_fold_append(&app.practice_fold, &r)
				app.is_new_user = false
				if app.signed_in {
					now_s := i64(time.to_unix_nanoseconds(time.now()) / 1_000_000_000)
					_ = gsync.sync_append(&app.sync_session, &r, now_s)
				} else {
					_ = store.history_append(app.paths.history_path, &r)
				}

				// Match event-source-top-speed.ts & event-source-top-score.ts: resultCount >= 3.
				if app.practice_fold.all_time.count >= 3 {
					if prev_top_speed > 0 && r.speed > prev_top_speed {
						app_push_toast(app, .Top_Speed)
					}
					if prev_top_score > 0 && r.score > prev_top_score {
						app_push_toast(app, .Top_Score)
					}
				}
				goal_ms := f64(app.settings.lesson.daily_goal) * 60_000.0
				if goal_ms > 0 && prev_goal_ms < goal_ms && f64(app.practice_fold.today.total_time) >= goal_ms {
					app_push_toast(app, .Daily_Goal)
				}

				app_new_lesson(app)
				// Match event-source-letter.ts: emit toast for EVERY newly unlocked letter.
				for i in 0 ..< min(sa.len(app.lesson_keys.keys), len(prev_included_mask)) {
					lk := app.lesson_keys.keys.data[i]
					if lk.is_included && !prev_included_mask[i] {
						app_push_toast(app, .New_Letter, lk.letter.code_point)
					}
				}
			} else {
				app_new_lesson(app)
			}
		}
	} else if app.active_page == .Typing_Test && app.test_ready && !app.typing_test.finished {
		fb := ttest.typing_test_on_input(&app.typing_test, kind, ts_ms, cp, ttt_ms)
		sound_player_play_feedback(&app.sounds, app.settings.sound, fb, &app.rng)
	}
}

theme_bg_image :: proc(app: ^App, tid: Color_Theme_Id) -> sati.Image_Handle {
	if app.theme_bg_imgs[tid] != sati.INVALID_IMAGE_HANDLE {
		return app.theme_bg_imgs[tid]
	}
	svg_src := ""
	#partial switch tid {
	case .Garden:    svg_src = BG_GARDEN_SVG
	case .Coffee:    svg_src = BG_COFFEE_SVG
	case .Chocolate: svg_src = BG_CHOCOLATE_SVG
	case .Honey:     svg_src = BG_HONEY_SVG
	}
	if len(svg_src) == 0 {
		return sati.INVALID_IMAGE_HANDLE
	}
	img := sati.load_svg_document(svg_src, 1920, 1080)
	app.theme_bg_imgs[tid] = img
	return img
}

draw_ui :: proc(ctx: ^sati.Context) {
	_ = ctx
	app := &g_app
	mp := sati.get_pointer_position()
	if mp != app.last_mouse_pos {
		app.last_mouse_pos = mp
		app.hide_mouse_cursor = false
	}
	process_input_events(app)

	vp := sati.get_viewport_size()
	if !app.is_maximized {
		if ws, ok := sati.get_window_size(); ok && ws.x >= 400 && ws.y >= 300 {
			app.win_state.width = ws.x
			app.win_state.height = ws.y
		}
	}
	app.win_state.maximized = app.is_maximized
	if app.sounds.failed && !app.audio_warned && app.settings.sound.play_sounds != .None {
		app.audio_warned = true
		app_push_message_toast(app, .Error, "Audio output unavailable; running muted.")
	}
	rem := rem_for_width(vp.x)
	p := make_palette(app.theme_id)
	if !app.sati_theme_synced || app.last_sati_theme != app.theme_id {
		sync_sati_theme(p)
		app.last_sati_theme = app.theme_id
	}
	if !app.sati_theme_synced || app.last_sati_font != app.font_theme_id {
		_ = sati.set_default_font(app.font_ui)
		app.last_sati_font = app.font_theme_id
	}
	app.sati_theme_synced = true

	bg_img := theme_bg_image(app, app.theme_id)
	root := sati.Rich_Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.grow(),
		height           = sati.grow(),
		color            = p.bg,
		image            = bg_img,
		image_fit        = .Cover,
	}

	if sati.rich_box(root, sati.id("app_root")) {
		// Left balancing spacer (12rem) from Template.bodyAlt
		if sati.box(sati.Box_Config{width = sati.fixed(12.0 * rem), height = sati.grow()}) {}

		// Center scrollable main area centering <Screen> with theme-matching scrollbar
		pane_cfg := sati.DEFAULT_SCROLL_PANE
		pane_cfg.layout_direction = .TopToBottom
		pane_cfg.width = sati.grow()
		pane_cfg.height = sati.grow()
		pane_cfg.alignment = {x = .Center, y = .Start}
		pane_cfg.clip = {vertical = true}
		pane_cfg.scroll = {vertical = true}
		pane_cfg.scroll_bar = true
		pane_cfg.scroll_bar_config = sati.Scrollbar_Config{
			color_track         = with_alpha(p.primary_d1, 0.35),
			color_thumb         = with_alpha(p.text_f2, 0.50),
			color_thumb_hovered = with_alpha(p.text_f1, 0.72),
			color_thumb_pressed = p.accent,
			thickness           = 10,
			thumb_min           = 32,
			thumb_inset         = 2,
			thumb_radius        = 4,
			auto_hide           = true,
		}

		if sati.scroll_pane(pane_cfg, sati.id("main_area")) {
			switch app.active_page {
			case .Practice:    draw_practice_screen(app, p, rem)
			case .Settings:    draw_settings_screen(app, p, rem)
			case .Profile:     draw_profile_screen(app, p, rem)
			case .Help:        draw_help_screen(app, p, rem)
			case .Typing_Test: draw_typing_test_screen(app, p, rem)
			case .Layouts:     draw_layouts_screen(app, p, rem)
			case .Account:     draw_account_screen(app, p, rem)
			}
		}

		draw_nav_menu(app, p, rem)
		draw_toaster(app, p, rem)
	}
}

draw_nav_menu :: proc(app: ^App, p: Palette, rem: f32) {
	nav_wrap := sati.Box_Config{
		layout_direction = .TopToBottom,
		width            = sati.fixed(12.0 * rem),
		height           = sati.grow(),
		padding          = sati.insets(rem),
	}

	if sati.box(nav_wrap, sati.id("nav_wrap")) {
		menu := sati.Box_Config{
			layout_direction = .TopToBottom,
			width            = sati.fixed(10.0 * rem),
		}

		if sati.box(menu, sati.id("nav_menu")) {
			acc_active := app.active_page == .Account
			acfg := sati.Box_Config{
				layout_direction = .TopToBottom,
				width            = sati.grow(),
				padding          = {top = rem, bottom = rem},
				alignment        = {x = .Center, y = .Center},
				child_gap        = 0.25 * rem,
			}
			if acc_active do acfg.color = p.primary_l1
			if sati.box(acfg, sati.id("nav_account")) {
				inter := sati.interact()
				if inter.hovered do sati.set_cursor(.Pointer)
				if inter.activated {
					app.active_page = .Account
					app.is_focused = false
					app.theme_menu_open = false
					app.font_menu_open = false
				}
				draw_icon(.Anonymous_Avatar, 4.0 * rem, p.button_bg, acc_active ? p.primary_l1 : p.bg)
				ui_text(app.signed_in ? "Google Account" : "Sign-In", app.font_ui, 1.0 * rem, p.text)
			}

			draw_nav_separator(p)
			ts := sati.Box_Config{
				layout_direction = .LeftToRight,
				width            = sati.grow(),
				height           = sati.fixed(3.0 * rem),
				alignment        = {x = .Center, y = .Center},
				child_gap        = 0.25 * rem,
			}
			if sati.box(ts, sati.id("theme_switcher")) {
				color_btn_id := sati.id("ts_color_btn")
				cbtn := sati.Box_Config{
					width     = sati.fixed(2.0 * rem),
					height    = sati.fixed(2.0 * rem),
					alignment = {x = .Center, y = .Center},
				}
				color_btn_elem: sati.Element_ID
				if sati.box(cbtn, color_btn_id) {
					color_btn_elem = sati.get_element_id()
					inter := sati.interact()
					if inter.hovered do sati.set_cursor(.Pointer)
					if inter.activated {
						app.theme_menu_open = !app.theme_menu_open
						app.font_menu_open = false
					}
					draw_icon(.Theme_Light_Dark, 1.8 * rem, inter.hovered ? p.accent_l2 : p.button_bg, p.bg)
				}

				if app.theme_menu_open && color_btn_elem.id != 0 {
					shadows := []sati.Shadow{{offset = {0, 0.5 * rem}, blur = 3.0 * rem, color = p.shadow}}
					pm := sati.Rich_Box_Config{
						layout_direction = .TopToBottom,
						width            = sati.fixed(10.0 * rem),
						color            = p.menu_bg,
						shadow           = shadows,
						floating         = sati.Floating_Config{
							anchor           = .Element,
							target           = color_btn_elem,
							target_alignment = {x = .End, y = .End},
							self_alignment   = {x = .End, y = .Start},
							offset           = {0, 10},
							z_index          = 280,
						},
					}
					if sati.rich_box(pm, sati.id("theme_popover")) {
						for tid in Color_Theme_Id {
							selected := tid == app.theme_id
							ic := sati.Box_Config{
								width     = sati.grow(),
								height    = sati.fixed(2.0 * rem),
								padding   = {left = 1.5 * rem, right = 1.5 * rem},
								alignment = {x = .Start, y = .Center},
								color     = selected ? p.menu_selected_bg : p.menu_bg,
							}
							if sati.box(ic, sati.id(fmt.tprintf("theme_opt_%d", int(tid)))) {
								inter := sati.interact()
								if inter.hovered {
									sati.set_cursor(.Pointer)
									if !selected {
										sati.draw_rect({0, 0, 1, 1}, p.menu_hover_bg, {}, .Normalized)
									}
								}
								if inter.activated {
									app.theme_id = tid
									app.theme_menu_open = false
								}
								ui_text(COLOR_THEME_NAMES[tid], app.font_ui, 1.0 * rem, p.menu_fg)
							}
						}
					}
				}

				font_btn_id := sati.id("ts_font_btn")
				fbtn := sati.Box_Config{
					width     = sati.fixed(2.0 * rem),
					height    = sati.fixed(2.0 * rem),
					alignment = {x = .Center, y = .Center},
				}
				font_btn_elem: sati.Element_ID
				if sati.box(fbtn, font_btn_id) {
					font_btn_elem = sati.get_element_id()
					inter := sati.interact()
					if inter.hovered do sati.set_cursor(.Pointer)
					if inter.activated {
						app.font_menu_open = !app.font_menu_open
						app.theme_menu_open = false
					}
					draw_icon(.Format_Font, 1.8 * rem, inter.hovered ? p.accent_l2 : p.button_bg, p.bg)
				}

				if app.font_menu_open && font_btn_elem.id != 0 {
					shadows := []sati.Shadow{{offset = {0, 0.5 * rem}, blur = 3.0 * rem, color = p.shadow}}
					fm := sati.Rich_Box_Config{
						layout_direction = .TopToBottom,
						width            = sati.fixed(11.0 * rem),
						color            = p.menu_bg,
						shadow           = shadows,
						floating         = sati.Floating_Config{
							anchor           = .Element,
							target           = font_btn_elem,
							target_alignment = {x = .End, y = .End},
							self_alignment   = {x = .End, y = .Start},
							offset           = {0, 10},
							z_index          = 280,
						},
					}
					if sati.rich_box(fm, sati.id("font_popover")) {
						for fid in Font_Theme_Id {
							selected := fid == app.font_theme_id
							ic := sati.Box_Config{
								width     = sati.grow(),
								height    = sati.fixed(2.0 * rem),
								padding   = {left = 1.5 * rem, right = 1.5 * rem},
								alignment = {x = .Start, y = .Center},
								color     = selected ? p.menu_selected_bg : p.menu_bg,
							}
							if sati.box(ic, sati.id(fmt.tprintf("font_opt_%d", int(fid)))) {
								inter := sati.interact()
								if inter.hovered {
									sati.set_cursor(.Pointer)
									if !selected {
										sati.draw_rect({0, 0, 1, 1}, p.menu_hover_bg, {}, .Normalized)
									}
								}
								if inter.activated {
									app.font_theme_id = fid
									app.font_ui = app.ui_fonts[fid]
									app.font_ui_bold = app.ui_fonts_bold[fid]
									app.font_menu_open = false
								}
								ui_text(FONT_THEME_NAMES[fid], app.ui_fonts[fid], 1.0 * rem, p.menu_fg)
							}
						}
					}
				}

				fs_icon := app.is_maximized ? Icon_Kind.Collapse_All : Icon_Kind.Expand_All
				fs_tip  := app.is_maximized ? "Exit full-screen mode." : "Enter full-screen mode."
				if clicked, _ := keybr_icon_button(p, rem, "ts_fs_btn", fs_icon, {}, fs_tip); clicked {
					if app.is_maximized {
						_ = sati.restore_window()
						app.is_maximized = false
					} else {
						_ = sati.maximize_window()
						app.is_maximized = true
					}
				}
			}

			Nav_Item :: struct {
				page:  Page_Id,
				label: string,
				icon:  Icon_Kind,
			}
			items := [5]Nav_Item{
				{.Practice,    "Practice",    .Keyboard},
				{.Profile,     "Profile",     .Chart_Areaspline},
				{.Help,        "Help",        .Help_Circle},
				{.Typing_Test, "Typing Test", .Speedometer},
				{.Layouts,     "Layouts",     .Keyboard_Outline},
			}
			for it in items {
				draw_nav_separator(p)
				active := app.active_page == it.page || (it.page == .Practice && app.active_page == .Settings)
				lcfg := sati.Box_Config{
					layout_direction = .LeftToRight,
					width            = sati.grow(),
					height           = sati.fixed(2.0 * rem),
					padding          = {left = rem, right = rem},
					child_gap        = 0.5 * rem,
					alignment        = {x = .Start, y = .Center},
				}
				if active do lcfg.color = p.primary_l1
				if sati.box(lcfg, sati.id(fmt.tprintf("nav_%s", it.label))) {
					inter := sati.interact()
					if inter.hovered do sati.set_cursor(.Pointer)
					if inter.activated {
						app.active_page = it.page
						app.is_focused = false
						app.theme_menu_open = false
						app.font_menu_open = false
						app.open_option_id = ""
					}
					draw_icon(it.icon, 1.0 * rem, p.text_f1, active ? p.primary_l1 : p.bg)
					ui_text(it.label, app.font_ui, 1.0 * rem, p.text)
				}
			}
		}
	}
}

draw_nav_separator :: proc(p: Palette) {
	if sati.box(sati.Box_Config{
		width  = sati.grow(),
		height = sati.fixed(1),
		color  = p.separator,
	}) {}
}

// Linux evdev scancode -> kb.Key_Id (Wayland sends evdev keycodes).
scancode_to_key_id :: proc(sc: u32) -> kb.Key_Id {
	switch sc {
	case 41: return .Backquote
	case 2:  return .Digit1
	case 3:  return .Digit2
	case 4:  return .Digit3
	case 5:  return .Digit4
	case 6:  return .Digit5
	case 7:  return .Digit6
	case 8:  return .Digit7
	case 9:  return .Digit8
	case 10: return .Digit9
	case 11: return .Digit0
	case 12: return .Minus
	case 13: return .Equal
	case 14: return .Backspace
	case 15: return .Tab
	case 16: return .KeyQ
	case 17: return .KeyW
	case 18: return .KeyE
	case 19: return .KeyR
	case 20: return .KeyT
	case 21: return .KeyY
	case 22: return .KeyU
	case 23: return .KeyI
	case 24: return .KeyO
	case 25: return .KeyP
	case 26: return .BracketLeft
	case 27: return .BracketRight
	case 43: return .Backslash
	case 58: return .CapsLock
	case 30: return .KeyA
	case 31: return .KeyS
	case 32: return .KeyD
	case 33: return .KeyF
	case 34: return .KeyG
	case 35: return .KeyH
	case 36: return .KeyJ
	case 37: return .KeyK
	case 38: return .KeyL
	case 39: return .Semicolon
	case 40: return .Quote
	case 28: return .Enter
	case 42: return .ShiftLeft
	case 44: return .KeyZ
	case 45: return .KeyX
	case 46: return .KeyC
	case 47: return .KeyV
	case 48: return .KeyB
	case 49: return .KeyN
	case 50: return .KeyM
	case 51: return .Comma
	case 52: return .Period
	case 53: return .Slash
	case 54: return .ShiftRight
	case 29: return .ControlLeft
	case 56: return .AltLeft
	case 57: return .Space
	case 100: return .AltRight
	case 97: return .ControlRight
	}
	return .None
}

main :: proc() {
	inst_lock := single_instance_acquire()
	if !inst_lock.locked {
		fmt.eprintln("keybr: another instance is already running (pass --new-instance to override).")
		return
	}
	defer single_instance_release(&inst_lock)

	app := &g_app
	_ = virtual.arena_init_growing(&app.arena)
	_ = virtual.arena_init_growing(&app.lesson_arena)
	defer virtual.arena_destroy(&app.arena)
	defer virtual.arena_destroy(&app.lesson_arena)

	alloc := virtual.arena_allocator(&app.arena)
	app.paths = store.default_paths(alloc)
	app.window_state_path, _  = filepath.join({app.paths.config_dir, "window.json"}, alloc)
	app.google_client_path, _ = filepath.join({app.paths.config_dir, "google_client.json"}, alloc)
	app.google_token_path, _  = filepath.join({app.paths.config_dir, "google_token.json"}, alloc)
	app.win_state = {width = 1440, height = 900, maximized = false}
	if loaded_win, ok := window_state_load(app.window_state_path); ok {
		app.win_state = loaded_win
	}
	defer window_state_save(app.window_state_path, app.win_state)
	app.sync_session.history_path = app.paths.history_path
	app.sync_session.transport = gsync.curl_transport
	if client, cerr := gsync.load_client_config(app.google_client_path, alloc); cerr == .None {
		app.sync_session.client = client
		if tok, terr := gsync.load_token_file(app.google_token_path, alloc); terr == .None {
			app.sync_session.token = tok
			app.signed_in = true
			now_s := i64(time.to_unix_nanoseconds(time.now()) / 1_000_000_000)
			if _, serr := gsync.sync_load(&app.sync_session, now_s, context.temp_allocator); serr == .None {
				_ = gsync.save_token_file(app.google_token_path, app.sync_session.token)
			}
		}
	}
	app.settings = cfg.settings_default()
	settings_loaded := false
	if loaded, err := store.settings_load(app.paths.settings_path); err == .None {
		app.settings = loaded
		settings_loaded = true
	}
	app.draft_settings = app.settings
	app.custom_text_buf = make([dynamic]u8, 0, 256)
	append(&app.custom_text_buf, app.settings.lesson.custom_text.content)
	defer delete(app.custom_text_buf)
	app.theme_id = .Dark
	app.active_page = .Practice
	app.is_focused = true
	app.view_mode = Practice_View_Mode(clamp(app.settings.practice_view, 0, 2))
	app.show_explainers = true
	app.layouts_page_lang = app.settings.keyboard.language
	app.key_hover_idx = -1
	app.cal_selected_day = -1
	app.test_duration_ms = 60_000
	app.profile_smoothness = 0.5
	app.rng = krand.xorshift128plus_make(u32(time.to_unix_nanoseconds(time.now())))

	app_init_language_and_history(app)
	app.is_new_user = !settings_loaded && app.practice_fold.all_time.count == 0
	if app.is_new_user {
		app.view_mode = .Normal
		app.tour_open = true
		app.is_focused = false
	}

	opts := sati.DEFAULT_WINDOW
	opts.fps = .LowLatency
	opts.allowed_frames_in_flight = 3
	opts.gpu = .Integrated
	opts.app_id = "keybr"
	opts.window_flags -= {.TRANSPARENT}

	if err := sati.init("keybr", app.win_state.width, app.win_state.height, opts, draw_ui); err != .None {
		fmt.eprintln("keybr: failed to initialize Sati:", err)
		return
	}
	defer sati.deinit()
	defer sound_player_destroy(&app.sounds)
	if app.win_state.maximized {
		_ = sati.maximize_window()
		app.is_maximized = true
	}
	// 3x snappier mouse wheel scrolling (108px per notch vs Sati's 36px default).
	sati.set_scroll_step(108.0)

	app.font_mono, _      = sati.load_font_data(FONT_MONO_TTF[:], 16)
	app.font_mono_bold, _ = sati.load_font_data(FONT_MONO_B_TTF[:], 16)
	app.font_ws, _        = sati.load_font_data(FONT_WS_TTF[:], 16)
	_ = sati.add_font_fallback(app.font_mono, app.font_ws)

	app.ui_fonts[.Open_Sans], _          = sati.load_font_data(FONT_OPEN_SANS_400[:], 16)
	app.ui_fonts_bold[.Open_Sans], _     = sati.load_font_data(FONT_OPEN_SANS_700[:], 16)
	app.ui_fonts[.Roboto], _             = sati.load_font_data(FONT_ROBOTO_400[:], 16)
	app.ui_fonts_bold[.Roboto], _        = sati.load_font_data(FONT_ROBOTO_700[:], 16)
	app.ui_fonts[.Rubik], _              = sati.load_font_data(FONT_RUBIK_400[:], 16)
	app.ui_fonts_bold[.Rubik], _         = sati.load_font_data(FONT_RUBIK_700[:], 16)
	app.ui_fonts[.Shantell_Sans], _      = sati.load_font_data(FONT_SHANTELL_SANS_400[:], 16)
	app.ui_fonts_bold[.Shantell_Sans], _ = sati.load_font_data(FONT_SHANTELL_SANS_700[:], 16)
	app.ui_fonts[.Spectral], _           = sati.load_font_data(FONT_SPECTRAL_400[:], 16)
	app.ui_fonts_bold[.Spectral], _      = sati.load_font_data(FONT_SPECTRAL_700[:], 16)
	app.ui_fonts[.Nunito], _             = sati.load_font_data(FONT_NUNITO_400[:], 16)
	app.ui_fonts_bold[.Nunito], _        = sati.load_font_data(FONT_NUNITO_700[:], 16)
	app.ui_fonts[.Ubuntu], _             = sati.load_font_data(FONT_UBUNTU_400[:], 16)
	app.ui_fonts_bold[.Ubuntu], _        = sati.load_font_data(FONT_UBUNTU_700[:], 16)
	app.ui_fonts[.Cormorant], _          = sati.load_font_data(FONT_CORMORANT_400[:], 16)
	app.ui_fonts_bold[.Cormorant], _     = sati.load_font_data(FONT_CORMORANT_700[:], 16)
	app.ui_fonts[.Sans_Serif]            = app.ui_fonts[.Open_Sans]
	app.ui_fonts_bold[.Sans_Serif]       = app.ui_fonts_bold[.Open_Sans]
	app.ui_fonts[.Serif]                 = app.ui_fonts[.Spectral]
	app.ui_fonts_bold[.Serif]            = app.ui_fonts_bold[.Spectral]
	app.ui_fonts[.Monospace]             = app.font_mono
	app.ui_fonts_bold[.Monospace]        = app.font_mono_bold
	app.ui_fonts[.Cursive]               = app.ui_fonts[.Shantell_Sans]
	app.ui_fonts_bold[.Cursive]          = app.ui_fonts_bold[.Shantell_Sans]

	app.font_theme_id = .Open_Sans
	app.font_ui       = app.ui_fonts[.Open_Sans]
	app.font_ui_bold  = app.ui_fonts_bold[.Open_Sans]
	_ = sati.set_default_font(app.font_ui)
	sync_sati_theme(make_palette(app.theme_id))

	// Rasterize verbatim ZonesLayer.tsx 37-path LeftHand & 38-path RightHand SVGs via Sati's Qt SVG engine
	{
		lh_layers := make([]sati.Svg_Layer, len(LEFT_HAND_SVG_PATHS), context.temp_allocator)
		for zp, i in LEFT_HAND_SVG_PATHS {
			lh_layers[i] = sati.Svg_Layer{path = zp.d, color = srgb_hex(zp.hex), opacity = zp.opacity}
		}
		app.left_hand_img = sati.load_svg_layers(lh_layers, {-200, -30, 250, 195}, 500, 390)

		rh_layers := make([]sati.Svg_Layer, len(RIGHT_HAND_SVG_PATHS), context.temp_allocator)
		for zp, i in RIGHT_HAND_SVG_PATHS {
			rh_layers[i] = sati.Svg_Layer{path = zp.d, color = srgb_hex(zp.hex), opacity = zp.opacity}
		}
		app.right_hand_img = sati.load_svg_layers(rh_layers, {-50, -30, 260, 195}, 520, 390)
	}

	sati.run()
}
