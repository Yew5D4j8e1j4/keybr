package keybr_language

// Language catalog (all 34 upstream languages), script/direction metadata,
// locale-aware casing (including Turkish dotted/dotless I), letter names,
// script membership checks, and zero-copy embedded word lists.
// Ported from packages/keybr-keyboard/lib/language.ts and keybr-content-words.

import "core:strings"
import "core:unicode"
import "core:unicode/utf8"

Language_Id :: enum u8 {
	AR,
	BE,
	BR,
	CS,
	DA,
	DE,
	EL,
	EN,
	EN_GB,
	ES,
	ET,
	FA,
	FI,
	FR,
	HE,
	HR,
	HU,
	HY,
	IT,
	JA,
	LT,
	LV,
	NB,
	NL,
	PL,
	PT,
	RO,
	RU,
	SL,
	SV,
	TH,
	TR,
	UK,
	VI,
}

Script :: enum u8 {
	Arabic,
	Armenian,
	Cyrillic,
	Greek,
	Hebrew,
	Hiragana,
	Latin,
	Thai,
}

Direction :: enum u8 {
	LTR,
	RTL,
}

Language_Info :: struct {
	id:        string,
	script:    Script,
	direction: Direction,
	alphabet:  string,
}

@(rodata)
LANGUAGES := [Language_Id]Language_Info{
	.AR    = {"ar",    .Arabic,   .RTL, "ابجدهوزحطيكلمنسعفصقرشتثخذضظغ"},
	.BE    = {"be",    .Cyrillic, .LTR, "абвгдежзійклмнопрстуўфхцчшыьэюя"},
	.BR    = {"br",    .Latin,    .LTR, "aàâbchdeêfghijklmnñoôprstuüûùvwyz’"},
	.CS    = {"cs",    .Latin,    .LTR, "aábcčdďeéěfghiíjklmnňoóprřsštťuúůvxyýzž"},
	.DA    = {"da",    .Latin,    .LTR, "abcdefghijklmnopqrstuvwxyzæøå"},
	.DE    = {"de",    .Latin,    .LTR, "aäbcdefghijklmnoöpqrstuüvwxyzß"},
	.EL    = {"el",    .Greek,    .LTR, "αάβγδεέζηήθιίκλμνξοόπρσςτυύφχψωώ"},
	.EN    = {"en",    .Latin,    .LTR, "abcdefghijklmnopqrstuvwxyz"},
	.EN_GB = {"en-GB", .Latin,    .LTR, "abcdefghijklmnopqrstuvwxyz"},
	.ES    = {"es",    .Latin,    .LTR, "aábcdeéfghiíjlmnñoópqrstuúvxyz"},
	.ET    = {"et",    .Latin,    .LTR, "abdefghijklmnoprstuvõäöüš"},
	.FA    = {"fa",    .Arabic,   .RTL, "ابپتثجچحخدذرزژسشصضطظعغفقکگلمنوهی"},
	.FI    = {"fi",    .Latin,    .LTR, "abdefghijklmnoprstuvyäö"},
	.FR    = {"fr",    .Latin,    .LTR, "abcçdeéèfghijlmnopqrstuvxyz"},
	.HE    = {"he",    .Hebrew,   .RTL, "אבגדהוזחטיכךלמםנןסעפףצץקרשת"},
	.HR    = {"hr",    .Latin,    .LTR, "abcćčdđefghijklmnoprsštuvzž"},
	.HU    = {"hu",    .Latin,    .LTR, "aábcdeéfghiíjklmnoóöőpqrstuúüűvwxyz"},
	.HY    = {"hy",    .Armenian, .LTR, "աբգդեզէըթժիլխծկհձղճմյնշոչպջռսվտրցւփքևօֆ"},
	.IT    = {"it",    .Latin,    .LTR, "abcdefghijklmnopqrstuvwxyz"},
	.JA    = {"ja",    .Hiragana, .LTR, "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをんがぎぐげござじずぜぞだぢづでどばびぶべぼぱぴぷぺぽぁぃぇぉゃゅょっー"},
	.LT    = {"lt",    .Latin,    .LTR, "aąbcčdeęėfghiįyjklmnoprsštuųūvzž"},
	.LV    = {"lv",    .Latin,    .LTR, "aābcčdeēfgģhiījkķlļmnņoprsštuūvzž"},
	.NB    = {"nb",    .Latin,    .LTR, "abcdefghijklmnoprstuvwyæøå"},
	.NL    = {"nl",    .Latin,    .LTR, "abcdefghijklmnopqrstuvwxyz"},
	.PL    = {"pl",    .Latin,    .LTR, "aąbcćdeęfghijklłmnńoóprsśtuwyzźż"},
	.PT    = {"pt",    .Latin,    .LTR, "aáâãàbcçdeéêfghiíjlmnoóôõpqrstuúvxz"},
	.RO    = {"ro",    .Latin,    .LTR, "aăâbcdefghiîjlmnoprsștțuvxz"},
	.RU    = {"ru",    .Cyrillic, .LTR, "абвгдежзийклмнопрстуфхцчшщъыьэюя"},
	.SL    = {"sl",    .Latin,    .LTR, "abcčdefghijklmnoprsštuvzž"},
	.SV    = {"sv",    .Latin,    .LTR, "abcdefghijklmnoprstuvwxyåäö"},
	.TH    = {"th",    .Thai,     .LTR, "กขคฆงจฉชซฌญฎฏฐฑฒณดตถทธนบปผฝพฟภมยรฤลวศษสหฬอฮฯะัาำิีึืุูเแโใไๅ็่้๊๋์"},
	.TR    = {"tr",    .Latin,    .LTR, "abcçdefgğhıijklmnoöprsştuüvyz"},
	.UK    = {"uk",    .Cyrillic, .LTR, "абвгґдеєжзиіїйклмнопрстуфхцчшщьюя"},
	.VI    = {"vi",    .Latin,    .LTR, "aáàảãạăắằẳẵặâấầẩẫậbcdđeéèẻẽẹêếềểễệghiíìỉĩịklmnoóòỏõọôốồổỗộơớờởỡợpqrstuúùủũụưứừửữựvxyýỳỷỹỵ"},
}

