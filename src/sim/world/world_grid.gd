class_name WorldGrid
extends RefCounted
## The tiles of one map (TECH §4.1): terrain, one occupant id per layer, land
## plot ownership, and the structures standing on it.
##
## A [SimWorld] holds several maps by id ([member SimWorld.maps]): the open-air
## farm ([constant KIND_OUTDOOR], [code]&"farm"[/code]) and, from M1-09, one
## closed interior per restaurant ([constant KIND_INTERIOR]). Every map
## simulates all the time; only the view switches between them.
## [codeblock]
## var farm: WorldGrid = world.map(&"farm")
## farm.terrain_at(10, 20)                   # WorldGrid.Terrain.LAND
## farm.occupant(WorldGrid.Layer.BUILDING, 10, 20)   # entity id, 0 = free
## farm.structure(id).def_id                 # &"round_tank"
## farm.is_tile_owned(10, 20)
## [/codeblock]
## Tile (x, y): x runs east, y runs south; index = y * width + x. Hot data is in
## packed arrays. Occupancy is not saved: it is rebuilt from the structures.
##
## Change the grid through commands ([PlaceStructureCommand],
## [RemoveStructureCommand], [PaintAreaCommand], [BuyLandPlotCommand]); the
## mutators here do no validation (see [Placement]).

## Terrain types (TECH §4.1): the farm uses SEA..ROAD, interiors FLOOR and WALL.
## Values are saved: append new ones at the end, never reorder.
enum Terrain { SEA, SHALLOW, SAND, LAND, ROCK, ROAD, FLOOR, WALL }
## Names of [enum Terrain] used in data and messages, in value order.
const TERRAIN_NAMES: Array[StringName] = [&"sea", &"shallow", &"sand", &"land", &"rock", &"road", &"floor", &"wall"]
## Occupancy layers (TECH §4.1). A tile holds at most one structure per layer.
enum Layer { GROUND, BUILDING, PIPE, BELT }
## Names of [enum Layer] used in data and saves, in value order.
const LAYER_NAMES: Array[StringName] = [&"ground", &"building", &"pipe", &"belt"]
## An open-air map, sold in land plots (the farm).
const KIND_OUTDOOR: StringName = &"outdoor"
## A closed interior map (a restaurant, D4): floor and wall terrain, no land
## plots. Hook only: M1-09 adds its expandable
## room bounds; until then every tile of an interior counts as owned.
const KIND_INTERIOR: StringName = &"interior"
## Allowed values of [member kind].
const KINDS: Array[StringName] = [KIND_OUTDOOR, KIND_INTERIOR]

## Stable map id, the key in [member SimWorld.maps].
var id: StringName = &""
## [constant KIND_OUTDOOR] or [constant KIND_INTERIOR].
var kind: StringName = KIND_OUTDOOR
## Size in tiles.
var size: Vector2i = Vector2i.ZERO
## Edge length of a land plot in tiles (32 on the farm); 0 means the map has no
## land plots and every tile counts as owned.
var plot_size: int = 0

var _terrain: PackedByteArray = PackedByteArray()
var _layers: Array[PackedInt32Array] = []
var _owned: PackedByteArray = PackedByteArray()
var _structures: Dictionary[int, PlacedStructure] = {}


## A map of [param p_size] tiles filled with [param fill] terrain, nothing built
## and no plot owned.
func _init(p_id: StringName = &"", p_size: Vector2i = Vector2i.ZERO, p_kind: StringName = KIND_OUTDOOR,
		p_plot_size: int = 0, fill: int = Terrain.LAND) -> void:
	id = p_id
	kind = p_kind
	size = Vector2i(maxi(p_size.x, 0), maxi(p_size.y, 0))
	plot_size = maxi(p_plot_size, 0)
	var n: int = size.x * size.y
	_terrain.resize(n)
	_terrain.fill(fill)
	for i: int in LAYER_NAMES.size():
		var layer: PackedInt32Array = PackedInt32Array()
		layer.resize(n)
		_layers.append(layer)
	var plots: Vector2i = plot_grid_size()
	_owned.resize(plots.x * plots.y)


# --- tiles ----------------------------------------------------------------------

## True when tile (x, y) is on the map.
func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < size.x and y < size.y


## True when every tile of [param rect] is on the map (and it isn't empty).
func contains_rect(rect: Rect2i) -> bool:
	return rect.size.x > 0 and rect.size.y > 0 and in_bounds(rect.position.x, rect.position.y) \
			and in_bounds(rect.end.x - 1, rect.end.y - 1)


## The [enum Terrain] of tile (x, y), which must be on the map.
func terrain_at(x: int, y: int) -> int:
	return _terrain[y * size.x + x]


