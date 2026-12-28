package main

// 1:1 VirtualKeyboard matching keybr-keyboard-ui/lib/{VirtualKeyboard,shapes,Key,KeyLayer,HeatmapLayer,TransitionsLayer,PointersLayer}.tsx
// and ANSI-101 / ISO-102 geometries from keybr-keyboard/lib/geometry/{ansi_101,iso_102}.ts.

import sa "core:container/small_array"
import "core:fmt"
import "core:math"
import "core:unicode"
import "core:unicode/utf8"
import kb "keybr:keyboard"
import res "keybr:result"
import uni "keybr:unicode"
import sati "sati:."

KB_MARGIN     :: f32(15.0)
KB_KEY_SIZE   :: f32(40.0)
KB_KEY_GAP    :: f32(2.0)
KB_SHAPES_MAX :: 64

Key_Cap :: struct {
	id:        kb.Key_Id,
	x, y:      f32,
	w, h:      f32,
	label:     string,
	homing:    bool,
	svg_shape: string, // Optional SVG path in local (w*40-2) x (h*40-2) coordinates (e.g. ISO Enter)
}

ISO_ENTER_SVG_PATH :: "m 0 0 l 0 38 l 10 0 l 0 40 l 48 0 l 0 -78 z"

// Exact ANSI-101 keycap coordinates from packages/keybr-keyboard/lib/geometry/ansi_101.ts.
@(rodata)
ANSI_101_CAPS := [?]Key_Cap{
	// Row 0 (y=0)
	{.Backquote, 0.0, 0, 1.0, 1, "", false, ""},
	{.Digit1,    1.0, 0, 1.0, 1, "", false, ""},
	{.Digit2,    2.0, 0, 1.0, 1, "", false, ""},
	{.Digit3,    3.0, 0, 1.0, 1, "", false, ""},
	{.Digit4,    4.0, 0, 1.0, 1, "", false, ""},
	{.Digit5,    5.0, 0, 1.0, 1, "", false, ""},
	{.Digit6,    6.0, 0, 1.0, 1, "", false, ""},
	{.Digit7,    7.0, 0, 1.0, 1, "", false, ""},
	{.Digit8,    8.0, 0, 1.0, 1, "", false, ""},
	{.Digit9,    9.0, 0, 1.0, 1, "", false, ""},
	{.Digit0,   10.0, 0, 1.0, 1, "", false, ""},
	{.Minus,    11.0, 0, 1.0, 1, "", false, ""},
	{.Equal,    12.0, 0, 1.0, 1, "", false, ""},
	{.Backspace,13.0, 0, 2.0, 1, "Backspace", false, ""},

	// Row 1 (y=1)
	{.Tab,          0.0, 1, 1.5, 1, "Tab", false, ""},
	{.KeyQ,         1.5, 1, 1.0, 1, "", false, ""},
	{.KeyW,         2.5, 1, 1.0, 1, "", false, ""},
	{.KeyE,         3.5, 1, 1.0, 1, "", false, ""},
	{.KeyR,         4.5, 1, 1.0, 1, "", false, ""},
	{.KeyT,         5.5, 1, 1.0, 1, "", false, ""},
	{.KeyY,         6.5, 1, 1.0, 1, "", false, ""},
	{.KeyU,         7.5, 1, 1.0, 1, "", false, ""},
	{.KeyI,         8.5, 1, 1.0, 1, "", false, ""},
	{.KeyO,         9.5, 1, 1.0, 1, "", false, ""},
	{.KeyP,        10.5, 1, 1.0, 1, "", false, ""},
	{.BracketLeft, 11.5, 1, 1.0, 1, "", false, ""},
	{.BracketRight,12.5, 1, 1.0, 1, "", false, ""},
	{.Backslash,   13.5, 1, 1.5, 1, "", false, ""},

	// Row 2 (y=2)
	{.CapsLock,  0.0, 2, 1.75, 1, "Caps Lock", false, ""},
	{.KeyA,      1.75, 2, 1.0, 1, "", false, ""},
	{.KeyS,      2.75, 2, 1.0, 1, "", false, ""},
	{.KeyD,      3.75, 2, 1.0, 1, "", false, ""},
	{.KeyF,      4.75, 2, 1.0, 1, "", true, ""},
	{.KeyG,      5.75, 2, 1.0, 1, "", false, ""},
	{.KeyH,      6.75, 2, 1.0, 1, "", false, ""},
	{.KeyJ,      7.75, 2, 1.0, 1, "", true, ""},
	{.KeyK,      8.75, 2, 1.0, 1, "", false, ""},
	{.KeyL,      9.75, 2, 1.0, 1, "", false, ""},
	{.Semicolon,10.75, 2, 1.0, 1, "", false, ""},
	{.Quote,    11.75, 2, 1.0, 1, "", false, ""},
	{.Enter,    12.75, 2, 2.25, 1, "Enter", false, ""},

	// Row 3 (y=3)
	{.ShiftLeft,  0.0,  3, 2.25, 1, "Shift", false, ""},
	{.KeyZ,       2.25, 3, 1.0,  1, "", false, ""},
	{.KeyX,       3.25, 3, 1.0,  1, "", false, ""},
	{.KeyC,       4.25, 3, 1.0,  1, "", false, ""},
	{.KeyV,       5.25, 3, 1.0,  1, "", false, ""},
	{.KeyB,       6.25, 3, 1.0,  1, "", false, ""},
	{.KeyN,       7.25, 3, 1.0,  1, "", false, ""},
	{.KeyM,       8.25, 3, 1.0,  1, "", false, ""},
	{.Comma,      9.25, 3, 1.0,  1, "", false, ""},
	{.Period,    10.25, 3, 1.0,  1, "", false, ""},
	{.Slash,     11.25, 3, 1.0,  1, "", false, ""},
	{.ShiftRight,12.25, 3, 2.75, 1, "Shift", false, ""},

	// Row 4 (y=4)
	{.ControlLeft,  0.0, 4, 1.5, 1, "Ctrl", false, ""},
	{.AltLeft,      1.5, 4, 1.5, 1, "Alt", false, ""},
	{.Space,        3.0, 4, 9.0, 1, "", false, ""},
	{.AltRight,    12.0, 4, 1.5, 1, "Alt", false, ""},
	{.ControlRight,13.5, 4, 1.5, 1, "Ctrl", false, ""},
}

