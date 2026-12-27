package main
import "core:fmt"
import "core:os"
import "core:strings"
import "core:strconv"
all: [][]byte
sets := [?][]byte{
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-ar.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-be.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-br.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-cs.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-da.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-de.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-el.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-en-GB.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-en.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-es.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-et.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-fa.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-fi.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-fr.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-he.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-hr.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-hu.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-hy.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-it.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-ja.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-lt.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-lv.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-nb.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-nl.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-pl.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-pt.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-ro.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-ru.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-sl.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-sv.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-th.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-tr.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-uk.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-words/lib/data/words-vi.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-ar.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-be.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-br.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-cs.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-da.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-de.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-el.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-en.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-en-GB.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-es.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-et.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-fa.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-fi.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-fr.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-he.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-hr.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-hu.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-hy.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-it.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-ja.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-lt.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-lv.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-nb.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-nl.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-pl.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-pt.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-ro.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-ru.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-sl.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-sv.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-th.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-tr.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-uk.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-phonetic-model/assets/model-vi.data"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-books/lib/data/de-alice-wonderland.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-books/lib/data/en-alice-wonderland.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-books/lib/data/en-call-wild.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-books/lib/data/en-jekyll-hyde.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-books/lib/data/es-marianela.json"),
	#load("/home/mom/Projects/lib/keybr.com/packages/keybr-content-books/lib/data/fr-alice-wonderland.json"),
}
rss :: proc() -> (rss_kb, vm_kb: int) {
	data, _ := os.read_entire_file("/proc/self/status", context.allocator)
	text := string(data)
	for line in strings.split_lines_iterator(&text) {
		p := strings.fields(line)
		if len(p) < 2 { continue }
		if p[0] == "VmRSS:" { rss_kb, _ = strconv.parse_int(p[1]) }
		if p[0] == "VmSize:" { vm_kb, _ = strconv.parse_int(p[1]) }
	}
	return
}
main :: proc() {
	total := 0
	for s in sets { total += len(s) }
	r0, v0 := rss()
	fmt.printf("embedded: %d files, %d KiB.  before touching: RSS=%d KiB VmSize=%d KiB\n", len(sets), total/1024, r0, v0)
	// Touch only the first file (one language's words), as the active language would.
	sum := 0
	idx := 0
	if len(os.args) > 1 { idx, _ = strconv.parse_int(os.args[1]) }
	for b in sets[idx] { sum += int(b) }
	r1, _ := rss()
	fmt.printf("after scanning one %d KiB list: RSS=%d KiB (sum=%d)\n", len(sets[idx])/1024, r1, sum)
}
