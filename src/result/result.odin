package keybr_result

// Lesson Result validation & scoring, speed unit conversion, O(1)-memory
// streaming Summary_Stats, Accuracy_Streaks, and per-key Key_Stats with
// exponential smoothing (alpha = 0.1) and a 30-sample ring for learning rate.
// Ported from packages/keybr-result in idiomatic Odin.

import sa "core:container/small_array"
import "core:math"
import kb "keybr:keyboard"
import kmath "keybr:math"
import phon "keybr:phonetic"
import cfg "keybr:settings"
import ti "keybr:textinput"

RECENT_SAMPLES_MAX :: 30
KEY_STATS_MAX      :: 128

Text_Type :: enum u8 {
	Generated = 1,
	Natural   = 2,
	Numbers   = 3,
	Code      = 4,
}

@(require_results)
text_type_from_xid :: proc "contextless" (xid: u8) -> (tt: Text_Type, ok: bool) {
	switch xid {
	case 1:
		return .Generated, true
	case 2:
		return .Natural, true
	case 3:
		return .Numbers, true
	case 4:
		return .Code, true
	case:
		return .Generated, false
	}
}

@(require_results)
speed_unit_factor :: proc "contextless" (unit: cfg.Speed_Unit) -> f64 {
	switch unit {
	case .WPM:
		return 1.0 / 5.0
	case .WPS:
		return 1.0 / 300.0
	case .CPM:
		return 1.0
	case .CPS:
		return 1.0 / 60.0
	}
	return 1.0
}

@(require_results)
measure_speed :: proc "contextless" (cpm: f64, unit: cfg.Speed_Unit) -> f64 {
	return cpm * speed_unit_factor(unit)
}

// Converts time-to-type in ms to typing speed in CPM.
@(require_results)
time_to_speed :: proc "contextless" (ms: f64) -> f64 {
	if math.is_nan(ms) || math.is_inf(ms, 0) || ms == 0 {
		return 0
	}
	return (60.0 * 1000.0) / ms
}

// Converts typing speed in CPM to time-to-type in ms.
@(require_results)
speed_to_time :: proc "contextless" (cpm: f64) -> f64 {
	if math.is_nan(cpm) || math.is_inf(cpm, 0) || cpm == 0 {
		return 0
	}
	return (60.0 * 1000.0) / cpm
}

Result_Filter :: struct {
	min_length:     u32,
	min_time_ms:    u32,
	min_complexity: int,
	min_speed:      f64,
	max_speed:      f64,
}

DEFAULT_RESULT_FILTER :: Result_Filter{
	min_length     = 10,
	min_time_ms    = 1000,
	min_complexity = 1,
	min_speed      = 1.0,
	max_speed      = math.INF_F64,
}

Result :: struct {
	layout:     kb.Layout_Id,
	text_type:  Text_Type,
	time_stamp: u64, // Unix epoch ms
	length:     u32,
	time_ms:    u32,
	errors:     u32,
	complexity: int,
	speed:      f64, // CPM
	accuracy:   f64, // [0, 1]
	score:      f64,
	histogram:  ti.Histogram,
}

@(require_results)
result_make :: proc "contextless" (
	layout: kb.Layout_Id,
	text_type: Text_Type,
	time_stamp: u64,
	length: u32,
	time_ms: u32,
	errors: u32,
	histogram: ti.Histogram,
) -> Result {
	complexity := ti.histogram_complexity(histogram)
	speed, accuracy, score: f64
	if length > 0 && time_ms > 0 && complexity > 0 {
		speed = (f64(length) / (f64(time_ms) / 1000.0)) * 60.0
		accuracy = f64(length - errors) / f64(length)
		score = ((speed * f64(complexity)) / f64(errors + 1)) * (f64(length) / 50.0)
	}
	return Result{
		layout     = layout,
		text_type  = text_type,
		time_stamp = time_stamp,
		length     = length,
		time_ms    = time_ms,
		errors     = errors,
		complexity = complexity,
		speed      = speed,
		accuracy   = accuracy,
		score      = score,
		histogram  = histogram,
	}
}

@(require_results)
result_from_stats :: proc "contextless" (
	layout: kb.Layout_Id,
	text_type: Text_Type,
	time_stamp: u64,
	stats: ti.Stats,
) -> Result {
	return result_make(
		layout,
		text_type,
		time_stamp,
		stats.length,
		stats.time_ms,
		stats.errors,
		stats.histogram,
	)
}