// Exact ISO-102 keycap coordinates from packages/keybr-keyboard/lib/geometry/iso_102.ts.
@(rodata)
ISO_102_CAPS := [?]Key_Cap{
	// Row 0 (y=0)
	{.Backquote, 0.0, 0, 1.0, 1, "", false, ""},
	{.Digit1,    1.0, 0, 1.0, 1, "", false, ""},
	{.Digit2,    2.0, 0, 1.0, 1, "", false, ""},
	{.Digit3,    3.0, 0, 1.0, 1, "", false, ""},
	{.Digit4,    4.0, 0, 1.0, 1, "", false, ""},
	{.Digit5,    5.0, 0, 1.0, 1, "", false, ""},
	{.Digit6,    6.0, 0, 1.0, 1, "", false, ""},
	{.Digit7,    7.0, 0, 1.0, 1, "", false, ""},
	{.Digit8,    8.0, 0, 1.0, 1, "", false, ""},
	{.Digit9,    9.0, 0, 1.0, 1, "", false, ""},
	{.Digit0,   10.0, 0, 1.0, 1, "", false, ""},
	{.Minus,    11.0, 0, 1.0, 1, "", false, ""},
	{.Equal,    12.0, 0, 1.0, 1, "", false, ""},
	{.Backspace,13.0, 0, 2.0, 1, "Backspace", false, ""},

	// Row 1 (y=1)
	{.Tab,          0.0, 1, 1.5, 1, "Tab", false, ""},
	{.KeyQ,         1.5, 1, 1.0, 1, "", false, ""},
	{.KeyW,         2.5, 1, 1.0, 1, "", false, ""},
	{.KeyE,         3.5, 1, 1.0, 1, "", false, ""},
	{.KeyR,         4.5, 1, 1.0, 1, "", false, ""},
	{.KeyT,         5.5, 1, 1.0, 1, "", false, ""},
	{.KeyY,         6.5, 1, 1.0, 1, "", false, ""},
	{.KeyU,         7.5, 1, 1.0, 1, "", false, ""},
	{.KeyI,         8.5, 1, 1.0, 1, "", false, ""},
	{.KeyO,         9.5, 1, 1.0, 1, "", false, ""},
	{.KeyP,        10.5, 1, 1.0, 1, "", false, ""},
	{.BracketLeft, 11.5, 1, 1.0, 1, "", false, ""},
	{.BracketRight,12.5, 1, 1.0, 1, "", false, ""},
	{.Enter,       13.5, 1, 1.5, 2, "Enter", false, ISO_ENTER_SVG_PATH},

	// Row 2 (y=2)
	{.CapsLock,  0.0, 2, 1.75, 1, "Caps Lock", false, ""},
	{.KeyA,      1.75, 2, 1.0, 1, "", false, ""},
	{.KeyS,      2.75, 2, 1.0, 1, "", false, ""},
	{.KeyD,      3.75, 2, 1.0, 1, "", false, ""},
	{.KeyF,      4.75, 2, 1.0, 1, "", true, ""},
	{.KeyG,      5.75, 2, 1.0, 1, "", false, ""},
	{.KeyH,      6.75, 2, 1.0, 1, "", false, ""},
	{.KeyJ,      7.75, 2, 1.0, 1, "", true, ""},
	{.KeyK,      8.75, 2, 1.0, 1, "", false, ""},
	{.KeyL,      9.75, 2, 1.0, 1, "", false, ""},
	{.Semicolon,10.75, 2, 1.0, 1, "", false, ""},
	{.Quote,    11.75, 2, 1.0, 1, "", false, ""},
	{.Backslash,12.75, 2, 1.0, 1, "", false, ""},

	// Row 3 (y=3)
	{.ShiftLeft,     0.0,  3, 1.25, 1, "Shift", false, ""},
	{.IntlBackslash, 1.25, 3, 1.0,  1, "", false, ""},
	{.KeyZ,          2.25, 3, 1.0,  1, "", false, ""},
	{.KeyX,          3.25, 3, 1.0,  1, "", false, ""},
	{.KeyC,          4.25, 3, 1.0,  1, "", false, ""},
	{.KeyV,          5.25, 3, 1.0,  1, "", false, ""},
	{.KeyB,          6.25, 3, 1.0,  1, "", false, ""},
	{.KeyN,          7.25, 3, 1.0,  1, "", false, ""},
	{.KeyM,          8.25, 3, 1.0,  1, "", false, ""},
	{.Comma,         9.25, 3, 1.0,  1, "", false, ""},
	{.Period,       10.25, 3, 1.0,  1, "", false, ""},
	{.Slash,        11.25, 3, 1.0,  1, "", false, ""},
	{.ShiftRight,   12.25, 3, 2.75, 1, "Shift", false, ""},

	// Row 4 (y=4)
	{.ControlLeft,  0.0, 4, 1.5, 1, "Ctrl", false, ""},
	{.AltLeft,      1.5, 4, 1.5, 1, "Alt", false, ""},
	{.Space,        3.0, 4, 9.0, 1, "", false, ""},
	{.AltRight,    12.0, 4, 1.5, 1, "Alt", false, ""},
	{.ControlRight,13.5, 4, 1.5, 1, "Ctrl", false, ""},
}

// Exact BRAZILIAN-104 (ABNT2) keycap coordinates from keybr-keyboard/lib/geometry/brazilian_104.ts.
@(rodata)
BRAZILIAN_104_CAPS := [?]Key_Cap{
	{.Backquote, 0.0, 0, 1.0, 1, "", false, ""},
	{.Digit1,    1.0, 0, 1.0, 1, "", false, ""},
	{.Digit2,    2.0, 0, 1.0, 1, "", false, ""},
	{.Digit3,    3.0, 0, 1.0, 1, "", false, ""},
	{.Digit4,    4.0, 0, 1.0, 1, "", false, ""},
	{.Digit5,    5.0, 0, 1.0, 1, "", false, ""},
	{.Digit6,    6.0, 0, 1.0, 1, "", false, ""},
	{.Digit7,    7.0, 0, 1.0, 1, "", false, ""},
	{.Digit8,    8.0, 0, 1.0, 1, "", false, ""},
	{.Digit9,    9.0, 0, 1.0, 1, "", false, ""},
	{.Digit0,   10.0, 0, 1.0, 1, "", false, ""},
	{.Minus,    11.0, 0, 1.0, 1, "", false, ""},
	{.Equal,    12.0, 0, 1.0, 1, "", false, ""},
	{.Backspace,13.0, 0, 2.0, 1, "Backspace", false, ""},

	{.Tab,          0.0, 1, 1.5, 1, "Tab", false, ""},
	{.KeyQ,         1.5, 1, 1.0, 1, "", false, ""},
	{.KeyW,         2.5, 1, 1.0, 1, "", false, ""},
	{.KeyE,         3.5, 1, 1.0, 1, "", false, ""},
	{.KeyR,         4.5, 1, 1.0, 1, "", false, ""},
	{.KeyT,         5.5, 1, 1.0, 1, "", false, ""},
	{.KeyY,         6.5, 1, 1.0, 1, "", false, ""},
	{.KeyU,         7.5, 1, 1.0, 1, "", false, ""},
	{.KeyI,         8.5, 1, 1.0, 1, "", false, ""},
	{.KeyO,         9.5, 1, 1.0, 1, "", false, ""},
	{.KeyP,        10.5, 1, 1.0, 1, "", false, ""},
	{.BracketLeft, 11.5, 1, 1.0, 1, "", false, ""},
	{.BracketRight,12.5, 1, 1.0, 1, "", false, ""},
	{.Enter,       13.5, 1, 1.5, 2, "Enter", false, ISO_ENTER_SVG_PATH},

	{.CapsLock,  0.0, 2, 1.75, 1, "Caps Lock", false, ""},
	{.KeyA,      1.75, 2, 1.0, 1, "", false, ""},
	{.KeyS,      2.75, 2, 1.0, 1, "", false, ""},
	{.KeyD,      3.75, 2, 1.0, 1, "", false, ""},
	{.KeyF,      4.75, 2, 1.0, 1, "", true, ""},
	{.KeyG,      5.75, 2, 1.0, 1, "", false, ""},
	{.KeyH,      6.75, 2, 1.0, 1, "", false, ""},
	{.KeyJ,      7.75, 2, 1.0, 1, "", true, ""},
	{.KeyK,      8.75, 2, 1.0, 1, "", false, ""},
	{.KeyL,      9.75, 2, 1.0, 1, "", false, ""},
	{.Semicolon,10.75, 2, 1.0, 1, "", false, ""},
	{.Quote,    11.75, 2, 1.0, 1, "", false, ""},
	{.Backslash,12.75, 2, 1.0, 1, "", false, ""},

	{.ShiftLeft,     0.0,  3, 1.25, 1, "Shift", false, ""},
	{.IntlBackslash, 1.25, 3, 1.0,  1, "", false, ""},
	{.KeyZ,          2.25, 3, 1.0,  1, "", false, ""},
	{.KeyX,          3.25, 3, 1.0,  1, "", false, ""},
	{.KeyC,          4.25, 3, 1.0,  1, "", false, ""},
	{.KeyV,          5.25, 3, 1.0,  1, "", false, ""},
	{.KeyB,          6.25, 3, 1.0,  1, "", false, ""},
	{.KeyN,          7.25, 3, 1.0,  1, "", false, ""},
	{.KeyM,          8.25, 3, 1.0,  1, "", false, ""},
	{.Comma,         9.25, 3, 1.0,  1, "", false, ""},
	{.Period,       10.25, 3, 1.0,  1, "", false, ""},
	{.Slash,        11.25, 3, 1.0,  1, "", false, ""},
	{.IntlRo,       12.25, 3, 1.0,  1, "", false, ""},
	{.ShiftRight,   13.25, 3, 1.75, 1, "Shift", false, ""},

	{.ControlLeft,  0.0, 4, 1.5, 1, "Ctrl", false, ""},
	{.AltLeft,      1.5, 4, 1.5, 1, "Alt", false, ""},
	{.Space,        3.0, 4, 9.0, 1, "", false, ""},
	{.AltRight,    12.0, 4, 1.5, 1, "Alt", false, ""},
	{.ControlRight,13.5, 4, 1.5, 1, "Ctrl", false, ""},
}

