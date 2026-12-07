class_name RemoveStructureCommand
extends SimCommand
## Removes a structure (or a painted area) from a map and frees its tiles.
## [codeblock]
## SimDriver.push_command(RemoveStructureCommand.new(&"farm", structure_id))
## [/codeblock]
## The owner gets back [member BalanceDef.refund_fraction] (50%) of the coins
## actually paid for it ([member PlacedStructure.paid]; 0 for pieces that came free with
## the game), filed as [code]refund[/code]. A building that links an interior
## map (the shack facade) can't be removed. Neither can a building marked
## [member BuildingDef.fixed] (the front door). Pushes [code]structure_removed[/code]
## (entity = the id; data [code]map, def, refund[/code]) and destroys the entity.

## Map id.
var map_id: StringName = &""
## Entity id of the structure.
var structure_id: int = EntityStore.NONE


## A command removing [param p_id] from map [param p_map].
func _init(p_map: StringName = &"", p_id: int = EntityStore.NONE) -> void:
	map_id = p_map
	structure_id = p_id


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"remove_structure"


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var grid: WorldGrid = world.map(map_id)
	if grid == null:
		return "Unknown map \"%s\"" % map_id
	var s: PlacedStructure = grid.structure(structure_id)
	if s == null:
		return "Nothing to remove"
	if not s.interior_map_id.is_empty():
		return "A restaurant can't be removed"
	var building: BuildingDef = world.content.building(s.def_id)
	if building != null and building.fixed:
		return "%s is part of the room and can't be removed" % building.name
	return ""


## The coins given back for removing [param s]: the refund fraction of what was
## paid for it, rounded down. Pieces that came free (new game, scenarios) pay 0.
static func refund_for(world: SimWorld, s: PlacedStructure) -> int:
	return floori(s.paid * world.content.balance().refund_fraction)


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var s: PlacedStructure = world.map(map_id).remove_structure(structure_id)
	var refund: int = refund_for(world, s)
	world.entities.destroy(structure_id)
	WalletSystem.add(world, refund, type_id())
	world.events.push(&"structure_removed", structure_id,
			{"map": String(map_id), "def": String(s.def_id), "refund": refund})


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "id": structure_id}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	structure_id = DataRead.as_int(args.get("id"))
