class_name PlaceStructureCommand
extends SimCommand
## Places one machine or building on a map and pays its price (TECH §4.1).
## [codeblock]
## SimDriver.push_command(PlaceStructureCommand.new(&"farm", &"round_tank", Vector2i(50, 120), 1))
## [/codeblock]
## [member origin] is the min corner of the footprint [b]after[/b] rotation (the
## same convention as [method TileCursor.ghost_origin]). Painted plots use
## [PaintAreaCommand]. Views dry-run [method validate] for the green/red ghost.
## On success it pushes [code]structure_placed[/code] (entity = the new id; data
## [code]map, def, origin, size, rotation[/code]) and [code]coins_changed[/code].

## Map id ([code]&"farm"[/code]).
var map_id: StringName = &""
## Id of the [PlaceableDef] (machine or building).
var def_id: StringName = &""
## Min corner of the rotated footprint, in tiles.
var origin: Vector2i = Vector2i.ZERO
## Quarter turns clockwise, 0 to 3.
var rotation: int = 0
## After [method apply]: the new structure's entity id. Not serialized.
var placed_id: int = EntityStore.NONE


## A command placing [param p_def] at [param p_origin] on map [param p_map].
func _init(p_map: StringName = &"", p_def: StringName = &"", p_origin: Vector2i = Vector2i.ZERO,
		p_rotation: int = 0) -> void:
	map_id = p_map
	def_id = p_def
	origin = p_origin
	rotation = p_rotation


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"place_structure"


## The tiles it would cover, or an empty rect when the definition is unknown.
func footprint(world: SimWorld) -> Rect2i:
	var def: PlaceableDef = world.content.placeable(def_id)
	if def == null:
		return Rect2i()
	return WorldGrid.footprint_rect(origin, def.size, rotation)


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var grid: WorldGrid = world.map(map_id)
	if grid == null:
		return "Unknown map \"%s\"" % map_id
	if rotation < 0 or rotation > 3:
		return "Invalid rotation %d" % rotation
	var def: PlaceableDef = world.content.placeable(def_id)
	var reason: String = Placement.check_buildable(def, def_id)
	if not reason.is_empty():
		return reason
	if def.is_paintable():
		return "%s is painted as an area" % def.name
	reason = Placement.check_footprint(world, grid, def, footprint(world))
	if not reason.is_empty():
		return reason
	return Placement.check_cost(world, def.cost)


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var def: PlaceableDef = world.content.placeable(def_id)
	var s: PlacedStructure = Placement.build(world, world.map(map_id), def, footprint(world), rotation)
	placed_id = s.id
	var price: int = maxi(def.cost, 0)
	s.paid = price
	WalletSystem.spend(world, price, type_id())


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "def": String(def_id), "x": origin.x, "y": origin.y, "rotation": rotation}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	def_id = DataRead.as_string_name(args.get("def"))
	origin = Vector2i(DataRead.as_int(args.get("x")), DataRead.as_int(args.get("y")))
	rotation = DataRead.as_int(args.get("rotation"))
