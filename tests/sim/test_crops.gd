extends GutTest
## M1-03 acceptance: growth with water, harvests, fertility and overripeness,
## through real ticks on CropTestSupport's small map (land at x 8-15).

const MAP: StringName = CropTestSupport.MAP
const S := CropPlot.Stage

var world: SimWorld
var crops: CropSystem


func before_each() -> void:
	world = CropTestSupport.world()
	crops = CropSystem.of(world)


func _run(command: SimCommand) -> String:
	return CropTestSupport.run(world, command)


func _advance(minutes: float) -> void:
	CropTestSupport.advance(world, minutes)


## Runs [param minutes] and returns the events of [param type] pushed meanwhile.
func _advance_collect(minutes: float, type: StringName) -> Array[SimEvent]:
	var seen: Array[SimEvent] = []
	for i: int in GameClock.ticks_from_minutes(minutes):
		world.step()
		seen.append_array(world.events.of_type(type))
	return seen


func _paint(def: StringName, rect: Rect2i) -> CropPlot:
	return CropTestSupport.paint(world, def, rect)


func _well_field(rect: Rect2i) -> CropPlot:
	if world.map(MAP).occupant(WorldGrid.Layer.BUILDING, 8, 8) == EntityStore.NONE:
		assert_eq(_run(PlaceStructureCommand.new(MAP, &"well_pump", Vector2i(8, 8), 0)), "")
	var plot: CropPlot = _paint(&"field_plot", rect)
	assert_true(plot.well_fed, "the well keeps %s moist" % rect)
	return plot


func _sum_output(plot: CropPlot) -> int:
	var total: int = 0
	for s: ItemStack in plot.output.stacks:
		total += s.qty
	return total


# --- rice ---------------------------------------------------------------------------

func test_rice_matures_in_2_days_when_flooded() -> void:
	var paddy: CropPlot = _paint(&"paddy_plot", Rect2i(8, 0, 2, 2))
	assert_eq(_run(FloodPaddyCommand.new(MAP, Vector2i(8, 0))), "")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(9, 1), &"rice")), "")
	assert_eq(CropTestSupport.count(paddy, S.SEED), 4)
	_advance(47 * 60)
	assert_eq(CropTestSupport.count(paddy, S.GROWING), 4, "still growing after 47 h")
	var matured: Array[SimEvent] = _advance_collect(62, CropSystem.EVENT_MATURED)
	assert_eq(CropTestSupport.count(paddy, S.MATURE), 4, "mature after 48 h (+ the 1.2 min catch-up)")
	assert_eq(matured.size(), 1, "one event for the plot")
	assert_eq(DataRead.as_int(matured[0].data.get("tiles")), 4)


func test_rice_does_not_grow_at_all_when_dry() -> void:
	var paddy: CropPlot = _paint(&"paddy_plot", Rect2i(8, 0, 2, 2))
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(8, 0), &"rice")), "")
	_advance(3 * 24 * 60)
	assert_eq(CropTestSupport.count(paddy, S.SEED), 4, "3 dry days: still seeds")
	assert_eq(paddy.growth_min[0], 0.0, "no growth at all")
	assert_eq(_run(FloodPaddyCommand.new(MAP, Vector2i(8, 0))), "")
	_advance(48 * 60 + 2)
	assert_eq(CropTestSupport.count(paddy, S.MATURE), 4, "flooded, it then takes 2 days")


func test_a_flood_runs_out_and_rice_waits() -> void:
	var paddy: CropPlot = _paint(&"paddy_plot", Rect2i(8, 0, 2, 2))
	assert_eq(_run(FloodPaddyCommand.new(MAP, Vector2i(8, 0))), "")
	_advance(60 * 60)
	assert_almost_eq(paddy.water[0], 100.0 * 12.0 / 72.0, 0.5, "the water level falls over 72 h")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(8, 0), &"rice")), "")
	var dried: Array[SimEvent] = _advance_collect(24 * 60, CropSystem.EVENT_DRIED)
	assert_eq(paddy.water[0], 0.0, "dry")
	assert_false(paddy.is_wet(0))
	assert_eq(dried.size(), 1, "plot_dried once")
	assert_almost_eq(paddy.growth_min[0], 12.0 * 60.0, 2.0, "it grew only while flooded (12 h)")
	assert_eq(CropTestSupport.count(paddy, S.SPROUT), 4, "25% grown: a sprout, waiting, not dead")
	assert_eq(_run(FloodPaddyCommand.new(MAP, Vector2i(8, 0))), "")
	_advance(36 * 60 + 2)
	assert_eq(CropTestSupport.count(paddy, S.MATURE), 4)


