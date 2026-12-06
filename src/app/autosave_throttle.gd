class_name AutosaveThrottle
extends RefCounted
## Lets a focus-loss autosave through at most once per [member min_interval_sec]
## (TECH §6: "autosave when focus is lost, debounced to 60 s"). The first request
## fires at once, so the save happens right when the player looks away; requests
## inside the interval after it are dropped, not queued.
##
## Pure: the caller passes the time, so tests need no clock.
## [codeblock]
## if throttle.try_fire(Time.get_ticks_msec() / 1000.0):
##     autosave_requested.emit("focus_lost")
## [/codeblock]

## Least real seconds between two requests that fire.
var min_interval_sec: float = 60.0

var _has_fired: bool = false
var _last_fire_sec: float = 0.0


## Returns true, and remembers [param now_sec], when a request at
## [param now_sec] (any monotonic seconds) may fire.
func try_fire(now_sec: float) -> bool:
	if _has_fired and now_sec - _last_fire_sec < min_interval_sec:
		return false
	_has_fired = true
	_last_fire_sec = now_sec
	return true


## Seconds until a request would fire again (0 when it would fire now).
func seconds_until_ready(now_sec: float) -> float:
	if not _has_fired:
		return 0.0
	return maxf(min_interval_sec - (now_sec - _last_fire_sec), 0.0)


## Forgets the last request (for example after a manual save).
func reset() -> void:
	_has_fired = false
	_last_fire_sec = 0.0
