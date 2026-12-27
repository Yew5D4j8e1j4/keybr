package keybr_history_format

// Result recovery (matching upstream keybr-result/lib/recover.ts),
// chronological merge/deduplication for local<->remote sync, and
// 1:1 keybr.com JSON export/import (typing-data.json).

import sa "core:container/small_array"
import "core:encoding/json"
import "core:fmt"
import "core:slice"
import "core:strconv"
import "core:time"
import kb "keybr:keyboard"
import res "keybr:result"
import ti "keybr:textinput"

// Attempts to recover an invalid Result by filtering out invalid histogram
// samples (too fast < 40ms or too slow > 12000ms), matching upstream recoverResults.
@(require_results)
recover_result :: proc(r: ^res.Result) -> (out: res.Result, ok: bool) {
	if res.result_validate(r) {
		return r^, true
	}
	valid_buf: [ti.HISTOGRAM_MAX]ti.Sample
	n := 0
	for i in 0 ..< sa.len(r.histogram.samples) {
		s := r.histogram.samples.data[i]
		if ti.validate_sample(s) {
			valid_buf[n] = s
			n += 1
		}
	}
	hist := ti.histogram_from_samples(valid_buf[:n])
	recovered := res.result_make(
		r.layout,
		r.text_type,
		r.time_stamp,
		r.length,
		r.time_ms,
		r.errors,
		hist,
	)
	if res.result_validate(&recovered) {
		return recovered, true
	}
	return {}, false
}

// Merges local and remote results in chronological order, deduplicating exact
// matches (same timestamp, layout, length, time_ms, errors).
@(require_results)
merge_results :: proc(
	local: []res.Result,
	remote: []res.Result,
	allocator := context.allocator,
) -> []res.Result {
	combined := make([dynamic]res.Result, 0, len(local) + len(remote), allocator)
	append(&combined, ..local)
	append(&combined, ..remote)

	slice.sort_by(combined[:], proc(a, b: res.Result) -> bool {
		if a.time_stamp != b.time_stamp {
			return a.time_stamp < b.time_stamp
		}
		if a.layout != b.layout {
			return u8(a.layout) < u8(b.layout)
		}
		return a.length < b.length
	})

	if len(combined) <= 1 {
		return combined[:]
	}

	write_idx := 1
	for i in 1 ..< len(combined) {
		prev := combined[write_idx - 1]
		cur := combined[i]
		same := prev.time_stamp == cur.time_stamp &&
			prev.layout == cur.layout &&
			prev.length == cur.length &&
			prev.time_ms == cur.time_ms &&
			prev.errors == cur.errors
		if !same {
			combined[write_idx] = cur
			write_idx += 1
		}
	}
	return combined[:write_idx]
}

Json_Sample :: struct {
	code_point:   u32 `json:"codePoint"`,
	hit_count:    u32 `json:"hitCount"`,
	miss_count:   u32 `json:"missCount"`,
	time_to_type: u32 `json:"timeToType"`,
}

Json_Result :: struct {
	layout:     string        `json:"layout"`,
	text_type:  string        `json:"textType"`,
	time_stamp: string        `json:"timeStamp"`,
	length:     u32           `json:"length"`,
	time_ms:    u32           `json:"time"`,
	errors:     u32           `json:"errors"`,
	speed:      f64           `json:"speed"`,
	histogram:  []Json_Sample `json:"histogram"`,
}

@(private, require_results)
text_type_to_str :: proc "contextless" (tt: res.Text_Type) -> string {
	switch tt {
	case .Generated: return "generated"
	case .Natural:   return "natural"
	case .Numbers:   return "numbers"
	case .Code:      return "code"
	}
	return "generated"
}

@(private, require_results)
text_type_from_str :: proc "contextless" (s: string) -> res.Text_Type {
	switch s {
	case "generated": return .Generated
	case "natural":   return .Natural
	case "numbers":   return .Numbers
	case "code":      return .Code
	}
	return .Generated
}

@(private, require_results)
format_iso_utc_ms :: proc(ms: u64, allocator := context.temp_allocator) -> string {
	t := time.unix(i64(ms / 1000), i64((ms % 1000) * 1_000_000))
	year, month, day := time.date(t)
	hour, min, sec := time.clock_from_time(t)
	return fmt.aprintf("%04d-%02d-%02dT%02d:%02d:%02d.%03dZ", year, int(month), day, hour, min, sec, ms % 1000, allocator = allocator)
}

