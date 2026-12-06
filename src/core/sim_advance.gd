class_name SimAdvance
extends RefCounted
## Runs a world forward by a span of game time right away, without real-time
## pacing: the debug console's [code]ff <dur>[/code] (TECH §10) and anything else
## that has to jump ahead.
## [codeblock]
## var events: Array[SimEvent] = []
## var ticks: int = SimAdvance.run(world, 1440.0, true, events)   # one game day, coarse
## [/codeblock]
## [b]Coarse[/b] mode uses the fast-forward path (TECH §7): whole
## [constant COARSE_STEP_MINUTES] chunks go through [method SimWorld.fast_forward_step]
## (every system's [method SimSystem.fast_forward]); the remainder is stepped tick by
## tick. [b]Live[/b] mode steps every tick with [method SimWorld.step], exactly as
## real-time play would. Both leave the clock and [member SimWorld.tick] at the same
## place; they differ only in the systems' models (coarse is the aggregate one).
## Queued commands apply at the first step in both modes.

## Game minutes per coarse step (TECH §7: 30 game minutes = 250 ticks).
const COARSE_STEP_MINUTES: float = 30.0


## Advances [param world] by [param minutes] game minutes (rounded to whole ticks)
## and returns the number of ticks covered. Every step's events are appended to
## [param events_out], oldest first. [param coarse] picks the fast-forward path.
static func run(world: SimWorld, minutes: float, coarse: bool, events_out: Array[SimEvent]) -> int:
	var total: int = GameClock.ticks_from_minutes(minutes)
	if total <= 0:
		return 0
	var remaining: int = total
	if coarse:
		var chunk: int = GameClock.ticks_from_minutes(COARSE_STEP_MINUTES)
		while remaining >= chunk:
			world.fast_forward_step(COARSE_STEP_MINUTES)
			events_out.append_array(world.events.drain())
			remaining -= chunk
	for i: int in remaining:
		world.step()
		events_out.append_array(world.events.drain())
	return total


## Number of coarse steps [method run] takes for [param minutes] in coarse mode.
static func coarse_steps(minutes: float) -> int:
	var chunk: int = GameClock.ticks_from_minutes(COARSE_STEP_MINUTES)
	@warning_ignore("integer_division")
	return maxi(GameClock.ticks_from_minutes(minutes), 0) / chunk