# --- fields ---------------------------------------------------------------------------

func test_field_moisture_runs_out_and_watering_restarts_growth() -> void:
	var field: CropPlot = _paint(&"field_plot", Rect2i(12, 0, 2, 2))
	assert_false(field.well_fed)
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(12, 0), &"cucumber")), "")
	_advance(24 * 60)
	assert_eq(field.growth_min[0], 0.0, "never watered: no growth")
	assert_eq(_run(WaterPlotCommand.new(MAP, Vector2i(13, 1))), "")
	assert_eq(field.water[0], 100.0)
	_advance(18 * 60)
	assert_almost_eq(field.water[0], 25.0, 0.5, "a watering lasts 24 h")
	assert_eq(CropTestSupport.count(field, S.GROWING), 4)
	_advance(12 * 60)
	assert_eq(field.water[0], 0.0)
	assert_almost_eq(field.growth_min[0], 24.0 * 60.0 - 0.12, 1.3, "grew for the 24 moist hours")
	_advance(60)
	assert_eq(CropTestSupport.count(field, S.SEED) + CropTestSupport.count(field, S.SPROUT), 0)


func test_well_keeps_nearby_fields_moist() -> void:
	var field: CropPlot = _well_field(Rect2i(10, 8, 2, 2))
	var far: CropPlot = _paint(&"field_plot", Rect2i(11, 11, 2, 2))
	assert_false(far.well_fed, "3 tiles away is out of reach")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(10, 8), &"cucumber")), "")
	_advance(24 * 60 + 2)
	assert_eq(CropTestSupport.count(field, S.MATURE), 4, "never watered by hand, still grew in 1 day")
	assert_eq(field.water[0], 100.0)
	var well_id: int = world.map(MAP).occupant(WorldGrid.Layer.BUILDING, 8, 8)
	assert_eq(_run(RemoveStructureCommand.new(MAP, well_id)), "")
	assert_false(field.well_fed, "removing the well ends it")
	_advance(25 * 60)
	assert_eq(field.water[0], 0.0, "and the field dries out")


# --- harvests and fertility -----------------------------------------------------------

func test_cucumber_gives_3_harvests_in_total_then_the_tile_is_empty() -> void:
	var field: CropPlot = _well_field(Rect2i(10, 8, 2, 2))
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(10, 8), &"cucumber")), "")
	_advance(24 * 60 + 2)
	for harvest: int in [1, 2, 3]:
		assert_eq(CropTestSupport.count(field, S.MATURE), 4, "ready for harvest %d" % harvest)
		assert_eq(_run(HarvestPlotCommand.new(MAP, Vector2i(11, 9))), "")
		assert_eq(field.output_count(&"cucumber"), 4 * 4 * harvest, "4 per tile per harvest")
		if harvest < 3:
			assert_eq(CropTestSupport.count(field, S.GROWING), 4, "the plant regrows from the growing stage")
			_advance(12 * 60 + 2)
	assert_eq(CropTestSupport.count(field, S.EMPTY), 4, "spent after 3 harvests")
	assert_eq(field.crop[0], &"")
	assert_eq(_run(HarvestPlotCommand.new(MAP, Vector2i(11, 9))), "Nothing is ready to harvest")
	_advance(2 * 24 * 60)
	assert_eq(CropTestSupport.count(field, S.EMPTY), 4, "nothing comes back")
	assert_eq(crops.harvested(&"cucumber"), 48)


func test_fertility_drops_6_for_rice_and_10_for_others() -> void:
	var paddy: CropPlot = _paint(&"paddy_plot", Rect2i(12, 0, 2, 2))
	var field: CropPlot = _well_field(Rect2i(10, 8, 2, 2))
	assert_eq(paddy.fertility[0], 100.0, "new ground starts at plot_start_fertility")
	assert_eq(_run(FloodPaddyCommand.new(MAP, Vector2i(12, 0))), "")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(12, 0), &"rice")), "")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(10, 8), &"cucumber")), "")
	_advance(48 * 60 + 2)
	assert_eq(_run(HarvestPlotCommand.new(MAP, Vector2i(12, 0))), "")
	assert_eq(_run(HarvestPlotCommand.new(MAP, Vector2i(10, 8))), "")
	assert_eq(Array(paddy.fertility), [94.0, 94.0, 94.0, 94.0], "rice costs 6")
	assert_eq(Array(field.fertility), [90.0, 90.0, 90.0, 90.0], "cucumber costs 10")
	assert_eq(paddy.output_count(&"paddy_rice"), 24, "6 paddy rice per tile")
	assert_eq(CropTestSupport.count(paddy, S.EMPTY), 4, "rice doesn't regrow")


