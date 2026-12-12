extends GutTest
## M1-09: restaurant records keyed by interior map (TECH §4.5): name, opening
## hours with their boundaries, menu, floor and wall styles, the commands that
## change them, and save round trips.

var world: SimWorld


func before_each() -> void:
	world = NewGame.create_world(77)


func _shack() -> RestaurantState:
	return RestaurantSystem.of(world).restaurant(NewGame.SHACK)


## Steps tick by tick until the clock reads [param hour]:[param minute] and
## returns the events of the tick that got there.
func _run_to(hour: int, minute: int) -> Array[SimEvent]:
	var target: int = hour * 60 + minute
	var guard: int = GameClock.TICKS_PER_DAY + 10
	while guard > 0:
		guard -= 1
		world.step()
		if world.clock.minute_of_day_whole() == target:
			var out: Array[SimEvent] = []
			out.assign(world.events.of_type(RestaurantSystem.EVENT_OPENED))
			out.append_array(world.events.of_type(RestaurantSystem.EVENT_CLOSED))
			return out
	fail_test("never reached %02d:%02d" % [hour, minute])
	return []


func test_a_new_game_has_the_shack_restaurant() -> void:
	world.step()
	var r: RestaurantState = _shack()
	assert_not_null(r, "created on the first tick")
	assert_eq(RestaurantSystem.of(world).restaurant_ids(), [NewGame.SHACK] as Array[StringName], "one per interior map")
	assert_null(RestaurantSystem.of(world).restaurant(NewGame.FARM), "the farm is no restaurant")
	assert_eq(r.name, "The old shack")
	assert_eq(RestaurantHours.to_text(r.opening_hours), "11:00-14:30, 17:00-22:00", "CONTENT 1 default hours")
	assert_eq(r.menu, [&"kappa_maki", &"salmon_nigiri"] as Array[StringName],
			"every dish unlocked at the start (tamago_nigiri moved to K1 in M1-11)")
	assert_false(r.is_open, "a new game starts at 06:00")


func test_opening_hours_at_their_boundaries() -> void:
	var seen: Dictionary[int, bool] = {}
	var expect: Array[Array] = [
		[10, 59, false, &""], [11, 0, true, RestaurantSystem.EVENT_OPENED],
		[14, 29, true, &""], [14, 30, false, RestaurantSystem.EVENT_CLOSED],
		[16, 59, false, &""], [17, 0, true, RestaurantSystem.EVENT_OPENED],
		[21, 59, true, &""], [22, 0, false, RestaurantSystem.EVENT_CLOSED],
		[23, 59, false, &""], [0, 0, false, &""],
	]
	for row: Array in expect:
		var hour: int = row[0]
		var minute: int = row[1]
		var open: bool = row[2]
		var events: Array[SimEvent] = _run_to(hour, minute)
		var label: String = "%02d:%02d" % [hour, minute]
		assert_eq(_shack().is_open, open, label)
		assert_eq(RestaurantSystem.is_open_now(world, NewGame.SHACK), open, label + " (from the clock)")
		var expected_event: StringName = row[3]
		if expected_event.is_empty():
			assert_eq(events.size(), 0, label + ": no event")
		else:
			assert_eq(events.size(), 1, label + ": one event")
			if events.size() == 1:
				assert_eq(events[0].type, expected_event, label)
				assert_eq(DataRead.as_string(events[0].data.get("map")), "shack")
		seen[hour * 60 + minute] = true
	assert_eq(seen.size(), expect.size())


