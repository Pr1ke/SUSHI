extends Node
## Debug screenshot capture (autoload `ShotCapture`). Does nothing unless the
## game's user arguments (after `--`) contain `--shot=<path>`:
##
##   godot --path . -- --shot=out/screens/view.png [--shot-delay-frames=60] [--quit]
##
## - Waits `--shot-delay-frames` frames (default 60) so the scene settles and
##   shaders compile, then waits for RenderingServer.frame_post_draw.
## - Saves the main viewport as a PNG at `<path>`, creating folders. A relative
##   path is relative to the project folder.
## - With `--quit`, exits afterwards: code 0 on success, 1 on failure.
##
## Needs a real window (not `--headless`). `tools/run.ps1 -Shot <path>` wraps
## this. M0-10 builds the full screenshot harness on top of it.

## Frames to wait before capturing when `--shot-delay-frames` is absent.
const DEFAULT_DELAY_FRAMES: int = 60


func _ready() -> void:
	var path: String = UserArgs.get_value("shot")
	if path.is_empty():
		return
	var delay: int = maxi(UserArgs.get_int("shot-delay-frames", DEFAULT_DELAY_FRAMES), 0)
	var quit_after: bool = UserArgs.has_flag("quit")
	_capture.call_deferred(resolve_path(path), delay, quit_after)


## Turns a user-supplied path into an absolute file path: `res://` and
## `user://` are globalized, relative paths are taken from the project folder.
static func resolve_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	if path.is_absolute_path():
		return path
	return ProjectSettings.globalize_path("res://").path_join(path).simplify_path()


func _capture(path: String, delay_frames: int, quit_after: bool) -> void:
	for _i: int in delay_frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var ok: bool = _save(path)
	if quit_after:
		get_tree().quit(0 if ok else 1)


func _save(path: String) -> bool:
	if DisplayServer.get_name() == "headless":
		push_error("[shot] can't capture in a headless run; start the game with a window")
		return false
	var image: Image = get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		push_error("[shot] the viewport returned no image")
		return false
	var dir_err: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if dir_err != OK and dir_err != ERR_ALREADY_EXISTS:
		push_error("[shot] can't create folder %s: %s" % [path.get_base_dir(), error_string(dir_err)])
		return false
	var err: Error = image.save_png(path)
	if err != OK:
		push_error("[shot] can't save %s: %s" % [path, error_string(err)])
		return false
	print("[shot] saved %s (%d x %d)" % [path, image.get_width(), image.get_height()])
	return true
