class_name TickAccumulator
extends RefCounted
## Turns real frame time into a whole number of sim ticks (TECH §3.6). Pure
## maths, no engine time: [SimDriver] feeds it each frame's delta.
##
## [codeblock]
## var n: int = acc.advance(delta, 4.0)   # ticks to run this frame (0..max_ticks_per_frame)
## for i: int in n:
##     world.step()
## var alpha: float = acc.alpha()         # 0..1 between the last two ticks, for interpolation
## [/codeblock]
## Speed raises the number of ticks, never the tick size. At most
## [member max_ticks_per_frame] ticks run per frame. Time beyond that is carried
## as a backlog of at most [member max_backlog_ticks] (so a single hitch is caught
## up over the next frames); anything past the backlog is dropped. Dropping
## lowers the effective speed instead of letting the sim spiral, and raises
## [member sim_behind].
## Debug speeds above [constant REFERENCE_SPEED] (the console allows up to 64×,
## TECH §10) scale the cap and the backlog by speed / [constant REFERENCE_SPEED],
## so they are not throttled by a cap sized for player speeds.

## Default cap on ticks per frame (TECH §3.6).
const DEFAULT_MAX_TICKS_PER_FRAME: int = 8
## Fastest player speed. The cap and backlog are sized for it; faster (debug)
## speeds scale both up.
const REFERENCE_SPEED: float = 4.0

## Ticks per real second at 1×.
var ticks_per_second: float = float(GameClock.TICKS_PER_REAL_SECOND)
## Cap on ticks run in one frame. FocusManager may raise it (TECH §6).
var max_ticks_per_frame: int = DEFAULT_MAX_TICKS_PER_FRAME
## Most ticks of backlog kept for later frames before time is dropped.
var max_backlog_ticks: float = float(DEFAULT_MAX_TICKS_PER_FRAME)
## True when the last [method advance] had to drop time.
var sim_behind: bool = false
## Ticks dropped by the last [method advance] (0 when not behind).
var dropped_last: float = 0.0
## Ticks dropped since creation or [method reset].
var dropped_total: float = 0.0
## Ticks returned by [method advance] since creation or [method reset].
var ticks_total: int = 0

## Owed ticks, including the fraction of the next one.
var _pending: float = 0.0


## Adds [param real_delta] seconds at [param speed]× and returns how many ticks
## to run now. A speed of 0 (paused) returns 0 and keeps [method alpha] frozen.
func advance(real_delta: float, speed: float) -> int:
	dropped_last = 0.0
	if real_delta > 0.0 and speed > 0.0:
		_pending += real_delta * ticks_per_second * speed
	var scale: float = maxf(speed / REFERENCE_SPEED, 1.0)
	var n: int = mini(floori(_pending), ceili(max_ticks_per_frame * scale))
	_pending -= n
	var limit: float = max_backlog_ticks * scale + 1.0
	if _pending > limit:
		dropped_last = _pending - limit
		dropped_total += dropped_last
		_pending = limit
	sim_behind = dropped_last > 0.0
	ticks_total += n
	return n


## How far the sim is between its last tick and the next one, 0..1. Views lerp
## [code]prev → curr[/code] by it. 1 while a backlog is pending.
func alpha() -> float:
	return clampf(_pending, 0.0, 1.0)


## Ticks owed beyond the current fraction (0 when the sim keeps up).
func backlog() -> float:
	return maxf(_pending - 1.0, 0.0)


## Forgets owed time and counters (for example after loading another world).
func reset() -> void:
	_pending = 0.0
	sim_behind = false
	dropped_last = 0.0
	dropped_total = 0.0
	ticks_total = 0
