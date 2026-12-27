package keybr_textinput

// Typing editor state machine (stopOnError, forgiveErrors, spaceSkipsWords,
// replaced/skipped character recovery), step recording, per-character
// Histogram, and lesson Stats.
// Ported from packages/keybr-textinput in idiomatic Odin.

import sa "core:container/small_array"
import "core:math"
import "core:slice"
import cfg "keybr:settings"
import uni "keybr:unicode"

RECOVER_BUFFER_LEN :: 3
GARBAGE_BUFFER_LEN :: 10
HISTOGRAM_MAX      :: 128

Feedback :: enum u8 {
	Succeeded,
	Recovered,
	Failed,
}

Input_Type :: enum u8 {
	Append_Char,
	Append_Line_Break,
	Clear_Char,
	Clear_Word,
}

Char_Attr :: enum u8 {
	Normal  = 0,
	Hit     = 1,
	Miss    = 2,
	Garbage = 4,
	Cursor  = 8,
}

Char :: struct {
	code_point: rune,
	attr:       Char_Attr,
}

Step :: struct {
	time_stamp:   f64, // milliseconds
	code_point:   rune,
	time_to_type: f64, // milliseconds
	typo:         bool,
}

Sample :: struct {
	code_point:   rune,
	hit_count:    u32,
	miss_count:   u32,
	time_to_type: u32, // rounded ms
}

// Sorted per-codepoint histogram for a completed lesson. Value type, zero allocations.
Histogram :: struct {
	samples: sa.Small_Array(HISTOGRAM_MAX, Sample),
}

@(require_results)
validate_sample :: proc "contextless" (s: Sample) -> bool {
	if s.time_to_type > 0 {
		if s.time_to_type < 40 { // > 300 WPM / 1500 CPM
			return false
		}
		if s.time_to_type > 12000 { // < 1 WPM / 5 CPM
			return false
		}
	}
	return true
}

@(require_results)
histogram_from_samples :: proc(samples: []Sample) -> Histogram {
	h: Histogram
	for s in samples {
		if sa.len(h.samples) < HISTOGRAM_MAX {
			sa.push_back(&h.samples, s)
		}
	}
	slice.sort_by(sa.slice(&h.samples), proc(a, b: Sample) -> bool {
		return a.code_point < b.code_point
	})
	return h
}

@(require_results)
histogram_from_steps :: proc(steps: []Step) -> Histogram {
	Acc :: struct {
		code_point: rune,
		hit_count:  u32,
		miss_count: u32,
		time_sum:   f64,
		time_count: u32,
	}
	accs: sa.Small_Array(HISTOGRAM_MAX, Acc)

	for step in steps {
		found := -1
		for i in 0 ..< sa.len(accs) {
			if accs.data[i].code_point == step.code_point {
				found = i
				break
			}
		}
		if found < 0 {
			if sa.len(accs) >= HISTOGRAM_MAX {
				continue
			}
			found = sa.len(accs)
			sa.push_back(&accs, Acc{code_point = step.code_point})
		}
		a := &accs.data[found]
		a.hit_count += 1
		if step.typo {
			a.miss_count += 1
		} else if step.time_to_type > 0 {
			a.time_sum += step.time_to_type
			a.time_count += 1
		}
	}

	h: Histogram
	for i in 0 ..< sa.len(accs) {
		a := accs.data[i]
		tt: u32 = 0
		if a.time_sum > 0 && a.time_count > 0 {
			tt = u32(math.round(a.time_sum / f64(a.time_count)))
		}
		sample := Sample{
			code_point   = a.code_point,
			hit_count    = a.hit_count,
			miss_count   = a.miss_count,
			time_to_type = tt,
		}
		if validate_sample(sample) {
			sa.push_back(&h.samples, sample)
		}
	}
	slice.sort_by(sa.slice(&h.samples), proc(a, b: Sample) -> bool {
		return a.code_point < b.code_point
	})
	return h
}

@(require_results)
histogram_complexity :: proc "contextless" (h: Histogram) -> int {
	return sa.len(h.samples)
}

@(require_results)
histogram_get :: proc "contextless" (h: Histogram, cp: rune) -> (s: Sample, ok: bool) {
	lo := 0
	hi := sa.len(h.samples) - 1
	for lo <= hi {
		mid := lo + (hi - lo) / 2
		item := h.samples.data[mid]
		if item.code_point == cp {
			return item, true
		} else if item.code_point < cp {
			lo = mid + 1
		} else {
			hi = mid - 1
		}
	}
	return {}, false
}

