package keybr_history_format

// Binary history file codec matching upstream packages/keybr-result-io:
//   8-byte header: "KEYB" (0x4b455942) + version (2)
//   N variable-length records: layout_xid (u8), text_type_xid (u8),
//   timestamp_s (u32 BE), time_ms/length/errors/sample_count (VLQ),
//   and 4 VLQs per histogram sample.
// Includes a resumable chunked stream decoder for minimal-RAM history loading.

import sa "core:container/small_array"
import "core:math"
import codec "keybr:codec"
import kb "keybr:keyboard"
import res "keybr:result"
import ti "keybr:textinput"

HEADER_SIGNATURE :: u32(0x4b455942) // "KEYB"
HEADER_VERSION   :: u32(2)
HEADER_BYTES     :: 8

// Worst-case encoded size of one Result record (6 fixed + 4*5 VLQ + 128*4*5 VLQ).
RECORD_BYTES_MAX :: 26 + ti.HISTOGRAM_MAX * 20

Format_Error :: enum {
	None,
	Invalid_Header,
	Invalid_Layout,
	Invalid_Text_Type,
	Too_Many_Samples,
	Truncated_Record,
	Buffer_Full,
	Codec_Error,
}

@(require_results)
write_header :: proc "contextless" (w: ^codec.Writer) -> Format_Error {
	if codec.write_u32(w, HEADER_SIGNATURE) != .None {
		return .Buffer_Full
	}
	if codec.write_u32(w, HEADER_VERSION) != .None {
		return .Buffer_Full
	}
	return .None
}

@(require_results)
validate_header :: proc "contextless" (r: ^codec.Reader) -> Format_Error {
	sig, e1 := codec.read_u32(r)
	ver, e2 := codec.read_u32(r)
	if e1 != .None || e2 != .None || sig != HEADER_SIGNATURE || ver != HEADER_VERSION {
		return .Invalid_Header
	}
	return .None
}

// Encodes one Result into `w` matching upstream keybr-result-io/lib/binary.ts.
@(require_results)
write_result :: proc "contextless" (w: ^codec.Writer, r: ^res.Result) -> Format_Error {
	layout_xid := kb.layout_info(r.layout).xid
	if codec.write_u8(w, layout_xid) != .None { return .Buffer_Full }
	if codec.write_u8(w, u8(r.text_type)) != .None { return .Buffer_Full }

	ts_sec := u32(math.round(f64(r.time_stamp) / 1000.0))
	if codec.write_u32(w, ts_sec) != .None { return .Buffer_Full }
	if codec.write_uint_vlq(w, r.time_ms) != .None { return .Buffer_Full }
	if codec.write_uint_vlq(w, r.length) != .None { return .Buffer_Full }
	if codec.write_uint_vlq(w, r.errors) != .None { return .Buffer_Full }

	n := sa.len(r.histogram.samples)
	if codec.write_uint_vlq(w, u32(n)) != .None { return .Buffer_Full }
	for i in 0 ..< n {
		s := r.histogram.samples.data[i]
		if codec.write_uint_vlq(w, u32(s.code_point)) != .None { return .Buffer_Full }
		if codec.write_uint_vlq(w, s.hit_count) != .None { return .Buffer_Full }
		if codec.write_uint_vlq(w, s.miss_count) != .None { return .Buffer_Full }
		if codec.write_uint_vlq(w, s.time_to_type) != .None { return .Buffer_Full }
	}
	return .None
}

