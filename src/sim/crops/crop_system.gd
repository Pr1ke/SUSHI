class_name CropSystem
extends ItemHolderSystem
## Fields and paddies (GDD §8.3, CONTENT §3): per-tile crops, growth, water,
## fertility and harvests, on every map. Slot 6 of the tick order.
##
## Plots are the areas painted with [PaintAreaCommand] (any building of kind
## [code]plot[/code]; its [member BuildingDef.plot_type] says field or paddy).
## The system keeps one [CropPlot] per painted area, keyed by the area's entity
## id. It finds new and removed areas through [code]structure_placed[/code] /
## [code]structure_removed[/code] events, and reads the whole grid on its first
## tick and after a load (starting areas push no events).
## [codeblock]
## var crops: CropSystem = CropSystem.of(world)
## var plot: CropPlot = crops.plot_at(world, &"farm", cell)
## crops.tile_info(world, &"farm", cell)      # inspector: crop, stage, water...
## crops.take_output(world, plot.id, &"cucumber", 10)   # porters, storage
## [/codeblock]
## Commands: [PlantCropCommand], [HarvestPlotCommand], [WaterPlotCommand],
## [FloodPaddyCommand], [ClearCropCommand]. The rules are in [CropGrowth].
##
## Watering placeholders until M2-03 irrigation: fields are watered by hand
## ([WaterPlotCommand], an Owner job from M1-06) or kept moist by a well pump
## within [member BalanceDef.well_reach_tiles]; paddies are flooded by hand
## ([FloodPaddyCommand]). Moisture and flood water run out over time.
##
## Growth is caught up every [constant CADENCE] ticks per plot (staggered by id)
## and before every command touches a plot, so the cost per tick stays flat.

## System id (and save key).
const ID: StringName = &"crops"
## Each plot advances once every this many ticks (1.2 game minutes).
const CADENCE: int = 10
## Data: map, crop, tiles, cost.
const EVENT_PLANTED: StringName = &"crop_planted"
## Data: map, items (Array of [method ItemStack.to_dict]), tiles, cleared, cells (Array[Vector2i]).
const EVENT_HARVESTED: StringName = &"crop_harvested"
## Data: map. A field was watered by hand.
const EVENT_WATERED: StringName = &"plot_watered"
## Data: map. A paddy was flooded.
const EVENT_FLOODED: StringName = &"paddy_flooded"
## Data: map, tiles. Crops were uprooted.
const EVENT_CLEARED: StringName = &"crop_cleared"
## Data: map, tiles. Growth changed the stage of some tiles (views refresh the plot).
const EVENT_STAGES_CHANGED: StringName = &"crop_stages_changed"
## Data: map, tiles. Tiles became ready to harvest.
const EVENT_MATURED: StringName = &"crop_matured"
## Data: map, tiles. Ready tiles turned overripe and start losing quality.
const EVENT_OVERRIPE: StringName = &"crop_overripe"
## Data: map, tiles. Planted tiles ran out of water and stopped growing.
const EVENT_DRIED: StringName = &"plot_dried"
## Data: map, item, qty. Items were taken from a plot's output.
const EVENT_OUTPUT_TAKEN: StringName = &"crop_output_taken"
## Data: map, lost (Array of [method ItemStack.to_dict]). The area was removed;
## its output was put down as loose crates on its first tile ([Inventory]), so
## [code]lost[/code] is empty unless the world has no [StorageSystem].
const EVENT_PLOT_REMOVED: StringName = &"plot_removed"

var _plots: Dictionary[int, CropPlot] = {}
var _ids: Array[int] = []
## Fertility of farmed ground whose plot was removed: map id -> {cell: fertility}.
var _soil: Dictionary[StringName, Dictionary] = {}
## Units harvested since the world began, by item id.
var harvested_total: Dictionary[StringName, int] = {}
var _synced: bool = false


## The crop system of [param world], or null (bare test worlds).
static func of(world: SimWorld) -> CropSystem:
	return world.system(ID) as CropSystem


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return ID


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.CROPS


## Tracks new and removed plots and wells, then advances the plots due this tick.
func tick(world: SimWorld, _dt_min: float) -> void:
	_ensure_synced(world)
	_apply_structure_events(world)
	for id: int in _ids:
		if posmod(world.tick + id, CADENCE) == 0:
			_catch_up(world, _plots[id], world.tick + 1)


## Advances every plot by [param dt_min] (TECH §7). The growth model is exact for
## any step length, so fast-forward grows crops exactly as live ticks would;
## nothing is produced without a harvest, so no efficiency factor applies here.
func fast_forward(world: SimWorld, dt_min: float) -> void:
	_ensure_synced(world)
	_apply_structure_events(world)
	var until: int = world.tick + GameClock.ticks_from_minutes(dt_min)
	for id: int in _ids:
		_catch_up(world, _plots[id], until)


