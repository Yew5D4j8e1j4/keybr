package keybr_math

// Math utilities: exponential smoothing filter, range, empirical distribution,
// polynomial evaluation/derivatives, Gaussian elimination (SLE), linear and
// polynomial regression, R^2, and shared-key histograms.
// Ported from packages/keybr-math in idiomatic Odin.

import sa "core:container/small_array"
import "core:math"

POLY_MAX_COEFS :: 16
SLE_MAX_SIZE   :: POLY_MAX_COEFS

// Returns true when there are enough data points for chart/stats display.
@(require_results)
has_data :: proc "contextless" (length: int) -> bool {
	return length >= 5
}

// Exponential smoothing filter (ZII-friendly once alpha is set).
Filter :: struct {
	alpha: f64,
	value: f64,
	n:     int,
}

@(require_results)
filter_make :: proc "contextless" (alpha: f64) -> Filter {
	return Filter{alpha = alpha}
}

@(require_results)
filter_make_smooth :: proc "contextless" (smoothness: f64) -> Filter {
	return Filter{alpha = 1.0 / math.pow(10.0, smoothness * 3.0)}
}

// Adds a new sample and returns the updated smoothed value.
@(require_results)
filter_add :: proc "contextless" (f: ^Filter, v: f64) -> f64 {
	f.n += 1
	if f.n > 1 {
		f.value = f.alpha * v + (1.0 - f.alpha) * f.value
	} else {
		f.value = v
	}
	return f.value
}

// Nearest-neighbour resampling into a caller-provided destination slice.
resample_into :: proc "contextless" (data: []f64, dst: []f64) {
	if len(data) == 0 || len(dst) == 0 {
		return
	}
	r := f64(len(data)) / f64(len(dst))
	for i in 0 ..< len(dst) {
		idx := int(math.floor(f64(i) * r))
		dst[i] = data[idx]
	}
}

// Arena-friendly nearest-neighbour resampling.
@(require_results)
resample :: proc(data: []f64, new_length: int, allocator := context.allocator) -> []f64 {
	dst := make([]f64, new_length, allocator)
	resample_into(data, dst)
	return dst
}

// Numeric range [min, max]. Zero-initialized Range is undefined (empty),
// avoiding upstream's NaN sentinel.
Range :: struct {
	min:     f64,
	max:     f64,
	has_min: bool,
	has_max: bool,
}

@(require_results)
range_make :: proc "contextless" (min_val, max_val: f64) -> Range {
	return Range{
		min     = min_val,
		max     = max_val,
		has_min = true,
		has_max = true,
	}
}

@(require_results)
range_from :: proc "contextless" (values: []f64) -> Range {
	r: Range
	range_adjust(&r, values)
	return r
}

@(require_results)
range_defined :: proc "contextless" (r: Range) -> bool {
	return r.has_min && r.has_max
}

range_set_min :: proc "contextless" (r: ^Range, value: f64) {
	if r.has_min {
		r.min = min(r.min, value)
	} else {
		r.min = value
		r.has_min = true
	}
}

range_set_max :: proc "contextless" (r: ^Range, value: f64) {
	if r.has_max {
		r.max = max(r.max, value)
	} else {
		r.max = value
		r.has_max = true
	}
}

range_adjust :: proc "contextless" (r: ^Range, values: []f64) {
	for v in values {
		range_set_min(r, v)
		range_set_max(r, v)
	}
}

@(require_results)
range_span :: proc "contextless" (r: Range) -> (span: f64, ok: bool) {
	if !range_defined(r) {
		return 0, false
	}
	return r.max - r.min, true
}

@(require_results)
range_normalize :: proc "contextless" (r: Range, value: f64, width: f64 = 0) -> (norm: f64, ok: bool) {
	if !range_defined(r) {
		return 0, false
	}
	if r.max == r.min {
		return r.min, true
	}
	return (value - r.min) / (r.max - r.min + width), true
}

@(require_results)
range_round :: proc "contextless" (r: ^Range, step: f64) -> bool {
	if !range_defined(r^) {
		return false
	}
	t0 := r.max / step
	r0 := math.floor(t0)
	if t0 != r0 {
		r.max = (r0 + 1) * step
	}
	t1 := r.min / step
	r1 := math.ceil(t1)
	if t1 != r1 {
		r.min = (r1 - 1) * step
	}
	return true
}

// Empirical distribution function (PMF and CDF).
Distribution :: struct {
	samples: []f64,
	pmf:     []f64,
	cdf:     []f64,
}

@(require_results)
distribution_make :: proc(samples: []f64, allocator := context.allocator) -> Distribution {
	n := len(samples)
	out_samples := make([]f64, n, allocator)
	pmf := make([]f64, n, allocator)
	cdf := make([]f64, n, allocator)
	copy(out_samples, samples)

	total_sum: f64 = 0
	for v in samples {
		total_sum += v
	}
	running_sum: f64 = 0
	for i in 0 ..< n {
		p := samples[i] / total_sum
		pmf[i] = p
		running_sum += p
		cdf[i] = running_sum
	}

	return Distribution{
		samples = out_samples,
		pmf     = pmf,
		cdf     = cdf,
	}
}

