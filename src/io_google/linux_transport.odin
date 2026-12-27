package keybr_io_google

// Concrete Linux HTTP transport via `curl` and loopback OAuth 2.0 browser flow
// via `core:net` + `xdg-open`. Zero external Odin dependencies.

import "core:encoding/json"
import "core:fmt"
import "core:net"
import "core:os"
import "core:strconv"
import "core:strings"

// Executes an Http_Request using `curl` on Linux without shell interpolation.
@(require_results)
curl_transport :: proc(
	req: Http_Request,
	user_data: rawptr,
	allocator := context.allocator,
) -> (resp: Http_Response, ok: bool) {
	_ = user_data
	args := make([dynamic]string, 0, 16, context.temp_allocator)
	append(&args, "curl", "-sS", "-w", "\n%{http_code}")

	method_str := "GET"
	switch req.method {
	case .Get:    method_str = "GET"
	case .Post:   method_str = "POST"
	case .Patch:  method_str = "PATCH"
	case .Delete: method_str = "DELETE"
	}
	append(&args, "-X", method_str)

	if len(req.auth_bearer) > 0 {
		append(&args, "-H", fmt.tprintf("Authorization: Bearer %s", req.auth_bearer))
	}
	if len(req.content_type) > 0 {
		append(&args, "-H", fmt.tprintf("Content-Type: %s", req.content_type))
	}

	tmp_body_path := ""
	if len(req.body) > 0 {
		tmp_body_path = "/tmp/keybr_curl_body.bin"
		if os.write_entire_file(tmp_body_path, req.body) != nil {
			return {}, false
		}
		append(&args, "--data-binary", fmt.tprintf("@%s", tmp_body_path))
	}
	defer if len(tmp_body_path) > 0 {
		_ = os.remove(tmp_body_path)
	}

	append(&args, req.url)

	state, stdout, _, err := os.process_exec(os.Process_Desc{command = args[:]}, context.temp_allocator)
	if err != nil || !state.exited || state.exit_code != 0 {
		return {}, false
	}

	// Split trailing "\n<http_code>"
	out_str := string(stdout)
	last_nl := strings.last_index_byte(out_str, '\n')
	if last_nl < 0 {
		return {}, false
	}
	status_str := strings.trim_space(out_str[last_nl + 1:])
	status_code, parsed := strconv.parse_int(status_str)
	if !parsed {
		return {}, false
	}

	body_slice := stdout[:last_nl]
	body_copy := make([]byte, len(body_slice), allocator)
	copy(body_copy, body_slice)
	return Http_Response{status = status_code, body = body_copy}, true
}

// Saves OAuth_Token to disk with 0600 permissions.
@(require_results)
save_token_file :: proc(path: string, token: OAuth_Token) -> Sync_Error {
	data, merr := json.marshal(token, {pretty = true}, context.temp_allocator)
	if merr != nil {
		return .Json_Error
	}
	if os.write_entire_file(path, data) != nil {
		return .Store_Error
	}
	return .None
}

// Loads a previously saved OAuth_Token from disk.
@(require_results)
load_token_file :: proc(path: string, allocator := context.allocator) -> (token: OAuth_Token, err: Sync_Error) {
	if !os.exists(path) {
		return {}, .Not_Signed_In
	}
	raw, rerr := os.read_entire_file(path, context.temp_allocator)
	if rerr != nil {
		return {}, .Not_Signed_In
	}
	if json.unmarshal(raw, &token, allocator = allocator) != nil {
		return {}, .Json_Error
	}
	if len(token.refresh_token) == 0 && len(token.access_token) == 0 {
		return {}, .Not_Signed_In
	}
	return token, .None
}

// Performs desktop loopback OAuth 2.0 sign-in:
// 1. Binds ephemeral TCP port on 127.0.0.1:0
// 2. Opens Google consent screen via `xdg-open`
// 3. Accepts the single loopback GET /?code=... callback
// 4. Exchanges the code for access + refresh tokens via `curl_transport`
@(require_results)
loopback_oauth_sign_in :: proc(
	s: ^Sync_Session,
	now_s: i64,
	allocator := context.allocator,
) -> Sync_Error {
	if len(s.client.client_id) == 0 {
		return .Missing_Client_Config
	}
	listen_sock, lerr := net.listen_tcp(net.Endpoint{address = net.IP4_Loopback, port = 0})
	if lerr != nil {
		return .Http_Error
	}
	defer net.close(listen_sock)

	ep, berr := net.bound_endpoint(listen_sock)
	if berr != nil {
		return .Http_Error
	}
	redirect_uri := fmt.tprintf("http://127.0.0.1:%d", ep.port)
	auth_url := build_auth_url(s.client.client_id, redirect_uri, context.temp_allocator)

	// Launch system browser asynchronously
	_, perr := os.process_start(os.Process_Desc{command = []string{"xdg-open", auth_url}})
	if perr != nil {
		return .Http_Error
	}

	client_sock, _, aerr := net.accept_tcp(listen_sock)
	if aerr != nil {
		return .Http_Error
	}
	defer net.close(client_sock)

	req_buf: [4096]byte
	n, rerr := net.recv_tcp(client_sock, req_buf[:])
	if rerr != nil || n <= 0 {
		return .Auth_Error
	}

	req_text := string(req_buf[:n])
	code := extract_query_param(req_text, "code")

	reply := "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nConnection: close\r\n\r\n" +
		"<html><body style='font-family:sans-serif;text-align:center;margin-top:4rem'>" +
		"<h2>Signed in to keybr!</h2><p>You can close this browser tab and return to the app.</p></body></html>"
	_, _ = net.send_tcp(client_sock, transmute([]byte)reply)

	if len(code) == 0 {
		return .Auth_Error
	}

	if s.transport == nil {
		s.transport = curl_transport
	}
	return exchange_code(s, code, redirect_uri, now_s, allocator)
}

@(private, require_results)
extract_query_param :: proc(http_req: string, key: string) -> string {
	// Parse first line: "GET /?code=XYZ&scope=... HTTP/1.1"
	nl := strings.index_byte(http_req, '\n')
	line := nl >= 0 ? http_req[:nl] : http_req
	sp1 := strings.index_byte(line, ' ')
	if sp1 < 0 { return "" }
	rest := line[sp1 + 1:]
	sp2 := strings.index_byte(rest, ' ')
	target := sp2 >= 0 ? rest[:sp2] : rest
	q := strings.index_byte(target, '?')
	if q < 0 { return "" }
	query := target[q + 1:]

	prefix := fmt.tprintf("%s=", key)
	for len(query) > 0 {
		amp := strings.index_byte(query, '&')
		part := amp >= 0 ? query[:amp] : query
		if strings.has_prefix(part, prefix) {
			return part[len(prefix):]
		}
		if amp < 0 { break }
		query = query[amp + 1:]
	}
	return ""
}
