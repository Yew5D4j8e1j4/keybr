// Profiling tool, not production code. Measures the real cost of the history design:
// file size per record, chunked decode+fold time, and peak resident memory.
//
// Usage: history_bench gen <path> <count>
//        history_bench fold <path> <chunk_bytes>
//        history_bench naive <path>      (upstream-style: every record held in memory)
package main

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:time"

ALPHABET_MAX :: 64
DAYS_MAX :: 36_500
BUCKETS_MAX :: 4096
CHUNK_MAX :: 1 << 22
RECORD_BYTES_MAX :: 26 + ALPHABET_MAX * 20

Letter_Stat :: struct {
	hits:   u64,
	misses: u64,
	time_ms_smooth: f32,
}

Day :: struct {
	count:   u32,
	time_ms: u32,
	speed_sum: f32,
}

Bucket :: struct {
	count:     u32,
	speed_sum: f32,
	speed_min: f32,
	speed_max: f32,
}

Fold :: struct {
	letters: [128]Letter_Stat,
	days:    [DAYS_MAX]Day,
	buckets: [BUCKETS_MAX]Bucket,
	bucket_width: u32, // results per bucket
	bucket_count: u32,
	results: u64,
	streak_100: u32,
}

Sample :: struct {
	code_point: u32,
	hits:       u32,
	misses:     u32,
	tt_ms:      u32,
}

Record :: struct {
	layout, text_type: u8,
	timestamp_s:       u32,
	time_ms, length, errors: u32,
	sample_count: u32,
	samples:      [ALPHABET_MAX]Sample,
}

// ---- encoding (same VLQ as keybr-binary) ----
put_vlq :: proc(buf: []u8, at: ^int, value: u32) {
	v := value
	if v > 266338304 { buf[at^] = u8(((v >> 28) & 15) | 128); at^ += 1 }
	if v > 2080768   { buf[at^] = u8(((v >> 21) & 127) | 128); at^ += 1 }
	if v > 16256     { buf[at^] = u8(((v >> 14) & 127) | 128); at^ += 1 }
	if v > 127       { buf[at^] = u8(((v >> 7) & 127) | 128); at^ += 1 }
	buf[at^] = u8(v & 127); at^ += 1
}

// Returns false when the record is incomplete (needs more bytes).
get_vlq :: proc(buf: []u8, at: ^int) -> (value: u32, ok: bool) {
	for i := 0; i < 5; i += 1 {
		if at^ >= len(buf) { return 0, false }
		b := buf[at^]; at^ += 1
		value = (value << 7) | u32(b & 0x7f)
		if b & 0x80 == 0 { return value, true }
	}
	return value, true
}

decode_record :: proc(buf: []u8, at: ^int, r: ^Record) -> bool {
	if at^ + 6 > len(buf) { return false }
	r.layout = buf[at^]; r.text_type = buf[at^ + 1]
	r.timestamp_s = u32(buf[at^ + 2]) << 24 | u32(buf[at^ + 3]) << 16 | u32(buf[at^ + 4]) << 8 | u32(buf[at^ + 5])
	at^ += 6
	ok: bool
	r.time_ms, ok = get_vlq(buf, at); if !ok { return false }
	r.length, ok = get_vlq(buf, at); if !ok { return false }
	r.errors, ok = get_vlq(buf, at); if !ok { return false }
	r.sample_count, ok = get_vlq(buf, at); if !ok { return false }
	assert(r.sample_count <= ALPHABET_MAX)
	for i in 0 ..< int(r.sample_count) {
		s := &r.samples[i]
		s.code_point, ok = get_vlq(buf, at); if !ok { return false }
		s.hits, ok = get_vlq(buf, at); if !ok { return false }
		s.misses, ok = get_vlq(buf, at); if !ok { return false }
		s.tt_ms, ok = get_vlq(buf, at); if !ok { return false }
	}
	return true
}

xorshift :: proc(state: ^u64) -> u64 {
	x := state^
	x ~= x << 13; x ~= x >> 7; x ~= x << 17
	state^ = x
	return x
}

generate :: proc(path: string, count: int) {
	f, err := os.open(path, {.Write, .Create, .Trunc})
	assert(err == nil)
	defer os.close(f)
	buf := make([]u8, 1 << 20)
	at := 0
	hdr := [8]u8{0x4b, 0x45, 0x59, 0x42, 0, 0, 0, 2}
	copy(buf, hdr[:]); at = 8
	rng: u64 = 0x9E3779B97F4A7C15
	ts: u32 = 1_577_836_800 // 2020-01-01
	for _ in 0 ..< count {
		// ~100 lessons per day for a heavy user, one per ~10 minutes of wall time.
		ts += 864 + u32(xorshift(&rng) % 100)
		length := u32(90 + xorshift(&rng) % 30) // lesson text is ~100 characters
		letters_n := u32(12 + xorshift(&rng) % 14) // 12..25 letters_n letters
		per_char_ms := u32(250 + xorshift(&rng) % 300)
		buf[at] = 1; buf[at + 1] = 0; at += 2
		buf[at] = u8(ts >> 24); buf[at + 1] = u8(ts >> 16); buf[at + 2] = u8(ts >> 8); buf[at + 3] = u8(ts); at += 4
		put_vlq(buf, &at, length * per_char_ms)
		put_vlq(buf, &at, length)
		put_vlq(buf, &at, u32(xorshift(&rng) % 6))
		put_vlq(buf, &at, letters_n)
		for i in 0 ..< letters_n {
			put_vlq(buf, &at, 97 + i)
			put_vlq(buf, &at, 1 + u32(xorshift(&rng) % 12))
			put_vlq(buf, &at, u32(xorshift(&rng) % 2))
			put_vlq(buf, &at, 150 + u32(xorshift(&rng) % 700))
		}
		if at > (1 << 20) - RECORD_BYTES_MAX { os.write(f, buf[:at]); at = 0 }
	}
	os.write(f, buf[:at])
	fmt.printf("generated %d records\n", count)
}

