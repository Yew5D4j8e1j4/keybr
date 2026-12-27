package keybr_lesson

import sa "core:container/small_array"
import "core:mem/virtual"
import "core:testing"
import kb "keybr:keyboard"
import lang "keybr:language"
import phon "keybr:phonetic"
import krand "keybr:rand"
import res "keybr:result"
import cfg "keybr:settings"
import ti "keybr:textinput"

@(test)
test_guided_unlocking_and_focus :: proc(t: ^testing.T) {
	arena: virtual.Arena
	_ = virtual.arena_init_growing(&arena)
	defer virtual.arena_destroy(&arena)
	alloc := virtual.arena_allocator(&arena)

	model, err := phon.model_load_embedded(.EN, alloc)
	testing.expect_value(t, err, phon.Model_Error.None)

	letters_buf: [res.KEY_STATS_MAX]phon.Letter
	ordered := ordered_letters_by_frequency(&model, &letters_buf)

	s := cfg.settings_default().lesson
	kmap := res.key_stats_map_make(ordered)

	// Fresh user: first 6 letters included, first one focused.
	lk0 := guided_update(s, ordered, &kmap)
	inc0 := 0
	for i in 0 ..< sa.len(lk0.keys) {
		if lk0.keys.data[i].is_included {
			inc0 += 1
		}
	}
	testing.expect_value(t, inc0, 6)
	testing.expect(t, lk0.keys.data[0].is_focused)

	// Push all 6 letters above target speed (175 CPM -> <= 342ms per key).
	samples: [6]ti.Sample
	for i in 0 ..< 6 {
		samples[i] = ti.Sample{
			code_point   = ordered[i].code_point,
			hit_count    = 10,
			miss_count   = 0,
			time_to_type = 200, // 300 CPM > 175 CPM
		}
	}
	r := res.result_make(.EN_US, .Generated, 1000, 60, 12_000, 0, ti.histogram_from_samples(samples[:]))
	res.key_stats_map_append(&kmap, &r)

	// Now 7th letter unlocks and becomes the focused key!
	lk1 := guided_update(s, ordered, &kmap)
	inc1 := 0
	for i in 0 ..< sa.len(lk1.keys) {
		if lk1.keys.data[i].is_included {
			inc1 += 1
		}
	}
	testing.expect_value(t, inc1, 7)
	testing.expect(t, lk1.keys.data[6].is_included)
	testing.expect(t, lk1.keys.data[6].is_focused)

	// Generate a Guided fragment with real English words + phonetic fallback.
	words_buf: [lang.WORD_LIST_MAX]string
	words, ok_w := lang.load_words_into(.EN, words_buf[:])
	testing.expect(t, ok_w)
	rng := krand.lcg_make(7)
	frag := generate_guided_fragment(s, &model, words, &lk1, &rng, alloc)
	testing.expect(t, len(frag) >= 100)
	free_all(context.temp_allocator)
}

@(test)
test_learning_rate_curve_fit :: proc(t: ^testing.T) {
	// 14 samples improving smoothly from 500ms down to 370ms (matching upstream LearningRate.example).
	samples: [14]res.Key_Sample
	for i in 0 ..< 14 {
		tt := 500 - u32(i * 10)
		samples[i] = res.Key_Sample{
			index                 = u32(i),
			time_stamp            = 978350400000 + u64(i) * 60000,
			hit_count             = 30,
			miss_count            = 0,
			time_to_type          = tt,
			filtered_time_to_type = f64(tt),
		}
	}
	lr := compute_learning_rate(samples[:], 175.0)
	testing.expect(t, lr.valid)
	testing.expect(t, lr.certainty > 0.99)
	testing.expect(t, lr.rate_cpm > 0)
	testing.expect(t, lr.has_remaining)
	testing.expect(t, lr.remaining_lessons >= 1 && lr.remaining_lessons <= 50)
}

@(test)
test_numbers_fragment :: proc(t: ^testing.T) {
	arena: virtual.Arena
	_ = virtual.arena_init_growing(&arena)
	defer virtual.arena_destroy(&arena)

	rng := krand.lcg_make(123)
	frag := generate_numbers_fragment(true, &rng, virtual.arena_allocator(&arena))
	testing.expect(t, len(frag) >= 50)
}

@(test)
test_mangling_keyboard_order_and_custom_text :: proc(t: ^testing.T) {
	arena: virtual.Arena
	_ = virtual.arena_init_growing(&arena)
	defer virtual.arena_destroy(&arena)
	alloc := virtual.arena_allocator(&arena)

	kb_en := kb.keyboard_make(.EN_US, .ANSI_101, alloc)
	model, err := phon.model_load_embedded(.EN, alloc)
	testing.expect_value(t, err, phon.Model_Error.None)

	// Keyboard order puts home-row letters before top-row and bottom-row letters.
	letters_buf: [res.KEY_STATS_MAX]phon.Letter
	by_kb := ordered_letters_by_keyboard(&model, &kb_en, &letters_buf)
	testing.expect_value(t, kb.keyboard_code_point_weight(&kb_en, by_kb[0].code_point), 1)
	testing.expect_value(t, kb.keyboard_code_point_weight(&kb_en, by_kb[len(by_kb) - 1].code_point), 1000)

	// Mangling with capitals=1.0 and punctuators=1.0 capitalizes and punctuates.
	rng := krand.lcg_make(5)
	puncts := phon.PUNCTUATOR_LETTERS
	mangled := mangle_word("hello", "world", .EN, puncts[:], 1.0, 1.0, &rng, alloc)
	testing.expect(t, len(mangled) > len("hello"))

	// Custom text mode filters, lowercases, and advances cursor sequentially.
	words := prepare_text_words("The Quick! Brown Fox.", .EN, &kb_en, true, true, alloc)
	testing.expect_value(t, len(words), 4)
	testing.expect_value(t, words[0], "the")
	testing.expect_value(t, words[1], "quick")

	cur: Word_Cursor
	s := cfg.settings_default().lesson
	frag := generate_text_fragment(s, words, false, &cur, &rng, alloc)
	testing.expect(t, len(frag) >= 100)
	free_all(context.temp_allocator)
}
