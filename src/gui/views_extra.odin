package main

// 1:1 Secondary Pages matching SettingsScreen, ProfilePage, TypingTestPage, LayoutsPage, HelpPage, AccountPage.

import sa "core:container/small_array"
import "core:fmt"
import "core:mem/virtual"
import "core:os"
import "core:time"
import "core:unicode/utf8"
import hist "keybr:history_format"
import gsync "keybr:io_google"
import store "keybr:io_store"
import kb "keybr:keyboard"
import lang "keybr:language"
import les "keybr:lesson"
import phon "keybr:phonetic"
import krand "keybr:rand"
import res "keybr:result"
import cfg "keybr:settings"
import ti "keybr:textinput"
import sati "sati:."

screen_container_cfg :: proc(rem: f32) -> sati.Box_Config {
	return sati.Box_Config{
		layout_direction = .TopToBottom,
		width            = sati.grow(60.0 * rem, 70.0 * rem),
		padding          = {top = 2.0 * rem, bottom = 3.0 * rem},
		child_gap        = 1.0 * rem,
	}
}

draw_section_header :: proc(app: ^App, p: Palette, rem: f32, title: string, level: int = 1) {
	sz := level == 1 ? 2.0 * rem : 1.5 * rem
	hcfg := sati.Box_Config{
		padding = {top = level == 1 ? 1.0 * rem : 0.5 * rem, bottom = 0.25 * rem},
	}
	if sati.box(hcfg) {
		ui_text(title, app.font_ui_bold, sz, p.text)
	}
}

draw_explainer :: proc(app: ^App, p: Palette, rem: f32, text: string) {
	if !app.show_explainers do return
	ecfg := sati.Box_Config{
		width   = sati.grow(),
		padding = {bottom = 0.75 * rem},
	}
	if sati.box(ecfg) {
		ui_text_wrap(text, app.font_ui, 0.95 * rem, p.text_f1, 1.4 * rem)
	}
}

// ============================================================================
// 1. SettingsScreen (draft settings, committed only on Done!)
// ============================================================================

@(rodata)
LESSON_TAB_TYPES := [6]cfg.Lesson_Type{
	.Guided,
	.Word_List,
	.Books,
	.Custom_Text,
	.Code,
	.Numbers,
}

@(rodata)
GEOMETRY_OPTS := [5]kb.Geometry_Id{
	.ANSI_101,
	.ISO_102,
	.KOREAN_103,
	.BRAZILIAN_104,
	.JAPANESE_106,
}

@(rodata)
GEOMETRY_OPT_NAMES := [5]string{
	"ANSI (101)",
	"ISO (102)",
	"Korean (103)",
	"Brazilian (104)",
	"Japanese (106)",
}

draw_target_speed_and_mangling :: proc(app: ^App, p: Palette, rem: f32, include_repeat, include_mangling: bool) {
	draw_range_field(app, p, rem, "Target typing speed:", "set_target_speed", &app.draft_settings.lesson.target_speed, 75, 750, 5,
		format_speed_val(app.draft_settings.lesson.target_speed, app.draft_settings.speed_unit))
	draw_explainer(app, p, rem, "The target speed is used to measure the confidence level and the color of a letter. The closer to the target speed, the greener.")
	if include_repeat {
		rw := f64(app.draft_settings.lesson.repeat_words)
		if draw_range_field(app, p, rem, "Repeat each word:", "set_repeat_words", &rw, 1, 10, 1, fmt.tprintf("%d", int(rw))) {
			app.draft_settings.lesson.repeat_words = int(rw)
		}
		draw_explainer(app, p, rem, "Repeat each word a number of times. Type a word for the first time to develop your muscle memory.")
	}
	if include_mangling {
		has_caps := app.draft_settings.lesson.capitals > 0
		if keybr_checkbox(app, p, rem, "set_capitals", "Enable capital letters", &has_caps) {
			app.draft_settings.lesson.capitals = has_caps ? 0.5 : 0.0
		}
		has_punct := app.draft_settings.lesson.punctuators > 0
		if keybr_checkbox(app, p, rem, "set_punct", "Enable punctuation characters", &has_punct) {
			app.draft_settings.lesson.punctuators = has_punct ? 0.5 : 0.0
		}
	}
	draw_range_field(app, p, rem, "Lesson length:", "set_lesson_len", &app.draft_settings.lesson.length, 0, 1, 0.1, fmt.tprintf("%.0f%%", app.draft_settings.lesson.length * 100.0))
}

