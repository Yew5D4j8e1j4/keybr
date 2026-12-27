# keybr.com Startup → Practice Screen Complete Line-by-Line Map

Traced directly from `/home/mom/Projects/lib/keybr.com` (commit `05a37bc5`). Zero assumptions — every behavior below is verified against the exact source lines cited.

---

## 1. Startup & Shell Call Chain

1. **`packages/keybr-pages-browser/lib/entry.ts:1-4`**
   - Imports `entry.less` and calls `main()` from `App.tsx`.
2. **`packages/keybr-pages-browser/lib/App.tsx:21-51`**
   - Provider stack (outer → inner):
     1. `PageDataContext.Provider` (`getPageData()`)
     2. `ErrorHandler`
     3. `IntlLoader`
     4. `SettingsLoader` (loads user settings; sets `settings.isNew = true` if no saved settings exist)
     5. `ThemeProvider` (color theme, font family, fullscreen state)
     6. `PageRoutes` (`BrowserRouter`, default index & `*` fallback both mount `PracticePage` inside `<Template path="/">`)
3. **`packages/keybr-pages-browser/lib/Template.tsx:9-44` & `Template.module.less:12-40`**
   - Premium / ad-free layout (`bodyAlt`): CSS Grid `grid-template-columns: 12rem 1fr auto`, `grid-template-areas: ". main nav"`, `min-block-size: 100vb`.
   - `mainAlt` renders `{children}`, `<PortalContainer />`, `<Toaster />`.
   - `navAlt` (`padding: 1rem`) renders `<NavMenu currentPath={path} />`.
4. **`packages/keybr-pages-browser/lib/NavMenu.tsx:16-111`**
   - Items in order: `AccountLink` (`Avatar` large + username or `"Sign-In"`), `ThemeSwitcher` (Color popover, Font popover, Fullscreen toggle), `Practice`, `Profile`, `Help`, `High Scores`, `Multiplayer`, `Typing Test`, `Layouts`, `SubMenu`.

---

## 2. Practice Page Mount & Data Loading

1. **`packages/page-practice/lib/PracticePage.tsx:6-22`**
   - Module load calls `setDefaultLayout(window.navigator.language)` → `Layout.findLayout(localeId)` → sets default keyboard language & layout if found.
   - Renders `<ViewSwitch views={{ practice: PracticeScreen, settings: SettingsScreen }} />`.
2. **`packages/page-practice/lib/practice/PracticeScreen.tsx:13-65`**
   - Wraps in `<KeyboardProvider>` → `<LessonLoader>` → `<ProgressUpdater lesson={lesson} />`.
   - `useProgress(lesson, results)`:
     - Creates `new Progress(settings, lesson)`.
     - Calls `progress.seedAsync(lesson.filter(results), setLoading)` in 100-result chunks, showing `<LoadingProgress total current />` until done.
   - `onResult(result)`:
     - Checks `if (result.validate())` → `progress.append(result, displayEvent)` + `appendResults([result])`.
3. **`packages/page-practice/lib/practice/state/progress.ts:19-120`**
   - Holds `MutableKeyStatsMap`, `MutableSummaryStats`, `MutableStreakList`, `MutableDailyGoal`, and 4 event sources evaluated on every `append(result, listener)`:
     1. **`LetterEvents` (`event-source-letter.ts:1-35`)**: Tracks `Set<Letter>` of all previously included keys; on append, emits `{ type: "new-letter", lessonKey }` for **every** newly included key not yet in the set.
     2. **`TopSpeedEvents` (`event-source-top-speed.ts:1-25`)**: Increments `#resultCount`; emits `{ type: "top-speed" }` ONLY when `speed > #topSpeed && #resultCount >= 3`.
     3. **`TopScoreEvents` (`event-source-top-score.ts:1-25`)**: Increments `#resultCount`; emits `{ type: "top-score" }` ONLY when `score > #topScore && #resultCount >= 3`.
     4. **`DailyGoalEvents` (`event-source-daily-goal.ts:1-25`)**: Emits `{ type: "daily-goal" }` ONLY on the crossing `#lastValue < 1 && #dailyGoal.value >= 1`.
   - **`EventAlert.tsx:7-48`**: Displays each event as `<Award>` via `toast(..., { autoClose: 3000, closeOnClick: true, pauseOnHover: true })`.

---

## 3. Controller, Input Pipeline & Lesson Lifecycle

