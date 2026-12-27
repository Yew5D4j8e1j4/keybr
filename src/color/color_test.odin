package keybr_color

import "core:testing"

@(test)
test_mix_colors :: proc(t: ^testing.T) {
	a := rgb_from_hex(0x0080ff)
	b := rgb_from_hex(0xff8000)

	testing.expect_value(t, rgb_to_hex(mix_colors(a, b, -100.0)), u32(0x0080ff))
	testing.expect_value(t, rgb_to_hex(mix_colors(a, b, 0.0)), u32(0x0080ff))
	testing.expect_value(t, rgb_to_hex(mix_colors(a, b, 0.5)), u32(0xa18fa7))
	testing.expect_value(t, rgb_to_hex(mix_colors(a, b, 1.0)), u32(0xff8000))
	testing.expect_value(t, rgb_to_hex(mix_colors(a, b, 100.0)), u32(0xff8000))
}

@(test)
test_parse_hex :: proc(t: ^testing.T) {
	c3, ok3 := parse_hex("#08f")
	testing.expect(t, ok3)
	testing.expect_value(t, rgb_to_hex(c3), u32(0x0088ff))
	testing.expect_value(t, c3.a, 1.0)

	c4, ok4 := parse_hex("#f08a")
	testing.expect(t, ok4)
	testing.expect_value(t, rgb_to_hex(c4), u32(0xff0088))
	testing.expect(t, abs(c4.a - f64(0xaa) / 255.0) < 1e-12)

	c6, ok6 := parse_hex("#a18fa7")
	testing.expect(t, ok6)
	testing.expect_value(t, rgb_to_hex(c6), u32(0xa18fa7))

	c8, ok8 := parse_hex("#12345680")
	testing.expect(t, ok8)
	testing.expect_value(t, rgb_to_hex(c8), u32(0x123456))
	testing.expect(t, abs(c8.a - f64(0x80) / 255.0) < 1e-12)

	_, ok_bad := parse_hex("#12345")
	testing.expect(t, !ok_bad)
	_, ok_bad2 := parse_hex("123456")
	testing.expect(t, !ok_bad2)
}

@(test)
test_roundtrips :: proc(t: ^testing.T) {
	samples := [?]u32{0x000000, 0xffffff, 0xff0000, 0x00ff00, 0x0000ff, 0x0080ff, 0xa18fa7}
	for hex in samples {
		c := rgb_from_hex(hex)
		testing.expect_value(t, rgb_to_hex(hsl_to_rgb(rgb_to_hsl(c))), hex)
		testing.expect_value(t, rgb_to_hex(hwb_to_rgb(rgb_to_hwb(c))), hex)
		testing.expect_value(t, rgb_to_hex(oklab_to_rgb(rgb_to_oklab(c))), hex)
		testing.expect_value(t, rgb_to_hex(oklch_to_rgb(rgb_to_oklch(c))), hex)
	}
}
