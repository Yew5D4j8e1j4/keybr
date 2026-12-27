package keybr_language

// Embedded raw word lists (all 34 languages) loaded via #load and parsed
// zero-copy directly into string slices pointing into the embedded ROM bytes.

WORD_LIST_MAX :: 10_000

@(rodata)
RAW_WORD_LISTS := [Language_Id][]byte{
	.AR    = #load("../../assets/words/words-ar.json"),
	.BE    = #load("../../assets/words/words-be.json"),
	.BR    = #load("../../assets/words/words-br.json"),
	.CS    = #load("../../assets/words/words-cs.json"),
	.DA    = #load("../../assets/words/words-da.json"),
	.DE    = #load("../../assets/words/words-de.json"),
	.EL    = #load("../../assets/words/words-el.json"),
	.EN    = #load("../../assets/words/words-en.json"),
	.EN_GB = #load("../../assets/words/words-en-GB.json"),
	.ES    = #load("../../assets/words/words-es.json"),
	.ET    = #load("../../assets/words/words-et.json"),
	.FA    = #load("../../assets/words/words-fa.json"),
	.FI    = #load("../../assets/words/words-fi.json"),
	.FR    = #load("../../assets/words/words-fr.json"),
	.HE    = #load("../../assets/words/words-he.json"),
	.HR    = #load("../../assets/words/words-hr.json"),
	.HU    = #load("../../assets/words/words-hu.json"),
	.HY    = #load("../../assets/words/words-hy.json"),
	.IT    = #load("../../assets/words/words-it.json"),
	.JA    = #load("../../assets/words/words-ja.json"),
	.LT    = #load("../../assets/words/words-lt.json"),
	.LV    = #load("../../assets/words/words-lv.json"),
	.NB    = #load("../../assets/words/words-nb.json"),
	.NL    = #load("../../assets/words/words-nl.json"),
	.PL    = #load("../../assets/words/words-pl.json"),
	.PT    = #load("../../assets/words/words-pt.json"),
	.RO    = #load("../../assets/words/words-ro.json"),
	.RU    = #load("../../assets/words/words-ru.json"),
	.SL    = #load("../../assets/words/words-sl.json"),
	.SV    = #load("../../assets/words/words-sv.json"),
	.TH    = #load("../../assets/words/words-th.json"),
	.TR    = #load("../../assets/words/words-tr.json"),
	.UK    = #load("../../assets/words/words-uk.json"),
	.VI    = #load("../../assets/words/words-vi.json"),
}

// Parses a language's embedded JSON word list into a caller-provided slice of
// strings. Each string points directly into the embedded ROM bytes (zero copy,
// zero allocations, contextless).
@(require_results)
load_words_into :: proc "contextless" (lang: Language_Id, dst: []string) -> (words: []string, ok: bool) {
	raw := RAW_WORD_LISTS[lang]
	count := 0
	i := 0
	n := len(raw)

	for i < n {
		// Find opening quote of next string.
		for i < n && raw[i] != '"' {
			i += 1
		}
		if i >= n {
			break
		}
		i += 1 // skip '"'
		start := i
		for i < n && raw[i] != '"' {
			if raw[i] == '\\' {
				return nil, false
			}
			i += 1
		}
		if i >= n {
			return nil, false
		}
		if count >= len(dst) {
			return dst[:count], true
		}
		dst[count] = string(raw[start:i])
		count += 1
		i += 1 // skip closing '"'
	}
	return dst[:count], true
}
