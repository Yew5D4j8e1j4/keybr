package keybr_color

// Color models (sRGB, HSL, HSV, HWB, CIE XYZ D65, Oklab, Oklch),
// conversions, perceptual Oklab mixing, and hex parsing.
// Ported from packages/keybr-color using Odin's built-in array swizzling
// (.r/.g/.b/.a, .x/.y/.z/.w) and array/matrix arithmetic. Zero allocations.

import "core:math"

// sRGB color with channels in [0, 1]. Uses Odin's built-in .r, .g, .b, .a swizzles.
Rgb :: [4]f64

// CIE XYZ (D65) color with alpha in .w. Uses Odin's built-in .x, .y, .z, .w swizzles.
Xyz :: [4]f64

// Oklab color {L, a, b, alpha} supporting direct array arithmetic for mixing.
Oklab :: [4]f64

Hsl :: struct {
	h, s, l, a: f64,
}

Hsv :: struct {
	h, s, v, a: f64,
}

Hwb :: struct {
	h, w, b, a: f64,
}

Oklch :: struct {
	l, c, h, a: f64,
}

@(rodata)
LINEAR_RGB_TO_XYZ := matrix[3, 3]f64{
	0.4123907992659595,  0.35758433938387796, 0.1804807884018343,
	0.21263900587151036, 0.7151686787677559,  0.07219231536073371,
	0.01933081871559185, 0.11919477979462599, 0.9505321522496606,
}

@(rodata)
XYZ_TO_LINEAR_RGB := matrix[3, 3]f64{
	 3.2409699419045213,  -1.5373831775700935,  -0.4986107602930033,
	-0.9692436362808798,   1.8759675015077206,   0.04155505740717561,
	 0.05563007969699361, -0.20397695888897657,  1.0569715142428786,
}

@(rodata)
XYZ_TO_LMS := matrix[3, 3]f64{
	0.819022437996703,  0.3619062600528904, -0.1288737815209879,
	0.0329836539323885, 0.9292868615863434,  0.0361446663506424,
	0.0481771893596242, 0.2642395317527308,  0.6335478284694309,
}

@(rodata)
LMS_TO_OKLAB := matrix[3, 3]f64{
	0.210454268309314,   0.7936177747023054, -0.0040720430116193,
	1.9779985324311684, -2.4285922420485799,  0.450593709617411,
	0.0259040424655478,  0.7827717124575296, -0.8086757549230774,
}

@(rodata)
OKLAB_TO_LMS := matrix[3, 3]f64{
	1.0,  0.3963377773761749,  0.2158037573099136,
	1.0, -0.1055613458156586, -0.0638541728258133,
	1.0, -0.0894841775298119, -1.2914855480194092,
}

@(rodata)
LMS_TO_XYZ := matrix[3, 3]f64{
	 1.2268798758459243, -0.5578149944602171,  0.2813910456659647,
	-0.0405757452148008,  1.112286803280317,  -0.0717110580655164,
	-0.0763729366746601, -0.4214933324022432,  1.5869240198367816,
}

@(require_results)
rgb_make :: proc "contextless" (r, g, b: f64, a: f64 = 1.0) -> Rgb {
	return Rgb{clamp(r, 0, 1), clamp(g, 0, 1), clamp(b, 0, 1), clamp(a, 0, 1)}
}

@(require_results)
rgb_from_hex :: proc "contextless" (hex: u32, a: f64 = 1.0) -> Rgb {
	r := f64((hex >> 16) & 0xff) / 255.0
	g := f64((hex >> 8) & 0xff) / 255.0
	b := f64(hex & 0xff) / 255.0
	return Rgb{r, g, b, clamp(a, 0, 1)}
}

@(require_results)
rgb_to_hex :: proc "contextless" (c: Rgb) -> u32 {
	r := u32(math.round(clamp(c.r, 0, 1) * 255.0))
	g := u32(math.round(clamp(c.g, 0, 1) * 255.0))
	b := u32(math.round(clamp(c.b, 0, 1) * 255.0))
	return (r << 16) | (g << 8) | b
}

@(require_results)
rgb_to_u8 :: proc "contextless" (c: Rgb) -> [4]u8 {
	return [4]u8{
		u8(math.round(clamp(c.r, 0, 1) * 255.0)),
		u8(math.round(clamp(c.g, 0, 1) * 255.0)),
		u8(math.round(clamp(c.b, 0, 1) * 255.0)),
		u8(math.round(clamp(c.a, 0, 1) * 255.0)),
	}
}

@(require_results)
rgb_luminance :: proc "contextless" (c: Rgb) -> f64 {
	return (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b) * c.a
}

