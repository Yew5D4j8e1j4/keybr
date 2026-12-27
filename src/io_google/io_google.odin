package keybr_io_google

// Transparent Google OAuth 2.0 + Google Drive appDataFolder sync backend.
// Plugs into local io_store just like upstream ResultStorageOfNamedUser:
//   - On sign-in / startup: sync_load() fetches remote history, merges with
//     local via history_format.merge_results, writes the merged history back
//     both locally and remotely so progress follows you across machines.
//   - After each lesson: sync_append() appends locally and pushes to Drive.
//   - On reset: sync_clear() clears local and deletes the Drive file.
//
// Zero GUI code, zero manual Save/Restore buttons. HTTP transport is injected
// so all OAuth, Drive API, and merge flows are unit-testable offline.

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"
import codec "keybr:codec"
import hf "keybr:history_format"
import store "keybr:io_store"
import res "keybr:result"

GOOGLE_AUTH_URL  :: "https://accounts.google.com/o/oauth2/v2/auth"
GOOGLE_TOKEN_URL :: "https://oauth2.googleapis.com/token"
DRIVE_FILES_URL  :: "https://www.googleapis.com/drive/v3/files"
DRIVE_UPLOAD_URL :: "https://www.googleapis.com/upload/drive/v3/files"
DRIVE_SCOPE      :: "https://www.googleapis.com/auth/drive.appdata"
REMOTE_FILENAME  :: "keybr-history.bin"

Sync_Error :: enum {
	None,
	Not_Signed_In,
	Missing_Client_Config,
	Http_Error,
	Auth_Error,
	Json_Error,
	Store_Error,
	Format_Error,
}

Http_Method :: enum u8 {
	Get,
	Post,
	Patch,
	Delete,
}

Http_Request :: struct {
	method:       Http_Method,
	url:          string,
	auth_bearer:  string,
	content_type: string,
	body:         []byte,
}

Http_Response :: struct {
	status: int,
	body:   []byte,
}

Http_Transport :: proc(
	req: Http_Request,
	user_data: rawptr,
	allocator := context.allocator,
) -> (resp: Http_Response, ok: bool)

// Desktop OAuth client credentials (loaded from Google Cloud Console JSON).
OAuth_Client :: struct {
	client_id:     string `json:"client_id"`,
	client_secret: string `json:"client_secret"`,
}

@(private)
Google_Client_File :: struct {
	installed: OAuth_Client `json:"installed"`,
}

OAuth_Token :: struct {
	access_token:  string `json:"access_token"`,
	refresh_token: string `json:"refresh_token"`,
	expires_at_s:  i64    `json:"expires_at_s"`,
}

@(private)
Token_Response :: struct {
	access_token:  string `json:"access_token"`,
	refresh_token: string `json:"refresh_token"`,
	expires_in:    i64    `json:"expires_in"`,
}

@(private)
Drive_File_Entry :: struct {
	id:   string `json:"id"`,
	name: string `json:"name"`,
}

@(private)
Drive_File_List :: struct {
	files: []Drive_File_Entry `json:"files"`,
}

Sync_Session :: struct {
	client:       OAuth_Client,
	token:        OAuth_Token,
	history_path: string,
	transport:    Http_Transport,
	user_data:    rawptr,
}

@(require_results)
load_client_config :: proc(path: string, allocator := context.allocator) -> (client: OAuth_Client, err: Sync_Error) {
	if !os.exists(path) {
		return {}, .Missing_Client_Config
	}
	raw, rerr := os.read_entire_file(path, context.temp_allocator)
	if rerr != nil {
		return {}, .Missing_Client_Config
	}
	wrapper: Google_Client_File
	if uerr := json.unmarshal(raw, &wrapper, allocator = allocator); uerr != nil {
		return {}, .Json_Error
	}
	if len(wrapper.installed.client_id) == 0 {
		return {}, .Missing_Client_Config
	}
	return wrapper.installed, .None
}

// Builds the Google OAuth browser authorization URL for a loopback redirect URI.
@(require_results)
build_auth_url :: proc(client_id: string, redirect_uri: string, allocator := context.allocator) -> string {
	return fmt.aprintf(
		"%s?client_id=%s&redirect_uri=%s&response_type=code&scope=%s&access_type=offline&prompt=consent",
		GOOGLE_AUTH_URL,
		client_id,
		redirect_uri,
		DRIVE_SCOPE,
		allocator = allocator,
	)
}