@(require_results)
histogram_validate :: proc "contextless" (h: Histogram) -> bool {
	if sa.len(h.samples) < 3 {
		return false
	}
	for i in 0 ..< sa.len(h.samples) {
		if !validate_sample(h.samples.data[i]) {
			return false
		}
	}
	return true
}

Stats :: struct {
	time_ms:   u32,
	speed:     f64, // CPM
	length:    u32,
	errors:    u32,
	accuracy:  f64,
	histogram: Histogram,
}

@(require_results)
compute_speed :: proc "contextless" (length: u32, time_ms: u32) -> f64 {
	if time_ms == 0 {
		return 0
	}
	return (f64(length) / (f64(time_ms) / 1000.0)) * 60.0
}

@(require_results)
count_errors :: proc "contextless" (steps: []Step) -> u32 {
	errors: u32 = 0
	for s in steps {
		if s.typo {
			errors += 1
		}
	}
	return errors
}

// Computes lesson Stats from recorded steps (leaving out step 0, the trigger key,
// from per-character histogram stats, matching upstream makeStats).
@(require_results)
make_stats :: proc(steps: []Step) -> Stats {
	if len(steps) < 2 {
		return {}
	}
	started_at := steps[0].time_stamp
	ended_at := steps[len(steps) - 1].time_stamp
	length := u32(len(steps))
	time_ms := u32(max(0.0, math.round(ended_at - started_at)))
	speed := compute_speed(length, time_ms)
	errors := count_errors(steps)
	accuracy := f64(length - errors) / f64(length)
	return Stats{
		time_ms   = time_ms,
		speed     = speed,
		length    = length,
		errors    = errors,
		accuracy  = accuracy,
		histogram = histogram_from_steps(steps[1:]),
	}
}

// Typing editor state machine.
Text_Input :: struct {
	settings: cfg.Text_Input_Settings,
	chars:    []rune,
	steps:    [dynamic]Step,
	garbage:  sa.Small_Array(GARBAGE_BUFFER_LEN, Step),
	typo:     bool,
}

// Initializes Text_Input from a UTF-8 prompt string using `allocator` (arena-friendly).
@(require_results)
text_input_make :: proc(
	text: string,
	settings: cfg.Text_Input_Settings,
	allocator := context.allocator,
) -> Text_Input {
	n := uni.code_point_length(text)
	chars := make([]rune, n, allocator)
	idx := 0
	for r in text {
		chars[idx] = r
		idx += 1
	}
	return Text_Input{
		settings = settings,
		chars    = chars,
		steps    = make([dynamic]Step, 0, n, allocator),
	}
}

text_input_reset :: proc "contextless" (ti: ^Text_Input) {
	clear(&ti.steps)
	sa.clear(&ti.garbage)
	ti.typo = false
}

@(require_results)
text_input_pos :: proc "contextless" (ti: ^Text_Input) -> int {
	return len(ti.steps)
}

@(require_results)
text_input_completed :: proc "contextless" (ti: ^Text_Input) -> bool {
	return len(ti.steps) == len(ti.chars)
}

@(require_results)
text_input_on_input :: proc(
	ti: ^Text_Input,
	input_type: Input_Type,
	time_stamp: f64,
	code_point: rune,
	time_to_type: f64,
) -> Feedback {
	switch input_type {
	case .Append_Char:
		return text_input_append_char(ti, time_stamp, code_point, time_to_type)
	case .Append_Line_Break:
		return text_input_append_char(ti, time_stamp, 0x0020, time_to_type)
	case .Clear_Char:
		return text_input_clear_char(ti)
	case .Clear_Word:
		return text_input_clear_word(ti)
	}
	return .Failed
}

@(require_results)
text_input_clear_char :: proc(ti: ^Text_Input) -> Feedback {
	if sa.len(ti.garbage) > 0 {
		sa.pop_back(&ti.garbage)
	}
	ti.typo = true
	return .Succeeded
}

@(require_results)
text_input_clear_word :: proc(ti: ^Text_Input) -> Feedback {
	sa.clear(&ti.garbage)
	for len(ti.steps) > 0 && ti.chars[len(ti.steps) - 1] != 0x0020 {
		pop(&ti.steps)
	}
	ti.typo = true
	return .Succeeded
}

