extends Node
## Autoload [code]FocusManager[/code]: switches the game between the focus states
## of TECH §6 (ACTIVE, UNFOCUSED, MINIMIZED, and a WATCH stub) and applies each
## state's frame cap, render-loop switch and sim tick budget. The rules
## themselves live in [FocusPolicy], which is pure and unit-tested.
##
## [codeblock]
## FocusManager.state                       # FocusPolicy.State.ACTIVE, ...
## FocusManager.state_changed.connect(_on_focus_state)  # (new_state, old_state)
## FocusManager.autosave_requested.connect(SaveManager.autosave)  # (reason)
## FocusManager.is_rendering()              # false while minimized: skip cosmetic work
## FocusManager.request_attention()         # flash the taskbar (critical alerts)
## FocusManager.policy.unfocused_fps = 30   # settings, then call reapply()
## [/codeblock]
##
## Inputs: [constant Node.NOTIFICATION_APPLICATION_FOCUS_IN] and
## [constant Node.NOTIFICATION_APPLICATION_FOCUS_OUT] for focus (TECH §6), and a
## per-frame poll of [method DisplayServer.window_get_mode] for minimizing (no
## notification exists for it). A per-frame poll of
## [method DisplayServer.window_is_focused] backs the notifications up.
##
## In a headless run (tests, balance runs) it never touches the engine and stays
## ACTIVE; tests drive it through [method set_focused] and [method set_minimized].
##
## Debug: [code]--bg-probe=<seconds> --bg-mode=<mode>[/code] adds the background
## runtime probe (see [code]src/debug/bg_probe.gd[/code] and
## [code]tools/bg_probe.ps1[/code]).
## No [code]class_name[/code]: it would clash with the autoload name.

## Emitted after the state changed and its settings were applied.
signal state_changed(new_state: FocusPolicy.State, old_state: FocusPolicy.State)
## Emitted when the window loses focus or is minimized, at most once per
## [member AutosaveThrottle.min_interval_sec] (60 s). [param reason] is
## [constant REASON_FOCUS_LOST] or [constant REASON_MINIMIZED]. The save
## system connects its autosave to it.
signal autosave_requested(reason: String)

## [signal autosave_requested] reason when another window took focus.
const REASON_FOCUS_LOST: String = "focus_lost"
## [signal autosave_requested] reason when the window was minimized.
const REASON_MINIMIZED: String = "minimized"
## Debug node added by [code]--bg-probe=<seconds>[/code].
const BG_PROBE_PATH: String = "res://src/debug/bg_probe.gd"

## Per-state settings. Change them, then call [method reapply].
var policy: FocusPolicy = FocusPolicy.new()
## Limits [signal autosave_requested] to once per 60 s.
var autosave_throttle: AutosaveThrottle = AutosaveThrottle.new()
## The current state. Read only; it changes through the inputs.
var state: FocusPolicy.State = FocusPolicy.State.ACTIVE
## True when it drives [member Engine.max_fps], the render loop and the sim's
## tick budget. False in headless runs and in tests.
var engine_control: bool = false

var _focused: bool = true
var _minimized: bool = false
var _watch: bool = false
var _has_forced_state: bool = false
var _forced_state: FocusPolicy.State = FocusPolicy.State.ACTIVE
var _state_since_usec: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Before SimDriver (-1000), so a new tick budget applies to this frame's ticks.
	process_priority = -1001
	_state_since_usec = Time.get_ticks_usec()
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	engine_control = true
	policy.active_fps = Engine.max_fps
	_focused = DisplayServer.window_is_focused()
	_minimized = _window_minimized()
	_refresh("startup", true)
	_apply_debug_args(OS.get_cmdline_user_args())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		set_focused(true, "focus_in")
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		set_focused(false, "focus_out")


func _process(_delta: float) -> void:
	var minimized: bool = _window_minimized()
	if minimized != _minimized:
		set_minimized(minimized, "mode_poll")
	var focused: bool = DisplayServer.window_is_focused()
	if focused != _focused:
		set_focused(focused, "focus_poll")


## Reports whether the game window has focus. [param source] names the input
## in the log. Losing focus requests an autosave (throttled).
func set_focused(focused: bool, source: String = "api") -> void:
	if focused == _focused:
		return
	_focused = focused
	if not focused:
		_request_autosave(REASON_FOCUS_LOST)
	_refresh(source)