# --- item buffers (M1-05) ---------------------------------------------------------

## See [method ItemHolderSystem.item_buffers]: a plot's harvest output.
func item_buffers(structure_id: int) -> Array[ItemBuffer]:
	var out: Array[ItemBuffer] = []
	if _plots.has(structure_id):
		out.append(_plots[structure_id].output)
	return out


## See [method ItemHolderSystem.all_item_buffers]: every plot's output, by plot id.
func all_item_buffers() -> Array[ItemBuffer]:
	var out: Array[ItemBuffer] = []
	for id: int in _ids:
		out.append(_plots[id].output)
	return out


# --- queries -----------------------------------------------------------------------

## The plot with entity [param plot_id], or null.
func plot(plot_id: int) -> CropPlot:
	return _plots.get(plot_id, null)


## Every plot, by ascending id.
func plots() -> Array[CropPlot]:
	var out: Array[CropPlot] = []
	for id: int in _ids:
		out.append(_plots[id])
	return out


## The plots on map [param map_id], by ascending id.
func plots_on(map_id: StringName) -> Array[CropPlot]:
	var out: Array[CropPlot] = []
	for id: int in _ids:
		if _plots[id].map_id == map_id:
			out.append(_plots[id])
	return out


## The plot covering [param cell] on [param map_id], or null.
func plot_at(world: SimWorld, map_id: StringName, cell: Vector2i) -> CropPlot:
	var grid: WorldGrid = world.map(map_id)
	if grid == null or not grid.in_bounds(cell.x, cell.y):
		return null
	return plot(grid.occupant(WorldGrid.Layer.GROUND, cell.x, cell.y))


## Everything about one tile, for the inspector and debug tools, or {} when no
## plot covers it: [code]plot, crop, stage (name), progress (0..1), water,
## wet, fertility, quality, harvests, bunds[/code].
func tile_info(world: SimWorld, map_id: StringName, cell: Vector2i) -> Dictionary:
	var p: CropPlot = plot_at(world, map_id, cell)
	if p == null:
		return {}
	var i: int = p.index_of(cell)
	return {
		"plot": p.id, "crop": p.crop[i], "stage": CropPlot.STAGE_NAMES[p.stage_at(i)],
		"progress": CropGrowth.progress(p, i, world.content), "water": p.water[i], "wet": p.is_wet(i),
		"fertility": p.fertility[i], "quality": CropGrowth.quality(p, i, world.content.balance()),
		"harvests": p.harvests[i], "bunds": p.bund_mask(cell),
	}


## Units harvested since the world began: of [param item], or of everything
## when it is empty.
func harvested(item: StringName = &"") -> int:
	if not item.is_empty():
		var count: int = harvested_total.get(item, 0)
		return count
	var total: int = 0
	for key: StringName in harvested_total:
		total += harvested_total[key]
	return total


## Tiles of plot [param plot_id] inside [param area] (the whole plot when empty)
## that are empty, planted or ready. Read-only, so commands can validate with
## it; a plot painted this tick counts as all empty.
func count_tiles(world: SimWorld, map_id: StringName, plot_id: int, area: Rect2i = Rect2i()) -> Dictionary:
	var counts: Dictionary = {"empty": 0, "planted": 0, "ready": 0}
	var p: CropPlot = plot(plot_id)
	if p == null:
		var grid: WorldGrid = world.map(map_id)
		var s: PlacedStructure = grid.structure(plot_id) if grid != null else null
		if s != null:
			var r: Rect2i = s.rect() if area.size.x <= 0 or area.size.y <= 0 else s.rect().intersection(area)
			counts["empty"] = r.get_area()
		return counts
	for i: int in p.indices_in(area):
		if p.crop[i].is_empty():
			counts["empty"] += 1
		else:
			counts["planted"] += 1
			if p.is_ready(i):
				counts["ready"] += 1
	return counts

# --- changes (called by the crop commands, after they validated) -----------------------

## The plot for area [param plot_id], created when the area is new. Catches the
## plot up to the start of this tick first.
func plot_for(world: SimWorld, map_id: StringName, plot_id: int) -> CropPlot:
	_ensure_synced(world)
	var p: CropPlot = plot(plot_id)
	if p == null:
		var grid: WorldGrid = world.map(map_id)
		var s: PlacedStructure = grid.structure(plot_id) if grid != null else null
		if s == null or CropSites.plot_type(world, s.def_id).is_empty():
			return null
		p = _ensure(world, grid, s)
	_catch_up(world, p, world.tick)
	return p


