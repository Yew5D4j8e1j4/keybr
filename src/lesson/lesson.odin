package keybr_lesson

// Lesson progression (letter unlocking, focus key selection), learning-rate
// curve fitting, daily goal progress, and prompt generators (Guided, Word List,
// Numbers, Custom Text).
// Ported from packages/keybr-lesson in idiomatic Odin.

import sa "core:container/small_array"
import "core:math"
import "core:strings"
import "core:unicode/utf8"
import kb "keybr:keyboard"
import lang "keybr:language"
import kmath "keybr:math"
import phon "keybr:phonetic"
import krand "keybr:rand"
import res "keybr:result"
import cfg "keybr:settings"

GUIDED_MIN_KEYS       :: 6
GUIDED_MIN_WORDS      :: 15
GUIDED_MAX_DICT_WORDS :: 1000

Lesson_Key :: struct {
	letter:            phon.Letter,
	has_time:          bool,
	time_to_type:      f64,
	best_time_to_type: f64,
	confidence:        f64,
	best_confidence:   f64,
	is_included:       bool,
	is_focused:        bool,
	is_forced:         bool,
}

Lesson_Keys :: struct {
	keys: sa.Small_Array(res.KEY_STATS_MAX, Lesson_Key),
}

// Computes unlocked, forced, and focused keys for Guided mode, matching
// upstream GuidedLesson.update. Zero allocations.
@(require_results)
guided_update :: proc(
	settings: cfg.Lesson_Settings,
	ordered_letters: []phon.Letter,
	stats_map: ^res.Key_Stats_Map,
) -> Lesson_Keys {
	lk: Lesson_Keys
	n := len(ordered_letters)
	min_size := min(GUIDED_MIN_KEYS, n)
	max_size := min_size + int(math.round(f64(max(0, n - min_size)) * settings.guided.alphabet_size))
	recover_keys := settings.guided.recover_keys

	for letter in ordered_letters {
		ks, ok := res.key_stats_map_get(stats_map, letter.code_point)
		item := Lesson_Key{letter = letter}
		if ok && ks.has_time {
			item.has_time = true
			item.time_to_type = ks.time_to_type
			item.best_time_to_type = ks.best_time_to_type
			item.confidence = res.confidence_of(settings.target_speed, ks.time_to_type, true)
			item.best_confidence = res.confidence_of(settings.target_speed, ks.best_time_to_type, true)
		}
		sa.push_back(&lk.keys, item)
	}

	included_count := 0
	for i in 0 ..< sa.len(lk.keys) {
		k := &lk.keys.data[i]
		if included_count < min_size {
			k.is_included = true
			included_count += 1
			continue
		}
		if included_count < max_size {
			k.is_included = true
			k.is_forced = true
			included_count += 1
			continue
		}
		if k.best_confidence >= 1.0 {
			k.is_included = true
			included_count += 1
			continue
		}
		all_ready := true
		for j in 0 ..< i {
			prev := lk.keys.data[j]
			if !prev.is_included {
				continue
			}
			conf := recover_keys ? prev.confidence : prev.best_confidence
			if conf < 1.0 {
				all_ready = false
				break
			}
		}
		if all_ready {
			k.is_included = true
			included_count += 1
		}
	}

	// Pick the included key with the lowest confidence < 1.0 as focused.
	weakest_idx := -1
	weakest_conf := 1.0
	for i in 0 ..< sa.len(lk.keys) {
		k := lk.keys.data[i]
		if !k.is_included {
			continue
		}
		conf := recover_keys ? k.confidence : k.best_confidence
		if conf < 1.0 && (weakest_idx < 0 || conf < weakest_conf) {
			weakest_idx = i
			weakest_conf = conf
		}
	}
	if weakest_idx >= 0 {
		lk.keys.data[weakest_idx].is_focused = true
	}

	return lk
}

// Includes all letters (used by Word List, Books, Custom Text, Numbers).
@(require_results)
include_all_keys :: proc(
	settings: cfg.Lesson_Settings,
	letters: []phon.Letter,
	stats_map: ^res.Key_Stats_Map,
) -> Lesson_Keys {
	lk: Lesson_Keys
	for letter in letters {
		ks, ok := res.key_stats_map_get(stats_map, letter.code_point)
		item := Lesson_Key{letter = letter, is_included = true}
		if ok && ks.has_time {
			item.has_time = true
			item.time_to_type = ks.time_to_type
			item.best_time_to_type = ks.best_time_to_type
			item.confidence = res.confidence_of(settings.target_speed, ks.time_to_type, true)
			item.best_confidence = res.confidence_of(settings.target_speed, ks.best_time_to_type, true)
		}
		sa.push_back(&lk.keys, item)
	}
	return lk
}

// Returns the latest unbroken learning session from chronological Key_Samples.
@(require_results)
find_session :: proc "contextless" (samples: []res.Key_Sample) -> []res.Key_Sample {
	n := len(samples)
	for i := n - 1; i > 0; i -= 1 {
		a := samples[i - 1]
		b := samples[i]
		if b.time_stamp > a.time_stamp && b.time_stamp - a.time_stamp > 3_600_000 {
			return samples[i:]
		}
		if b.filtered_time_to_type > a.filtered_time_to_type && n - i + 1 >= 5 {
			return samples[i:]
		}
	}
	return samples
}

