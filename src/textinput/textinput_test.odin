package keybr_textinput

import sa "core:container/small_array"
import "core:mem"
import "core:testing"
import cfg "keybr:settings"

@(test)
test_perfect_typing_and_stats :: proc(t: ^testing.T) {
	buf: [4096]byte
	arena: mem.Arena
	mem.arena_init(&arena, buf[:])
	alloc := mem.arena_allocator(&arena)

	ti := text_input_make("hello", cfg.Text_Input_Settings{
		stop_on_error     = true,
		forgive_errors    = true,
		space_skips_words = false,
	}, alloc)

	ts: f64 = 1000
	for r in "hello" {
		fb := text_input_append_char(&ti, ts, r, 200)
		testing.expect_value(t, fb, Feedback.Succeeded)
		ts += 200
	}
	testing.expect(t, text_input_completed(&ti))

	st := make_stats(ti.steps[:])
	testing.expect_value(t, st.length, u32(5))
	testing.expect_value(t, st.time_ms, u32(800))
	testing.expect_value(t, st.errors, u32(0))
	testing.expect_value(t, st.accuracy, 1.0)
	// First step ('h') excluded from histogram -> 'e', 'l', 'o' = 3 distinct chars.
	testing.expect_value(t, histogram_complexity(st.histogram), 3)
	testing.expect(t, histogram_validate(st.histogram))
	sl, ok_l := histogram_get(st.histogram, 'l')
	testing.expect(t, ok_l)
	testing.expect_value(t, sl.hit_count, u32(2))
	testing.expect_value(t, sl.time_to_type, u32(200))
}

@(test)
test_replaced_and_skipped_recovery :: proc(t: ^testing.T) {
	buf: [4096]byte
	arena: mem.Arena
	mem.arena_init(&arena, buf[:])
	alloc := mem.arena_allocator(&arena)

	// Replaced character: text="abcd", type="xbcd" -> recovers at 'd' with 'a' marked typo.
	ti := text_input_make("abcd", cfg.Text_Input_Settings{
		stop_on_error     = true,
		forgive_errors    = true,
		space_skips_words = false,
	}, alloc)
	testing.expect_value(t, text_input_append_char(&ti, 100, 'x', 100), Feedback.Failed)
	testing.expect_value(t, text_input_append_char(&ti, 200, 'b', 100), Feedback.Failed)
	testing.expect_value(t, text_input_append_char(&ti, 300, 'c', 100), Feedback.Failed)
	testing.expect_value(t, text_input_append_char(&ti, 400, 'd', 100), Feedback.Recovered)
	testing.expect(t, text_input_completed(&ti))
	testing.expect_value(t, count_errors(ti.steps[:]), u32(1))
	testing.expect_value(t, ti.steps[0].code_point, rune('a'))
	testing.expect_value(t, ti.steps[0].typo, true)

	// Skipped character: text="abcd", type="bcd" -> recovers at 'd' with 'a' marked typo.
	text_input_reset(&ti)
	testing.expect_value(t, text_input_append_char(&ti, 100, 'b', 100), Feedback.Failed)
	testing.expect_value(t, text_input_append_char(&ti, 200, 'c', 100), Feedback.Failed)
	testing.expect_value(t, text_input_append_char(&ti, 300, 'd', 100), Feedback.Recovered)
	testing.expect(t, text_input_completed(&ti))
	testing.expect_value(t, count_errors(ti.steps[:]), u32(1))
}

@(test)
test_stop_on_error_off_and_clear_char :: proc(t: ^testing.T) {
	buf: [4096]byte
	arena: mem.Arena
	mem.arena_init(&arena, buf[:])
	alloc := mem.arena_allocator(&arena)

	ti := text_input_make("ab", cfg.Text_Input_Settings{
		stop_on_error     = false,
		forgive_errors    = false,
		space_skips_words = false,
	}, alloc)

	testing.expect_value(t, text_input_append_char(&ti, 100, 'x', 100), Feedback.Failed)
	testing.expect_value(t, sa.len(ti.garbage), 1)
	// Cannot accept 'a' while garbage is non-empty when forgive_errors=false.
	testing.expect_value(t, text_input_append_char(&ti, 200, 'a', 100), Feedback.Failed)
	testing.expect_value(t, sa.len(ti.garbage), 2)
	// Clear both garbage chars then type 'a'.
	testing.expect_value(t, text_input_clear_char(&ti), Feedback.Succeeded)
	testing.expect_value(t, text_input_clear_char(&ti), Feedback.Succeeded)
	testing.expect_value(t, text_input_append_char(&ti, 300, 'a', 100), Feedback.Recovered)
	testing.expect_value(t, ti.steps[0].typo, true)
}

@(test)
test_space_skips_word :: proc(t: ^testing.T) {
	buf: [4096]byte
	arena: mem.Arena
	mem.arena_init(&arena, buf[:])
	alloc := mem.arena_allocator(&arena)

	ti := text_input_make("abc def", cfg.Text_Input_Settings{
		stop_on_error     = true,
		forgive_errors    = false,
		space_skips_words = true,
	}, alloc)

	testing.expect_value(t, text_input_append_char(&ti, 100, 'a', 100), Feedback.Succeeded)
	testing.expect_value(t, text_input_append_char(&ti, 200, ' ', 100), Feedback.Recovered)
	// Should have skipped 'b', 'c' (typos) and ' ' (not typo) -> now at 'd' (pos 4).
	testing.expect_value(t, text_input_pos(&ti), 4)
	testing.expect_value(t, count_errors(ti.steps[:]), u32(2))
}
