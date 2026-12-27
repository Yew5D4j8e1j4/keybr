package keybr_unicode

// Unicode helpers: code point validation, diacritics, normalization
// (expand/replace), whitespace/control classification, formatting, and text
// statistics. Ported from packages/keybr-unicode using Odin's core:unicode.

import "core:fmt"
import "core:slice"
import "core:strings"
import "core:unicode"
import "core:unicode/utf8"

@(require_results)
is_code_point :: proc "contextless" (value: rune) -> bool {
	return value >= 0 && value < 0x11_0000
}

// Returns the number of Unicode code points (runes) in a UTF-8 string.
@(require_results)
code_point_length :: proc "contextless" (text: string) -> int {
	n := 0
	for _ in text {
		n += 1
	}
	return n
}

@(require_results)
is_control :: proc "contextless" (r: rune) -> bool {
	return r >= 0 && r < 0x0020
}

@(require_results)
is_linebreak :: proc "contextless" (r: rune) -> bool {
	switch r {
	case 0x000a, 0x000b, 0x000c, 0x000d, 0x2028, 0x2029:
		return true
	case:
		return false
	}
}

@(require_results)
is_whitespace :: proc "contextless" (r: rune) -> bool {
	switch r {
	case 0x0009, 0x000a, 0x000b, 0x000c, 0x000d,
	     0x0020, 0x00a0,
	     0x2000 ..= 0x200a,
	     0x2028, 0x2029:
		return true
	case:
		return false
	}
}

@(require_results)
is_diacritic :: proc "contextless" (r: rune) -> bool {
	return r >= 0x0300 && r <= 0x036f
}

// Combines a base code point with a combining diacritic (U+0300..U+036F).
// Returns `base` unchanged if no precomposed combination exists.
@(require_results)
combine_diacritic :: proc "contextless" (base: rune, combining: rune) -> rune {
	if base < 0 || base > 0xffff || combining < 0 || combining > 0xffff {
		return base
	}
	key := (u32(combining) << 16) | u32(base)
	lo := 0
	hi := len(COMBINE_TABLE) - 1
	for lo <= hi {
		mid := lo + (hi - lo) / 2
		entry := COMBINE_TABLE[mid]
		if entry.key == key {
			return entry.combined
		} else if entry.key < key {
			lo = mid + 1
		} else {
			hi = mid - 1
		}
	}
	return base
}

// Strips a diacritic from a precomposed Latin/Greek code point.
// Returns `combined` unchanged if it is not in the diacritic table.
@(require_results)
strip_diacritic :: proc "contextless" (combined: rune) -> rune {
	lo := 0
	hi := len(STRIP_TABLE) - 1
	for lo <= hi {
		mid := lo + (hi - lo) / 2
		entry := STRIP_TABLE[mid]
		if entry.combined == combined {
			return entry.base
		} else if entry.combined < combined {
			lo = mid + 1
		} else {
			hi = mid - 1
		}
	}
	return combined
}

// Expands a Latin/extended letter or ligature into 1..3 ASCII code points.
// Returns (buf[:n], true) if found, or (nil, false) if no expansion exists.
@(require_results)
expand :: proc "contextless" (r: rune) -> (out: [3]rune, count: int, ok: bool) {
	lo := 0
	hi := len(EXPAND_TABLE) - 1
	for lo <= hi {
		mid := lo + (hi - lo) / 2
		entry := EXPAND_TABLE[mid]
		if entry.from == r {
			return entry.to, int(entry.len), true
		} else if entry.from < r {
			lo = mid + 1
		} else {
			hi = mid - 1
		}
	}
	return {}, 0, false
}

// Replaces typographic punctuation (curly quotes, dashes, inverted marks) with ASCII.
@(require_results)
replace :: proc "contextless" (r: rune) -> (out: rune, ok: bool) {
	switch r {
	case 0x00a1:
		return '!', true
	case 0x00ab, 0x00bb, 0x201c, 0x201d, 0x201e, 0x201f, 0x2039, 0x203a:
		return '"', true
	case 0x2018, 0x2019:
		return '\'', true
	case 0x2010, 0x2011, 0x2012, 0x2013, 0x2014:
		return '-', true
	case 0x00bf:
		return '?', true
	case:
		return 0, false
	}
}

// Formats a code point as "U+xxxx" into a caller-provided buffer (at least 10 bytes).
@(require_results)
format_code_point_buf :: proc(r: rune, buf: []byte) -> string {
	return fmt.bprintf(buf, "U+%04x", u32(r))
}

Word_Count :: struct {
	word:  string,
	count: int,
}

Text_Stats :: struct {
	num_whitespace:   int,
	num_characters:   int,
	num_words:        int,
	num_unique_words: int,
	avg_word_length:  f64,
	word_count:       []Word_Count,
}

// Computes word/character statistics over one or more text segments.
// Arena-backed: all returned strings/slices live in `allocator`.
@(require_results)
text_stats_of :: proc(texts: []string, allocator := context.allocator) -> Text_Stats {
	counts := make(map[string]int, 0, allocator)
	num_whitespace := 0
	num_characters := 0
	num_words := 0
	len_words := 0

	word_buf: strings.Builder
	strings.builder_init(&word_buf, allocator)

	flush_word :: proc(
		word_buf: ^strings.Builder,
		counts: ^map[string]int,
		num_words: ^int,
		len_words: ^int,
		num_characters: ^int,
		allocator: mem_allocator,
	) {
		if strings.builder_len(word_buf^) == 0 {
			return
		}
		w := strings.clone(strings.to_string(word_buf^), allocator)
		strings.builder_reset(word_buf)
		num_words^ += 1
		counts[w] = (counts[w] or_else 0) + 1
		grapheme_count, _, _ := utf8.grapheme_count(w)
		len_words^ += grapheme_count
		num_characters^ += grapheme_count
	}
	mem_allocator :: type_of(allocator)

	for text in texts {
		for r in text {
			if unicode.is_letter(r) || unicode.is_number(r) {
				strings.write_rune(&word_buf, unicode.to_lower(r))
			} else {
				flush_word(&word_buf, &counts, &num_words, &len_words, &num_characters, allocator)
				if is_whitespace(r) {
					num_whitespace += 1
				} else {
					num_characters += 1
				}
			}
		}
		flush_word(&word_buf, &counts, &num_words, &len_words, &num_characters, allocator)
	}

	word_count := make([]Word_Count, len(counts), allocator)
	idx := 0
	for w, c in counts {
		word_count[idx] = Word_Count{word = w, count = c}
		idx += 1
	}
	slice.sort_by(word_count, proc(a, b: Word_Count) -> bool {
		if a.count != b.count {
			return a.count > b.count
		}
		return a.word < b.word
	})

	avg_word_length: f64 = 0
	if num_words > 0 {
		avg_word_length = f64(len_words) / f64(num_words)
	}

	return Text_Stats{
		num_whitespace   = num_whitespace,
		num_characters   = num_characters,
		num_words        = num_words,
		num_unique_words = len(counts),
		avg_word_length  = avg_word_length,
		word_count       = word_count,
	}
}