Learning_Rate :: struct {
	valid:             bool,
	certainty:         f64, // R^2 in [0.5, 1]
	rate_cpm:          f64, // derivative at latest lesson
	has_remaining:     bool,
	remaining_lessons: int, // 1..=50
}

@(require_results)
compute_learning_rate :: proc "contextless" (
	recent_samples: []res.Key_Sample,
	target_speed_cpm: f64,
) -> Learning_Rate {
	if !kmath.has_data(len(recent_samples)) {
		return {}
	}
	samples := recent_samples
	session := find_session(samples)
	if kmath.has_data(len(session)) {
		samples = session
	}
	n := min(len(samples), res.RECENT_SAMPLES_MAX)
	vx: [res.RECENT_SAMPLES_MAX]f64
	vy: [res.RECENT_SAMPLES_MAX]f64
	for i in 0 ..< n {
		vx[i] = f64(samples[i].index + 1)
		vy[i] = res.time_to_speed(samples[i].filtered_time_to_type)
	}

	degree := 1
	if n > 20 {
		degree = 3
	} else if n > 10 {
		degree = 2
	}

	poly, ok_p := kmath.polynomial_regression(vx[:n], vy[:n], degree)
	if !ok_p {
		return {}
	}
	r2, ok_r2 := kmath.r2_polynomial(vx[:n], vy[:n], poly)
	if !ok_r2 || r2 < 0.5 {
		return {}
	}

	last_idx := f64(samples[n - 1].index + 1)
	deriv := kmath.polynomial_derivative(poly)
	lr := Learning_Rate{
		valid     = true,
		certainty = r2,
		rate_cpm  = kmath.polynomial_eval(deriv, last_idx),
	}
	for step in 1 ..= 50 {
		if kmath.polynomial_eval(poly, last_idx + f64(step)) >= target_speed_cpm {
			lr.has_remaining = true
			lr.remaining_lessons = step
			break
		}
	}
	return lr
}

Daily_Goal :: struct {
	goal_minutes: int,
	today_ms:     u64,
}

@(require_results)
daily_goal_progress :: proc "contextless" (g: Daily_Goal) -> f64 {
	if g.goal_minutes <= 0 {
		return 0
	}
	goal_ms := f64(g.goal_minutes) * 60.0 * 1000.0
	return clamp(f64(g.today_ms) / goal_ms, 0.0, 1.0)
}

// Target fragment length matching upstream generateFragment (100..200 chars).
@(require_results)
fragment_target_length :: proc "contextless" (settings: cfg.Lesson_Settings) -> int {
	return 100 + int(math.round(settings.length * 100.0))
}

@(private)
word_matches_filter :: proc "contextless" (word: string, f: phon.Filter) -> bool {
	has_focused := f.focused == 0
	rune_count := 0
	for r in word {
		rune_count += 1
		if !phon.filter_includes(f, r) {
			return false
		}
		if r == f.focused {
			has_focused = true
		}
	}
	return rune_count > 2 && has_focused
}

// Generates a Guided lesson fragment (real words from `word_list` matching
// unlocked + focused keys, falling back to phonetic pseudo-words when < 15 match).
@(require_results)
generate_guided_fragment :: proc(
	settings: cfg.Lesson_Settings,
	model: ^phon.Phonetic_Model,
	word_list: []string,
	lk: ^Lesson_Keys,
	rng: ^krand.Rng,
	allocator := context.allocator,
) -> string {
	allowed_buf: [res.KEY_STATS_MAX]rune
	allowed_n := 0
	focused: rune = 0
	for i in 0 ..< sa.len(lk.keys) {
		k := lk.keys.data[i]
		if k.is_included {
			allowed_buf[allowed_n] = k.letter.code_point
			allowed_n += 1
		}
		if k.is_focused {
			focused = k.letter.code_point
		}
	}
	filter := phon.Filter{
		allowed = allowed_buf[:allowed_n],
		focused = focused,
	}

	candidates := make([dynamic]string, 0, 64, context.temp_allocator)
	if settings.guided.natural_words {
		for w in word_list {
			if word_matches_filter(w, filter) {
				append(&candidates, w)
				if len(candidates) >= GUIDED_MAX_DICT_WORDS {
					break
				}
			}
		}
		for len(candidates) < GUIDED_MIN_WORDS {
			wbuf: [64]byte
			pw := phon.model_next_word_buf(model, filter, rng, wbuf[:])
			if len(pw) == 0 {
				break
			}
			append(&candidates, strings.clone(pw, context.temp_allocator))
		}
	}

	target_len := fragment_target_length(settings)
	repeat_n := max(1, settings.repeat_words)
	puncts := phon.PUNCTUATOR_LETTERS
	b: strings.Builder
	strings.builder_init_len_cap(&b, 0, target_len + 32, allocator)
	words_len := 0
	last_word := ""

	for words_len < target_len {
		word: string
		if len(candidates) > 0 {
			for _ in 0 ..< 3 {
				w, ok := krand.random_sample(candidates[:], rng)
				if ok {
					word = w
					if word != last_word || len(candidates) == 1 {
						break
					}
				}
			}
		} else {
			wbuf: [64]byte
			pw := phon.model_next_word_buf(model, filter, rng, wbuf[:])
			word = len(pw) > 0 ? strings.clone(pw, context.temp_allocator) : "?"
		}
		if len(word) == 0 {
			word = "?"
		}
		word = mangle_word(
			word,
			last_word,
			model.language,
			puncts[:],
			settings.capitals,
			settings.punctuators,
			rng,
			context.temp_allocator,
		)
		last_word = word

		for _ in 0 ..< repeat_n {
			if strings.builder_len(b) > 0 {
				strings.write_byte(&b, ' ')
			}
			strings.write_string(&b, word)
			words_len += utf8.rune_count_in_string(word)
			if words_len >= target_len {
				break
			}
		}
	}
	return strings.to_string(b)
}

