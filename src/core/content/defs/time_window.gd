class_name TimeWindow
extends RefCounted
## A span of the day, [code]{"from": "11:00", "to": "14:30"}[/code], stored as
## minutes after midnight. [member end_minute] is after [member start_minute]
## (windows don't wrap past midnight).

## Start, in minutes after midnight (11:00 is 660).
var start_minute: int = 0
## End, in minutes after midnight (at most 1440).
var end_minute: int = 0


## True when [param minute_of_day] is in [start, end).
func contains(minute_of_day: int) -> bool:
	return minute_of_day >= start_minute and minute_of_day < end_minute


## Reads [code]from[/code] and [code]to[/code] into [param window] and checks
## their order. Doesn't call [method ContentEntryReader.finish].
static func read_into(window: TimeWindow, r: ContentEntryReader) -> void:
	var start: int = r.req_time_of_day("from")
	var end: int = r.req_time_of_day("to")
	if start >= 0 and end >= 0 and end <= start:
		r.error("to", "must be after \"from\"")
	window.start_minute = maxi(start, 0)
	window.end_minute = maxi(end, 0)


## Reads the list [param field] of [param r] (required lists need one window).
static func read_list(r: ContentEntryReader, field: String, required: bool) -> Array[TimeWindow]:
	var out: Array[TimeWindow] = []
	for child: ContentEntryReader in r.objects(field, required):
		var window: TimeWindow = TimeWindow.new()
		read_into(window, child)
		child.finish()
		out.append(window)
	return out