@(private)
matches_expected :: proc "contextless" (expected: rune, typed: rune) -> bool {
	if expected == typed {
		return true
	}
	if rep, ok := uni.replace(expected); ok && rep == typed {
		return true
	}
	return false
}

@(require_results)
text_input_append_char :: proc(
	ti: ^Text_Input,
	time_stamp: f64,
	code_point: rune,
	time_to_type: f64,
) -> Feedback {
	if text_input_completed(ti) {
		return .Failed
	}

	pos := len(ti.steps)
	expected := ti.chars[pos]

	// Space handling when not expecting space.
	if expected != 0x0020 && code_point == 0x0020 {
		if ti.settings.space_skips_words && ((pos > 0 && ti.chars[pos - 1] != 0x0020) || ti.typo) {
			skip_word(ti, time_stamp)
			return .Recovered
		}
		if sa.len(ti.garbage) == 0 && !ti.typo {
			return .Succeeded
		}
	}

	if matches_expected(expected, code_point) && (ti.settings.forgive_errors || sa.len(ti.garbage) == 0) {
		was_typo := ti.typo
		append(&ti.steps, Step{
			time_stamp   = time_stamp,
			code_point   = code_point,
			time_to_type = time_to_type,
			typo         = was_typo,
		})
		sa.clear(&ti.garbage)
		ti.typo = false
		return was_typo ? .Recovered : .Succeeded
	}

	ti.typo = true
	if !ti.settings.stop_on_error || ti.settings.forgive_errors {
		if sa.len(ti.garbage) < GARBAGE_BUFFER_LEN {
			sa.push_back(&ti.garbage, Step{
				time_stamp   = time_stamp,
				code_point   = code_point,
				time_to_type = time_to_type,
				typo         = false,
			})
		}
	}
	if ti.settings.forgive_errors && (handle_replaced_char(ti) || handle_skipped_char(ti)) {
		return .Recovered
	}
	return .Failed
}

@(private)
skip_word :: proc(ti: ^Text_Input, time_stamp: f64) {
	for len(ti.steps) < len(ti.chars) && ti.chars[len(ti.steps)] != 0x0020 {
		cp := ti.chars[len(ti.steps)]
		append(&ti.steps, Step{
			time_stamp   = time_stamp,
			code_point   = cp,
			time_to_type = 0,
			typo         = true,
		})
	}
	if len(ti.steps) < len(ti.chars) && ti.chars[len(ti.steps)] == 0x0020 {
		append(&ti.steps, Step{
			time_stamp   = time_stamp,
			code_point   = 0x0020,
			time_to_type = 0,
			typo         = false,
		})
	}
	sa.clear(&ti.garbage)
	ti.typo = false
}

@(private)
handle_replaced_char :: proc(ti: ^Text_Input) -> bool {
	pos := len(ti.steps)
	if pos + RECOVER_BUFFER_LEN + 1 > len(ti.chars) || sa.len(ti.garbage) < RECOVER_BUFFER_LEN + 1 {
		return false
	}
	for i in 0 ..< RECOVER_BUFFER_LEN {
		if ti.chars[pos + i + 1] != ti.garbage.data[i + 1].code_point {
			return false
		}
	}
	append(&ti.steps, Step{
		time_stamp   = ti.garbage.data[0].time_stamp,
		code_point   = ti.chars[pos],
		time_to_type = 0,
		typo         = true,
	})
	for i in 1 ..< sa.len(ti.garbage) {
		append(&ti.steps, ti.garbage.data[i])
	}
	sa.clear(&ti.garbage)
	ti.typo = false
	return true
}

@(private)
handle_skipped_char :: proc(ti: ^Text_Input) -> bool {
	pos := len(ti.steps)
	if pos + RECOVER_BUFFER_LEN + 1 > len(ti.chars) || sa.len(ti.garbage) < RECOVER_BUFFER_LEN {
		return false
	}
	for i in 0 ..< RECOVER_BUFFER_LEN {
		if ti.chars[pos + i + 1] != ti.garbage.data[i].code_point {
			return false
		}
	}
	append(&ti.steps, Step{
		time_stamp   = ti.garbage.data[0].time_stamp,
		code_point   = ti.chars[pos],
		time_to_type = 0,
		typo         = true,
	})
	for i in 0 ..< sa.len(ti.garbage) {
		append(&ti.steps, ti.garbage.data[i])
	}
	sa.clear(&ti.garbage)
	ti.typo = false
	return true
}
