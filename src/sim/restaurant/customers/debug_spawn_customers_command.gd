class_name DebugSpawnCustomersCommand
extends SimCommand
## Debug and scenarios (M1-10): spawns [member count] groups of [member size]
## members of [member segment] straight into the queue at the door, exactly
## like the natural arrival generator (M1-10 design §5). Scenarios use it to
## stage a shot (a queue at the door); the M0-11 stress test may too. Groups
## that do not fit (the customer total or the free queue tiles, the same check
## as [method CustomerFlow._arrivals] through [method CustomerFlow.has_room])
## are turned away: [member RestaurantStats.turned_away] grows and a
## [constant CustomerFlow.EVENT_LEFT] event with reason [code]full[/code] is
## pushed.
## [codeblock]
## {"type": "debug_spawn_customers", "args": {"map": "shack", "segment": "office", "size": 2, "count": 3}}
## [/codeblock]

## Smallest group the command accepts.
const MIN_SIZE: int = 1
## Largest group the command accepts (a group bigger than the queue line can never queue).
const MAX_SIZE: int = 8
## Smallest batch the command accepts.
const MIN_COUNT: int = 1
## Largest batch the command accepts.
const MAX_COUNT: int = 20

## Map id (an interior with a restaurant).
var map_id: StringName = &""
## The customer segment ([class CustomerDef] id, e.g. [code]&"office"[/code]).
var segment: StringName = &""
## Members per group, 1..8.
var size: int = 2
## How many groups to spawn, 1..20.
var count: int = 1


## The spawn above: [param p_map], [param p_count] groups of [param p_size]
## members of [param p_segment] (see the class notes).
func _init(p_map: StringName = &"", p_segment: StringName = &"", p_size: int = 2,
		p_count: int = 1) -> void:
	map_id = p_map
	segment = p_segment
	size = p_size
	count = p_count


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"debug_spawn_customers"


## See [method SimCommand.validate]: an interior map with a restaurant, a known
## segment, size 1..8 and count 1..20.
func validate(world: SimWorld) -> String:
	var grid: WorldGrid = world.map(map_id)
	if grid == null or grid.kind != WorldGrid.KIND_INTERIOR:
		return "Map \"%s\" is not an interior" % map_id
	if RestaurantSystem.peek(world, map_id) == null:
		return "Map \"%s\" has no restaurant" % map_id
	if world.content.customer(segment) == null:
		return "Unknown customer segment \"%s\"" % segment
	if size < MIN_SIZE or size > MAX_SIZE:
		return "Size must be between %d and %d" % [MIN_SIZE, MAX_SIZE]
	if count < MIN_COUNT or count > MAX_COUNT:
		return "Count must be between %d and %d" % [MIN_COUNT, MAX_COUNT]
	return ""


## See [method SimCommand.apply]: [member count] times [method CustomerFlow.spawn],
## or the turned-away bookkeeping when [method CustomerFlow.has_room] says no.
func apply(world: SimWorld) -> void:
	var system: RestaurantSystem = RestaurantSystem.of(world)
	var r: RestaurantState = system.ensure(world, map_id)
	if r == null:
		return
	for i: int in count:
		if not CustomerFlow.has_room(world, system, r, size):
			r.stats.turned_away += 1
			world.events.push(CustomerFlow.EVENT_LEFT, EntityStore.NONE,
					{"map": String(map_id), "reason": "full"})
			continue
		CustomerFlow.spawn(world, system, r, segment, size)


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "segment": String(segment), "size": size, "count": count}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	segment = DataRead.as_string_name(args.get("segment"))
	size = DataRead.as_int(args.get("size"), 2)
	count = DataRead.as_int(args.get("count"), 1)
