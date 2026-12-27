package keybr_math

import "core:mem"
import "core:slice"
import "core:testing"

@(test)
test_filter :: proc(t: ^testing.T) {
	f := filter_make(0.5)
	testing.expect_value(t, f.n, 0)
	testing.expect_value(t, filter_add(&f, 1), 1.0)
	testing.expect_value(t, f.n, 1)
	testing.expect_value(t, filter_add(&f, 1), 1.0)
	testing.expect_value(t, f.n, 2)
	testing.expect_value(t, filter_add(&f, 1), 1.0)
	testing.expect_value(t, f.n, 3)
	testing.expect_value(t, filter_add(&f, 5), 3.0)
	testing.expect_value(t, f.n, 4)
	testing.expect_value(t, filter_add(&f, 5), 4.0)
	testing.expect_value(t, f.n, 5)
	testing.expect_value(t, filter_add(&f, 5), 4.5)
	testing.expect_value(t, f.n, 6)
}

@(test)
test_resample :: proc(t: ^testing.T) {
	out4: [4]f64
	resample_into([]f64{1, 2}, out4[:])
	testing.expect(t, slice.equal(out4[:], []f64{1, 1, 2, 2}))

	out2: [2]f64
	resample_into([]f64{1, 1, 2, 2}, out2[:])
	testing.expect(t, slice.equal(out2[:], []f64{1, 2}))
}

@(test)
test_range :: proc(t: ^testing.T) {
	r: Range
	testing.expect(t, !range_defined(r))
	_, ok_span := range_span(r)
	testing.expect(t, !ok_span)
	testing.expect(t, !range_round(&r, 1))

	range_set_min(&r, 0)
	testing.expect(t, !range_defined(r))

	range_set_max(&r, 0)
	testing.expect(t, range_defined(r))
	span, ok_span2 := range_span(r)
	testing.expect(t, ok_span2)
	testing.expect_value(t, span, 0.0)
	testing.expect(t, range_round(&r, 1))

	range_set_min(&r, -1)
	range_set_max(&r, +1)
	range_set_min(&r, 0)
	range_set_max(&r, 0)
	testing.expect_value(t, r.min, -1.0)
	testing.expect_value(t, r.max, 1.0)

	range_adjust(&r, []f64{-1, +2, -2, +1})
	testing.expect_value(t, r.min, -2.0)
	testing.expect_value(t, r.max, 2.0)

	r2 := range_make(3, 3)
	testing.expect(t, range_round(&r2, 1))
	testing.expect_value(t, r2.min, 3.0)
	testing.expect_value(t, r2.max, 3.0)
	testing.expect(t, range_round(&r2, 5))
	testing.expect_value(t, r2.min, 0.0)
	testing.expect_value(t, r2.max, 5.0)
}

@(test)
test_distribution :: proc(t: ^testing.T) {
	buf: [512]byte
	arena: mem.Arena
	mem.arena_init(&arena, buf[:])
	d := distribution_make([]f64{0, 10, 20, 30, 40}, mem.arena_allocator(&arena))

	testing.expect_value(t, distribution_pmf(d, -1), 0.0)
	testing.expect_value(t, distribution_pmf(d, 0), 0.0)
	testing.expect_value(t, distribution_pmf(d, 1), 0.1)
	testing.expect_value(t, distribution_pmf(d, 2), 0.2)
	testing.expect_value(t, distribution_pmf(d, 3), 0.3)
	testing.expect_value(t, distribution_pmf(d, 4), 0.4)
	testing.expect_value(t, distribution_pmf(d, 5), 0.0)
	testing.expect_value(t, distribution_pmf(d, 1.1), 0.1)
	testing.expect_value(t, distribution_pmf(d, 1.9), 0.2)

	testing.expect_value(t, distribution_cdf(d, -1), 0.0)
	testing.expect_value(t, distribution_cdf(d, 0), 0.0)
	testing.expect_value(t, distribution_cdf(d, 1), 0.1)
	testing.expect_value(t, distribution_cdf(d, 2), 0.30000000000000004)
	testing.expect_value(t, distribution_cdf(d, 3), 0.6000000000000001)
	testing.expect_value(t, distribution_cdf(d, 4), 1.0)
	testing.expect_value(t, distribution_cdf(d, 5), 1.0)
	testing.expect_value(t, distribution_cdf(d, 1.1), 0.1)
	testing.expect_value(t, distribution_cdf(d, 1.9), 0.30000000000000004)

	testing.expect_value(t, distribution_scale(d, -1.0), 0)
	testing.expect_value(t, distribution_scale(d, 0.0), 0)
	testing.expect_value(t, distribution_scale(d, 0.5), 2)
	testing.expect_value(t, distribution_scale(d, 1.0), 4)
	testing.expect_value(t, distribution_scale(d, 2.0), 4)

	testing.expect_value(t, distribution_unscale(d, -1), 0.0)
	testing.expect_value(t, distribution_unscale(d, 0), 0.0)
	testing.expect_value(t, distribution_unscale(d, 2), 0.5)
	testing.expect_value(t, distribution_unscale(d, 4), 1.0)
	testing.expect_value(t, distribution_unscale(d, 5), 1.0)
}

