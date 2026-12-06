extends Node
## Debug screenshot capture (autoload `ShotCapture`). Does nothing unless the
## game's user arguments (after `--`) contain `--shot=<path>`:
##
##   godot --path . -- --shot=out/screens/view.png [--shot-delay-frames=60]
##       [--shot-size=1920x1080] [--shot-sequence=5 --shot-interval=0.5] [--quit]
##
## - `--shot-size=WxH` resizes the window to exactly that many pixels first,
##   and the capture fails if the image comes out another size.
## - Waits `--shot-delay-frames` frames (default 60) so the scene settles and
##   shaders compile, then waits for RenderingServer.frame_post_draw.
## - Saves the main viewport (the full window: the upscaled pixel layer plus
##   the UI) as a PNG at `<path>`, creating folders. A relative path is
##   relative to the project folder.
## - `--shot-sequence=N` saves N frames `--shot-interval` seconds apart
##   (default 0.5 s, measured in process time) as `<path>_f0.png` ... `_f<N-1>.png`.
## - While capturing it pins FocusManager to ACTIVE, so a window that never
##   gets focus (another app in front) still renders at full rate.
## - With `--quit`, exits afterwards: code 0 on success, 1 on failure.
##
## Needs a real window (not `--headless`). `tools/screenshot.ps1` drives it
## for scenario shots (it also passes Godot's `--fixed-fps 60`, which makes
## the frame times, the sim ticks and shader TIME the same on every run);
## `tools/run.ps1 -Shot <path>` is the quick form.

## Frames to wait before capturing when `--shot-delay-frames` is absent.
const DEFAULT_DELAY_FRAMES: int = 60
## Seconds between sequence frames when `--shot-interval` is absent.
const DEFAULT_INTERVAL_SEC: float = 0.5


func _ready() -> void:
	var path: String = UserArgs.get_value("shot")
	if path.is_empty():
		return
	var delay: int = maxi(UserArgs.get_int("shot-delay-frames", DEFAULT_DELAY_FRAMES), 0)
	var count: int = maxi(UserArgs.get_int("shot-sequence", 1), 1)
	var interval_text: String = UserArgs.get_value("shot-interval")
	var interval: float = interval_text.to_float() if interval_text.is_valid_float() else DEFAULT_INTERVAL_SEC
	var size: Vector2i = parse_size(UserArgs.get_value("shot-size"))
	var quit_after: bool = UserArgs.has_flag("quit")
	_capture.call_deferred(resolve_path(path), delay, count, maxf(interval, 0.0), size, quit_after)


## Turns a user-supplied path into an absolute file path: `res://` and
## `user://` are globalized, relative paths are taken from the project folder.
static func resolve_path(path: String) -> String:
	return BootArgs.resolve_path(path)


## Parses "WxH" into a size; Vector2i.ZERO when empty or malformed.
static func parse_size(text: String) -> Vector2i:
	var parts: PackedStringArray = text.to_lower().split("x")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2i.ZERO
	var s: Vector2i = Vector2i(parts[0].to_int(), parts[1].to_int())
	return s if s.x > 0 and s.y > 0 else Vector2i.ZERO


## The files a capture writes: `path` itself for one frame, otherwise
## `<path without .png>_f0.png` ... `_f<count-1>.png`.
static func frame_paths(path: String, count: int) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if count <= 1:
		out.append(path)
		return out
	var stem: String = path.get_basename() if path.get_extension().to_lower() == "png" else path
	for i: int in count:
		out.append("%s_f%d.png" % [stem, i])
	return out


func _capture(path: String, delay_frames: int, count: int, interval: float, size: Vector2i,
		quit_after: bool) -> void:
	_pin_focus_state()
	if size != Vector2i.ZERO:
		var win: Window = get_window()
		win.mode = Window.MODE_WINDOWED
		win.size = size
	for _i: int in delay_frames:
		await get_tree().process_frame
	var ok: bool = true
	var paths: PackedStringArray = frame_paths(path, count)
	for i: int in paths.size():
		if i > 0:
			var waited: float = 0.0
			while waited < interval - 0.0001:
				await get_tree().process_frame
				waited += get_process_delta_time()
		await RenderingServer.frame_post_draw
		ok = _save(paths[i], size) and ok
	if quit_after:
		get_tree().quit(0 if ok else 1)
	else:
		_unpin_focus_state()


## Screenshot runs must not depend on focus: another window may sit in front
## the whole time. FocusManager would cap an unfocused window at 20 fps.
func _pin_focus_state() -> void:
	var focus: Node = get_node_or_null(^"/root/FocusManager")
	if focus != null and focus.has_method(&"force_state"):
		focus.call(&"force_state", FocusPolicy.State.ACTIVE)


func _unpin_focus_state() -> void:
	var focus: Node = get_node_or_null(^"/root/FocusManager")
	if focus != null and focus.has_method(&"clear_forced_state"):
		focus.call(&"clear_forced_state")


func _save(path: String, expected_size: Vector2i) -> bool:
	if DisplayServer.get_name() == "headless":
		push_error("[shot] can't capture in a headless run; start the game with a window")
		return false
	var image: Image = get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		push_error("[shot] the viewport returned no image")
		return false
	if expected_size != Vector2i.ZERO and image.get_size() != expected_size:
		push_error("[shot] the window is %d x %d, not the requested %d x %d (is the screen big enough?)"
				% [image.get_width(), image.get_height(), expected_size.x, expected_size.y])
		return false
	var dir_err: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if dir_err != OK and dir_err != ERR_ALREADY_EXISTS:
		push_error("[shot] can't create folder %s: %s" % [path.get_base_dir(), error_string(dir_err)])
		return false
	var err: Error = image.save_png(path)
	if err != OK:
		push_error("[shot] can't save %s: %s" % [path, error_string(err)])
		return false
	# The focus note is evidence that captures don't need focus (M0-10).
	print("[shot] saved %s (%d x %d, window focused: %s)" % [path, image.get_width(), image.get_height(),
			"yes" if DisplayServer.window_is_focused() else "no"])
	return true
