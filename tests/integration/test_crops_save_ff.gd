extends GutTest
## M1-03: crops survive save and load with an equal state hash and the same
## future, and fast-forward grows them exactly as live ticks do (never more).

const MAP: StringName = CropTestSupport.MAP


## A world with a flooded rice paddy, a well-fed cucumber field and a
## hand-watered shiso field, all planted.
func _farm(world_seed: int = 7) -> SimWorld:
	var world: SimWorld = CropTestSupport.world(world_seed)
	var commands: Array[SimCommand] = [
		PlaceStructureCommand.new(MAP, &"well_pump", Vector2i(8, 8), 0),
		PaintAreaCommand.new(MAP, &"field_plot", Rect2i(10, 8, 3, 2)),
		PaintAreaCommand.new(MAP, &"paddy_plot", Rect2i(8, 0, 3, 3)),
		PaintAreaCommand.new(MAP, &"field_plot", Rect2i(12, 0, 3, 2)),
		FloodPaddyCommand.new(MAP, Vector2i(8, 0)),
		PlantCropCommand.new(MAP, Vector2i(8, 0), &"rice"),
		PlantCropCommand.new(MAP, Vector2i(10, 8), &"cucumber"),
		PlantCropCommand.new(MAP, Vector2i(12, 0), &"shiso"),
		WaterPlotCommand.new(MAP, Vector2i(12, 0)),
	]
	for command: SimCommand in commands:
		assert_eq(CropTestSupport.run(world, command), "", str(command))
	return world


func _reload(world: SimWorld) -> SimWorld:
	var doc: SaveDocument = SaveDocument.from_json(SaveDocument.from_world(world).to_json())
	assert_true(doc.is_ok())
	return doc.to_world()


func test_round_trip_keeps_the_hash_and_the_future() -> void:
	var world: SimWorld = _farm()
	CropTestSupport.advance(world, 30 * 60 + 7.2)   # mid-cadence: some plots have pending time
	assert_eq(CropTestSupport.run(world, HarvestPlotCommand.new(MAP, Vector2i(10, 8))), "")
	CropTestSupport.advance(world, 3.6)
	var loaded: SimWorld = _reload(world)
	assert_eq(loaded.state_hash(), world.state_hash(), "equal right after loading")
	var crops: CropSystem = CropSystem.of(loaded)
	assert_eq(crops.plots().size(), 3)
	assert_true(crops.plot_at(loaded, MAP, Vector2i(10, 8)).output_count(&"cucumber") > 0)
	for w: SimWorld in [world, loaded]:
		CropTestSupport.advance(w, 6 * 60)
		w.commands.push(HarvestPlotCommand.new(MAP, Vector2i(10, 8)))
		w.commands.push(WaterPlotCommand.new(MAP, Vector2i(12, 0)))
		CropTestSupport.advance(w, 24 * 60)
		w.commands.push(HarvestPlotCommand.new(MAP, Vector2i(8, 0)))
		CropTestSupport.advance(w, 60)
	assert_eq(loaded.state_hash(), world.state_hash(), "and the same 31 hours later")
	assert_true(CropSystem.of(loaded).harvested(&"paddy_rice") > 0, "the rice was harvested in both")


func test_load_rederives_the_well_before_the_first_command() -> void:
	var world: SimWorld = _farm()
	CropTestSupport.advance(world, 60)
	var loaded: SimWorld = _reload(world)
	for w: SimWorld in [world, loaded]:
		w.commands.push(HarvestPlotCommand.new(MAP, Vector2i(10, 8)))   # rejected, but flushes nothing
		w.commands.push(ClearCropCommand.new(MAP, Vector2i(10, 8), Rect2i(10, 8, 1, 1)))
		w.step()
	assert_true(CropSystem.of(loaded).plot_at(loaded, MAP, Vector2i(10, 8)).well_fed)
	assert_eq(loaded.state_hash(), world.state_hash())


func test_fast_forward_grows_exactly_like_live_ticks() -> void:
	var live: SimWorld = _farm()
	var coarse: SimWorld = _farm()
	CropTestSupport.advance(live, 26 * 60)
	CropTestSupport.fast_forward(coarse, 26 * 60)
	assert_eq(coarse.tick, live.tick)
	var a: Array[CropPlot] = CropSystem.of(live).plots()
	var b: Array[CropPlot] = CropSystem.of(coarse).plots()
	assert_eq(a.size(), b.size())
	for k: int in a.size():
		CropSystem.of(live).plot_for(live, MAP, a[k].id)      # catch up to the same tick
		CropSystem.of(coarse).plot_for(coarse, MAP, b[k].id)
		for i: int in a[k].tile_count():
			assert_almost_eq(b[k].growth_min[i], a[k].growth_min[i], 0.0001, "growth, plot %d tile %d" % [k, i])
			assert_almost_eq(b[k].mature_min[i], a[k].mature_min[i], 0.0001, "mature time")
			assert_almost_eq(b[k].water[i], a[k].water[i], 0.0001, "water")
		assert_eq(b[k].stage, a[k].stage, "stages of plot %d" % k)
	var shiso: CropPlot = CropSystem.of(coarse).plot_at(coarse, MAP, Vector2i(12, 0))
	assert_almost_eq(shiso.growth_min[0], 24.0 * 60.0, 0.5, "the watering ran out mid-step: 24 h of growth")


func test_fast_forward_harvests_no_more_than_live_play() -> void:
	var live: SimWorld = _farm()
	var coarse: SimWorld = _farm()
	CropTestSupport.advance(live, 50 * 60)
	CropTestSupport.fast_forward(coarse, 50 * 60)
	for w: SimWorld in [live, coarse]:
		for cell: Vector2i in [Vector2i(8, 0), Vector2i(10, 8), Vector2i(12, 0)]:
			w.commands.push(HarvestPlotCommand.new(MAP, cell))
		w.step()
	var live_total: int = CropSystem.of(live).harvested()
	assert_gt(live_total, 0)
	assert_eq(CropSystem.of(coarse).harvested(), live_total)
