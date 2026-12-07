class_name CropGrowth
extends RefCounted
## The crop rules (GDD §8.3, CONTENT §3) as pure functions over a [CropPlot]:
## growth with water, stages, overripeness, harvest yields and fertility.
## [CropSystem] calls them; every number comes from [CropDef] and
## [BalanceDef] (the [code]crops[/code] section).
##
## The model, per tile:
## - Water falls linearly from 100 to 0 over [member BalanceDef.field_moisture_hours]
##   (fields) or [member BalanceDef.paddy_flood_hours] (paddies). A field a well
##   pump keeps moist stays at 100. A tile is wet while its water is above 0.
## - A crop grows one minute per wet minute (crops whose water need is
##   [code]dry[/code] grow regardless) and matures at
##   [code]grow_days * 1440[/code] minutes. A dry crop just waits: it never dies.
## - A mature crop turns overripe after [member BalanceDef.overripe_after_hours],
##   then its quality falls from 100 to 0 over
##   [member BalanceDef.overripe_quality_hours]. Below
##   [member BalanceDef.overripe_full_grade_min] its harvest drops one grade.
## - A harvest gives [member CropDef.yield_per_tile] (x
##   [member BalanceDef.fertility_low_yield] below the fertility threshold) and
##   costs [member CropDef.fertility_cost] fertility.
## [method advance] is exact for any step length (water only falls, so the wet
## time is always at the start of the step), which is why the live tick and
## fast-forward share it.

## Slack for float sums of tick minutes.
const EPSILON: float = 0.000001
## Grade of a normal harvest (B); see [constant BalanceDef.GRADES].
const BASE_GRADE: int = 1

## [method advance] result index: tiles whose stage changed.
const CHANGED: int = 0
## [method advance] result index: tiles that became mature (or overripe at once).
const MATURED: int = 1
## [method advance] result index: tiles that turned overripe.
const OVERRIPENED: int = 2
## [method advance] result index: planted tiles whose water ran out.
const DRIED: int = 3


## Advances [param plot] by [param dt_min] game minutes. Returns tile counts
## indexed by [constant CHANGED], [constant MATURED], [constant OVERRIPENED]
## and [constant DRIED].
static func advance(plot: CropPlot, content: ContentDB, dt_min: float) -> PackedInt32Array:
	var counts: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])
	if dt_min <= 0.0:
		return counts
	var b: BalanceDef = content.balance()
	var hours: float = b.paddy_flood_hours if plot.is_paddy() else b.field_moisture_hours
	var decay_per_min: float = 100.0 / (hours * 60.0)
	var defs: Dictionary[StringName, CropDef] = {}
	for i: int in plot.tile_count():
		var w0: float = plot.water[i]
		var wet_min: float = dt_min
		if plot.well_fed:
			plot.water[i] = 100.0
		else:
			wet_min = minf(dt_min, w0 / decay_per_min)
			plot.water[i] = maxf(0.0, w0 - decay_per_min * dt_min)
		var crop_id: StringName = plot.crop[i]
		if crop_id.is_empty():
			continue
		if w0 > 0.0 and plot.water[i] <= 0.0:
			counts[DRIED] += 1
		var def: CropDef = _def(content, defs, crop_id)
		if def == null:
			continue   # content removed the crop: the tile waits unchanged
		if def.water == &"dry":
			wet_min = dt_min
		var total: float = total_minutes(def)
		var grown: float = plot.growth_min[i]
		if grown < total:
			if grown + wet_min >= total - EPSILON:
				plot.growth_min[i] = total
				plot.mature_min[i] += maxf(0.0, dt_min - (total - grown))
			else:
				plot.growth_min[i] = grown + wet_min
		else:
			plot.mature_min[i] += dt_min
		var old_stage: int = plot.stage[i]
		var new_stage: int = stage_of(def, plot.growth_min[i], plot.mature_min[i], b)
		if new_stage != old_stage:
			plot.stage[i] = new_stage
			counts[CHANGED] += 1
			if old_stage < CropPlot.Stage.MATURE and new_stage >= CropPlot.Stage.MATURE:
				counts[MATURED] += 1
			if new_stage == CropPlot.Stage.OVERRIPE:
				counts[OVERRIPENED] += 1
	return counts


## Game minutes [param def] needs to mature.
static func total_minutes(def: CropDef) -> float:
	return def.grow_days * 1440.0