## Sets the terrain of tile (x, y) (digging, clearing rocks; map building).
func set_terrain(x: int, y: int, terrain: int) -> void:
	_terrain[y * size.x + x] = terrain


## Replaces the whole terrain with [param tiles] (row-major, one byte per tile).
## Returns false, and changes nothing, when the length doesn't match the size.
func set_all_terrain(tiles: PackedByteArray) -> bool:
	if tiles.size() != size.x * size.y:
		return false
	_terrain = tiles.duplicate()
	return true


## Number of tiles of [param terrain].
func count_terrain(terrain: int) -> int:
	return _terrain.count(terrain)


## The entity occupying tile (x, y) on [param layer], or [constant EntityStore.NONE].
func occupant(layer: int, x: int, y: int) -> int:
	return _layers[layer][y * size.x + x]


## The name of [param terrain] ("sea"), or "?" for an unknown value.
static func terrain_name(terrain: int) -> StringName:
	return TERRAIN_NAMES[terrain] if terrain >= 0 and terrain < TERRAIN_NAMES.size() else &"?"


## The [enum Terrain] value named [param name], or -1.
static func terrain_from_name(name: StringName) -> int:
	return TERRAIN_NAMES.find(name)


# --- land plots ----------------------------------------------------------------

## True when the map is sold in land plots.
func has_plots() -> bool:
	return plot_size > 0


## Number of plots along x and y (partial plots at the edges count).
func plot_grid_size() -> Vector2i:
	if plot_size <= 0:
		return Vector2i.ZERO
	return Vector2i(ceili(float(size.x) / plot_size), ceili(float(size.y) / plot_size))


## True when [param plot] is a plot coordinate of this map.
func has_plot(plot: Vector2i) -> bool:
	var plots: Vector2i = plot_grid_size()
	return plot.x >= 0 and plot.y >= 0 and plot.x < plots.x and plot.y < plots.y


## The plot holding tile (x, y).
func plot_of(x: int, y: int) -> Vector2i:
	return Vector2i(floori(float(x) / plot_size), floori(float(y) / plot_size)) if plot_size > 0 else Vector2i.ZERO


## The tiles of [param plot] (clipped to the map).
func plot_rect(plot: Vector2i) -> Rect2i:
	return Rect2i(plot * plot_size, Vector2i(plot_size, plot_size)).intersection(Rect2i(Vector2i.ZERO, size))


## True when the player owns [param plot].
func is_plot_owned(plot: Vector2i) -> bool:
	if not has_plot(plot):
		return false
	return _owned[plot.y * plot_grid_size().x + plot.x] != 0


## Sets the ownership of [param plot] (ignored when it isn't a plot of this map).
func set_plot_owned(plot: Vector2i, owned: bool) -> void:
	if has_plot(plot):
		_owned[plot.y * plot_grid_size().x + plot.x] = 1 if owned else 0


## Owned plots, row by row.
func owned_plots() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var plots: Vector2i = plot_grid_size()
	for i: int in _owned.size():
		if _owned[i] != 0:
			@warning_ignore("integer_division")
			out.append(Vector2i(i % plots.x, i / plots.x))
	return out


## True when the player may build on tile (x, y): its plot is owned, or the map
## has no plots. (Hook: interior maps will check their room bounds here, M1-09.)
func is_tile_owned(x: int, y: int) -> bool:
	if not in_bounds(x, y):
		return false
	if plot_size <= 0:
		return true
	return is_plot_owned(plot_of(x, y))


## True when an owned plot shares an edge with [param plot].
func borders_owned_plot(plot: Vector2i) -> bool:
	for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if is_plot_owned(plot + d):
			return true
	return false


# --- structures ------------------------------------------------------------------

## The structure with entity [param entity_id], or null.
func structure(entity_id: int) -> PlacedStructure:
	return _structures.get(entity_id, null)


## True when entity [param entity_id] stands on this map.
func has_structure(entity_id: int) -> bool:
	return _structures.has(entity_id)


## Every structure, by ascending id.
func structures() -> Array[PlacedStructure]:
	var ids: Array[int] = []
	ids.assign(_structures.keys())
	ids.sort()
	var out: Array[PlacedStructure] = []
	for i: int in ids:
		out.append(_structures[i])
	return out


## Structures of definition [param def_id], by ascending id.
func structures_of(def_id: StringName) -> Array[PlacedStructure]:
	var out: Array[PlacedStructure] = []
	for s: PlacedStructure in structures():
		if s.def_id == def_id:
			out.append(s)
	return out


## Number of structures.
func structure_count() -> int:
	return _structures.size()


## Adds [param s] and marks its tiles on its layer. No validation: commands check
## first ([Placement]). Tiles already taken on that layer are overwritten.
func add_structure(s: PlacedStructure) -> void:
	_structures[s.id] = s
	_fill(s.layer, s.rect(), s.id)


