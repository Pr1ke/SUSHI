class_name DebugSpawnItemsCommand
extends SimCommand
## Debug and scenarios: creates items at a tile. They go into the buffers of the
## structure there (a storage, respecting its capacity and filters, or the
## export dock's inbox), and whatever doesn't fit lands as loose crates on the
## tile.
## [codeblock]
## {"type": "debug_spawn_items", "args": {"map": "farm", "x": 60, "y": 118,
##   "item": "salmon_portion", "qty": 24, "grade": 1, "freshness": 100}}
## [/codeblock]

## Map id.
var map_id: StringName = &""
## The tile.
var cell: Vector2i = Vector2i.ZERO
## Item id.
var item: StringName = &""
## Units.
var qty: int = 0
## Grade, 0 = C .. 3 = S.
var grade: int = 1
## Freshness, 0..100.
var freshness: float = 100.0


## Spawns [param p_qty] [param p_item] at [param p_cell] of [param p_map].
func _init(p_map: StringName = &"", p_cell: Vector2i = Vector2i.ZERO, p_item: StringName = &"", p_qty: int = 0,
		p_grade: int = 1, p_freshness: float = 100.0) -> void:
	map_id = p_map
	cell = p_cell
	item = p_item
	qty = p_qty
	grade = p_grade
	freshness = p_freshness


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"debug_spawn_items"


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var grid: WorldGrid = world.map(map_id)
	if grid == null:
		return "Unknown map \"%s\"" % map_id
	if not grid.in_bounds(cell.x, cell.y):
		return "Outside the map"
	if world.content.item(item) == null:
		return "Unknown item \"%s\"" % item
	if qty <= 0:
		return "Nothing to spawn"
	if grade < 0 or grade >= BalanceDef.GRADES.size() or freshness < 0.0 or freshness > 100.0:
		return "Grade or freshness out of range"
	if StorageSystem.of(world) == null:
		return "Storage isn't simulated in this world"
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	StorageSystem.of(world).storage_at(world, map_id, cell)
	var docks: DockSystem = DockSystem.of(world)
	if docks != null:
		docks.dock_at(world, map_id, cell)
	var machines: MachineSystem = MachineSystem.of(world)
	if machines != null:
		machines.machine_at(world, map_id, cell)
	var stack: ItemStack = ItemStack.of(item, qty, grade, freshness)
	Inventory.put_at(world, map_id, cell, stack)
	if not stack.is_empty():
		Inventory.drop_loose(world, map_id, cell, [stack] as Array[ItemStack])


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "x": cell.x, "y": cell.y, "item": String(item), "qty": qty, "grade": grade,
			"freshness": freshness}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	cell = Vector2i(DataRead.as_int(args.get("x")), DataRead.as_int(args.get("y")))
	item = DataRead.as_string_name(args.get("item"))
	qty = DataRead.as_int(args.get("qty"))
	grade = DataRead.as_int(args.get("grade"), 1)
	freshness = DataRead.as_float(args.get("freshness"), 100.0)
