package keybr_settings

// Typed user settings with upstream defaults, clamping/validation, and JSON
// serialization via Odin's built-in core:encoding/json.
// Consolidates keybr-settings, keybr-lesson/settings, keybr-textinput/settings,
// keybr-result/settings, and keybr-keyboard/settings.

import "core:encoding/json"
import kb "keybr:keyboard"
import lang "keybr:language"

CUSTOM_TEXT_MAX_LEN :: 10_000

Lesson_Type :: enum u8 {
	Guided,
	Word_List,
	Books,
	Custom_Text,
	Numbers,
	Code,
}

Speed_Unit :: enum u8 {
	WPM,
	CPM,
	WPS,
	CPS,
}

Emulation :: enum u8 {
	None    = 0,
	Forward = 1,
	Reverse = 2,
}

Zone_Mod :: enum u8 {
	Standard,
	Symmetric,
}

Caret_Shape_Style :: enum u8 {
	Block     = 1,
	Box       = 2,
	Line      = 3,
	Underline = 4,
}

Caret_Movement_Style :: enum u8 {
	Jumping = 1,
	Smooth  = 2,
}

Whitespace_Style :: enum u8 {
	Space  = 1,
	Bar    = 2,
	Bullet = 3,
}

Play_Sounds :: enum u8 {
	None        = 1,
	Errors_Only = 2,
	All         = 3,
	Keys_Only   = 4,
}

Sound_Theme :: enum u8 {
	Default,
	Mechanical_1,
	Mechanical_2,
	Typewriter_1,
	Typewriter_2,
}

Sound_Settings :: struct {
	play_sounds:  Play_Sounds,
	sound_volume: f64, // [0, 1], default 0.5
	sound_theme:  Sound_Theme,
}

Guided_Settings :: struct {
	natural_words:  bool,
	keyboard_order: bool,
	alphabet_size:  f64, // [0, 1]
	recover_keys:   bool,
}

Word_List_Settings :: struct {
	word_list_size:  int, // [10, 1000]
	long_words_only: bool,
}

Books_Settings :: struct {
	book_id:         string,
	paragraph_index: int, // [0, 1000]
	letters_only:    bool,
	lowercase:       bool,
}

Custom_Text_Settings :: struct {
	content:      string, // max 10_000 bytes
	letters_only: bool,
	lowercase:    bool,
	randomize:    bool,
}

Numbers_Settings :: struct {
	benford: bool,
}

Lesson_Settings :: struct {
	type:         Lesson_Type,
	length:       f64, // [0, 1]
	guided:       Guided_Settings,
	word_list:    Word_List_Settings,
	books:        Books_Settings,
	custom_text:  Custom_Text_Settings,
	numbers:      Numbers_Settings,
	capitals:     f64, // [0, 1]
	punctuators:  f64, // [0, 1]
	repeat_words: int, // [1, 10]
	target_speed: f64, // [75, 750] CPM (default 175 = 35 WPM)
	daily_goal:   int, // [0, 120] minutes
}

Text_Input_Settings :: struct {
	stop_on_error:     bool,
	forgive_errors:    bool,
	space_skips_words: bool,
}

Text_Display_Settings :: struct {
	caret_shape:    Caret_Shape_Style,
	caret_movement: Caret_Movement_Style,
	whitespace:     Whitespace_Style,
}

Keyboard_Settings :: struct {
	language:  lang.Language_Id,
	layout:    kb.Layout_Id,
	geometry:  kb.Geometry_Id,
	zones:     Zone_Mod,
	emulation: Emulation,
	colors:    bool,
	pointers:  bool,
}

Settings :: struct {
	lesson:        Lesson_Settings,
	text_input:    Text_Input_Settings,
	text_display:  Text_Display_Settings,
	sound:         Sound_Settings,
	keyboard:      Keyboard_Settings,
	speed_unit:    Speed_Unit,
	practice_view: u8, // 0 = Normal, 1 = Compact, 2 = Bare
	disable_blurs: bool,
}

// Returns upstream's exact default settings.
@(require_results)
settings_default :: proc "contextless" () -> Settings {
	return Settings{
		lesson = Lesson_Settings{
			type   = .Guided,
			length = 0.0,
			guided = Guided_Settings{
				natural_words  = true,
				keyboard_order = false,
				alphabet_size  = 0.0,
				recover_keys   = false,
			},
			word_list = Word_List_Settings{
				word_list_size  = 1000,
				long_words_only = false,
			},
			books = Books_Settings{
				book_id         = "en-alice-wonderland",
				paragraph_index = 0,
				letters_only    = false,
				lowercase       = false,
			},
			custom_text = Custom_Text_Settings{
				content      = "The quick brown fox jumps over the lazy dog.",
				letters_only = true,
				lowercase    = true,
				randomize    = false,
			},
			numbers = Numbers_Settings{
				benford = true,
			},
			capitals     = 0.0,
			punctuators  = 0.0,
			repeat_words = 1,
			target_speed = 175.0,
			daily_goal   = 30,
		},
		text_input = Text_Input_Settings{
			stop_on_error     = true,
			forgive_errors    = true,
			space_skips_words = false,
		},
		text_display = Text_Display_Settings{
			caret_shape    = .Underline,
			caret_movement = .Smooth,
			whitespace     = .Bullet,
		},
		sound = Sound_Settings{
			play_sounds  = .None,
			sound_volume = 0.5,
			sound_theme  = .Default,
		},
		keyboard = Keyboard_Settings{
			language  = .EN,
			layout    = .EN_US,
			geometry  = .ANSI_101,
			zones     = .Standard,
			emulation = .Forward,
			colors    = true,
			pointers  = true,
		},
		speed_unit = .WPM,
	}
}

// Clamps all numeric and string fields to upstream's allowed ranges.
settings_validate :: proc "contextless" (s: ^Settings) {
	s.lesson.length = clamp(s.lesson.length, 0.0, 1.0)
	s.lesson.guided.alphabet_size = clamp(s.lesson.guided.alphabet_size, 0.0, 1.0)
	s.lesson.word_list.word_list_size = clamp(s.lesson.word_list.word_list_size, 10, 1000)
	s.lesson.books.paragraph_index = clamp(s.lesson.books.paragraph_index, 0, 1000)
	if len(s.lesson.custom_text.content) > CUSTOM_TEXT_MAX_LEN {
		s.lesson.custom_text.content = s.lesson.custom_text.content[:CUSTOM_TEXT_MAX_LEN]
	}
	s.lesson.capitals = clamp(s.lesson.capitals, 0.0, 1.0)
	s.lesson.punctuators = clamp(s.lesson.punctuators, 0.0, 1.0)
	s.lesson.repeat_words = clamp(s.lesson.repeat_words, 1, 10)
	s.lesson.target_speed = clamp(s.lesson.target_speed, 75.0, 750.0)
	s.lesson.daily_goal = clamp(s.lesson.daily_goal, 0, 120)
	s.sound.sound_volume = clamp(s.sound.sound_volume, 0.0, 1.0)
	if s.practice_view > 2 {
		s.practice_view = 0
	}
}

@(require_results)
settings_to_json :: proc(s: Settings, allocator := context.allocator) -> (data: []byte, err: json.Marshal_Error) {
	return json.marshal(s, {pretty = true}, allocator)
}

// Parses settings JSON on top of defaults (so missing fields keep defaults) and validates bounds.
@(require_results)
settings_from_json :: proc(data: []byte, allocator := context.allocator) -> (s: Settings, err: json.Unmarshal_Error) {
	s = settings_default()
	json.unmarshal(data, &s, allocator = allocator) or_return
	settings_validate(&s)
	return s, nil
}
