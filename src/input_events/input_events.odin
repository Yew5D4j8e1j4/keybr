package keybr_input_events

// Platform-independent keyboard event normalization, modifier tracking,
// modifier/dead-key-aware Time_To_Type measurement, and forward/reverse
// keyboard layout emulation.
// Ported from packages/keybr-textinput-events in idiomatic Odin (zero allocs).

import sa "core:container/small_array"
import kb "keybr:keyboard"
import cfg "keybr:settings"

Modifier :: enum u8 {
	Caps_Lock,
	Num_Lock,
	Control,
	Shift,
	Alt,
	Alt_Graph,
	Meta,
}

Modifier_Set :: bit_set[Modifier; u8]

Key_Kind :: enum u8 {
	Normal,
	Shift,
	Alt,
	Alt_Graph,
	Dead,
}

Event_Kind :: enum u8 {
	Key_Down,
	Key_Up,
}

Key_Event :: struct {
	kind:       Event_Kind,
	time_stamp: f64, // milliseconds
	code:       kb.Key_Id,
	key_kind:   Key_Kind,
	code_point: rune, // 0 if non-character key
	modifiers:  Modifier_Set,
}

@(require_results)
is_text_input :: proc "contextless" (mods: Modifier_Set) -> bool {
	return (mods & {.Control, .Alt, .Meta}) == {}
}

@(require_results)
to_key_modifier :: proc "contextless" (mods: Modifier_Set) -> kb.Key_Modifier {
	m: kb.Key_Modifier
	if .Shift in mods {
		m += {.Shift}
	}
	if .Alt_Graph in mods {
		m += {.Alt}
	}
	return m
}

Tracked_Key :: struct {
	code:       kb.Key_Id,
	key_kind:   Key_Kind,
	time_stamp: f64,
}

// Modifier/dead-key-aware keystroke timing measurement matching upstream TimeToType.
// ZII-friendly, zero heap allocations.
Time_To_Type :: struct {
	down:       sa.Small_Array(16, Tracked_Key),
	time_stamp: f64,
}

time_to_type_add :: proc "contextless" (ttt: ^Time_To_Type, ev: Key_Event) {
	if ev.code == .None {
		return
	}
	switch ev.kind {
	case .Key_Down:
		if ev.key_kind == .Shift || ev.key_kind == .Alt || ev.key_kind == .Alt_Graph || ev.key_kind == .Dead {
			// Update existing slot or append.
			for i in 0 ..< sa.len(ttt.down) {
				if ttt.down.data[i].code == ev.code {
					ttt.down.data[i] = Tracked_Key{ev.code, ev.key_kind, ev.time_stamp}
					return
				}
			}
			if sa.len(ttt.down) < 16 {
				sa.push_back(&ttt.down, Tracked_Key{ev.code, ev.key_kind, ev.time_stamp})
			}
		}
	case .Key_Up:
		for i in 0 ..< sa.len(ttt.down) {
			if ttt.down.data[i].code == ev.code {
				if ttt.down.data[i].key_kind == .Dead {
					ttt.time_stamp = ttt.down.data[i].time_stamp
				}
				// Swap-remove without requiring context.
				last := sa.len(ttt.down) - 1
				ttt.down.data[i] = ttt.down.data[last]
				ttt.down.len = last
				return
			}
		}
	}
}

@(require_results)
time_to_type_measure :: proc "contextless" (ttt: ^Time_To_Type, time_stamp: f64) -> f64 {
	size := sa.len(ttt.down)
	sa.clear(&ttt.down)
	duration := time_stamp - ttt.time_stamp
	ttt.time_stamp = time_stamp
	return duration / f64(size + 1)
}

// Forward emulation: translates a physical key `code` + modifiers into the
// target layout's code point (ignoring OS character mapping).
@(require_results)
emulate_forward :: proc "contextless" (
	layout: kb.Layout_Id,
	ev: Key_Event,
) -> (mapped: Key_Event, code_point: rune) {
	mapped = ev
	bindings := kb.layout_bindings(layout)
	mod := to_key_modifier(ev.modifiers)
	slot_idx := 0
	if mod == kb.MOD_SHIFT {
		slot_idx = 1
	} else if mod == kb.MOD_ALT {
		slot_idx = 2
	} else if mod == kb.MOD_SHIFT_ALT {
		slot_idx = 3
	}
	for b in bindings {
		if b.key == ev.code {
			slot := b.slots[slot_idx]
			if slot.kind == .Code_Point {
				code_point = slot.code_point
				mapped.code_point = code_point
			}
			break
		}
	}
	return mapped, code_point
}

// Reverse emulation: repairs physical key `code` from the OS-provided character
// code point (for hardware-emulated custom layouts).
@(require_results)
emulate_reverse :: proc(keyboard: ^kb.Keyboard, ev: Key_Event) -> Key_Event {
	mapped := ev
	if ev.code_point != 0 {
		if combo, ok := kb.keyboard_get_combo(keyboard, ev.code_point); ok {
			mapped.code = combo.key
		}
	}
	return mapped
}

// Applies the configured emulation mode if the layout supports emulation.
@(require_results)
emulate_event :: proc(
	mode: cfg.Emulation,
	keyboard: ^kb.Keyboard,
	ev: Key_Event,
) -> (mapped: Key_Event, emitted_cp: rune) {
	info := kb.layout_info(keyboard.layout)
	if !info.emulate || mode == .None {
		return ev, ev.code_point
	}
	switch mode {
	case .None:
		return ev, ev.code_point
	case .Forward:
		return emulate_forward(keyboard.layout, ev)
	case .Reverse:
		m := emulate_reverse(keyboard, ev)
		return m, m.code_point
	}
	return ev, ev.code_point
}