draw_settings_screen :: proc(app: ^App, p: Palette, rem: f32) {
	if sati.box(screen_container_cfg(rem), sati.id("settings_screen")) {

	top_row := sati.Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.grow(),
		alignment        = {x = .End, y = .Center},
	}
	if sati.box(top_row) {
		lbl := app.show_explainers ? "Hide explanations" : "Explain settings"
		if keybr_button(app, p, rem, "btn_explain_settings", lbl, nil, 14.0, app.show_explainers) {
			app.show_explainers = !app.show_explainers
		}
	}

	draw_section_header(app, p, rem, "Lessons", 1)

	lesson_tabs := []string{"Guided lessons", "Common words", "Books", "Custom text", "Source code", "Numbers"}
	tab_idx := 0
	for lt, i in LESSON_TAB_TYPES {
		if lt == app.draft_settings.lesson.type {
			tab_idx = i
			break
		}
	}
	if keybr_tab_list(app, p, rem, "lesson_tabs", lesson_tabs, &tab_idx) {
		app.draft_settings.lesson.type = LESSON_TAB_TYPES[tab_idx]
	}

	draw_fieldset_legend(app, p, rem, "Lesson options")
	if sati.box(fieldset_cfg(p, rem)) {
		switch app.draft_settings.lesson.type {
		case .Guided:
			draw_explainer(app, p, rem, "Generate typing lessons with random words using the phonetic rules of your language. The key set is expanded dynamically based on your performance. This mode is for the beginners.")
			draw_range_field(app, p, rem, "Target typing speed:", "set_target_speed", &app.draft_settings.lesson.target_speed, 75, 750, 5,
				format_speed_val(app.draft_settings.lesson.target_speed, app.draft_settings.speed_unit))
			_ = keybr_checkbox(app, p, rem, "set_recover_keys", "Enable key recovery", &app.draft_settings.lesson.guided.recover_keys)
			_ = keybr_checkbox(app, p, rem, "set_kb_order", "Unlock keys in keyboard order", &app.draft_settings.lesson.guided.keyboard_order)
			_ = keybr_checkbox(app, p, rem, "set_natural_words", "Use real words instead of generated words", &app.draft_settings.lesson.guided.natural_words)
			rw := f64(app.draft_settings.lesson.repeat_words)
			if draw_range_field(app, p, rem, "Repeat each word:", "set_repeat_words", &rw, 1, 10, 1, fmt.tprintf("%d", int(rw))) {
				app.draft_settings.lesson.repeat_words = int(rw)
			}
			alpha_pct := app.draft_settings.lesson.guided.alphabet_size * 100.0
			if draw_range_field(app, p, rem, "Unlock more letters:", "set_alpha_size", &alpha_pct, 0, 100, 1, fmt.tprintf("%.0f%%", alpha_pct)) {
				app.draft_settings.lesson.guided.alphabet_size = alpha_pct / 100.0
			}
			draw_explainer(app, p, rem, "Manually unlock the remaining letters. Use this option if you want a greater variety of words.")
			has_caps := app.draft_settings.lesson.capitals > 0
			if keybr_checkbox(app, p, rem, "set_capitals", "Enable capital letters", &has_caps) {
				app.draft_settings.lesson.capitals = has_caps ? 0.5 : 0.0
			}
			has_punct := app.draft_settings.lesson.punctuators > 0
			if keybr_checkbox(app, p, rem, "set_punct", "Enable punctuation characters", &has_punct) {
				app.draft_settings.lesson.punctuators = has_punct ? 0.5 : 0.0
			}
			draw_range_field(app, p, rem, "Lesson length:", "set_lesson_len", &app.draft_settings.lesson.length, 0, 1, 0.1, fmt.tprintf("%.0f%%", app.draft_settings.lesson.length * 100.0))

		case .Word_List:
			draw_explainer(app, p, rem, "Generate typing lessons from the list of the most common words of your language. All keys are included by default. This mode is for the pros.")
			wls := f64(app.draft_settings.lesson.word_list.word_list_size)
			if draw_range_field(app, p, rem, "Word list size:", "set_wl_size", &wls, 10, 1000, 10, fmt.tprintf("%d words", int(wls))) {
				app.draft_settings.lesson.word_list.word_list_size = int(wls)
			}
			_ = keybr_checkbox(app, p, rem, "set_long_words", "Long words only", &app.draft_settings.lesson.word_list.long_words_only)
			draw_target_speed_and_mangling(app, p, rem, true, true)

		case .Books:
			draw_explainer(app, p, rem, "Generate typing lessons from the text of a book. All keys are included by default. This mode is for the pros.")
			book_ids := []string{"en-alice-wonderland", "en-frankenstein", "en-pride-prejudice", "en-sherlock-holmes"}
			book_names := []string{"Alice's Adventures in Wonderland", "Frankenstein", "Pride and Prejudice", "The Adventures of Sherlock Holmes"}
			b_idx := 0
			for bid, bi in book_ids {
				if bid == app.draft_settings.lesson.books.book_id {
					b_idx = bi
					break
				}
			}
			if sati.box(field_row_cfg(rem)) {
				draw_field_label(app, p, rem, "Book:")
				if keybr_option_list(app, p, rem, "opt_book_id", book_names, &b_idx, &app.open_option_id, 24.0) {
					app.draft_settings.lesson.books.book_id = book_ids[b_idx]
				}
			}
			pidx := f64(app.draft_settings.lesson.books.paragraph_index)
			if draw_range_field(app, p, rem, "Paragraph:", "set_book_para", &pidx, 0, 1000, 1, fmt.tprintf("%d", int(pidx))) {
				app.draft_settings.lesson.books.paragraph_index = int(pidx)
			}
			_ = keybr_checkbox(app, p, rem, "set_book_letters", "Remove punctuation characters", &app.draft_settings.lesson.books.letters_only)
			_ = keybr_checkbox(app, p, rem, "set_book_lower", "Transform to lowercase", &app.draft_settings.lesson.books.lowercase)
			draw_target_speed_and_mangling(app, p, rem, false, false)

		case .Custom_Text:
			draw_explainer(app, p, rem, "Generate typing lessons from the words of your own custom text. All keys are included by default. This mode is for the pros.")
			ct_borders := []sati.Border{{width = sati.insets(1), color = p.separator}}
			ct_res := sati.text_input(
				&app.custom_text_buf,
				sati.Text_Input_Config{
					box = sati.Box_Config{
						width   = sati.grow(),
						height  = sati.fixed(8.0 * rem),
						padding = sati.insets(0.5 * rem + 1),
						color   = p.primary_d1,
						border  = ct_borders,
					},
					font              = app.font_mono,
					font_size         = u16(max(10.0, 1.0 * rem)),
					line_height       = u16(max(14.0, 1.4 * rem)),
					text_color        = p.text,
					placeholder       = "Enter custom practice text...",
					placeholder_color = p.text_f2,
					caret_color       = p.accent,
					max_bytes         = cfg.CUSTOM_TEXT_MAX_LEN,
					multiline         = true,
					wrap_words        = true,
				},
				sati.id("set_custom_text_input"),
			)
			if ct_res.changed {
				app.draft_settings.lesson.custom_text.content = string(app.custom_text_buf[:])
			}
			_ = keybr_checkbox(app, p, rem, "set_cust_letters", "Remove punctuation characters", &app.draft_settings.lesson.custom_text.letters_only)
			_ = keybr_checkbox(app, p, rem, "set_cust_lower", "Transform to lowercase", &app.draft_settings.lesson.custom_text.lowercase)
			_ = keybr_checkbox(app, p, rem, "set_cust_rand", "Randomize word order", &app.draft_settings.lesson.custom_text.randomize)
			draw_target_speed_and_mangling(app, p, rem, false, false)

		case .Code:
			draw_explainer(app, p, rem, "Practice punctuation characters that are specific to a programming language syntax.")
			draw_range_field(app, p, rem, "Lesson length:", "set_code_len", &app.draft_settings.lesson.length, 0, 1, 0.1, fmt.tprintf("%.0f%%", app.draft_settings.lesson.length * 100.0))

		case .Numbers:
			draw_explainer(app, p, rem, "Practice numbers only.")
			_ = keybr_checkbox(app, p, rem, "set_benford", "Benford's law", &app.draft_settings.lesson.numbers.benford)
			draw_explainer(app, p, rem, "Benford's law is an observation that in many real-life numerical data sets, the leading digit is likely to be small.")
		}

		dg := f64(app.draft_settings.lesson.daily_goal)
		dg_lbl := app.draft_settings.lesson.daily_goal == 0 ? "Not set" : fmt.tprintf("%d min", app.draft_settings.lesson.daily_goal)
		if draw_range_field(app, p, rem, "Daily goal:", "set_daily_goal", &dg, 0, 120, 5, dg_lbl) {
			app.draft_settings.lesson.daily_goal = int(dg)
		}
	}

	// LessonPreview (LessonPreview.tsx: deterministic LCG(123) preview of draft lesson settings)
	draw_fieldset_legend(app, p, rem, "Lesson preview")
	if sati.box(fieldset_cfg(p, rem)) {
		preview_rng := krand.lcg_make(123)
		preview_text := ""
		switch app.draft_settings.lesson.type {
		case .Guided:
			preview_lk := les.guided_update(app.draft_settings.lesson, app.ordered_letters, &app.practice_fold.key_stats)
			preview_text = les.generate_guided_fragment(
				app.draft_settings.lesson, &app.model, app.words, &preview_lk, &preview_rng, context.temp_allocator,
			)
		case .Word_List:
			preview_text = les.generate_word_list_fragment(
				app.draft_settings.lesson, app.draft_settings.keyboard.language, app.words, &preview_rng, context.temp_allocator,
			)
		case .Numbers:
			preview_text = les.generate_numbers_fragment(
				app.draft_settings.lesson.numbers.benford, &preview_rng, context.temp_allocator,
			)
		case .Books, .Custom_Text, .Code:
			preview_text = app.draft_settings.lesson.custom_text.content
			if len(preview_text) == 0 {
				preview_text = "The quick brown fox jumps over the lazy dog."
			}
		}
		preview_ed := ti.text_input_make(preview_text, app.draft_settings.text_input, context.temp_allocator)
		draw_text_area(app, p, rem, 1.4 * rem, &preview_ed, true, true)
	}

	draw_section_header(app, p, rem, "Typing", 1)
	draw_fieldset_legend(app, p, rem, "Typing options")
	if sati.box(fieldset_cfg(p, rem)) {
		draw_explainer(app, p, rem, "These are the typing assists which help you preserve your concentration and keep the flow by automatically correcting your errors.")
		_ = keybr_checkbox(app, p, rem, "set_stop_err", "Stop cursor on error", &app.draft_settings.text_input.stop_on_error)
		_ = keybr_checkbox(app, p, rem, "set_forgive_err", "Forgive errors", &app.draft_settings.text_input.forgive_errors)
		_ = keybr_checkbox(app, p, rem, "set_space_skip", "Space skips words", &app.draft_settings.text_input.space_skips_words)
	}

	draw_fieldset_legend(app, p, rem, "Text appearance")
	if sati.box(fieldset_cfg(p, rem)) {
		// AnimatedText preview (TypingSettings.tsx)
		anim_sample := "The quick brown fox jumps over the lazy dog."
		anim_ed := ti.text_input_make(anim_sample, app.draft_settings.text_input, context.temp_allocator)
		step_n := int(sati.get_frame_time() * 4.0) % len(anim_ed.chars)
		for si in 0 ..< step_n {
			_ = ti.text_input_on_input(&anim_ed, .Append_Char, f64(si) * 200.0, anim_ed.chars[si], 200.0)
		}
		sati.schedule_frame_in(0.25)
		saved_disp := app.settings.text_display
		app.settings.text_display = app.draft_settings.text_display
		draw_text_area(app, p, rem, 1.5 * rem, &anim_ed, true, false)
		app.settings.text_display = saved_disp
		if sati.box(field_row_cfg(rem)) {
			draw_field_label(app, p, rem, "Whitespace:")
			if keybr_radiobox(app, p, rem, "ws_space", "No whitespace", app.draft_settings.text_display.whitespace == .Space) {
				app.draft_settings.text_display.whitespace = .Space
			}
			if keybr_radiobox(app, p, rem, "ws_bar", "Bar whitespace", app.draft_settings.text_display.whitespace == .Bar) {
				app.draft_settings.text_display.whitespace = .Bar
			}
			if keybr_radiobox(app, p, rem, "ws_bullet", "Bullet whitespace", app.draft_settings.text_display.whitespace == .Bullet) {
				app.draft_settings.text_display.whitespace = .Bullet
			}
		}

		if sati.box(field_row_cfg(rem)) {
			draw_field_label(app, p, rem, "Cursor shape:")
			if keybr_radiobox(app, p, rem, "cur_block", "Block cursor", app.draft_settings.text_display.caret_shape == .Block) {
				app.draft_settings.text_display.caret_shape = .Block
			}
			if keybr_radiobox(app, p, rem, "cur_box", "Box cursor", app.draft_settings.text_display.caret_shape == .Box) {
				app.draft_settings.text_display.caret_shape = .Box
			}
			if keybr_radiobox(app, p, rem, "cur_line", "Line cursor", app.draft_settings.text_display.caret_shape == .Line) {
				app.draft_settings.text_display.caret_shape = .Line
			}
			if keybr_radiobox(app, p, rem, "cur_under", "Underline cursor", app.draft_settings.text_display.caret_shape == .Underline) {
				app.draft_settings.text_display.caret_shape = .Underline
			}
		}

		if sati.box(field_row_cfg(rem)) {
			draw_field_label(app, p, rem, "Cursor movement:")
			if keybr_radiobox(app, p, rem, "mov_jump", "Jumping cursor", app.draft_settings.text_display.caret_movement == .Jumping) {
				app.draft_settings.text_display.caret_movement = .Jumping
			}
			if keybr_radiobox(app, p, rem, "mov_smooth", "Smooth cursor", app.draft_settings.text_display.caret_movement == .Smooth) {
				app.draft_settings.text_display.caret_movement = .Smooth
			}
		}
	}

	draw_fieldset_legend(app, p, rem, "Sounds")
	if sati.box(fieldset_cfg(p, rem)) {
		if sati.box(field_row_cfg(rem)) {
			draw_field_label(app, p, rem, "Play sounds:")
			if keybr_radiobox(app, p, rem, "snd_none", "No sounds", app.draft_settings.sound.play_sounds == .None) {
				app.draft_settings.sound.play_sounds = .None
			}
			if keybr_radiobox(app, p, rem, "snd_err", "Error sounds only", app.draft_settings.sound.play_sounds == .Errors_Only) {
				app.draft_settings.sound.play_sounds = .Errors_Only
			}
			if keybr_radiobox(app, p, rem, "snd_keys", "Key sounds only", app.draft_settings.sound.play_sounds == .Keys_Only) {
				app.draft_settings.sound.play_sounds = .Keys_Only
			}
			if keybr_radiobox(app, p, rem, "snd_all", "All sounds", app.draft_settings.sound.play_sounds == .All) {
				app.draft_settings.sound.play_sounds = .All
			}
		}

		vol_pct := f64(int(app.draft_settings.sound.sound_volume * 100.0 + 0.5))
		if draw_range_field(app, p, rem, "Volume:", "set_snd_vol", &vol_pct, 0, 100, 1, fmt.tprintf("%.0f%%", vol_pct)) {
			app.draft_settings.sound.sound_volume = vol_pct / 100.0
		}

		theme_names := []string{"Default", "Mechanical 1", "Mechanical 2", "Typewriter 1", "Typewriter 2"}
		theme_idx := int(app.draft_settings.sound.sound_theme)
		if sati.box(field_row_cfg(rem)) {
			draw_field_label(app, p, rem, "Sound theme:")
			if keybr_option_list(app, p, rem, "opt_snd_theme", theme_names, &theme_idx, &app.open_option_id, 16.0) {
				app.draft_settings.sound.sound_theme = cfg.Sound_Theme(theme_idx)
			}
			test_lbl := app.sound_test_playing ? "Stop" : "Test"
			if keybr_button(app, p, rem, "btn_snd_test", test_lbl, nil, 8.0) {
				app.sound_test_playing = !app.sound_test_playing
				app.sound_test_next_s = sati.get_frame_time()
			}
		}
		if app.sound_test_playing {
			now_s := sati.get_frame_time()
			if now_s >= app.sound_test_next_s {
				sound_player_play_click(&app.sounds, app.draft_settings.sound.sound_theme, app.draft_settings.sound.sound_volume, &app.rng)
				app.sound_test_next_s = now_s + 0.3
			}
			sati.schedule_frame_in(f32(max(0.05, app.sound_test_next_s - now_s)))
		}
	}

	draw_section_header(app, p, rem, "Keyboard", 1)
	draw_fieldset_legend(app, p, rem, "Options")
	if sati.box(fieldset_cfg(p, rem)) {
		layout_names := make([]string, len(kb.Layout_Id), context.temp_allocator)
		for lid in kb.Layout_Id {
			info := kb.layout_info(lid)
			layout_names[int(lid)] = info.id
		}
		lay_idx := int(app.draft_settings.keyboard.layout)
		if sati.box(field_row_cfg(rem)) {
			draw_field_label(app, p, rem, "Layout:")
			if keybr_option_list(app, p, rem, "opt_kb_layout", layout_names, &lay_idx, &app.open_option_id, 24.0) {
				app.draft_settings.keyboard.layout = kb.Layout_Id(lay_idx)
				app.draft_settings.keyboard.language = kb.layout_info(app.draft_settings.keyboard.layout).language
			}
		}

		cur_linfo := kb.layout_info(app.draft_settings.keyboard.layout)
		emu_fwd := app.draft_settings.keyboard.emulation == .Forward
		if keybr_checkbox(app, p, rem, "set_emu_fwd", "Emulate layout", &emu_fwd, !cur_linfo.emulate) {
			app.draft_settings.keyboard.emulation = emu_fwd ? .Forward : .None
		}
		draw_explainer(app, p, rem, "Keyboard emulation ignores the keyboard layout configured in your system and allows you to practice the selected keyboard regardless of how your system is configured. If disabled, this layout cannot be emulated (mainly layouts using dead keys).")

		emu_rev := app.draft_settings.keyboard.emulation == .Reverse
		if keybr_checkbox(app, p, rem, "set_emu_rev", "Keyboard hardware emulates layout", &emu_rev, !cur_linfo.emulate) {
			app.draft_settings.keyboard.emulation = emu_rev ? .Reverse : .None
		}
		draw_explainer(app, p, rem, "Use this option if you have a hardware layout switcher on your keyboard, and you see that incorrect keys are highlighted on the virtual keyboard.")
	}

	draw_fieldset_legend(app, p, rem, "Preview")
	if sati.box(fieldset_cfg(p, rem)) {
		// Live KeyboardPreview matching KeyboardSettings.tsx
		preview_kb := kb.keyboard_make(app.draft_settings.keyboard.layout, app.draft_settings.keyboard.geometry, context.temp_allocator)
		sample_letters := "asdfjkl;"
		sample_idx := int(sati.get_frame_time()) % len(sample_letters)
		next_preview_r := rune(sample_letters[sample_idx])
		if app.draft_settings.keyboard.pointers {
			sati.schedule_frame_in(1.0)
		}
		kb_center := sati.Box_Config{
			width     = sati.grow(),
			alignment = {x = .Center, y = .Center},
			padding   = {top = 0.5 * rem, bottom = 0.75 * rem},
		}
		if sati.box(kb_center) {
			draw_virtual_keyboard(
				app,
				&preview_kb,
				p,
				15.0 * rem,
				app.draft_settings.keyboard.colors,
				true,
				app.draft_settings.keyboard.pointers,
				&app.depressed_keys,
				next_preview_r,
				1.0,
				nil,
				"settings_kb_preview",
			)
		}

		geom_idx := 0
		for g, gi in GEOMETRY_OPTS {
			if g == app.draft_settings.keyboard.geometry {
				geom_idx = gi
				break
			}
		}
		if sati.box(field_row_cfg(rem)) {
			draw_field_label(app, p, rem, "Geometry:")
			if keybr_option_list(app, p, rem, "opt_kb_geom", GEOMETRY_OPT_NAMES[:], &geom_idx, &app.open_option_id, 18.0) {
				app.draft_settings.keyboard.geometry = GEOMETRY_OPTS[geom_idx]
			}
		}

		zone_names := []string{"Standard", "Symmetric"}
		zone_idx := int(app.draft_settings.keyboard.zones)
		if sati.box(field_row_cfg(rem)) {
			draw_field_label(app, p, rem, "Zones:")
			if keybr_option_list(app, p, rem, "opt_kb_zones", zone_names, &zone_idx, &app.open_option_id, 18.0) {
				app.draft_settings.keyboard.zones = cfg.Zone_Mod(zone_idx)
			}
		}

		_ = keybr_checkbox(app, p, rem, "set_kb_colors", "Colored keys", &app.draft_settings.keyboard.colors)
		draw_explainer(app, p, rem, "Show color coding of the keyboard zones. Use this option to learn which finger to use to press a key.")
		_ = keybr_checkbox(app, p, rem, "set_kb_pointers", "Highlight keys", &app.draft_settings.keyboard.pointers)
		draw_explainer(app, p, rem, "Highlight a key that must be pressed next. Use this option to quickly find the position of a key if you don't know the keyboard layout well.")
	}

	draw_section_header(app, p, rem, "Miscellaneous", 1)
	draw_fieldset_legend(app, p, rem, "Interface options")
	if sati.box(fieldset_cfg(p, rem)) {
		unit_names := []string{"Words per minute (WPM)", "Characters per minute (CPM)", "Words per second (WPS)", "Characters per second (CPS)"}
		unit_idx := int(app.draft_settings.speed_unit)
		if sati.box(field_row_cfg(rem)) {
			draw_field_label(app, p, rem, "Measure typing speed in:")
			if keybr_option_list(app, p, rem, "opt_speed_unit", unit_names, &unit_idx, &app.open_option_id, 22.0) {
				app.draft_settings.speed_unit = cfg.Speed_Unit(unit_idx)
			}
		}
		draw_explainer(app, p, rem, "For the purpose of typing measurement, each word is standardized to be five characters or keystrokes in English, including spaces and punctuation.")
		_ = keybr_checkbox(app, p, rem, "set_disable_blurs", "Disable background blurs (use transparency instead)", &app.draft_settings.disable_blurs)
		draw_explainer(app, p, rem, "Replaces frosted-glass Gaussian backdrop blurs with lightweight semi-transparent panels.")
	}

	draw_fieldset_legend(app, p, rem, "Desktop integration")
	if sati.box(fieldset_cfg(p, rem)) {
		installed := desktop_entry_is_installed()
		if sati.box(field_row_cfg(rem)) {
			draw_field_label(app, p, rem, "App launcher:")
			status_lbl := installed ? "Installed in application menu" : "Not installed"
			ui_text(status_lbl, app.font_ui, 0.95 * rem, installed ? p.value_more : p.text_f1)
			if sati.box(sati.Box_Config{width = sati.grow()}) {}
			if installed {
				if keybr_button(app, p, rem, "btn_desktop_remove", "Remove from Launcher", .Delete_Forever, 18.0) {
					ok, msg := desktop_entry_remove()
					app_push_message_toast(app, ok ? .Info : .Error, msg)
				}
			} else {
				if keybr_button(app, p, rem, "btn_desktop_install", "Add to Launcher", .Check_Circle, 16.0) {
					ok, msg := desktop_entry_install()
					app_push_message_toast(app, ok ? .Info : .Error, msg)
				}
			}
		}
		draw_explainer(app, p, rem, "Creates or removes a ~/.local/share/applications/keybr.desktop entry and icon so Keybr appears in your desktop application launcher.")
	}

	ftr := sati.Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.grow(),
		padding          = {top = 2.0 * rem, bottom = 1.0 * rem},
		alignment        = {x = .Start, y = .Center},
	}
	if sati.box(ftr) {
		if keybr_button(app, p, rem, "btn_settings_reset", "Reset", .Delete_Forever, 16.0) {
			app.draft_settings = cfg.settings_default()
		}
		if sati.box(sati.Box_Config{width = sati.grow()}) {}
		if keybr_button(app, p, rem, "btn_settings_done", "Done", .Check_Circle, 16.0) {
			kb_changed := app.draft_settings.keyboard.layout != app.settings.keyboard.layout ||
			              app.draft_settings.keyboard.language != app.settings.keyboard.language ||
			              app.draft_settings.keyboard.geometry != app.settings.keyboard.geometry ||
			              app.draft_settings.keyboard.zones != app.settings.keyboard.zones
			app.settings = app.draft_settings
			cfg.settings_validate(&app.settings)
			if store.settings_save(app.paths.settings_path, app.settings) != .None {
				app_push_message_toast(app, .Error, "Failed to save settings to disk.")
			}
			if kb_changed {
				app_init_language_and_history(app)
			} else {
				app_save_settings_and_refresh(app)
			}
			app.active_page = .Practice
		}
	}
	}
}

