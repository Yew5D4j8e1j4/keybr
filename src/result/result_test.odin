package keybr_result

import "core:testing"
import phon "keybr:phonetic"
import cfg "keybr:settings"
import ti "keybr:textinput"

@(test)
test_result_scoring_and_validation :: proc(t: ^testing.T) {
	hist := ti.histogram_from_samples([]ti.Sample{
		{code_point = 'e', hit_count = 4, miss_count = 0, time_to_type = 200},
		{code_point = 'n', hit_count = 3, miss_count = 1, time_to_type = 250},
		{code_point = 't', hit_count = 3, miss_count = 0, time_to_type = 180},
	})
	// 50 chars in 10,000 ms -> 300 CPM (60 WPM), 1 error -> accuracy 0.98.
	// score = ((300 * 3) / (1 + 1)) * (50 / 50) = 450.
	r := result_make(.EN_US, .Generated, 1_700_000_000_000, 50, 10_000, 1, hist)
	testing.expect(t, result_validate(&r))
	testing.expect_value(t, r.speed, 300.0)
	testing.expect_value(t, measure_speed(r.speed, cfg.Speed_Unit.WPM), 60.0)
	testing.expect_value(t, r.accuracy, 0.98)
	testing.expect_value(t, r.score, 450.0)

	// Too short (< 10 chars) -> invalid.
	r_short := result_make(.EN_US, .Generated, 1_700_000_000_000, 9, 5_000, 0, hist)
	testing.expect(t, !result_validate(&r_short))
}

@(test)
test_summary_streaks_and_key_stats :: proc(t: ^testing.T) {
	letters := []phon.Letter{{'e', 0.5}, {'n', 0.3}, {'t', 0.2}}
	kmap := key_stats_map_make(letters)
	summary: Summary_Stats
	streaks: Streak_Tracker

	hist1 := ti.histogram_from_samples([]ti.Sample{
		{code_point = 'e', hit_count = 5, miss_count = 0, time_to_type = 300},
		{code_point = 'n', hit_count = 5, miss_count = 0, time_to_type = 400},
		{code_point = 't', hit_count = 5, miss_count = 0, time_to_type = 500},
	})
	r1 := result_make(.EN_US, .Generated, 1000, 50, 10_000, 0, hist1)
	summary_append(&summary, &r1)
	streak_append(&streaks, r1.accuracy)
	key_stats_map_append(&kmap, &r1)

	hist2 := ti.histogram_from_samples([]ti.Sample{
		{code_point = 'e', hit_count = 5, miss_count = 0, time_to_type = 200},
		{code_point = 'n', hit_count = 5, miss_count = 1, time_to_type = 300},
		{code_point = 't', hit_count = 5, miss_count = 0, time_to_type = 400},
	})
	// 1 error in 50 -> 0.98 accuracy (breaks 100%, continues 97% and 95%).
	r2 := result_make(.EN_US, .Generated, 2000, 50, 8_000, 1, hist2)
	summary_append(&summary, &r2)
	streak_append(&streaks, r2.accuracy)
	key_stats_map_append(&kmap, &r2)

	testing.expect_value(t, summary.count, u64(2))
	testing.expect_value(t, streaks.cur[0], u32(0)) // 100% cascaded into 97%
	testing.expect_value(t, streaks.cur[1], u32(2)) // 97% absorbed r1 + r2
	testing.expect_value(t, streaks.cur[2], u32(0)) // 95% not started separately
	testing.expect_value(t, streaks.best[0], u32(1))

	ke, ok_e := key_stats_map_get(&kmap, 'e')
	testing.expect(t, ok_e)
	// Smoothed: 0.1 * 200 + 0.9 * 300 = 290.
	testing.expect_value(t, ke.time_to_type, 290.0)
	testing.expect_value(t, ke.best_time_to_type, 290.0)
	testing.expect(t, confidence_of(175.0, ke.best_time_to_type, ke.has_time) > 1.0)
}

@(test)
test_upstream_accuracy_streaks :: proc(t: ^testing.T) {
	// 1. Increasing: [0.95, 0.95, 0.97, 0.97, 1.0, 1.0] -> cur = [2, 4, 6].
	s1: Streak_Tracker
	for acc in ([?]f64{0.95, 0.95, 0.97, 0.97, 1.0, 1.0}) {
		streak_append(&s1, acc)
	}
	testing.expect_value(t, s1.cur[0], u32(2))
	testing.expect_value(t, s1.cur[1], u32(4))
	testing.expect_value(t, s1.cur[2], u32(6))
	streak_end(&s1)
	testing.expect_value(t, s1.best[0], u32(2))
	testing.expect_value(t, s1.best[1], u32(4))
	testing.expect_value(t, s1.best[2], u32(6))

	// 2. Mixed: [1.0, 1.0, 0.1, 1.0] -> best = [100%: 2, 97%: 1, 95%: 0].
	s2: Streak_Tracker
	for acc in ([?]f64{1.0, 1.0, 0.1, 1.0}) {
		streak_append(&s2, acc)
	}
	streak_end(&s2)
	testing.expect_value(t, s2.best[0], u32(2))
	testing.expect_value(t, s2.best[1], u32(1))
	testing.expect_value(t, s2.best[2], u32(0))

	// 3. One streak: [0.1, 0.97, 0.1] -> best = [0, 1, 0].
	s3: Streak_Tracker
	for acc in ([?]f64{0.1, 0.97, 0.1}) {
		streak_append(&s3, acc)
	}
	streak_end(&s3)
	testing.expect_value(t, s3.best[0], u32(0))
	testing.expect_value(t, s3.best[1], u32(1))
	testing.expect_value(t, s3.best[2], u32(0))

	// 4. Two streaks: [0.97, 1.0] -> best = [1, 2, 0].
	s4: Streak_Tracker
	streak_append(&s4, 0.97)
	streak_append(&s4, 1.0)
	streak_end(&s4)
	testing.expect_value(t, s4.best[0], u32(1))
	testing.expect_value(t, s4.best[1], u32(2))
	testing.expect_value(t, s4.best[2], u32(0))
}
