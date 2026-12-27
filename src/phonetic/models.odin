package keybr_phonetic

// Raw embedded phonetic model files (all 34 languages) loaded via #load.
// OS pages in only the active language's model on demand.

import lang "keybr:language"

@(rodata)
RAW_MODELS := [lang.Language_Id][]byte{
	.AR    = #load("../../assets/models/model-ar.data"),
	.BE    = #load("../../assets/models/model-be.data"),
	.BR    = #load("../../assets/models/model-br.data"),
	.CS    = #load("../../assets/models/model-cs.data"),
	.DA    = #load("../../assets/models/model-da.data"),
	.DE    = #load("../../assets/models/model-de.data"),
	.EL    = #load("../../assets/models/model-el.data"),
	.EN    = #load("../../assets/models/model-en.data"),
	.EN_GB = #load("../../assets/models/model-en-GB.data"),
	.ES    = #load("../../assets/models/model-es.data"),
	.ET    = #load("../../assets/models/model-et.data"),
	.FA    = #load("../../assets/models/model-fa.data"),
	.FI    = #load("../../assets/models/model-fi.data"),
	.FR    = #load("../../assets/models/model-fr.data"),
	.HE    = #load("../../assets/models/model-he.data"),
	.HR    = #load("../../assets/models/model-hr.data"),
	.HU    = #load("../../assets/models/model-hu.data"),
	.HY    = #load("../../assets/models/model-hy.data"),
	.IT    = #load("../../assets/models/model-it.data"),
	.JA    = #load("../../assets/models/model-ja.data"),
	.LT    = #load("../../assets/models/model-lt.data"),
	.LV    = #load("../../assets/models/model-lv.data"),
	.NB    = #load("../../assets/models/model-nb.data"),
	.NL    = #load("../../assets/models/model-nl.data"),
	.PL    = #load("../../assets/models/model-pl.data"),
	.PT    = #load("../../assets/models/model-pt.data"),
	.RO    = #load("../../assets/models/model-ro.data"),
	.RU    = #load("../../assets/models/model-ru.data"),
	.SL    = #load("../../assets/models/model-sl.data"),
	.SV    = #load("../../assets/models/model-sv.data"),
	.TH    = #load("../../assets/models/model-th.data"),
	.TR    = #load("../../assets/models/model-tr.data"),
	.UK    = #load("../../assets/models/model-uk.data"),
	.VI    = #load("../../assets/models/model-vi.data"),
}
