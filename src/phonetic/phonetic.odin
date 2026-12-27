package keybr_phonetic

// Markov-chain phonetic word generator, transition table binary reader,
// letter frequency tables, and prefix filtering.
// Ported from packages/keybr-phonetic-model in idiomatic Odin.

import sa "core:container/small_array"
import "core:math"
import "core:slice"
import "core:unicode/utf8"
import codec "keybr:codec"
import kb "keybr:keyboard"
import lang "keybr:language"
import krand "keybr:rand"

WORD_MIN_LEN :: 3
WORD_MAX_LEN :: 10
MAX_ALPHABET :: 128
MAX_ORDER    :: 8

@(rodata, private)
MODEL_SIGNATURE := [9]byte{'k', 'e', 'y', 'b', 'r', '.', 'c', 'o', 'm'}

Model_Error :: enum {
	None,
	Invalid_Signature,
	Invalid_Data,
	Trailing_Data,
	Order_Too_Large,
	Alphabet_Too_Large,
}

Letter :: struct {
	code_point: rune,
	f:          f64,
}

// Standard non-letter character sets matching upstream Letter.digits / punctuators / specials / programming.
@(rodata)
DIGIT_LETTERS := [10]Letter{
	{'0', 0.0},
	{'1', 0.301},
	{'2', 0.176},
	{'3', 0.125},
	{'4', 0.097},
	{'5', 0.079},
	{'6', 0.067},
	{'7', 0.058},
	{'8', 0.051},
	{'9', 0.046},
}

@(rodata)
PUNCTUATOR_LETTERS := [9]Letter{
	{',', 9.0},
	{'.', 8.0},
	{'!', 2.0},
	{'?', 2.0},
	{';', 1.0},
	{':', 1.0},
	{'\'', 1.0},
	{'"', 1.0},
	{'-', 1.0},
}

// Sorts letters by descending frequency (matching upstream Letter.frequencyOrder).
letters_sort_by_frequency :: proc(letters: []Letter) {
	slice.sort_by(letters, proc(a, b: Letter) -> bool {
		if a.f != b.f {
			return a.f > b.f
		}
		return a.code_point < b.code_point
	})
}

// Sorts letters by ascending code point.
letters_sort_by_code_point :: proc(letters: []Letter) {
	slice.sort_by(letters, proc(a, b: Letter) -> bool {
		return a.code_point < b.code_point
	})
}

// Normalizes letter frequencies so they sum to 1.0.
letters_normalize :: proc "contextless" (letters: []Letter) {
	sum: f64 = 0
	for l in letters {
		sum += l.f
	}
	if sum > 0 {
		for &l in letters {
			l.f /= sum
		}
	}
}

// Filter controlling which code points are allowed and which letter must appear.
Filter :: struct {
	allowed:         []rune, // nil means all letters allowed
	focused:         rune,   // 0 means no focused letter
}

@(require_results)
filter_includes :: proc "contextless" (f: Filter, cp: rune) -> bool {
	if len(f.allowed) == 0 {
		return true
	}
	for r in f.allowed {
		if r == cp {
			return true
		}
	}
	return false
}

// Zero-copy view over a raw .data phonetic model file.
// Only `segment_offsets` (u32 per segment) and `letters` are stored in the arena.
Transition_Table :: struct {
	raw:             []byte,
	order:           int,
	alphabet:        sa.Small_Array(MAX_ALPHABET, rune),
	offsets:         [MAX_ORDER]int,
	segment_offsets: []u32, // byte offset of each segment's length byte inside `raw`
}

@(private)
ipow :: proc "contextless" (base, exp: int) -> int {
	res := 1
	for _ in 0 ..< exp {
		res *= base
	}
	return res
}

@(require_results)
table_load :: proc(raw: []byte, allocator := context.allocator) -> (tbl: Transition_Table, err: Model_Error) {
	r := codec.reader_make(raw)
	sig, e_sig := codec.read_bytes(&r, len(MODEL_SIGNATURE))
	if e_sig != .None || !slice.equal(sig, MODEL_SIGNATURE[:]) {
		return {}, .Invalid_Signature
	}

	order_u8, e_ord := codec.read_u8(&r)
	if e_ord != .None {
		return {}, .Invalid_Data
	}
	size_u8, e_sz := codec.read_u8(&r)
	if e_sz != .None {
		return {}, .Invalid_Data
	}
	order := int(order_u8)
	size := int(size_u8)
	if order < 1 || order > MAX_ORDER {
		return {}, .Order_Too_Large
	}
	if size < 1 || size > MAX_ALPHABET {
		return {}, .Alphabet_Too_Large
	}

	tbl.raw = raw
	tbl.order = order
	for _ in 0 ..< size {
		cp, e_cp := codec.read_u16(&r)
		if e_cp != .None {
			return {}, .Invalid_Data
		}
		sa.push_back(&tbl.alphabet, rune(cp))
	}

	for i in 0 ..< order {
		tbl.offsets[i] = ipow(size, order - i - 1)
	}

	num_segments := ipow(size, order - 1)
	tbl.segment_offsets = make([]u32, num_segments, allocator)

	for s in 0 ..< num_segments {
		tbl.segment_offsets[s] = u32(codec.reader_position(r))
		seg_len_u8, e_len := codec.read_u8(&r)
		if e_len != .None || int(seg_len_u8) > size {
			return {}, .Invalid_Data
		}
		seg_len := int(seg_len_u8)
		for _ in 0 ..< seg_len {
			idx_u8, e1 := codec.read_u8(&r)
			freq_u8, e2 := codec.read_u8(&r)
			if e1 != .None || e2 != .None || int(idx_u8) >= size || freq_u8 == 0 {
				return {}, .Invalid_Data
			}
		}
	}

	if codec.reader_remaining(r) > 0 {
		return {}, .Trailing_Data
	}
	return tbl, .None
}

