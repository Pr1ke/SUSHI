class_name RestaurantState
extends RefCounted
## One restaurant (TECH §4.5): the record keyed by its interior map id. M1-09
## holds what the player sets up (name, opening hours, menu, floor and wall
## styles); customers, tickets and the pass come with M1-10 and M1-11.
## [codeblock]
## var r: RestaurantState = RestaurantSystem.of(world).restaurant(&"shack")
## r.name                     # "The old shack"
## r.is_open                  # follows r.opening_hours and the clock
## r.menu                     # [&"kappa_maki", &"salmon_nigiri", ...]
## [/codeblock]
## Change it only through commands ([RenameRestaurantCommand],
## [SetOpeningHoursCommand], [PaintSurfaceCommand]).

## Id of its interior map ([member SimWorld.maps]).
var map_id: StringName = &""
## The name the player gave it (shown on the facade and in the UI).
var name: String = ""
## When it opens (sorted, non-overlapping; see [RestaurantHours]).
var opening_hours: Array[TimeWindow] = []
## Dish ids it serves, sorted. A reference to the menu: M1-13 toggles dishes,
## M2-11 adds the planner.
var menu: Array[StringName] = []
## True between an opening and a closing time. Updated each tick by
## [RestaurantSystem]; [method RestaurantSystem.is_open_now] reads the clock directly.
var is_open: bool = false
## Painted floor and wall styles.
var surfaces: InteriorSurfaces = InteriorSurfaces.new()
## The guest groups in this restaurant, by entity id (M1-10; the flow is P04b).
var groups: Array[CustomerGroup] = []
## The open tickets (ordered, not served yet), oldest first (M1-11 serves them).
var tickets: Array[Ticket] = []
## The next [class Ticket] id; tickets are numbered from 1.
var next_ticket: int = 1
## Posted reviews, the newest last (at most [member CustomerTuning.reviews_kept]).
var reviews: Array[Review] = []
## The flow counters since the save started (nobody resets them until M3).
var stats: RestaurantStats = RestaurantStats.new()
## Dish ids that are sold out right now (M1-11 fills it; M1-10 only reads it).
var sold_out: Array[StringName] = []
## The debug stub pass (design §6): [code]minutes[/code], [code]quality[/code] and
## [code]freshness[/code]; empty means off. P04b's command sets it; M1-11 serves with it.
var stub_pass: Dictionary = {}
## The last whole game minute whose arrivals were handled, -1 at first (M1-10).
var arrival_minute: int = -1
## Multiplies the arrival rate (0..10; 1 = normal). Scenarios and
## [DebugSetArrivalsCommand] use 0 to silence the generator (M1-10).
var arrival_scale: float = 1.0
## Test seam: when above 0, [method CustomerSatisfaction.review] keeps the newest
## this many reviews instead of [member CustomerTuning.reviews_kept].
var reviews_kept_override: int = 0
## Most [member ticket_minutes] kept.
const TICKET_MINUTES_KEPT: int = 200

# --- kitchen (M1-11, design §3) ---------------------------------------------------
## Finished plates waiting on the pass, at most
## [member KitchenTuning.pass_slots] (P05b appends, P05c's servers take).
var pass_plates: Array[Plate] = []
## Clean plates at the wash station (starts at
## [member KitchenTuning.start_clean_plates]; washed plates add to it).
var clean_plates: int = 0
## Dirty plates at a seating structure, by its structure id (CLEAR jobs carry
## them to the wash station).
var dirty_at_seats: Dictionary[int, int] = {}
## Dirty plates at the wash station (WASH jobs clean them).
var dirty_at_wash: int = 0
## Game minutes from order to serve of the last served tickets (the newest
## last, at most 200), for the ticket-time metric.
var ticket_minutes: Array[float] = []
## Units wasted since the save started, by kind: [code]plates[/code],
## [code]shari[/code] (held rice that spoiled) and [code]other[/code].
var wasted: Dictionary[StringName, int] = {"plates": 0, "shari": 0, "other": 0}
## The active kitchen alerts (design §8: [code]no_clean_plates[/code],
## [code]pass_full[/code], [code]no_cook[/code], [code]no_server[/code]);
## P05c fills them.
var alerts: Array[StringName] = []