// Exchanges an authorization code for access + refresh tokens.
@(require_results)
exchange_code :: proc(
	s: ^Sync_Session,
	code: string,
	redirect_uri: string,
	now_s: i64,
	allocator := context.allocator,
) -> Sync_Error {
	form := fmt.aprintf(
		"code=%s&client_id=%s&client_secret=%s&redirect_uri=%s&grant_type=authorization_code",
		code, s.client.client_id, s.client.client_secret, redirect_uri,
		allocator = context.temp_allocator,
	)
	resp, ok := s.transport(Http_Request{
		method       = .Post,
		url          = GOOGLE_TOKEN_URL,
		content_type = "application/x-www-form-urlencoded",
		body         = transmute([]byte)form,
	}, s.user_data, context.temp_allocator)
	if !ok || resp.status < 200 || resp.status >= 300 {
		return .Auth_Error
	}
	tr: Token_Response
	if json.unmarshal(resp.body, &tr, allocator = allocator) != nil {
		return .Json_Error
	}
	s.token.access_token = tr.access_token
	if len(tr.refresh_token) > 0 {
		s.token.refresh_token = tr.refresh_token
	}
	s.token.expires_at_s = now_s + tr.expires_in
	return .None
}

// Refreshes the access token when expired (within 60s margin).
@(require_results)
ensure_access_token :: proc(
	s: ^Sync_Session,
	now_s: i64,
	allocator := context.allocator,
) -> Sync_Error {
	if len(s.token.access_token) > 0 && now_s + 60 < s.token.expires_at_s {
		return .None
	}
	if len(s.token.refresh_token) == 0 {
		return .Not_Signed_In
	}
	form := fmt.aprintf(
		"refresh_token=%s&client_id=%s&client_secret=%s&grant_type=refresh_token",
		s.token.refresh_token, s.client.client_id, s.client.client_secret,
		allocator = context.temp_allocator,
	)
	resp, ok := s.transport(Http_Request{
		method       = .Post,
		url          = GOOGLE_TOKEN_URL,
		content_type = "application/x-www-form-urlencoded",
		body         = transmute([]byte)form,
	}, s.user_data, context.temp_allocator)
	if !ok || resp.status < 200 || resp.status >= 300 {
		return .Auth_Error
	}
	tr: Token_Response
	if json.unmarshal(resp.body, &tr, allocator = allocator) != nil {
		return .Json_Error
	}
	s.token.access_token = tr.access_token
	s.token.expires_at_s = now_s + tr.expires_in
	return .None
}

@(private, require_results)
find_remote_file_id :: proc(
	s: ^Sync_Session,
	allocator := context.allocator,
) -> (file_id: string, found: bool, err: Sync_Error) {
	url := fmt.aprintf(
		"%s?spaces=appDataFolder&q=name%%3D'%s'&fields=files(id,name)",
		DRIVE_FILES_URL, REMOTE_FILENAME,
		allocator = context.temp_allocator,
	)
	resp, ok := s.transport(Http_Request{
		method      = .Get,
		url         = url,
		auth_bearer = s.token.access_token,
	}, s.user_data, context.temp_allocator)
	if !ok || resp.status < 200 || resp.status >= 300 {
		return "", false, .Http_Error
	}
	list: Drive_File_List
	if json.unmarshal(resp.body, &list, allocator = allocator) != nil {
		return "", false, .Json_Error
	}
	if len(list.files) == 0 {
		return "", false, .None
	}
	return list.files[0].id, true, .None
}

@(private, require_results)
download_remote_results :: proc(
	s: ^Sync_Session,
	file_id: string,
	allocator := context.allocator,
) -> (results: []res.Result, err: Sync_Error) {
	url := fmt.aprintf("%s/%s?alt=media", DRIVE_FILES_URL, file_id, allocator = context.temp_allocator)
	resp, ok := s.transport(Http_Request{
		method      = .Get,
		url         = url,
		auth_bearer = s.token.access_token,
	}, s.user_data, context.temp_allocator)
	if !ok || resp.status < 200 || resp.status >= 300 {
		return nil, .Http_Error
	}
	list := make([dynamic]res.Result, 0, 64, allocator)
	dec: hf.Stream_Decoder
	ferr := hf.stream_feed(&dec, resp.body, &list, proc(r: ^res.Result, ud: rawptr) {
		dst := (^[dynamic]res.Result)(ud)
		append(dst, r^)
	})
	if ferr != .None || hf.stream_finish(&dec) != .None {
		return nil, .Format_Error
	}
	return list[:], .None
}

@(private, require_results)
encode_results_bytes :: proc(results: []res.Result, allocator := context.allocator) -> ([]byte, Sync_Error) {
	out := make([dynamic]byte, 0, hf.HEADER_BYTES + len(results) * 128, allocator)
	hdr_buf: [hf.HEADER_BYTES]byte
	hw := codec.writer_make(hdr_buf[:])
	if hf.write_header(&hw) != .None {
		return nil, .Format_Error
	}
	append(&out, ..codec.writer_bytes(hw))

	rec_buf: [hf.RECORD_BYTES_MAX]byte
	for &r in results {
		rw := codec.writer_make(rec_buf[:])
		if hf.write_result(&rw, &r) != .None {
			return nil, .Format_Error
		}
		append(&out, ..codec.writer_bytes(rw))
	}
	return out[:], .None
}