## The [enum CropPlot.Stage] of a [param def] plant with [param grown] minutes of
## growth that has been mature for [param mature] minutes.
static func stage_of(def: CropDef, grown: float, mature: float, b: BalanceDef) -> int:
	var total: float = total_minutes(def)
	if grown >= total - EPSILON:
		if mature >= b.overripe_after_hours * 60.0 - EPSILON:
			return CropPlot.Stage.OVERRIPE
		return CropPlot.Stage.MATURE
	var fraction: float = grown / total
	if fraction >= b.stage_growing_at:
		return CropPlot.Stage.GROWING
	if fraction >= b.stage_sprout_at:
		return CropPlot.Stage.SPROUT
	return CropPlot.Stage.SEED


## Growth of tile [param i] from 0 (just planted) to 1 (mature); 0 when empty.
static func progress(plot: CropPlot, i: int, content: ContentDB) -> float:
	var def: CropDef = content.crop(plot.crop[i])
	if def == null:
		return 0.0
	return clampf(plot.growth_min[i] / total_minutes(def), 0.0, 1.0)


## Quality of tile [param i]'s crop, 100 until it turns overripe, then falling
## to 0 (see the class notes).
static func quality(plot: CropPlot, i: int, b: BalanceDef) -> float:
	var over: float = plot.mature_min[i] - b.overripe_after_hours * 60.0
	if over <= 0.0:
		return 100.0
	return clampf(100.0 - over / (b.overripe_quality_hours * 60.0) * 100.0, 0.0, 100.0)


## Yield multiplier at [param fertility] (CONTENT §3: 60% below 30).
static func yield_factor(fertility: float, b: BalanceDef) -> float:
	return b.fertility_low_yield if fertility < b.fertility_low_threshold else 1.0


## Plants [param def] on every empty tile of [param indices]. Returns how many
## were planted.
static func plant(plot: CropPlot, def: CropDef, indices: PackedInt32Array, b: BalanceDef) -> int:
	var planted: int = 0
	for i: int in indices:
		if not plot.crop[i].is_empty():
			continue
		plot.clear_tile(i)
		plot.crop[i] = def.id
		plot.stage[i] = stage_of(def, 0.0, 0.0, b)
		planted += 1
	return planted


## Harvests every ready tile of [param plot] into [member CropPlot.output].
## Returns [code]{"items": Array[ItemStack], "tiles": int, "cleared": int,
## "cells": Array[Vector2i]}[/code]: what was harvested, from how many tiles,
## how many tiles are empty now (spent or single-harvest crops), and where.
static func harvest(plot: CropPlot, content: ContentDB) -> Dictionary:
	var b: BalanceDef = content.balance()
	var gathered: Array[ItemStack] = []
	var cells: Array[Vector2i] = []
	var cleared: int = 0
	for i: int in plot.tile_count():
		if not plot.is_ready(i):
			continue
		var def: CropDef = content.crop(plot.crop[i])
		if def == null:
			continue
		var carry: float = plot.yield_carry.get(def.yield_item, 0.0)
		var exact: float = def.yield_per_tile * yield_factor(plot.fertility[i], b) + carry
		var units: int = floori(exact + EPSILON)
		plot.yield_carry[def.yield_item] = maxf(0.0, exact - units)
		var grade: int = BASE_GRADE
		if quality(plot, i, b) < b.overripe_full_grade_min:
			grade = maxi(0, grade - 1)
		_gather(gathered, ItemStack.of(def.yield_item, units, grade))
		cells.append(plot.cell_of(i))
		plot.fertility[i] = maxf(0.0, plot.fertility[i] - def.fertility_cost)
		plot.harvests[i] += 1
		var spent: bool = not def.regrows or (def.max_harvests > 0 and plot.harvests[i] >= def.max_harvests)
		if spent:
			plot.clear_tile(i)
			cleared += 1
		else:
			plot.growth_min[i] = b.regrow_start_progress * total_minutes(def)
			plot.mature_min[i] = 0.0
			plot.stage[i] = stage_of(def, plot.growth_min[i], 0.0, b)
	for s: ItemStack in gathered:
		plot.add_output(s)
	return {"items": gathered, "tiles": cells.size(), "cleared": cleared, "cells": cells}


static func _gather(into: Array[ItemStack], stack: ItemStack) -> void:
	if stack.is_empty():
		return
	for s: ItemStack in into:
		if s.can_merge(stack):
			s.qty += stack.qty
			return
	into.append(stack)


static func _def(content: ContentDB, cache: Dictionary[StringName, CropDef], crop_id: StringName) -> CropDef:
	if not cache.has(crop_id):
		cache[crop_id] = content.crop(crop_id)
	return cache[crop_id]