// Exact KOREAN-103 keycap coordinates from keybr-keyboard/lib/geometry/korean_103.ts.
@(rodata)
KOREAN_103_CAPS := [?]Key_Cap{
	{.Backquote, 0.0, 0, 1.0, 1, "", false, ""},
	{.Digit1,    1.0, 0, 1.0, 1, "", false, ""},
	{.Digit2,    2.0, 0, 1.0, 1, "", false, ""},
	{.Digit3,    3.0, 0, 1.0, 1, "", false, ""},
	{.Digit4,    4.0, 0, 1.0, 1, "", false, ""},
	{.Digit5,    5.0, 0, 1.0, 1, "", false, ""},
	{.Digit6,    6.0, 0, 1.0, 1, "", false, ""},
	{.Digit7,    7.0, 0, 1.0, 1, "", false, ""},
	{.Digit8,    8.0, 0, 1.0, 1, "", false, ""},
	{.Digit9,    9.0, 0, 1.0, 1, "", false, ""},
	{.Digit0,   10.0, 0, 1.0, 1, "", false, ""},
	{.Minus,    11.0, 0, 1.0, 1, "", false, ""},
	{.Equal,    12.0, 0, 1.0, 1, "", false, ""},
	{.IntlYen,  13.0, 0, 1.0, 1, "", false, ""},
	{.Backspace,14.0, 0, 1.0, 1, "Bksp", false, ""},

	{.Tab,          0.0, 1, 1.5, 1, "Tab", false, ""},
	{.KeyQ,         1.5, 1, 1.0, 1, "", false, ""},
	{.KeyW,         2.5, 1, 1.0, 1, "", false, ""},
	{.KeyE,         3.5, 1, 1.0, 1, "", false, ""},
	{.KeyR,         4.5, 1, 1.0, 1, "", false, ""},
	{.KeyT,         5.5, 1, 1.0, 1, "", false, ""},
	{.KeyY,         6.5, 1, 1.0, 1, "", false, ""},
	{.KeyU,         7.5, 1, 1.0, 1, "", false, ""},
	{.KeyI,         8.5, 1, 1.0, 1, "", false, ""},
	{.KeyO,         9.5, 1, 1.0, 1, "", false, ""},
	{.KeyP,        10.5, 1, 1.0, 1, "", false, ""},
	{.BracketLeft, 11.5, 1, 1.0, 1, "", false, ""},
	{.BracketRight,12.5, 1, 1.0, 1, "", false, ""},
	{.Backslash,   13.5, 1, 1.5, 1, "", false, ""},

	{.CapsLock,  0.0, 2, 1.75, 1, "Caps Lock", false, ""},
	{.KeyA,      1.75, 2, 1.0, 1, "", false, ""},
	{.KeyS,      2.75, 2, 1.0, 1, "", false, ""},
	{.KeyD,      3.75, 2, 1.0, 1, "", false, ""},
	{.KeyF,      4.75, 2, 1.0, 1, "", true, ""},
	{.KeyG,      5.75, 2, 1.0, 1, "", false, ""},
	{.KeyH,      6.75, 2, 1.0, 1, "", false, ""},
	{.KeyJ,      7.75, 2, 1.0, 1, "", true, ""},
	{.KeyK,      8.75, 2, 1.0, 1, "", false, ""},
	{.KeyL,      9.75, 2, 1.0, 1, "", false, ""},
	{.Semicolon,10.75, 2, 1.0, 1, "", false, ""},
	{.Quote,    11.75, 2, 1.0, 1, "", false, ""},
	{.Enter,    12.75, 2, 2.25, 1, "Enter", false, ""},

	{.ShiftLeft,  0.0,  3, 2.25, 1, "Shift", false, ""},
	{.KeyZ,       2.25, 3, 1.0,  1, "", false, ""},
	{.KeyX,       3.25, 3, 1.0,  1, "", false, ""},
	{.KeyC,       4.25, 3, 1.0,  1, "", false, ""},
	{.KeyV,       5.25, 3, 1.0,  1, "", false, ""},
	{.KeyB,       6.25, 3, 1.0,  1, "", false, ""},
	{.KeyN,       7.25, 3, 1.0,  1, "", false, ""},
	{.KeyM,       8.25, 3, 1.0,  1, "", false, ""},
	{.Comma,      9.25, 3, 1.0,  1, "", false, ""},
	{.Period,    10.25, 3, 1.0,  1, "", false, ""},
	{.Slash,     11.25, 3, 1.0,  1, "", false, ""},
	{.ShiftRight,12.25, 3, 2.75, 1, "Shift", false, ""},

	{.ControlLeft,  0.0, 4, 1.5, 1, "Ctrl", false, ""},
	{.AltLeft,      1.5, 4, 1.5, 1, "Alt", false, ""},
	{.None,         3.0, 4, 1.5, 1, "Hanja", false, ""},
	{.Space,        4.5, 4, 6.0, 1, "", false, ""},
	{.None,        10.5, 4, 1.5, 1, "Han/En", false, ""},
	{.AltRight,    12.0, 4, 1.5, 1, "Alt", false, ""},
	{.ControlRight,13.5, 4, 1.5, 1, "Ctrl", false, ""},
}

