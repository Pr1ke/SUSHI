extends GutTest
## M1-03: the crop commands' validation, seed costs, output buffer, bunds,
## plot tracking and command logs (CropTestSupport's small map, land x 8-15).

const MAP: StringName = CropTestSupport.MAP
const S := CropPlot.Stage

var world: SimWorld
var crops: CropSystem


func before_each() -> void:
	world = CropTestSupport.world()
	crops = CropSystem.of(world)


func _run(command: SimCommand) -> String:
	return CropTestSupport.run(world, command)


func _paint(def: StringName, rect: Rect2i) -> CropPlot:
	return CropTestSupport.paint(world, def, rect)


# --- validation -----------------------------------------------------------------------

func test_crops_only_grow_on_their_plot_type() -> void:
	_paint(&"field_plot", Rect2i(12, 0, 2, 2))
	_paint(&"paddy_plot", Rect2i(8, 0, 2, 2))
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(12, 0), &"rice")), "Rice doesn't grow in a field")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(8, 0), &"cucumber")), "Cucumber doesn't grow in a paddy")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(12, 0), &"tomato")), "Unknown crop \"tomato\"")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(12, 0), &"shiso")), "")


func test_watering_and_flooding_match_the_plot_type() -> void:
	_paint(&"field_plot", Rect2i(12, 0, 2, 2))
	_paint(&"paddy_plot", Rect2i(8, 0, 2, 2))
	assert_eq(_run(WaterPlotCommand.new(MAP, Vector2i(8, 1))), "Paddies are flooded, not watered")
	assert_eq(_run(FloodPaddyCommand.new(MAP, Vector2i(13, 1))), "Only paddies can be flooded")
	assert_eq(_run(WaterPlotCommand.new(MAP, Vector2i(13, 1))), "")
	assert_eq(_run(FloodPaddyCommand.new(MAP, Vector2i(8, 1))), "")
	assert_eq(_run(PlaceStructureCommand.new(MAP, &"well_pump", Vector2i(15, 0), 0)), "")
	assert_eq(_run(WaterPlotCommand.new(MAP, Vector2i(13, 1))), "The well already keeps this field moist")


func test_commands_need_a_plot_under_the_tile() -> void:
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(12, 0), &"shiso")), "That isn't a field or a paddy")
	assert_eq(_run(HarvestPlotCommand.new(MAP, Vector2i(99, 0))), "That isn't a field or a paddy")
	assert_eq(_run(WaterPlotCommand.new(&"moon", Vector2i(12, 0))), "Unknown map \"moon\"")
	assert_eq(_run(PlaceStructureCommand.new(MAP, &"well_pump", Vector2i(12, 0), 0)), "")
	assert_eq(_run(FloodPaddyCommand.new(MAP, Vector2i(12, 0))), "That isn't a field or a paddy",
			"a well is not a plot")


func test_harvest_clear_and_replant_need_something_to_act_on() -> void:
	var field: CropPlot = _paint(&"field_plot", Rect2i(12, 0, 2, 2))
	assert_eq(_run(HarvestPlotCommand.new(MAP, Vector2i(12, 0))), "Nothing is ready to harvest")
	assert_eq(_run(ClearCropCommand.new(MAP, Vector2i(12, 0))), "Nothing is planted here")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(12, 0), &"shiso")), "")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(12, 0), &"cucumber")), "No empty tiles to plant")
	assert_eq(_run(ClearCropCommand.new(MAP, Vector2i(12, 0), Rect2i(12, 0, 1, 2))), "")
	assert_eq(CropTestSupport.count(field, S.EMPTY), 2, "the cleared column")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(13, 1), &"cucumber")), "", "replant the empty tiles")
	assert_eq(field.crop, [&"cucumber", &"shiso", &"cucumber", &"shiso"] as Array[StringName])


# --- costs ------------------------------------------------------------------------------

func test_seeds_cost_5_coins_per_tile_planted() -> void:
	_paint(&"field_plot", Rect2i(12, 0, 4, 4))
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(12, 0), &"cucumber", Rect2i(12, 0, 1, 4))), "")
	assert_eq(WalletSystem.balance(world), GridTestSupport.COINS - 20, "4 tiles x 5")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(12, 0), &"shiso")), "")
	assert_eq(WalletSystem.balance(world), GridTestSupport.COINS - 80, "only the 12 empty tiles are paid")


