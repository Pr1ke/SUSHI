extends GutTest
## Every default binding from GDD §16 exists as an InputMap action, and a real
## key or mouse event triggers it. Godot 4.7 tags real events with device 16
## (keyboard) or 32 (mouse); the project's actions use -1 (all devices).


func _key(physical: Key, ctrl: bool = false) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.device = InputEvent.DEVICE_ID_KEYBOARD
	ev.physical_keycode = physical
	ev.keycode = physical   # a QWERTY layout: label and position agree
	ev.ctrl_pressed = ctrl
	ev.pressed = true
	return ev


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.device = InputEvent.DEVICE_ID_MOUSE
	ev.button_index = button
	ev.pressed = true
	return ev


func _assert_triggers(action: String, events: Array[InputEvent]) -> void:
	assert_true(InputMap.has_action(action), "action %s exists" % action)
	if not InputMap.has_action(action):
		return
	for ev: InputEvent in events:
		assert_true(InputMap.event_is_action(ev, action), "%s triggers %s" % [ev.as_text(), action])


func test_camera_bindings() -> void:
	_assert_triggers("cam_pan_up", [_key(KEY_W), _key(KEY_UP)])
	_assert_triggers("cam_pan_down", [_key(KEY_S), _key(KEY_DOWN)])
	_assert_triggers("cam_pan_left", [_key(KEY_A), _key(KEY_LEFT)])
	_assert_triggers("cam_pan_right", [_key(KEY_D), _key(KEY_RIGHT)])
	_assert_triggers("cam_pan_drag", [_mouse(MOUSE_BUTTON_MIDDLE)])
	_assert_triggers("cam_zoom_in", [_mouse(MOUSE_BUTTON_WHEEL_UP)])
	_assert_triggers("cam_zoom_out", [_mouse(MOUSE_BUTTON_WHEEL_DOWN)])
	_assert_triggers("cam_rotate_ccw", [_key(KEY_Q)])
	_assert_triggers("cam_rotate_cw", [_key(KEY_E)])


func test_speed_bindings() -> void:
	_assert_triggers("speed_pause", [_key(KEY_SPACE)])
	_assert_triggers("speed_1x", [_key(KEY_1)])
	_assert_triggers("speed_2x", [_key(KEY_2)])
	_assert_triggers("speed_4x", [_key(KEY_3)])


func test_tool_bindings() -> void:
	_assert_triggers("build_menu", [_key(KEY_B)])
	_assert_triggers("place_primary", [_mouse(MOUSE_BUTTON_LEFT)])
	_assert_triggers("place_rotate", [_key(KEY_R)])
	_assert_triggers("place_keep_tool", [_key(KEY_SHIFT)])
	_assert_triggers("place_cancel", [_mouse(MOUSE_BUTTON_RIGHT), _key(KEY_ESCAPE)])
	_assert_triggers("remove_tool", [_key(KEY_X)])
	_assert_triggers("overlay_cycle", [_key(KEY_TAB)])
	_assert_triggers("watch_mode", [_key(KEY_F)])
	_assert_triggers("map_switch", [_key(KEY_M)])
	_assert_triggers("area_copy", [_key(KEY_C, true)])
	_assert_triggers("area_paste", [_key(KEY_V, true)])


func test_copy_and_paste_need_ctrl() -> void:
	assert_false(InputMap.event_is_action(_key(KEY_C), "area_copy"))
	assert_false(InputMap.event_is_action(_key(KEY_V), "area_paste"))


func test_no_two_game_actions_share_a_plain_key() -> void:
	var seen: Dictionary[String, String] = {}
	for action: StringName in InputMap.get_actions():
		if String(action).begins_with("ui_"):
			continue
		for ev: InputEvent in InputMap.action_get_events(action):
			var text: String = ev.as_text()
			assert_false(seen.has(text), "%s is bound to both %s and %s" % [text, seen.get(text, ""), action])
			seen[text] = String(action)