// Decodes one Result from `r`. On `.Truncated_Record`, `r.offset` is rewound to
// the start of the record so a chunked stream reader can refill and retry.
@(require_results)
read_result :: proc(r: ^codec.Reader) -> (out: res.Result, err: Format_Error) {
	saved := r.offset

	layout_xid, e1 := codec.read_u8(r)
	if e1 != .None { r.offset = saved; return {}, .Truncated_Record }

	tt_xid, e2 := codec.read_u8(r)
	if e2 != .None { r.offset = saved; return {}, .Truncated_Record }

	ts_sec, e3 := codec.read_u32(r)
	if e3 != .None { r.offset = saved; return {}, .Truncated_Record }

	time_ms, e4 := codec.read_uint_vlq(r)
	if e4 != .None { r.offset = saved; return {}, e4 == .Premature_End_Of_Data ? .Truncated_Record : .Codec_Error }

	length, e5 := codec.read_uint_vlq(r)
	if e5 != .None { r.offset = saved; return {}, e5 == .Premature_End_Of_Data ? .Truncated_Record : .Codec_Error }

	errors, e6 := codec.read_uint_vlq(r)
	if e6 != .None { r.offset = saved; return {}, e6 == .Premature_End_Of_Data ? .Truncated_Record : .Codec_Error }

	sample_count, e7 := codec.read_uint_vlq(r)
	if e7 != .None { r.offset = saved; return {}, e7 == .Premature_End_Of_Data ? .Truncated_Record : .Codec_Error }

	if int(sample_count) > ti.HISTOGRAM_MAX {
		r.offset = saved
		return {}, .Too_Many_Samples
	}

	samples_buf: [ti.HISTOGRAM_MAX]ti.Sample
	for i in 0 ..< int(sample_count) {
		cp, ec := codec.read_uint_vlq(r)
		if ec != .None { r.offset = saved; return {}, ec == .Premature_End_Of_Data ? .Truncated_Record : .Codec_Error }
		hits, eh := codec.read_uint_vlq(r)
		if eh != .None { r.offset = saved; return {}, eh == .Premature_End_Of_Data ? .Truncated_Record : .Codec_Error }
		misses, em := codec.read_uint_vlq(r)
		if em != .None { r.offset = saved; return {}, em == .Premature_End_Of_Data ? .Truncated_Record : .Codec_Error }
		tt, et := codec.read_uint_vlq(r)
		if et != .None { r.offset = saved; return {}, et == .Premature_End_Of_Data ? .Truncated_Record : .Codec_Error }
		samples_buf[i] = ti.Sample{
			code_point   = rune(cp),
			hit_count    = hits,
			miss_count   = misses,
			time_to_type = tt,
		}
	}

	layout, ok_l := kb.layout_from_xid(layout_xid)
	if !ok_l {
		return {}, .Invalid_Layout
	}
	text_type, ok_t := res.text_type_from_xid(tt_xid)
	if !ok_t {
		return {}, .Invalid_Text_Type
	}

	hist := ti.histogram_from_samples(samples_buf[:sample_count])
	return res.result_make(layout, text_type, u64(ts_sec) * 1000, length, time_ms, errors, hist), .None
}

// Resumable chunked stream decoder. Feed arbitrary-sized chunks via `stream_feed`;
// invokes `on_result` for every complete decoded record without ever loading the
// whole file into RAM.
Stream_Decoder :: struct {
	buf:          [64 * 1024]byte,
	filled:       int,
	header_read:  bool,
	bytes_parsed: u64,
}

@(require_results)
stream_feed :: proc(
	dec: ^Stream_Decoder,
	chunk: []byte,
	user_data: rawptr,
	on_result: proc(r: ^res.Result, user_data: rawptr),
) -> Format_Error {
	src := chunk
	for len(src) > 0 {
		space := len(dec.buf) - dec.filled
		if space == 0 {
			return .Buffer_Full
		}
		take := min(space, len(src))
		copy(dec.buf[dec.filled:], src[:take])
		dec.filled += take
		src = src[take:]

		reader := codec.reader_make(dec.buf[:dec.filled])
		if !dec.header_read {
			if dec.filled < HEADER_BYTES {
				continue
			}
			err := validate_header(&reader)
			if err != .None {
				return err
			}
			dec.header_read = true
		}

		for codec.reader_remaining(reader) > 0 {
			rec, err := read_result(&reader)
			if err == .Truncated_Record {
				break
			}
			if err != .None {
				return err
			}
			on_result(&rec, user_data)
		}

		consumed := codec.reader_position(reader)
		dec.bytes_parsed += u64(consumed)
		remaining := dec.filled - consumed
		if remaining > 0 && consumed > 0 {
			copy(dec.buf[:remaining], dec.buf[consumed:dec.filled])
		}
		dec.filled = remaining
	}
	return .None
}

// Call at EOF to verify no partial/corrupt tail bytes remain.
@(require_results)
stream_finish :: proc "contextless" (dec: ^Stream_Decoder) -> Format_Error {
	if dec.filled > 0 {
		return dec.header_read ? .Truncated_Record : .Invalid_Header
	}
	return .None
}
