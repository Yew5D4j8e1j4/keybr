package keybr_typing_test

// Standalone timed typing test with deterministic replay recording and
// timestamp-offset playback. Kept cleanly separate from practice history.

import cfg "keybr:settings"
import ti "keybr:textinput"

Replay_Event :: struct {
	offset_ms:    f64,
	input_type:   ti.Input_Type,
	code_point:   rune,
	time_to_type: f64,
}

Typing_Test :: struct {
	duration_ms: f64, // 0 = untimed (complete whole text)
	started:     bool,
	finished:    bool,
	started_at:  f64,
	editor:      ti.Text_Input,
	replay:      [dynamic]Replay_Event,
}

@(require_results)
typing_test_make :: proc(
	text: string,
	duration_ms: f64,
	settings: cfg.Text_Input_Settings,
	allocator := context.allocator,
) -> Typing_Test {
	return Typing_Test{
		duration_ms = duration_ms,
		editor      = ti.text_input_make(text, settings, allocator),
		replay      = make([dynamic]Replay_Event, 0, len(text), allocator),
	}
}

@(require_results)
typing_test_on_input :: proc(
	tt: ^Typing_Test,
	input_type: ti.Input_Type,
	time_stamp: f64,
	code_point: rune,
	time_to_type: f64,
) -> ti.Feedback {
	if tt.finished {
		return .Failed
	}
	if !tt.started {
		tt.started = true
		tt.started_at = time_stamp
	}
	offset := time_stamp - tt.started_at
	if tt.duration_ms > 0 && offset >= tt.duration_ms {
		tt.finished = true
		return .Failed
	}

	append(&tt.replay, Replay_Event{
		offset_ms    = offset,
		input_type   = input_type,
		code_point   = code_point,
		time_to_type = time_to_type,
	})

	fb := ti.text_input_on_input(&tt.editor, input_type, time_stamp, code_point, time_to_type)
	if ti.text_input_completed(&tt.editor) {
		tt.finished = true
	}
	return fb
}

@(require_results)
typing_test_stats :: proc(tt: ^Typing_Test) -> ti.Stats {
	return ti.make_stats(tt.editor.steps[:])
}

// Replays recorded events up to `elapsed_ms` onto a fresh Text_Input,
// returning the number of events applied.
@(require_results)
replay_until :: proc(
	events: []Replay_Event,
	elapsed_ms: f64,
	editor: ^ti.Text_Input,
) -> int {
	ti.text_input_reset(editor)
	applied := 0
	for ev in events {
		if ev.offset_ms > elapsed_ms {
			break
		}
		_ = ti.text_input_on_input(editor, ev.input_type, ev.offset_ms, ev.code_point, ev.time_to_type)
		applied += 1
	}
	return applied
}