## Reports whether the game window is minimized. Minimizing requests an
## autosave (throttled, so it usually merges with the focus loss before it).
func set_minimized(minimized: bool, source: String = "api") -> void:
	if minimized == _minimized:
		return
	_minimized = minimized
	if minimized:
		_request_autosave(REASON_MINIMIZED)
	_refresh(source)


## Turns the WATCH stub on or off (TECH §6; the real watch mode is M4).
func set_watch_mode(enabled: bool) -> void:
	if enabled == _watch:
		return
	_watch = enabled
	_refresh("watch_on" if enabled else "watch_off")


## True while watch mode is on (even when minimized hides it).
func is_watch_mode() -> bool:
	return _watch


## True when the window has focus.
func is_focused() -> bool:
	return _focused


## True when the window is minimized.
func is_minimized() -> bool:
	return _minimized


## Debug: pins [param forced] regardless of focus (the background probe uses it
## for its ACTIVE baseline). Autosave requests still follow the real focus.
func force_state(forced: FocusPolicy.State) -> void:
	_has_forced_state = true
	_forced_state = forced
	_refresh("forced")


## Debug: undoes [method force_state].
func clear_forced_state() -> void:
	if not _has_forced_state:
		return
	_has_forced_state = false
	_refresh("unforced")


## Re-applies the current state's settings, for example after a settings change
## to [member policy].
func reapply() -> void:
	_refresh("reapply", true)


## False while nothing is drawn (MINIMIZED). Views can skip purely cosmetic
## per-frame work then; they must still consume sim events.
func is_rendering() -> bool:
	return FocusPolicy.renders(state)


## True while the player is not looking (UNFOCUSED or MINIMIZED).
func is_background() -> bool:
	return FocusPolicy.is_background(state)


## Real seconds spent in the current state so far.
func seconds_in_state() -> float:
	return float(Time.get_ticks_usec() - _state_since_usec) / 1000000.0


## Flashes the taskbar button for a critical alert (TECH §6). Does nothing while
## ACTIVE or headless.
func request_attention() -> void:
	if engine_control and state != FocusPolicy.State.ACTIVE:
		DisplayServer.window_request_attention()


func _refresh(reason: String, always_apply: bool = false) -> void:
	var next: FocusPolicy.State = _forced_state if _has_forced_state \
			else FocusPolicy.decide(_focused, _minimized, _watch)
	if next == state and not always_apply:
		return
	var old: FocusPolicy.State = state
	if next != state:
		state = next
		_state_since_usec = Time.get_ticks_usec()
	_apply()
	print("[focus] %s -> %s (%s) at %.3f s: fps cap %d, render %s, ticks/frame %d, backlog %.0f" % [
			FocusPolicy.state_name(old), FocusPolicy.state_name(state), reason,
			float(Time.get_ticks_usec()) / 1000000.0, policy.fps_cap(state),
			"on" if FocusPolicy.renders(state) else "off",
			policy.max_ticks_per_frame(state), policy.max_backlog_ticks(state)])
	if old != state:
		state_changed.emit(state, old)


func _apply() -> void:
	if not engine_control:
		return
	Engine.max_fps = policy.fps_cap(state)
	RenderingServer.render_loop_enabled = FocusPolicy.renders(state)
	var stepper: TickAccumulator = SimDriver.stepper
	stepper.max_ticks_per_frame = policy.max_ticks_per_frame(state)
	stepper.max_backlog_ticks = policy.max_backlog_ticks(state)


func _request_autosave(reason: String) -> void:
	if autosave_throttle.try_fire(float(Time.get_ticks_msec()) / 1000.0):
		print("[focus] autosave requested (%s)" % reason)
		autosave_requested.emit(reason)


func _window_minimized() -> bool:
	return DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED


func _apply_debug_args(args: PackedStringArray) -> void:
	var seconds: String = UserArgs.get_value("bg-probe", "", args)
	if seconds.is_empty():
		return
	# Loaded by path: the probe reads this autoload, so a static reference from
	# here would make the two scripts depend on each other.
	var probe_script: GDScript = load(BG_PROBE_PATH) as GDScript
	var probe: Node = probe_script.new()
	probe.set(&"duration_sec", seconds.to_float())
	probe.set(&"mode", UserArgs.get_value("bg-mode", "minimized", args))
	add_child(probe)