field_row_cfg :: proc(rem: f32) -> sati.Box_Config {
	return sati.Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.grow(),
		child_gap        = 1.0 * rem,
		alignment        = {x = .Start, y = .Center},
	}
}

draw_field_label :: proc(app: ^App, p: Palette, rem: f32, label: string) {
	lcfg := sati.Box_Config{width = sati.fit(10.0 * rem)}
	if sati.box(lcfg) {
		ui_text(label, app.font_ui, 1.0 * rem, p.text)
	}
}

draw_range_field :: proc(
	app: ^App,
	p: Palette,
	rem: f32,
	label, id_str: string,
	val: ^f64,
	min_v, max_v, step: f64,
	val_str: string,
) -> bool {
	changed := false
	if sati.box(field_row_cfg(rem)) {
		draw_field_label(app, p, rem, label)
		changed = keybr_range(p, rem, id_str, val, min_v, max_v, step, 16.0)
		ui_text(val_str, app.font_mono, 1.0 * rem, p.value_color)
	}
	return changed
}

// ============================================================================
// 2. ProfilePage
// ============================================================================

draw_profile_screen :: proc(app: ^App, p: Palette, rem: f32) {
	if sati.box(screen_container_cfg(rem), sati.id("profile_screen")) {

	unit := app.settings.speed_unit

	draw_section_header(app, p, rem, "All Time Statistics", 2)
	draw_summary_row(app, p, rem, app.practice_fold.all_time, unit)

	draw_section_header(app, p, rem, "Statistics for Today", 2)
	draw_summary_row(app, p, rem, app.practice_fold.today, unit)

	draw_section_header(app, p, rem, "Accuracy Streaks", 2)
	draw_streak_list(app, p, rem)

	draw_section_header(app, p, rem, "Typing Speed", 2)
	draw_speed_chart(app, p, rem)

	draw_section_header(app, p, rem, "Key Typing Speed", 2)
	draw_key_speed_bars(app, p, rem)

	draw_section_header(app, p, rem, "Key Frequency Histogram", 2)
	draw_key_frequency_histogram(app, p, rem)

	draw_section_header(app, p, rem, "Key Frequency Heatmap", 2)
	draw_key_frequency_heatmap(app, p, rem)

	draw_section_header(app, p, rem, "Practice Calendar", 2)
	draw_calendar_section(app, p, rem)

	// Poll active native Import / Export file dialogs
	if app.import_dialog != 0 {
		if dlg_res, finished := sati.poll_file_dialog(app.import_dialog, context.temp_allocator); finished {
			app.import_dialog = 0
			if dlg_res.status == .Accepted && len(dlg_res.paths) > 0 {
				raw, rerr := os.read_entire_file(dlg_res.paths[0], context.temp_allocator)
				if rerr == nil {
					if imported, ok := hist.results_from_json(raw, context.temp_allocator); ok {
						existing := make([dynamic]res.Result, context.temp_allocator)
						_ = store.history_stream_read(app.paths.history_path, &existing, proc(r: ^res.Result, ud: rawptr) {
							arr := (^[dynamic]res.Result)(ud)
							append(arr, r^)
						})
						merged := hist.merge_results(existing[:], imported, context.temp_allocator)
						if store.history_write_all(app.paths.history_path, merged) == .None {
							app_init_language_and_history(app)
							msg := fmt.aprintf("Imported %d lessons (total %d).", len(imported), len(merged), allocator = virtual.arena_allocator(&app.arena))
							app.profile_status_msg = msg
							app_push_message_toast(app, .Info, msg)
						} else {
							app.profile_status_msg = "Failed to save imported history."
							app_push_message_toast(app, .Error, "Failed to write history file.")
						}
					} else {
						app.profile_status_msg = "Failed to parse JSON file."
						app_push_message_toast(app, .Error, "Invalid or corrupt typing-data.json file.")
					}
				} else {
					app.profile_status_msg = "Failed to read selected file."
					app_push_message_toast(app, .Error, "Failed to read selected file.")
				}
			}
		}
	}
	if app.export_dialog != 0 {
		if dlg_res, finished := sati.poll_file_dialog(app.export_dialog, context.temp_allocator); finished {
			app.export_dialog = 0
			if dlg_res.status == .Accepted && len(dlg_res.paths) > 0 {
				results_arr := make([dynamic]res.Result, context.temp_allocator)
				_ = store.history_stream_read(app.paths.history_path, &results_arr, proc(r: ^res.Result, ud: rawptr) {
					arr := (^[dynamic]res.Result)(ud)
					append(arr, r^)
				})
				if json_bytes, jerr := hist.results_to_json(results_arr[:], context.temp_allocator); jerr == nil {
					if os.write_entire_file(dlg_res.paths[0], json_bytes) == nil {
						msg := fmt.aprintf("Exported %d lessons.", len(results_arr), allocator = virtual.arena_allocator(&app.arena))
						app.profile_status_msg = msg
						app_push_message_toast(app, .Info, msg)
					} else {
						app.profile_status_msg = "Failed to write export file."
						app_push_message_toast(app, .Error, "Failed to write export JSON file.")
					}
				} else {
					app.profile_status_msg = "Failed to serialize history."
					app_push_message_toast(app, .Error, "Failed to serialize typing data.")
				}
			}
		}
	}

	ftr := sati.Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.grow(),
		padding          = {top = 2.0 * rem},
		child_gap        = 1.0 * rem,
	}
	if sati.box(ftr) {
		if keybr_button(app, p, rem, "btn_prof_import", "Import data", .Check_Circle, 14.0) {
			app.import_dialog = sati.open_file_dialog({title = "Import keybr typing-data.json"})
		}
		if keybr_button(app, p, rem, "btn_prof_download", "Export data", .Download, 14.0) {
			app.export_dialog = sati.save_file_dialog({title = "Export keybr typing-data.json", default_location = "typing-data.json"})
		}
		if sati.box(sati.Box_Config{width = sati.grow()}) {}
		if keybr_button(app, p, rem, "btn_prof_reset", "Reset statistics", .Delete_Forever, 16.0) {
			_ = os.remove(app.paths.history_path)
			app_init_language_and_history(app)
			app.profile_status_msg = "Statistics reset."
		}
	}
	if len(app.profile_status_msg) > 0 {
		ui_text(app.profile_status_msg, app.font_ui, 0.95 * rem, p.text_f1)
	}
	}
}

