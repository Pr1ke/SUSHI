extends GutTest
## Input wiring of the view shell: real InputEvents pushed through a viewport
## reach IsoCamera (rotate, zoom, drag, keyboard pan) and TileCursor (hover,
## ghost toggle, rotate, validity tint).

const VIEWPORT: Vector2i = Vector2i(1600, 900)
const FOCUS_XZ: Vector2 = Vector2(20.5, 20.5)


## A 40 × 40 map: land, with a strip of sea along x < 10.
class StripTerrain:
	extends TerrainSource

	func get_size() -> Vector2i:
		return Vector2i(40, 40)

	func get_terrain(x: int, _y: int) -> int:
		return TerrainSource.Kind.SEA if x < 10 else TerrainSource.Kind.LAND


var _viewport: SubViewport = null
var _cam: IsoCamera = null
var _cursor: TileCursor = null
var _terrain: StripTerrain = null


func before_each() -> void:
	_viewport = SubViewport.new()
	_viewport.size = VIEWPORT
	add_child_autofree(_viewport)
	_cam = IsoCamera.new()
	_viewport.add_child(_cam)
	_cam.snap_to(FOCUS_XZ, 0, IsoCamera.DEFAULT_SIZE)
	_terrain = StripTerrain.new()
	_cursor = TileCursor.new()
	_cursor.camera = _cam
	_cursor.terrain = _terrain
	_cursor.fixed_screen_pos = Vector2(VIEWPORT) * 0.5
	_viewport.add_child(_cursor)


func after_each() -> void:
	for action: String in ["cam_pan_left", "cam_pan_right", "cam_pan_up", "cam_pan_down"]:
		Input.action_release(action)


func _press(ev: InputEvent) -> void:
	_viewport.push_input(ev)


func _key(physical: Key, pressed: bool = true) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.device = InputEvent.DEVICE_ID_KEYBOARD
	ev.physical_keycode = physical
	ev.keycode = physical
	ev.pressed = pressed
	return ev


func _button(button: MouseButton, pressed: bool, pos: Vector2) -> InputEventMouseButton:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.device = InputEvent.DEVICE_ID_MOUSE
	ev.button_index = button
	ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	return ev


func test_q_and_e_rotate_the_camera() -> void:
	_press(_key(KEY_E))
	assert_eq(_cam.get_yaw_step(), 3, "E orbits clockwise: one step back")
	_press(_key(KEY_E, false))
	_press(_key(KEY_Q))
	_press(_key(KEY_Q, false))
	_press(_key(KEY_Q))
	assert_eq(_cam.get_yaw_step(), 1)


func test_wheel_zooms_in_and_out() -> void:
	var centre: Vector2 = Vector2(VIEWPORT) * 0.5
	_press(_button(MOUSE_BUTTON_WHEEL_UP, true, centre))
	assert_almost_eq(_cam.target_size, 17.0, 1e-4, "one notch in: the next zoom level")
	_press(_button(MOUSE_BUTTON_WHEEL_DOWN, true, centre))
	_press(_button(MOUSE_BUTTON_WHEEL_DOWN, true, centre))
	assert_almost_eq(_cam.target_size, 28.0, 1e-4, "two notches out")


func test_fractional_wheel_notches_add_up_to_one_level() -> void:
	var centre: Vector2 = Vector2(VIEWPORT) * 0.5
	var half: InputEventMouseButton = _button(MOUSE_BUTTON_WHEEL_UP, true, centre)
	half.factor = 0.5
	_press(half)
	assert_almost_eq(_cam.target_size, IsoCamera.DEFAULT_SIZE, 1e-4, "half a notch: no step yet")
	_press(half)
	assert_almost_eq(_cam.target_size, 17.0, 1e-4, "two halves: one level")


func test_middle_drag_pans_only_while_held() -> void:
	var start: Vector3 = _cam.target_focus
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.relative = Vector2(120, 0)
	motion.position = Vector2(900, 450)
	_press(motion)
	assert_eq(_cam.target_focus, start, "no drag without the button")
	_press(_button(MOUSE_BUTTON_MIDDLE, true, Vector2(780, 450)))
	_press(motion)
	assert_ne(_cam.target_focus, start)
	var after_drag: Vector3 = _cam.target_focus
	_press(_button(MOUSE_BUTTON_MIDDLE, false, Vector2(900, 450)))
	_press(motion)
	assert_eq(_cam.target_focus, after_drag, "released: no more panning")


func test_keyboard_pan_moves_the_view_right() -> void:
	var start: Vector3 = _cam.target_focus
	Input.action_press("cam_pan_right")
	await wait_process_frames(5)
	Input.action_release("cam_pan_right")
	var moved: Vector3 = _cam.target_focus - start
	assert_gt(moved.dot(IsoMath.ground_right(_cam.yaw_deg)), 0.0, "D moves the view toward screen-right")


func test_cursor_hovers_the_tile_under_the_pick_point() -> void:
	await wait_process_frames(2)
	assert_true(_cursor.has_hover)
	assert_eq(_cursor.hover_tile, Vector2i(20, 20))
	_cursor.fixed_screen_pos = Vector2(-10, -10)
	await wait_process_frames(2)
	assert_false(_cursor.has_hover, "outside the viewport")


func test_build_key_toggles_the_ghost_and_r_turns_it() -> void:
	_press(_key(KEY_B))
	assert_true(_cursor.ghost_active)
	_press(_key(KEY_R))
	assert_eq(_cursor.ghost_rotation, 1)
	assert_eq(IsoMath.rotated_footprint(_cursor.ghost_footprint, _cursor.ghost_rotation), Vector2i(3, 2))
	_press(_key(KEY_ESCAPE))
	assert_false(_cursor.ghost_active)


func test_ghost_validity_follows_the_callback() -> void:
	_cursor.validity_check = func(origin: Vector2i, size: Vector2i) -> bool:
		for x: int in range(origin.x, origin.x + size.x):
			if _terrain.get_terrain(x, origin.y) != TerrainSource.Kind.LAND:
				return false
		return true
	_cursor.begin_placement(Vector2i(2, 3))
	await wait_process_frames(2)
	assert_true(_cursor.ghost_valid, "on land")
	_cam.snap_to(Vector2(9.5, 20.5), 0, IsoCamera.DEFAULT_SIZE)
	_cursor.fixed_screen_pos = Vector2(VIEWPORT) * 0.5
	await wait_process_frames(2)
	assert_eq(_cursor.hover_tile, Vector2i(9, 20))
	assert_false(_cursor.ghost_valid, "over the sea")