// Exact JAPANESE-106 keycap coordinates from keybr-keyboard/lib/geometry/japanese_106.ts.
@(rodata)
JAPANESE_106_CAPS := [?]Key_Cap{
	{.Backquote, 0.0, 0, 1.0, 1, "Zen", false, ""},
	{.Digit1,    1.0, 0, 1.0, 1, "", false, ""},
	{.Digit2,    2.0, 0, 1.0, 1, "", false, ""},
	{.Digit3,    3.0, 0, 1.0, 1, "", false, ""},
	{.Digit4,    4.0, 0, 1.0, 1, "", false, ""},
	{.Digit5,    5.0, 0, 1.0, 1, "", false, ""},
	{.Digit6,    6.0, 0, 1.0, 1, "", false, ""},
	{.Digit7,    7.0, 0, 1.0, 1, "", false, ""},
	{.Digit8,    8.0, 0, 1.0, 1, "", false, ""},
	{.Digit9,    9.0, 0, 1.0, 1, "", false, ""},
	{.Digit0,   10.0, 0, 1.0, 1, "", false, ""},
	{.Minus,    11.0, 0, 1.0, 1, "", false, ""},
	{.Equal,    12.0, 0, 1.0, 1, "", false, ""},
	{.IntlYen,  13.0, 0, 1.0, 1, "", false, ""},
	{.Backspace,14.0, 0, 1.0, 1, "Bksp", false, ""},

	{.Tab,          0.0, 1, 1.5, 1, "Tab", false, ""},
	{.KeyQ,         1.5, 1, 1.0, 1, "", false, ""},
	{.KeyW,         2.5, 1, 1.0, 1, "", false, ""},
	{.KeyE,         3.5, 1, 1.0, 1, "", false, ""},
	{.KeyR,         4.5, 1, 1.0, 1, "", false, ""},
	{.KeyT,         5.5, 1, 1.0, 1, "", false, ""},
	{.KeyY,         6.5, 1, 1.0, 1, "", false, ""},
	{.KeyU,         7.5, 1, 1.0, 1, "", false, ""},
	{.KeyI,         8.5, 1, 1.0, 1, "", false, ""},
	{.KeyO,         9.5, 1, 1.0, 1, "", false, ""},
	{.KeyP,        10.5, 1, 1.0, 1, "", false, ""},
	{.BracketLeft, 11.5, 1, 1.0, 1, "", false, ""},
	{.BracketRight,12.5, 1, 1.0, 1, "", false, ""},
	{.Enter,       13.5, 1, 1.5, 2, "Enter", false, ISO_ENTER_SVG_PATH},

	{.CapsLock,  0.0, 2, 1.75, 1, "Caps Lock", false, ""},
	{.KeyA,      1.75, 2, 1.0, 1, "", false, ""},
	{.KeyS,      2.75, 2, 1.0, 1, "", false, ""},
	{.KeyD,      3.75, 2, 1.0, 1, "", false, ""},
	{.KeyF,      4.75, 2, 1.0, 1, "", true, ""},
	{.KeyG,      5.75, 2, 1.0, 1, "", false, ""},
	{.KeyH,      6.75, 2, 1.0, 1, "", false, ""},
	{.KeyJ,      7.75, 2, 1.0, 1, "", true, ""},
	{.KeyK,      8.75, 2, 1.0, 1, "", false, ""},
	{.KeyL,      9.75, 2, 1.0, 1, "", false, ""},
	{.Semicolon,10.75, 2, 1.0, 1, "", false, ""},
	{.Quote,    11.75, 2, 1.0, 1, "", false, ""},
	{.Backslash,12.75, 2, 1.0, 1, "", false, ""},

	{.ShiftLeft,  0.0,  3, 2.25, 1, "Shift", false, ""},
	{.KeyZ,       2.25, 3, 1.0,  1, "", false, ""},
	{.KeyX,       3.25, 3, 1.0,  1, "", false, ""},
	{.KeyC,       4.25, 3, 1.0,  1, "", false, ""},
	{.KeyV,       5.25, 3, 1.0,  1, "", false, ""},
	{.KeyB,       6.25, 3, 1.0,  1, "", false, ""},
	{.KeyN,       7.25, 3, 1.0,  1, "", false, ""},
	{.KeyM,       8.25, 3, 1.0,  1, "", false, ""},
	{.Comma,      9.25, 3, 1.0,  1, "", false, ""},
	{.Period,    10.25, 3, 1.0,  1, "", false, ""},
	{.Slash,     11.25, 3, 1.0,  1, "", false, ""},
	{.IntlRo,    12.25, 3, 1.0,  1, "", false, ""},
	{.ShiftRight,13.25, 3, 1.75, 1, "Shift", false, ""},

	{.ControlLeft,  0.0, 4, 1.5, 1, "Ctrl", false, ""},
	{.AltLeft,      1.5, 4, 1.5, 1, "Alt", false, ""},
	{.None,         3.0, 4, 1.0, 1, "Mu", false, ""},
	{.Space,        4.0, 4, 6.0, 1, "", false, ""},
	{.None,        10.0, 4, 1.0, 1, "Hen", false, ""},
	{.None,        11.0, 4, 1.0, 1, "Kana", false, ""},
	{.AltRight,    12.0, 4, 1.5, 1, "Alt", false, ""},
	{.ControlRight,13.5, 4, 1.5, 1, "Ctrl", false, ""},
}

// Exact MATRIX (split ortholinear) keycap coordinates from keybr-keyboard/lib/geometry/matrix.ts.
@(rodata)
MATRIX_CAPS := [?]Key_Cap{
	{.Equal,  0.0, 0, 1.5, 1, "", false, ""},
	{.Digit1, 1.5, 0, 1.0, 1, "", false, ""},
	{.Digit2, 2.5, 0, 1.0, 1, "", false, ""},
	{.Digit3, 3.5, 0, 1.0, 1, "", false, ""},
	{.Digit4, 4.5, 0, 1.0, 1, "", false, ""},
	{.Digit5, 5.5, 0, 1.0, 1, "", false, ""},
	{.Digit6, 7.5, 0, 1.0, 1, "", false, ""},
	{.Digit7, 8.5, 0, 1.0, 1, "", false, ""},
	{.Digit8, 9.5, 0, 1.0, 1, "", false, ""},
	{.Digit9,10.5, 0, 1.0, 1, "", false, ""},
	{.Digit0,11.5, 0, 1.0, 1, "", false, ""},
	{.Minus, 12.5, 0, 1.5, 1, "", false, ""},

	{.Tab,      0.0, 1, 1.5, 1, "Tab", false, ""},
	{.KeyQ,     1.5, 1, 1.0, 1, "", false, ""},
	{.KeyW,     2.5, 1, 1.0, 1, "", false, ""},
	{.KeyE,     3.5, 1, 1.0, 1, "", false, ""},
	{.KeyR,     4.5, 1, 1.0, 1, "", false, ""},
	{.KeyT,     5.5, 1, 1.0, 1, "", false, ""},
	{.KeyY,     7.5, 1, 1.0, 1, "", false, ""},
	{.KeyU,     8.5, 1, 1.0, 1, "", false, ""},
	{.KeyI,     9.5, 1, 1.0, 1, "", false, ""},
	{.KeyO,    10.5, 1, 1.0, 1, "", false, ""},
	{.KeyP,    11.5, 1, 1.0, 1, "", false, ""},
	{.Backslash,12.5,1, 1.5, 1, "", false, ""},

	{.CapsLock, 0.0, 2, 1.5, 1, "Caps Lock", false, ""},
	{.KeyA,     1.5, 2, 1.0, 1, "", false, ""},
	{.KeyS,     2.5, 2, 1.0, 1, "", false, ""},
	{.KeyD,     3.5, 2, 1.0, 1, "", false, ""},
	{.KeyF,     4.5, 2, 1.0, 1, "", true, ""},
	{.KeyG,     5.5, 2, 1.0, 1, "", false, ""},
	{.KeyH,     7.5, 2, 1.0, 1, "", false, ""},
	{.KeyJ,     8.5, 2, 1.0, 1, "", true, ""},
	{.KeyK,     9.5, 2, 1.0, 1, "", false, ""},
	{.KeyL,    10.5, 2, 1.0, 1, "", false, ""},
	{.Semicolon,11.5,2, 1.0, 1, "", false, ""},
	{.Quote,   12.5, 2, 1.5, 1, "", false, ""},

	{.ShiftLeft, 0.0, 3, 1.5, 1, "Shift", false, ""},
	{.KeyZ,      1.5, 3, 1.0, 1, "", false, ""},
	{.KeyX,      2.5, 3, 1.0, 1, "", false, ""},
	{.KeyC,      3.5, 3, 1.0, 1, "", false, ""},
	{.KeyV,      4.5, 3, 1.0, 1, "", false, ""},
	{.KeyB,      5.5, 3, 1.0, 1, "", false, ""},
	{.KeyN,      7.5, 3, 1.0, 1, "", false, ""},
	{.KeyM,      8.5, 3, 1.0, 1, "", false, ""},
	{.Comma,     9.5, 3, 1.0, 1, "", false, ""},
	{.Period,   10.5, 3, 1.0, 1, "", false, ""},
	{.Slash,    11.5, 3, 1.0, 1, "", false, ""},
	{.ShiftRight,12.5,3, 1.5, 1, "Shift", false, ""},

	{.ThumbClusterLeft1,  4.5, 4, 1.0, 1, "", false, ""},
	{.ThumbClusterLeft2,  5.5, 4, 1.0, 1, "", false, ""},
	{.ThumbClusterRight1, 7.5, 4, 1.0, 1, "", false, ""},
	{.Space,              8.5, 4, 1.0, 1, "", false, ""},
}

