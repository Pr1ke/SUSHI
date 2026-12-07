class_name CropPlot
extends RefCounted
## The crop state of one painted plot (a field or a paddy, GDD §8.3), owned by
## [CropSystem]. A plot is the [PlacedStructure] that [PaintAreaCommand] made,
## so [member id] is that structure's entity id and [member rect] its tiles.
##
## Per-tile state lives in parallel packed arrays, indexed row by row inside
## [member rect] (see [method index_of] and [method cell_of]):
## [codeblock]
## var plot: CropPlot = CropSystem.of(world).plot_at(&"farm", Vector2i(70, 126))
## var i: int = plot.index_of(Vector2i(70, 126))
## plot.crop[i]           # &"cucumber", or &"" when empty
## plot.stage_at(i)       # CropPlot.Stage.GROWING
## plot.water[i]          # moisture (field) or water level (paddy), 0..100
## plot.fertility[i]      # 0..100
## plot.bund_mask(cell)   # paddy walls on the tile's outer sides (BUND_* bits)
## [/codeblock]
## Read it from views and other systems; change it only through [CropSystem]
## (its commands). Growth catches up every [constant CropSystem.CADENCE] ticks,
## so stages can lag the clock by up to 1.2 game minutes.

## Growth stages (GDD §8.3). Values are saved: append only.
enum Stage { EMPTY, SEED, SPROUT, GROWING, MATURE, OVERRIPE }
## Names of [enum Stage], in value order (events, the inspector, saves of views).
const STAGE_NAMES: Array[StringName] = [&"empty", &"seed", &"sprout", &"growing", &"mature", &"overripe"]
## Plot type that is flooded instead of watered.
const PADDY: StringName = &"paddy"
## [method bund_mask] bit: a bund runs along the tile's north side (towards -y).
const BUND_NORTH: int = 1
## [method bund_mask] bit: east side (+x).
const BUND_EAST: int = 2
## [method bund_mask] bit: south side (+y).
const BUND_SOUTH: int = 4
## [method bund_mask] bit: west side (-x).
const BUND_WEST: int = 8

## Entity id of the painted area ([PlacedStructure]).
var id: int = 0
## Map it lies on.
var map_id: StringName = &""
## Its building definition ([code]&"field_plot"[/code], [code]&"paddy_plot"[/code]).
var def_id: StringName = &""
## [member BuildingDef.plot_type]: [code]&"field"[/code], [code]&"paddy"[/code], ...
var plot_type: StringName = &""
## The painted tiles.
var rect: Rect2i = Rect2i()
## Crop id per tile; [code]&""[/code] when nothing grows there.
var crop: Array[StringName] = []
## Stage per tile ([enum Stage]), updated whenever growth is advanced.
var stage: PackedByteArray = PackedByteArray()
## Game minutes of growth per tile (mature at [code]grow_days * 1440[/code]).
var growth_min: PackedFloat64Array = PackedFloat64Array()
## Game minutes since the tile's crop matured (overripe after
## [member BalanceDef.overripe_after_hours]).
var mature_min: PackedFloat64Array = PackedFloat64Array()
## Harvests taken from the plant on each tile (regrowing crops).
var harvests: PackedInt32Array = PackedInt32Array()
## Moisture (fields) or water level (paddies) per tile, 0 to 100. A tile is wet
## while it is above 0 (see [method is_wet]).
var water: PackedFloat64Array = PackedFloat64Array()
## Soil fertility per tile, 0 to 100 (CONTENT §3).
var fertility: PackedFloat64Array = PackedFloat64Array()
## Harvested items waiting to be picked up (porters in M1-06, storage in M1-05).
var output: Array[ItemStack] = []
## Fractional units still owed per item id, so reduced yields (60%) add up
## exactly over many harvests.
var yield_carry: Dictionary[StringName, float] = {}
## The plot's state covers the game time up to the start of this tick.
var synced_tick: int = 0
## True when a well pump keeps the plot moist (fields only). Derived from the
## grid by [CropSystem]; not saved.
var well_fed: bool = false