## Removes the structure [param entity_id] and frees its tiles. Returns it, or
## null when it isn't on this map.
func remove_structure(entity_id: int) -> PlacedStructure:
	var s: PlacedStructure = _structures.get(entity_id, null)
	if s == null:
		return null
	_structures.erase(entity_id)
	var layer: PackedInt32Array = _layers[s.layer]
	var r: Rect2i = s.rect().intersection(Rect2i(Vector2i.ZERO, size))
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			if layer[y * size.x + x] == entity_id:
				layer[y * size.x + x] = EntityStore.NONE
	return s


func _fill(layer_index: int, rect: Rect2i, value: int) -> void:
	var layer: PackedInt32Array = _layers[layer_index]
	var r: Rect2i = rect.intersection(Rect2i(Vector2i.ZERO, size))
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			layer[y * size.x + x] = value


# --- footprints and rotation ----------------------------------------------------

## Footprint size after [param rotation] quarter turns: odd turns swap width and
## depth.
static func rotated_size(footprint: Vector2i, rotation: int) -> Vector2i:
	return Vector2i(footprint.y, footprint.x) if posmod(rotation, 2) == 1 else footprint


## The tiles covered by a [param footprint] (before rotation) turned
## [param rotation] times, with its min corner at [param origin].
static func footprint_rect(origin: Vector2i, footprint: Vector2i, rotation: int) -> Rect2i:
	return Rect2i(origin, rotated_size(footprint, rotation))


## Where tile [param local] of an unrotated [param footprint] ends up, relative to
## the min corner, after [param rotation] quarter turns clockwise seen from
## above (x east, y south: east turns into south). Machines use it for ports.
static func rotate_offset(local: Vector2i, footprint: Vector2i, rotation: int) -> Vector2i:
	match posmod(rotation, 4):
		1:
			return Vector2i(footprint.y - 1 - local.y, local.x)
		2:
			return Vector2i(footprint.x - 1 - local.x, footprint.y - 1 - local.y)
		3:
			return Vector2i(local.y, footprint.x - 1 - local.x)
	return local


# --- save -------------------------------------------------------------------------

## JSON-safe form: terrain as run-length pairs [value, count, ...], owned plots
## as plot indices, and the structures by id. Occupancy is rebuilt on load.
func to_dict() -> Dictionary:
	var structure_list: Array = []
	for s: PlacedStructure in structures():
		structure_list.append(s.to_dict())
	var owned: Array = []
	for i: int in _owned.size():
		if _owned[i] != 0:
			owned.append(i)
	return {
		"id": String(id),
		"kind": String(kind),
		"size": [size.x, size.y],
		"plot_size": plot_size,
		"terrain": encode_runs(_terrain),
		"owned_plots": owned,
		"structures": structure_list,
	}


## Rebuilds a map from [method to_dict] output.
static func from_dict(data: Dictionary) -> WorldGrid:
	var size_list: Array = DataRead.as_array(data.get("size"))
	var map_size: Vector2i = Vector2i.ZERO
	if size_list.size() == 2:
		map_size = Vector2i(DataRead.as_int(size_list[0]), DataRead.as_int(size_list[1]))
	var grid: WorldGrid = WorldGrid.new(DataRead.as_string_name(data.get("id")), map_size,
			DataRead.as_string_name(data.get("kind"), KIND_OUTDOOR), DataRead.as_int(data.get("plot_size")))
	if not grid.set_all_terrain(decode_runs(DataRead.as_array(data.get("terrain")))):
		push_error("WorldGrid.from_dict: map '%s' terrain doesn't match its size" % grid.id)
	for value: Variant in DataRead.as_array(data.get("owned_plots")):
		var index: int = DataRead.as_int(value, -1)
		if index >= 0 and index < grid._owned.size():
			grid._owned[index] = 1
	for value: Variant in DataRead.as_array(data.get("structures")):
		grid.add_structure(PlacedStructure.from_dict(DataRead.as_dict(value)))
	return grid


## Run-length pairs [value, count, value, count, ...] of [param bytes].
static func encode_runs(bytes: PackedByteArray) -> Array:
	var out: Array = []
	var i: int = 0
	while i < bytes.size():
		var value: int = bytes[i]
		var j: int = i + 1
		while j < bytes.size() and bytes[j] == value:
			j += 1
		out.append(value)
		out.append(j - i)
		i = j
	return out


## The bytes of [method encode_runs] output (JSON floats are accepted).
static func decode_runs(runs: Array) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	for k: int in range(0, runs.size() - 1, 2):
		var value: int = DataRead.as_int(runs[k])
		var count: int = DataRead.as_int(runs[k + 1])
		var start: int = out.size()
		out.resize(start + count)
		for i: int in range(start, start + count):
			out[i] = value
	return out