## Plants [param crop_id] on the empty tiles of [param area] and pays the seeds.
## Returns the number of tiles planted.
func plant(world: SimWorld, map_id: StringName, plot_id: int, crop_id: StringName, area: Rect2i) -> int:
	var p: CropPlot = plot_for(world, map_id, plot_id)
	var b: BalanceDef = world.content.balance()
	var planted: int = CropGrowth.plant(p, world.content.crop(crop_id), p.indices_in(area), b)
	var cost: int = planted * b.seed_price_per_tile
	WalletSystem.spend(world, cost, &"plant_crop")
	world.events.push(EVENT_PLANTED, plot_id, {"map": String(map_id), "crop": String(crop_id),
			"tiles": planted, "cost": cost})
	return planted


## Harvests every ready tile into the plot's output. Returns the
## [method CropGrowth.harvest] result.
func harvest(world: SimWorld, map_id: StringName, plot_id: int) -> Dictionary:
	var p: CropPlot = plot_for(world, map_id, plot_id)
	var result: Dictionary = CropGrowth.harvest(p, world.content)
	var items: Array = []
	for s: ItemStack in DataRead.as_array(result.get("items")):
		harvested_total[s.item] = harvested(s.item) + s.qty
		items.append(s.to_dict())
	world.events.push(EVENT_HARVESTED, plot_id, {"map": String(map_id), "items": items,
			"tiles": result.get("tiles", 0), "cleared": result.get("cleared", 0), "cells": result.get("cells", [])})
	return result


## Fills every tile's water to 100: watering a field or flooding a paddy.
func fill_water(world: SimWorld, map_id: StringName, plot_id: int) -> void:
	var p: CropPlot = plot_for(world, map_id, plot_id)
	p.water.fill(100.0)
	world.events.push(EVENT_FLOODED if p.is_paddy() else EVENT_WATERED, plot_id, {"map": String(map_id)})


## Uproots the crops on [param area]. Returns the number of tiles cleared.
func clear(world: SimWorld, map_id: StringName, plot_id: int, area: Rect2i) -> int:
	var p: CropPlot = plot_for(world, map_id, plot_id)
	var cleared: int = 0
	for i: int in p.indices_in(area):
		if not p.crop[i].is_empty():
			p.clear_tile(i)
			cleared += 1
	world.events.push(EVENT_CLEARED, plot_id, {"map": String(map_id), "tiles": cleared})
	return cleared


## Takes up to [param max_qty] units of [param item] from plot [param plot_id]'s
## output (M1-05 storage and M1-06 porters). Returns the stacks taken (empty
## when there were none).
func take_output(world: SimWorld, plot_id: int, item: StringName, max_qty: int) -> Array[ItemStack]:
	var p: CropPlot = plot(plot_id)
	var taken: Array[ItemStack] = p.take_output(item, max_qty) if p != null else ([] as Array[ItemStack])
	var qty: int = 0
	for s: ItemStack in taken:
		qty += s.qty
	if qty > 0:
		world.events.push(EVENT_OUTPUT_TAKEN, plot_id, {"map": String(p.map_id), "item": String(item), "qty": qty})
	return taken


# --- save ---------------------------------------------------------------------------

## See [method SimSystem.save_state].
func save_state() -> Dictionary:
	var plot_list: Array = []
	for id: int in _ids:
		plot_list.append(_plots[id].to_dict())
	var soil: Dictionary = {}
	for map_id: StringName in _soil:
		var cells: Array = []
		var by_cell: Dictionary = _soil[map_id]
		for cell: Vector2i in by_cell:
			var fertility: float = DataRead.as_float(by_cell[cell])
			cells.append([cell.x, cell.y, ExactFloat.encode(fertility)])
		soil[String(map_id)] = cells
	var totals: Dictionary = {}
	for item: StringName in harvested_total:
		totals[String(item)] = harvested_total[item]
	return {"plots": plot_list, "soil": soil, "harvested": totals}


## See [method SimSystem.load_state]. Well coverage is derived again from the
## grid on the next tick (or the next command).
func load_state(data: Dictionary) -> void:
	_plots.clear()
	_ids.clear()
	_soil.clear()
	harvested_total.clear()
	for value: Variant in DataRead.as_array(data.get("plots")):
		var p: CropPlot = CropPlot.from_dict(DataRead.as_dict(value))
		_plots[p.id] = p
		_ids.append(p.id)
	_ids.sort()
	var soil: Dictionary = DataRead.as_dict(data.get("soil"))
	for key: Variant in soil:
		var by_cell: Dictionary = {}
		for entry: Variant in DataRead.as_array(soil[key]):
			var e: Array = DataRead.as_array(entry)
			if e.size() == 3:
				by_cell[Vector2i(DataRead.as_int(e[0]), DataRead.as_int(e[1]))] = ExactFloat.decode(e[2])
		_soil[StringName(str(key))] = by_cell
	var totals: Dictionary = DataRead.as_dict(data.get("harvested"))
	for key: Variant in totals:
		harvested_total[StringName(str(key))] = DataRead.as_int(totals[key])
	_synced = false