draw_summary_row :: proc(app: ^App, p: Palette, rem: f32, s: res.Summary_Stats, unit: cfg.Speed_Unit) {
	rcfg := sati.Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.grow(),
		child_gap        = 1.0 * rem,
	}
	if sati.box(rcfg) {
		total_sec := int(s.total_time / 1000)
		mins := total_sec / 60
		secs := total_sec % 60
		draw_stat_box(app, p, rem, "Time", fmt.tprintf("%d:%02d", mins, secs))
		draw_stat_box(app, p, rem, "Lessons", fmt.tprintf("%d", s.count))
		draw_stat_box(app, p, rem, "Top speed", s.speed.max > 0 ? format_speed_val(s.speed.max, unit) : "N/A")
		draw_stat_box(app, p, rem, "Average speed", s.speed.avg > 0 ? format_speed_val(s.speed.avg, unit) : "N/A")
		draw_stat_box(app, p, rem, "Top accuracy", s.accuracy.max > 0 ? fmt.tprintf("%.1f%%", s.accuracy.max * 100.0) : "N/A")
		draw_stat_box(app, p, rem, "Average accuracy", s.accuracy.avg > 0 ? fmt.tprintf("%.1f%%", s.accuracy.avg * 100.0) : "N/A")
	}
}

draw_stat_box :: proc(app: ^App, p: Palette, rem: f32, name, val: string) {
	borders := []sati.Border{{width = sati.insets(1), color = p.separator}}
	bcfg := sati.Box_Config{
		layout_direction = .TopToBottom,
		width            = sati.grow(),
		padding          = sati.insets(rem + 1),
		alignment        = {x = .Center, y = .Center},
		child_gap        = 0.25 * rem,
		border           = borders,
	}
	if sati.box(bcfg) {
		ui_text(fmt.tprintf("%s:", name), app.font_ui, 1.0 * rem, p.name_color)
		ui_text(val, app.font_mono, 2.0 * rem, p.value_color)
	}
}