## A plot of [param p_rect] with every tile empty and dry, at [param start_fertility].
static func create(p_id: int, p_map: StringName, p_def: StringName, p_type: StringName, p_rect: Rect2i,
		start_fertility: float, p_tick: int) -> CropPlot:
	var plot: CropPlot = CropPlot.new()
	plot.id = p_id
	plot.map_id = p_map
	plot.def_id = p_def
	plot.plot_type = p_type
	plot.rect = p_rect
	plot.synced_tick = p_tick
	var n: int = p_rect.get_area()
	plot.crop.resize(n)
	plot.crop.fill(&"")
	plot.stage.resize(n)
	plot.growth_min.resize(n)
	plot.mature_min.resize(n)
	plot.harvests.resize(n)
	plot.water.resize(n)
	plot.fertility.resize(n)
	plot.fertility.fill(start_fertility)
	return plot


## Number of tiles.
func tile_count() -> int:
	return crop.size()


## True for a paddy (flooded rather than watered).
func is_paddy() -> bool:
	return plot_type == PADDY


## True when [param cell] lies inside the plot.
func has_cell(cell: Vector2i) -> bool:
	return rect.has_point(cell)


## Index of [param cell] in the per-tile arrays, or -1 when it is outside.
func index_of(cell: Vector2i) -> int:
	if not rect.has_point(cell):
		return -1
	return (cell.y - rect.position.y) * rect.size.x + (cell.x - rect.position.x)


## The map tile of index [param i].
func cell_of(i: int) -> Vector2i:
	@warning_ignore("integer_division")
	return rect.position + Vector2i(i % rect.size.x, i / rect.size.x)


## Indices of the tiles of [param area] inside the plot (the whole plot when
## [param area] is empty), row by row.
func indices_in(area: Rect2i = Rect2i()) -> PackedInt32Array:
	var r: Rect2i = rect if area.size.x <= 0 or area.size.y <= 0 else rect.intersection(area)
	var out: PackedInt32Array = PackedInt32Array()
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			out.append(index_of(Vector2i(x, y)))
	return out


## The [enum Stage] of tile [param i].
func stage_at(i: int) -> int:
	return stage[i]


## True when tile [param i] holds a crop ready to harvest (mature or overripe).
func is_ready(i: int) -> bool:
	return stage[i] >= Stage.MATURE


## True when tile [param i] is moist (field) or flooded (paddy).
func is_wet(i: int) -> bool:
	return well_fed or water[i] > 0.0


## Paddy walls (bunds) around [param cell]: a [code]BUND_*[/code] bit for each
## side that faces out of the plot. Fields have none. Bunds sit on tile edges,
## so they take no plantable tiles; neighbouring paddies each keep their own.
func bund_mask(cell: Vector2i) -> int:
	if not is_paddy() or not rect.has_point(cell):
		return 0
	var mask: int = 0
	if cell.y == rect.position.y:
		mask |= BUND_NORTH
	if cell.x == rect.end.x - 1:
		mask |= BUND_EAST
	if cell.y == rect.end.y - 1:
		mask |= BUND_SOUTH
	if cell.x == rect.position.x:
		mask |= BUND_WEST
	return mask


## Number of tiles at [param wanted] stage.
func count_stage(wanted: int) -> int:
	return stage.count(wanted)


## Units of [param item] waiting in [member output].
func output_count(item: StringName) -> int:
	var total: int = 0
	for s: ItemStack in output:
		if s.item == item:
			total += s.qty
	return total


## Adds [param stack] to [member output], merging it into an equal stack.
func add_output(stack: ItemStack) -> void:
	if stack.is_empty():
		return
	for s: ItemStack in output:
		if s.can_merge(stack):
			s.qty += stack.qty
			return
	output.append(stack.duplicate_stack())


