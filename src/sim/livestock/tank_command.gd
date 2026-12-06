@abstract
class_name TankCommand
extends SimCommand
## Base of the commands that act on one tank (D4: the map id comes first).
##
## The tank is named by its structure id ([member tank_id]), or, when that is 0,
## by any tile of its footprint ([member at]). Scenarios use the tile form, since
## ids depend on placement order:
## [codeblock]
## {"type": "stock_fry", "args": {"map": "farm", "x": 42, "y": 116, "species": "salmon", "count": 20}}
## {"type": "stock_fry", "args": {"map": "farm", "tank": 12, "species": "salmon", "count": 20}}
## [/codeblock]

## Map id ([code]&"farm"[/code]).
var map_id: StringName = &""
## Structure id of the tank, or 0 to use [member at].
var tank_id: int = EntityStore.NONE
## A tile of the tank's footprint (used when [member tank_id] is 0).
var at: Vector2i = Vector2i(-1, -1)


## The tank's structure id (resolving [member at]), or 0.
func resolve_tank(world: SimWorld) -> int:
	if tank_id != EntityStore.NONE:
		return tank_id
	var grid: WorldGrid = world.map(map_id)
	if grid == null or not grid.in_bounds(at.x, at.y):
		return EntityStore.NONE
	return grid.occupant(WorldGrid.Layer.BUILDING, at.x, at.y)


## "" when the command names a tank on its map, else the reason.
func check_tank(world: SimWorld) -> String:
	var grid: WorldGrid = world.map(map_id)
	if grid == null:
		return "Unknown map \"%s\"" % map_id
	if LivestockSystem.of(world) == null:
		return "No livestock system"
	var s: PlacedStructure = grid.structure(resolve_tank(world))
	if s == null:
		return "There is no tank there"
	if not LivestockSystem.is_container(world, s.def_id):
		var def: PlaceableDef = world.content.placeable(s.def_id)
		return "%s is not a tank" % (def.name if def != null else String(s.def_id))
	return ""


## The tank's registered state, created on demand: for [method SimCommand.apply]. Call
## after [method check_tank] passed.
func tank_state(world: SimWorld) -> TankState:
	return LivestockSystem.of(world).ensure_tank(world, map_id, resolve_tank(world))


## The map and tank arguments of [method SimCommand.args_to_dict].
func tank_args() -> Dictionary:
	if tank_id != EntityStore.NONE:
		return {"map": String(map_id), "tank": tank_id}
	return {"map": String(map_id), "x": at.x, "y": at.y}


## Reads the arguments written by [method tank_args].
func read_tank_args(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	tank_id = DataRead.as_int(args.get("tank"))
	at = Vector2i(DataRead.as_int(args.get("x"), -1), DataRead.as_int(args.get("y"), -1))


## The tank's state without registering it (a fresh empty tank when the system
## hasn't seen it yet): for [method SimCommand.validate], which must not change
## the world. Call after [method check_tank] passed.
func tank_view(world: SimWorld) -> TankState:
	return LivestockSystem.of(world).peek_tank(world, map_id, resolve_tank(world))
