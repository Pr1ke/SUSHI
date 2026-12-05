class_name GameClock
extends RefCounted
## Game calendar time, counted in whole ticks (TECH §3.6, CONTENT §1).
##
## One tick is 0.12 game minutes, so an hour is exactly 500 ticks and a day
## 12,000 ticks (20 real minutes at 1×). The only state is [member ticks], an
## integer, so time never drifts. Everything else is derived from it:
## [codeblock]
## world.clock.day()          # 1, 2, 3, ...
## world.clock.hour()         # 0..23
## world.clock.minute()       # 0..59, whole minutes within the hour
## world.clock.weekday()      # 0..6; 5 and 6 are the weekend
## world.clock.season_id()    # &"spring", &"summer", &"autumn", &"winter"
## [/codeblock]
## Day 1 is the first day of the week and of spring in year 1. A new world
## starts at [constant DEFAULT_START_HOUR] on day 1.
##
## These are structural constants of the tick model (D5), not balance numbers,
## so they live in code rather than in [code]data/[/code].

## Ticks per real second at 1×.
const TICKS_PER_REAL_SECOND: int = 10
## Game minutes per tick (CONTENT §1).
const TICK_MINUTES: float = 0.12
## Ticks per game hour (60 / 0.12).
const TICKS_PER_HOUR: int = 500
## Hours per game day.
const HOURS_PER_DAY: int = 24
## Ticks per game day.
const TICKS_PER_DAY: int = 12000
## Days per week. Weekdays 5 and 6 (CONTENT's "days 6–7") are the weekend.
const DAYS_PER_WEEK: int = 7
## Days per season (CONTENT §1).
const DAYS_PER_SEASON: int = 7
## Seasons per year.
const SEASONS_PER_YEAR: int = 4
## Days per year.
const DAYS_PER_YEAR: int = DAYS_PER_SEASON * SEASONS_PER_YEAR
## Season ids, indexed by [method season].
const SEASON_IDS: Array[StringName] = [&"spring", &"summer", &"autumn", &"winter"]
## Hour of day 1 at which a new world starts (dawn farm work, GDD §3).
const DEFAULT_START_HOUR: int = 6

## Game-time ticks since day 1, 00:00. Never negative.
var ticks: int = 0


## Creates a clock at [param start_ticks] (default: day 1 at [constant DEFAULT_START_HOUR]:00).
func _init(start_ticks: int = DEFAULT_START_HOUR * TICKS_PER_HOUR) -> void:
	ticks = maxi(start_ticks, 0)


## Moves time forward by [param n] ticks.
func advance(n: int) -> void:
	assert(n >= 0, "GameClock.advance: n must be >= 0")
	ticks += n


## Ticks since the start of the current day, 0..11999.
func tick_of_day() -> int:
	return ticks % TICKS_PER_DAY


## Day number, starting at 1.
func day() -> int:
	return day_index() + 1


## Day number, starting at 0.
func day_index() -> int:
	@warning_ignore("integer_division")
	return ticks / TICKS_PER_DAY


## Hour of the day, 0..23.
func hour() -> int:
	@warning_ignore("integer_division")
	return tick_of_day() / TICKS_PER_HOUR


## Whole minutes within the hour, 0..59.
func minute() -> int:
	return minute_of_day_whole() % 60


## Whole minutes since midnight, 0..1439.
func minute_of_day_whole() -> int:
	@warning_ignore("integer_division")
	return tick_of_day() * 3 / 25


## Exact minutes since midnight, 0.0 to just under 1440.0. Computed as
## ticks × 3 / 25 in one division, so whole hours come out exact.
func minute_of_day() -> float:
	return float(tick_of_day() * 3) / 25.0


## Total game minutes since day 1, 00:00.
func total_minutes() -> float:
	return float(ticks * 3) / 25.0


## Day of the week, 0..6. Day 1 is weekday 0.
func weekday() -> int:
	return day_index() % DAYS_PER_WEEK


## True on weekdays 5 and 6 (CONTENT §1: days 6–7 of the week).
func is_weekend() -> bool:
	return weekday() >= 5


## Season index, 0..3 (spring, summer, autumn, winter).
func season() -> int:
	@warning_ignore("integer_division")
	return (day_index() / DAYS_PER_SEASON) % SEASONS_PER_YEAR


## Season id, one of [constant SEASON_IDS].
func season_id() -> StringName:
	return SEASON_IDS[season()]


## Day within the season, 1..7.
func day_of_season() -> int:
	return day_index() % DAYS_PER_SEASON + 1


## Year number, starting at 1.
func year() -> int:
	@warning_ignore("integer_division")
	return day_index() / DAYS_PER_YEAR + 1


## "HH:MM" for logs and debug tools.
func time_string() -> String:
	return "%02d:%02d" % [hour(), minute()]


## Sets the time of day to [param hour_value]:[param minute_value] on the current
## day, moving forward only (to the next day if that time has passed). Meant for
## debug tools and scenarios; returns how many ticks were skipped.
func skip_to_time_of_day(hour_value: int, minute_value: int) -> int:
	var target: int = ticks_at(day(), hour_value, minute_value)
	if target < ticks:
		target += TICKS_PER_DAY
	var skipped: int = target - ticks
	ticks = target
	return skipped


## The first tick at which the clock reads [param day_number] (1-based),
## [param hour_value]:[param minute_value].
static func ticks_at(day_number: int, hour_value: int, minute_value: int) -> int:
	assert(day_number >= 1 and hour_value >= 0 and hour_value < HOURS_PER_DAY)
	assert(minute_value >= 0 and minute_value < 60)
	# Minute m starts at tick ceil(m × 25 / 3).
	@warning_ignore("integer_division")
	var minute_ticks: int = (minute_value * 25 + 2) / 3
	return (day_number - 1) * TICKS_PER_DAY + hour_value * TICKS_PER_HOUR + minute_ticks


## Converts game minutes to the nearest whole number of ticks (30 min → 250).
static func ticks_from_minutes(minutes: float) -> int:
	return roundi(minutes * 25.0 / 3.0)


## Converts ticks to game minutes.
static func minutes_from_ticks(n: int) -> float:
	return float(n * 3) / 25.0


## Serializes the clock.
func to_dict() -> Dictionary:
	return {"ticks": ticks}


## Restores a clock from [method to_dict] output (JSON floats are accepted).
static func from_dict(data: Dictionary) -> GameClock:
	return GameClock.new(DataRead.as_int(data.get("ticks")))