@(require_results)
info :: proc "contextless" (lang: Language_Id) -> Language_Info {
	return LANGUAGES[lang]
}

@(require_results)
from_id :: proc "contextless" (id: string) -> (lang: Language_Id, ok: bool) {
	for l in Language_Id {
		if LANGUAGES[l].id == id {
			return l, true
		}
	}
	return .EN, false
}

// Locale-aware single-rune uppercase conversion (handles Turkish i -> İ, ı -> I).
@(require_results)
to_upper_rune :: proc(lang: Language_Id, r: rune) -> rune {
	if lang == .TR {
		if r == 'i' {
			return 'İ'
		}
		if r == 'ı' {
			return 'I'
		}
	}
	return unicode.to_upper(r)
}

// Locale-aware single-rune lowercase conversion (handles Turkish I -> ı, İ -> i).
@(require_results)
to_lower_rune :: proc(lang: Language_Id, r: rune) -> rune {
	if lang == .TR {
		if r == 'I' {
			return 'ı'
		}
		if r == 'İ' {
			return 'i'
		}
	}
	return unicode.to_lower(r)
}

@(require_results)
upper_case :: proc(lang: Language_Id, s: string, allocator := context.allocator) -> string {
	b: strings.Builder
	strings.builder_init_len_cap(&b, 0, len(s), allocator)
	for r in s {
		strings.write_rune(&b, to_upper_rune(lang, r))
	}
	return strings.to_string(b)
}

@(require_results)
lower_case :: proc(lang: Language_Id, s: string, allocator := context.allocator) -> string {
	b: strings.Builder
	strings.builder_init_len_cap(&b, 0, len(s), allocator)
	for r in s {
		strings.write_rune(&b, to_lower_rune(lang, r))
	}
	return strings.to_string(b)
}

@(require_results)
capital_case :: proc(lang: Language_Id, s: string, allocator := context.allocator) -> string {
	b: strings.Builder
	strings.builder_init_len_cap(&b, 0, len(s), allocator)
	first := true
	for r in s {
		if first {
			strings.write_rune(&b, to_upper_rune(lang, r))
			first = false
		} else {
			strings.write_rune(&b, to_lower_rune(lang, r))
		}
	}
	return strings.to_string(b)
}