@(private, require_results)
parse_iso_utc_ms :: proc(s: string) -> (ms: u64, ok: bool) {
	// Handles "YYYY-MM-DDTHH:MM:SS.sssZ" (keybr.com JSON) or plain epoch ms string.
	if len(s) >= 19 && s[4] == '-' && s[7] == '-' && (s[10] == 'T' || s[10] == ' ') {
		year, ok_y := strconv.parse_int(s[0:4])
		mon, ok_m  := strconv.parse_int(s[5:7])
		day, ok_d  := strconv.parse_int(s[8:10])
		hr, ok_h   := strconv.parse_int(s[11:13])
		mn, ok_n   := strconv.parse_int(s[14:16])
		sc, ok_s   := strconv.parse_int(s[17:19])
		if !(ok_y && ok_m && ok_d && ok_h && ok_n && ok_s) {
			return 0, false
		}
		frac_ms := 0
		if len(s) >= 23 && s[19] == '.' {
			f, ok_f := strconv.parse_int(s[20:23])
			if ok_f {
				frac_ms = f
			}
		}
		t, ok_t := time.components_to_time(year, mon, day, hr, mn, sc, frac_ms * 1_000_000)
		if !ok_t {
			return 0, false
		}
		ns := time.to_unix_nanoseconds(t)
		if ns < 0 {
			return 0, false
		}
		return u64(ns / 1_000_000), true
	}
	v, ok_v := strconv.parse_u64(s)
	return v, ok_v
}

// Exports results to exact keybr.com typing-data.json format.
@(require_results)
results_to_json :: proc(
	results: []res.Result,
	allocator := context.allocator,
) -> (data: []byte, err: json.Marshal_Error) {
	items := make([]Json_Result, len(results), context.temp_allocator)
	for r, i in results {
		n := sa.len(r.histogram.samples)
		samples := make([]Json_Sample, n, context.temp_allocator)
		for j in 0 ..< n {
			s := r.histogram.samples.data[j]
			samples[j] = Json_Sample{
				code_point   = u32(s.code_point),
				hit_count    = s.hit_count,
				miss_count   = s.miss_count,
				time_to_type = s.time_to_type,
			}
		}
		items[i] = Json_Result{
			layout     = kb.layout_info(r.layout).id,
			text_type  = text_type_to_str(r.text_type),
			time_stamp = format_iso_utc_ms(r.time_stamp, context.temp_allocator),
			length     = r.length,
			time_ms    = r.time_ms,
			errors     = r.errors,
			speed      = r.speed,
			histogram  = samples,
		}
	}
	return json.marshal(items, {pretty = true}, allocator)
}

// Imports results from keybr.com's typing-data.json export format.
@(require_results)
results_from_json :: proc(
	raw: []byte,
	allocator := context.allocator,
) -> (results: []res.Result, ok: bool) {
	items: []Json_Result
	if json.unmarshal(raw, &items, allocator = context.temp_allocator) != nil {
		return nil, false
	}
	out := make([dynamic]res.Result, 0, len(items), allocator)
	for item in items {
		layout, ok_l := kb.layout_from_id(item.layout)
		if !ok_l {
			continue
		}
		ts_ms, ok_ts := parse_iso_utc_ms(item.time_stamp)
		if !ok_ts {
			continue
		}
		sbuf: [ti.HISTOGRAM_MAX]ti.Sample
		sn := min(len(item.histogram), ti.HISTOGRAM_MAX)
		for j in 0 ..< sn {
			js := item.histogram[j]
			sbuf[j] = ti.Sample{
				code_point   = rune(js.code_point),
				hit_count    = js.hit_count,
				miss_count   = js.miss_count,
				time_to_type = js.time_to_type,
			}
		}
		h := ti.histogram_from_samples(sbuf[:sn])
		r := res.result_make(
			layout,
			text_type_from_str(item.text_type),
			ts_ms,
			item.length,
			item.time_ms,
			item.errors,
			h,
		)
		if rec, valid := recover_result(&r); valid {
			append(&out, rec)
		}
	}
	return out[:], true
}