bucket_add :: proc(fold: ^Fold, speed: f32) {
	// Fixed bucket table: when full, merge neighbouring pairs and double the bucket width.
	if fold.bucket_count == BUCKETS_MAX && u32(fold.results) % fold.bucket_width == 0 {
		for i in 0 ..< BUCKETS_MAX / 2 {
			a, b := fold.buckets[2 * i], fold.buckets[2 * i + 1]
			fold.buckets[i] = {a.count + b.count, a.speed_sum + b.speed_sum,
				min(a.speed_min, b.speed_min), max(a.speed_max, b.speed_max)}
		}
		fold.bucket_count = BUCKETS_MAX / 2
		fold.bucket_width *= 2
	}
	idx := u32(fold.results) / fold.bucket_width
	if idx >= fold.bucket_count {
		fold.buckets[idx] = {0, 0, speed, speed}
		fold.bucket_count = idx + 1
	}
	b := &fold.buckets[idx]
	b.count += 1; b.speed_sum += speed
	b.speed_min = min(b.speed_min, speed); b.speed_max = max(b.speed_max, speed)
}

fold_add :: proc(fold: ^Fold, r: ^Record, day_base: u32) {
	speed := f32(r.length) / (f32(r.time_ms) / 1000) * 60
	for i in 0 ..< int(r.sample_count) {
		s := r.samples[i]
		l := &fold.letters[s.code_point & 127]
		l.hits += u64(s.hits); l.misses += u64(s.misses)
		l.time_ms_smooth = l.time_ms_smooth * 0.9 + f32(s.tt_ms) * 0.1
	}
	day := (r.timestamp_s / 86400) - day_base
	assert(day < DAYS_MAX)
	d := &fold.days[day]
	d.count += 1; d.time_ms += r.time_ms; d.speed_sum += speed
	if r.errors == 0 { fold.streak_100 += 1 } else { fold.streak_100 = 0 }
	bucket_add(fold, speed)
	fold.results += 1
}

peak_rss_kb :: proc() -> (rss, hwm, vm: int) {
	data, ok := os.read_entire_file("/proc/self/status", context.allocator)
	if ok != nil { return }
	text := string(data)
	for line in strings.split_lines_iterator(&text) {
		parts := strings.fields(line)
		if len(parts) < 2 { continue }
		switch parts[0] {
		case "VmRSS:": rss, _ = strconv.parse_int(parts[1])
		case "VmHWM:": hwm, _ = strconv.parse_int(parts[1])
		case "VmSize:": vm, _ = strconv.parse_int(parts[1])
		}
	}
	return
}

fold_file :: proc(path: string, chunk_bytes: int) {
	assert(chunk_bytes >= 2 * RECORD_BYTES_MAX && chunk_bytes <= CHUNK_MAX)
	f, err := os.open(path)
	assert(err == nil)
	defer os.close(f)
	chunk := make([]u8, chunk_bytes) // stands in for the static chunk buffer
	fold := new(Fold)
	fold.bucket_width = 1
	rec := new(Record)
	filled := 0
	at := 0
	eof := false
	day_base: u32 = 0
	started := false
	start := time.tick_now()
	// Skip header.
	n, _ := os.read(f, chunk[:chunk_bytes])
	filled = n; at = 8
	for {
		for {
			save := at
			if !decode_record(chunk[:filled], &at, rec) { at = save; break }
			if !started { day_base = rec.timestamp_s / 86400; started = true }
			fold_add(fold, rec, day_base)
		}
		if eof { break }
		copy(chunk[:], chunk[at:filled])
		filled -= at; at = 0
		n, _ = os.read(f, chunk[filled:chunk_bytes])
		if n <= 0 { eof = true } else { filled += n }
	}
	assert(at == filled, "truncated tail")
	elapsed := time.duration_seconds(time.tick_since(start))
	rss, hwm, vm := peak_rss_kb()
	size, _ := os.file_size(f)
	fmt.printf("chunk=%dKiB records=%d  %.3fs  %.0f MB/s  %.2f M rec/s  peakRSS=%d KiB  (fold struct=%d KiB)\n",
		chunk_bytes / 1024, fold.results, elapsed, f64(size) / 1e6 / elapsed,
		f64(fold.results) / 1e6 / elapsed, hwm, size_of(Fold) / 1024)
	_ = rss; _ = vm
}

naive :: proc(path: string) {
	// Upstream style: read the whole file, decode every record into memory.
	data, err := os.read_entire_file(path, context.allocator)
	assert(err == nil)
	recs := make([dynamic]Record)
	start := time.tick_now()
	at := 8
	for at < len(data) {
		r: Record
		assert(decode_record(data, &at, &r))
		append(&recs, r)
	}
	elapsed := time.duration_seconds(time.tick_since(start))
	_, hwm, _ := peak_rss_kb()
	fmt.printf("naive(fixed-size records) records=%d %.3fs peakRSS=%d KiB (record=%d B)\n",
		len(recs), elapsed, hwm, size_of(Record))
}

main :: proc() {
	args := os.args
	if len(args) >= 4 && args[1] == "gen" {
		n, _ := strconv.parse_int(args[3]); generate(args[2], n)
	} else if len(args) >= 4 && args[1] == "fold" {
		n, _ := strconv.parse_int(args[3]); fold_file(args[2], n)
	} else if len(args) >= 3 && args[1] == "naive" {
		naive(args[2])
	}
}
