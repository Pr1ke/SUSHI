class_name ClockSystem
extends SimSystem
## Slot 2 of the tick order: advances [member SimWorld.clock] and announces new
## hours, days and seasons (TECH §3.3). Built into every [SimWorld].
##
## Each boundary crossed pushes one event, in this order when several coincide:
## [constant EVENT_HOUR] [code]{"day", "hour"}[/code], then [constant EVENT_DAY]
## [code]{"day", "weekday"}[/code], then [constant EVENT_SEASON]
## [code]{"season", "year"}[/code] (season is the index, 0..3).

## Pushed when a new game hour starts.
const EVENT_HOUR: StringName = &"hour_started"
## Pushed when a new game day starts (at 00:00).
const EVENT_DAY: StringName = &"day_started"
## Pushed when a new season starts (at 00:00 of its first day).
const EVENT_SEASON: StringName = &"season_started"


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return &"clock"


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.CLOCK


## Advances the clock by one tick.
func tick(world: SimWorld, _dt_min: float) -> void:
	_advance(world, 1)


## Advances the clock by [param dt_min] game minutes.
func fast_forward(world: SimWorld, dt_min: float) -> void:
	_advance(world, GameClock.ticks_from_minutes(dt_min))


func _advance(world: SimWorld, n: int) -> void:
	var clock: GameClock = world.clock
	var before: int = clock.ticks
	clock.advance(n)
	# Every hour boundary in (before, after], oldest first.
	@warning_ignore("integer_division")
	var boundary: int = (before / GameClock.TICKS_PER_HOUR + 1) * GameClock.TICKS_PER_HOUR
	while boundary <= clock.ticks:
		var at: GameClock = GameClock.new(boundary)
		world.events.push(EVENT_HOUR, EntityStore.NONE, {"day": at.day(), "hour": at.hour()})
		if at.tick_of_day() == 0:
			world.events.push(EVENT_DAY, EntityStore.NONE, {"day": at.day(), "weekday": at.weekday()})
			if at.day_index() % GameClock.DAYS_PER_SEASON == 0:
				world.events.push(EVENT_SEASON, EntityStore.NONE, {"season": at.season(), "year": at.year()})
		boundary += GameClock.TICKS_PER_HOUR
