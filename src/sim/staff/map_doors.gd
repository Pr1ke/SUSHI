class_name MapDoors
extends RefCounted
## The door tiles between maps (M1-06, design M1-06 §5): where a staff member
## leaves one map for another and appears on the other side. Static helpers used
## by [class StaffSystem] (with [class StaffTransfer]).
##
## The outdoor side of a link is the entry tile of the facade that joins the
## interior: the structure on the outdoor map whose `interior_map_id` names the
## interior and whose def kind is `restaurant` (the export dock also carries an
## `interior_map_id`, so the kind is always checked). The entry tile is
## [member BuildingDef.entry], or the first work tile of the facade when it has
## none. The interior side is the map's [member MapDef.staff_entrance].


## The tile on `from_map` where a member leaves toward `to_map` (one hop; see
## [method next_hop]). (-1, -1) if none.
static func exit_tile(world: SimWorld, from_map: StringName, to_map: StringName) -> Vector2i:
	var from_grid: WorldGrid = world.map(from_map)
	if from_grid != null and from_grid.kind == WorldGrid.KIND_OUTDOOR:
		return _facade_entry(world, from_map, to_map)
	return _staff_entrance(world, from_map)


## The tile on `to_map` where a member arriving from `from_map` appears.
## (-1, -1) if none.
static func arrival_tile(world: SimWorld, to_map: StringName, from_map: StringName) -> Vector2i:
	var to_grid: WorldGrid = world.map(to_map)
	if to_grid != null and to_grid.kind == WorldGrid.KIND_OUTDOOR:
		return _facade_entry(world, to_map, from_map)
	return _staff_entrance(world, to_map)


## The next map on the way from `from_map` to `to_map`: `to_map` itself when
## either is outdoor, else the first outdoor map in sorted ids (`&""` when the
## world has none, e.g. an interior-only world).
static func next_hop(world: SimWorld, from_map: StringName, to_map: StringName) -> StringName:
	var from_grid: WorldGrid = world.map(from_map)
	var to_grid: WorldGrid = world.map(to_map)
	if (from_grid != null and from_grid.kind == WorldGrid.KIND_OUTDOOR) \
			or (to_grid != null and to_grid.kind == WorldGrid.KIND_OUTDOOR):
		return to_map
	var ids: Array[StringName] = world.map_ids()
	ids.sort()
	for id: StringName in ids:
		var grid: WorldGrid = world.map(id)
		if grid != null and grid.kind == WorldGrid.KIND_OUTDOOR:
			return id
	return &""


## The world entry tile of facade structure `s`: [member BuildingDef.entry]
## turned into a world tile, or the first work tile of its rect
## ([method PathGrid.work_tiles]) when the def has no entry. Vector2i(-1, -1)
## when there is neither.
static func entry_tile(world: SimWorld, s: PlacedStructure) -> Vector2i:
	var def: BuildingDef = world.content.building(s.def_id)
	if def != null and def.entry != Vector2i(-1, -1):
		return s.origin + WorldGrid.rotate_offset(def.entry, def.size, s.rotation)
	var staff: StaffSystem = StaffSystem.of(world)
	if staff == null:
		return Vector2i(-1, -1)
	for map_id: StringName in world.map_ids():
		if world.map(map_id).structure(s.id) == null:
			continue
		var grid: PathGrid = staff.planner.grid(world, map_id)
		if grid == null:
			return Vector2i(-1, -1)
		var tiles: Array[Vector2i] = grid.work_tiles(s.rect(), s.origin)
		return tiles[0] if not tiles.is_empty() else Vector2i(-1, -1)
	return Vector2i(-1, -1)


## The entry tile of the facade on `outdoor_map` whose `interior_map_id` is
## `interior` and whose def kind is `restaurant` (lowest id wins). (-1, -1).
static func _facade_entry(world: SimWorld, outdoor_map: StringName, interior: StringName) -> Vector2i:
	var grid: WorldGrid = world.map(outdoor_map)
	if grid == null:
		return Vector2i(-1, -1)
	for s: PlacedStructure in grid.structures():
		if s.interior_map_id != interior:
			continue
		var def: BuildingDef = world.content.building(s.def_id)
		if def == null or def.kind != &"restaurant":
			continue
		return entry_tile(world, s)
	return Vector2i(-1, -1)


## The [member MapDef.staff_entrance] of `map_id`; (-1, -1) when the map or its
## definition has none.
static func _staff_entrance(world: SimWorld, map_id: StringName) -> Vector2i:
	var def: MapDef = world.content.map_def(map_id)
	return def.staff_entrance if def != null else Vector2i(-1, -1)
