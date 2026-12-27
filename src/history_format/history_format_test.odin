package keybr_history_format

import "core:testing"
import codec "keybr:codec"
import res "keybr:result"
import ti "keybr:textinput"

@(test)
test_binary_roundtrip_and_chunked_streaming :: proc(t: ^testing.T) {
	buf: [4096]byte
	w := codec.writer_make(buf[:])
	testing.expect_value(t, write_header(&w), Format_Error.None)

	hist := ti.histogram_from_samples([]ti.Sample{
		{code_point = 'e', hit_count = 10, miss_count = 1, time_to_type = 210},
		{code_point = 'n', hit_count = 8, miss_count = 0, time_to_type = 240},
		{code_point = 't', hit_count = 9, miss_count = 2, time_to_type = 195},
	})
	orig := [3]res.Result{
		res.result_make(.EN_US, .Generated, 1_700_000_000_000, 100, 20_000, 3, hist),
		res.result_make(.EN_DVORAK, .Natural, 1_700_000_060_000, 120, 18_000, 1, hist),
		res.result_make(.DE_DE, .Numbers, 1_700_000_120_000, 50, 9_000, 0, hist),
	}
	for &r in orig {
		testing.expect_value(t, write_result(&w, &r), Format_Error.None)
	}
	encoded := codec.writer_bytes(w)

	// Feed 7 bytes at a time to stress-test record splits across chunk boundaries!
	Acc :: struct {
		items: [3]res.Result,
		count: int,
	}
	acc: Acc
	dec: Stream_Decoder
	for pos := 0; pos < len(encoded); pos += 7 {
		end := min(pos + 7, len(encoded))
		err := stream_feed(&dec, encoded[pos:end], &acc, proc(r: ^res.Result, ud: rawptr) {
			a := (^Acc)(ud)
			a.items[a.count] = r^
			a.count += 1
		})
		testing.expect_value(t, err, Format_Error.None)
	}
	testing.expect_value(t, stream_finish(&dec), Format_Error.None)
	testing.expect_value(t, acc.count, 3)

	for i in 0 ..< 3 {
		testing.expect_value(t, acc.items[i].layout, orig[i].layout)
		testing.expect_value(t, acc.items[i].text_type, orig[i].text_type)
		testing.expect_value(t, acc.items[i].time_stamp, orig[i].time_stamp)
		testing.expect_value(t, acc.items[i].length, orig[i].length)
		testing.expect_value(t, acc.items[i].time_ms, orig[i].time_ms)
		testing.expect_value(t, acc.items[i].errors, orig[i].errors)
	}

	// Verify truncated tail is caught cleanly.
	dec_trunc: Stream_Decoder
	err_t := stream_feed(&dec_trunc, encoded[:len(encoded) - 3], &acc, proc(r: ^res.Result, ud: rawptr) {})
	testing.expect_value(t, err_t, Format_Error.None)
	testing.expect_value(t, stream_finish(&dec_trunc), Format_Error.Truncated_Record)
}

@(test)
test_recover_merge_and_json_export :: proc(t: ^testing.T) {
	// 1. Recover drops one impossible sample (< 40ms) and keeps the 3 valid ones.
	bad_hist := ti.histogram_from_samples([]ti.Sample{
		{code_point = 'a', hit_count = 1, miss_count = 0, time_to_type = 10}, // invalid: too fast
		{code_point = 'e', hit_count = 5, miss_count = 0, time_to_type = 200},
		{code_point = 'n', hit_count = 5, miss_count = 0, time_to_type = 220},
		{code_point = 't', hit_count = 5, miss_count = 0, time_to_type = 210},
	})
	bad_r := res.result_make(.EN_US, .Generated, 1_700_000_000_000, 50, 10_000, 0, bad_hist)
	testing.expect(t, !res.result_validate(&bad_r))
	rec, ok_rec := recover_result(&bad_r)
	testing.expect(t, ok_rec)
	testing.expect_value(t, rec.complexity, 3)

	// 2. Merge deduplicates overlapping local + remote results in chronological order.
	r1 := rec
	r2 := res.result_make(.EN_US, .Generated, 1_700_000_060_000, 60, 11_000, 1, rec.histogram)
	r3 := res.result_make(.EN_US, .Generated, 1_700_000_120_000, 70, 12_000, 0, rec.histogram)
	merged := merge_results([]res.Result{r1, r3}, []res.Result{r2, r1}, context.temp_allocator)
	testing.expect_value(t, len(merged), 3)
	testing.expect_value(t, merged[0].time_stamp, r1.time_stamp)
	testing.expect_value(t, merged[1].time_stamp, r2.time_stamp)
	testing.expect_value(t, merged[2].time_stamp, r3.time_stamp)

	// 3. JSON export succeeds cleanly.
	raw_json, jerr := results_to_json(merged, context.temp_allocator)
	testing.expect_value(t, jerr, nil)
	testing.expect(t, len(raw_json) > 50)
	free_all(context.temp_allocator)
}
