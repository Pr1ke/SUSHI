class_name ConsoleArgs
extends RefCounted
## Parsing helpers for console input (pure, unit-tested).
## [codeblock]
## ConsoleArgs.tokenize('scenario save "my farm"')   # ["scenario", "save", "my farm"]
## ConsoleArgs.parse_duration("1d6h")               # 1800.0 game minutes
## ConsoleArgs.parse_duration("bogus")              # -1.0
## ConsoleArgs.format_duration(1800.0)              # "1d 6h"
## [/codeblock]

## Game minutes per unit of [method parse_duration].
const UNIT_MINUTES: Dictionary[String, float] = {"d": 1440.0, "h": 60.0, "m": 1.0}


## Splits [param line] into words at whitespace. Double quotes group words
## (the quotes themselves are dropped); an unclosed quote runs to the end.
static func tokenize(line: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var current: String = ""
	var in_quotes: bool = false
	var has_token: bool = false
	for i: int in line.length():
		var c: String = line[i]
		if c == "\"":
			in_quotes = not in_quotes
			has_token = true
		elif not in_quotes and (c == " " or c == "\t"):
			if has_token:
				out.append(current)
			current = ""
			has_token = false
		else:
			current += c
			has_token = true
	if has_token:
		out.append(current)
	return out


## Game minutes in a duration such as [code]1d[/code], [code]6h[/code],
## [code]90m[/code], [code]1d6h30m[/code] or [code]1.5h[/code]. A bare number is
## minutes. Returns -1.0 when the text doesn't parse or the total isn't positive.
static func parse_duration(text: String) -> float:
	var t: String = text.strip_edges().to_lower()
	if t.is_empty():
		return -1.0
	if t.is_valid_float():
		var bare: float = t.to_float()
		return bare if bare > 0.0 else -1.0
	var total: float = 0.0
	var number: String = ""
	for i: int in t.length():
		var c: String = t[i]
		if UNIT_MINUTES.has(c):
			if number.is_empty() or not number.is_valid_float():
				return -1.0
			total += number.to_float() * UNIT_MINUTES[c]
			number = ""
		elif c.is_valid_int() or c == ".":
			number += c
		else:
			return -1.0
	if not number.is_empty() or total <= 0.0:
		return -1.0
	return total


## Short form of [param minutes]: "1d 6h", "45m", "2h 30m".
static func format_duration(minutes: float) -> String:
	var whole: int = roundi(minutes)
	if whole <= 0:
		return "%.2fm" % minutes
	var parts: PackedStringArray = PackedStringArray()
	@warning_ignore("integer_division")
	var days: int = whole / 1440
	@warning_ignore("integer_division")
	var hours: int = (whole % 1440) / 60
	var mins: int = whole % 60
	if days > 0:
		parts.append("%dd" % days)
	if hours > 0:
		parts.append("%dh" % hours)
	if mins > 0:
		parts.append("%dm" % mins)
	return " ".join(parts)


## (hour, minute) from [code]HH:MM[/code], or (-1, -1) (see [method Scenario.parse_time]).
static func parse_time(text: String) -> Vector2i:
	return Scenario.parse_time(text)


## True when [param text] is a whole number, optionally signed.
static func is_int(text: String) -> bool:
	return text.strip_edges().is_valid_int()


## True when [param text] is a number.
static func is_number(text: String) -> bool:
	return text.strip_edges().is_valid_float()
