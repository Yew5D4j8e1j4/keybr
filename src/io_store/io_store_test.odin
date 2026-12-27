package keybr_io_store

import "core:mem/virtual"
import "core:os"
import "core:testing"
import kb "keybr:keyboard"
import res "keybr:result"
import cfg "keybr:settings"
import ti "keybr:textinput"

@(test)
test_history_and_settings_persistence :: proc(t: ^testing.T) {
	arena: virtual.Arena
	_ = virtual.arena_init_growing(&arena)
	defer virtual.arena_destroy(&arena)
	alloc := virtual.arena_allocator(&arena)

	hist_path := "/tmp/keybr_io_store_test_history.bin"
	cfg_path := "/tmp/keybr_io_store_test_settings.json"
	defer _ = os.remove(hist_path)
	defer _ = os.remove(cfg_path)
	_ = os.remove(hist_path)
	_ = os.remove(cfg_path)

	// Missing history file reads cleanly as empty.
	empty_res, err0 := history_read_all(hist_path, alloc)
	testing.expect_value(t, err0, Store_Error.None)
	testing.expect_value(t, len(empty_res), 0)

	// Append two results, then stream-read them back.
	h := ti.histogram_from_samples([]ti.Sample{
		{code_point = 'e', hit_count = 5, miss_count = 0, time_to_type = 200},
		{code_point = 'n', hit_count = 5, miss_count = 1, time_to_type = 230},
		{code_point = 't', hit_count = 5, miss_count = 0, time_to_type = 190},
	})
	r1 := res.result_make(.EN_US, .Generated, 1_700_000_000_000, 50, 10_000, 1, h)
	r2 := res.result_make(.EN_DVORAK, .Natural, 1_700_000_060_000, 60, 11_000, 0, h)
	testing.expect_value(t, history_append(hist_path, &r1), Store_Error.None)
	testing.expect_value(t, history_append(hist_path, &r2), Store_Error.None)

	loaded, err1 := history_read_all(hist_path, alloc)
	testing.expect_value(t, err1, Store_Error.None)
	testing.expect_value(t, len(loaded), 2)
	testing.expect_value(t, loaded[0].layout, kb.Layout_Id.EN_US)
	testing.expect_value(t, loaded[1].layout, kb.Layout_Id.EN_DVORAK)

	// Atomic rewrite and clear.
	testing.expect_value(t, history_write_all(hist_path, loaded[:1]), Store_Error.None)
	reloaded, err2 := history_read_all(hist_path, alloc)
	testing.expect_value(t, err2, Store_Error.None)
	testing.expect_value(t, len(reloaded), 1)
	testing.expect_value(t, history_clear(hist_path), Store_Error.None)

	// Settings save & load roundtrip.
	s := cfg.settings_default()
	s.lesson.target_speed = 240.0
	s.keyboard.layout = .EN_COLEMAK
	testing.expect_value(t, settings_save(cfg_path, s), Store_Error.None)

	s2, serr := settings_load(cfg_path, alloc)
	testing.expect_value(t, serr, Store_Error.None)
	testing.expect_value(t, s2.lesson.target_speed, 240.0)
	testing.expect_value(t, s2.keyboard.layout, kb.Layout_Id.EN_COLEMAK)
	free_all(context.temp_allocator)
}
