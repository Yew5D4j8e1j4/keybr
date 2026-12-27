package keybr_codec

// Binary Reader, Writer (big-endian + VLQ + zig-zag + length-prefixed UTF-8),
// and CRC32 checksum. Ported from packages/keybr-binary using Odin's built-in
// core:encoding/endian, core:hash, and zero-copy UTF-8 string slices.

import "core:encoding/endian"
import "core:hash"
import "core:unicode/utf8"

Error :: enum {
	None,
	Premature_End_Of_Data,
	Buffer_Full,
	Too_Many_Leading_Bits,
	Too_Many_Trailing_Bits,
	Invalid_UTF8,
}

// IEEE CRC-32 checksum backed by Odin's core:hash.
@(require_results)
crc32 :: proc "contextless" (data: []byte) -> u32 {
	return hash.crc32(data)
}

// Zero-allocation binary reader over a caller-owned byte slice.
Reader :: struct {
	data:   []byte,
	offset: int,
}

@(require_results)
reader_make :: proc "contextless" (data: []byte) -> Reader {
	return Reader{data = data, offset = 0}
}

@(require_results)
reader_position :: proc "contextless" (r: Reader) -> int {
	return r.offset
}

@(require_results)
reader_remaining :: proc "contextless" (r: Reader) -> int {
	return len(r.data) - r.offset
}

@(require_results)
read_bytes :: proc "contextless" (r: ^Reader, count: int) -> (out: []byte, err: Error) {
	if count < 0 || reader_remaining(r^) < count {
		return nil, .Premature_End_Of_Data
	}
	out = r.data[r.offset : r.offset + count]
	r.offset += count
	return out, .None
}

@(require_results)
read_u8 :: proc "contextless" (r: ^Reader) -> (v: u8, err: Error) {
	if reader_remaining(r^) < 1 {
		return 0, .Premature_End_Of_Data
	}
	v = r.data[r.offset]
	r.offset += 1
	return v, .None
}

@(require_results)
read_i8 :: proc "contextless" (r: ^Reader) -> (v: i8, err: Error) {
	b := read_u8(r) or_return
	return i8(b), .None
}

@(require_results)
read_u16 :: proc "contextless" (r: ^Reader) -> (v: u16, err: Error) {
	b := read_bytes(r, 2) or_return
	val, ok := endian.get_u16(b, .Big)
	if !ok {
		return 0, .Premature_End_Of_Data
	}
	return val, .None
}

@(require_results)
read_i16 :: proc "contextless" (r: ^Reader) -> (v: i16, err: Error) {
	u := read_u16(r) or_return
	return i16(u), .None
}

@(require_results)
read_u32 :: proc "contextless" (r: ^Reader) -> (v: u32, err: Error) {
	b := read_bytes(r, 4) or_return
	val, ok := endian.get_u32(b, .Big)
	if !ok {
		return 0, .Premature_End_Of_Data
	}
	return val, .None
}

@(require_results)
read_i32 :: proc "contextless" (r: ^Reader) -> (v: i32, err: Error) {
	u := read_u32(r) or_return
	return i32(u), .None
}

@(require_results)
read_f32 :: proc "contextless" (r: ^Reader) -> (v: f32, err: Error) {
	b := read_bytes(r, 4) or_return
	val, ok := endian.get_f32(b, .Big)
	if !ok {
		return 0, .Premature_End_Of_Data
	}
	return val, .None
}

@(require_results)
read_f64 :: proc "contextless" (r: ^Reader) -> (v: f64, err: Error) {
	b := read_bytes(r, 8) or_return
	val, ok := endian.get_f64(b, .Big)
	if !ok {
		return 0, .Premature_End_Of_Data
	}
	return val, .None
}

@(require_results)
read_uint_vlq :: proc "contextless" (r: ^Reader) -> (v: u32, err: Error) {
	b0 := read_u8(r) or_return
	v = u32(b0 & 0x7f)
	if (b0 & 0x80) == 0 {
		return v, .None
	}
	b1 := read_u8(r) or_return
	v = (v << 7) | u32(b1 & 0x7f)
	if (b1 & 0x80) == 0 {
		return v, .None
	}
	b2 := read_u8(r) or_return
	v = (v << 7) | u32(b2 & 0x7f)
	if (b2 & 0x80) == 0 {
		return v, .None
	}
	b3 := read_u8(r) or_return
	v = (v << 7) | u32(b3 & 0x7f)
	if (b3 & 0x80) == 0 {
		return v, .None
	}
	b4 := read_u8(r) or_return
	v = (v << 7) | u32(b4 & 0x7f)
	if (b4 & 0x80) == 0 {
		if (b0 & 0x7f) > 15 {
			return 0, .Too_Many_Leading_Bits
		}
		return v, .None
	}
	return 0, .Too_Many_Trailing_Bits
}