@(require_results)
rgb_to_hsl :: proc "contextless" (c: Rgb) -> Hsl {
	hi := max(c.r, max(c.g, c.b))
	lo := min(c.r, min(c.g, c.b))
	d := hi - lo
	h, s: f64
	l := (hi + lo) / 2.0
	if d > 0 {
		s = l > 0.5 ? d / (2.0 - hi - lo) : d / (hi + lo)
		switch hi {
		case c.r:
			h = (c.g - c.b) / d + (c.g < c.b ? 6.0 : 0.0)
		case c.g:
			h = (c.b - c.r) / d + 2.0
		case c.b:
			h = (c.r - c.g) / d + 4.0
		}
		h /= 6.0
	}
	return Hsl{h = h, s = s, l = l, a = c.a}
}

@(private)
hue_to_rgb :: proc "contextless" (m1, m2, h_in: f64) -> f64 {
	h := h_in
	if h < 0 {
		h += 1.0
	} else if h > 1 {
		h -= 1.0
	}
	if h * 6.0 < 1.0 {
		return m1 + (m2 - m1) * h * 6.0
	}
	if h * 2.0 < 1.0 {
		return m2
	}
	if h * 3.0 < 2.0 {
		return m1 + (m2 - m1) * (2.0 / 3.0 - h) * 6.0
	}
	return m1
}

@(require_results)
hsl_to_rgb :: proc "contextless" (c: Hsl) -> Rgb {
	t2 := c.l <= 0.5 ? c.l * (c.s + 1.0) : c.l + c.s - c.l * c.s
	t1 := c.l * 2.0 - t2
	return rgb_make(
		hue_to_rgb(t1, t2, c.h + 1.0 / 3.0),
		hue_to_rgb(t1, t2, c.h),
		hue_to_rgb(t1, t2, c.h - 1.0 / 3.0),
		c.a,
	)
}

@(require_results)
hsl_to_hsv :: proc "contextless" (c: Hsl) -> Hsv {
	vv := c.l + c.s * min(c.l, 1.0 - c.l)
	ss := vv > 0 ? 2.0 * (1.0 - c.l / vv) : 0.0
	return Hsv{h = c.h, s = ss, v = vv, a = c.a}
}

@(require_results)
hsv_to_hsl :: proc "contextless" (c: Hsv) -> Hsl {
	ll := c.v * (1.0 - c.s / 2.0)
	ss := ll > 0 && ll < 1 ? (c.v - ll) / min(ll, 1.0 - ll) : 0.0
	return Hsl{h = c.h, s = ss, l = ll, a = c.a}
}

@(require_results)
hwb_to_rgb :: proc "contextless" (c: Hwb) -> Rgb {
	if c.w + c.b >= 1.0 {
		gray := c.w / (c.w + c.b)
		return rgb_make(gray, gray, gray, c.a)
	}
	scale := 1.0 - c.w - c.b
	return rgb_make(
		hue_to_rgb(0, 1, c.h + 1.0 / 3.0) * scale + c.w,
		hue_to_rgb(0, 1, c.h) * scale + c.w,
		hue_to_rgb(0, 1, c.h - 1.0 / 3.0) * scale + c.w,
		c.a,
	)
}

@(require_results)
rgb_to_hwb :: proc "contextless" (c: Rgb) -> Hwb {
	hsl := rgb_to_hsl(c)
	hi := max(c.r, max(c.g, c.b))
	lo := min(c.r, min(c.g, c.b))
	return Hwb{h = hsl.h, w = lo, b = 1.0 - hi, a = c.a}
}

@(private)
to_linear :: proc "contextless" (channel: f64) -> f64 {
	if channel <= 0.04045 {
		return channel / 12.92
	}
	return math.pow((channel + 0.055) / 1.055, 2.4)
}

@(private)
to_gamma :: proc "contextless" (channel: f64) -> f64 {
	if channel <= 0.0031308 {
		return 12.92 * channel
	}
	return 1.055 * math.pow(channel, 1.0 / 2.4) - 0.055
}

@(require_results)
rgb_gamma_to_linear :: proc "contextless" (c: Rgb) -> Rgb {
	return Rgb{to_linear(c.r), to_linear(c.g), to_linear(c.b), c.a}
}

@(require_results)
rgb_linear_to_gamma :: proc "contextless" (c: Rgb) -> Rgb {
	return rgb_make(to_gamma(c.r), to_gamma(c.g), to_gamma(c.b), c.a)
}

@(require_results)
linear_rgb_to_xyz :: proc "contextless" (c: Rgb) -> Xyz {
	v := LINEAR_RGB_TO_XYZ * c.rgb
	return Xyz{v.x, v.y, v.z, c.a}
}

@(require_results)
xyz_to_linear_rgb :: proc "contextless" (c: Xyz) -> Rgb {
	v := XYZ_TO_LINEAR_RGB * c.xyz
	return Rgb{v.x, v.y, v.z, c.w}
}

@(private)
cbrt :: proc "contextless" (x: f64) -> f64 {
	if x < 0 {
		return -math.pow(-x, 1.0 / 3.0)
	}
	return math.pow(x, 1.0 / 3.0)
}

