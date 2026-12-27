package keybr_settings

import "core:mem/virtual"
import "core:testing"
import kb "keybr:keyboard"
import lang "keybr:language"

@(test)
test_defaults_and_validation :: proc(t: ^testing.T) {
	s := settings_default()
	testing.expect_value(t, s.lesson.type, Lesson_Type.Guided)
	testing.expect_value(t, s.lesson.target_speed, 175.0)
	testing.expect_value(t, s.lesson.daily_goal, 30)
	testing.expect_value(t, s.lesson.repeat_words, 1)
	testing.expect_value(t, s.text_input.stop_on_error, true)
	testing.expect_value(t, s.text_input.forgive_errors, true)
	testing.expect_value(t, s.text_input.space_skips_words, false)
	testing.expect_value(t, s.keyboard.language, lang.Language_Id.EN)
	testing.expect_value(t, s.keyboard.layout, kb.Layout_Id.EN_US)

	// Out-of-range values clamp properly.
	s.lesson.target_speed = 9999
	s.lesson.repeat_words = 0
	s.lesson.daily_goal = 500
	s.lesson.word_list.word_list_size = 5
	settings_validate(&s)
	testing.expect_value(t, s.lesson.target_speed, 750.0)
	testing.expect_value(t, s.lesson.repeat_words, 1)
	testing.expect_value(t, s.lesson.daily_goal, 120)
	testing.expect_value(t, s.lesson.word_list.word_list_size, 10)
}

@(test)
test_json_roundtrip :: proc(t: ^testing.T) {
	arena: virtual.Arena
	_ = virtual.arena_init_growing(&arena)
	defer virtual.arena_destroy(&arena)
	alloc := virtual.arena_allocator(&arena)

	orig := settings_default()
	orig.lesson.target_speed = 250.0
	orig.lesson.repeat_words = 3
	orig.keyboard.layout = .EN_DVORAK
	orig.text_input.stop_on_error = false

	raw, merr := settings_to_json(orig, alloc)
	testing.expect_value(t, merr, nil)

	decoded, uerr := settings_from_json(raw, alloc)
	testing.expect_value(t, uerr, nil)
	testing.expect_value(t, decoded.lesson.target_speed, 250.0)
	testing.expect_value(t, decoded.lesson.repeat_words, 3)
	testing.expect_value(t, decoded.keyboard.layout, kb.Layout_Id.EN_DVORAK)
	testing.expect_value(t, decoded.text_input.stop_on_error, false)
	testing.expect_value(t, decoded.lesson.daily_goal, 30)
}
