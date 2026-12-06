class_name CropSites
extends RefCounted
## Which structures are crop plots and which are wells, read from the grid and
## content (static helpers for [CropSystem] and the crop commands).


## The [member BuildingDef.plot_type] of structure [param plot_id] on
## [param map_id], or [code]&""[/code] when it isn't a plot there.
static func plot_type_of(world: SimWorld, map_id: StringName, plot_id: int) -> StringName:
	var grid: WorldGrid = world.map(map_id)
	var s: PlacedStructure = grid.structure(plot_id) if grid != null else null
	return plot_type(world, s.def_id) if s != null else &""


## "" when [param plot_id] is a plot on [param map_id], else a reason for the player.
static func check_plot(world: SimWorld, map_id: StringName, plot_id: int) -> String:
	if world.map(map_id) == null:
		return "Unknown map \"%s\"" % map_id
	if plot_type_of(world, map_id, plot_id).is_empty():
		return "That isn't a field or a paddy"
	if CropSystem.of(world) == null:
		return "Crops aren't simulated in this world"
	return ""


## True when a well pump keeps a [param p_type] plot over [param rect] on
## [param map_id] moist: fields (not paddies) with a tile within
## [member BalanceDef.well_reach_tiles] of a fresh-water source.
static func well_feeds(world: SimWorld, map_id: StringName, rect: Rect2i, p_type: StringName) -> bool:
	var grid: WorldGrid = world.map(map_id)
	if grid == null or p_type == CropPlot.PADDY:
		return false
	var reach: int = world.content.balance().well_reach_tiles
	for well: Rect2i in wells(world, grid):
		var dx: int = maxi(0, maxi(well.position.x - (rect.end.x - 1), rect.position.x - (well.end.x - 1)))
		var dy: int = maxi(0, maxi(well.position.y - (rect.end.y - 1), rect.position.y - (well.end.y - 1)))
		if maxi(dx, dy) <= reach:
			return true
	return false


## The [member BuildingDef.plot_type] of definition [param def_id], or [code]&""[/code] when it isn't a plot.
static func plot_type(world: SimWorld, def_id: StringName) -> StringName:
	var def: BuildingDef = world.content.building(def_id)
	return def.plot_type if def != null and def.kind == &"plot" else &""


## True when [param def_id] is a fresh-water source (the well pump).
static func is_well(world: SimWorld, def_id: StringName) -> bool:
	var def: BuildingDef = world.content.building(def_id)
	return def != null and def.kind == &"water_source" and def.water == &"fresh"


## The footprints of the wells on [param grid].
static func wells(world: SimWorld, grid: WorldGrid) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	for s: PlacedStructure in grid.structures():
		if is_well(world, s.def_id):
			out.append(s.rect())
	return out


## The entity id of the plot covering [param cell] on [param map_id] (any
## ground-layer structure there), or [constant EntityStore.NONE].
static func plot_id_at(world: SimWorld, map_id: StringName, cell: Vector2i) -> int:
	var grid: WorldGrid = world.map(map_id)
	if grid == null or not grid.in_bounds(cell.x, cell.y):
		return EntityStore.NONE
	return grid.occupant(WorldGrid.Layer.GROUND, cell.x, cell.y)
