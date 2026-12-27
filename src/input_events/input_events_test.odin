package keybr_input_events

import "core:mem"
import "core:testing"
import kb "keybr:keyboard"
import cfg "keybr:settings"

@(test)
test_time_to_type_simple_and_modifiers :: proc(t: ^testing.T) {
	ttt: Time_To_Type
	// First character at t=1000.
	_ = time_to_type_measure(&ttt, 1000)

	// Plain key at t=1200 -> 200ms.
	testing.expect_value(t, time_to_type_measure(&ttt, 1200), 200.0)

	// Shift + AltGraph + KeyA at t=1500 -> 300ms / (2 + 1) = 100ms.
	time_to_type_add(&ttt, Key_Event{kind = .Key_Down, time_stamp = 1300, code = .ShiftLeft, key_kind = .Shift})
	time_to_type_add(&ttt, Key_Event{kind = .Key_Down, time_stamp = 1400, code = .AltRight, key_kind = .Alt_Graph})
	testing.expect_value(t, time_to_type_measure(&ttt, 1500), 100.0)

	// Dead key pressed at t=1600, released at t=1650 -> resets origin to 1600.
	time_to_type_add(&ttt, Key_Event{kind = .Key_Down, time_stamp = 1600, code = .BracketLeft, key_kind = .Dead})
	time_to_type_add(&ttt, Key_Event{kind = .Key_Up, time_stamp = 1650, code = .BracketLeft, key_kind = .Dead})
	testing.expect_value(t, time_to_type_measure(&ttt, 1800), 200.0)
}

@(test)
test_forward_and_reverse_emulation :: proc(t: ^testing.T) {
	buf: [64 * 1024]byte
	arena: mem.Arena
	mem.arena_init(&arena, buf[:])
	alloc := mem.arena_allocator(&arena)

	// Dvorak layout: physical KeyS produces 'o', physical KeyD produces 'e'.
	dvorak := kb.keyboard_make(.EN_DVORAK, .ANSI_101, alloc)

	ev := Key_Event{kind = .Key_Down, time_stamp = 100, code = .KeyD, code_point = 'd'}
	mapped, cp := emulate_event(cfg.Emulation.Forward, &dvorak, ev)
	testing.expect_value(t, cp, rune('e'))
	testing.expect_value(t, mapped.code_point, rune('e'))

	// Reverse emulation: OS sends 'e' on physical KeyE -> repairs physical code to KeyD.
	ev_rev := Key_Event{kind = .Key_Down, time_stamp = 100, code = .KeyE, code_point = 'e'}
	rev_mapped, rev_cp := emulate_event(cfg.Emulation.Reverse, &dvorak, ev_rev)
	testing.expect_value(t, rev_cp, rune('e'))
	testing.expect_value(t, rev_mapped.code, kb.Key_Id.KeyD)
}
