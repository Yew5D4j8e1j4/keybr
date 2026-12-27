package keybr_io_google

import "core:mem/virtual"
import "core:os"
import "core:strings"
import "core:testing"
import store "keybr:io_store"
import res "keybr:result"
import ti "keybr:textinput"

Fake_Drive :: struct {
	has_file:   bool,
	file_bytes: [dynamic]byte,
	refreshed:  bool,
}

fake_transport :: proc(
	req: Http_Request,
	ud: rawptr,
	allocator := context.allocator,
) -> (resp: Http_Response, ok: bool) {
	fd := (^Fake_Drive)(ud)

	if strings.has_prefix(req.url, GOOGLE_TOKEN_URL) {
		fd.refreshed = true
		body := `{"access_token":"fresh_tok","refresh_token":"ref_tok","expires_in":3600}`
		return Http_Response{status = 200, body = transmute([]byte)body}, true
	}

	if strings.contains(req.url, "spaces=appDataFolder") {
		if fd.has_file {
			body := `{"files":[{"id":"file_123","name":"keybr-history.bin"}]}`
			return Http_Response{status = 200, body = transmute([]byte)body}, true
		}
		body := `{"files":[]}`
		return Http_Response{status = 200, body = transmute([]byte)body}, true
	}

	if req.method == .Get && strings.contains(req.url, "alt=media") {
		cp := make([]byte, len(fd.file_bytes), allocator)
		copy(cp, fd.file_bytes[:])
		return Http_Response{status = 200, body = cp}, true
	}

	if req.method == .Patch && strings.contains(req.url, "uploadType=media") {
		clear(&fd.file_bytes)
		append(&fd.file_bytes, ..req.body)
		fd.has_file = true
		return Http_Response{status = 200, body = nil}, true
	}

	if req.method == .Post && strings.contains(req.url, "uploadType=multipart") {
		// Extract octet-stream payload after the second \r\n\r\n before trailing boundary.
		marker := "Content-Type: application/octet-stream\r\n\r\n"
		idx := strings.index(string(req.body), marker)
		if idx >= 0 {
			start := idx + len(marker)
			end := strings.index(string(req.body[start:]), "\r\n--keybr_sync_boundary--")
			if end >= 0 {
				clear(&fd.file_bytes)
				append(&fd.file_bytes, ..req.body[start : start + end])
				fd.has_file = true
				return Http_Response{status = 200, body = nil}, true
			}
		}
		return Http_Response{status = 400, body = nil}, true
	}

	if req.method == .Delete {
		fd.has_file = false
		clear(&fd.file_bytes)
		return Http_Response{status = 204, body = nil}, true
	}

	return Http_Response{status = 404, body = nil}, true
}

@(test)
test_transparent_multi_machine_google_sync :: proc(t: ^testing.T) {
	arena: virtual.Arena
	_ = virtual.arena_init_growing(&arena)
	defer virtual.arena_destroy(&arena)
	alloc := virtual.arena_allocator(&arena)

	path_a := "/tmp/keybr_google_machine_a.bin"
	path_b := "/tmp/keybr_google_machine_b.bin"
	defer _ = os.remove(path_a)
	defer _ = os.remove(path_b)
	_ = os.remove(path_a)
	_ = os.remove(path_b)

	fd: Fake_Drive
	fd.file_bytes = make([dynamic]byte, 0, 1024, alloc)

	h := ti.histogram_from_samples([]ti.Sample{
		{code_point = 'e', hit_count = 5, miss_count = 0, time_to_type = 200},
		{code_point = 'n', hit_count = 5, miss_count = 0, time_to_type = 210},
		{code_point = 't', hit_count = 5, miss_count = 0, time_to_type = 190},
	})
	r1 := res.result_make(.EN_US, .Generated, 1_700_000_000_000, 50, 10_000, 0, h)
	r2 := res.result_make(.EN_US, .Generated, 1_700_000_060_000, 60, 11_000, 1, h)

	// Machine A finishes lesson 1 locally, then signs in and syncs -> uploads to Drive.
	sess_a := Sync_Session{
		client       = OAuth_Client{"cid", "csec"},
		token        = OAuth_Token{refresh_token = "ref_tok"},
		history_path = path_a,
		transport    = fake_transport,
		user_data    = &fd,
	}
	testing.expect_value(t, sync_append(&sess_a, &r1, 1000, alloc), Sync_Error.None)
	testing.expect(t, fd.refreshed)
	testing.expect(t, fd.has_file)

	// Machine B has offline lesson 2 locally; on sign-in sync_load merges both (r1 + r2)!
	testing.expect_value(t, store.history_append(path_b, &r2), store.Store_Error.None)
	sess_b := Sync_Session{
		client       = OAuth_Client{"cid", "csec"},
		token        = OAuth_Token{access_token = "fresh_tok", refresh_token = "ref_tok", expires_at_s = 9999},
		history_path = path_b,
		transport    = fake_transport,
		user_data    = &fd,
	}
	merged_b, err_b := sync_load(&sess_b, 1000, alloc)
	testing.expect_value(t, err_b, Sync_Error.None)
	testing.expect_value(t, len(merged_b), 2)
	testing.expect_value(t, merged_b[0].time_stamp, r1.time_stamp)
	testing.expect_value(t, merged_b[1].time_stamp, r2.time_stamp)

	// Machine A reloads -> automatically pulls r2 from Drive!
	merged_a, err_a := sync_load(&sess_a, 1000, alloc)
	testing.expect_value(t, err_a, Sync_Error.None)
	testing.expect_value(t, len(merged_a), 2)

	// Clear deletes both local and Drive.
	testing.expect_value(t, sync_clear(&sess_a, 1000, alloc), Sync_Error.None)
	testing.expect(t, !fd.has_file)
	free_all(context.temp_allocator)
}
