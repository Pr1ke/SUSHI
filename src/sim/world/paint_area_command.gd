class_name PaintAreaCommand
extends SimCommand
## Paints a rectangle of a plot type (a field, a paddy) onto the ground layer of
## a map (GDD §8.3). The area becomes one structure covering the rectangle, so
## [RemoveStructureCommand] removes it whole; crops keep per-tile state keyed by
## that entity (M1-03). Price = [member PlaceableDef.cost] per tile.
## [codeblock]
## SimDriver.push_command(PaintAreaCommand.new(&"farm", &"paddy_plot", Rect2i(70, 100, 6, 6)))
## [/codeblock]

## Largest area one command may paint, in tiles.
const MAX_TILES: int = 4096

## Map id.
var map_id: StringName = &""
## Id of a paintable [BuildingDef] ([method PlaceableDef.is_paintable]).
var def_id: StringName = &""
## The painted tiles.
var rect: Rect2i = Rect2i()
## After [method apply]: the new area's entity id. Not serialized.
var placed_id: int = EntityStore.NONE


## A command painting [param p_def] over [param p_rect] on map [param p_map].
func _init(p_map: StringName = &"", p_def: StringName = &"", p_rect: Rect2i = Rect2i()) -> void:
	map_id = p_map
	def_id = p_def
	rect = p_rect


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"paint_area"


## The total price in coins (0 when the definition is unknown).
func total_cost(world: SimWorld) -> int:
	var def: PlaceableDef = world.content.placeable(def_id)
	return def.cost * rect.get_area() if def != null and def.has_cost() else 0


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var grid: WorldGrid = world.map(map_id)
	if grid == null:
		return "Unknown map \"%s\"" % map_id
	if rect.size.x <= 0 or rect.size.y <= 0:
		return "The area is empty"
	if rect.get_area() > MAX_TILES:
		return "The area is too large (at most %d tiles)" % MAX_TILES
	var def: PlaceableDef = world.content.placeable(def_id)
	var reason: String = Placement.check_buildable(def, def_id)
	if not reason.is_empty():
		return reason
	if not def.is_paintable():
		return "%s can't be painted" % def.name
	reason = Placement.check_footprint(world, grid, def, rect)
	if not reason.is_empty():
		return reason
	return Placement.check_cost(world, total_cost(world))


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var def: PlaceableDef = world.content.placeable(def_id)
	var cost: int = total_cost(world)
	var s: PlacedStructure = Placement.build(world, world.map(map_id), def, rect, 0)
	s.paid = cost
	placed_id = s.id
	WalletSystem.spend(world, cost, type_id())


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "def": String(def_id), "x": rect.position.x, "y": rect.position.y,
			"w": rect.size.x, "h": rect.size.y}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	def_id = DataRead.as_string_name(args.get("def"))
	rect = Rect2i(DataRead.as_int(args.get("x")), DataRead.as_int(args.get("y")),
			DataRead.as_int(args.get("w")), DataRead.as_int(args.get("h")))