func test_set_opening_hours() -> void:
	var hours: Array[TimeWindow] = [RestaurantHours.window(18 * 60, 23 * 60), RestaurantHours.window(9 * 60, 12 * 60)]
	assert_eq(GridTestSupport.run(world, SetOpeningHoursCommand.new(NewGame.SHACK, hours)), "")
	assert_eq(RestaurantHours.to_text(_shack().opening_hours), "09:00-12:00, 18:00-23:00", "stored sorted")
	assert_eq(world.events.of_type(RestaurantSystem.EVENT_HOURS_CHANGED).size(), 1)
	_run_to(9, 0)
	assert_true(_shack().is_open)
	_run_to(12, 0)
	assert_false(_shack().is_open)
	var bad: Array[Array] = [
		[[RestaurantHours.window(10 * 60, 9 * 60)], "must end after it starts"],
		[[RestaurantHours.window(9 * 60, 12 * 60), RestaurantHours.window(11 * 60, 13 * 60)], "overlap"],
		[[RestaurantHours.window(-1, 60)], "between 00:00 and 24:00"],
		[[RestaurantHours.window(0, 60), RestaurantHours.window(60, 120), RestaurantHours.window(120, 180),
				RestaurantHours.window(180, 240), RestaurantHours.window(240, 300)], "At most 4"],
	]
	for c: Array in bad:
		var windows: Array[TimeWindow] = []
		var case_windows: Array = c[0]
		windows.assign(case_windows)
		var reason: String = SetOpeningHoursCommand.new(NewGame.SHACK, windows).validate(world)
		assert_string_contains(reason, str(c[1]))
	var none: Array[TimeWindow] = []
	assert_eq(SetOpeningHoursCommand.new(NewGame.SHACK, none).validate(world), "", "closed all day is allowed")
	assert_eq(SetOpeningHoursCommand.new(NewGame.FARM, none).validate(world), "\"farm\" is not a restaurant")
	assert_eq(RestaurantHours.window_text(RestaurantHours.window(10 * 60, 9 * 60)), "10:00-09:00")


func test_rename() -> void:
	assert_eq(GridTestSupport.run(world, RenameRestaurantCommand.new(NewGame.SHACK, "  Shiokaze Sushi ")), "")
	assert_eq(_shack().name, "Shiokaze Sushi", "trimmed")
	assert_eq(RenameRestaurantCommand.new(NewGame.SHACK, "   ").validate(world), "The name can't be empty")
	assert_eq(RenameRestaurantCommand.new(NewGame.SHACK, "x".repeat(33)).validate(world),
			"The name is too long (at most 32 characters)")
	assert_eq(RenameRestaurantCommand.new(&"nowhere", "A").validate(world), "Unknown map \"nowhere\"")


func test_floor_and_wall_styles() -> void:
	world.step()
	assert_eq(RestaurantSystem.surface_at(world, NewGame.SHACK, Vector2i(3, 2)).id, &"stone_tiles", "kitchen floor")
	assert_eq(RestaurantSystem.surface_at(world, NewGame.SHACK, Vector2i(3, 8)).id, &"wood_boards", "dining: default")
	assert_eq(RestaurantSystem.surface_at(world, NewGame.SHACK, Vector2i(3, 0)).id, &"plaster", "walls: default")
	# A wall style over the whole back half paints only its wall tiles.
	var cmd: PaintSurfaceCommand = PaintSurfaceCommand.new(NewGame.SHACK, &"wood_panel", Rect2i(0, 0, 16, 6))
	assert_eq(GridTestSupport.run(world, cmd), "")
	var painted: Array[SimEvent] = world.events.of_type(RestaurantSystem.EVENT_SURFACE_PAINTED)
	assert_eq(painted.size(), 1)
	var tiles: int = painted[0].data.get("tiles")
	assert_eq(tiles, 16 + 5 * 2, "the back wall and the side walls of rows 1-5")
	assert_eq(RestaurantSystem.surface_at(world, NewGame.SHACK, Vector2i(0, 3)).id, &"wood_panel")
	assert_eq(RestaurantSystem.surface_at(world, NewGame.SHACK, Vector2i(3, 2)).id, &"stone_tiles", "floor untouched")
	assert_eq(world.map(NewGame.SHACK).terrain_at(3, 0), WorldGrid.Terrain.WALL, "walls stay walls")
	# A floor style over the kitchen.
	assert_eq(GridTestSupport.run(world, PaintSurfaceCommand.new(NewGame.SHACK, &"wood_boards", Rect2i(0, 0, 4, 4))), "")
	assert_eq(RestaurantSystem.surface_at(world, NewGame.SHACK, Vector2i(2, 2)).id, &"wood_boards")
	assert_eq(RestaurantSystem.surface_at(world, NewGame.SHACK, Vector2i(0, 2)).id, &"wood_panel", "a wall tile")
	var rejects: Array[Array] = [
		[PaintSurfaceCommand.new(NewGame.SHACK, &"plaster", Rect2i(3, 3, 2, 2)), "No wall tiles there"],
		[PaintSurfaceCommand.new(NewGame.SHACK, &"marble", Rect2i(3, 3, 2, 2)), "Unknown style \"marble\""],
		[PaintSurfaceCommand.new(NewGame.SHACK, &"stone_tiles", Rect2i(10, 10, 9, 9)), "Outside the room"],
		[PaintSurfaceCommand.new(NewGame.SHACK, &"stone_tiles", Rect2i(3, 3, 0, 2)), "The area is empty"],
		[PaintSurfaceCommand.new(NewGame.FARM, &"stone_tiles", Rect2i(3, 3, 1, 1)), "\"farm\" is not a restaurant"],
	]
	for c: Array in rejects:
		var paint: PaintSurfaceCommand = c[0]
		assert_eq(paint.validate(world), str(c[1]))


