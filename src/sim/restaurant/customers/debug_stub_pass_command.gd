class_name DebugStubPassCommand
extends SimCommand
## Debug and scenarios (M1-10 design §6): sets the stub pass of a restaurant.
## While it is set, [class CustomerFlow] serves every open ticket older than
## [member minutes] with [member quality] and [member freshness], oldest first,
## until M1-11's kitchen line serves for real. [code]minutes <= 0[/code] clears it.
## [codeblock]
## {"type": "debug_stub_pass", "args": {"map": "shack", "minutes": 5, "quality": 0.9, "freshness": 95}}
## [/codeblock]

## Map id (an interior with a restaurant).
var map_id: StringName = &""
## Game minutes a ticket waits before the stub serves it; 0 clears the pass.
var minutes: float = 0.0
## The quality served plates get, 0..1.
var quality: float = 1.0
## The freshness served plates get, 0..100.
var freshness: float = 100.0


## The stub pass of [param p_map]: [param p_minutes] minutes, [param p_quality]
## and [param p_freshness] (see the class notes).
func _init(p_map: StringName = &"", p_minutes: float = 0.0, p_quality: float = 1.0,
		p_freshness: float = 100.0) -> void:
	map_id = p_map
	minutes = p_minutes
	quality = p_quality
	freshness = p_freshness


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"debug_stub_pass"


## See [method SimCommand.validate]: an interior map with a restaurant, quality
## 0..1 and freshness 0..100. Minutes may be any value (0 clears the pass).
func validate(world: SimWorld) -> String:
	var grid: WorldGrid = world.map(map_id)
	if grid == null or grid.kind != WorldGrid.KIND_INTERIOR:
		return "Map \"%s\" is not an interior" % map_id
	if RestaurantSystem.peek(world, map_id) == null:
		return "Map \"%s\" has no restaurant" % map_id
	if quality < 0.0 or quality > 1.0:
		return "Quality must be between 0 and 1"
	if freshness < 0.0 or freshness > 100.0:
		return "Freshness must be between 0 and 100"
	return ""


## See [method SimCommand.apply]: sets [member RestaurantState.stub_pass]; with
## [member minutes] at 0 or less it clears the pass instead.
func apply(world: SimWorld) -> void:
	var r: RestaurantState = RestaurantSystem.peek(world, map_id)
	if r == null:
		return
	if minutes <= 0.0:
		r.stub_pass = {}
		return
	r.stub_pass = {"minutes": minutes, "quality": quality, "freshness": freshness}


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "minutes": minutes, "quality": quality, "freshness": freshness}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	minutes = DataRead.as_float(args.get("minutes"))
	quality = DataRead.as_float(args.get("quality"), 1.0)
	freshness = DataRead.as_float(args.get("freshness"), 100.0)
