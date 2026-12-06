class_name StyleLabCapture
extends Node
## Saves the viewport to a PNG and quits, for iterating on the style frame.
## Local to the style lab; the generic screenshot harness is M0-10's.
##
## Reads user arguments (after `--`):
##   --shot=<path>        where to write the PNG (relative paths are under the project)
##   --size=1920x1080     window size (default 1920x1080)
##   --frames=<n>         frames to wait before the capture (default 90, lets shaders compile)
## Without --shot it does nothing, so the scene also runs interactively.

## Emitted right before the capture, after the warm-up frames.
signal about_to_capture

var _shot: String = ""
var _frames: int = 90
var _size: Vector2i = Vector2i(1920, 1080)


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			_shot = arg.substr(7)
		elif arg.begins_with("--frames="):
			_frames = maxi(int(arg.substr(9)), 1)
		elif arg.begins_with("--size="):
			var p: PackedStringArray = arg.substr(7).split("x")
			if p.size() == 2:
				_size = Vector2i(int(p[0]), int(p[1]))
	if _shot == "":
		return
	var win: Window = get_window()
	win.mode = Window.MODE_WINDOWED
	win.size = _size
	win.position = Vector2i(40, 40)
	_capture.call_deferred()


## Returns true when the scene was started with --shot (capture mode).
func is_capturing() -> bool:
	return _shot != ""


func _capture() -> void:
	for i: int in _frames:
		await get_tree().process_frame
	about_to_capture.emit()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var path: String = _shot
	if not path.is_absolute_path():
		path = ProjectSettings.globalize_path("res://").path_join(path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err: Error = img.save_png(path)
	print("[style_lab] saved %s (%dx%d) err=%d" % [path, img.get_width(), img.get_height(), err])
	get_tree().quit(0 if err == OK else 1)
