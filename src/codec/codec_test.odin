package keybr_codec

import "core:slice"
import "core:testing"

@(test)
test_crc32 :: proc(t: ^testing.T) {
	testing.expect_value(t, crc32(nil), u32(0))
	testing.expect_value(t, crc32([]byte{0}), u32(0xd202ef8d))
	testing.expect_value(t, crc32(transmute([]byte)string("hello")), u32(0x3610a686))
}

@(test)
test_primitives_roundtrip :: proc(t: ^testing.T) {
	buf: [128]byte
	w := writer_make(buf[:])
	testing.expect_value(t, write_i8(&w, -128), Error.None)
	testing.expect_value(t, write_u8(&w, 255), Error.None)
	testing.expect_value(t, write_i16(&w, -32768), Error.None)
	testing.expect_value(t, write_u16(&w, 65535), Error.None)
	testing.expect_value(t, write_i32(&w, -2147483648), Error.None)
	testing.expect_value(t, write_u32(&w, 0xffffffff), Error.None)
	testing.expect_value(t, write_f32(&w, 3.25), Error.None)
	testing.expect_value(t, write_f64(&w, -12345.6789), Error.None)

	r := reader_make(writer_bytes(w))
	v_i8, e1 := read_i8(&r); testing.expect_value(t, e1, Error.None); testing.expect_value(t, v_i8, i8(-128))
	v_u8, e2 := read_u8(&r); testing.expect_value(t, e2, Error.None); testing.expect_value(t, v_u8, u8(255))
	v_i16, e3 := read_i16(&r); testing.expect_value(t, e3, Error.None); testing.expect_value(t, v_i16, i16(-32768))
	v_u16, e4 := read_u16(&r); testing.expect_value(t, e4, Error.None); testing.expect_value(t, v_u16, u16(65535))
	v_i32, e5 := read_i32(&r); testing.expect_value(t, e5, Error.None); testing.expect_value(t, v_i32, i32(-2147483648))
	v_u32, e6 := read_u32(&r); testing.expect_value(t, e6, Error.None); testing.expect_value(t, v_u32, u32(0xffffffff))
	v_f32, e7 := read_f32(&r); testing.expect_value(t, e7, Error.None); testing.expect_value(t, v_f32, f32(3.25))
	v_f64, e8 := read_f64(&r); testing.expect_value(t, e8, Error.None); testing.expect_value(t, v_f64, f64(-12345.6789))
	testing.expect_value(t, reader_remaining(r), 0)
}

@(test)
test_uint_vlq_lengths_and_roundtrip :: proc(t: ^testing.T) {
	Length_Case :: struct {
		val: u32,
		len: int,
	}
	cases := [?]Length_Case{
		{0x00000000, 1},
		{0x00000001, 1},
		{0x0000007f, 1},
		{0x00000080, 2},
		{0x00003f80, 2},
		{0x00003f81, 3},
		{0x001fc000, 3},
		{0x001fc001, 4},
		{0x0fe00000, 4},
		{0x0fe00001, 5},
		{0xffffffff, 5},
	}
	for c in cases {
		buf: [8]byte
		w := writer_make(buf[:])
		testing.expect_value(t, write_uint_vlq(&w, c.val), Error.None)
		testing.expect_value(t, len(writer_bytes(w)), c.len)
		r := reader_make(writer_bytes(w))
		got, err := read_uint_vlq(&r)
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, got, c.val)
		testing.expect_value(t, reader_remaining(r), 0)
	}
}

@(test)
test_int_vlq_roundtrip :: proc(t: ^testing.T) {
	vals := [?]i32{-2147483648, -255, -1, 0, 1, 255, 2147483647}
	buf: [64]byte
	w := writer_make(buf[:])
	for v in vals {
		testing.expect_value(t, write_int_vlq(&w, v), Error.None)
	}
	r := reader_make(writer_bytes(w))
	for v in vals {
		got, err := read_int_vlq(&r)
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, got, v)
	}
	testing.expect_value(t, reader_remaining(r), 0)
}

@(test)
test_uint_vlq_edge_and_error_cases :: proc(t: ^testing.T) {
	// 5-byte zero and max
	r0 := reader_make([]byte{0x80, 0x80, 0x80, 0x80, 0x00})
	v0, e0 := read_uint_vlq(&r0)
	testing.expect_value(t, e0, Error.None)
	testing.expect_value(t, v0, u32(0))

	rmax := reader_make([]byte{0x8f, 0xff, 0xff, 0xff, 0x7f})
	vmax, emax := read_uint_vlq(&rmax)
	testing.expect_value(t, emax, Error.None)
	testing.expect_value(t, vmax, u32(0xffffffff))

	// Too short
	rshort := reader_make([]byte{0xff})
	_, eshort := read_uint_vlq(&rshort)
	testing.expect_value(t, eshort, Error.Premature_End_Of_Data)

	// Too many leading bits
	rlead := reader_make([]byte{0x90, 0xff, 0xff, 0xff, 0x7f})
	_, elead := read_uint_vlq(&rlead)
	testing.expect_value(t, elead, Error.Too_Many_Leading_Bits)

	// Too many trailing bits
	rtrail := reader_make([]byte{0x8f, 0xff, 0xff, 0xff, 0xff})
	_, etrail := read_uint_vlq(&rtrail)
	testing.expect_value(t, etrail, Error.Too_Many_Trailing_Bits)
}

@(test)
test_string_and_buffer :: proc(t: ^testing.T) {
	buf: [128]byte
	w := writer_make(buf[:])
	testing.expect_value(t, write_string(&w, ""), Error.None)
	testing.expect_value(t, write_string(&w, "hello"), Error.None)
	testing.expect_value(t, write_string(&w, "🍬🍭"), Error.None)
	testing.expect_value(t, write_bytes(&w, []byte{0, 1, 2, 3}), Error.None)

	r := reader_make(writer_bytes(w))
	s0, e0 := read_string(&r); testing.expect_value(t, e0, Error.None); testing.expect_value(t, s0, "")
	s1, e1 := read_string(&r); testing.expect_value(t, e1, Error.None); testing.expect_value(t, s1, "hello")
	s2, e2 := read_string(&r); testing.expect_value(t, e2, Error.None); testing.expect_value(t, s2, "🍬🍭")
	b0, e3 := read_bytes(&r, 4); testing.expect_value(t, e3, Error.None)
	testing.expect(t, slice.equal(b0, []byte{0, 1, 2, 3}))
	testing.expect_value(t, reader_remaining(r), 0)
}