Speed_Chart_Data :: struct {
	app:        ^App,
	p:          Palette,
	smoothness: f64,
}

draw_speed_chart :: proc(app: ^App, p: Palette, rem: f32) {
	if app.profile_smoothness <= 0 {
		app.profile_smoothness = 0.5
	}
	// Smoothness slider + legend row
	ctrl_row := sati.Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.grow(),
		child_gap        = 1.0 * rem,
		alignment        = {x = .Start, y = .Center},
	}
	if sati.box(ctrl_row) {
		ui_text("Smoothness:", app.font_ui, 0.95 * rem, p.name_color)
		_ = keybr_range(p, rem, "prof_smooth", &app.profile_smoothness, 0.1, 0.95, 0.05, 12.0)
		ui_text(fmt.tprintf("%.0f%%", app.profile_smoothness * 100.0), app.font_mono, 0.9 * rem, p.value_color)
		if sati.box(sati.Box_Config{width = sati.grow()}) {}
		draw_chart_legend_dot(app, p, rem, p.chart_speed, "Speed")
		draw_chart_legend_dot(app, p, rem, p.chart_accuracy, "Accuracy")
		draw_chart_legend_dot(app, p, rem, p.chart_threshold, "Target")
	}

	borders := []sati.Border{{width = sati.insets(1), color = p.chart_frame}}
	ccfg := sati.Box_Config{
		width  = sati.grow(),
		height = sati.fixed(18.0 * rem),
		border = borders,
	}
	if sati.box(ccfg) {
		sati.draw_custom(paint_speed_chart, Speed_Chart_Data{app = app, p = p, smoothness = app.profile_smoothness})
	}
}

draw_chart_legend_dot :: proc(app: ^App, p: Palette, rem: f32, col: sati.RGBA, label: string) {
	lcfg := sati.Box_Config{
		layout_direction = .LeftToRight,
		child_gap        = 0.35 * rem,
		alignment        = {x = .Start, y = .Center},
	}
	if sati.box(lcfg) {
		if sati.box(sati.Box_Config{width = sati.fixed(0.75 * rem), height = sati.fixed(0.75 * rem), color = col}) {}
		ui_text(label, app.font_ui, 0.9 * rem, p.text_f1)
	}
}

