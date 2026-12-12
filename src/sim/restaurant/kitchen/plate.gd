class_name Plate
extends RefCounted
## One finished dish on the pass (M1-11 design §3), carried by a cook to the
## pass or by a server to a customer. Built by the station that made it
## (P05b), served by [CustomerFlow.serve] through a server's
## [member StaffMember.plate] (P05c). Stored on [member RestaurantState.pass_plates].
##
## A plate carries the quality of its ingredients (grade, freshness) and of its
## cook; the price multiplier follows its grade. Its age on the pass is counted
## in minutes ([member age_min]): the sim's tick does not move inside a
## restaurant's fast-forward sub-steps (design §9).

## The dish it holds ([member DishDef.id]).
var dish: StringName = &""
## The lowest effective ingredient grade of the consumed stacks (0 = C .. 3 = S).
var grade: int = 0
## The lowest freshness of the decaying ingredients (hold-only items such as
## shari don't count).
var freshness: float = 0.0
## 0..1 (design §5), from the grade, the station tier and the cook's skill.
var quality: float = 0.0
## The grade's price multiplier ([member BalanceDef.grade_multipliers]).
var price_mult: float = 0.0
## World tick the plate was made (0 at first; for the view and metrics).
var made_tick: int = 0
## The [member Ticket.id] this plate answers, 0 until a server takes it.
var ticket: int = 0
## True once it has sat on the pass past [member KitchenTuning.pass_stale_minutes]
## (one freshness step lost).
var stale: bool = false
## Game minutes on the pass so far (advanced by the restaurant step).
var age_min: float = 0.0


## JSON-safe form (age through [class ExactFloat]).
func to_dict() -> Dictionary:
	return {
		"dish": String(dish),
		"grade": grade,
		"freshness": ExactFloat.encode(freshness),
		"quality": ExactFloat.encode(quality),
		"price_mult": ExactFloat.encode(price_mult),
		"made_tick": made_tick,
		"ticket": ticket,
		"stale": stale,
		"age_min": ExactFloat.encode(age_min),
	}


## Rebuilds a plate from [method to_dict] output.
static func from_dict(d: Dictionary) -> Plate:
	var p: Plate = Plate.new()
	p.dish = DataRead.as_string_name(d.get("dish"))
	p.grade = DataRead.as_int(d.get("grade"))
	p.freshness = ExactFloat.decode(d.get("freshness"))
	p.quality = ExactFloat.decode(d.get("quality"))
	p.price_mult = ExactFloat.decode(d.get("price_mult"))
	p.made_tick = DataRead.as_int(d.get("made_tick"))
	p.ticket = DataRead.as_int(d.get("ticket"))
	p.stale = DataRead.as_bool(d.get("stale"))
	p.age_min = ExactFloat.decode(d.get("age_min"))
	return p
