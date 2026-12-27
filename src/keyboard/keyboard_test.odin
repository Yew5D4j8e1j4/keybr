package keybr_keyboard

import "core:mem"
import "core:testing"
import lang "keybr:language"

@(test)
test_layout_lookup :: proc(t: ^testing.T) {
	en_us, ok1 := layout_from_id("en-us")
	testing.expect(t, ok1)
	testing.expect_value(t, en_us, Layout_Id.EN_US)
	testing.expect_value(t, layout_info(en_us).xid, u8(0x10))
	testing.expect_value(t, layout_info(en_us).family, "qwerty")
	testing.expect_value(t, layout_info(en_us).language, lang.Language_Id.EN)

	by_xid, ok2 := layout_from_xid(0x18)
	testing.expect(t, ok2)
	testing.expect_value(t, by_xid, Layout_Id.EN_DVORAK)
}

@(test)
test_en_us_keyboard_combos_and_zones :: proc(t: ^testing.T) {
	buf: [64 * 1024]byte
	arena: mem.Arena
	mem.arena_init(&arena, buf[:])
	alloc := mem.arena_allocator(&arena)

	kb := keyboard_make(.EN_US, .ANSI_101, alloc)

	// Lowercase 'a' -> KeyA, no modifier, home row weight 1.
	ca, oka := keyboard_get_combo(&kb, 'a')
	testing.expect(t, oka)
	testing.expect_value(t, ca.key, Key_Id.KeyA)
	testing.expect_value(t, ca.modifier, MOD_NONE)
	testing.expect_value(t, ca.complexity, u8(1))
	testing.expect_value(t, keyboard_code_point_weight(&kb, 'a'), 1)

	// Uppercase 'A' -> KeyA + Shift, complexity 2.
	cA, okA := keyboard_get_combo(&kb, 'A')
	testing.expect(t, okA)
	testing.expect_value(t, cA.key, Key_Id.KeyA)
	testing.expect_value(t, cA.modifier, MOD_SHIFT)
	testing.expect_value(t, cA.complexity, u8(2))

	// Top row 'q' -> weight 2.
	testing.expect_value(t, keyboard_code_point_weight(&kb, 'q'), 2)

	// Bottom row 'z' -> weight 1000.
	testing.expect_value(t, keyboard_code_point_weight(&kb, 'z'), 1000)

	// Filter to home row only without shift.
	home_cps := keyboard_code_points(&kb, Zone_Filter{
		zones        = {.Home},
		include_dead = false,
		include_shift = false,
		include_alt  = false,
	}, alloc)
	testing.expect(t, len(home_cps) >= 9)
}

@(test)
test_dead_key_combos_on_de_de :: proc(t: ^testing.T) {
	buf: [64 * 1024]byte
	arena: mem.Arena
	mem.arena_init(&arena, buf[:])
	alloc := mem.arena_allocator(&arena)

	kb := keyboard_make(.DE_DE, .ISO_102, alloc)
	// German layout has dead acute accent combining with 'a' -> 'á' (0x00e1).
	c, ok := keyboard_get_combo(&kb, 0x00e1)
	testing.expect(t, ok)
	testing.expect(t, c.has_prefix)
	testing.expect_value(t, c.key, Key_Id.KeyA)
}

@(test)
test_ngrams :: proc(t: ^testing.T) {
	buf: [4096]byte
	arena: mem.Arena
	mem.arena_init(&arena, buf[:])
	alloc := mem.arena_allocator(&arena)

	alpha := []rune{'a', 'b', 'c'}
	ng1 := ngram1_make(alpha, alloc)
	testing.expect(t, ngram1_add(&ng1, 'a', 1))
	testing.expect(t, ngram1_add(&ng1, 'b', 3))
	ngram1_normalize(&ng1)
	va, _ := ngram1_get(ng1, 'a')
	vb, _ := ngram1_get(ng1, 'b')
	testing.expect_value(t, va, 0.25)
	testing.expect_value(t, vb, 0.75)
}

@(test)
test_filter_text :: proc(t: ^testing.T) {
	buf: [64 * 1024]byte
	arena: mem.Arena
	mem.arena_init(&arena, buf[:])
	alloc := mem.arena_allocator(&arena)

	kb := keyboard_make(.EN_US, .ANSI_101, alloc)
	cps := keyboard_code_points(&kb, ZONE_FILTER_ALL, alloc)

	// Expands Café -> Cafe, ellipsis … -> ..., collapses whitespace, preserves curly quote when ' is allowed.
	out := filter_text("  Café…   \t  “hi”\n\nworld  ", cps, alloc)
	testing.expect_value(t, out, "Cafe... “hi”\nworld")
}
