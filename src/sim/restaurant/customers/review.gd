class_name Review
extends RefCounted
## One posted guest review, M1-10 design §3 and §7: what a group that ate (or
## walked out) thought of the visit. M1-10 only stores the records; rating and
## reputation come with M3-07 (the feed reads [member low]).

## Game tick the review was posted.
var tick: int = 0
## The game day it was posted on (from [member GameClock]).
var day: int = 0
## The group's customer segment ([class CustomerDef] id).
var segment: StringName = &""
## How many guests were in the group.
var size: int = 0
## The satisfaction score, 0..100.
var score: float = 0.0
## Stars shown to the player, 1..5.
var stars: int = 0
## Dishes the group ate, in menu order.
var dishes: Array[StringName] = []
## The weakest satisfaction component (design §7), for the M3-07 feed text.
var low: StringName = &""


## JSON-safe form.
func to_dict() -> Dictionary:
	var dish_list: Array = []
	for dish: StringName in dishes:
		dish_list.append(String(dish))
	return {
		"tick": tick,
		"day": day,
		"segment": String(segment),
		"size": size,
		"score": ExactFloat.encode(score),
		"stars": stars,
		"dishes": dish_list,
		"low": String(low),
	}


## Rebuilds a review from [method to_dict] output.
static func from_dict(d: Dictionary) -> Review:
	var v: Review = Review.new()
	v.tick = DataRead.as_int(d.get("tick"))
	v.day = DataRead.as_int(d.get("day"))
	v.segment = DataRead.as_string_name(d.get("segment"))
	v.size = DataRead.as_int(d.get("size"))
	v.score = ExactFloat.decode(d.get("score"))
	v.stars = DataRead.as_int(d.get("stars"), 1)
	for value: Variant in DataRead.as_array(d.get("dishes")):
		v.dishes.append(DataRead.as_string_name(value))
	v.low = DataRead.as_string_name(d.get("low"))
	return v
