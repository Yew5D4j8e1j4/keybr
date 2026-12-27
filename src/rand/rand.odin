package keybr_rand

// Deterministic pseudo-random number generators, string hashing, and sampling
// ported from packages/keybr-rand.

// Default LCG constants (glibc parameters, matching upstream keybr-rand).
LCG_A :: 0x41c64e6d
LCG_C :: 0x00003039
LCG_M :: 0x80000000

// Linear Congruential Generator (glibc parameters) using exact u64 arithmetic.
Lcg :: struct {
	x: u32,
}

// XorShift128+ generator using native u64 state (upstream emulated 64-bit
// shifts with pairs of 32-bit JS numbers; u64 produces identical 53-bit floats).
Xor_Shift_128_Plus :: struct {
	s0: u64,
	s1: u64,
}

// Deterministic cycling generator returning 0/length, 1/length, ...
Fake_Rng :: struct {
	length: int,
	index:  int,
}

// Value-type RNG sum type. Because state is a plain value, saving/restoring a
// mark is simply copying the Rng value (or calling rng_mark / rng_reset).
Rng :: union {
	Lcg,
	Xor_Shift_128_Plus,
	Fake_Rng,
}

@(require_results)
lcg_make :: proc "contextless" (seed: u32) -> Rng {
	return Lcg{x = seed ~ 0x3fc28cf6}
}

@(require_results)
xorshift128plus_make :: proc "contextless" (seed: u32) -> Rng {
	lo0 := u64(seed ~ 0x1f9d38af)
	hi0 := u64(seed ~ 0xaf410049)
	lo1 := u64(seed ~ 0xbd21e214)
	hi1 := u64(seed ~ 0xd19d592c)
	return Xor_Shift_128_Plus{
		s0 = (hi0 << 32) | lo0,
		s1 = (hi1 << 32) | lo1,
	}
}

@(require_results)
fake_rng_make :: proc "contextless" (length: int) -> Rng {
	return Fake_Rng{length = length, index = 0}
}

// Returns the next pseudo-random number in [0, 1).
@(require_results)
next_f64 :: proc "contextless" (rng: ^Rng) -> f64 {
	switch &r in rng {
	case Lcg:
		// Exact 64-bit integer arithmetic (true glibc LCG, no JS f64 precision loss).
		r.x = u32((u64(LCG_A) * u64(r.x) + u64(LCG_C)) & (LCG_M - 1))
		return f64(r.x) / f64(LCG_M)

	case Xor_Shift_128_Plus:
		s1 := r.s0
		s0 := r.s1
		r.s0 = s0
		s1 ~= s1 << 23
		s1 ~= s1 >> 17
		s1 ~= s0
		s1 ~= s0 >> 26
		r.s1 = s1
		a := u32(r.s0 >> 32)
		b := u32(r.s0)
		return (f64(a >> 5) * 0x4000000 + f64(b >> 6)) * (1.0 / 0x20000000000000)

	case Fake_Rng:
		if r.length <= 0 {
			return 0
		}
		v := f64(r.index) / f64(r.length)
		r.index += 1
		if r.index == r.length {
			r.index = 0
		}
		return v
	}
	return 0
}

// Saves the current RNG stream position.
@(require_results)
rng_mark :: proc "contextless" (rng: ^Rng) -> Rng {
	return rng^
}

// Restores a previously saved RNG stream position.
rng_reset :: proc "contextless" (rng: ^Rng, mark: Rng) {
	rng^ = mark
}

// 32-bit string hash matching upstream hashCode (Java-style 31*h + c).
// Uses u32 wrapping arithmetic over UTF-8 code points (identical to UTF-16
// charCodeAt for BMP characters).
@(require_results)
hash_code :: proc "contextless" (value: string) -> u32 {
	result: u32 = 1
	for r in value {
		result = result * 31 + u32(r)
	}
	return result
}

// Selects a uniform random element from a non-empty slice.
@(require_results)
random_sample :: proc "contextless" (list: []$T, rng: ^Rng) -> (value: T, ok: bool) {
	if len(list) == 0 {
		return {}, false
	}
	idx := int(next_f64(rng) * f64(len(list)))
	return list[idx], true
}

// Selects a weighted random element from a non-empty slice.
@(require_results)
weighted_random_sample :: proc(
	list: []$T,
	weight: proc(v: T) -> f64,
	rng: ^Rng,
) -> (value: T, ok: bool) {
	if len(list) == 0 {
		return {}, false
	}
	sum: f64 = 0
	for v in list {
		sum += weight(v)
	}
	r := next_f64(rng) * sum
	for v in list {
		w := weight(v)
		if r <= w {
			return v, true
		}
		r -= w
	}
	return {}, false
}

// Partial Fisher-Yates shuffle in place on a caller-owned scratch slice,
// returning the first `size` uniquely sampled elements. Zero allocations.
@(require_results)
random_samples_inplace :: proc "contextless" (
	scratch: []$T,
	size: int,
	rng: ^Rng,
) -> (result: []T, ok: bool) {
	if size < 0 || size > len(scratch) {
		return nil, false
	}
	for i in 0 ..< size {
		j := i + int(next_f64(rng) * f64(len(scratch) - i))
		scratch[i], scratch[j] = scratch[j], scratch[i]
	}
	return scratch[:size], true
}

// Arena-friendly helper that copies `list` into `allocator` and samples `size`
// unique elements without replacement.
@(require_results)
random_samples :: proc(
	list: []$T,
	size: int,
	rng: ^Rng,
	allocator := context.allocator,
) -> (result: []T, ok: bool) {
	if size < 0 || size > len(list) {
		return nil, false
	}
	buf, alloc_err := make([]T, len(list), allocator)
	if alloc_err != nil {
		return nil, false
	}
	copy(buf, list)
	return random_samples_inplace(buf, size, rng)
}