caps_for_geometry :: proc(geom: kb.Geometry_Id) -> []Key_Cap {
	#partial switch geom {
	case .ISO_102, .ISO_102_FULL:             return ISO_102_CAPS[:]
	case .BRAZILIAN_104, .BRAZILIAN_104_FULL: return BRAZILIAN_104_CAPS[:]
	case .KOREAN_103, .KOREAN_103_FULL:       return KOREAN_103_CAPS[:]
	case .JAPANESE_106, .JAPANESE_106_FULL:   return JAPANESE_106_CAPS[:]
	case .MATRIX:                             return MATRIX_CAPS[:]
	}
	return ANSI_101_CAPS[:]
}

Iso_Shape_Cache_Entry :: struct {
	col: sati.RGBA,
	img: sati.Image_Handle,
}

g_iso_enter_cache: [32]Iso_Shape_Cache_Entry
g_iso_enter_cache_len: int

iso_enter_image :: proc(col: sati.RGBA) -> sati.Image_Handle {
	for i in 0 ..< g_iso_enter_cache_len {
		if g_iso_enter_cache[i].col == col {
			return g_iso_enter_cache[i].img
		}
	}
	// ISO Enter viewbox is 58x78 (1.5*40-2 = 58, 2*40-2 = 78); rasterize at 2x for crisp edges.
	img := sati.load_svg_path(
		ISO_ENTER_SVG_PATH,
		col,
		116,
		156,
		sati.Svg_ViewBox{0, 0, 58, 78},
	)
	if img != sati.INVALID_IMAGE_HANDLE && g_iso_enter_cache_len < len(g_iso_enter_cache) {
		g_iso_enter_cache[g_iso_enter_cache_len] = {col = col, img = img}
		g_iso_enter_cache_len += 1
	}
	return img
}

Transition_Pair :: struct {
	from_idx: int,
	to_idx:   int,
	count:    f32,
}

Last_Lesson_Overlay :: struct {
	valid:            bool,
	hits:             [KB_SHAPES_MAX]f32,
	misses:           [KB_SHAPES_MAX]f32,
	transitions:      [100]Transition_Pair,
	transition_count: int,
}

cap_index_for_key :: proc(kid: kb.Key_Id, geom: kb.Geometry_Id = .ANSI_101) -> int {
	caps := caps_for_geometry(geom)
	for cap, i in caps {
		if cap.id == kid do return i
	}
	return -1
}

build_last_lesson_overlay :: proc(keyboard: ^kb.Keyboard, r: ^res.Result, step_runes: []rune) -> Last_Lesson_Overlay {
	ov: Last_Lesson_Overlay
	ov.valid = true

	for i in 0 ..< sa.len(r.histogram.samples) {
		h := r.histogram.samples.data[i]
		if h.code_point == ' ' do continue
		combo, ok := kb.keyboard_get_combo(keyboard, h.code_point)
		if !ok do continue
		si := cap_index_for_key(combo.key, keyboard.geometry)
		if si >= 0 {
			ov.hits[si] += f32(h.hit_count)
			ov.misses[si] += f32(h.miss_count)
		}
	}

	pair_counts: [128]Transition_Pair
	pair_len := 0
	for i := 0; i + 1 < len(step_runes); i += 1 {
		r0, r1 := step_runes[i], step_runes[i + 1]
		if r0 == ' ' || r1 == ' ' do continue
		c0, ok0 := kb.keyboard_get_combo(keyboard, r0)
		c1, ok1 := kb.keyboard_get_combo(keyboard, r1)
		if !ok0 || !ok1 do continue
		s0 := cap_index_for_key(c0.key, keyboard.geometry)
		s1 := cap_index_for_key(c1.key, keyboard.geometry)
		if s0 < 0 || s1 < 0 || s0 == s1 do continue
		found := false
		for pi in 0 ..< pair_len {
			if pair_counts[pi].from_idx == s0 && pair_counts[pi].to_idx == s1 {
				pair_counts[pi].count += 1
				found = true
				break
			}
		}
		if !found && pair_len < len(pair_counts) {
			pair_counts[pair_len] = {from_idx = s0, to_idx = s1, count = 1}
			pair_len += 1
		}
	}

	for i := 0; i < pair_len; i += 1 {
		for j := i + 1; j < pair_len; j += 1 {
			if pair_counts[j].count > pair_counts[i].count {
				pair_counts[i], pair_counts[j] = pair_counts[j], pair_counts[i]
			}
		}
	}
	ov.transition_count = min(pair_len, 100)
	for i in 0 ..< ov.transition_count {
		ov.transitions[i] = pair_counts[i]
	}
	return ov
}

kb_frame_size :: proc(geometry: kb.Geometry_Id) -> (w, h: f32) {
	caps := caps_for_geometry(geometry)
	cols: f32 = 0
	rows: f32 = 0
	for cap in caps {
		if cap.x + cap.w > cols do cols = cap.x + cap.w
		if cap.y + cap.h > rows do rows = cap.y + cap.h
	}
	w = KB_MARGIN * 2 + cols * KB_KEY_SIZE - KB_KEY_GAP
	h = KB_MARGIN * 2 + rows * KB_KEY_SIZE - KB_KEY_GAP
	return
}

