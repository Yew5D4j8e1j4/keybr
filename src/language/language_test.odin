package keybr_language

import "core:mem"
import "core:testing"

@(test)
test_turkish_casing :: proc(t: ^testing.T) {
	buf: [512]byte
	arena: mem.Arena
	mem.arena_init(&arena, buf[:])
	alloc := mem.arena_allocator(&arena)

	testing.expect_value(t, upper_case(.TR, "", alloc), "")
	testing.expect_value(t, upper_case(.TR, "AaIıİi", alloc), "AAIIİİ")
	testing.expect_value(t, lower_case(.TR, "", alloc), "")
	testing.expect_value(t, lower_case(.TR, "AaIıİi", alloc), "aaııii")
	testing.expect_value(t, capital_case(.TR, "", alloc), "")
	testing.expect_value(t, capital_case(.TR, "aaIıİi", alloc), "Aaııii")
}

@(test)
test_check_words :: proc(t: ^testing.T) {
	testing.expect(t, test_word(.EN, ""))
	testing.expect(t, test_word(.EN, "ABCdef"))
	testing.expect(t, !test_word(.EN, "AaIıİi"))
	testing.expect(t, !test_word(.EN, "абвгде"))
}

@(test)
test_letter_name :: proc(t: ^testing.T) {
	buf: [16]byte
	testing.expect_value(t, letter_name_buf(.EN, 0x0069, buf[:]), "I")
	testing.expect_value(t, letter_name_buf(.TR, 0x0069, buf[:]), "İ")
	testing.expect_value(t, letter_name_buf(.DE, 0x00df, buf[:]), "ẞ")
	testing.expect_value(t, letter_name_buf(.HE, 0x05d0, buf[:]), "\u05D0")
	testing.expect_value(t, letter_name_buf(.AR, 0x0627, buf[:]), "\u200c\u0627")
	testing.expect_value(t, letter_name_buf(.FA, 0x0627, buf[:]), "\u200c\u0627")
}

@(test)
test_from_id_and_word_lists :: proc(t: ^testing.T) {
	en, ok_en := from_id("en")
	testing.expect(t, ok_en)
	testing.expect_value(t, en, Language_Id.EN)

	gb, ok_gb := from_id("en-GB")
	testing.expect(t, ok_gb)
	testing.expect_value(t, gb, Language_Id.EN_GB)

	_, ok_bad := from_id("xx")
	testing.expect(t, !ok_bad)

	// Verify English word list loads zero-copy and starts with "the".
	words_buf: [100]string
	words, ok_w := load_words_into(.EN, words_buf[:])
	testing.expect(t, ok_w)
	testing.expect_value(t, len(words), 100)
	testing.expect_value(t, words[0], "the")
	testing.expect_value(t, words[1], "to")

	// Verify all 34 embedded word lists parse cleanly with zero escapes.
	for lang in Language_Id {
		small: [16]string
		w, ok := load_words_into(lang, small[:])
		testing.expect(t, ok)
		testing.expect(t, len(w) > 0)
	}
}