@(require_results)
distribution_pmf :: proc "contextless" (d: Distribution, index: f64) -> f64 {
	i := int(math.round(index))
	if i < 0 || i >= len(d.samples) {
		return 0
	}
	return d.pmf[i]
}

@(require_results)
distribution_cdf :: proc "contextless" (d: Distribution, index: f64) -> f64 {
	i := int(math.round(index))
	if i < 0 {
		return 0
	}
	if i >= len(d.samples) {
		return 1
	}
	return d.cdf[i]
}

// Scales a value in [0, 1] to a histogram index.
@(require_results)
distribution_scale :: proc "contextless" (d: Distribution, value: f64) -> int {
	n := len(d.samples)
	if n == 0 {
		return 0
	}
	i := int(math.round(value * f64(n - 1)))
	return clamp(i, 0, n - 1)
}

// Scales a histogram index to a value in [0, 1].
@(require_results)
distribution_unscale :: proc "contextless" (d: Distribution, index: f64) -> f64 {
	n := len(d.samples)
	i := int(math.round(index))
	if i < 0 {
		return 0
	}
	if i >= n - 1 {
		return 1
	}
	return f64(i) / f64(n - 1)
}

// Flat value-type polynomial (replaces upstream's 5-class Polynomial hierarchy).
// Coefficients are stored ascending: coef[0] + coef[1]*x + coef[2]*x^2 + ...
Polynomial :: struct {
	coefs: sa.Small_Array(POLY_MAX_COEFS, f64),
}

@(require_results)
polynomial_from :: proc "contextless" (raw_coefs: []f64) -> (poly: Polynomial, ok: bool) {
	if len(raw_coefs) == 0 || len(raw_coefs) > POLY_MAX_COEFS {
		return {}, false
	}
	n := len(raw_coefs)
	for n > 1 && raw_coefs[n - 1] == 0 {
		n -= 1
	}
	for i in 0 ..< n {
		sa.push_back(&poly.coefs, raw_coefs[i])
	}
	return poly, true
}

@(require_results)
polynomial_degree :: proc "contextless" (p: Polynomial) -> int {
	n := sa.len(p.coefs)
	return n > 0 ? n - 1 : 0
}

@(require_results)
polynomial_slice :: proc "contextless" (p: ^Polynomial) -> []f64 {
	return sa.slice(&p.coefs)
}

@(require_results)
polynomial_eval :: proc "contextless" (p: Polynomial, x: f64) -> f64 {
	n := sa.len(p.coefs)
	switch n {
	case 0:
		return 0
	case 1:
		return p.coefs.data[0]
	case 2:
		return p.coefs.data[0] + p.coefs.data[1] * x
	case 3:
		return p.coefs.data[0] + p.coefs.data[1] * x + p.coefs.data[2] * x * x
	case 4:
		return p.coefs.data[0] + p.coefs.data[1] * x + p.coefs.data[2] * x * x + p.coefs.data[3] * x * x * x
	case:
		y: f64 = 0
		for i := n - 1; i > 0; i -= 1 {
			y = (y + p.coefs.data[i]) * x
		}
		return y + p.coefs.data[0]
	}
}

@(require_results)
polynomial_derivative :: proc "contextless" (p: Polynomial) -> Polynomial {
	n := sa.len(p.coefs)
	if n <= 1 {
		out, _ := polynomial_from([]f64{0})
		return out
	}
	buf: [POLY_MAX_COEFS]f64
	for i in 1 ..< n {
		buf[i - 1] = p.coefs.data[i] * f64(i)
	}
	out, _ := polynomial_from(buf[:n - 1])
	return out
}

// System of Linear Equations (column-major augmented matrix matching upstream Sle).
// A[col][row], with y stored in column A[size].
Sle :: struct {
	size: int,
	a:    [SLE_MAX_SIZE + 1][SLE_MAX_SIZE]f64,
}

@(require_results)
sle_solve :: proc "contextless" (s: ^Sle, out: []f64) -> bool {
	n := s.size
	if n <= 0 || n > SLE_MAX_SIZE || len(out) < n {
		return false
	}

	for i in 0 ..< n {
		max_row := i
		for j in i + 1 ..< n {
			if abs(s.a[i][j]) > abs(s.a[i][max_row]) {
				max_row = j
			}
		}
		for k in i ..= n {
			s.a[k][i], s.a[k][max_row] = s.a[k][max_row], s.a[k][i]
		}
		for j in i + 1 ..< n {
			for k := n; k >= i; k -= 1 {
				s.a[k][j] -= (s.a[k][i] * s.a[i][j]) / s.a[i][i]
			}
		}
	}

	for j := n - 1; j >= 0; j -= 1 {
		sum: f64 = 0
		for k in j + 1 ..< n {
			sum += s.a[k][j] * out[k]
		}
		out[j] = (s.a[n][j] - sum) / s.a[j][j]
	}
	return true
}

