package keybr_keyboard

// Keyboard layouts (all 100 upstream layouts), geometries, finger/hand/row
// zones, key modifiers, dead-key combo resolution, and unigram/bigram tables.
// Ported from packages/keybr-keyboard in idiomatic Odin.

import "core:slice"
import lang "keybr:language"
import uni "keybr:unicode"

Zone_Id :: enum u8 {
	Pinky,
	Ring,
	Middle,
	Left_Index,
	Right_Index,
	Thumb,
	Left,
	Right,
	Digit,
	Top,
	Home,
	Bottom,
}

Zone_Set :: bit_set[Zone_Id; u16]

Modifier_Flag :: enum u8 {
	Shift,
	Alt,
}

Key_Modifier :: bit_set[Modifier_Flag; u8]

MOD_NONE      :: Key_Modifier{}
MOD_SHIFT     :: Key_Modifier{.Shift}
MOD_ALT       :: Key_Modifier{.Alt}
MOD_SHIFT_ALT :: Key_Modifier{.Shift, .Alt}

@(require_results)
modifier_complexity :: proc "contextless" (m: Key_Modifier) -> int {
	return card(m)
}

Geometry_Id :: enum u8 {
	ANSI_101,
	ANSI_101_FULL,
	ISO_102,
	ISO_102_FULL,
	KOREAN_103,
	KOREAN_103_FULL,
	BRAZILIAN_104,
	BRAZILIAN_104_FULL,
	JAPANESE_106,
	JAPANESE_106_FULL,
	MATRIX,
}

Char_Kind :: enum u8 {
	None,
	Code_Point,
	Dead,
	Special,
}

Char_Slot :: struct {
	kind:       Char_Kind,
	code_point: rune,
}

// Physical key's 4 modifier slots: [0]=None, [1]=Shift, [2]=Alt, [3]=Shift+Alt.
Key_Binding :: struct {
	key:   Key_Id,
	slots: [4]Char_Slot,
}

Layout_Info :: struct {
	id:       string,
	xid:      u8,
	family:   string,
	language: lang.Language_Id,
	emulate:  bool,
}

@(require_results)
layout_info :: proc "contextless" (id: Layout_Id) -> Layout_Info {
	return LAYOUTS[id]
}

@(require_results)
layout_from_id :: proc "contextless" (id: string) -> (layout: Layout_Id, ok: bool) {
	for l in Layout_Id {
		if LAYOUTS[l].id == id {
			return l, true
		}
	}
	return .EN_US, false
}

@(require_results)
layout_from_xid :: proc "contextless" (xid: u8) -> (layout: Layout_Id, ok: bool) {
	for l in Layout_Id {
		if LAYOUTS[l].xid == xid {
			return l, true
		}
	}
	return .EN_US, false
}

@(require_results)
key_id_from_name :: proc "contextless" (name: string) -> (id: Key_Id, ok: bool) {
	for k in Key_Id {
		if k != .None && KEY_ID_NAMES[k] == name {
			return k, true
		}
	}
	return .None, false
}

// Key stroke combination required to type a code point (with optional dead-key prefix).
Key_Combo :: struct {
	code_point:     rune,
	key:            Key_Id,
	modifier:       Key_Modifier,
	has_prefix:     bool,
	prefix_cp:      rune,
	prefix_key:     Key_Id,
	prefix_mod:     Key_Modifier,
	complexity:     u8,
	shift:          bool,
	alt:            bool,
}

@(private)
combo_make :: proc "contextless" (
	cp: rune,
	key: Key_Id,
	mod: Key_Modifier,
) -> Key_Combo {
	return Key_Combo{
		code_point = cp,
		key        = key,
		modifier   = mod,
		complexity = u8(1 + card(mod)),
		shift      = .Shift in mod,
		alt        = .Alt in mod,
	}
}

@(private)
combo_make_dead :: proc "contextless" (
	cp: rune,
	key: Key_Id,
	mod: Key_Modifier,
	prefix: Key_Combo,
) -> Key_Combo {
	return Key_Combo{
		code_point = cp,
		key        = key,
		modifier   = mod,
		has_prefix = true,
		prefix_cp  = prefix.code_point,
		prefix_key = prefix.key,
		prefix_mod = prefix.modifier,
		complexity = u8(1 + card(mod)) + prefix.complexity,
		shift      = (.Shift in mod) || prefix.shift,
		alt        = (.Alt in mod) || prefix.alt,
	}
}

// Resolved keyboard combining a Layout and Geometry.
Keyboard :: struct {
	layout:   Layout_Id,
	geometry: Geometry_Id,
	combos:   map[rune]Key_Combo,
	zones:    [Key_Id]Zone_Set,
}

@(private)
set_combo :: proc(combos: ^map[rune]Key_Combo, combo: Key_Combo) {
	if old, exists := combos[combo.code_point]; !exists || old.complexity > combo.complexity {
		combos[combo.code_point] = combo
	}
}

