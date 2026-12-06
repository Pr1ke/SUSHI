class_name BgProbe
extends Node
## Debug measurement for the background runtime (M0-07, TECH §6 "Measured").
## It holds the game in one focus state for [member duration_sec] wall seconds
## and logs game-time drift against wall time, frames processed and frames
## drawn. Then it brings the window back and measures how long full fps takes
## to return.
##
## [code]FocusManager[/code] adds it for [code]--bg-probe=<seconds> --bg-mode=<mode>[/code].
## The sim runs at the current speed (1× unless [code]--sim-speed[/code] says otherwise).
## Modes:
## - [code]active[/code]: pins ACTIVE with [code]FocusManager.force_state[/code] (the baseline).
## - [code]minimized[/code]: minimizes its own window through [DisplayServer].
## - [code]forced-unfocused[/code]: pins UNFOCUSED (the 20 fps policy) without a real
##   focus change, for machines where nothing else can take focus (a locked screen).
## - [code]unfocused[/code], [code]covered[/code]: wait until another window takes
##   focus. [code]tools/bg_probe.ps1[/code] opens one beside the game window, or
##   over it for [code]covered[/code], and samples CPU and GPU use meanwhile.
##
## Every log line starts with [code][bg-probe][/code]: [code]MEASURE start[/code],
## a progress line per minute, [code]RESULT[/code] and [code]RESTORE[/code]. They
## carry [code]unix=<seconds>[/code] stamps so the harness can line its samples up
## with the measured window. Exit code: 0 when the drift is within
## [member tolerance], 1 when it isn't, 2 when the probe couldn't run.

enum Phase { WARMUP, WAIT_STATE, MEASURE, RESTORE, DONE }

## Accepted values of [member mode].
const MODES: PackedStringArray = ["active", "unfocused", "covered", "minimized", "forced-unfocused"]

## Wall-clock seconds to measure.
var duration_sec: float = 600.0
## One of [constant MODES].
var mode: String = "minimized"
## Seconds to let the window settle before entering the state.
var warmup_sec: float = 3.0
## Most seconds to wait for the expected state (another window taking focus).
var wait_state_timeout_sec: float = 120.0
## Most seconds to wait for focus to come back after the measurement.
var restore_timeout_sec: float = 30.0
## Seconds of drawn frames recorded after focus came back.
var restore_observe_sec: float = 2.0
## Fraction of the target fps that counts as "full fps" again.
var full_fps_fraction: float = 0.9
## Sliding window, in seconds, over which "full fps" is judged.
var full_fps_window_sec: float = 0.25
## Seconds between progress lines.
var progress_every_sec: float = 60.0
## Allowed relative game-time drift.
var tolerance: float = 0.01

var _phase: Phase = Phase.WARMUP
var _phase_usec: int = 0
var _exit_code: int = 0
var _speed: float = 1.0

var _start_usec: int = 0
var _start_tick: int = 0
var _start_process_frames: int = 0
var _start_drawn: int = 0
var _start_dropped: float = 0.0
var _last_usec: int = 0
var _max_gap_usec: int = 0
var _state_usec: PackedInt64Array = [0, 0, 0, 0]
var _transitions: int = 0
var _saw_focus_loss: bool = false
var _next_progress_usec: int = 0
var _progress_usec: int = 0
var _progress_process_frames: int = 0
var _progress_drawn: int = 0

var _restore_usec: int = 0
var _active_usec: int = -1
var _last_drawn: int = 0
var _drawn_usec: PackedInt64Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# After SimDriver (-1000): this frame's ticks have already run.
	process_priority = 1000
	if not MODES.has(mode) or duration_sec <= 0.0:
		_fail("bad arguments: mode '%s', duration %.1f s (modes: %s)" % [mode, duration_sec, ", ".join(MODES)])
		return
	if DisplayServer.get_name() == "headless":
		_fail("needs a real window, not --headless")
		return
	_speed = SimDriver.effective_speed()
	if _speed <= 0.0:
		_fail("the sim is paused")
		return
	FocusManager.state_changed.connect(_on_state_changed)
	if mode == "active":
		FocusManager.force_state(FocusPolicy.State.ACTIVE)
	elif mode == "forced-unfocused":
		FocusManager.force_state(FocusPolicy.State.UNFOCUSED)
	print("[bg-probe] mode=%s duration=%.0f s speed=%.2fx pid=%d refresh=%.1f Hz vsync=%d warm-up %.1f s" % [
			mode, duration_sec, _speed, OS.get_process_id(), DisplayServer.screen_get_refresh_rate(),
			DisplayServer.window_get_vsync_mode(), warmup_sec])
	_enter(Phase.WARMUP)


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	match _phase:
		Phase.WARMUP:
			if _phase_seconds(now) >= warmup_sec:
				if mode == "minimized":
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
				else:
					print("[bg-probe] waiting for state %s" % FocusPolicy.state_name(_wanted_state()))
				_enter(Phase.WAIT_STATE)
		Phase.WAIT_STATE:
			if FocusManager.state == _wanted_state() and (_saw_focus_loss or not _needs_focus_loss()):
				_begin_measure(now)
			elif _phase_seconds(now) > wait_state_timeout_sec:
				_fail("state %s never came within %.0f s (still %s)" % [
						FocusPolicy.state_name(_wanted_state()), wait_state_timeout_sec,
						FocusPolicy.state_name(FocusManager.state)])
		Phase.MEASURE:
			_measure_frame(now)
		Phase.RESTORE:
			_restore_frame(now)


