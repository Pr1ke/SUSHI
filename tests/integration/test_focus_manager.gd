extends GutTest
## The FocusManager node driven through its inputs, headless: state changes and
## their signal, the throttled autosave request, watch mode, forced states, and
## that a headless run never touches the engine settings.

const FocusManagerScript := preload("res://src/app/focus_manager.gd")


func _make() -> FocusManagerScript:
	var manager: FocusManagerScript = FocusManagerScript.new()
	add_child_autofree(manager)
	watch_signals(manager)
	return manager


func test_headless_starts_active_and_leaves_the_engine_alone() -> void:
	var max_fps: int = Engine.max_fps
	var manager: FocusManagerScript = _make()
	assert_false(manager.engine_control)
	assert_eq(manager.state, FocusPolicy.State.ACTIVE)
	manager.set_focused(false)
	manager.set_minimized(true)
	assert_eq(manager.state, FocusPolicy.State.MINIMIZED)
	assert_eq(Engine.max_fps, max_fps, "headless never caps the frame rate")
	assert_true(RenderingServer.render_loop_enabled, "headless never stops the render loop")


func test_losing_focus_goes_unfocused_and_requests_an_autosave() -> void:
	var manager: FocusManagerScript = _make()
	manager.set_focused(false)
	assert_eq(manager.state, FocusPolicy.State.UNFOCUSED)
	assert_true(manager.is_background())
	assert_signal_emitted_with_parameters(manager, "state_changed", [FocusPolicy.State.UNFOCUSED, FocusPolicy.State.ACTIVE])
	assert_signal_emitted_with_parameters(manager, "autosave_requested", [FocusManagerScript.REASON_FOCUS_LOST])


func test_minimizing_right_after_the_focus_loss_saves_only_once() -> void:
	var manager: FocusManagerScript = _make()
	manager.set_focused(false)
	manager.set_minimized(true)
	assert_eq(manager.state, FocusPolicy.State.MINIMIZED)
	assert_false(manager.is_rendering())
	assert_signal_emit_count(manager, "state_changed", 2)
	assert_signal_emit_count(manager, "autosave_requested", 1, "throttled to once per 60 s")


func test_minimizing_while_focused_requests_an_autosave_too() -> void:
	var manager: FocusManagerScript = _make()
	manager.set_minimized(true)
	assert_eq(manager.state, FocusPolicy.State.MINIMIZED)
	assert_signal_emitted_with_parameters(manager, "autosave_requested", [FocusManagerScript.REASON_MINIMIZED])


func test_coming_back_returns_to_active_without_another_save() -> void:
	var manager: FocusManagerScript = _make()
	manager.set_focused(false)
	manager.set_minimized(true)
	manager.set_minimized(false)
	assert_eq(manager.state, FocusPolicy.State.UNFOCUSED, "restored but not yet clicked")
	manager.set_focused(true)
	assert_eq(manager.state, FocusPolicy.State.ACTIVE)
	assert_true(manager.is_rendering())
	assert_signal_emit_count(manager, "state_changed", 4)
	assert_signal_emit_count(manager, "autosave_requested", 1)


func test_repeated_inputs_change_nothing() -> void:
	var manager: FocusManagerScript = _make()
	manager.set_focused(true)
	manager.set_minimized(false)
	assert_signal_not_emitted(manager, "state_changed")
	assert_signal_not_emitted(manager, "autosave_requested")


func test_watch_mode_wins_over_focus_but_not_over_minimized() -> void:
	var manager: FocusManagerScript = _make()
	manager.set_watch_mode(true)
	assert_eq(manager.state, FocusPolicy.State.WATCH)
	manager.set_focused(false)
	assert_eq(manager.state, FocusPolicy.State.WATCH, "the watch window usually sits unfocused next to a movie")
	manager.set_minimized(true)
	assert_eq(manager.state, FocusPolicy.State.MINIMIZED)
	manager.set_minimized(false)
	manager.set_watch_mode(false)
	assert_eq(manager.state, FocusPolicy.State.UNFOCUSED)
	assert_false(manager.is_watch_mode())


func test_a_forced_state_holds_until_cleared() -> void:
	var manager: FocusManagerScript = _make()
	manager.force_state(FocusPolicy.State.UNFOCUSED)
	assert_eq(manager.state, FocusPolicy.State.UNFOCUSED)
	manager.set_focused(false)
	manager.set_focused(true)
	assert_eq(manager.state, FocusPolicy.State.UNFOCUSED, "real focus changes don't override a forced state")
	manager.clear_forced_state()
	assert_eq(manager.state, FocusPolicy.State.ACTIVE)
	assert_signal_emit_count(manager, "autosave_requested", 1, "autosave still follows real focus")


func test_request_attention_is_a_no_op_headless() -> void:
	var manager: FocusManagerScript = _make()
	manager.set_focused(false)
	manager.request_attention()
	assert_true(manager.seconds_in_state() >= 0.0)
	pass_test("no crash without a window")