// Builds a Keyboard's combo table (direct + dead-key combinations) in `allocator`.
@(require_results)
keyboard_make :: proc(
	layout: Layout_Id,
	geometry: Geometry_Id = .ANSI_101,
	allocator := context.allocator,
) -> Keyboard {
	bindings := layout_bindings(layout)
	combos := make(map[rune]Key_Combo, 128, allocator)
	slot_mods := [4]Key_Modifier{MOD_NONE, MOD_SHIFT, MOD_ALT, MOD_SHIFT_ALT}

	// Pass 1: direct code point bindings.
	for b in bindings {
		for slot, s_idx in b.slots {
			if slot.kind == .Code_Point {
				set_combo(&combos, combo_make(slot.code_point, b.key, slot_mods[s_idx]))
			}
		}
	}

	// Pass 2: dead-key combinations (snapshot base combos first).
	base_combos := make([]Key_Combo, len(combos), allocator)
	bi := 0
	for _, c in combos {
		base_combos[bi] = c
		bi += 1
	}

	for b in bindings {
		for slot, s_idx in b.slots {
			if slot.kind == .Dead && uni.is_diacritic(slot.code_point) {
				prefix := combo_make(slot.code_point, b.key, slot_mods[s_idx])
				for base in base_combos {
					combined := uni.combine_diacritic(base.code_point, slot.code_point)
					if combined != base.code_point {
						set_combo(&combos, combo_make_dead(combined, base.key, base.modifier, prefix))
					}
				}
			}
		}
	}

	zones: [Key_Id]Zone_Set
	switch geometry {
	case .ISO_102, .ISO_102_FULL:
		zones = ISO_102_ZONES
	case .ANSI_101, .ANSI_101_FULL, .KOREAN_103, .KOREAN_103_FULL,
	     .BRAZILIAN_104, .BRAZILIAN_104_FULL, .JAPANESE_106, .JAPANESE_106_FULL, .MATRIX:
		zones = ANSI_101_ZONES
	}

	return Keyboard{
		layout   = layout,
		geometry = geometry,
		combos   = combos,
		zones    = zones,
	}
}

@(require_results)
keyboard_get_combo :: proc(kb: ^Keyboard, cp: rune) -> (combo: Key_Combo, ok: bool) {
	return kb.combos[cp]
}

Zone_Filter :: struct {
	zones:        Zone_Set, // empty set means all zones
	include_dead: bool,
	include_shift: bool,
	include_alt:  bool,
}

ZONE_FILTER_ALL :: Zone_Filter{
	zones         = {},
	include_dead  = true,
	include_shift = true,
	include_alt   = true,
}

// Returns sorted code points reachable on `kb` matching `filter`.
@(require_results)
keyboard_code_points :: proc(
	kb: ^Keyboard,
	filter: Zone_Filter = ZONE_FILTER_ALL,
	allocator := context.allocator,
) -> []rune {
	out := make([dynamic]rune, 0, len(kb.combos), allocator)
	for cp, combo in kb.combos {
		if combo.has_prefix && !filter.include_dead {
			continue
		}
		if combo.shift && !filter.include_shift {
			continue
		}
		if combo.alt && !filter.include_alt {
			continue
		}
		if filter.zones != {} && (kb.zones[combo.key] & filter.zones) == {} {
			continue
		}
		append(&out, cp)
	}
	slice.sort(out[:])
	return out[:]
}

// Returns key row weight matching upstream Keyboard.getCodePoints:
// home row = 1, top row = 2, everything else = 1000.
@(require_results)
keyboard_code_point_weight :: proc(kb: ^Keyboard, cp: rune) -> int {
	combo, ok := kb.combos[cp]
	if !ok {
		return 1000
	}
	z := kb.zones[combo.key]
	if .Home in z {
		return 1
	}
	if .Top in z {
		return 2
	}
	return 1000
}

// Unigram frequency table over an alphabet (arena-backed).
Ngram1 :: struct {
	alphabet: []rune,
	data:     []f64,
}

@(require_results)
ngram1_make :: proc(alphabet: []rune, allocator := context.allocator) -> Ngram1 {
	return Ngram1{
		alphabet = alphabet,
		data     = make([]f64, len(alphabet), allocator),
	}
}

@(private)
rune_index :: proc "contextless" (alphabet: []rune, cp: rune) -> int {
	for r, i in alphabet {
		if r == cp {
			return i
		}
	}
	return -1
}

ngram1_add :: proc "contextless" (ng: ^Ngram1, cp: rune, f: f64) -> bool {
	i := rune_index(ng.alphabet, cp)
	if i < 0 {
		return false
	}
	ng.data[i] += f
	return true
}

@(require_results)
ngram1_get :: proc "contextless" (ng: Ngram1, cp: rune) -> (f: f64, ok: bool) {
	i := rune_index(ng.alphabet, cp)
	if i < 0 {
		return 0, false
	}
	return ng.data[i], true
}

ngram1_normalize :: proc "contextless" (ng: ^Ngram1) {
	sum: f64 = 0
	for v in ng.data {
		sum += v
	}
	if sum > 0 {
		for &v in ng.data {
			v /= sum
		}
	}
}

// Bigram frequency table over an alphabet (arena-backed).
Ngram2 :: struct {
	alphabet: []rune,
	data:     []f64,
}

@(require_results)
ngram2_make :: proc(alphabet: []rune, allocator := context.allocator) -> Ngram2 {
	n := len(alphabet)
	return Ngram2{
		alphabet = alphabet,
		data     = make([]f64, n * n, allocator),
	}
}

ngram2_add :: proc "contextless" (ng: ^Ngram2, a, b: rune, f: f64) -> bool {
	i := rune_index(ng.alphabet, a)
	j := rune_index(ng.alphabet, b)
	if i < 0 || j < 0 {
		return false
	}
	ng.data[i * len(ng.alphabet) + j] += f
	return true
}

ngram2_normalize :: proc "contextless" (ng: ^Ngram2) {
	sum: f64 = 0
	for v in ng.data {
		sum += v
	}
	if sum > 0 {
		for &v in ng.data {
			v /= sum
		}
	}
}