## unfocused and covered only count once the game was seen losing focus, so a
## window that never had focus can't pass as UNFOCUSED.
func _needs_focus_loss() -> bool:
	return mode == "unfocused" or mode == "covered"


func _wanted_state() -> FocusPolicy.State:
	match mode:
		"active":
			return FocusPolicy.State.ACTIVE
		"minimized":
			return FocusPolicy.State.MINIMIZED
	return FocusPolicy.State.UNFOCUSED


func _begin_measure(now: int) -> void:
	_start_usec = now
	_last_usec = now
	_start_tick = SimDriver.world.tick
	_start_process_frames = Engine.get_process_frames()
	_start_drawn = Engine.get_frames_drawn()
	_start_dropped = SimDriver.stepper.dropped_total
	_state_usec = [0, 0, 0, 0]
	_transitions = 0
	_progress_usec = now
	_progress_process_frames = _start_process_frames
	_progress_drawn = _start_drawn
	_next_progress_usec = now + _usec(progress_every_sec)
	print("[bg-probe] MEASURE start unix=%.3f state=%s max_fps=%d render=%s ticks/frame=%d backlog=%.0f" % [
			Time.get_unix_time_from_system(), FocusPolicy.state_name(FocusManager.state), Engine.max_fps,
			RenderingServer.render_loop_enabled, SimDriver.stepper.max_ticks_per_frame,
			SimDriver.stepper.max_backlog_ticks])
	_enter(Phase.MEASURE)


func _measure_frame(now: int) -> void:
	var gap: int = now - _last_usec
	_max_gap_usec = maxi(_max_gap_usec, gap)
	var state_index: int = FocusManager.state
	_state_usec[state_index] += gap
	_last_usec = now
	if now >= _next_progress_usec:
		_print_progress(now)
	if float(now - _start_usec) / 1000000.0 >= duration_sec:
		_end_measure(now)


func _print_progress(now: int) -> void:
	var span: float = maxf(float(now - _progress_usec) / 1000000.0, 0.001)
	var process_frames: int = Engine.get_process_frames()
	var drawn: int = Engine.get_frames_drawn()
	print("[bg-probe] t=%.0f s unix=%.3f state=%s ticks=%d drift=%+.4f%% process_fps=%.1f drawn_fps=%.1f max_gap=%.0f ms" % [
			float(now - _start_usec) / 1000000.0, Time.get_unix_time_from_system(),
			FocusPolicy.state_name(FocusManager.state), SimDriver.world.tick - _start_tick, _drift(now) * 100.0,
			float(process_frames - _progress_process_frames) / span, float(drawn - _progress_drawn) / span,
			float(_max_gap_usec) / 1000.0])
	_progress_usec = now
	_progress_process_frames = process_frames
	_progress_drawn = drawn
	_next_progress_usec += _usec(progress_every_sec)


func _drift(now: int) -> float:
	var expected: float = _expected_ticks(now)
	return (float(SimDriver.world.tick - _start_tick) - expected) / expected if expected > 0.0 else 0.0


func _expected_ticks(now: int) -> float:
	return float(now - _start_usec) / 1000000.0 * float(GameClock.TICKS_PER_REAL_SECOND) * _speed