1. **`packages/page-practice/lib/practice/Controller.tsx:22-127`**
   - Global hotkeys (`useHotkeys`):
     - `Ctrl+ArrowLeft` → `handleResetLesson`
     - `Ctrl+ArrowRight` → `handleSkipLesson`
     - `Escape` → `handleResetLesson`
   - Window/document listeners:
     - `window` `"focus"` → `handleResetLesson`
     - `window` `"blur"` → `handleResetLesson`
     - `document` `"visibilitychange"` → `handleResetLesson`
   - `useLessonState`:
     - Creates `new LessonState(progress, onComplete)`.
     - On lesson completion: increments `key` (creates fresh `LessonState`), stores `lastLessonRef.current = makeLastLesson(result, textInput.steps)`, calls `onResult(result)`.
     - Creates `playSounds = makeSoundPlayer(state.settings)` (`@keybr/textinput-sounds`: `PlaySounds` = `None | ErrorsOnly | All | KeysOnly`, `soundVolume` `0..1`, `SoundTheme` = `Default | Mechanical1 | Mechanical2 | Typewriter1 | Typewriter2`; plays `"click"` on `Succeeded`/`Recovered`, `"blip"` on `Failed`).
     - Wraps `{ onKeyDown, onKeyUp, onInput }` with **`emulateLayout(state.settings, keyboard, ...)`**!
     - On `onInput(event)`:
       1. Clears `state.lastLesson = null` (hides last-lesson keyboard overlays on first typed char).
       2. Calls `feedback = state.onInput(event)`.
       3. Updates `lines`.
       4. Calls `playSounds(feedback)`.
       5. Schedules 10-second idle reset: `timeout.schedule(handleResetLesson, 10000)`.
   - `handleResetLesson`: resets `TextInput` to the **same** fragment, clears `depressedKeys`, cancels 10s timer.
   - `handleSkipLesson`: generates a **new** fragment, clears `depressedKeys`, cancels 10s timer.

2. **`packages/keybr-textinput-events/lib/TextEvents.tsx` & `inputhandler.ts:18-193`**
   - Hidden `<textarea>` (`autoCapitalize="off" autoCorrect="off" spellCheck={false}`).
   - On mount (`#attachInput()`):
     - Calls `ModifierState.initialize()`.
     - Attaches `focus`, `blur`, `keydown`, `keyup`, `input`, `compositionstart/update/end`.
     - **Immediately calls `this.focus()`** (so the Practice screen opens focused and ready to type unless `settings.isNew` opens the tour!).
     - Keeps `input.value = "?"` so Safari fires `deleteContentBackward` / `deleteWordBackward`.
   - `handleKeyboard`:
     - **Ignores `event.repeat`** (`preventDefault(); return;`).
     - Prevents default on `Tab` when typing.
     - Feeds `TimeToType.add(mapped)` and dispatches `onKeyDown` / `onKeyUp`.
   - `handleInput`:
     - `"insertText"` → `appendChar`
     - `"insertLineBreak"` → `appendLineBreak` (Enter key!)
     - `"deleteContentBackward"` → `clearChar` (Backspace)
     - `"deleteWordBackward"` → `clearWord` (Ctrl+Backspace!)
     - `"insertFromPaste"` → ignored (clears input)
   - `handleComposition`: `"compositionend"` → `appendChar`.

---

## 4. Presenter, View Modes & Focus Lifecycle

1. **`packages/page-practice/lib/practice/Presenter.tsx:58-364` & `Presenter.module.less:1-17`**
   - Persists view mode in `Preferences` (`prefs.practice.view`, default `View.Normal`).
   - Cycles `Normal → Compact → Bare → Normal` on `handleChangeView` (persisting preference, resetting lesson, re-focusing input).
   - On `componentDidMount`: if `settings.isNew`, forces `view: View.Normal, tour: true`.
   - Layout differences:
     - **Normal**: `Indicators` + `TextArea` (`size="X0"` = `2rem`, `margin-block-start: 3rem`) inside `<Zoomer id="TextArea/Normal">` + `DeferredKeyboardPresenter` (`height="16rem"`, `margin-block-start: 3rem`) inside `<Zoomer id="Keyboard/Normal">` + `Controls` + `PracticeTour`.
     - **Compact**: `Indicators` + `TextArea` (`size="X1"` = `3rem`, `margin-inline: -4rem`, `margin-block-start: 3rem`) inside `<Zoomer id="TextArea/Compact">` + `Controls` (no keyboard).
     - **Bare**: `TextArea` (`size="X2"` = `4rem`, `margin-inline: -8rem`, `padding-block-start: 10rem`) inside `<Zoomer id="TextArea/Bare">` + `Controls` (no indicators, no keyboard).
   - `handleFocus` / `handleBlur`: updates `state.focus` AND calls `onResetLesson()`.
   - `handleKeyDown` / `handleKeyUp` / `handleInput`: gated on `if (this.state.focus)`.
   - Passes **`toggledKeys={ModifierState.modifiers}`** (CapsLock/NumLock/ScrollLock) to `KeyboardPresenter`!