func test_yield_falls_to_60_percent_below_30_fertility() -> void:
	var low: CropPlot = _well_field(Rect2i(10, 8, 5, 2))
	var edge: CropPlot = _well_field(Rect2i(10, 10, 5, 2))
	low.fertility.fill(29.0)
	edge.fertility.fill(30.0)
	assert_eq(low.fertility[3], 29.0)
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(10, 8), &"cucumber")), "")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(10, 10), &"cucumber")), "")
	_advance(24 * 60 + 2)
	assert_eq(_run(HarvestPlotCommand.new(MAP, Vector2i(10, 8))), "")
	assert_eq(_run(HarvestPlotCommand.new(MAP, Vector2i(10, 10))), "")
	assert_eq(low.output_count(&"cucumber"), 24, "10 tiles x 4 x 60%")
	assert_eq(edge.output_count(&"cucumber"), 40, "at 30 the yield is full")
	assert_eq(low.fertility[0], 19.0)
	assert_eq(edge.fertility[0], 20.0)


func test_mature_crops_turn_overripe_after_a_day_and_slowly_lose_grade() -> void:
	var early: CropPlot = _well_field(Rect2i(10, 8, 2, 2))
	var late: CropPlot = _well_field(Rect2i(10, 10, 2, 2))
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(10, 8), &"cucumber")), "")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(10, 10), &"cucumber")), "")
	_advance(24 * 60 + 2)
	assert_eq(CropTestSupport.count(early, S.MATURE), 4)
	_advance(23 * 60)
	assert_eq(CropTestSupport.count(early, S.MATURE), 4, "still mature after 23 h")
	var over: Array[SimEvent] = _advance_collect(62, CropSystem.EVENT_OVERRIPE)
	assert_eq(CropTestSupport.count(early, S.OVERRIPE), 4, "overripe after 1 day")
	assert_eq(over.size(), 2, "one event per plot")
	_advance(10 * 60)
	var q: float = CropGrowth.quality(early, 0, world.content.balance())
	assert_between(q, 74.0, 80.0, "about 11 h overripe of 48: quality ~77")
	assert_eq(_run(HarvestPlotCommand.new(MAP, Vector2i(10, 8))), "")
	_advance(5 * 60)
	assert_lt(CropGrowth.quality(late, 0, world.content.balance()), 70.0)
	assert_eq(_run(HarvestPlotCommand.new(MAP, Vector2i(10, 10))), "")
	assert_eq(early.output.stacks.size(), 1)
	assert_eq(early.output.stacks[0].grade, 1, "quality 70+ keeps grade B")
	assert_eq(late.output.stacks[0].grade, 0, "below 70 it drops to C")
	assert_eq(late.output.stacks[0].qty, 16, "the yield stays")


func test_events_report_planting_and_harvests() -> void:
	_well_field(Rect2i(10, 8, 2, 2))
	world.commands.push(PlantCropCommand.new(MAP, Vector2i(10, 8), &"cucumber"))
	world.step()
	var planted: Array[SimEvent] = world.events.of_type(CropSystem.EVENT_PLANTED)
	assert_eq(planted.size(), 1)
	assert_eq(planted[0].data, {"map": "test", "crop": "cucumber", "tiles": 4, "cost": 20})
	_advance(24 * 60 + 2)
	world.commands.push(HarvestPlotCommand.new(MAP, Vector2i(10, 8)))
	world.step()
	var harvested: Array[SimEvent] = world.events.of_type(CropSystem.EVENT_HARVESTED)
	assert_eq(harvested.size(), 1)
	assert_eq(DataRead.as_array(harvested[0].data.get("items")), [{"item": "cucumber", "qty": 16, "grade": 1, "freshness": 100.0}])
	assert_eq(DataRead.as_int(harvested[0].data.get("tiles")), 4)
	assert_eq(DataRead.as_array(harvested[0].data.get("cells")), [Vector2i(10, 8), Vector2i(11, 8), Vector2i(10, 9), Vector2i(11, 9)])