## JSON-safe form.
func to_dict() -> Dictionary:
	var dishes: Array = []
	for d: StringName in menu:
		dishes.append(String(d))
	var group_list: Array = []
	for g: CustomerGroup in groups:
		group_list.append(g.to_dict())
	var ticket_list: Array = []
	for t: Ticket in tickets:
		ticket_list.append(t.to_dict())
	var review_list: Array = []
	for v: Review in reviews:
		review_list.append(v.to_dict())
	var sold: Array = []
	for d: StringName in sold_out:
		sold.append(String(d))
	var plate_list: Array = []
	for p: Plate in pass_plates:
		plate_list.append(p.to_dict())
	var alert_list: Array = []
	for a: StringName in alerts:
		alert_list.append(String(a))
	var seat_map: Dictionary = {}
	for seat_id: int in dirty_at_seats:
		seat_map["%d" % seat_id] = dirty_at_seats[seat_id]
	var waste_map: Dictionary = {"plates": wasted.get(&"plates", 0),
			"shari": wasted.get(&"shari", 0), "other": wasted.get(&"other", 0)}
	return {
		"map": String(map_id),
		"name": name,
		"hours": RestaurantHours.to_list(opening_hours),
		"menu": dishes,
		"open": is_open,
		"surfaces": surfaces.to_dict(),
		"groups": group_list,
		"tickets": ticket_list,
		"next_ticket": next_ticket,
		"reviews": review_list,
		"stats": stats.to_dict(),
		"sold_out": sold,
		"stub_pass": stub_pass.duplicate(),
		"arrival_minute": arrival_minute,
		"arrival_scale": ExactFloat.encode(arrival_scale),
		"reviews_kept_override": reviews_kept_override,
		"pass_plates": plate_list,
		"clean_plates": clean_plates,
		"dirty_at_seats": seat_map,
		"dirty_at_wash": dirty_at_wash,
		"ticket_minutes": ExactFloat.encode_array(PackedFloat64Array(ticket_minutes)),
		"wasted": waste_map,
		"alerts": alert_list,
	}


## Rebuilds a restaurant from [method to_dict] output.
static func from_dict(data: Dictionary) -> RestaurantState:
	var r: RestaurantState = RestaurantState.new()
	r.map_id = DataRead.as_string_name(data.get("map"))
	r.name = DataRead.as_string(data.get("name"))
	r.opening_hours = RestaurantHours.from_list(DataRead.as_array(data.get("hours")))
	for value: Variant in DataRead.as_array(data.get("menu")):
		r.menu.append(DataRead.as_string_name(value))
	r.is_open = DataRead.as_bool(data.get("open"))
	r.surfaces = InteriorSurfaces.from_dict(DataRead.as_dict(data.get("surfaces")))
	if data.get("groups") != null:
		for value: Variant in DataRead.as_array(data.get("groups")):
			r.groups.append(CustomerGroup.from_dict(DataRead.as_dict(value)))
	for value: Variant in DataRead.as_array(data.get("tickets")):
		r.tickets.append(Ticket.from_dict(DataRead.as_dict(value)))
	r.next_ticket = DataRead.as_int(data.get("next_ticket"), 1)
	for value: Variant in DataRead.as_array(data.get("reviews")):
		r.reviews.append(Review.from_dict(DataRead.as_dict(value)))
	r.stats = RestaurantStats.from_dict(DataRead.as_dict(data.get("stats")))
	for value: Variant in DataRead.as_array(data.get("sold_out")):
		r.sold_out.append(DataRead.as_string_name(value))
	r.stub_pass = DataRead.as_dict(data.get("stub_pass"))
	r.arrival_minute = DataRead.as_int(data.get("arrival_minute"), -1)
	r.arrival_scale = ExactFloat.decode(data.get("arrival_scale")) if data.has("arrival_scale") else 1.0
	r.reviews_kept_override = DataRead.as_int(data.get("reviews_kept_override"), 0)
	var raw: Variant = data.get("ticket_minutes")
	if typeof(raw) == TYPE_STRING:
		for value: float in str(raw).hex_decode().to_float64_array():
			r.ticket_minutes.append(value)
	else:
		for value: Variant in DataRead.as_array(raw):
			r.ticket_minutes.append(ExactFloat.decode(value))
	for value: Variant in DataRead.as_array(data.get("pass_plates")):
		r.pass_plates.append(Plate.from_dict(DataRead.as_dict(value)))
	# -1 = an old save without the key: RestaurantSystem._sync fills in the
	# world's start_clean_plates (from_dict has no world to read the tuning from).
	r.clean_plates = DataRead.as_int(data.get("clean_plates"), -1)
	r.dirty_at_wash = DataRead.as_int(data.get("dirty_at_wash"))
	var seats: Dictionary = DataRead.as_dict(data.get("dirty_at_seats"))
	for key: Variant in seats:
		r.dirty_at_seats[int(str(key))] = DataRead.as_int(seats[key])
	var waste: Dictionary = DataRead.as_dict(data.get("wasted"))
	r.wasted["plates"] = DataRead.as_int(waste.get("plates"))
	r.wasted["shari"] = DataRead.as_int(waste.get("shari"))
	r.wasted["other"] = DataRead.as_int(waste.get("other"))
	for value: Variant in DataRead.as_array(data.get("alerts")):
		r.alerts.append(DataRead.as_string_name(value))
	return r


## The menu price of [param dish] in coins: its [member DishDef.base_price] for
## now (menu prices come with a later card). 0 for an unknown dish.
func price_of(world: SimWorld, dish: StringName) -> int:
	var def: DishDef = world.content.dish(dish)
	return def.base_price if def != null else 0
