# TypeScript → Odin Translation Guide (Pure Idiomatic Odin)

Companion to `SYSTEMS-MAP.md`. Pinned upstream: `/home/mom/Projects/lib/keybr.com` at `05a37bc5`. Toolchain: `/home/mom/Projects/lib/Odin/odin` (`dev-2026-12:709b1cf51`).

## 1. Locked-in Design Decisions

1. **Pure Idiomatic Odin (no TigerStyle rules):**
   - Naming: `Ada_Case` for types, `snake_case` for procedures/variables/files, `UPPER_SNAKE_CASE` for constants.
   - Style & compiler checks: tabs, no `do`, strict checks (`-vet -strict-style -vet-tabs -disallow-do -warnings-as-errors`).
   - Idioms: Zero-Is-Initialized (ZII) structs where natural, `bit_set[Enum]`, enumerated arrays `[Enum]T`, `#soa` where helpful, `distinct` types, `Maybe(T)`, multiple return values `(val, ok)` / `(val, err)` with `@(require_results)` and `or_return` / `or_else`.
   - `int` for indices and slice lengths; explicit fixed-width types (`u8`..`u64`, `i32`, `f64`) in wire/file formats and persisted structs.
2. **Memory strategy (minimal RAM, no scattered heap churn):**
   - Fixed arrays `[N]T`, `core:container/small_array.Small_Array`, value types, and `#load` views by default.
   - Pure/hot procedures marked `proc "contextless"` (compile-time guarantee of zero allocations).
   - Where variable-sized output is genuinely needed, accept `allocator := context.allocator` so callers can pass a fixed `mem.Arena` or a growing `virtual.Arena` (which reserves virtual address space and commits 4 KB pages lazily) and bulk-free with zero per-object `free` churn.
3. **Scope:**
   - Local-player packages (Tiers 0–4): `rand`, `math`, `unicode`, `color`, `codec`, `language`, `keyboard`, `phonetic`, `settings`, `textinput`, `input_events`, `result`, `lesson`, `typing_test`, `profile`, `history_format`, `sound`, `theme`.
   - Tier 5 I/O: `io_store` (local persistence) + `io_google` (Google OAuth sign-in + Drive save/restore so progress syncs across machines).
   - Out of scope: multiplayer (`race_proto`), leaderboards, `server_*`, ads/trackers/Paddle.
4. **Upstream JS quirks:**
   - Preserve keybr's behavior, formulas, and file formats, written the idiomatic Odin way.
   - When JS-isms or upstream bugs get in the way, fix them cleanly as we go and **report each one** (what was wrong in JS/upstream and why the Odin fix works).
5. **Verification:**
   - Translate upstream's `*.test.ts` unit tests directly into Odin `*_test.odin` suites, runnable independently per package:
     `odin test src/<pkg> -collection:keybr=src -vet -strict-style -vet-tabs -disallow-do -warnings-as-errors`
   - Zero Node dependency in code, assets, or tests.
6. **Workspace layout & assets:**
   - Packages live in `src/<pkg>/` with `-collection:keybr=src` (imports as `"keybr:rand"`, `"keybr:unicode"`, etc.).
   - Raw upstream assets (`model-*.data`, `words-*.json`, books, keyboard layouts) are copied into `assets/` and embedded via `#load` (paged in lazily by the OS—~20–280 KB RSS for one active language).
7. **History & profile memory:**
   - Append-only binary history file read in 64 KiB chunks.
   - Exact O(alphabet) running fold for practice (key stats, streaks, summary, daily goal, 30-sample learning rate window).
   - 4,096 fixed chart buckets (64 KB) with pair-merging so every result is covered with no cap.
   - Caller-owned `virtual.Arena` for per-day calendar stats (~4 KB real RAM per year of usage, no arbitrary year cap).

## 2. Tier Order

- **Tier 0 (zero internal imports):** `rand`, `math`, `unicode`, `color`, `codec`
- **Tier 1:** `language`, `keyboard`, `phonetic`, `settings`
- **Tier 2:** `textinput`, `input_events`, `result`
- **Tier 3:** `lesson`, `typing_test`, `profile`
- **Tier 4:** `history_format`, `sound`, `theme`
- **Tier 5:** `io_store`, `io_google`