paint_speed_chart :: proc(canvas: ^sati.Paint_Canvas, bounds: sati.Bounds, raw_data: rawptr) {
	d := (^Speed_Chart_Data)(raw_data)^
	ser := &d.app.practice_fold.speed_series
	n := ser.bucket_count
	pad := f32(16)
	iw := bounds.width - pad * 2
	ih := bounds.height - pad * 2
	if iw <= 1 || ih <= 1 do return

	// 5x5 grid lines matching SpeedChart.tsx
	grid_col := with_alpha(d.p.chart_frame, 0.45)
	for g in 1 ..< 5 {
		t := f32(g) / 5.0
		gx := pad + t * iw
		gy := pad + t * ih
		sati.paint_canvas_line(canvas, {pad, gy}, {pad + iw, gy}, grid_col, 1.0)
		sati.paint_canvas_line(canvas, {gx, pad}, {gx, pad + ih}, grid_col, 1.0)
	}

	if n < 2 do return

	target_cpm := d.app.settings.lesson.target_speed
	max_spd := max(target_cpm * 1.1, 100.0)
	for i in 0 ..< n {
		b := ser.buckets[i]
		spd := b.count > 0 ? f64(b.speed_sum) / f64(b.count) : 0
		if spd > max_spd do max_spd = spd
	}

	// Target speed threshold line
	if target_cpm > 0 && target_cpm <= max_spd {
		ty := pad + ih * (1.0 - f32(target_cpm / max_spd))
		sati.paint_canvas_line(canvas, {pad, ty}, {pad + iw, ty}, with_alpha(d.p.chart_threshold, 0.7), 1.5)
	}

	// Exponential smoothing factor alpha = 1 - smoothness (matching SpeedChart.tsx)
	alpha := clamp(1.0 - d.smoothness, 0.05, 1.0)
	sm_spd := f64(0)
	sm_acc := f64(0)
	sum_x, sum_y, sum_xx, sum_xy := f64(0), f64(0), f64(0), f64(0)

	prev_spd: [2]f32
	prev_acc: [2]f32
	for i in 0 ..< n {
		b := ser.buckets[i]
		raw_spd := b.count > 0 ? f64(b.speed_sum) / f64(b.count) : 0
		raw_acc := b.count > 0 ? f64(b.accuracy_sum) / f64(b.count) : 0
		if i == 0 {
			sm_spd = raw_spd
			sm_acc = raw_acc
		} else {
			sm_spd = alpha * raw_spd + (1.0 - alpha) * sm_spd
			sm_acc = alpha * raw_acc + (1.0 - alpha) * sm_acc
		}
		xi := f64(i)
		sum_x += xi
		sum_y += sm_spd
		sum_xx += xi * xi
		sum_xy += xi * sm_spd

		x := pad + (f32(i) / f32(n - 1)) * iw
		y_spd := pad + ih * (1.0 - f32(clamp(sm_spd / max_spd, 0, 1)))
		y_acc := pad + ih * (1.0 - f32(clamp(sm_acc, 0, 1)))
		cur_spd := [2]f32{x, y_spd}
		cur_acc := [2]f32{x, y_acc}
		if i > 0 {
			sati.paint_canvas_line(canvas, prev_acc, cur_acc, with_alpha(d.p.chart_accuracy, 0.8), 1.5)
			sati.paint_canvas_line(canvas, prev_spd, cur_spd, with_alpha(d.p.chart_speed, 0.85), 1.75)
		}
		prev_spd = cur_spd
		prev_acc = cur_acc
	}

	// Linear regression trendline on Speed (SpeedChart.tsx linearRegression)
	fn := f64(n)
	denom := fn * sum_xx - sum_x * sum_x
	if abs(denom) > 1e-9 {
		slope := (fn * sum_xy - sum_x * sum_y) / denom
		intercept := (sum_y - slope * sum_x) / fn
		y0_val := intercept
		y1_val := intercept + slope * f64(n - 1)
		p0 := [2]f32{pad, pad + ih * (1.0 - f32(clamp(y0_val / max_spd, 0, 1)))}
		p1 := [2]f32{pad + iw, pad + ih * (1.0 - f32(clamp(y1_val / max_spd, 0, 1)))}
		sati.paint_canvas_line(canvas, p0, p1, d.p.chart_speed, 2.5)
	}
}

draw_key_speed_bars :: proc(app: ^App, p: Palette, rem: f32) {
	borders := []sati.Border{{width = sati.insets(1), color = p.chart_frame}}
	bcfg := sati.Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.grow(),
		height           = sati.fixed(12.0 * rem),
		child_gap        = 2,
		alignment        = {x = .Start, y = .End},
		padding          = {left = rem + 1, right = rem + 1, top = rem + 1, bottom = 0.5 * rem + 1},
		border           = borders,
	}
	if sati.box(bcfg) {
		max_cpm := f64(max(app.settings.lesson.target_speed, 175.0))
		for i in 0 ..< sa.len(app.lesson_keys.keys) {
			lk := app.lesson_keys.keys.data[i]
			if lk.has_time {
				cpm := res.time_to_speed(lk.time_to_type)
				if cpm > max_cpm do max_cpm = cpm
			}
		}
		for i in 0 ..< sa.len(app.lesson_keys.keys) {
			lk := app.lesson_keys.keys.data[i]
			col_cfg := sati.Box_Config{
				layout_direction = .TopToBottom,
				width            = sati.grow(),
				alignment        = {x = .Center, y = .End},
				child_gap        = 2,
			}
			if sati.box(col_cfg) {
				if lk.has_time {
					cpm := res.time_to_speed(lk.time_to_type)
					h := f32(clamp(cpm / max_cpm, 0.05, 1.0)) * 8.5 * rem
					if sati.box(sati.Box_Config{
						width  = sati.grow(),
						height = sati.fixed(h),
						color  = confidence_color(p, lk.confidence),
					}) {}
				}
				buf, nb := utf8.encode_rune(lk.letter.code_point)
				ui_text(string(buf[:nb]), app.font_mono, 0.9 * rem, p.text)
			}
		}
	}
}

// KeyFrequencyHistogram.tsx: 3 stacked bands (Hits, Misses, Miss-to-Hit Ratio) + letter ticks.
draw_key_frequency_histogram :: proc(app: ^App, p: Palette, rem: f32) {
	n := sa.len(app.lesson_keys.keys)
	if n == 0 do return

	hits := make([]f64, n, context.temp_allocator)
	misses := make([]f64, n, context.temp_allocator)
	ratios := make([]f64, n, context.temp_allocator)
	max_h, max_m, max_r := f64(1), f64(1), f64(0.01)

	for i in 0 ..< n {
		cp := app.lesson_keys.keys.data[i].letter.code_point
		if entry, ok := res.key_stats_map_get(&app.practice_fold.key_stats, cp); ok {
			h := f64(entry.total_hits)
			m := f64(entry.total_misses)
			r := (h > 0 && m > 0) ? (m / h) : 0
			hits[i] = h
			misses[i] = m
			ratios[i] = r
			if h > max_h do max_h = h
			if m > max_m do max_m = m
			if r > max_r do max_r = r
		}
	}

	leg := sati.Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.grow(),
		child_gap        = 1.0 * rem,
		alignment        = {x = .End, y = .Center},
	}
	if sati.box(leg) {
		draw_chart_legend_dot(app, p, rem, p.chart_hist_h, "Hits")
		draw_chart_legend_dot(app, p, rem, p.chart_hist_m, "Misses")
		draw_chart_legend_dot(app, p, rem, p.chart_hist_r, "Miss/Hit Ratio")
	}

	draw_hist_band :: proc(app: ^App, p: Palette, rem: f32, vals: []f64, max_v: f64, col: sati.RGBA, show_labels: bool) {
		borders := []sati.Border{{width = sati.insets(1), color = p.chart_frame}}
		band_h := show_labels ? 6.5 * rem : 5.2 * rem
		bcfg := sati.Box_Config{
			layout_direction = .LeftToRight,
			width            = sati.grow(),
			height           = sati.fixed(band_h),
			child_gap        = 2,
			alignment        = {x = .Start, y = .End},
			padding          = {left = rem + 1, right = rem + 1, top = 0.5 * rem + 1, bottom = 0.35 * rem + 1},
			border           = borders,
		}
		if sati.box(bcfg) {
			for v, i in vals {
				col_cfg := sati.Box_Config{
					layout_direction = .TopToBottom,
					width            = sati.grow(),
					alignment        = {x = .Center, y = .End},
					child_gap        = 2,
				}
				if sati.box(col_cfg) {
					if v > 0 {
						bh := f32(clamp(v / max_v, 0.04, 1.0)) * 4.0 * rem
						if sati.box(sati.Box_Config{width = sati.grow(), height = sati.fixed(bh), color = col}) {}
					}
					if show_labels {
						buf, nb := utf8.encode_rune(app.lesson_keys.keys.data[i].letter.code_point)
						ui_text(string(buf[:nb]), app.font_mono, 0.85 * rem, p.text)
					}
				}
			}
		}
	}

	wrap := sati.Box_Config{
		layout_direction = .TopToBottom,
		width            = sati.grow(),
		child_gap        = 0.5 * rem,
	}
	if sati.box(wrap) {
		draw_hist_band(app, p, rem, hits, max_h, p.chart_hist_h, false)
		draw_hist_band(app, p, rem, misses, max_m, p.chart_hist_m, false)
		draw_hist_band(app, p, rem, ratios, max_r, p.chart_hist_r, true)
	}
}

// KeyFrequencyHeatmap.tsx: VirtualKeyboard with all-time Hit (blue) & Miss (red) semicircles.
draw_key_frequency_heatmap :: proc(app: ^App, p: Palette, rem: f32) {
	ov: Last_Lesson_Overlay
	ov.valid = true
	for i in 0 ..< sa.len(app.lesson_keys.keys) {
		cp := app.lesson_keys.keys.data[i].letter.code_point
		if entry, ok := res.key_stats_map_get(&app.practice_fold.key_stats, cp); ok {
			if combo, cok := kb.keyboard_get_combo(&app.keyboard, cp); cok {
				si := cap_index_for_key(combo.key, app.keyboard.geometry)
				if si >= 0 {
					ov.hits[si] += f32(entry.total_hits)
					ov.misses[si] += f32(entry.total_misses)
				}
			}
		}
	}
	kwrap := sati.Box_Config{
		width     = sati.grow(),
		alignment = {x = .Center, y = .Center},
	}
	if sati.box(kwrap) {
		draw_virtual_keyboard(
			app,
			&app.keyboard,
			p,
			15.0 * rem,
			false,
			true,
			false,
			nil,
			0,
			0,
			&ov,
			"profile_heatmap_kb",
		)
	}
}

