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


## JSON-safe form.
func to_dict() -> Dictionary:
	var dishes: Array = []
	for d: StringName in menu:
		dishes.append(String(d))
	return {
		"map": String(map_id),
		"name": name,
		"hours": RestaurantHours.to_list(opening_hours),
		"menu": dishes,
		"open": is_open,
		"surfaces": surfaces.to_dict(),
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
	return r
