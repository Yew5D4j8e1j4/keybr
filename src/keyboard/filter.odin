package keybr_keyboard

// Text filtering matching upstream packages/keybr-keyboard/lib/filter.ts:
// collapses whitespace/linebreaks, strips combining diacritics, expands
// ligatures/accented letters, and preserves typographic punctuation when its
// ASCII replacement is on the keyboard.

import "core:strings"
import uni "keybr:unicode"

@(private)
rune_slice_has :: proc "contextless" (sorted: []rune, target: rune) -> bool {
	lo := 0
	hi := len(sorted) - 1
	for lo <= hi {
		mid := lo + (hi - lo) / 2
		v := sorted[mid]
		if v == target {
			return true
		} else if v < target {
			lo = mid + 1
		} else {
			hi = mid - 1
		}
	}
	return false
}

// Filters `text` against a sorted slice of allowed `code_points` (e.g. from
// `keyboard_code_points`), collapsing whitespace and expanding/replacing
// unavailable characters, matching upstream `filterText`.
@(require_results)
filter_text :: proc(
	text: string,
	sorted_code_points: []rune,
	allocator := context.allocator,
) -> string {
	b: strings.Builder
	strings.builder_init_len_cap(&b, 0, len(text), allocator)

	ws: byte = 0 // 0 = none, ' ' or '\n'

	append_rune := proc(
		b: ^strings.Builder,
		ws: ^byte,
		allowed: []rune,
		check_cp: rune,
		emit_cp: rune,
	) -> bool {
		if rune_slice_has(allowed, check_cp) {
			if ws^ != 0 {
				strings.write_byte(b, ws^)
				ws^ = 0
			}
			strings.write_rune(b, emit_cp)
			return true
		}
		return false
	}

	set_space := proc "contextless" (b: strings.Builder, ws: ^byte, ch: byte) {
		if len(b.buf) > 0 && ws^ != '\n' {
			ws^ = ch
		}
	}

	for cp in text {
		if uni.is_linebreak(cp) {
			set_space(b, &ws, '\n')
			continue
		}
		if uni.is_whitespace(cp) || uni.is_control(cp) {
			set_space(b, &ws, ' ')
			continue
		}
		if uni.is_diacritic(cp) {
			continue
		}
		if !append_rune(&b, &ws, sorted_code_points, cp, cp) {
			if exp, n, ok_e := uni.expand(cp); ok_e {
				for i in 0 ..< n {
					append_rune(&b, &ws, sorted_code_points, exp[i], exp[i])
				}
				continue
			}
			if rep, ok_r := uni.replace(cp); ok_r {
				if !append_rune(&b, &ws, sorted_code_points, rep, cp) {
					set_space(b, &ws, ' ')
				}
				continue
			}
			set_space(b, &ws, ' ')
		}
	}
	return strings.to_string(b)
}