@(require_results)
table_alpha_index :: proc "contextless" (tbl: ^Transition_Table, cp: rune) -> int {
	n := sa.len(tbl.alphabet)
	for i in 0 ..< n {
		if tbl.alphabet.data[i] == cp {
			return i
		}
	}
	return -1
}

@(require_results)
table_segment_index :: proc "contextless" (tbl: ^Transition_Table, chain: []rune) -> int {
	order := tbl.order
	n := len(chain)
	idx := 0
	for i in 0 ..< order - 1 {
		pos := n - order + i + 1
		cp: rune = 0x0020
		if pos >= 0 && pos < n {
			cp = chain[pos]
		}
		ai := table_alpha_index(tbl, cp)
		if ai < 0 {
			ai = 0
		}
		idx += ai * tbl.offsets[i + 1]
	}
	return idx
}

Segment_Entry :: struct {
	code_point: rune,
	frequency:  u8,
}

// Reads a segment's entries directly from the raw ROM bytes into a stack buffer.
@(require_results)
table_segment_entries :: proc "contextless" (
	tbl: ^Transition_Table,
	chain: []rune,
	buf: ^[MAX_ALPHABET]Segment_Entry,
) -> []Segment_Entry {
	seg_idx := table_segment_index(tbl, chain)
	off := int(tbl.segment_offsets[seg_idx])
	count := int(tbl.raw[off])
	pos := off + 1
	for i in 0 ..< count {
		alpha_idx := int(tbl.raw[pos])
		freq := tbl.raw[pos + 1]
		pos += 2
		buf[i] = Segment_Entry{
			code_point = tbl.alphabet.data[alpha_idx],
			frequency  = freq,
		}
	}
	return buf[:count]
}

Prefix :: struct {
	runes: [WORD_MIN_LEN]rune,
	len:   u8,
}

@(private)
prefix_matches :: proc "contextless" (p: Prefix, f: Filter) -> bool {
	for i in 0 ..< int(p.len) {
		if !filter_includes(f, p.runes[i]) {
			return false
		}
	}
	return true
}

// Phonetic word generator backed by a Transition_Table and precomputed prefixes.
Phonetic_Model :: struct {
	language: lang.Language_Id,
	table:    Transition_Table,
	letters:  sa.Small_Array(MAX_ALPHABET, Letter),
	prefixes: [MAX_ALPHABET][dynamic]Prefix,
}

@(private)
walk_prefixes :: proc(
	m: ^Phonetic_Model,
	word: ^sa.Small_Array(WORD_MIN_LEN, rune),
) {
	entries_buf: [MAX_ALPHABET]Segment_Entry
	entries := table_segment_entries(&m.table, sa.slice(word), &entries_buf)
	for entry in entries {
		if entry.code_point == 0x0020 {
			continue
		}
		sa.push_back(word, entry.code_point)

		p: Prefix
		p.len = u8(sa.len(word^))
		for i in 0 ..< int(p.len) {
			p.runes[i] = word.data[i]
		}

		// Fix upstream bug: index prefix under every distinct letter in `word`
		// (upstream iterated `for (const index of new Set(word))` but pushed to `codePoint`).
		for i in 0 ..< int(p.len) {
			cp := p.runes[i]
			seen := false
			for j in 0 ..< i {
				if p.runes[j] == cp {
					seen = true
					break
				}
			}
			if !seen {
				ai := table_alpha_index(&m.table, cp)
				if ai >= 0 {
					append(&m.prefixes[ai], p)
				}
			}
		}

		if sa.len(word^) < WORD_MIN_LEN {
			walk_prefixes(m, word)
		}
		sa.pop_back(word)
	}
}

@(require_results)
model_load :: proc(
	language: lang.Language_Id,
	raw: []byte,
	allocator := context.allocator,
) -> (model: Phonetic_Model, err: Model_Error) {
	tbl := table_load(raw, allocator) or_return
	model.language = language
	model.table = tbl

	// Sum frequencies per alphabet code point across all segments.
	freq_sums: [MAX_ALPHABET]f64
	for off in tbl.segment_offsets {
		pos := int(off)
		count := int(tbl.raw[pos])
		pos += 1
		for _ in 0 ..< count {
			ai := int(tbl.raw[pos])
			freq := tbl.raw[pos + 1]
			pos += 2
			freq_sums[ai] += f64(freq)
		}
	}

	alpha_len := sa.len(tbl.alphabet)
	for i in 0 ..< alpha_len {
		cp := tbl.alphabet.data[i]
		if cp != 0x0020 {
			sa.push_back(&model.letters, Letter{code_point = cp, f = freq_sums[i]})
		}
		model.prefixes[i] = make([dynamic]Prefix, 0, 16, allocator)
	}
	letters_normalize(sa.slice(&model.letters))

	word: sa.Small_Array(WORD_MIN_LEN, rune)
	walk_prefixes(&model, &word)

	return model, .None
}