func _end_measure(now: int) -> void:
	var wall: float = float(now - _start_usec) / 1000000.0
	var ticks: int = SimDriver.world.tick - _start_tick
	var drift: float = _drift(now)
	var process_frames: int = Engine.get_process_frames() - _start_process_frames
	var drawn: int = Engine.get_frames_drawn() - _start_drawn
	var ok: bool = absf(drift) <= tolerance
	_exit_code = 0 if ok else 1
	var states: PackedStringArray = []
	for i: int in _state_usec.size():
		states.append("%s=%.1f" % [FocusPolicy.STATE_NAMES[i], float(_state_usec[i]) / 1000000.0])
	print(("[bg-probe] RESULT mode=%s unix=%.3f wall=%.3f ticks=%d expected=%.1f drift=%+.4f%% " +
			"process_frames=%d process_fps=%.2f frames_drawn=%d drawn_fps=%.2f max_gap_ms=%.0f " +
			"dropped_ticks=%.1f transitions=%d time_in %s -> %s") % [
			mode, Time.get_unix_time_from_system(), wall, ticks, _expected_ticks(now), drift * 100.0,
			process_frames, float(process_frames) / wall, drawn, float(drawn) / wall,
			float(_max_gap_usec) / 1000.0, SimDriver.stepper.dropped_total - _start_dropped, _transitions,
			" ".join(states), "PASS" if ok else "FAIL"])
	if mode == "active":
		_finish()
		return
	_restore_usec = now
	if mode == "minimized":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	FocusManager.clear_forced_state()
	DisplayServer.window_move_to_foreground()
	print("[bg-probe] RESTORE requested unix=%.3f (state %s)" % [
			Time.get_unix_time_from_system(), FocusPolicy.state_name(FocusManager.state)])
	_enter(Phase.RESTORE)


func _restore_frame(now: int) -> void:
	if _active_usec < 0:
		if FocusManager.state == FocusPolicy.State.ACTIVE:
			_active_usec = now
			_last_drawn = Engine.get_frames_drawn()
			print("[bg-probe] focus back %.3f s after the restore request, unix=%.3f" % [
					float(now - _restore_usec) / 1000000.0, Time.get_unix_time_from_system()])
		elif _phase_seconds(now) > restore_timeout_sec:
			print("[bg-probe] RESTORE focus did not come back within %.0f s (state %s)" % [
					restore_timeout_sec, FocusPolicy.state_name(FocusManager.state)])
			_finish()
		return
	var drawn: int = Engine.get_frames_drawn()
	for _i: int in drawn - _last_drawn:
		_drawn_usec.append(now)
	_last_drawn = drawn
	if float(now - _active_usec) / 1000000.0 >= restore_observe_sec:
		_report_restore()
		_finish()


func _report_restore() -> void:
	var target: float = _target_fps()
	var window: int = _usec(full_fps_window_sec)
	var needed: float = full_fps_fraction * target * full_fps_window_sec
	var full_at: int = -1
	var first: int = 0
	for last: int in _drawn_usec.size():
		while _drawn_usec[last] - _drawn_usec[first] > window:
			first += 1
		if _drawn_usec[last] - _active_usec >= window and float(last - first + 1) >= needed:
			full_at = _drawn_usec[last]
			break
	var first_second: int = 0
	for t: int in _drawn_usec:
		if t - _active_usec <= 1000000:
			first_second += 1
	var ok: bool = full_at >= 0 and full_at - _active_usec <= 1000000
	print("[bg-probe] RESTORE full_fps_after=%s target_fps=%.1f fps_first_second=%d fps_after=%.1f -> %s" % [
			"%.3f s" % (float(full_at - _active_usec) / 1000000.0) if full_at >= 0 else "never",
			target, first_second,
			float(_drawn_usec.size()) / restore_observe_sec, "PASS" if ok else "FAIL"])


## Frame rate that counts as full in ACTIVE: the ACTIVE cap if one is set,
## otherwise the monitor's refresh rate (v-sync), otherwise 60.
func _target_fps() -> float:
	if Engine.max_fps > 0:
		return float(Engine.max_fps)
	var refresh: float = DisplayServer.screen_get_refresh_rate()
	var vsync: bool = DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
	return refresh if vsync and refresh > 0.0 else 60.0


func _on_state_changed(new_state: FocusPolicy.State, old_state: FocusPolicy.State) -> void:
	if _phase == Phase.WAIT_STATE and old_state == FocusPolicy.State.ACTIVE \
			and new_state == FocusPolicy.State.UNFOCUSED:
		_saw_focus_loss = true
	if _phase == Phase.MEASURE:
		_transitions += 1
	print("[bg-probe] state %s -> %s unix=%.3f phase=%d" % [FocusPolicy.state_name(old_state),
			FocusPolicy.state_name(new_state), Time.get_unix_time_from_system(), _phase])


func _enter(phase: Phase) -> void:
	_phase = phase
	_phase_usec = Time.get_ticks_usec()


func _phase_seconds(now: int) -> float:
	return float(now - _phase_usec) / 1000000.0


func _usec(seconds: float) -> int:
	return roundi(seconds * 1000000.0)


func _fail(reason: String) -> void:
	print("[bg-probe] ERROR %s" % reason)
	_exit_code = 2
	_finish()


func _finish() -> void:
	_phase = Phase.DONE
	set_process(false)
	print("[bg-probe] done, exit code %d" % _exit_code)
	get_tree().quit(_exit_code)