@(require_results)
result_validate :: proc "contextless" (r: ^Result, filter: Result_Filter = DEFAULT_RESULT_FILTER) -> bool {
	return r.length >= filter.min_length &&
		r.time_ms >= filter.min_time_ms &&
		r.complexity >= filter.min_complexity &&
		r.speed >= filter.min_speed &&
		r.speed <= filter.max_speed &&
		ti.histogram_validate(r.histogram)
}

// Running summary metric (last, delta from prior avg, min, max, avg). ZII-friendly.
Metric :: struct {
	count: u64,
	sum:   f64,
	last:  f64,
	delta: f64,
	min:   f64,
	max:   f64,
	avg:   f64,
}

metric_append :: proc "contextless" (m: ^Metric, value: f64) {
	m.count += 1
	if m.count == 1 {
		m.last = value
		m.delta = value
		m.sum = value
		m.min = value
		m.max = value
		m.avg = value
	} else {
		m.last = value
		m.delta = value - m.avg
		m.sum += value
		m.min = min(m.min, value)
		m.max = max(m.max, value)
		m.avg = m.sum / f64(m.count)
	}
}

// Running summary across all valid results. ZII-friendly, zero allocations.
Summary_Stats :: struct {
	count:        u64,
	total_length: u64,
	total_time:   u64, // ms
	total_errors: u64,
	speed:        Metric,
	accuracy:     Metric,
	score:        Metric,
}

summary_append :: proc "contextless" (s: ^Summary_Stats, r: ^Result) {
	s.count += 1
	s.total_length += u64(r.length)
	s.total_time += u64(r.time_ms)
	s.total_errors += u64(r.errors)
	metric_append(&s.speed, r.speed)
	metric_append(&s.accuracy, r.accuracy)
	metric_append(&s.score, r.score)
}

// O(1)-memory accuracy streak tracker for levels 100%, 97%, 95%.
// Mirrors upstream MutableStreakList's exact cascade semantics using integer
// counts instead of storing Result slices.
Streak_Tracker :: struct {
	cur:  [4]u32, // [0]=100%, [1]=97%, [2]=95%, [3]=bottom(0%)
	best: [3]u32, // longest streak per level [100%, 97%, 95%]
}

@(rodata)
STREAK_LEVELS := [4]f64{1.0, 0.97, 0.95, 0.0}

@(private)
streak_accept_best :: proc "contextless" (st: ^Streak_Tracker, level: f64, count: u32) {
	if count == 0 {
		return
	}
	for i in 0 ..< 3 {
		if level >= STREAK_LEVELS[i] && count >= st.best[i] {
			st.best[i] = count
			return
		}
	}
}

@(private)
streak_append_level :: proc "contextless" (st: ^Streak_Tracker, idx: int, accuracy: f64) -> bool {
	next_len: u32 = idx > 0 ? st.cur[idx - 1] : 0
	started := st.cur[idx] > next_len

	if idx > 0 && streak_append_level(st, idx - 1, accuracy) {
		if started {
			st.cur[idx] += 1
		}
		return true
	}

	if !started {
		st.cur[idx] += next_len
	}
	if idx > 0 {
		st.cur[idx - 1] = 0
	}

	if accuracy >= STREAK_LEVELS[idx] {
		st.cur[idx] += 1
		return true
	}

	if started && st.cur[idx] > 0 && idx < 3 {
		streak_accept_best(st, STREAK_LEVELS[idx], st.cur[idx])
	}
	return false
}

streak_append :: proc "contextless" (st: ^Streak_Tracker, accuracy: f64) {
	_ = streak_append_level(st, 3, accuracy)
}

// Finalizes active streaks into `st.best` (matching upstream MutableStreakList.end).
streak_end :: proc "contextless" (st: ^Streak_Tracker) {
	for i in 0 ..< 3 {
		if st.cur[i] > 0 {
			streak_accept_best(st, STREAK_LEVELS[i], st.cur[i])
		}
	}
}