// Exact shapes.tsx getKeyCenter(shape):
// x = shape.x * 40 + (shape.w * (40 - 2)) / 2
kb_key_center :: proc(cap: Key_Cap) -> (cx, cy: f32) {
	cx = KB_MARGIN + cap.x * KB_KEY_SIZE + (cap.w * (KB_KEY_SIZE - KB_KEY_GAP)) * 0.5
	cy = KB_MARGIN + cap.y * KB_KEY_SIZE + (cap.h * (KB_KEY_SIZE - KB_KEY_GAP)) * 0.5
	return
}

kb_zone_color :: proc(p: Palette, zs: kb.Zone_Set) -> (sati.RGBA, bool) {
	if .Pinky       in zs do return p.zone_pinky, true
	if .Ring        in zs do return p.zone_ring, true
	if .Middle      in zs do return p.zone_middle, true
	if .Left_Index  in zs do return p.zone_left_index, true
	if .Right_Index in zs do return p.zone_right_index, true
	if .Thumb       in zs do return p.zone_thumb, true
	return p.kb_button, false
}

Keyboard_Overlay_Data :: struct {
	keyboard:      ^kb.Keyboard,
	p:             Palette,
	scale:         f32,
	show_overlays: bool,
	show_pointers: bool,
	next_rune:     rune,
	pointer_prog:  f32,
	last_lesson:   ^Last_Lesson_Overlay,
	freq_heatmap:  bool,
	freq_values:   ^[KB_SHAPES_MAX]f32,
}

kb_is_visible_cp :: proc(cp: rune) -> bool {
	return cp != 0 && cp != ' ' && cp != 0x00A0 && cp != 0x202F
}

kb_format_letter :: proc(cp: rune, buf: ^[8]u8) -> string {
	up := unicode.to_upper(cp)
	arr, n := utf8.encode_rune(up)
	for i in 0 ..< n {
		buf[i] = arr[i]
	}
	return string(buf[:n])
}

kb_format_dead :: proc(cp: rune, buf: ^[16]u8) -> string {
	n := 0
	if uni.is_diacritic(cp) {
		dc, dn := utf8.encode_rune(0x25CC) // DOTTED CIRCLE
		for i in 0 ..< dn {
			buf[n] = dc[i]
			n += 1
		}
	}
	arr, rn := utf8.encode_rune(cp)
	for i in 0 ..< rn {
		buf[n] = arr[i]
		n += 1
	}
	return string(buf[:n])
}

draw_virtual_keyboard :: proc(
	app: ^App,
	keyboard: ^kb.Keyboard,
	p: Palette,
	height_px: f32,
	show_colors: bool,
	show_overlays: bool,
	show_pointers: bool,
	depressed: ^[kb.Key_Id]bool,
	next_rune: rune,
	pointer_prog: f32,
	last_lesson: ^Last_Lesson_Overlay,
	id_str: string,
	freq_heatmap: bool = false,
	freq_values: ^[KB_SHAPES_MAX]f32 = nil,
	toggled_caps: bool = false,
) {
	fw, fh := kb_frame_size(keyboard.geometry)
	scale := height_px / fh
	width_px := fw * scale
	rx := 10.0 * scale
	caps := caps_for_geometry(keyboard.geometry)

	// Build fast lookup from Key_Id -> Key_Binding
	bindings := kb.layout_bindings(keyboard.layout)
	by_key: [kb.Key_Id]kb.Key_Binding
	has_key: [kb.Key_Id]bool
	for b in bindings {
		by_key[b.key] = b
		has_key[b.key] = true
	}

	root_cfg := sati.Box_Config{
		width         = sati.fixed(width_px),
		height        = sati.fixed(height_px),
		color         = p.kb_frame,
		corner_radius = sati.corners(rx),
		clip          = {horizontal = true, vertical = true},
	}

	kb_id := sati.id(id_str)
	if sati.box(root_cfg, kb_id) {
		for cap, i in caps {
			kx := (KB_MARGIN + cap.x * KB_KEY_SIZE) * scale
			ky := (KB_MARGIN + cap.y * KB_KEY_SIZE) * scale
			kw := (cap.w * KB_KEY_SIZE - KB_KEY_GAP) * scale
			kh := (cap.h * KB_KEY_SIZE - KB_KEY_GAP) * scale

			is_down := (depressed != nil && depressed[cap.id]) || (toggled_caps && cap.id == .CapsLock)
			btn_col := p.kb_button
			if show_colors {
				if zc, ok := kb_zone_color(p, keyboard.zones[cap.id]); ok {
					btn_col = zc
				}
			}
			if is_down {
				btn_col = p.kb_button_down
			}
			sym_col := is_down ? p.kb_symbol_down : p.kb_symbol
			dead_col := is_down ? p.kb_symbol_down : p.kb_dead

			kcfg := sati.Rich_Box_Config{
				width    = sati.fixed(kw),
				height   = sati.fixed(kh),
				floating = sati.Floating_Config{
					anchor  = .Parent,
					offset  = {kx, ky},
					z_index = 1,
				},
			}
			if len(cap.svg_shape) > 0 {
				kcfg.image = iso_enter_image(btn_col)
				kcfg.image_fit = .Stretch
			} else {
				kcfg.color = btn_col
			}

			key_box_id := sati.id(fmt.tprintf("%s_k_%d", id_str, i))
			if sati.rich_box(kcfg, key_box_id) {
				if cap.homing {
					sati.draw_circle({kw * 0.5, kh - 5.0 * scale}, 3.0 * scale, sym_col)
				}

				if len(cap.label) > 0 {
					is_centered := cap.id == .Backspace
					lcfg := sati.Box_Config{
						width     = sati.grow(),
						height    = sati.fixed((KB_KEY_SIZE - KB_KEY_GAP) * scale),
						padding   = is_centered ? sati.Insets{} : sati.Insets{left = 10.0 * scale},
						alignment = {x = is_centered ? .Center : .Start, y = .Center},
					}
					if sati.box(lcfg) {
						ui_text(cap.label, app.font_ui, max(7.0, 10.0 * scale), sym_col)
					}
				} else if has_key[cap.id] {
					b := by_key[cap.id]
					sa_slot := b.slots[0]
					sb_slot := b.slots[1]
					sc_slot := b.slots[2]
					sd_slot := b.slots[3]

					ta := sa_slot.kind == .Code_Point && kb_is_visible_cp(sa_slot.code_point)
					tb := sb_slot.kind == .Code_Point && kb_is_visible_cp(sb_slot.code_point)
					tc := sc_slot.kind == .Code_Point && kb_is_visible_cp(sc_slot.code_point)
					td := sd_slot.kind == .Code_Point && kb_is_visible_cp(sd_slot.code_point)

					ab := ta && tb && unicode.to_upper(sa_slot.code_point) == unicode.to_upper(sb_slot.code_point)
					cd := tc && td && unicode.to_upper(sc_slot.code_point) == unicode.to_upper(sd_slot.code_point)

					buf: [16]u8
					if ta && ab {
						draw_key_symbol(app, kb_format_letter(sa_slot.code_point, cast(^[8]u8)&buf), 14.0 * scale, sym_col, 4.0 * scale, 4.0 * scale)
					} else {
						if tb {
							draw_key_symbol(app, kb_format_letter(sb_slot.code_point, cast(^[8]u8)&buf), 11.0 * scale, sym_col, 4.0 * scale, 3.0 * scale)
						}
						if ta {
							draw_key_symbol(app, kb_format_letter(sa_slot.code_point, cast(^[8]u8)&buf), 11.0 * scale, sym_col, 4.0 * scale, 18.0 * scale)
						}
					}

					if tc && cd {
						draw_key_symbol(app, kb_format_letter(sc_slot.code_point, cast(^[8]u8)&buf), 13.0 * scale, sym_col, 20.0 * scale, 18.0 * scale)
					} else {
						if td {
							draw_key_symbol(app, kb_format_letter(sd_slot.code_point, cast(^[8]u8)&buf), 10.0 * scale, sym_col, 20.0 * scale, 3.0 * scale)
						}
						if tc {
							draw_key_symbol(app, kb_format_letter(sc_slot.code_point, cast(^[8]u8)&buf), 10.0 * scale, sym_col, 20.0 * scale, 18.0 * scale)
						}
					}

					if sa_slot.kind == .Dead {
						draw_key_symbol(app, kb_format_dead(sa_slot.code_point, &buf), 11.0 * scale, dead_col, 4.0 * scale, 18.0 * scale)
					}
					if sb_slot.kind == .Dead {
						draw_key_symbol(app, kb_format_dead(sb_slot.code_point, &buf), 11.0 * scale, dead_col, 4.0 * scale, 3.0 * scale)
					}
					if sc_slot.kind == .Dead {
						draw_key_symbol(app, kb_format_dead(sc_slot.code_point, &buf), 10.0 * scale, dead_col, 20.0 * scale, 18.0 * scale)
					}
					if sd_slot.kind == .Dead {
						draw_key_symbol(app, kb_format_dead(sd_slot.code_point, &buf), 10.0 * scale, dead_col, 20.0 * scale, 3.0 * scale)
					}
				}
			}
		}

		// Foreground overlay canvas (ZonesLayer hands when unfocused; PointersLayer, HeatmapLayer, TransitionsLayer when focused)
		if !show_overlays && !freq_heatmap {
			lf_idx := cap_index_for_key(.KeyF, keyboard.geometry)
			if lf_idx >= 0 && app.left_hand_img != sati.INVALID_IMAGE_HANDLE {
				fx, fy := kb_key_center(caps[lf_idx])
				lh_cfg := sati.Rich_Box_Config{
					width     = sati.fixed(250.0 * scale),
					height    = sati.fixed(195.0 * scale),
					image     = app.left_hand_img,
					image_fit = .Stretch,
					floating  = sati.Floating_Config{
						anchor       = .Parent,
						offset       = {(fx - 200.0) * scale, (fy - 30.0) * scale},
						z_index      = 2,
						inherit_clip = true,
					},
				}
				if sati.rich_box(lh_cfg) {}
			}
			rj_idx := cap_index_for_key(.KeyJ, keyboard.geometry)
			if rj_idx >= 0 && app.right_hand_img != sati.INVALID_IMAGE_HANDLE {
				jx, jy := kb_key_center(caps[rj_idx])
				rh_cfg := sati.Rich_Box_Config{
					width     = sati.fixed(260.0 * scale),
					height    = sati.fixed(195.0 * scale),
					image     = app.right_hand_img,
					image_fit = .Stretch,
					floating  = sati.Floating_Config{
						anchor       = .Parent,
						offset       = {(jx - 50.0) * scale, (jy - 30.0) * scale},
						z_index      = 2,
						inherit_clip = true,
					},
				}
				if sati.rich_box(rh_cfg) {}
			}
		} else {
			ov_cfg := sati.Rich_Box_Config{
				width    = sati.fixed(width_px),
				height   = sati.fixed(height_px),
				floating = sati.Floating_Config{
					anchor  = .Parent,
					offset  = {0, 0},
					z_index = 2,
				},
			}
			if sati.rich_box(ov_cfg) {
				sati.draw_custom(paint_keyboard_overlays, Keyboard_Overlay_Data{
					keyboard      = keyboard,
					p             = p,
					scale         = scale,
					show_overlays = show_overlays,
					show_pointers = show_pointers,
					next_rune     = next_rune,
					pointer_prog  = pointer_prog,
					last_lesson   = last_lesson,
					freq_heatmap  = freq_heatmap,
					freq_values   = freq_values,
				})
			}
		}
	}
}