@(private, require_results)
upload_remote_results :: proc(s: ^Sync_Session, results: []res.Result) -> Sync_Error {
	payload := encode_results_bytes(results, context.temp_allocator) or_return
	file_id, found, ferr := find_remote_file_id(s, context.temp_allocator)
	if ferr != .None {
		return ferr
	}

	if found {
		url := fmt.aprintf("%s/%s?uploadType=media", DRIVE_UPLOAD_URL, file_id, allocator = context.temp_allocator)
		resp, ok := s.transport(Http_Request{
			method       = .Patch,
			url          = url,
			auth_bearer  = s.token.access_token,
			content_type = "application/octet-stream",
			body         = payload,
		}, s.user_data, context.temp_allocator)
		if !ok || resp.status < 200 || resp.status >= 300 {
			return .Http_Error
		}
		return .None
	}

	// Create new file in appDataFolder via multipart/related.
	boundary := "keybr_sync_boundary"
	meta := fmt.aprintf(`{"name":"%s","parents":["appDataFolder"]}`, REMOTE_FILENAME, allocator = context.temp_allocator)
	body: strings.Builder
	strings.builder_init(&body, context.temp_allocator)
	fmt.sbprintf(&body, "--%s\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n%s\r\n--%s\r\nContent-Type: application/octet-stream\r\n\r\n", boundary, meta, boundary)
	strings.write_bytes(&body, payload)
	fmt.sbprintf(&body, "\r\n--%s--\r\n", boundary)

	url := fmt.aprintf("%s?uploadType=multipart", DRIVE_UPLOAD_URL, allocator = context.temp_allocator)
	ct := fmt.aprintf("multipart/related; boundary=%s", boundary, allocator = context.temp_allocator)
	resp, ok := s.transport(Http_Request{
		method       = .Post,
		url          = url,
		auth_bearer  = s.token.access_token,
		content_type = ct,
		body         = body.buf[:],
	}, s.user_data, context.temp_allocator)
	if !ok || resp.status < 200 || resp.status >= 300 {
		return .Http_Error
	}
	return .None
}

// Transparent sign-in / startup sync: merges local history with Drive history,
// persists the merged result locally, and pushes back to Drive if local had new data.
@(require_results)
sync_load :: proc(
	s: ^Sync_Session,
	now_s: i64,
	allocator := context.allocator,
) -> (merged: []res.Result, err: Sync_Error) {
	ensure_access_token(s, now_s, allocator) or_return

	local, lerr := store.history_read_all(s.history_path, context.temp_allocator)
	if lerr != .None {
		return nil, .Store_Error
	}

	file_id, found, ferr := find_remote_file_id(s, context.temp_allocator)
	if ferr != .None {
		return nil, ferr
	}

	remote: []res.Result
	if found {
		r_res, derr := download_remote_results(s, file_id, context.temp_allocator)
		if derr != .None {
			return nil, derr
		}
		remote = r_res
	}

	merged = hf.merge_results(local, remote, allocator)
	if len(merged) != len(local) {
		if store.history_write_all(s.history_path, merged) != .None {
			return nil, .Store_Error
		}
	}
	if !found || len(merged) != len(remote) {
		upload_remote_results(s, merged) or_return
	}
	return merged, .None
}

// Appends a completed lesson locally and syncs to Drive automatically.
// Any refreshed access token is stored in `allocator` (not temp_allocator) so
// it remains valid across frame/temp resets.
@(require_results)
sync_append :: proc(
	s: ^Sync_Session,
	r: ^res.Result,
	now_s: i64,
	allocator := context.allocator,
) -> Sync_Error {
	if store.history_append(s.history_path, r) != .None {
		return .Store_Error
	}
	ensure_access_token(s, now_s, allocator) or_return
	all, lerr := store.history_read_all(s.history_path, context.temp_allocator)
	if lerr != .None {
		return .Store_Error
	}
	return upload_remote_results(s, all)
}

// Clears local history and deletes the Drive sync file.
@(require_results)
sync_clear :: proc(
	s: ^Sync_Session,
	now_s: i64,
	allocator := context.allocator,
) -> Sync_Error {
	if store.history_clear(s.history_path) != .None {
		return .Store_Error
	}
	ensure_access_token(s, now_s, allocator) or_return
	file_id, found, ferr := find_remote_file_id(s, context.temp_allocator)
	if ferr != .None {
		return ferr
	}
	if found {
		url := fmt.aprintf("%s/%s", DRIVE_FILES_URL, file_id, allocator = context.temp_allocator)
		resp, ok := s.transport(Http_Request{
			method      = .Delete,
			url         = url,
			auth_bearer = s.token.access_token,
		}, s.user_data, context.temp_allocator)
		if !ok || resp.status < 200 || resp.status >= 300 {
			return .Http_Error
		}
	}
	return .None
}