// Single per-key sample kept in the 30-sample rolling ring for learning rate.
Key_Sample :: struct {
	index:                u32,
	time_stamp:           u64,
	hit_count:            u32,
	miss_count:           u32,
	time_to_type:         u32,
	filtered_time_to_type: f64,
}

// Per-key running statistics (exponential filter alpha = 0.1 + 30-sample ring).
Key_Stats :: struct {
	letter:            phon.Letter,
	filter:            kmath.Filter,
	has_time:          bool,
	time_to_type:      f64,
	best_time_to_type: f64,
	total_samples:     u32,
	total_hits:        u64,
	total_misses:      u64,
	recent:            [RECENT_SAMPLES_MAX]Key_Sample,
	recent_head:       int, // next write slot
	recent_count:      int,
}

@(require_results)
key_stats_make :: proc "contextless" (letter: phon.Letter) -> Key_Stats {
	return Key_Stats{
		letter = letter,
		filter = kmath.filter_make(0.1),
	}
}

key_stats_append :: proc "contextless" (ks: ^Key_Stats, result_index: u32, r: ^Result) {
	sample, ok := ti.histogram_get(r.histogram, ks.letter.code_point)
	if !ok || sample.time_to_type == 0 {
		return
	}
	filtered := kmath.filter_add(&ks.filter, f64(sample.time_to_type))
	ks.time_to_type = filtered
	if !ks.has_time || filtered < ks.best_time_to_type {
		ks.best_time_to_type = filtered
		ks.has_time = true
	}
	ks.total_samples += 1
	ks.total_hits += u64(sample.hit_count)
	ks.total_misses += u64(sample.miss_count)
	ks.recent[ks.recent_head] = Key_Sample{
		index                 = result_index,
		time_stamp            = r.time_stamp,
		hit_count             = sample.hit_count,
		miss_count            = sample.miss_count,
		time_to_type          = sample.time_to_type,
		filtered_time_to_type = filtered,
	}
	ks.recent_head = (ks.recent_head + 1) % RECENT_SAMPLES_MAX
	if ks.recent_count < RECENT_SAMPLES_MAX {
		ks.recent_count += 1
	}
}

// Copies the up-to-30 most recent samples in chronological order into `dst`.
@(require_results)
key_stats_recent_samples :: proc "contextless" (ks: ^Key_Stats, dst: ^[RECENT_SAMPLES_MAX]Key_Sample) -> []Key_Sample {
	n := ks.recent_count
	if n == 0 {
		return nil
	}
	start := (ks.recent_head - n + RECENT_SAMPLES_MAX) % RECENT_SAMPLES_MAX
	for i in 0 ..< n {
		dst[i] = ks.recent[(start + i) % RECENT_SAMPLES_MAX]
	}
	return dst[:n]
}

// Fixed-size O(alphabet) map of Key_Stats. Zero heap allocations.
Key_Stats_Map :: struct {
	keys:         sa.Small_Array(KEY_STATS_MAX, Key_Stats),
	result_count: u32,
}

@(require_results)
key_stats_map_make :: proc "contextless" (letters: []phon.Letter) -> Key_Stats_Map {
	m: Key_Stats_Map
	for l in letters {
		if sa.len(m.keys) < KEY_STATS_MAX {
			sa.push_back(&m.keys, key_stats_make(l))
		}
	}
	return m
}

key_stats_map_append :: proc "contextless" (m: ^Key_Stats_Map, r: ^Result) {
	idx := m.result_count
	for i in 0 ..< sa.len(m.keys) {
		key_stats_append(&m.keys.data[i], idx, r)
	}
	m.result_count += 1
}

@(require_results)
key_stats_map_get :: proc "contextless" (m: ^Key_Stats_Map, cp: rune) -> (^Key_Stats, bool) {
	for i in 0 ..< sa.len(m.keys) {
		if m.keys.data[i].letter.code_point == cp {
			return &m.keys.data[i], true
		}
	}
	return nil, false
}

// Confidence = target_time / time_to_type (returns 0 if uncalibrated).
@(require_results)
confidence_of :: proc "contextless" (target_speed_cpm: f64, time_to_type_ms: f64, has_time: bool) -> f64 {
	if !has_time || time_to_type_ms <= 0 || target_speed_cpm <= 0 {
		return 0
	}
	target_time := speed_to_time(target_speed_cpm)
	return target_time / time_to_type_ms
}