// Checks whether a rune is in the language's exact alphabet.
@(require_results)
alphabet_contains :: proc "contextless" (lang: Language_Id, target: rune) -> bool {
	for r in LANGUAGES[lang].alphabet {
		if r == target {
			return true
		}
	}
	return false
}

// Checks whether the given string is composed only of the language's alphabet
// letters (case-insensitive). Zero allocations.
@(require_results)
test_word :: proc(lang: Language_Id, word: string) -> bool {
	for r in word {
		if !alphabet_contains(lang, to_lower_rune(lang, r)) {
			return false
		}
	}
	return true
}

// Formats the display name of a letter into a caller-provided buffer (at least 8 bytes).
// Matches upstream Language.letterName (German ẞ, Armenian ԵՎ, Arabic ZWNJ, Thai dotted circle, Turkish İ).
@(require_results)
letter_name_buf :: proc(lang: Language_Id, r: rune, buf: []byte) -> string {
	if r == 0x00df {
		// German uppercase Eszett.
		return copy_str(buf, "ẞ")
	}
	if r == 0x0587 {
		// Armenian ligature ech-yiwn.
		return copy_str(buf, "ԵՎ")
	}
	if r >= 0x0590 && r <= 0x05ff {
		// Hebrew: no case distinction.
		bytes, n := utf8.encode_rune(r)
		copy(buf, bytes[:n])
		return string(buf[:n])
	}
	if r >= 0x0600 && r <= 0x06ff {
		// Arabic: prepend Zero Width Non-Joiner (U+200C) to isolate letter shape.
		zwnj, n1 := utf8.encode_rune(0x200c)
		ch, n2 := utf8.encode_rune(r)
		copy(buf[0:], zwnj[:n1])
		copy(buf[n1:], ch[:n2])
		return string(buf[:n1 + n2])
	}
	if r >= 0x0e00 && r <= 0x0e7f {
		// Thai combining marks: prepend dotted circle (U+25CC).
		if r == 0x0e31 || (r >= 0x0e34 && r <= 0x0e3a) || (r >= 0x0e47 && r <= 0x0e4e) {
			dc, n1 := utf8.encode_rune(0x25cc)
			ch, n2 := utf8.encode_rune(r)
			copy(buf[0:], dc[:n1])
			copy(buf[n1:], ch[:n2])
			return string(buf[:n1 + n2])
		}
	}
	upper := to_upper_rune(lang, r)
	bytes, n := utf8.encode_rune(upper)
	copy(buf, bytes[:n])
	return string(buf[:n])
}

@(private)
copy_str :: proc "contextless" (buf: []byte, s: string) -> string {
	n := min(len(buf), len(s))
	copy(buf[:n], s[:n])
	return string(buf[:n])
}

// Returns whether `r` belongs to the script Unicode block(s) of `lang`.
@(require_results)
includes_rune :: proc "contextless" (lang: Language_Id, r: rune) -> bool {
	switch LANGUAGES[lang].script {
	case .Arabic:
		return r >= 0x0600 && r <= 0x06ff
	case .Armenian:
		return r >= 0x0530 && r <= 0x058f
	case .Cyrillic:
		return r >= 0x0400 && r <= 0x04ff
	case .Greek:
		return r >= 0x0370 && r <= 0x03ff
	case .Hebrew:
		return r >= 0x0590 && r <= 0x05ff
	case .Hiragana:
		return false
	case .Latin:
		return (r >= 0x0041 && r <= 0x005a) ||
			(r >= 0x0061 && r <= 0x007a) ||
			(r >= 0x00c0 && r <= 0x00d6) ||
			(r >= 0x00d8 && r <= 0x00f6) ||
			(r >= 0x00f8 && r <= 0x00ff) ||
			(r >= 0x0100 && r <= 0x017f) ||
			(r >= 0x0180 && r <= 0x024f)
	case .Thai:
		return r >= 0x0e00 && r <= 0x0e7f
	}
	return false
}