draw_key_symbol :: proc(app: ^App, str: string, font_px: f32, col: sati.RGBA, ox, oy: f32) {
	scfg := sati.Rich_Box_Config{
		floating = sati.Floating_Config{
			anchor  = .Parent,
			offset  = {ox, oy},
			z_index = 1,
		},
	}
	if sati.rich_box(scfg) {
		ui_text(str, app.font_ui, max(7.0, font_px), col)
	}
}

// Dashed circle matching PointersLayer.module.less .modifierPointer (stroke-width: 3px; stroke-dasharray: 3px).
paint_dashed_circle :: proc(canvas: ^sati.Paint_Canvas, center: [2]f32, radius, dash_px, stroke_px: f32, col: sati.RGBA) {
	if radius < 1.0 do return
	circ := math.TAU * radius
	step_px := max(2.0, dash_px * 2.0)
	count := max(6, int(math.round(circ / step_px)))
	step_a := math.TAU / f32(count)
	dash_a := step_a * 0.5
	for i in 0 ..< count {
		a0 := f32(i) * step_a
		sati.paint_canvas_arc(canvas, center, radius, a0, dash_a, col, stroke_px)
	}
}

paint_pointer_for_key :: proc(
	canvas: ^sati.Paint_Canvas,
	keyboard: ^kb.Keyboard,
	caps: []Key_Cap,
	kid: kb.Key_Id,
	mod: kb.Key_Modifier,
	s, rad: f32,
	pcol: sati.RGBA,
) {
	si := cap_index_for_key(kid, keyboard.geometry)
	if si < 0 do return
	cap := caps[si]
	cx, cy := kb_key_center(cap)
	sati.paint_canvas_arc(canvas, {cx * s, cy * s}, rad, 0, math.TAU, pcol, 5.0 * s)

	zs := keyboard.zones[cap.id]
	if .Shift in mod {
		if .Left in zs {
			if msi := cap_index_for_key(.ShiftRight, keyboard.geometry); msi >= 0 {
				mcx, mcy := kb_key_center(caps[msi])
				paint_dashed_circle(canvas, {mcx * s, mcy * s}, rad, 3.0 * s, 3.0 * s, pcol)
			}
		} else if .Right in zs {
			if msi := cap_index_for_key(.ShiftLeft, keyboard.geometry); msi >= 0 {
				mcx, mcy := kb_key_center(caps[msi])
				paint_dashed_circle(canvas, {mcx * s, mcy * s}, rad, 3.0 * s, 3.0 * s, pcol)
			}
		} else {
			if msi := cap_index_for_key(.ShiftLeft, keyboard.geometry); msi >= 0 {
				mcx, mcy := kb_key_center(caps[msi])
				paint_dashed_circle(canvas, {mcx * s, mcy * s}, rad, 3.0 * s, 3.0 * s, pcol)
			}
			if msi := cap_index_for_key(.ShiftRight, keyboard.geometry); msi >= 0 {
				mcx, mcy := kb_key_center(caps[msi])
				paint_dashed_circle(canvas, {mcx * s, mcy * s}, rad, 3.0 * s, 3.0 * s, pcol)
			}
		}
	}
	if .Alt in mod {
		if .Left in zs {
			if msi := cap_index_for_key(.AltRight, keyboard.geometry); msi >= 0 {
				mcx, mcy := kb_key_center(caps[msi])
				paint_dashed_circle(canvas, {mcx * s, mcy * s}, rad, 3.0 * s, 3.0 * s, pcol)
			}
		} else if .Right in zs {
			if msi := cap_index_for_key(.AltLeft, keyboard.geometry); msi >= 0 {
				mcx, mcy := kb_key_center(caps[msi])
				paint_dashed_circle(canvas, {mcx * s, mcy * s}, rad, 3.0 * s, 3.0 * s, pcol)
			}
		} else {
			if msi := cap_index_for_key(.AltLeft, keyboard.geometry); msi >= 0 {
				mcx, mcy := kb_key_center(caps[msi])
				paint_dashed_circle(canvas, {mcx * s, mcy * s}, rad, 3.0 * s, 3.0 * s, pcol)
			}
			if msi := cap_index_for_key(.AltRight, keyboard.geometry); msi >= 0 {
				mcx, mcy := kb_key_center(caps[msi])
				paint_dashed_circle(canvas, {mcx * s, mcy * s}, rad, 3.0 * s, 3.0 * s, pcol)
			}
		}
	}
}

