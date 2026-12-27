package keybr_profile

// Streaming profile analytics: exact all-time/today summary, accuracy streaks,
// fixed 4,096-bucket pair-merging chart series (64 KB, covers any history size),
// and arena-backed per-day calendar stats (~4 KB real RAM/year via virtual.Arena).
// Ported from packages/page-profile & keybr-chart data layer in idiomatic Odin.

import kb "keybr:keyboard"
import phon "keybr:phonetic"
import res "keybr:result"

CHART_BUCKETS_MAX :: 4096

Chart_Bucket :: struct {
	count:        u32,
	speed_sum:    f32,
	speed_min:    f32,
	speed_max:    f32,
	accuracy_sum: f32,
}

// Fixed 4,096-bucket chart series. When full, neighbouring pairs merge and
// `bucket_width` doubles so every result in an arbitrarily large history is
// represented with exact sum, min, and max.
Chart_Series :: struct {
	buckets:      [CHART_BUCKETS_MAX]Chart_Bucket,
	bucket_count: int,
	bucket_width: u64,
	total_count:  u64,
}

@(require_results)
chart_series_make :: proc "contextless" () -> Chart_Series {
	return Chart_Series{bucket_width = 1}
}

chart_series_add :: proc "contextless" (cs: ^Chart_Series, speed_cpm: f64, accuracy: f64) {
	if cs.bucket_width == 0 {
		cs.bucket_width = 1
	}
	if cs.bucket_count == CHART_BUCKETS_MAX && (cs.total_count % cs.bucket_width) == 0 {
		half := CHART_BUCKETS_MAX / 2
		for i in 0 ..< half {
			a := cs.buckets[2 * i]
			b := cs.buckets[2 * i + 1]
			cs.buckets[i] = Chart_Bucket{
				count        = a.count + b.count,
				speed_sum    = a.speed_sum + b.speed_sum,
				speed_min    = min(a.speed_min, b.speed_min),
				speed_max    = max(a.speed_max, b.speed_max),
				accuracy_sum = a.accuracy_sum + b.accuracy_sum,
			}
		}
		cs.bucket_count = half
		cs.bucket_width *= 2
	}

	idx := int(cs.total_count / cs.bucket_width)
	sp := f32(speed_cpm)
	ac := f32(accuracy)
	if idx >= cs.bucket_count {
		cs.buckets[idx] = Chart_Bucket{
			count        = 1,
			speed_sum    = sp,
			speed_min    = sp,
			speed_max    = sp,
			accuracy_sum = ac,
		}
		cs.bucket_count = idx + 1
	} else {
		b := &cs.buckets[idx]
		b.count += 1
		b.speed_sum += sp
		b.speed_min = min(b.speed_min, sp)
		b.speed_max = max(b.speed_max, sp)
		b.accuracy_sum += ac
	}
	cs.total_count += 1
}

Day_Stats :: struct {
	day_index: i32, // days since Unix epoch (in local timezone offset)
	summary:   res.Summary_Stats,
}

// Streaming profile fold for one selected layout (or layout family).
Profile_Fold :: struct {
	filter_layout:       kb.Layout_Id,
	filter_by_family:    bool, // true = practice family filter, false = profile exact-layout filter
	tz_offset_seconds:   i64,  // local timezone offset from UTC in seconds
	today_day_index:     i32,
	all_time:            res.Summary_Stats,
	today:               res.Summary_Stats,
	streaks:             res.Streak_Tracker,
	key_stats:           res.Key_Stats_Map,
	speed_series:        Chart_Series,
	days:                map[i32]Day_Stats,
}

@(require_results)
day_index_from_ms :: proc "contextless" (time_stamp_ms: u64, tz_offset_seconds: i64) -> i32 {
	sec := i64(time_stamp_ms / 1000) + tz_offset_seconds
	if sec >= 0 {
		return i32(sec / 86_400)
	}
	return i32((sec - 86_399) / 86_400)
}

@(require_results)
profile_fold_make :: proc(
	layout: kb.Layout_Id,
	filter_by_family: bool,
	letters: []phon.Letter,
	now_ms: u64,
	tz_offset_seconds: i64 = 0,
	allocator := context.allocator,
) -> Profile_Fold {
	return Profile_Fold{
		filter_layout     = layout,
		filter_by_family  = filter_by_family,
		tz_offset_seconds = tz_offset_seconds,
		today_day_index   = day_index_from_ms(now_ms, tz_offset_seconds),
		key_stats         = res.key_stats_map_make(letters),
		speed_series      = chart_series_make(),
		days              = make(map[i32]Day_Stats, 64, allocator),
	}
}

@(require_results)
profile_matches_layout :: proc "contextless" (pf: ^Profile_Fold, layout: kb.Layout_Id) -> bool {
	if !pf.filter_by_family {
		return layout == pf.filter_layout
	}
	return kb.layout_info(layout).family == kb.layout_info(pf.filter_layout).family
}

// Feeds one decoded Result into the streaming profile fold.
profile_fold_append :: proc(pf: ^Profile_Fold, r: ^res.Result) {
	if !profile_matches_layout(pf, r.layout) {
		return
	}
	if !res.result_validate(r) {
		return
	}
	res.summary_append(&pf.all_time, r)
	res.streak_append(&pf.streaks, r.accuracy)
	res.key_stats_map_append(&pf.key_stats, r)
	chart_series_add(&pf.speed_series, r.speed, r.accuracy)

	day_idx := day_index_from_ms(r.time_stamp, pf.tz_offset_seconds)
	if day_idx == pf.today_day_index {
		res.summary_append(&pf.today, r)
	}
	ds := pf.days[day_idx] or_else Day_Stats{day_index = day_idx}
	res.summary_append(&ds.summary, r)
	pf.days[day_idx] = ds
}
