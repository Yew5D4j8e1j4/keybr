# Post-Port Inspection Notes

Items found during the TypeScript → Odin port to review once the full port is complete:
- **Kept for compatibility:** upstream JS quirks preserved so tests/seeds stay 1:1, which we may want to clean up after parity is verified.
- **Fixed during port:** upstream bugs or JS-isms already replaced with idiomatic Odin.

---

## Tier 0

### 1. `rand` — `Lcg` float-precision truncation (`src/rand/rand.odin`)
- **Status:** Fixed! Switched to exact `u64` integer arithmetic `(u64(LCG_A) * u64(r.x) + u64(LCG_C)) & (LCG_M - 1)` (true glibc LCG, zero JS `f64` precision loss). Updated hardcoded vectors in `rand_test.odin` against exact arbitrary-precision values; all 17 other packages passed untouched.

### 2. `unicode` — `expandMap` maps ASCII `'C'` (`0x0043`) to `['C']` (`src/unicode/tables.odin`)
- **Status:** Fixed! Removed the erroneous `0x0043 -> ['C']` entry from `EXPAND_TABLE` (`848 -> 847` entries) and added a test asserting `expand('C')` returns `ok == false`.

### 3. `codec` — Upstream `Writer.#ensureSize` quadratic squaring bug (`src/codec/codec.odin`)
- **Status:** Fixed during port.
- **What upstream did:** `keybr-binary/lib/io.ts` ran `totalSize *= totalSize` instead of `totalSize *= 2` (`64 B → 4 KB → 16 MB → 281 TB`).
- **Odin fix:** `Writer` writes into a caller-owned `[]byte` slice and returns `.Buffer_Full`—zero allocations and no blowup.

### 4. `color` — Upstream module-level mutable scratch globals (`src/color/color.odin`)
- **Status:** Fixed during port.
- **What upstream did:** `keybr-color/lib/convert-xyz.ts` and `mix.ts` reused global mutable `tmpRgb`/`tmpXyz`/`tmpOklab`/`u`/`v` objects to avoid GC churn, making color conversions non-reentrant and not thread-safe.
- **Odin fix:** Plain `[4]f64` value types with built-in `.r/.g/.b/.a` swizzling, `matrix[3, 3]f64`, and array math—zero globals, thread-safe, `contextless`.

---

## Tier 1

### 5. `phonetic` — Upstream `PrefixList` indexing bug (`src/phonetic/phonetic.odin`)
- **Status:** Fixed during port.
- **What upstream did:** In `packages/keybr-phonetic-model/lib/phoneticmodel.ts` lines 201–203:
  ```ts
  for (const index of new Set(word)) {
    this.map.get(codePoint)!.push(prefix);
  }
  ```
  It iterated every unique code point `index` in `word`, then ignored `index` and pushed `prefix` into `this.map.get(codePoint)` (the *last* letter of `word`) `Set(word).size` times! That left duplicate prefixes under the last letter and omitted prefixes from earlier letters in `word`.
- **Odin fix:** `walk_prefixes` indexes each prefix once under every distinct code point `cp` in `word`, matching the author's clear intent and eliminating duplicate prefix entries.
- **Post-port note:** Because prefix candidates for a focused letter are now cleaner and deduplicated, generated pseudo-words with a focused letter may differ from upstream's exact seeded draw sequence while still obeying all Markov transition probabilities and filter rules.

### 6. `keyboard` — 100/100 layouts populated (`src/keyboard/layouts_data.odin`)
- **Status:** Fixed! `EN_HANDS_DOWN_PROMETHIUM_INVERTED` was wrapped onto two lines in `load.ts` and is now extracted alongside the other 99 layouts.
