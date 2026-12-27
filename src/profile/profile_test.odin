package keybr_profile

import "core:mem/virtual"
import "core:testing"
import phon "keybr:phonetic"
import res "keybr:result"
import ti "keybr:textinput"

@(test)
test_chart_series_bucket_merging :: proc(t: ^testing.T) {
	cs := chart_series_make()
	// Feed 10,000 results (> 4096) to trigger two pair-merges (width 1 -> 2 -> 4).
	for i in 0 ..< 10_000 {
		chart_series_add(&cs, f64(100 + (i % 200)), 0.98)
	}
	testing.expect_value(t, cs.total_count, u64(10_000))
	testing.expect_value(t, cs.bucket_width, u64(4))
	testing.expect_value(t, cs.bucket_count, 2500)

	// Verify exact total count across all merged buckets and exact min/max.
	total: u64 = 0
	gmin: f32 = 1e9
	gmax: f32 = -1e9
	for i in 0 ..< cs.bucket_count {
		b := cs.buckets[i]
		total += u64(b.count)
		gmin = min(gmin, b.speed_min)
		gmax = max(gmax, b.speed_max)
	}
	testing.expect_value(t, total, u64(10_000))
	testing.expect_value(t, gmin, f32(100))
	testing.expect_value(t, gmax, f32(299))
}

@(test)
test_profile_fold_exact_vs_family_and_calendar :: proc(t: ^testing.T) {
	arena: virtual.Arena
	_ = virtual.arena_init_growing(&arena)
	defer virtual.arena_destroy(&arena)
	alloc := virtual.arena_allocator(&arena)

	letters := []phon.Letter{{'e', 0.5}, {'n', 0.3}, {'t', 0.2}}
	hist := ti.histogram_from_samples([]ti.Sample{
		{code_point = 'e', hit_count = 5, miss_count = 0, time_to_type = 200},
		{code_point = 'n', hit_count = 5, miss_count = 0, time_to_type = 220},
		{code_point = 't', hit_count = 5, miss_count = 0, time_to_type = 210},
	})

	day0_ms := u64(1_700_000_000_000)
	day1_ms := day0_ms + 86_400_000

	// Exact-layout profile fold for EN_US.
	pf := profile_fold_make(.EN_US, false, letters, day1_ms, 0, alloc)
	r0 := res.result_make(.EN_US, .Generated, day0_ms, 50, 10_000, 0, hist)
	r1 := res.result_make(.EN_UK, .Generated, day1_ms, 50, 10_000, 0, hist) // same qwerty family, different layout
	r2 := res.result_make(.EN_US, .Generated, day1_ms, 50, 8_000, 1, hist)

	profile_fold_append(&pf, &r0)
	profile_fold_append(&pf, &r1)
	profile_fold_append(&pf, &r2)

	testing.expect_value(t, pf.all_time.count, u64(2)) // EN_UK excluded
	testing.expect_value(t, pf.today.count, u64(1))
	testing.expect_value(t, len(pf.days), 2)
}
