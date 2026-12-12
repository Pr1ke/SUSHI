class_name InteriorFurniture
extends Node3D
## The placed pieces of a restaurant interior (stations, the pass, seating,
## storage), drawn with the G1 kitchen models (M0-09b) and the M1-09 ones.
## [constant LOOKS] says which models make up each definition, laid out in
## its unrotated footprint; the whole group then turns with the structure's
## rotation. At rotation 0 every piece faces south, into the room.
## Lamps (heat lamps over the pass, warm pools over the tables) are reported
## through [member lamp_added] so the interior light rig can add them.
## Doors are part of the room shell ([InteriorRoom]); unknown definitions get a
## plain box, like the farm's placeholders.
##
## It rebuilds from the grid when built and after ticks that placed or removed
## a structure on its map.

## Emitted for each lamp a piece carries: world position, energy, range.
signal lamp_added(pos: Vector3, energy: float, light_range: float)

## Per definition: a list of [model, x, z, y, yaw] with (x, z) in metres from
## the centre of the unrotated footprint (x along its width, +z = south) and
## yaw in degrees (the Blender pieces face -Z, so 180 turns them south).
const LOOKS: Dictionary[StringName, Array] = {
	&"rice_cooker": [["machine_stand", 0.0, 0.0, 0.0, 0.0], ["machine_rice_cooker", 0.0, 0.0, 0.5, 180.0]],
	&"nigiri_station": [["station_nigiri", 0.0, -0.05, 0.0, 180.0]],
	&"maki_station": [["station_maki", 0.0, -0.05, 0.0, 180.0]],
	&"pass": [["restaurant_pass", 0.0, 0.0, 0.0, 180.0], ["dish_salmon_nigiri", -0.7, 0.05, 0.89, 20.0],
			["dish_salmon_nigiri", 0.4, 0.0, 0.89, -35.0]],
	&"wash_station": [["kitchen_wash_station", 0.0, -0.05, 0.0, 180.0]],
	&"waste_bin": [["kitchen_waste_bin", 0.0, 0.0, 0.0, 180.0]],
	&"fridge": [["kitchen_fridge", 0.0, -0.1, 0.0, 180.0]],
	&"counter": [["restaurant_counter", 0.0, -0.45, 0.0, 180.0],
			["restaurant_stool", -1.5, 0.6, 0.0, 10.0], ["restaurant_stool", -0.5, 0.6, 0.0, 40.0],
			["restaurant_stool", 0.5, 0.6, 0.0, 70.0], ["restaurant_stool", 1.5, 0.6, 0.0, 20.0]],
	&"table_2": [["restaurant_table", 0.0, 0.0, 0.0, 0.0],
			["restaurant_stool", -0.95, 0.0, 0.0, 15.0], ["restaurant_stool", 0.95, 0.0, 0.0, 50.0]],
	&"door": [],
	&"import_hatch": [["kitchen_import_hatch", 0.0, -0.27, 0.0, 180.0]],
}
## Lamps per definition: [x, z, height, energy, range], footprint-local like LOOKS.
const LAMPS: Dictionary[StringName, Array] = {
	&"pass": [[0.0, -0.1, 1.25, 0.9, 2.4]],
	&"table_2": [[0.0, 0.0, 1.7, 1.3, 3.0]],
	&"counter": [[-1.0, 0.0, 1.8, 1.0, 2.8], [1.0, 0.0, 1.8, 1.0, 2.8]],
	&"rice_cooker": [[0.0, 0.6, 1.9, 0.5, 2.2]],
	&"maki_station": [[0.0, 0.6, 1.9, 0.5, 2.4]],
}

## The map drawn.
var map_id: StringName = &""

var _world: SimWorld = null


## Draws the pieces of [param world]'s map [param p_map_id].
func build(world: SimWorld, p_map_id: StringName) -> void:
	_world = world
	map_id = p_map_id
	rebuild()


## Rebuilds every piece from the grid.
func rebuild() -> void:
	for child: Node in get_children():
		child.free()
	var grid: WorldGrid = _world.map(map_id) if _world != null else null
	if grid == null:
		return
	for s: PlacedStructure in grid.structures():
		var node: Node3D = piece(s)
		if node != null:
			add_child(node)


## Number of pieces drawn (tests).
func piece_count() -> int:
	return get_child_count()


## True when ticks [param events] placed or removed something on this map.
func touches_map(events: Array[SimEvent]) -> bool:
	for e: SimEvent in events:
		if (e.type == &"structure_placed" or e.type == &"structure_removed") \
				and StringName(DataRead.as_string(e.data.get("map"))) == map_id:
			return true
	return false


## The node group for structure [param s] (null for doors: the room draws them).
func piece(s: PlacedStructure) -> Node3D:
	var looks: Array = LOOKS.get(s.def_id, [])
	if LOOKS.has(s.def_id) and looks.is_empty():
		return null
	var root: Node3D = Node3D.new()
	root.name = "%s_%d" % [s.def_id, s.id]
	root.position = Vector3(s.origin.x + s.size.x * 0.5, 0.0, s.origin.y + s.size.y * 0.5)
	# Quarter turns clockwise seen from above are negative yaw in Godot.
	root.rotation_degrees = Vector3(0.0, -90.0 * s.rotation, 0.0)
	if looks.is_empty():
		root.add_child(_box(s))
	for entry: Array in looks:
		var model: String = entry[0]
		if not ModelLibrary.exists(model):
			continue
		var n: Node3D = ModelLibrary.instantiate(model)
		n.position = Vector3(DataRead.as_float(entry[1]), DataRead.as_float(entry[3]), DataRead.as_float(entry[2]))
		n.rotation_degrees = Vector3(0.0, DataRead.as_float(entry[4]), 0.0)
		root.add_child(n)
	for lamp: Array in LAMPS.get(s.def_id, []):
		var local: Vector3 = Vector3(DataRead.as_float(lamp[0]), DataRead.as_float(lamp[2]), DataRead.as_float(lamp[1]))
		var world_pos: Vector3 = root.position + local.rotated(Vector3.UP, deg_to_rad(root.rotation_degrees.y))
		lamp_added.emit(world_pos, DataRead.as_float(lamp[3]), DataRead.as_float(lamp[4]))
	return root


func _box(s: PlacedStructure) -> MeshInstance3D:
	var def: PlaceableDef = _world.content.placeable(s.def_id)
	var size: Vector2i = def.size if def != null else s.size
	var st: SurfaceTool = PaletteBoxes.begin()
	PaletteBoxes.box(st, Vector3(-size.x * 0.5 + 0.1, 0.0, -size.y * 0.5 + 0.1),
			Vector3(size.x * 0.5 - 0.1, 0.9, size.y * 0.5 - 0.1), "wood_light:2", "wood_light")
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = PaletteBoxes.commit(st)
	return mi