@(require_results)
xyz_to_oklab :: proc "contextless" (c: Xyz) -> Oklab {
	lms_lin := XYZ_TO_LMS * c.xyz
	lms := [3]f64{cbrt(lms_lin.x), cbrt(lms_lin.y), cbrt(lms_lin.z)}
	lab := LMS_TO_OKLAB * lms
	return Oklab{lab.x, lab.y, lab.z, c.w}
}

@(require_results)
oklab_to_xyz :: proc "contextless" (c: Oklab) -> Xyz {
	lms_cbrt := OKLAB_TO_LMS * c.xyz
	lms := lms_cbrt * lms_cbrt * lms_cbrt
	xyz := LMS_TO_XYZ * lms
	return Xyz{xyz.x, xyz.y, xyz.z, c.w}
}

@(require_results)
oklab_to_oklch :: proc "contextless" (c: Oklab) -> Oklch {
	chroma := math.sqrt(c[1] * c[1] + c[2] * c[2])
	h := math.atan2(c[2], c[1]) / math.PI / 2.0
	if h < 0 {
		h = 1.0 + h
	}
	return Oklch{l = c[0], c = chroma, h = h, a = c[3]}
}

@(require_results)
oklch_to_oklab :: proc "contextless" (c: Oklch) -> Oklab {
	angle := c.h * math.PI * 2.0
	return Oklab{c.l, c.c * math.cos(angle), c.c * math.sin(angle), c.a}
}

@(require_results)
rgb_to_oklab :: proc "contextless" (c: Rgb) -> Oklab {
	return xyz_to_oklab(linear_rgb_to_xyz(rgb_gamma_to_linear(c)))
}

@(require_results)
oklab_to_rgb :: proc "contextless" (c: Oklab) -> Rgb {
	return rgb_linear_to_gamma(xyz_to_linear_rgb(oklab_to_xyz(c)))
}

@(require_results)
rgb_to_oklch :: proc "contextless" (c: Rgb) -> Oklch {
	return oklab_to_oklch(rgb_to_oklab(c))
}

@(require_results)
oklch_to_rgb :: proc "contextless" (c: Oklch) -> Rgb {
	return oklab_to_rgb(oklch_to_oklab(c))
}

// Perceptual color mixing in Oklab space (thread-safe, zero global scratch).
@(require_results)
mix_colors :: proc "contextless" (a, b: Rgb, ratio: f64) -> Rgb {
	t := clamp(ratio, 0.0, 1.0)
	u := rgb_to_oklab(a)
	v := rgb_to_oklab(b)
	mixed := u * (1.0 - t) + v * t
	return oklab_to_rgb(mixed)
}

@(private)
hex_nibble :: proc "contextless" (ch: byte) -> (u8, bool) {
	switch ch {
	case '0' ..= '9':
		return ch - '0', true
	case 'a' ..= 'f':
		return ch - 'a' + 10, true
	case 'A' ..= 'F':
		return ch - 'A' + 10, true
	case:
		return 0, false
	}
}

@(private)
hex_byte :: proc "contextless" (hi, lo: byte) -> (v: u8, ok: bool) {
	a := hex_nibble(hi) or_return
	b := hex_nibble(lo) or_return
	return (a << 4) | b, true
}

// Parses #RGB, #RGBA, #RRGGBB, or #RRGGBBAA hex color strings without regex.
@(require_results)
parse_hex :: proc "contextless" (s: string) -> (c: Rgb, ok: bool) {
	if len(s) < 4 || s[0] != '#' {
		return {}, false
	}
	switch len(s) {
	case 4:
		r := hex_nibble(s[1]) or_return
		g := hex_nibble(s[2]) or_return
		b := hex_nibble(s[3]) or_return
		return Rgb{
			f64((r << 4) | r) / 255.0,
			f64((g << 4) | g) / 255.0,
			f64((b << 4) | b) / 255.0,
			1.0,
		}, true
	case 5:
		r := hex_nibble(s[1]) or_return
		g := hex_nibble(s[2]) or_return
		b := hex_nibble(s[3]) or_return
		a := hex_nibble(s[4]) or_return
		return Rgb{
			f64((r << 4) | r) / 255.0,
			f64((g << 4) | g) / 255.0,
			f64((b << 4) | b) / 255.0,
			f64((a << 4) | a) / 255.0,
		}, true
	case 7:
		r := hex_byte(s[1], s[2]) or_return
		g := hex_byte(s[3], s[4]) or_return
		b := hex_byte(s[5], s[6]) or_return
		return Rgb{f64(r) / 255.0, f64(g) / 255.0, f64(b) / 255.0, 1.0}, true
	case 9:
		r := hex_byte(s[1], s[2]) or_return
		g := hex_byte(s[3], s[4]) or_return
		b := hex_byte(s[5], s[6]) or_return
		a := hex_byte(s[7], s[8]) or_return
		return Rgb{f64(r) / 255.0, f64(g) / 255.0, f64(b) / 255.0, f64(a) / 255.0}, true
	case:
		return {}, false
	}
}