// Practice Calendar (last 12 weeks x 7 days grid colored by --effort-color intensity + Less..More legend)
draw_calendar_section :: proc(app: ^App, p: Palette, rem: f32) {
	WEEKS :: 12
	today := app.practice_fold.today_day_index
	start_day := today - i32(WEEKS * 7 - 1)
	max_ms := u64(30 * 60_000)
	for _, ds in app.practice_fold.days {
		if ds.summary.total_time > max_ms do max_ms = ds.summary.total_time
	}

	borders := []sati.Border{{width = sati.insets(1), color = p.separator}}
	outer := sati.Box_Config{
		layout_direction = .TopToBottom,
		padding          = sati.insets(rem + 1),
		child_gap        = 0.75 * rem,
		border           = borders,
	}
	if sati.box(outer) {
		hovered_day := i32(-1)
		sel_border := []sati.Border{{width = sati.insets(1), color = p.accent}}
		grid := sati.Box_Config{
			layout_direction = .LeftToRight,
			child_gap        = 3,
		}
		if sati.box(grid) {
			for w in 0 ..< WEEKS {
				col := sati.Box_Config{
					layout_direction = .TopToBottom,
					child_gap        = 3,
				}
				if sati.box(col) {
					for d in 0 ..< 7 {
						day_idx := start_day + i32(w * 7 + d)
						cell_col := p.primary_l1
						if ds, ok := app.practice_fold.days[day_idx]; ok && ds.summary.total_time > 0 {
							alpha := f32(clamp(f64(ds.summary.total_time) / f64(max_ms), 0.2, 1.0))
							cell_col = with_alpha(p.effort, alpha)
						}
						ccfg := sati.Box_Config{
							width  = sati.fixed(1.2 * rem),
							height = sati.fixed(1.2 * rem),
							color  = cell_col,
						}
						if app.cal_selected_day == int(day_idx) {
							ccfg.border = sel_border
						}
						if sati.box(ccfg, sati.id(fmt.tprintf("cal_d_%d_%d", w, d))) {
							ci := sati.interact(config = {pointer_only = true})
							if ci.hovered {
								hovered_day = day_idx
								sati.set_cursor(.Pointer)
							}
							if ci.activated {
								app.cal_selected_day = int(day_idx)
							}
						}
					}
				}
			}
		}

		// Day detail bar (hovered day takes precedence over clicked day)
		detail_day := hovered_day >= 0 ? hovered_day : i32(app.cal_selected_day)
		if detail_day >= 0 {
			days_ago := today - detail_day
			day_lbl := days_ago == 0 ? "Today" : (days_ago == 1 ? "Yesterday" : fmt.tprintf("%d days ago", days_ago))
			if ds, ok := app.practice_fold.days[detail_day]; ok && ds.summary.count > 0 {
				mins := f64(ds.summary.total_time) / 60_000.0
				msg := fmt.tprintf(
					"%s: %d lessons, avg %s, %.1f min",
					day_lbl,
					ds.summary.count,
					format_speed_val(ds.summary.speed.avg, app.settings.speed_unit),
					mins,
				)
				ui_text(msg, app.font_mono, 0.9 * rem, p.text)
			} else {
				ui_text(fmt.tprintf("%s: No lessons recorded.", day_lbl), app.font_ui, 0.9 * rem, p.text_f1)
			}
		}

		// Effort legend: Less [][][][][] More
		leg := sati.Box_Config{
			layout_direction = .LeftToRight,
			child_gap        = 4,
			alignment        = {x = .End, y = .Center},
		}
		if sati.box(leg) {
			ui_text("Less", app.font_ui, 0.85 * rem, p.text_f1)
			swatches := [5]f32{0.0, 0.25, 0.5, 0.75, 1.0}
			for a in swatches {
				sc := a == 0 ? p.primary_l1 : with_alpha(p.effort, a)
				if sati.box(sati.Box_Config{width = sati.fixed(1.0 * rem), height = sati.fixed(1.0 * rem), color = sc}) {}
			}
			ui_text("More", app.font_ui, 0.85 * rem, p.text_f1)
		}
	}
}

// ============================================================================
// 3. TypingTestPage
// ============================================================================

draw_typing_test_screen :: proc(app: ^App, p: Palette, rem: f32) {
	if sati.box(screen_container_cfg(rem), sati.id("typing_test_screen")) {

	tb := sati.Box_Config{
		layout_direction = .LeftToRight,
		width            = sati.grow(),
		alignment        = {x = .Center, y = .Center},
		child_gap        = 0.5 * rem,
	}
	if sati.box(tb) {
		durs := [4]struct{ label: string, ms: f64 }{
			{"15s", 15_000}, {"30s", 30_000}, {"60s", 60_000}, {"120s", 120_000},
		}
		for d, idx in durs {
			if idx > 0 {
				ui_text("|", app.font_ui, 1.0 * rem, p.text_f2)
			}
			active := app.test_duration_ms == d.ms
			b := sati.Box_Config{
				padding = {left = 0.5 * rem, right = 0.5 * rem, top = 0.25 * rem, bottom = 0.25 * rem},
			}
			if sati.box(b, sati.id(fmt.tprintf("tt_dur_%d", idx))) {
				inter := sati.interact()
				if inter.hovered do sati.set_cursor(.Pointer)
				if inter.activated {
					app.test_duration_ms = d.ms
					app_start_typing_test(app)
					app.is_focused = true
				}
				ui_text(d.label, active ? app.font_ui_bold : app.font_ui, 1.1 * rem, active ? p.text : p.text_f2)
			}
		}
	}

	if !app.test_ready {
		app_start_typing_test(app)
	}

	if app.typing_test.finished {
		st := ti.make_stats(app.typing_test.editor.steps[:])
		unit := app.settings.speed_unit
		draw_section_header(app, p, rem, "Typing Test Results", 1)
		rcfg := sati.Box_Config{
			layout_direction = .LeftToRight,
			width            = sati.grow(),
			alignment        = {x = .Center, y = .Center},
			child_gap        = 1.5 * rem,
		}
		if sati.box(rcfg) {
			draw_stat_box(app, p, rem, "Speed", format_speed_val(st.speed, unit))
			draw_stat_box(app, p, rem, "Accuracy", fmt.tprintf("%.2f%%", st.accuracy * 100.0))
			draw_stat_box(app, p, rem, "Characters", fmt.tprintf("%d", st.length))
			draw_stat_box(app, p, rem, "Errors", fmt.tprintf("%d", st.errors))
		}
		bwrap := sati.Box_Config{
			layout_direction = .LeftToRight,
			width            = sati.grow(),
			alignment        = {x = .Center, y = .Center},
			child_gap        = 1.0 * rem,
			padding          = {top = 1.5 * rem},
		}
		if sati.box(bwrap) {
			if len(app.typing_test.editor.steps) > 0 {
				rlbl := app.replay_playing ? "Stop replay" : "Replay"
				if keybr_button(app, p, rem, "btn_replay_test", rlbl, nil, 14.0) {
					app.replay_playing = !app.replay_playing
					app.replay_start_s = sati.get_frame_time()
					app.replay_cursor = 0
				}
			}
			if keybr_button(app, p, rem, "btn_next_test", "Next test", .Skip_Next, 14.0) {
				app_start_typing_test(app)
				app.is_focused = true
			}
		}

		if app.replay_playing && len(app.typing_test.editor.steps) > 0 {
			steps := app.typing_test.editor.steps[:]
			base_ts := steps[0].time_stamp
			elapsed_ms := (sati.get_frame_time() - app.replay_start_s) * 1000.0
			cur_n := 0
			for s in steps {
				if s.time_stamp - base_ts <= elapsed_ms {
					cur_n += 1
				} else {
					break
				}
			}
			app.replay_cursor = cur_n
			if cur_n < len(steps) {
				next_wait_s := f32(max(0.016, ((steps[cur_n].time_stamp - base_ts) - elapsed_ms) / 1000.0))
				sati.schedule_frame_in(next_wait_s)
			} else {
				app.replay_playing = false
			}

			// Build replay snapshot Text_Input up to cur_n steps
			rep_text := utf8.runes_to_string(app.typing_test.editor.chars, context.temp_allocator)
			rep_ed := ti.text_input_make(rep_text, app.settings.text_input, context.temp_allocator)
			for si in 0 ..< min(cur_n, len(steps)) {
				st_item := steps[si]
				_ = ti.text_input_on_input(&rep_ed, .Append_Char, st_item.time_stamp, st_item.code_point, st_item.time_to_type)
			}
			draw_text_area(app, p, rem, 1.6 * rem, &rep_ed, true, false)
		}
	} else {
		if sati.box(sati.Box_Config{layout_direction = .TopToBottom, width = sati.grow()}, sati.id("test_text_wrap")) {
			inter := sati.interact(config = {pointer_only = true})
			if !app.is_focused {
				if inter.hovered do sati.set_cursor(.Pointer)
				if inter.activated do app.is_focused = true
			}
			draw_text_area(app, p, rem, 2.0 * rem, &app.typing_test.editor, app.is_focused, false)
		}
	}
	}
}

