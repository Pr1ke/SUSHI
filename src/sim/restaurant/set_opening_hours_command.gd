class_name SetOpeningHoursCommand
extends RestaurantCommand
## Sets when a restaurant opens (CONTENT §1 default: 11:00-14:30 and
## 17:00-22:00). An empty list closes it all day.
## [codeblock]
## var hours: Array[TimeWindow] = [RestaurantHours.window(10 * 60, 15 * 60)]
## SimDriver.push_command(SetOpeningHoursCommand.new(&"shack", hours))
## {"type": "set_opening_hours", "args": {"map": "shack", "hours": [{"from": "10:00", "to": "15:00"}]}}
## [/codeblock]
## Windows may come in any order; they are stored sorted and must not overlap
## ([method RestaurantHours.check]). The open/closed state follows on the next
## tick (with [code]restaurant_opened[/code] or [code]restaurant_closed[/code]
## when it changes). Pushes [code]opening_hours_changed[/code] {map, hours}.

## The new opening windows.
var hours: Array[TimeWindow] = []


## A command giving the restaurant of [param p_map] the windows [param p_hours].
func _init(p_map: StringName = &"", p_hours: Array[TimeWindow] = []) -> void:
	map_id = p_map
	hours = RestaurantHours.copy(p_hours)


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"set_opening_hours"


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = check_restaurant(world)
	if not reason.is_empty():
		return reason
	return RestaurantHours.check(RestaurantHours.sorted(hours))


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var r: RestaurantState = restaurant_state(world)
	r.opening_hours = RestaurantHours.sorted(hours)
	world.events.push(RestaurantSystem.EVENT_HOURS_CHANGED, EntityStore.NONE,
			{"map": String(map_id), "hours": RestaurantHours.to_text(r.opening_hours)})


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "hours": RestaurantHours.to_list(hours)}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	hours = RestaurantHours.from_list(DataRead.as_array(args.get("hours")))