---

## 5. Controls & Indicators

1. **`packages/page-practice/lib/practice/Controls.tsx:18-98`**
   - 5 controls:
     1. Help (`mdiHelpCircleOutline`): `"Show a guided tour with help slides."`
     2. Reset (`mdiUndo`): `"Reset the current lesson (Ctrl + Left Arrow)."`
     3. Skip (`mdiRedo`): `"Skip the current lesson (Ctrl + Right Arrow)."`
     4. Switch view (`mdiAspectRatio`): `"Switch the current interface layout."`
     5. Settings (`mdiCog`): `"Change lesson settings, configure language, keyboard layout, etc."` — renders as full `<Button icon={mdiCog} label="Settings" />` when `settings.isNew`, otherwise `<IconButton />`.
2. **`packages/page-practice/lib/practice/Indicators.tsx:17-92`**
   - 5 rows: `GaugeRow`, `KeySetRow`, `CurrentKeyRow`, `StreakListRow`, `DailyGoalRow` (only when `dailyGoal.goal > 0`).
   - 300 ms enter/leave hover state machine (`hidden` ↔ `visible-in` ↔ `visible` ↔ `visible-out`) anchoring `<Popup>` + `<KeyExtendedDetails>` to hovered key tile.
3. **`packages/keybr-lesson-ui/lib/gauges.tsx` & `format.ts`**
   - Speed, Accuracy, Score with signed deltas (`↑+val` / `↓val` / `val`) and hover `title` tooltips on both the gauge and the delta.
   - `formatSpeed`: `WPM` and `CPM` both use **1 decimal place** (`f1`); `WPS` and `CPS` use **2 decimal places** (`f2`).
   - `formatConfidence`: integer percentage (`formatPercents(c, 0)`, e.g. `66%`), or `"Uncertain"` when null.
   - `formatLearningRate`: `"+1.2wpm/lesson"` (signed `formatSpeed(lr) + "/lesson"`), or `"Uncertain"` when null.
4. **`packages/keybr-lesson-ui/lib/Key.tsx` & `Happiness.tsx` & `DailyGoal.tsx`**
   - `Key`: distinct CSS classes for `included`, `excluded` (diagonal cross), `uncalibrated`, `focused`, **`forced`** (`lessonKey_forced`).
   - `Happiness`: renders **1, 2, or 3** `mdiEmoticonHappy` (`>0`, `>=5`, `>=10`) or `mdiEmoticonSad` (`<0`, `<=-5`, `<=-10`) icons.
   - `DailyGoal`: when `value > 1` (exceeded 100%), `barWidth = 100%` and **`frameWidth = Math.round((1 / value) * 100)%`** (the goal marker shrinks inside the full bar).

---

## 6. TextArea, TextLines, Cursor & Zoomer

1. **`packages/keybr-textinput-ui/lib/TextArea.tsx` & `TextArea.module.less`**
   - `cursor: none` when `!moving && focus`; `window` `"mousemove"` restores `cursor: default`.
   - `useHotkeys({ Enter: () => innerRef.current?.focus() })`.
   - Unfocused `<TextLines focus={false}>` applies **`filter: blur(3px)`** (`TextLines.module.less:21-23`).
   - `.messageArea` (`"Click or press Enter to activate..."` / `"Caps Lock is on"`) is a flex container inside `.root` below `<TextLines>` (no `position: absolute` in `TextArea.module.less`).
2. **`packages/keybr-textinput-ui/lib/TextLines.tsx` & `styles.ts`**
   - Groups non-whitespace + trailing whitespace into `inline-block` `TextItem` spans (`whiteSpace: nowrap`) so words never break mid-word.
   - Supports `dir={settings.language.direction}` (`ltr` / `rtl`).
   - `Attr.Garbage` renders as **`color: var(--textinput__color)` on `backgroundColor: var(--textinput--miss__color)`** (solid red highlight block, NOT bare red text!).
   - Supports syntax highlighting classes (`keyword`, `string`, `number`, `comment`) for Source Code mode.
3. **`packages/keybr-textinput-ui/lib/Cursor.tsx`**
   - 4 shapes: `Block` (copies char text), `Box` (`w+4, h+4, left-2, top-2, 1px solid`), `Line` (`2px × h`, `left = x-2` in LTR or `x+w` in RTL), `Underline` (`w × 2px`, `top = y+h-2`).
   - `Smooth` movement animates `left`/`top` linearly over `wpmToDuration(120)` = `100 ms`; cancels/snaps if a second move occurs mid-animation.