// Generates a Numbers lesson fragment (Benford's law or uniform leading digit,
// no consecutive identical digits, ~50 digits total).
@(require_results)
generate_numbers_fragment :: proc(
	benford: bool,
	rng: ^krand.Rng,
	allocator := context.allocator,
) -> string {
	digits := phon.DIGIT_LETTERS
	non_zero := digits[1:]
	b: strings.Builder
	strings.builder_init_len_cap(&b, 0, 80, allocator)
	words_len := 0

	for words_len < 50 {
		if strings.builder_len(b) > 0 {
			strings.write_byte(&b, ' ')
		}
		word_len := 3 + int(math.floor(krand.next_f64(rng) * 4.0))
		last: rune = 0
		for i in 0 ..< word_len {
			for {
				picked: phon.Letter
				if i == 0 {
					if benford {
						picked, _ = krand.weighted_random_sample(
							non_zero,
							proc(l: phon.Letter) -> f64 { return l.f },
							rng,
						)
					} else {
						picked, _ = krand.random_sample(non_zero, rng)
					}
				} else {
					picked, _ = krand.random_sample(digits[:], rng)
				}
				if picked.code_point != last {
					strings.write_rune(&b, picked.code_point)
					last = picked.code_point
					break
				}
			}
		}
		words_len += word_len
	}
	return strings.to_string(b)
}

// Generates a Word List lesson fragment from the top `word_list_size` words.
@(require_results)
generate_word_list_fragment :: proc(
	settings: cfg.Lesson_Settings,
	language: lang.Language_Id,
	word_list: []string,
	rng: ^krand.Rng,
	allocator := context.allocator,
) -> string {
	limit := min(settings.word_list.word_list_size, len(word_list))
	pool := make([dynamic]string, 0, limit, context.temp_allocator)
	for i in 0 ..< limit {
		w := word_list[i]
		if settings.word_list.long_words_only && utf8.rune_count_in_string(w) < 6 {
			continue
		}
		append(&pool, w)
	}
	if len(pool) == 0 {
		return strings.clone("?", allocator)
	}

	target_len := fragment_target_length(settings)
	repeat_n := max(1, settings.repeat_words)
	puncts := phon.PUNCTUATOR_LETTERS
	b: strings.Builder
	strings.builder_init_len_cap(&b, 0, target_len + 32, allocator)
	words_len := 0
	last := ""

	for words_len < target_len {
		word := pool[0]
		for _ in 0 ..< 3 {
			if w, ok := krand.random_sample(pool[:], rng); ok {
				word = w
				if word != last || len(pool) == 1 {
					break
				}
			}
		}
		word = mangle_word(
			word,
			last,
			language,
			puncts[:],
			settings.capitals,
			settings.punctuators,
			rng,
			context.temp_allocator,
		)
		last = word
		for _ in 0 ..< repeat_n {
			if strings.builder_len(b) > 0 {
				strings.write_byte(&b, ' ')
			}
			strings.write_string(&b, word)
			words_len += utf8.rune_count_in_string(word)
			if words_len >= target_len {
				break
			}
		}
	}
	return strings.to_string(b)
}

// Helper to sort model letters in default frequency order.
@(require_results)
ordered_letters_by_frequency :: proc(
	model: ^phon.Phonetic_Model,
	dst: ^[res.KEY_STATS_MAX]phon.Letter,
) -> []phon.Letter {
	n := sa.len(model.letters)
	copy(dst[:n], sa.slice(&model.letters))
	phon.letters_sort_by_frequency(dst[:n])
	return dst[:n]
}

// Keep keyboard import available for callers selecting keyboard_order.
@(require_results)
ordered_letters_for_settings :: proc(
	settings: cfg.Lesson_Settings,
	model: ^phon.Phonetic_Model,
	keyboard: ^kb.Keyboard,
	dst: ^[res.KEY_STATS_MAX]phon.Letter,
) -> []phon.Letter {
	if settings.guided.keyboard_order {
		return ordered_letters_by_keyboard(model, keyboard, dst)
	}
	return ordered_letters_by_frequency(model, dst)
}