func test_too_few_coins_is_rejected_and_changes_nothing() -> void:
	var field: CropPlot = _paint(&"field_plot", Rect2i(12, 0, 2, 2))
	WalletSystem.of(world).coins = 19 - WalletSystem.credit_limit(world)
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(12, 0), &"shiso")), "The Co-op's credit limit stops this purchase (needs 20, you can borrow 19 more)")
	assert_eq(CropTestSupport.count(field, S.EMPTY), 4)
	assert_eq(WalletSystem.balance(world), 19 - WalletSystem.credit_limit(world))


func test_a_new_plot_can_be_painted_and_planted_in_one_tick() -> void:
	world.commands.push(PaintAreaCommand.new(MAP, &"paddy_plot", Rect2i(8, 0, 3, 3)))
	world.commands.push(FloodPaddyCommand.new(MAP, Vector2i(8, 0)))
	world.commands.push(PlantCropCommand.new(MAP, Vector2i(8, 0), &"rice"))
	world.step()
	assert_eq(world.events.of_type(CommandSystem.EVENT_REJECTED), [] as Array[SimEvent])
	var paddy: CropPlot = crops.plot_at(world, MAP, Vector2i(9, 1))
	assert_eq(CropTestSupport.count(paddy, S.SEED), 9)
	assert_eq(paddy.water[4], 100.0)
	assert_eq(crops.plots().size(), 1, "one plot, created once")


# --- output -------------------------------------------------------------------------------

func test_take_output_removes_items_from_the_buffer() -> void:
	assert_eq(_run(PlaceStructureCommand.new(MAP, &"well_pump", Vector2i(8, 8), 0)), "")
	var field: CropPlot = _paint(&"field_plot", Rect2i(10, 8, 2, 2))
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(10, 8), &"cucumber")), "")
	CropTestSupport.advance(world, 24 * 60 + 2)
	assert_eq(_run(HarvestPlotCommand.new(MAP, Vector2i(10, 8))), "")
	assert_eq(field.output_count(&"cucumber"), 16)
	var taken: Array[ItemStack] = crops.take_output(world, field.id, &"cucumber", 10)
	assert_eq(taken.size(), 1)
	assert_eq(taken[0].qty, 10)
	assert_eq(field.output_count(&"cucumber"), 6)
	assert_eq(DataRead.as_int(world.events.of_type(CropSystem.EVENT_OUTPUT_TAKEN)[0].data.get("qty")), 10)
	assert_eq(crops.take_output(world, field.id, &"cucumber", 10)[0].qty, 6, "only what is left")
	assert_eq(field.output.stacks, [] as Array[ItemStack], "empty stacks are dropped")
	assert_eq(crops.take_output(world, field.id, &"cucumber", 10), [] as Array[ItemStack])
	assert_eq(crops.harvested(), 16, "the harvest counter keeps the total")


# --- plots and bunds ------------------------------------------------------------------------

func test_paddy_bunds_line_the_outer_edges() -> void:
	var paddy: CropPlot = _paint(&"paddy_plot", Rect2i(8, 0, 3, 2))
	var n: int = CropPlot.BUND_NORTH
	var e: int = CropPlot.BUND_EAST
	var s: int = CropPlot.BUND_SOUTH
	var w: int = CropPlot.BUND_WEST
	assert_eq([paddy.bund_mask(Vector2i(8, 0)), paddy.bund_mask(Vector2i(9, 0)), paddy.bund_mask(Vector2i(10, 0))],
			[n | w, n, n | e])
	assert_eq([paddy.bund_mask(Vector2i(8, 1)), paddy.bund_mask(Vector2i(9, 1)), paddy.bund_mask(Vector2i(10, 1))],
			[s | w, s, s | e])
	assert_eq(paddy.bund_mask(Vector2i(11, 0)), 0, "outside the paddy")
	assert_eq(paddy.tile_count(), 6, "bunds sit on edges: every tile can be planted")
	var field: CropPlot = _paint(&"field_plot", Rect2i(12, 0, 2, 2))
	assert_eq(field.bund_mask(Vector2i(12, 0)), 0, "fields have no bunds")
	assert_eq(DataRead.as_int(crops.tile_info(world, MAP, Vector2i(8, 0)).get("bunds")), n | w)