# --- internals ------------------------------------------------------------------------

func _catch_up(world: SimWorld, p: CropPlot, until_tick: int) -> void:
	var n: int = until_tick - p.synced_tick
	if n <= 0:
		return
	p.synced_tick = until_tick
	var counts: PackedInt32Array = CropGrowth.advance(p, world.content, n * GameClock.TICK_MINUTES)
	var map: String = String(p.map_id)
	if counts[CropGrowth.CHANGED] > 0:
		world.events.push(EVENT_STAGES_CHANGED, p.id, {"map": map, "tiles": counts[CropGrowth.CHANGED]})
	if counts[CropGrowth.MATURED] > 0:
		world.events.push(EVENT_MATURED, p.id, {"map": map, "tiles": counts[CropGrowth.MATURED]})
	if counts[CropGrowth.OVERRIPENED] > 0:
		world.events.push(EVENT_OVERRIPE, p.id, {"map": map, "tiles": counts[CropGrowth.OVERRIPENED]})
	if counts[CropGrowth.DRIED] > 0:
		world.events.push(EVENT_DRIED, p.id, {"map": map, "tiles": counts[CropGrowth.DRIED]})


func _ensure_synced(world: SimWorld) -> void:
	if _synced:
		return
	_synced = true
	var live: Dictionary[int, bool] = {}
	for map_id: StringName in world.map_ids():
		var grid: WorldGrid = world.map(map_id)
		for s: PlacedStructure in grid.structures():
			if not CropSites.plot_type(world, s.def_id).is_empty():
				live[s.id] = true
				_ensure(world, grid, s)
	for id: int in _ids.duplicate():
		if not live.has(id):
			_drop(world, id)
	for id: int in _ids:
		var p: CropPlot = _plots[id]
		p.well_fed = CropSites.well_feeds(world, p.map_id, p.rect, p.plot_type)


func _apply_structure_events(world: SimWorld) -> void:
	for e: SimEvent in world.events.items():
		if e.type != &"structure_placed" and e.type != &"structure_removed":
			continue
		var map_id: StringName = DataRead.as_string_name(e.data.get("map"))
		var def_id: StringName = DataRead.as_string_name(e.data.get("def"))
		var grid: WorldGrid = world.map(map_id)
		if e.type == &"structure_removed" and _plots.has(e.entity):
			_drop(world, e.entity)
		elif e.type == &"structure_placed" and grid != null and grid.has_structure(e.entity) \
				and not CropSites.plot_type(world, def_id).is_empty():
			_ensure(world, grid, grid.structure(e.entity))
		elif CropSites.is_well(world, def_id):
			for p: CropPlot in plots_on(map_id):
				p.well_fed = CropSites.well_feeds(world, map_id, p.rect, p.plot_type)


func _ensure(world: SimWorld, grid: WorldGrid, s: PlacedStructure) -> CropPlot:
	if _plots.has(s.id):
		return _plots[s.id]
	var b: BalanceDef = world.content.balance()
	var p: CropPlot = CropPlot.create(s.id, grid.id, s.def_id, CropSites.plot_type(world, s.def_id), s.rect(),
			b.plot_start_fertility, world.tick)
	var remembered: Dictionary = _soil.get(grid.id, {})
	for i: int in p.tile_count():
		var cell: Vector2i = p.cell_of(i)
		if remembered.has(cell):
			p.fertility[i] = DataRead.as_float(remembered[cell])
			remembered.erase(cell)
	p.well_fed = CropSites.well_feeds(world, grid.id, p.rect, p.plot_type)
	_plots[p.id] = p
	_ids.append(p.id)
	_ids.sort()
	return p


func _drop(world: SimWorld, id: int) -> void:
	var p: CropPlot = _plots[id]
	var start: float = world.content.balance().plot_start_fertility
	if not _soil.has(p.map_id):
		_soil[p.map_id] = {}
	var remembered: Dictionary = _soil[p.map_id]
	for i: int in p.tile_count():
		if p.fertility[i] != start:
			remembered[p.cell_of(i)] = p.fertility[i]
	var lost: Array = []
	p.output.closed = true
	var items: Array[ItemStack] = p.output.take_all()
	if not Inventory.drop_loose(world, p.map_id, p.rect.position, items, id):
		for s: ItemStack in items:
			lost.append(s.to_dict())
	_plots.erase(id)
	_ids.erase(id)
	world.events.push(EVENT_PLOT_REMOVED, id, {"map": String(p.map_id), "lost": lost})