// Ordinary least-squares linear regression.
@(require_results)
linear_regression :: proc "contextless" (vx, vy: []f64) -> (poly: Polynomial, ok: bool) {
	n := len(vx)
	if n == 0 || n != len(vy) {
		return {}, false
	}

	sx, sy: f64
	for i in 0 ..< n {
		sx += vx[i]
		sy += vy[i]
	}
	mx := sx / f64(n)
	my := sy / f64(n)

	s1, s2: f64
	for i in 0 ..< n {
		t0 := vx[i] - mx
		t1 := vy[i] - my
		s1 += t0 * t1
		s2 += t0 * t0
	}
	b := s1 / s2
	a := my - b * mx
	return polynomial_from([]f64{a, b})
}

// Ordinary least-squares polynomial regression of given degree (< SLE_MAX_SIZE).
@(require_results)
polynomial_regression :: proc "contextless" (vx, vy: []f64, degree: int) -> (poly: Polynomial, ok: bool) {
	if degree == 1 {
		return linear_regression(vx, vy)
	}
	n := len(vx)
	size := degree + 1
	if n == 0 || n != len(vy) || degree < 0 || size > SLE_MAX_SIZE {
		return {}, false
	}

	sle := Sle{size = size}
	for i in 0 ..< size {
		for j in 0 ..< size {
			t: f64 = 0
			for l in 0 ..< n {
				t += math.pow(vx[l], f64(i + j))
			}
			sle.a[i][j] = t
		}
	}
	for i in 0 ..< size {
		t: f64 = 0
		for l in 0 ..< n {
			t += math.pow(vx[l], f64(i)) * vy[l]
		}
		sle.a[size][i] = t
	}

	coefs: [SLE_MAX_SIZE]f64
	if !sle_solve(&sle, coefs[:size]) {
		return {}, false
	}
	return polynomial_from(coefs[:size])
}

// Coefficient of determination R^2 for a polynomial model.
@(require_results)
r2_polynomial :: proc "contextless" (vx, vy: []f64, model: Polynomial) -> (r2: f64, ok: bool) {
	n := len(vx)
	if n == 0 || n != len(vy) {
		return 0, false
	}
	sy: f64 = 0
	for y in vy {
		sy += y
	}
	my := sy / f64(n)
	ss_res, ss_tot: f64
	for i in 0 ..< n {
		t0 := vy[i] - polynomial_eval(model, vx[i])
		t1 := vy[i] - my
		ss_res += t0 * t0
		ss_tot += t1 * t1
	}
	return 1.0 - ss_res / ss_tot, true
}

// Coefficient of determination R^2 for an arbitrary callback model.
@(require_results)
r2_proc :: proc(vx, vy: []f64, eval: proc(x: f64) -> f64) -> (r2: f64, ok: bool) {
	n := len(vx)
	if n == 0 || n != len(vy) {
		return 0, false
	}
	sy: f64 = 0
	for y in vy {
		sy += y
	}
	my := sy / f64(n)
	ss_res, ss_tot: f64
	for i in 0 ..< n {
		t0 := vy[i] - eval(vx[i])
		t1 := vy[i] - my
		ss_res += t0 * t0
		ss_tot += t1 * t1
	}
	return 1.0 - ss_res / ss_tot, true
}

// Insertion-ordered unique key set (arena-backed).
Key_Set :: struct($T: typeid) {
	keys: [dynamic]T,
}

key_set_init :: proc(ks: ^Key_Set($T), initial: []T = nil, allocator := context.allocator) {
	ks.keys = make([dynamic]T, 0, len(initial), allocator)
	for k in initial {
		key_set_add(ks, k)
	}
}

key_set_add :: proc(ks: ^Key_Set($T), key: T) {
	for existing in ks.keys {
		if existing == key {
			return
		}
	}
	append(&ks.keys, key)
}

// Frequency histogram backed by a shared Key_Set (arena-friendly).
Histogram :: struct($T: typeid) {
	key_set: ^Key_Set(T),
	entries: map[T]f64,
}

histogram_init :: proc(h: ^Histogram($T), key_set: ^Key_Set(T), allocator := context.allocator) {
	h.key_set = key_set
	h.entries = make(map[T]f64, 0, allocator)
}

@(require_results)
histogram_has :: proc(h: ^Histogram($T), key: T) -> bool {
	return key in h.entries
}

@(require_results)
histogram_get :: proc(h: ^Histogram($T), key: T) -> f64 {
	return h.entries[key] or_else 0
}

@(require_results)
histogram_set :: proc(h: ^Histogram($T), key: T, value: f64) -> bool {
	if math.is_nan(value) || value < 0 {
		return false
	}
	key_set_add(h.key_set, key)
	h.entries[key] = value
	return true
}

@(require_results)
histogram_add :: proc(h: ^Histogram($T), key: T, value: f64) -> bool {
	if math.is_nan(value) || value < 0 {
		return false
	}
	key_set_add(h.key_set, key)
	h.entries[key] = histogram_get(h, key) + value
	return true
}

@(require_results)
histogram_values :: proc(h: ^Histogram($T), allocator := context.allocator) -> []f64 {
	out := make([]f64, len(h.key_set.keys), allocator)
	for k, i in h.key_set.keys {
		out[i] = histogram_get(h, k)
	}
	return out
}
