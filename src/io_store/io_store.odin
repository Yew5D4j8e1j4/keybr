package keybr_io_store

// Local filesystem persistence for append-only binary history (KEYB v2) and
// JSON settings. Streams history in 64 KiB chunks so memory stays minimal
// regardless of file size.

import "core:os"
import "core:path/filepath"
import codec "keybr:codec"
import hf "keybr:history_format"
import res "keybr:result"
import cfg "keybr:settings"

Store_Error :: enum {
	None,
	IO_Error,
	Format_Error,
	Json_Error,
}

Store_Paths :: struct {
	data_dir:      string,
	config_dir:    string,
	history_path:  string,
	settings_path: string,
}

// Resolves default XDG paths (~/.local/share/keybr, ~/.config/keybr) in `allocator`.
@(require_results)
default_paths :: proc(allocator := context.allocator) -> Store_Paths {
	home, _ := os.lookup_env("HOME", context.temp_allocator)
	if len(home) == 0 {
		home = "."
	}
	data_base, has_data := os.lookup_env("XDG_DATA_HOME", context.temp_allocator)
	if !has_data || len(data_base) == 0 {
		data_base, _ = filepath.join({home, ".local", "share"}, context.temp_allocator)
	}
	cfg_base, has_cfg := os.lookup_env("XDG_CONFIG_HOME", context.temp_allocator)
	if !has_cfg || len(cfg_base) == 0 {
		cfg_base, _ = filepath.join({home, ".config"}, context.temp_allocator)
	}
	data_dir, _ := filepath.join({data_base, "keybr"}, allocator)
	config_dir, _ := filepath.join({cfg_base, "keybr"}, allocator)
	history_path, _ := filepath.join({data_dir, "history.bin"}, allocator)
	settings_path, _ := filepath.join({config_dir, "settings.json"}, allocator)
	return Store_Paths{
		data_dir      = data_dir,
		config_dir    = config_dir,
		history_path  = history_path,
		settings_path = settings_path,
	}
}

// Streams all valid results from `history_path` in 64 KiB chunks, invoking
// `on_result` for each decoded record. Missing file is treated as empty (.None).
@(require_results)
history_stream_read :: proc(
	history_path: string,
	user_data: rawptr,
	on_result: proc(r: ^res.Result, user_data: rawptr),
) -> Store_Error {
	if !os.exists(history_path) {
		return .None
	}
	f, oerr := os.open(history_path, {.Read})
	if oerr != nil {
		return .IO_Error
	}
	defer os.close(f)

	dec: hf.Stream_Decoder
	chunk: [64 * 1024]byte
	for {
		n, rerr := os.read(f, chunk[:])
		if n > 0 {
			ferr := hf.stream_feed(&dec, chunk[:n], user_data, on_result)
			if ferr != .None {
				return .Format_Error
			}
		}
		if rerr == .EOF || n == 0 {
			break
		}
		if rerr != nil {
			return .IO_Error
		}
	}
	if hf.stream_finish(&dec) != .None {
		return .Format_Error
	}
	return .None
}

// Reads all results from `history_path` into a slice in `allocator` (used by sync merge).
@(require_results)
history_read_all :: proc(
	history_path: string,
	allocator := context.allocator,
) -> (results: []res.Result, err: Store_Error) {
	list := make([dynamic]res.Result, 0, 64, allocator)
	serr := history_stream_read(history_path, &list, proc(r: ^res.Result, ud: rawptr) {
		dst := (^[dynamic]res.Result)(ud)
		append(dst, r^)
	})
	if serr != .None {
		return nil, serr
	}
	return list[:], .None
}

// Appends one Result to `history_path`, writing the KEYB v2 header if the file
// does not yet exist or is empty.
@(require_results)
history_append :: proc(history_path: string, r: ^res.Result) -> Store_Error {
	dir := filepath.dir(history_path)
	if len(dir) > 0 {
		_ = os.mkdir_all(dir)
	}

	need_header := !os.exists(history_path)
	if !need_header {
		if info, serr := os.stat(history_path, context.temp_allocator); serr == nil && info.size == 0 {
			need_header = true
		}
	}

	buf: [hf.HEADER_BYTES + hf.RECORD_BYTES_MAX]byte
	w := codec.writer_make(buf[:])
	if need_header {
		if hf.write_header(&w) != .None {
			return .Format_Error
		}
	}
	if hf.write_result(&w, r) != .None {
		return .Format_Error
	}

	f, oerr := os.open(history_path, {.Write, .Create, .Append})
	if oerr != nil {
		return .IO_Error
	}
	defer os.close(f)

	data := codec.writer_bytes(w)
	written, werr := os.write(f, data)
	if werr != nil || written != len(data) {
		return .IO_Error
	}
	return .None
}

// Atomically replaces `history_path` with `results` (writes to .tmp then renames).
// Used after a local<->remote sync merge.
@(require_results)
history_write_all :: proc(history_path: string, results: []res.Result) -> Store_Error {
	dir := filepath.dir(history_path)
	if len(dir) > 0 {
		_ = os.mkdir_all(dir)
	}
	tmp_path := filepath.join({dir, "history.bin.tmp"}, context.temp_allocator) or_else history_path
	f, oerr := os.open(tmp_path, {.Write, .Create, .Trunc})
	if oerr != nil {
		return .IO_Error
	}

	hdr_buf: [hf.HEADER_BYTES]byte
	hw := codec.writer_make(hdr_buf[:])
	_ = hf.write_header(&hw)
	if _, werr := os.write(f, codec.writer_bytes(hw)); werr != nil {
		os.close(f)
		return .IO_Error
	}

	rec_buf: [hf.RECORD_BYTES_MAX]byte
	for &r in results {
		rw := codec.writer_make(rec_buf[:])
		if hf.write_result(&rw, &r) != .None {
			os.close(f)
			return .Format_Error
		}
		data := codec.writer_bytes(rw)
		if n, werr := os.write(f, data); werr != nil || n != len(data) {
			os.close(f)
			return .IO_Error
		}
	}
	os.close(f)

	if tmp_path != history_path {
		if rerr := os.rename(tmp_path, history_path); rerr != nil {
			return .IO_Error
		}
	}
	return .None
}

@(require_results)
history_clear :: proc(history_path: string) -> Store_Error {
	if !os.exists(history_path) {
		return .None
	}
	if err := os.remove(history_path); err != nil {
		return .IO_Error
	}
	return .None
}

@(require_results)
settings_load :: proc(
	settings_path: string,
	allocator := context.allocator,
) -> (s: cfg.Settings, err: Store_Error) {
	if !os.exists(settings_path) {
		return cfg.settings_default(), .None
	}
	raw, rerr := os.read_entire_file(settings_path, context.temp_allocator)
	if rerr != nil {
		return cfg.settings_default(), .IO_Error
	}
	parsed, jerr := cfg.settings_from_json(raw, allocator)
	if jerr != nil {
		return cfg.settings_default(), .Json_Error
	}
	return parsed, .None
}

@(require_results)
settings_save :: proc(settings_path: string, s: cfg.Settings) -> Store_Error {
	dir := filepath.dir(settings_path)
	if len(dir) > 0 {
		_ = os.mkdir_all(dir)
	}
	raw, jerr := cfg.settings_to_json(s, context.temp_allocator)
	if jerr != nil {
		return .Json_Error
	}
	if werr := os.write_entire_file(settings_path, raw); werr != nil {
		return .IO_Error
	}
	return .None
}
