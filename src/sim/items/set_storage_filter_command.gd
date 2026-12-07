class_name SetStorageFilterCommand
extends SimCommand
## Sets which items a storage building accepts (GDD §8.5). An empty list
## accepts everything. Items already inside stay until they are taken out.
## [codeblock]
## SimDriver.push_command(SetStorageFilterCommand.new(&"farm", cell, [&"salmon_portion", &"salmon"]))
## [/codeblock]
## Log args: [code]{"map", "x", "y", "items": [...]}[/code].

## Map id.
var map_id: StringName = &""
## Any tile of the storage (storages are found by tile, not by entity id).
var cell: Vector2i = Vector2i.ZERO
## Accepted item ids; empty = everything.
var items: Array[StringName] = []


## Sets the filter of the storage at [param p_cell] on [param p_map].
func _init(p_map: StringName = &"", p_cell: Vector2i = Vector2i.ZERO, p_items: Array[StringName] = []) -> void:
	map_id = p_map
	cell = p_cell
	items = p_items.duplicate()


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"set_storage_filter"


## Entity id of the storage at [member cell], or [constant EntityStore.NONE].
func storage_id(world: SimWorld) -> int:
	var grid: WorldGrid = world.map(map_id)
	if grid == null or not grid.in_bounds(cell.x, cell.y):
		return EntityStore.NONE
	var s: PlacedStructure = grid.structure(grid.occupant(WorldGrid.Layer.BUILDING, cell.x, cell.y))
	return s.id if s != null and StorageSystem.is_storage(world, s.def_id) else EntityStore.NONE


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	if world.map(map_id) == null:
		return "Unknown map \"%s\"" % map_id
	if StorageSystem.of(world) == null:
		return "Storage isn't simulated in this world"
	if storage_id(world) == EntityStore.NONE:
		return "That isn't a storage"
	for item: StringName in items:
		if world.content.item(item) == null:
			return "Unknown item \"%s\"" % item
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var st: StorageSystem = StorageSystem.of(world)
	st.storage_at(world, map_id, cell)
	st.set_filter(world, storage_id(world), items)


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	var names: Array = []
	for item: StringName in items:
		names.append(String(item))
	return {"map": String(map_id), "x": cell.x, "y": cell.y, "items": names}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	cell = Vector2i(DataRead.as_int(args.get("x")), DataRead.as_int(args.get("y")))
	items = []
	for value: Variant in DataRead.as_array(args.get("items")):
		items.append(DataRead.as_string_name(value))