paint_keyboard_overlays :: proc(canvas: ^sati.Paint_Canvas, bounds: sati.Bounds, raw_data: rawptr) {
	_ = bounds
	d := (^Keyboard_Overlay_Data)(raw_data)^
	s := d.scale
	caps := caps_for_geometry(d.keyboard.geometry)

	// 1. LayoutsPage frequency heatmap ("f" full circles)
	if d.freq_heatmap && d.freq_values != nil {
		min_v := f32(1e9)
		max_v := f32(0)
		for i in 0 ..< len(caps) {
			v := d.freq_values[i]
			if v > 0 {
				if v < min_v do min_v = v
				if v > max_v do max_v = v
			}
		}
		col := with_alpha(d.p.chart_hist_r, 0.7)
		for cap, i in caps {
			v := d.freq_values[i]
			if v <= 0 do continue
			fn := max_v > min_v ? (v - min_v) / (max_v - min_v) : 0.5
			r := (fn * 20.0 + 5.0) * s
			cx, cy := kb_key_center(cap)
			sati.paint_canvas_circle(canvas, {cx * s, cy * s}, r, col)
		}
		return
	}

	if !d.show_overlays do return

	// 2. PointersLayer (1000ms delay + 500ms expand r=0..30, opacity=0..1)
	if d.show_pointers && d.pointer_prog > 0 && d.next_rune != 0 {
		if combo, ok := kb.keyboard_get_combo(d.keyboard, d.next_rune); ok {
			rad := 30.0 * d.pointer_prog * s
			pcol := with_alpha(d.p.kb_pointer, 0.5 * d.pointer_prog)
			if combo.has_prefix {
				paint_pointer_for_key(canvas, d.keyboard, caps, combo.prefix_key, combo.prefix_mod, s, rad, pcol)
			}
			paint_pointer_for_key(canvas, d.keyboard, caps, combo.key, combo.modifier, s, rad, pcol)
		}
	}

	// 3. HeatmapLayer + TransitionsLayer
	if d.last_lesson != nil && d.last_lesson.valid {
		paint_heatmap_semicircles(canvas, caps, s, &d.last_lesson.misses, with_alpha(d.p.chart_hist_m, 0.7), false)
		paint_heatmap_semicircles(canvas, caps, s, &d.last_lesson.hits, with_alpha(d.p.chart_hist_h, 0.7), true)

		if d.last_lesson.transition_count > 0 {
			min_c := f32(1e9)
			max_c := f32(0)
			for i in 0 ..< d.last_lesson.transition_count {
				c := d.last_lesson.transitions[i].count
				if c < min_c do min_c = c
				if c > max_c do max_c = c
			}
			for i := d.last_lesson.transition_count - 1; i >= 0; i -= 1 {
				tr := d.last_lesson.transitions[i]
				if tr.from_idx >= len(caps) || tr.to_idx >= len(caps) do continue
				fn := max_c > min_c ? (tr.count - min_c) / (max_c - min_c) : 0.5
				col := with_alpha(d.p.chart_hist_h, fn * 0.9 + 0.1)

				x0, y0 := kb_key_center(caps[tr.from_idx])
				x1, y1 := kb_key_center(caps[tr.to_idx])
				dx, dy := x1 - x0, y1 - y0
				l := math.sqrt(dx * dx + dy * dy)
				if l < 1.0 do continue
				theta := math.atan2(dy, dx)
				nx, ny := dy / l, -dx / l
				mx := x0 + dx * 0.5 + nx * l * 0.25
				my := y0 + dy * 0.5 + ny * l * 0.25
				sx := x0 + math.cos(theta) * 3.0
				sy := y0 + math.sin(theta) * 3.0
				ex := x1 - math.cos(theta) * 3.0
				ey := y1 - math.sin(theta) * 3.0

				SEGS :: 16
				prev := [2]f32{sx * s, sy * s}
				for k in 1 ..= SEGS {
					t := f32(k) / f32(SEGS)
					u := 1.0 - t
					px := u * u * sx + 2 * u * t * mx + t * t * ex
					py := u * u * sy + 2 * u * t * my + t * t * ey
					cur := [2]f32{px * s, py * s}
					sati.paint_canvas_line(canvas, prev, cur, col, 2.0 * s)
					prev = cur
				}

				// Filled triangular arrowhead matching TransitionsLayer.tsx marker:
				// M 0 0 L 0 6 L 5 3 z with refX=5, refY=3, markerUnits="strokeWidth" (strokeWidth=2 => 10 x 12)
				tx, ty := ex - mx, ey - my
				tl := math.sqrt(tx * tx + ty * ty)
				if tl > 0.001 {
					ux, uy := tx / tl, ty / tl
					px, py := -uy, ux
					tip := [2]f32{ex * s, ey * s}
					base_x := ex - ux * 10.0
					base_y := ey - uy * 10.0
					w1 := [2]f32{(base_x + px * 6.0) * s, (base_y + py * 6.0) * s}
					w2 := [2]f32{(base_x - px * 6.0) * s, (base_y - py * 6.0) * s}
					sati.paint_canvas_triangle(canvas, tip, w1, w2, col)
				}
			}
		}
	}
}

paint_heatmap_semicircles :: proc(
	canvas: ^sati.Paint_Canvas,
	caps: []Key_Cap,
	s: f32,
	vals: ^[KB_SHAPES_MAX]f32,
	col: sati.RGBA,
	top_left: bool,
) {
	min_v := f32(1e9)
	max_v := f32(0)
	for i in 0 ..< len(caps) {
		v := vals[i]
		if v > 0 {
			if v < min_v do min_v = v
			if v > max_v do max_v = v
		}
	}
	if max_v <= 0 do return

	for cap, i in caps {
		v := vals[i]
		if v <= 0 do continue
		fn := max_v > min_v ? (v - min_v) / (max_v - min_v) : 0.5
		r := (fn * 15.0 + 5.0) * s
		cx, cy := kb_key_center(cap)
		center := [2]f32{cx * s, cy * s}
		start_a := top_left ? f32(0.75 * math.PI) : f32(-0.25 * math.PI)
		sati.paint_canvas_arc(canvas, center, r * 0.5, start_a, math.PI, col, r)
	}
}