4. **`packages/keybr-widget/lib/components/zoomer/Zoomer.tsx`**
   - Wheel zooms `±0.05`, drag pans, `Alt+Click` resets to `{0, 0, 1}`, clamps to screen via `fitToScreen`, shows `mdiCursorMove` icon on hover/drag with 1s auto-hide, persists per `id` (`TextArea/Normal`, `TextArea/Compact`, `TextArea/Bare`, `Keyboard/Normal`).

---

## 7. VirtualKeyboard & All 5 Layers

1. **`packages/keybr-keyboard-ui/lib/shapes.tsx:16-28`**
   - `getFrameSize(keyboard)` computes `cols = max(x + w)` and `rows = max(y + h)` **dynamically** from the active geometry (so `MATRIX` is 14 cols, not hardcoded 15!).
   - `margin = 15`, `keySize = 40`, `keyGap = 2`, frame corner radius `rx = 10`.
2. **`packages/page-practice/lib/practice/KeyboardPresenter.tsx:19-59`**
   - Renders layers in exact Z-order:
     1. `KeyLayer` (`depressedKeys`, `toggledKeys`, `showColors`)
     2. `PointersLayer` (when `focus && pointers`, 1000ms delay + 500ms expand `r: 0→30`, `opacity: 0→1`, `5px` main ring, `3px` dashed `3px` Shift/Alt modifier rings)
     3. `HeatmapLayer` `misses` (`"m"` bottom-right semicircle) then `hits` (`"h"` top-left semicircle) when `focus && lastLesson`
     4. `TransitionsLayer` `misses2` (`"m"`) then `hits2` (`"h"`) when `focus && lastLesson` (quadratic Bezier arc + filled `M 0 0 L 0 6 L 5 3 z` arrowhead)
     5. `ZonesLayer` (37-path `LeftHand` + 38-path `RightHand` SVGs) when `!focus`.

---

## 8. Concrete Mismatches Found Between Upstream & Our Current Odin Code

1. **Typing sounds (`@keybr/textinput-sounds`)**: Completely missing (no audio playback, no `PlaySounds` / `soundVolume` / `SoundTheme` settings).
2. **`emulateLayout` not wired into Practice input**: `main.odin` feeds raw `Text_Commit` straight to `Text_Input` instead of routing `Key_Down` / `Key_Up` / `Input` through `inp.emulate_layout` (so Forward/Reverse layout emulation in Settings has no effect on live typing yet!).
3. **Missing input actions**: `Enter` (`appendLineBreak`), `Ctrl+Backspace` (`clearWord`), and ignoring key repeats (`event.repeat`) are not wired in `main.odin`.
4. **`Attr.Garbage` styling**: Currently renders as red text instead of `textinput` foreground on solid `textinput_miss` red background block.
5. **Formatting mismatches (`format.ts`)**:
   - Confidence shows `0.66` instead of `66%` (or `"Uncertain"`).
   - Learning rate shows `"-"` instead of `"Uncertain"`, and lacks `"+X.Xwpm/lesson"` suffix.
   - `CPM` formats with 0 decimals instead of 1 decimal.
6. **`Happiness` icons**: Verify 1/2/3 icon thresholds (`>0`, `>=5`, `>=10` and `<0`, `<=-5`, `<=-10`).
7. **`DailyGoal` overflow**: When `value > 1` (>100%), frame width should shrink to `(1 / value) * 100%` instead of staying 100%.
8. **`Key` forced state**: `is_forced` keys have no distinct visual style (`lessonKey_forced`).
9. **`toggledKeys` on `VirtualKeyboard`**: CapsLock/NumLock toggled key highlight (`toggledKey`) is not wired to `KeyLayer`.
10. **`kb_frame_size()`**: Hardcoded to 15 columns instead of computing `max(x + w)` dynamically (breaks `MATRIX` 14-column frame width).
11. **`TopSpeedEvents` / `TopScoreEvents` threshold**: Fires on lesson 2 instead of requiring `resultCount >= 3`, and `LetterEvents` only checks the last letter instead of every newly unlocked letter.
12. **`settings.isNew` onboarding**: Doesn't auto-open `PracticeTour` on first run or render Settings as a full labeled `Button` when `isNew`.
13. **View mode persistence**: `Normal / Compact / Bare` resets to `Normal` on restart instead of persisting.
14. **Unfocused `TextLines` blur**: Uses `opacity = 0.45` instead of `filter: blur(3px)` (Sati has no blur filter on text subtrees yet).
15. **Exact `Controls` tooltips & `Gauge` hover tooltips**: Tooltips on gauges (`"Typing speed in the last lesson."`, `"The difference from the average value."`) are missing, and `Controls` tooltips were paraphrased instead of verbatim.
