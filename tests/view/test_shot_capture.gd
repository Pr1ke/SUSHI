extends GutTest
## M0-10: the ShotCapture autoload's argument helpers and its focus pin (a
## screenshot must render at full rate even when another window has focus).

const ShotCaptureScript := preload("res://src/debug/shot_capture.gd")


func after_each() -> void:
	var focus: Node = get_node(^"/root/FocusManager")
	focus.call(&"clear_forced_state")
	focus.call(&"set_focused", true)


func _state(focus: Node) -> int:
	var s: int = focus.get(&"state")
	return s


func test_parse_size() -> void:
	assert_eq(ShotCaptureScript.parse_size("1920x1080"), Vector2i(1920, 1080))
	assert_eq(ShotCaptureScript.parse_size("1280X720"), Vector2i(1280, 720))
	for bad: String in ["", "1920", "1920x", "x1080", "0x1080", "big"]:
		assert_eq(ShotCaptureScript.parse_size(bad), Vector2i.ZERO, bad)


func test_frame_paths_for_one_shot_and_a_sequence() -> void:
	assert_eq(ShotCaptureScript.frame_paths("C:/o/a_b.png", 1), PackedStringArray(["C:/o/a_b.png"]))
	assert_eq(ShotCaptureScript.frame_paths("C:/o/a_b.png", 3),
			PackedStringArray(["C:/o/a_b_f0.png", "C:/o/a_b_f1.png", "C:/o/a_b_f2.png"]))


func test_capture_pins_the_focus_state_to_active() -> void:
	var focus: Node = get_node(^"/root/FocusManager")
	var shot: Node = get_node(^"/root/ShotCapture")
	focus.call(&"set_focused", false)
	assert_eq(_state(focus), FocusPolicy.State.UNFOCUSED, "another window has focus")
	shot.call(&"_pin_focus_state")
	assert_eq(_state(focus), FocusPolicy.State.ACTIVE, "pinned for the capture")
	focus.call(&"set_minimized", true)
	assert_eq(_state(focus), FocusPolicy.State.ACTIVE, "still pinned")
	focus.call(&"set_minimized", false)
	shot.call(&"_unpin_focus_state")
	assert_eq(_state(focus), FocusPolicy.State.UNFOCUSED, "back to the real state after")