@(require_results)
model_load_embedded :: proc(
	language: lang.Language_Id,
	allocator := context.allocator,
) -> (model: Phonetic_Model, err: Model_Error) {
	return model_load(language, RAW_MODELS[language], allocator)
}

// Generates one pseudo-word into a caller-provided UTF-8 byte buffer.
// Zero allocations for the word itself (uses `temp_allocator` only if prefix list is huge,
// or fixed stack slice for matching prefixes).
@(require_results)
model_next_word_buf :: proc(
	m: ^Phonetic_Model,
	filter: Filter,
	rng: ^krand.Rng,
	out_buf: []byte,
) -> string {
	// Gather matching prefixes if a focused letter is specified.
	matching_prefixes: [dynamic]Prefix
	matching_prefixes.allocator = context.temp_allocator
	if filter.focused != 0 {
		ai := table_alpha_index(&m.table, filter.focused)
		if ai >= 0 {
			for p in m.prefixes[ai] {
				if prefix_matches(p, filter) {
					append(&matching_prefixes, p)
				}
			}
		}
		if len(matching_prefixes) == 0 {
			p: Prefix
			p.runes[0] = filter.focused
			p.len = 1
			append(&matching_prefixes, p)
		}
	}

	word: sa.Small_Array(WORD_MAX_LEN + 2, rune)
	attempt := 0

	retry := proc(
		attempt: ^int,
		word: ^sa.Small_Array(WORD_MAX_LEN + 2, rune),
		prefixes: []Prefix,
		rng: ^krand.Rng,
	) -> bool {
		if attempt^ < 5 {
			attempt^ += 1
			sa.clear(word)
			if len(prefixes) > 0 {
				p, ok := krand.random_sample(prefixes, rng)
				if ok {
					for i in 0 ..< int(p.len) {
						sa.push_back(word, p.runes[i])
					}
				}
			}
			return true
		}
		return false
	}

	retry(&attempt, &word, matching_prefixes[:], rng)

	Weighted_Entry :: struct {
		cp: rune,
		w:  f64,
	}

	entries_buf: [MAX_ALPHABET]Segment_Entry
	cand_buf: [MAX_ALPHABET]Weighted_Entry

	for {
		raw_entries := table_segment_entries(&m.table, sa.slice(&word), &entries_buf)
		cand_count := 0
		for e in raw_entries {
			if e.code_point == 0x0020 {
				if sa.len(word) < WORD_MIN_LEN {
					continue
				}
				w := f64(e.frequency) * math.pow(1.3, f64(sa.len(word)))
				cand_buf[cand_count] = Weighted_Entry{cp = 0x0020, w = w}
				cand_count += 1
			} else {
				if !filter_includes(filter, e.code_point) {
					continue
				}
				cand_buf[cand_count] = Weighted_Entry{cp = e.code_point, w = f64(e.frequency)}
				cand_count += 1
			}
		}

		if cand_count == 0 {
			if retry(&attempt, &word, matching_prefixes[:], rng) {
				continue
			}
			break
		}

		picked, ok := krand.weighted_random_sample(
			cand_buf[:cand_count],
			proc(e: Weighted_Entry) -> f64 { return e.w },
			rng,
		)
		if !ok || picked.cp == 0x0020 {
			break
		}

		if sa.len(word) > WORD_MAX_LEN {
			if retry(&attempt, &word, matching_prefixes[:], rng) {
				continue
			}
			break
		}

		sa.push_back(&word, picked.cp)
	}

	// Encode runes to UTF-8 into out_buf.
	pos := 0
	for i in 0 ..< sa.len(word) {
		bytes, n := utf8.encode_rune(word.data[i])
		if pos + n > len(out_buf) {
			break
		}
		copy(out_buf[pos:], bytes[:n])
		pos += n
	}
	return string(out_buf[:pos])
}

// Extracts unigram frequencies from the model's transition table.
@(require_results)
model_to_ngram1 :: proc(m: ^Phonetic_Model, allocator := context.allocator) -> kb.Ngram1 {
	alpha := sa.slice(&m.table.alphabet)
	ng := kb.ngram1_make(alpha, allocator)
	for off in m.table.segment_offsets {
		pos := int(off)
		count := int(m.table.raw[pos])
		pos += 1
		for _ in 0 ..< count {
			ai := int(m.table.raw[pos])
			freq := m.table.raw[pos + 1]
			pos += 2
			kb.ngram1_add(&ng, alpha[ai], f64(freq))
		}
	}
	return ng
}