// ============================================================================
// 4. LayoutsPage (Layout Efficiency Comparison)
// ============================================================================

draw_layouts_screen :: proc(app: ^App, p: Palette, rem: f32) {
	if sati.box(screen_container_cfg(rem), sati.id("layouts_screen")) {

	draw_section_header(app, p, rem, "Keyboard Layouts", 1)
	ui_text_wrap(
		"These charts visualize the efficiency of different keyboard layouts. The circles show relative key frequencies from the language's phonetic model.",
		app.font_ui, 1.0 * rem, p.text, 1.5 * rem,
	)

	lang_names := make([]string, len(lang.Language_Id), context.temp_allocator)
	for lid in lang.Language_Id {
		lang_names[int(lid)] = fmt.tprintf("%v", lid)
	}
	l_idx := int(app.layouts_page_lang)
	if sati.box(field_row_cfg(rem)) {
		draw_field_label(app, p, rem, "Language:")
		if keybr_option_list(app, p, rem, "opt_layouts_lang", lang_names, &l_idx, &app.open_option_id, 20.0) {
			app.layouts_page_lang = lang.Language_Id(l_idx)
		}
	}

	model, merr := phon.model_load_embedded(app.layouts_page_lang, context.temp_allocator)
	for lid in kb.Layout_Id {
		info := kb.layout_info(lid)
		if info.language != app.layouts_page_lang do continue

		draw_section_header(app, p, rem, info.id, 2)
		k := kb.keyboard_make(lid, .ANSI_101, context.temp_allocator)
		freqs: [KB_SHAPES_MAX]f32
		if merr == .None {
			for li in 0 ..< sa.len(model.letters) {
				lt := model.letters.data[li]
				if combo, ok := kb.keyboard_get_combo(&k, lt.code_point); ok {
					si := cap_index_for_key(combo.key)
					if si >= 0 {
						freqs[si] += f32(lt.f)
					}
				}
			}
		}
		kwrap := sati.Box_Config{
			width     = sati.grow(),
			alignment = {x = .Center, y = .Center},
		}
		if sati.box(kwrap) {
			draw_virtual_keyboard(
				app, &k, p, 14.0 * rem,
				false, false, false, nil, 0, 0, nil,
				fmt.tprintf("layout_cmp_%d", int(lid)),
				true, &freqs,
			)
		}
	}
	}
}

// ============================================================================
// 5. HelpPage & AccountPage
// ============================================================================

draw_help_screen :: proc(app: ^App, p: Palette, rem: f32) {
	if sati.box(screen_container_cfg(rem), sati.id("help_screen")) {

	draw_section_header(app, p, rem, "Learn to type faster", 1)
	draw_section_header(app, p, rem, "Touch typing", 2)
	ui_text_wrap(
		"This application helps you learn touch typing — typing through muscle memory without looking at the keyboard. Place your index fingers on the F and J homing bumps.",
		app.font_ui, 1.0 * rem, p.text, 1.5 * rem,
	)

	draw_section_header(app, p, rem, "The teaching method", 2)
	ui_text_wrap(
		"1. The algorithm starts with the 6 most frequent letters in your language and generates pronounceable words using phonetic rules.\n2. As you type, per-letter speed is measured and smoothed. The slowest key becomes your focus letter and appears in every word.\n3. Once all included letters reach your target speed (confidence >= 1.0), the next letter unlocks automatically.",
		app.font_ui, 1.0 * rem, p.text, 1.5 * rem,
	)

	draw_section_header(app, p, rem, "Keyboard shortcuts", 2)
	ui_text_wrap(
		"Enter: Focus text area / start typing.\nEscape or Ctrl+Left: Reset current lesson.\nCtrl+Right: Skip to next lesson.\nHover any letter tile in All keys for 300ms to inspect detailed speed metrics.",
		app.font_ui, 1.0 * rem, p.text, 1.5 * rem,
	)

	draw_section_header(app, p, rem, "Keyboard zones and finger placement", 2)
	kwrap := sati.Box_Config{
		width     = sati.grow(),
		alignment = {x = .Center, y = .Center},
	}
	if sati.box(kwrap) {
		draw_virtual_keyboard(app, &app.keyboard, p, 15.0 * rem, true, false, false, nil, 0, 0, nil, "help_kb")
	}
	}
}

draw_account_screen :: proc(app: ^App, p: Palette, rem: f32) {
	if sati.box(screen_container_cfg(rem), sati.id("account_screen")) {

	draw_section_header(app, p, rem, "Account", 1)
	ui_text_wrap(
		"Sign in with Google to automatically sync your typing progress to your private Google Drive appDataFolder across machines. Without an account, all progress is stored locally.",
		app.font_ui, 1.0 * rem, p.text, 1.5 * rem,
	)

	draw_fieldset_legend(app, p, rem, "Local storage")
	if sati.box(fieldset_cfg(p, rem)) {
		ui_text(fmt.tprintf("History file: %s", app.paths.history_path), app.font_mono, 0.95 * rem, p.text_f1)
		ui_text(fmt.tprintf("Settings file: %s", app.paths.settings_path), app.font_mono, 0.95 * rem, p.text_f1)
	}

	draw_fieldset_legend(app, p, rem, "Google Drive Sync")
	if sati.box(fieldset_cfg(p, rem)) {
		if app.signed_in {
			ui_text("Signed in with Google. Progress syncs automatically to Google Drive appDataFolder.", app.font_ui, 1.0 * rem, p.value_more)
			if keybr_button(app, p, rem, "btn_sign_out", "Sign out", .Exit_To_App, 14.0) {
				app.signed_in = false
				app.sync_session.token = {}
				_ = os.remove(app.google_token_path)
				app.sync_status_msg = "Signed out."
			}
		} else {
			ui_text_wrap(
				fmt.tprintf("Place your Google Cloud Desktop OAuth JSON at:\n%s\nThen click Sign in with Google to authorize in your browser.", app.google_client_path),
				app.font_ui, 0.95 * rem, p.text_f1, 1.4 * rem,
			)
			if keybr_button(app, p, rem, "btn_google_signin", "Sign in with Google", .Check_Circle, 18.0) {
				alloc := virtual.arena_allocator(&app.arena)
				client, cerr := gsync.load_client_config(app.google_client_path, alloc)
				if cerr != .None {
					app.sync_status_msg = fmt.tprintf("Missing or invalid %s", app.google_client_path)
				} else {
					app.sync_session.client = client
					now_s := i64(time.to_unix_nanoseconds(time.now()) / 1_000_000_000)
					serr := gsync.loopback_oauth_sign_in(&app.sync_session, now_s, alloc)
					if serr == .None {
						app.signed_in = true
						_ = gsync.save_token_file(app.google_token_path, app.sync_session.token)
						_, _ = gsync.sync_load(&app.sync_session, now_s, context.temp_allocator)
						app_init_language_and_history(app)
						app.sync_status_msg = "Signed in and synced!"
					} else {
						app.sync_status_msg = fmt.tprintf("Sign-in failed: %v", serr)
					}
				}
			}
		}
		if len(app.sync_status_msg) > 0 {
			ui_text(app.sync_status_msg, app.font_ui, 0.95 * rem, p.text)
		}
	}
	}
}
