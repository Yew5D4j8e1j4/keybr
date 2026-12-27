package keybr_unicode

import "core:mem"
import "core:slice"
import "core:testing"

@(test)
test_code_points :: proc(t: ^testing.T) {
	testing.expect_value(t, code_point_length(""), 0)
	testing.expect_value(t, code_point_length("abc"), 3)
	testing.expect_value(t, code_point_length("🍬🍭"), 2)
	testing.expect(t, is_code_point('a'))
	testing.expect(t, is_code_point(0x10_ffff))
	testing.expect(t, !is_code_point(0x11_0000))
	testing.expect(t, !is_code_point(-1))
}

@(test)
test_whitespace_and_control :: proc(t: ^testing.T) {
	for r in "\n\r\t" {
		testing.expect(t, is_control(r))
	}
	for r in "\n\r\u2028\u2029" {
		testing.expect(t, is_linebreak(r))
	}
	for r in " \n\r\t\u2028\u2029" {
		testing.expect(t, is_whitespace(r))
	}
	testing.expect(t, !is_whitespace('a'))
	testing.expect(t, !is_control(' '))
}

@(test)
test_diacritics :: proc(t: ^testing.T) {
	testing.expect(t, !is_diacritic(0x0061))
	testing.expect(t, !is_diacritic(0x00b4))
	testing.expect(t, is_diacritic(0x0301))

	testing.expect_value(t, combine_diacritic(0x0041, 0x00b4), rune(0x0041))
	testing.expect_value(t, combine_diacritic(0x0061, 0x00b4), rune(0x0061))
	testing.expect_value(t, combine_diacritic(0x0042, 0x0301), rune(0x0042))
	testing.expect_value(t, combine_diacritic(0x0062, 0x0301), rune(0x0062))
	testing.expect_value(t, combine_diacritic(0x0041, 0x0301), rune(0x00c1))
	testing.expect_value(t, combine_diacritic(0x0061, 0x0301), rune(0x00e1))

	testing.expect_value(t, strip_diacritic(0x0041), rune(0x0041))
	testing.expect_value(t, strip_diacritic(0x0061), rune(0x0061))
	testing.expect_value(t, strip_diacritic(0x00c1), rune(0x0041))
	testing.expect_value(t, strip_diacritic(0x00e1), rune(0x0061))
}

@(test)
test_normalize :: proc(t: ^testing.T) {
	_, _, ok_a := expand(0x0041)
	testing.expect(t, !ok_a)
	_, _, ok_c := expand(0x0043)
	testing.expect(t, !ok_c)

	e1, n1, ok1 := expand(0x00c0)
	testing.expect(t, ok1)
	testing.expect(t, slice.equal(e1[:n1], []rune{0x0041}))

	e2, n2, ok2 := expand(0x2026)
	testing.expect(t, ok2)
	testing.expect(t, slice.equal(e2[:n2], []rune{0x002e, 0x002e, 0x002e}))

	_, ok_dash := replace(0x002d)
	testing.expect(t, !ok_dash)

	r1, ok_r1 := replace(0x2010)
	testing.expect(t, ok_r1)
	testing.expect_value(t, r1, rune(0x002d))

	r2, ok_r2 := replace(0x2011)
	testing.expect(t, ok_r2)
	testing.expect_value(t, r2, rune(0x002d))
}

@(test)
test_format_code_point :: proc(t: ^testing.T) {
	buf: [16]byte
	testing.expect_value(t, format_code_point_buf(0x0041, buf[:]), "U+0041")
	testing.expect_value(t, format_code_point_buf(0x1f36c, buf[:]), "U+1f36c")
}

@(test)
test_text_stats :: proc(t: ^testing.T) {
	buf: [4096]byte
	arena: mem.Arena
	mem.arena_init(&arena, buf[:])
	stats := text_stats_of([]string{"Hello, world! Hello."}, mem.arena_allocator(&arena))

	testing.expect_value(t, stats.num_words, 3)
	testing.expect_value(t, stats.num_unique_words, 2)
	testing.expect_value(t, stats.num_whitespace, 2)
	testing.expect_value(t, stats.word_count[0].word, "hello")
	testing.expect_value(t, stats.word_count[0].count, 2)
	testing.expect_value(t, stats.word_count[1].word, "world")
	testing.expect_value(t, stats.word_count[1].count, 1)
}
