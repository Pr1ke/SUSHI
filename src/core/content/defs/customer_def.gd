class_name CustomerDef
extends ContentDef
## A customer segment (CONTENT §8). File: [code]data/customers.json[/code].
## [codeblock]
## {"id": "office", "name": "Office workers",
##  "arrivals": [{"days": "weekdays", "from": "11:30", "to": "13:30", "strength": "strong"}],
##  "group_min": 1, "group_max": 2, "budget_per_person": 1200, "patience_minutes": 12,
##  "likes": ["fast", "salmon", "sets"], "seats": ["belt", "counter"],
##  "style_affinity": {"modern": 1, "neon_night": 1}}
## [/codeblock]

## Seat types a segment prefers (CONTENT §8 "Seats").
const SEATS: Array[StringName] = [&"belt", &"counter", &"table", &"any"]

## Display name (English).
var name: String = ""
## Arrival peaks.
var arrivals: Array[ArrivalWindow] = []
## Smallest group size.
var group_min: int = 1
## Largest group size (>= [member group_min]).
var group_max: int = 1
## Coins each person is willing to spend.
var budget_per_person: int = 0
## Game minutes a group waits in the queue before leaving.
var patience_minutes: float = 0.0
## What they like: free-form tags matched against dish tags, ingredients and
## qualities ("fast", "salmon", "kid", "freshness"...).
var likes: Array[StringName] = []
## Preferred seat types, at least one of [constant SEATS].
var seats: Array[StringName] = []
## Style id → affinity (CONTENT "+" is 1, "++" is 2). Missing styles are 0.
var style_affinity: Dictionary[StringName, int] = {}


## The affinity for [param style_id] (0 when not listed).
func affinity(style_id: StringName) -> int:
	return style_affinity.get(style_id, 0)


## Reads an entry of [code]customers.json[/code].
static func read(r: ContentEntryReader) -> CustomerDef:
	var def: CustomerDef = CustomerDef.new()
	def.id = r.id
	def.name = r.req_string("name")
	def.arrivals = ArrivalWindow.read_arrivals(r, "arrivals", true)
	def.group_min = r.req_int("group_min", 1, 8)
	def.group_max = r.req_int("group_max", 1, 8)
	if def.group_max < def.group_min:
		r.error("group_max", "must be >= group_min (%d)" % def.group_min)
	def.budget_per_person = r.req_int("budget_per_person", 0)
	def.patience_minutes = r.req_float("patience_minutes", 0.0, 24.0 * 60.0, true)
	def.likes = r.tag_list("likes")
	def.seats = r.enum_list("seats", SEATS, true)
	def.style_affinity = r.ref_int_map("style_affinity", &"styles", -2, 2)
	return def
