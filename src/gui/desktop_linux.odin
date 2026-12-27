package main

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:sys/linux"

@(rodata)
ICON_KEYBR_96 := #load("../../assets/icons/keybr-96.png")

Window_State :: struct {
	width:     i32  `json:"width"`,
	height:    i32  `json:"height"`,
	maximized: bool `json:"maximized"`,
}

Single_Instance_Lock :: struct {
	fd:     linux.Fd,
	locked: bool,
}

single_instance_acquire :: proc() -> Single_Instance_Lock {
	// Allow bypassing single-instance check when explicitly requested.
	for arg in os.args[1:] {
		if arg == "--new-instance" {
			return {fd = -1, locked = true}
		}
	}
	dir, has_dir := os.lookup_env("XDG_RUNTIME_DIR", context.temp_allocator)
	if !has_dir || len(dir) == 0 {
		dir = "/tmp"
	}
	lock_path, _ := filepath.join({dir, "keybr.lock"}, context.temp_allocator)
	cpath := strings.clone_to_cstring(lock_path, context.temp_allocator)
	fd, oerr := linux.open(cpath, {.RDWR, .CREAT, .CLOEXEC}, {.IRUSR, .IWUSR})
	if oerr != .NONE {
		// Fail open if runtime dir isn't writable so the app still launches.
		return {fd = -1, locked = true}
	}
	if ferr := linux.flock(fd, {.EX, .NB}); ferr != .NONE {
		linux.close(fd)
		return {fd = -1, locked = false}
	}
	return {fd = fd, locked = true}
}

single_instance_release :: proc(lock: ^Single_Instance_Lock) {
	if lock.fd >= 0 {
		_ = linux.flock(lock.fd, {.UN})
		_ = linux.close(lock.fd)
		lock.fd = -1
	}
	lock.locked = false
}

window_state_load :: proc(path: string) -> (st: Window_State, ok: bool) {
	data, rerr := os.read_entire_file(path, context.temp_allocator)
	if rerr != nil || len(data) == 0 {
		return {}, false
	}
	if uerr := json.unmarshal(data, &st, allocator = context.temp_allocator); uerr != nil {
		return {}, false
	}
	if st.width < 400 || st.width > 8192 {st.width = 1440}
	if st.height < 300 || st.height > 8192 {st.height = 900}
	return st, true
}

window_state_save :: proc(path: string, st: Window_State) -> bool {
	if dir := filepath.dir(path); len(dir) > 0 {
		_ = os.make_directory_all(dir)
	}
	data, merr := json.marshal(st, {pretty = true}, context.temp_allocator)
	if merr != nil {return false}
	return os.write_entire_file(path, data) == nil
}

@(private = "file")
xdg_data_home :: proc(allocator := context.temp_allocator) -> string {
	if dir, ok := os.lookup_env("XDG_DATA_HOME", allocator); ok && len(dir) > 0 {
		return dir
	}
	home, _ := os.lookup_env("HOME", context.temp_allocator)
	if len(home) == 0 {home = "."}
	res, _ := filepath.join({home, ".local", "share"}, allocator)
	return res
}

desktop_entry_path :: proc(allocator := context.temp_allocator) -> string {
	base := xdg_data_home(context.temp_allocator)
	p, _ := filepath.join({base, "applications", "keybr.desktop"}, allocator)
	return p
}

desktop_icon_path :: proc(allocator := context.temp_allocator) -> string {
	base := xdg_data_home(context.temp_allocator)
	p, _ := filepath.join({base, "icons", "hicolor", "96x96", "apps", "keybr.png"}, allocator)
	return p
}

desktop_entry_is_installed :: proc() -> bool {
	return os.exists(desktop_entry_path(context.temp_allocator))
}

@(private = "file")
resolve_self_executable :: proc(allocator := context.temp_allocator) -> (string, bool) {
	// Prefer $APPIMAGE when running from an AppImage so the launcher points to the .AppImage file.
	if appimg, ok := os.lookup_env("APPIMAGE", allocator); ok && len(appimg) > 0 {
		return appimg, true
	}
	buf: [4096]u8
	n, err := linux.readlink("/proc/self/exe", buf[:])
	if err != .NONE || n <= 0 {
		return "", false
	}
	return strings.clone(string(buf[:n]), allocator), true
}

desktop_entry_install :: proc() -> (ok: bool, msg: string) {
	exe, exe_ok := resolve_self_executable(context.temp_allocator)
	if !exe_ok {
		return false, "Could not locate keybr executable path."
	}
	icon_path := desktop_icon_path(context.temp_allocator)
	entry_path := desktop_entry_path(context.temp_allocator)

	_ = os.make_directory_all(filepath.dir(icon_path))
	_ = os.make_directory_all(filepath.dir(entry_path))

	if werr := os.write_entire_file(icon_path, ICON_KEYBR_96[:]); werr != nil {
		return false, "Failed to write application icon."
	}

	desktop_content := fmt.tprintf(
		"[Desktop Entry]\n" +
		"Type=Application\n" +
		"Name=Keybr\n" +
		"GenericName=Typing Tutor\n" +
		"Comment=Touch typing tutor\n" +
		"Exec=\"%s\"\n" +
		"Icon=keybr\n" +
		"Terminal=false\n" +
		"Categories=Education;\n" +
		"StartupWMClass=keybr\n",
		exe,
	)
	if werr := os.write_entire_file(entry_path, transmute([]u8)desktop_content); werr != nil {
		return false, "Failed to write keybr.desktop entry."
	}
	return true, "Added Keybr to application launcher."
}

desktop_entry_remove :: proc() -> (ok: bool, msg: string) {
	entry_path := desktop_entry_path(context.temp_allocator)
	icon_path := desktop_icon_path(context.temp_allocator)
	removed_any := false
	if os.exists(entry_path) {
		if rerr := os.remove(entry_path); rerr != nil {
			return false, "Failed to remove keybr.desktop entry."
		}
		removed_any = true
	}
	if os.exists(icon_path) {
		_ = os.remove(icon_path)
		removed_any = true
	}
	if !removed_any {
		return true, "Application launcher entry was not installed."
	}
	return true, "Removed Keybr from application launcher."
}