@(require_results)
read_int_vlq :: proc "contextless" (r: ^Reader) -> (v: i32, err: Error) {
	u := read_uint_vlq(r) or_return
	// Zig-zag decode back to two's-complement i32.
	return i32((u >> 1) ~ -(u & 1)), .None
}

// Zero-copy UTF-8 string read (returns a slice directly into the reader's buffer).
@(require_results)
read_string :: proc "contextless" (r: ^Reader) -> (s: string, err: Error) {
	byte_len := read_uint_vlq(r) or_return
	raw := read_bytes(r, int(byte_len)) or_return
	str := string(raw)
	if !utf8.valid_string(str) {
		return "", .Invalid_UTF8
	}
	return str, .None
}

// Zero-allocation binary writer into a caller-owned byte slice.
Writer :: struct {
	buf:    []byte,
	offset: int,
}

@(require_results)
writer_make :: proc "contextless" (buf: []byte) -> Writer {
	return Writer{buf = buf, offset = 0}
}

@(require_results)
writer_bytes :: proc "contextless" (w: Writer) -> []byte {
	return w.buf[:w.offset]
}

@(require_results)
write_bytes :: proc "contextless" (w: ^Writer, data: []byte) -> Error {
	if len(w.buf) - w.offset < len(data) {
		return .Buffer_Full
	}
	copy(w.buf[w.offset:], data)
	w.offset += len(data)
	return .None
}

@(require_results)
write_u8 :: proc "contextless" (w: ^Writer, v: u8) -> Error {
	if len(w.buf) - w.offset < 1 {
		return .Buffer_Full
	}
	w.buf[w.offset] = v
	w.offset += 1
	return .None
}

@(require_results)
write_i8 :: proc "contextless" (w: ^Writer, v: i8) -> Error {
	return write_u8(w, u8(v))
}

@(require_results)
write_u16 :: proc "contextless" (w: ^Writer, v: u16) -> Error {
	if len(w.buf) - w.offset < 2 {
		return .Buffer_Full
	}
	endian.put_u16(w.buf[w.offset : w.offset + 2], .Big, v)
	w.offset += 2
	return .None
}

@(require_results)
write_i16 :: proc "contextless" (w: ^Writer, v: i16) -> Error {
	return write_u16(w, u16(v))
}

@(require_results)
write_u32 :: proc "contextless" (w: ^Writer, v: u32) -> Error {
	if len(w.buf) - w.offset < 4 {
		return .Buffer_Full
	}
	endian.put_u32(w.buf[w.offset : w.offset + 4], .Big, v)
	w.offset += 4
	return .None
}

@(require_results)
write_i32 :: proc "contextless" (w: ^Writer, v: i32) -> Error {
	return write_u32(w, u32(v))
}

@(require_results)
write_f32 :: proc "contextless" (w: ^Writer, v: f32) -> Error {
	if len(w.buf) - w.offset < 4 {
		return .Buffer_Full
	}
	endian.put_f32(w.buf[w.offset : w.offset + 4], .Big, v)
	w.offset += 4
	return .None
}

@(require_results)
write_f64 :: proc "contextless" (w: ^Writer, v: f64) -> Error {
	if len(w.buf) - w.offset < 8 {
		return .Buffer_Full
	}
	endian.put_f64(w.buf[w.offset : w.offset + 8], .Big, v)
	w.offset += 8
	return .None
}

// Encodes an unsigned 32-bit integer using upstream's exact VLQ thresholds.
@(require_results)
write_uint_vlq :: proc "contextless" (w: ^Writer, v: u32) -> Error {
	if v > 266338304 {
		write_u8(w, u8(((v >> 28) & 15) | 128)) or_return
	}
	if v > 2080768 {
		write_u8(w, u8(((v >> 21) & 127) | 128)) or_return
	}
	if v > 16256 {
		write_u8(w, u8(((v >> 14) & 127) | 128)) or_return
	}
	if v > 127 {
		write_u8(w, u8(((v >> 7) & 127) | 128)) or_return
	}
	return write_u8(w, u8(v & 127))
}

@(require_results)
write_int_vlq :: proc "contextless" (w: ^Writer, v: i32) -> Error {
	// Zig-zag encode signed i32 to u32.
	encoded := u32((v << 1) ~ (v >> 31))
	return write_uint_vlq(w, encoded)
}

@(require_results)
write_string :: proc "contextless" (w: ^Writer, s: string) -> Error {
	write_uint_vlq(w, u32(len(s))) or_return
	return write_bytes(w, transmute([]byte)s)
}
