class_name RestaurantHours
extends RefCounted
## Opening hours of a restaurant (CONTENT §1, GDD §9): a list of
## [TimeWindow]s within one day, each open on [code][start, end)[/code].
## [codeblock]
## var hours: Array[TimeWindow] = RestaurantHours.copy(world.content.balance().opening_hours)
## RestaurantHours.is_open(hours, 11 * 60)        # true (11:00-14:30)
## RestaurantHours.is_open(hours, 14 * 60 + 30)   # false: the window ends at 14:30
## RestaurantHours.to_text(hours)                 # "11:00-14:30, 17:00-22:00"
## [/codeblock]
## Windows are kept sorted by start and never overlap; an empty list means the
## restaurant doesn't open. Pure static helpers, no state.

## Most windows a restaurant may have in one day.
const MAX_WINDOWS: int = 4
## Minutes in a day: a window may end at 24:00.
const DAY_MINUTES: int = 1440


## True when [param minute_of_day] (0..1439) falls inside one of [param hours].
static func is_open(hours: Array[TimeWindow], minute_of_day: int) -> bool:
	for w: TimeWindow in hours:
		if w.contains(minute_of_day):
			return true
	return false


## True when [param hours] is open at [param minute_of_day], or a window starts
## within the next [param lead] minutes (the prep lead of the kitchen, M1-11).
static func opens_within(hours: Array[TimeWindow], minute_of_day: int, lead: int) -> bool:
	if is_open(hours, minute_of_day):
		return true
	for w: TimeWindow in hours:
		var until_start: int = posmod(w.start_minute - minute_of_day, DAY_MINUTES)
		if until_start >= 1 and until_start <= lead:
			return true
	return false


## "" when [param hours] is a valid schedule (at most [constant MAX_WINDOWS]
## windows inside the day, each at least a minute long, sorted by start and not
## overlapping), else a short reason for the player.
static func check(hours: Array[TimeWindow]) -> String:
	if hours.size() > MAX_WINDOWS:
		return "At most %d opening windows a day" % MAX_WINDOWS
	var last_end: int = 0
	for w: TimeWindow in hours:
		if w.start_minute < 0 or w.end_minute > DAY_MINUTES:
			return "Opening hours must lie between 00:00 and 24:00"
		if w.end_minute <= w.start_minute:
			return "%s must end after it starts" % window_text(w)
		if w.start_minute < last_end:
			return "Opening windows must not overlap (%s)" % window_text(w)
		last_end = w.end_minute
	return ""


## A window from minute [param start] to [param end].
static func window(start: int, end: int) -> TimeWindow:
	var w: TimeWindow = TimeWindow.new()
	w.start_minute = start
	w.end_minute = end
	return w


## A deep copy of [param hours] (content windows are shared; state owns its own).
static func copy(hours: Array[TimeWindow]) -> Array[TimeWindow]:
	var out: Array[TimeWindow] = []
	for w: TimeWindow in hours:
		out.append(window(w.start_minute, w.end_minute))
	return out


## [param hours] sorted by start minute (a copy).
static func sorted(hours: Array[TimeWindow]) -> Array[TimeWindow]:
	var out: Array[TimeWindow] = copy(hours)
	out.sort_custom(func(a: TimeWindow, b: TimeWindow) -> bool: return a.start_minute < b.start_minute)
	return out


## Minutes after midnight of [param text] ("11:00", "24:00"), or -1 when it
## isn't a valid HH:MM time of day.
static func parse_time(text: String) -> int:
	var parts: PackedStringArray = text.strip_edges().split(":")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int() or parts[1].length() != 2:
		return -1
	var h: int = parts[0].to_int()
	var m: int = parts[1].to_int()
	if h < 0 or m < 0 or m > 59 or h * 60 + m > DAY_MINUTES:
		return -1
	return h * 60 + m


## "HH:MM" for [param minute] (0..1440).
static func time_text(minute: int) -> String:
	@warning_ignore("integer_division")
	return "%02d:%02d" % [minute / 60, minute % 60]


## "11:00-14:30" for [param w].
static func window_text(w: TimeWindow) -> String:
	return "%s-%s" % [time_text(w.start_minute), time_text(w.end_minute)]


## "11:00-14:30, 17:00-22:00" for [param hours] ("closed" when empty).
static func to_text(hours: Array[TimeWindow]) -> String:
	if hours.is_empty():
		return "closed"
	var parts: PackedStringArray = PackedStringArray()
	for w: TimeWindow in hours:
		parts.append(window_text(w))
	return ", ".join(parts)


## JSON-safe form: [code][{"from": "11:00", "to": "14:30"}, ...][/code] (the
## same shape as [code]balance.json[/code]).
static func to_list(hours: Array[TimeWindow]) -> Array:
	var out: Array = []
	for w: TimeWindow in hours:
		out.append({"from": time_text(w.start_minute), "to": time_text(w.end_minute)})
	return out


## Reads [method to_list] output. Entries that don't parse become windows with
## start -1, so [method check] rejects them instead of dropping them silently.
static func from_list(items: Array) -> Array[TimeWindow]:
	var out: Array[TimeWindow] = []
	for item: Variant in items:
		var d: Dictionary = DataRead.as_dict(item)
		out.append(window(parse_time(DataRead.as_string(d.get("from"))), parse_time(DataRead.as_string(d.get("to")))))
	return out
