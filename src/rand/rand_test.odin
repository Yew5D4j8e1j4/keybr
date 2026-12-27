package keybr_rand

import "core:math"
import "core:mem"
import "core:slice"
import "core:testing"

@(test)
test_hash_code :: proc(t: ^testing.T) {
	testing.expect_value(t, hash_code(""), u32(0x00000001))
	testing.expect_value(t, hash_code("hello"), u32(0x079df171))
	testing.expect_value(t, hash_code("what a terrible failure"), u32(0x06092247))
}

@(test)
test_lcg_seed_zero_and_mark :: proc(t: ^testing.T) {
	expected := [10]f64{
		0.820714111905545, 0.27441065199673176, 0.8687889338470995,
		0.18757659289985895, 0.8701588599942625, 0.5754949823021889,
		0.3914763671346009, 0.19025478418916464, 0.7869338910095394,
		0.5362008791416883,
	}

	rng := lcg_make(0)
	mark := rng_mark(&rng)

	for exp in expected {
		testing.expect_value(t, next_f64(&rng), exp)
	}

	rng_reset(&rng, mark)

	for exp in expected {
		testing.expect_value(t, next_f64(&rng), exp)
	}
}

@(test)
test_lcg_range_and_uniqueness :: proc(t: ^testing.T) {
	rng := lcg_make(123)
	values: [10000]f64
	for i in 0 ..< len(values) {
		v := next_f64(&rng)
		testing.expect(t, !math.is_nan(v))
		testing.expect(t, v >= 0 && v < 1)
		values[i] = v
	}
	slice.sort(values[:])
	for i in 1 ..< len(values) {
		testing.expect(t, values[i] != values[i - 1])
	}
}

@(test)
test_xorshift128plus_seed_zero_and_mark :: proc(t: ^testing.T) {
	expected := [10]f64{
		0.8188071976512541, 0.35284151104863315, 0.1154818549470662,
		0.3231400085839691, 0.30933229322965183, 0.7985074772781063,
		0.8558122627970669, 0.16525380253246813, 0.432012156897983,
		0.1099219469360031,
	}

	rng := xorshift128plus_make(0)
	mark := rng_mark(&rng)

	for exp in expected {
		testing.expect_value(t, next_f64(&rng), exp)
	}

	rng_reset(&rng, mark)

	for exp in expected {
		testing.expect_value(t, next_f64(&rng), exp)
	}
}

@(test)
test_xorshift128plus_range_and_uniqueness :: proc(t: ^testing.T) {
	rng := xorshift128plus_make(123)
	values: [10000]f64
	for i in 0 ..< len(values) {
		v := next_f64(&rng)
		testing.expect(t, !math.is_nan(v))
		testing.expect(t, v >= 0 && v < 1)
		values[i] = v
	}
	slice.sort(values[:])
	for i in 1 ..< len(values) {
		testing.expect(t, values[i] != values[i - 1])
	}
}

@(test)
test_fake_rng :: proc(t: ^testing.T) {
	rng := fake_rng_make(4)
	mark := rng_mark(&rng)
	testing.expect_value(t, next_f64(&rng), 0.0)
	testing.expect_value(t, next_f64(&rng), 0.25)
	testing.expect_value(t, next_f64(&rng), 0.5)
	testing.expect_value(t, next_f64(&rng), 0.75)
	testing.expect_value(t, next_f64(&rng), 0.0)
	rng_reset(&rng, mark)
	testing.expect_value(t, next_f64(&rng), 0.0)
}

@(test)
test_random_sample :: proc(t: ^testing.T) {
	r0 := lcg_make(0)
	v, ok := random_sample([]int{0}, &r0)
	testing.expect(t, ok)
	testing.expect_value(t, v, 0)

	r1 := lcg_make(0)
	v, ok = random_sample([]int{0, 1}, &r1)
	testing.expect(t, ok)
	testing.expect_value(t, v, 1)

	r2 := lcg_make(0)
	v, ok = random_sample([]int{0, 1, 2}, &r2)
	testing.expect(t, ok)
	testing.expect_value(t, v, 2)

	r3 := lcg_make(0)
	v, ok = random_sample([]int{0, 1, 2, 3}, &r3)
	testing.expect(t, ok)
	testing.expect_value(t, v, 3)

	_, ok_empty := random_sample([]int{}, &r3)
	testing.expect(t, !ok_empty)
}

@(test)
test_weighted_random_sample :: proc(t: ^testing.T) {
	Item :: struct {
		v: int,
		w: f64,
	}
	items := [5]Item{
		{v = 1, w = 0},
		{v = 2, w = 0},
		{v = 3, w = 1},
		{v = 4, w = 0},
		{v = 5, w = 0},
	}
	rng := lcg_make(0)
	got, ok := weighted_random_sample(items[:], proc(item: Item) -> f64 {
		return item.w
	}, &rng)
	testing.expect(t, ok)
	testing.expect_value(t, got.v, 3)
}

@(test)
test_random_samples_without_replacement :: proc(t: ^testing.T) {
	list := [10]int{0, 1, 2, 3, 4, 5, 6, 7, 8, 9}
	expected_seed0 := [10]int{8, 3, 0, 4, 9, 7, 5, 6, 1, 2}
	expected_seed1 := [10]int{3, 8, 1, 0, 2, 6, 4, 9, 7, 5}

	// Test zero-alloc in-place version for all sizes 0..=10.
	for size in 0 ..= 10 {
		scratch := list
		rng := lcg_make(0)
		got, ok := random_samples_inplace(scratch[:], size, &rng)
		testing.expect(t, ok)
		testing.expect(t, slice.equal(got, expected_seed0[:size]))
	}

	// Test arena-backed version with seed 1.
	arena_buf: [256]byte
	arena: mem.Arena
	mem.arena_init(&arena, arena_buf[:])
	rng1 := lcg_make(1)
	got1, ok1 := random_samples(list[:], 10, &rng1, mem.arena_allocator(&arena))
	testing.expect(t, ok1)
	testing.expect(t, slice.equal(got1, expected_seed1[:]))
}
