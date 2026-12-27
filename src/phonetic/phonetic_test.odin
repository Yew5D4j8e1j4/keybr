package keybr_phonetic

import sa "core:container/small_array"
import "core:mem/virtual"
import "core:testing"
import lang "keybr:language"
import krand "keybr:rand"

@(test)
test_load_english_model_and_generate :: proc(t: ^testing.T) {
	arena: virtual.Arena
	arena_err := virtual.arena_init_growing(&arena)
	testing.expect_value(t, arena_err, virtual.Allocator_Error.None)
	defer virtual.arena_destroy(&arena)
	alloc := virtual.arena_allocator(&arena)

	model, err := model_load_embedded(.EN, alloc)
	testing.expect_value(t, err, Model_Error.None)
	testing.expect_value(t, model.table.order, 4)
	testing.expect_value(t, sa.len(model.letters), 26)

	// Verify letters sorted by frequency start with 'e', 't', 'a' / 'n' / 'i' / 'o' / 'r' / 's'.
	letters_copy: [26]Letter
	copy(letters_copy[:], sa.slice(&model.letters))
	letters_sort_by_frequency(letters_copy[:])
	testing.expect_value(t, letters_copy[0].code_point, rune('e'))

	// Generate 20 deterministic words using only the top 6 letters with focus on letters_copy[5].
	allowed := [6]rune{
		letters_copy[0].code_point,
		letters_copy[1].code_point,
		letters_copy[2].code_point,
		letters_copy[3].code_point,
		letters_copy[4].code_point,
		letters_copy[5].code_point,
	}
	filter := Filter{
		allowed = allowed[:],
		focused = allowed[5],
	}

	rng := krand.lcg_make(42)
	word_buf: [64]byte
	for _ in 0 ..< 20 {
		w := model_next_word_buf(&model, filter, &rng, word_buf[:])
		testing.expect(t, len(w) >= 1)
		has_focus := false
		for r in w {
			testing.expect(t, filter_includes(filter, r))
			if r == filter.focused {
				has_focus = true
			}
		}
		testing.expect(t, has_focus)
		free_all(context.temp_allocator)
	}
}

@(test)
test_all_embedded_models_validate :: proc(t: ^testing.T) {
	arena: virtual.Arena
	arena_err := virtual.arena_init_growing(&arena)
	testing.expect_value(t, arena_err, virtual.Allocator_Error.None)
	defer virtual.arena_destroy(&arena)
	alloc := virtual.arena_allocator(&arena)

	for l in lang.Language_Id {
		tbl, err := table_load(RAW_MODELS[l], alloc)
		testing.expect_value(t, err, Model_Error.None)
		testing.expect(t, tbl.order >= 2)
		testing.expect(t, sa.len(tbl.alphabet) >= 2)
		virtual.arena_free_all(&arena)
	}
}

@(test)
test_invalid_signature :: proc(t: ^testing.T) {
	_, err := table_load([]byte{1, 2, 3, 4, 5, 6, 7, 8, 9})
	testing.expect_value(t, err, Model_Error.Invalid_Signature)
}
