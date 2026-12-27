package keybr_lesson

// Word mangling (capitals + punctuators), keyboard-order letter sorting,
// Custom_Text lesson mode, and Books lesson mode matching upstream keybr-lesson.

import sa "core:container/small_array"
import "core:fmt"
import "core:slice"
import "core:strings"
import "core:unicode/utf8"
import kb "keybr:keyboard"
import lang "keybr:language"
import phon "keybr:phonetic"
import krand "keybr:rand"
import res "keybr:result"
import cfg "keybr:settings"

// Sorts letters by keyboard row weight ascending (home=1, top=2, other=1000),
// then by frequency descending (matching upstream Letter.weightedFrequencyOrder).
@(require_results)
ordered_letters_by_keyboard :: proc(
	model: ^phon.Phonetic_Model,
	keyboard: ^kb.Keyboard,
	dst: ^[res.KEY_STATS_MAX]phon.Letter,
) -> []phon.Letter {
	Entry :: struct {
		letter: phon.Letter,
		weight: int,
	}
	n := sa.len(model.letters)
	entries: [res.KEY_STATS_MAX]Entry
	for i in 0 ..< n {
		l := model.letters.data[i]
		entries[i] = Entry{
			letter = l,
			weight = kb.keyboard_code_point_weight(keyboard, l.code_point),
		}
	}
	slice.sort_by(entries[:n], proc(a, b: Entry) -> bool {
		if a.weight != b.weight {
			return a.weight < b.weight
		}
		if a.letter.f != b.letter.f {
			return a.letter.f > b.letter.f
		}
		return a.letter.code_point < b.letter.code_point
	})
	for i in 0 ..< n {
		dst[i] = entries[i].letter
	}
	return dst[:n]
}

// Applies upstream `mangledWords` (capitals + weighted punctuators) to `word`.
// If hyphen (`-`) is selected, invokes `next_word` for the second half of the hyphenated word.
@(require_results)
mangle_word :: proc(
	word: string,
	second_word: string,
	language: lang.Language_Id,
	punctuators: []phon.Letter,
	with_capitals: f64,
	with_punctuators: f64,
	rng: ^krand.Rng,
	allocator := context.allocator,
) -> string {
	out := word
	if with_capitals > 0 && with_capitals >= krand.next_f64(rng) {
		out = lang.capital_case(language, out, allocator)
	}
	if with_punctuators > 0 && len(punctuators) > 0 && with_punctuators >= krand.next_f64(rng) {
		picked, ok := krand.weighted_random_sample(
			punctuators,
			proc(l: phon.Letter) -> f64 { return l.f },
			rng,
		)
		if ok {
			switch picked.code_point {
			case '!':
				return fmt.aprintf("%s!", out, allocator = allocator)
			case '"':
				return fmt.aprintf("\"%s\"", out, allocator = allocator)
			case '\'':
				return fmt.aprintf("'%s'", out, allocator = allocator)
			case ',':
				return fmt.aprintf("%s,", out, allocator = allocator)
			case '-':
				return fmt.aprintf("%s-%s", out, second_word, allocator = allocator)
			case '.':
				return fmt.aprintf("%s.", out, allocator = allocator)
			case ':':
				return fmt.aprintf("%s:", out, allocator = allocator)
			case ';':
				return fmt.aprintf("%s;", out, allocator = allocator)
			case '?':
				return fmt.aprintf("%s?", out, allocator = allocator)
			}
		}
	}
	return out
}

// Sequential cursor for Custom_Text and Books modes.
Word_Cursor :: struct {
	word_index: int,
}

// Filters and splits custom text (or book text) into words using `kb.filter_text`,
// honoring `letters_only` and `lowercase` (matching upstream CustomTextLesson / BooksLesson).
@(require_results)
prepare_text_words :: proc(
	raw_text: string,
	language: lang.Language_Id,
	keyboard: ^kb.Keyboard,
	letters_only: bool,
	lowercase: bool,
	allocator := context.allocator,
) -> []string {
	all_cps := kb.keyboard_code_points(keyboard, kb.ZONE_FILTER_ALL, context.temp_allocator)
	allowed := all_cps
	if letters_only {
		filtered := make([dynamic]rune, 0, len(all_cps), context.temp_allocator)
		for cp in all_cps {
			if lang.includes_rune(language, cp) {
				append(&filtered, cp)
			}
		}
		allowed = filtered[:]
	}

	cleaned := kb.filter_text(raw_text, allowed, allocator)
	if lowercase {
		cleaned = lang.lower_case(language, cleaned, allocator)
	}
	return strings.fields(cleaned, allocator)
}

// Generates a Custom_Text or Books lesson fragment (sequential via `cursor`,
// or randomized without immediate repeats when `randomize` is true).
@(require_results)
generate_text_fragment :: proc(
	settings: cfg.Lesson_Settings,
	words: []string,
	randomize: bool,
	cursor: ^Word_Cursor,
	rng: ^krand.Rng,
	allocator := context.allocator,
) -> string {
	if len(words) == 0 {
		return strings.clone("?", allocator)
	}
	target_len := fragment_target_length(settings)
	b: strings.Builder
	strings.builder_init_len_cap(&b, 0, target_len + 32, allocator)
	words_len := 0
	last := ""

	for words_len < target_len {
		word: string
		if randomize {
			for _ in 0 ..< 3 {
				if w, ok := krand.random_sample(words, rng); ok {
					word = w
					if word != last || len(words) == 1 {
						break
					}
				}
			}
		} else {
			if cursor.word_index >= len(words) {
				cursor.word_index = 0
			}
			word = words[cursor.word_index]
			cursor.word_index += 1
		}
		if len(word) == 0 {
			word = "?"
		}
		last = word
		if strings.builder_len(b) > 0 {
			strings.write_byte(&b, ' ')
		}
		strings.write_string(&b, word)
		words_len += utf8.rune_count_in_string(word)
	}
	return strings.to_string(b)
}