func test_tile_info_describes_a_tile() -> void:
	_paint(&"paddy_plot", Rect2i(8, 0, 2, 2))
	assert_eq(_run(FloodPaddyCommand.new(MAP, Vector2i(8, 0))), "")
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(8, 0), &"rice")), "")
	CropTestSupport.advance(world, 25 * 60)
	var info: Dictionary = crops.tile_info(world, MAP, Vector2i(9, 1))
	assert_eq(DataRead.as_string_name(info.get("crop")), &"rice")
	assert_eq(DataRead.as_string_name(info.get("stage")), &"growing")
	assert_almost_eq(DataRead.as_float(info.get("progress")), 25.0 / 48.0, 0.01)
	assert_true(DataRead.as_bool(info.get("wet")))
	assert_eq(DataRead.as_float(info.get("fertility")), 100.0)
	assert_eq(DataRead.as_float(info.get("quality")), 100.0)
	assert_eq(crops.tile_info(world, MAP, Vector2i(15, 15)), {}, "no plot there")


func test_removing_and_repainting_keeps_the_soil_fertility() -> void:
	assert_eq(_run(PlaceStructureCommand.new(MAP, &"well_pump", Vector2i(8, 8), 0)), "")
	var field: CropPlot = _paint(&"field_plot", Rect2i(10, 8, 2, 2))
	assert_eq(_run(PlantCropCommand.new(MAP, Vector2i(10, 8), &"cucumber")), "")
	CropTestSupport.advance(world, 24 * 60 + 2)
	assert_eq(_run(HarvestPlotCommand.new(MAP, Vector2i(10, 8))), "")
	assert_eq(_run(RemoveStructureCommand.new(MAP, field.id)), "")
	assert_null(crops.plot(field.id), "the plot is gone")
	var removed: Array[SimEvent] = world.events.of_type(CropSystem.EVENT_PLOT_REMOVED)
	assert_eq(removed.size(), 1)
	assert_eq(DataRead.as_array(removed[0].data.get("lost")).size(), 0, "nothing is lost (M1-05)")
	var pile: ItemBuffer = StorageSystem.of(world).loose_at(MAP, Vector2i(10, 8))
	assert_eq(pile.units(&"cucumber"), 16, "its unpicked harvest lies there as loose crates")
	var again: CropPlot = _paint(&"field_plot", Rect2i(9, 8, 3, 2))
	assert_eq(Array(again.fertility), [100.0, 90.0, 90.0, 100.0, 90.0, 90.0],
			"farmed tiles remember their fertility; new ground starts fresh")


func test_new_game_tracks_the_starting_field_next_to_the_well() -> void:
	world = NewGame.create_world(1)
	crops = CropSystem.of(world)
	assert_eq(crops.plots().size(), 0, "nothing before the first tick")
	world.step()
	var field: CropPlot = crops.plot_at(world, NewGame.FARM, Vector2i(70, 126))
	assert_not_null(field, "the starting 6 x 6 field is a plot")
	assert_eq(field.tile_count(), 36)
	assert_eq(field.plot_type, &"field")
	assert_true(field.well_fed, "the starting well pump keeps it moist")
	assert_eq(CropTestSupport.count(field, S.EMPTY), 36, "unplanted")


func test_command_logs_round_trip() -> void:
	var commands: Array[SimCommand] = [
		PlantCropCommand.new(MAP, Vector2i(3, 4), &"rice"),
		PlantCropCommand.new(MAP, Vector2i(3, 4), &"cucumber", Rect2i(3, 4, 2, 1)),
		HarvestPlotCommand.new(MAP, Vector2i(5, 6)),
		WaterPlotCommand.new(MAP, Vector2i(7, 8)),
		FloodPaddyCommand.new(MAP, Vector2i(9, 10)),
		ClearCropCommand.new(MAP, Vector2i(11, 12), Rect2i(11, 12, 3, 3)),
	]
	for command: SimCommand in commands:
		var d: Dictionary = DataRead.as_dict(JSON.parse_string(JSON.stringify(command.to_dict())))
		var back: SimCommand = SimCommand.from_dict(d)
		assert_not_null(back, str(d))
		assert_eq(back.to_dict(), command.to_dict())
