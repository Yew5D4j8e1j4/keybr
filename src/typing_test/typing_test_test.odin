package keybr_typing_test

import "core:mem/virtual"
import "core:testing"
import cfg "keybr:settings"
import ti "keybr:textinput"

@(test)
test_typing_test_and_replay :: proc(t: ^testing.T) {
	arena: virtual.Arena
	_ = virtual.arena_init_growing(&arena)
	defer virtual.arena_destroy(&arena)
	alloc := virtual.arena_allocator(&arena)

	s := cfg.settings_default().text_input
	tt := typing_test_make("hello world", 60_000, s, alloc)

	ts: f64 = 5000
	for r in "hello world" {
		fb := typing_test_on_input(&tt, .Append_Char, ts, r, 150)
		testing.expect_value(t, fb, ti.Feedback.Succeeded)
		ts += 150
	}
	testing.expect(t, tt.finished)
	testing.expect_value(t, len(tt.replay), 11)

	st := typing_test_stats(&tt)
	testing.expect_value(t, st.length, u32(11))
	testing.expect_value(t, st.errors, u32(0))

	// Replay halfway (t = 600ms -> 5 events: offsets 0, 150, 300, 450, 600).
	replay_ed := ti.text_input_make("hello world", s, alloc)
	applied := replay_until(tt.replay[:], 600, &replay_ed)
	testing.expect_value(t, applied, 5)
	testing.expect_value(t, ti.text_input_pos(&replay_ed), 5)
}