@(test)
test_polynomial :: proc(t: ^testing.T) {
	p0, ok0 := polynomial_from([]f64{1})
	testing.expect(t, ok0)
	testing.expect_value(t, polynomial_degree(p0), 0)
	testing.expect_value(t, polynomial_eval(p0, 1), 1.0)
	testing.expect_value(t, polynomial_eval(p0, 2), 1.0)
	d0 := polynomial_derivative(p0)
	testing.expect(t, slice.equal(polynomial_slice(&d0), []f64{0}))

	p1, ok1 := polynomial_from([]f64{2, 1})
	testing.expect(t, ok1)
	testing.expect_value(t, polynomial_degree(p1), 1)
	testing.expect_value(t, polynomial_eval(p1, 1), 3.0)
	testing.expect_value(t, polynomial_eval(p1, 2), 4.0)
	d1 := polynomial_derivative(p1)
	testing.expect(t, slice.equal(polynomial_slice(&d1), []f64{1}))

	p2, ok2 := polynomial_from([]f64{3, 2, 1})
	testing.expect(t, ok2)
	testing.expect_value(t, polynomial_degree(p2), 2)
	testing.expect_value(t, polynomial_eval(p2, 1), 6.0)
	testing.expect_value(t, polynomial_eval(p2, 2), 11.0)
	d2 := polynomial_derivative(p2)
	testing.expect(t, slice.equal(polynomial_slice(&d2), []f64{2, 2}))

	p3, ok3 := polynomial_from([]f64{4, 3, 2, 1})
	testing.expect(t, ok3)
	testing.expect_value(t, polynomial_degree(p3), 3)
	testing.expect_value(t, polynomial_eval(p3, 1), 10.0)
	testing.expect_value(t, polynomial_eval(p3, 2), 26.0)
	d3 := polynomial_derivative(p3)
	testing.expect(t, slice.equal(polynomial_slice(&d3), []f64{3, 4, 3}))

	// Trim trailing zeros.
	t1, _ := polynomial_from([]f64{0, 0, 0})
	testing.expect(t, slice.equal(polynomial_slice(&t1), []f64{0}))
	t2, _ := polynomial_from([]f64{3, 2, 1, 0, 0, 0})
	testing.expect(t, slice.equal(polynomial_slice(&t2), []f64{3, 2, 1}))
}

@(test)
test_sle :: proc(t: ^testing.T) {
	s := Sle{size = 3}
	s.a[0][0] = 1
	s.a[1][1] = 2
	s.a[2][2] = 3
	s.a[3][0] = 1
	s.a[3][1] = 2
	s.a[3][2] = 3
	out: [3]f64
	testing.expect(t, sle_solve(&s, out[:]))
	testing.expect(t, slice.equal(out[:], []f64{1, 1, 1}))
}

@(test)
test_linear_and_polynomial_regression :: proc(t: ^testing.T) {
	vx := []f64{0, 1, 2, 3, 4}

	pa, oka := linear_regression(vx, []f64{0, 0, 0, 0, 0})
	testing.expect(t, oka)
	testing.expect_value(t, polynomial_degree(pa), 0)
	testing.expect_value(t, polynomial_eval(pa, 6), 0.0)

	pb, okb := linear_regression(vx, []f64{1, 1, 1, 1, 1})
	testing.expect(t, okb)
	testing.expect_value(t, polynomial_degree(pb), 0)
	testing.expect_value(t, polynomial_eval(pb, 6), 1.0)

	pc, okc := linear_regression(vx, []f64{1, 2, 3, 4, 5})
	testing.expect(t, okc)
	testing.expect_value(t, polynomial_degree(pc), 1)
	testing.expect_value(t, polynomial_eval(pc, 6), 7.0)

	// Degree-2 quadratic y = 3 + 2x + x^2.
	pd, okd := polynomial_regression(vx, []f64{3, 6, 11, 18, 27}, 2)
	testing.expect(t, okd)
	testing.expect_value(t, polynomial_degree(pd), 2)
	testing.expect(t, abs(polynomial_eval(pd, 0) - 3.0) < 1e-12)
	testing.expect(t, abs(polynomial_eval(pd, 3) - 18.0) < 1e-12)
	testing.expect(t, abs(polynomial_eval(pd, 6) - 51.0) < 1e-12)
}

@(test)
test_r2 :: proc(t: ^testing.T) {
	vx := []f64{1, 2, 3, 4, 5}
	vy := []f64{1, 2, 3, 4, 5}
	r1, ok1 := r2_proc(vx, vy, proc(x: f64) -> f64 { return x })
	testing.expect(t, ok1)
	testing.expect_value(t, r1, 1.0)

	r2, ok2 := r2_proc(vx, vy, proc(x: f64) -> f64 { return x * 0.9 })
	testing.expect(t, ok2)
	testing.expect(t, abs(r2 - 0.945) < 1e-12)
}

@(test)
test_histogram_shared_key_set :: proc(t: ^testing.T) {
	buf: [4096]byte
	arena: mem.Arena
	mem.arena_init(&arena, buf[:])
	alloc := mem.arena_allocator(&arena)

	ks: Key_Set(string)
	key_set_init(&ks, []string{"a", "b"}, alloc)

	a, b: Histogram(string)
	histogram_init(&a, &ks, alloc)
	histogram_init(&b, &ks, alloc)

	testing.expect(t, histogram_set(&a, "a", 1))
	testing.expect(t, histogram_add(&b, "c", 1))
	testing.expect(t, histogram_add(&b, "c", 1))
	key_set_add(&ks, "d")

	testing.expect(t, slice.equal(ks.keys[:], []string{"a", "b", "c", "d"}))
	testing.expect(t, slice.equal(histogram_values(&a, alloc), []f64{1, 0, 0, 0}))
	testing.expect(t, slice.equal(histogram_values(&b, alloc), []f64{0, 0, 2, 0}))
}
