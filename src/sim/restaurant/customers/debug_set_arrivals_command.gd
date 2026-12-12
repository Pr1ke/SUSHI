class_name DebugSetArrivalsCommand
extends SimCommand
## Debug and scenarios (M1-10): multiplies the arrival rate of a restaurant
## ([member RestaurantState.arrival_scale], 0..10; 1 = the normal curve,
## 0 = nobody arrives, 2 = twice as many). Scenarios use it to set up a shot.
## [codeblock]
## {"type": "debug_set_arrivals", "args": {"map": "shack", "scale": 0}}
## [/codeblock]

## Map id (an interior with a restaurant).
var map_id: StringName = &""
## The new arrival scale, 0..10.
var scale: float = 1.0


## Sets the arrival scale of [param p_map] to [param p_scale].
func _init(p_map: StringName = &"", p_scale: float = 1.0) -> void:
	map_id = p_map
	scale = p_scale


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"debug_set_arrivals"


## See [method SimCommand.validate]: an interior map with a restaurant, and a
## scale between 0 and 10.
func validate(world: SimWorld) -> String:
	var grid: WorldGrid = world.map(map_id)
	if grid == null or grid.kind != WorldGrid.KIND_INTERIOR:
		return "Map \"%s\" is not an interior" % map_id
	if RestaurantSystem.peek(world, map_id) == null:
		return "Map \"%s\" has no restaurant" % map_id
	if scale < 0.0 or scale > 10.0:
		return "Scale must be between 0 and 10"
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var r: RestaurantState = RestaurantSystem.peek(world, map_id)
	if r != null:
		r.arrival_scale = scale


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "scale": scale}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	scale = DataRead.as_float(args.get("scale"), 1.0)