## Removes up to [param max_qty] units of [param item] from [member output] and
## returns them (oldest stacks first). Use [method CropSystem.take_output],
## which also reports it.
func take_output(item: StringName, max_qty: int) -> Array[ItemStack]:
	var taken: Array[ItemStack] = []
	var kept: Array[ItemStack] = []
	var left: int = max_qty
	for s: ItemStack in output:
		if s.item == item and left > 0:
			var part: ItemStack = s.duplicate_stack()
			part.qty = mini(left, s.qty)
			s.qty -= part.qty
			left -= part.qty
			if not part.is_empty():
				taken.append(part)
		if not s.is_empty():
			kept.append(s)
	output = kept
	return taken


## Empties tile [param i] (no crop, growth reset). Water and fertility stay.
func clear_tile(i: int) -> void:
	crop[i] = &""
	stage[i] = Stage.EMPTY
	growth_min[i] = 0.0
	mature_min[i] = 0.0
	harvests[i] = 0


## JSON-safe form (see [method CropSystem.save_state]).
func to_dict() -> Dictionary:
	var crops: Array = []
	for c: StringName in crop:
		crops.append(String(c))
	var out_list: Array = []
	for s: ItemStack in output:
		out_list.append(s.to_dict())
	var carry: Dictionary = {}
	for item: StringName in yield_carry:
		carry[String(item)] = ExactFloat.encode(yield_carry[item])
	return {
		"id": id,
		"map": String(map_id),
		"def": String(def_id),
		"type": String(plot_type),
		"rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y],
		"synced_tick": synced_tick,
		"crop": crops,
		"stage": Array(stage),
		"growth_min": ExactFloat.encode_array(growth_min),
		"mature_min": ExactFloat.encode_array(mature_min),
		"harvests": Array(harvests),
		"water": ExactFloat.encode_array(water),
		"fertility": ExactFloat.encode_array(fertility),
		"output": out_list,
		"yield_carry": carry,
	}


## Rebuilds a plot from [method to_dict] output. Tile arrays of the wrong
## length are padded or cut to the plot's size.
static func from_dict(data: Dictionary) -> CropPlot:
	var r: Array = DataRead.as_array(data.get("rect"))
	var p_rect: Rect2i = Rect2i()
	if r.size() == 4:
		p_rect = Rect2i(DataRead.as_int(r[0]), DataRead.as_int(r[1]), DataRead.as_int(r[2]), DataRead.as_int(r[3]))
	var plot: CropPlot = create(DataRead.as_int(data.get("id")), DataRead.as_string_name(data.get("map")),
			DataRead.as_string_name(data.get("def")), DataRead.as_string_name(data.get("type")), p_rect, 0.0,
			DataRead.as_int(data.get("synced_tick")))
	var n: int = plot.tile_count()
	var crops: Array = DataRead.as_array(data.get("crop"))
	for i: int in mini(n, crops.size()):
		plot.crop[i] = DataRead.as_string_name(crops[i])
	plot.stage = _bytes(DataRead.as_array(data.get("stage")), n)
	plot.growth_min = ExactFloat.decode_array(data.get("growth_min"), n)
	plot.mature_min = ExactFloat.decode_array(data.get("mature_min"), n)
	plot.harvests = _ints(DataRead.as_array(data.get("harvests")), n)
	plot.water = ExactFloat.decode_array(data.get("water"), n)
	plot.fertility = ExactFloat.decode_array(data.get("fertility"), n)
	for value: Variant in DataRead.as_array(data.get("output")):
		plot.output.append(ItemStack.from_dict(DataRead.as_dict(value)))
	var carry: Dictionary = DataRead.as_dict(data.get("yield_carry"))
	for key: Variant in carry:
		plot.yield_carry[StringName(str(key))] = ExactFloat.decode(carry[key])
	return plot


static func _ints(values: Array, n: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(n)
	for i: int in mini(n, values.size()):
		out[i] = DataRead.as_int(values[i])
	return out


static func _bytes(values: Array, n: int) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(n)
	for i: int in mini(n, values.size()):
		out[i] = clampi(DataRead.as_int(values[i]), 0, Stage.OVERRIPE)
	return out