func test_validation_never_registers_a_restaurant() -> void:
	assert_null(_shack(), "nothing before the first tick")
	assert_eq(RenameRestaurantCommand.new(NewGame.SHACK, "A").validate(world), "")
	assert_eq(PaintSurfaceCommand.new(NewGame.SHACK, &"wood_panel", Rect2i(0, 0, 2, 2)).validate(world), "")
	assert_null(_shack(), "validate is a dry run")
	assert_eq(RestaurantSystem.peek(world, NewGame.SHACK).name, "The old shack", "peek sets one up without keeping it")


func test_commands_on_tick_0_and_the_command_log() -> void:
	var cmds: Array[SimCommand] = [
		RenameRestaurantCommand.new(NewGame.SHACK, "Umi"),
		SetOpeningHoursCommand.new(NewGame.SHACK, [RestaurantHours.window(600, 900)] as Array[TimeWindow]),
		PaintSurfaceCommand.new(NewGame.SHACK, &"wood_panel", Rect2i(0, 0, 16, 1)),
	]
	for c: SimCommand in cmds:
		var copy: SimCommand = SimCommand.from_dict(DataRead.as_dict(JSON.parse_string(JSON.stringify(c.to_dict()))))
		assert_eq(Canonical.to_text(copy.to_dict()), Canonical.to_text(c.to_dict()), str(c))
		world.commands.push(copy)
	world.step()
	assert_eq(world.events.of_type(CommandSystem.EVENT_REJECTED).size(), 0)
	assert_eq(_shack().name, "Umi")
	assert_eq(RestaurantHours.to_text(_shack().opening_hours), "10:00-15:00")
	assert_eq(_shack().surfaces.count(&"wood_panel"), 16)


func test_save_round_trip_and_determinism() -> void:
	GridTestSupport.run(world, RenameRestaurantCommand.new(NewGame.SHACK, "Umi"))
	GridTestSupport.run(world, PaintSurfaceCommand.new(NewGame.SHACK, &"wood_panel", Rect2i(0, 0, 16, 1)))
	_run_to(11, 30)
	var loaded: SimWorld = SimWorld.from_dict(DataRead.as_dict(JSON.parse_string(JSON.stringify(world.to_dict()))))
	assert_eq(loaded.state_hash(), world.state_hash(), "save -> load keeps the hash")
	var r: RestaurantState = RestaurantSystem.of(loaded).restaurant(NewGame.SHACK)
	assert_eq(r.name, "Umi")
	assert_true(r.is_open)
	assert_eq(r.surfaces.count(&"wood_panel"), 16)
	for i: int in 1600:
		world.step()
		loaded.step()
	assert_eq(loaded.state_hash(), world.state_hash(), "both worlds stay equal past the 14:30 closing")
	assert_false(RestaurantSystem.of(loaded).restaurant(NewGame.SHACK).is_open)


func test_fast_forward_follows_the_hours() -> void:
	world.step()
	for i: int in 12:
		world.fast_forward_step(30.0)
	assert_eq(world.clock.time_string(), "12:00")
	assert_true(_shack().is_open, "open after a coarse jump into lunch")
