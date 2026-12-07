extends GutTest
## M1-02: TanksView draws a TankView per tank of its map, with a school of
## min(count, 40) fish sized by weight, follows livestock events (effects,
## frenzy) and re-reads drifting tanks round-robin; boids run under a fish
## budget and only on screen.

var _view: TanksView = null
var _run: ScenarioRun = null


func before_each() -> void:
	_view = TanksView.new()
	add_child(_view)


func after_each() -> void:
	_view.free()
	_run = null


func _show(scenario: String) -> SimWorld:
	_run = ScenarioRun.start(ScenarioLoader.load_named(scenario))
	assert_true(_run.is_ok(), "scenario %s runs" % scenario)
	_view.show_world(_run.world)
	return _run.world


func _tank_at(world: SimWorld, x: int, y: int) -> int:
	return world.map(&"farm").occupant(WorldGrid.Layer.BUILDING, x, y)


func test_one_view_per_tank_centred_on_its_footprint() -> void:
	var world: SimWorld = _show("livestock")
	var tanks: Array[PlacedStructure] = world.map(&"farm").structures_of(&"round_tank")
	assert_eq(_view.tank_count(), tanks.size())
	for s: PlacedStructure in tanks:
		var tv: TankView = _view.tank_view(s.id)
		assert_not_null(tv)
		if tv != null:
			assert_almost_eq(tv.position.x, s.origin.x + 1.5, 0.001, "centred on the 3 x 3 footprint")
			assert_almost_eq(tv.position.z, s.origin.y + 1.5, 0.001)
			assert_not_null(ModelLibrary.find_part(tv.model, "water"), "the real tank model")
	_view.show_world(SimWorld.new(1))
	assert_eq(_view.tank_count(), 0, "a world without the map draws nothing")


func test_school_follows_the_cohort() -> void:
	var world: SimWorld = _show("livestock")
	var id: int = _tank_at(world, 42, 116)
	var t: TankState = LivestockSystem.of(world).tank(id)
	assert_eq(_view.tank_view(id).school.fish_drawn(), t.cohort.count, "one fish per fish up to 40")
	assert_eq(TankView.school_size(20), 20)
	assert_eq(TankView.school_size(2), 2)
	assert_eq(TankView.school_size(500), FishSchool.MAX_FISH, "capped at 40 (TECH §5)")
	assert_eq(TankView.school_size(0), 0)


func test_twenty_fish_and_two_fish_differ() -> void:
	var world: SimWorld = _show("tanks")
	var full: TankView = _view.tank_view(_tank_at(world, 42, 116))
	var few: TankView = _view.tank_view(_tank_at(world, 37, 111))
	assert_eq(full.school.fish_drawn(), 20)
	assert_eq(few.school.fish_drawn(), 2)


func test_fish_scale_grows_with_the_cube_root_of_weight() -> void:
	assert_almost_eq(TankView.fish_scale_for(4.0, 4.0), TankView.MARKET_SCALE, 0.0001, "market size")
	assert_almost_eq(TankView.fish_scale_for(0.5, 4.0), TankView.MARKET_SCALE * 0.5, 0.0001, "1/8 the weight, half the length")
	assert_almost_eq(TankView.fish_scale_for(0.0, 4.0), TankView.MIN_SCALE, 0.0001, "fry stay visible")
	assert_gt(TankView.fish_scale_for(2.0, 4.0), TankView.fish_scale_for(1.0, 4.0))


func test_murk_from_clarity_and_nutrients() -> void:
	assert_almost_eq(TankView.murk_for(0.8, 10.0, 0.8), 0.0, 0.0001, "clean sea water is clear")
	assert_almost_eq(TankView.murk_for(0.4, 10.0, 0.8), 0.5, 0.0001, "half the clarity, half murky")
	assert_almost_eq(TankView.murk_for(0.8, 100.0, 0.8), 1.0, 0.0001, "full of nutrients")
	assert_almost_eq(TankView.murk_for(0.0, 0.0, 0.8), 1.0, 0.0001)


func test_still_water_turns_murky_and_stresses_the_fish() -> void:
	var world: SimWorld = _show("livestock")
	var good: int = _tank_at(world, 42, 116)
	var bad: int = _tank_at(world, 42, 120)
	for i: int in 36000:  # 60 game hours
		world.step()
	_view.show_world(world)
	for i: int in 200:
		_view.update_views(0.05)
	var good_view: TankView = _view.tank_view(good)
	var bad_view: TankView = _view.tank_view(bad)
	assert_gt(bad_view.target_murk, good_view.target_murk + 0.2, "still water is murkier")
	assert_gt(bad_view.murk, 0.2, "the drawn murk follows")
	assert_gt(bad_view.school.stress, good_view.school.stress, "stressed fish desaturate")
	assert_true(good_view.connected, "the piped tank shows inlet bubbles")
	assert_false(bad_view.connected)


func test_stressed_fish_swim_slower() -> void:
	var calm: FishSchool = _school(0.0)
	var stressed: FishSchool = _school(1.0)
	assert_lt(_mean_speed(stressed), _mean_speed(calm) * 0.6, "stressed fish move slowly (ART §7)")
	calm.free()
	stressed.free()


func test_fed_event_starts_a_frenzy_with_pellets_and_bubbles() -> void:
	var world: SimWorld = _show("livestock")
	var id: int = _tank_at(world, 42, 116)
	var tv: TankView = _view.tank_view(id)
	_view.handle_events([SimEvent.new(LivestockSystem.EVENT_FED, id, {"map": "farm"})] as Array[SimEvent])
	assert_gt(tv.frenzy_left, 0.0)
	assert_gt(_view.fx.sprite_count(), 0, "pellets")
	assert_gt(_view.fx.inside_count(), 0, "bubbles under the water")
	var y0: float = _mean_y(tv.school)
	for i: int in 60:
		_view.update_views(1.0 / 30.0)
	assert_gt(tv.school.frenzy, 0.5, "still in the frenzy after 2 s")
	assert_gt(_mean_y(tv.school), y0, "fish rise to the pellets")
	for i: int in 300:
		_view.update_views(1.0 / 30.0)
	assert_eq(tv.school.frenzy, 0.0, "the frenzy ends")
	assert_lte(_view.fx.sprite_count(), 2, "pellets and splashes expired; only the inlet trickle is left")


func test_harvest_event_splashes_and_sparkles() -> void:
	var world: SimWorld = _show("livestock")
	var id: int = _tank_at(world, 42, 116)
	var cmd: HarvestTankCommand = HarvestTankCommand.new(&"farm", id)
	assert_eq(GridTestSupport.run(world, cmd), "")
	var events: Array[SimEvent] = world.events.items()
	assert_false(world.events.of_type(LivestockSystem.EVENT_HARVESTED).is_empty())
	_view.handle_events(events)
	assert_gt(_view.fx.sprite_count(), 20, "a big splash and sparkles")
	assert_eq(_view.tank_view(id).school.fish_drawn(), 0, "the harvested tank is empty")


func test_other_entities_events_are_ignored() -> void:
	var world: SimWorld = _show("livestock")
	_view.handle_events([SimEvent.new(LivestockSystem.EVENT_HARVESTED, 999999, {"map": "farm"})] as Array[SimEvent])
	assert_eq(_view.fx.sprite_count(), 0, "a crop harvest is not a tank")
	assert_eq(_view.tank_count(), 2)
	assert_not_null(world)


func test_placing_a_tank_rebuilds() -> void:
	var world: SimWorld = _show("livestock")
	var cmd: PlaceStructureCommand = PlaceStructureCommand.new(&"farm", &"round_tank", Vector2i(48, 116))
	assert_eq(GridTestSupport.run(world, cmd), "")
	_view.handle_events(world.events.items())
	assert_eq(_view.tank_count(), 3)
	assert_eq(_view.tank_view(cmd.placed_id).school.fish_drawn(), 0, "a new tank is empty")


func test_round_robin_reads_drifting_tanks() -> void:
	var world: SimWorld = _show("livestock")
	var id: int = _tank_at(world, 42, 120)
	var before: float = _view.tank_view(id).target_murk
	for i: int in 30000:
		world.step()
	for i: int in 4:
		_view.handle_events([] as Array[SimEvent])
	assert_gt(_view.tank_view(id).target_murk, before, "re-read without an event")


func test_boids_run_under_the_fish_budget() -> void:
	_show("stress_tanks")
	assert_eq(_view.tank_count(), 31, "30 stocked tanks plus the empty starting tank")
	var ids: Array[int] = []
	for c: Node in _view.get_children():
		var tv: TankView = c as TankView
		if tv != null and tv.school.fish_drawn() > 0:
			ids.append(tv.tank_id)
			assert_eq(tv.school.fish_drawn(), 20)
	assert_eq(ids.size(), 30)
	_view.update_views(1.0 / 60.0)
	var waiting: int = 0
	for id: int in ids:
		if _view.tank_view(id).pending_dt > 0.0:
			waiting += 1
	var stepped: int = 30 - waiting
	assert_lte(stepped * 20, TanksView.FISH_BUDGET, "at most the budget per frame")
	assert_gt(stepped, 0)
	_view.update_views(1.0 / 60.0)
	_view.update_views(1.0 / 60.0)
	for id: int in ids:
		assert_lt(_view.tank_view(id).pending_dt, 2.5 / 60.0, "every school gets a turn within 3 frames")


func test_off_screen_tanks_skip_boids() -> void:
	var world: SimWorld = _show("livestock")
	var cam: Camera3D = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 8.0
	add_child(cam)
	var near_id: int = _tank_at(world, 42, 116)
	var target: Vector3 = _view.tank_view(near_id).global_position
	cam.look_at_from_position(target + Vector3(20.0, 20.0, 20.0), target)
	_view.camera = cam
	_view.update_views(1.0 / 60.0)
	assert_true(_view.is_on_screen(near_id), "the tank in view")
	cam.look_at_from_position(target + Vector3(500.0, 20.0, 520.0), target + Vector3(480.0, 0.0, 500.0))
	_view.update_views(1.0 / 60.0)
	assert_false(_view.is_on_screen(near_id), "far off screen")
	var pending: float = _view.tank_view(near_id).pending_dt
	_view.update_views(1.0 / 60.0)
	assert_gt(_view.tank_view(near_id).pending_dt, pending, "its boids wait")
	cam.free()


func test_school_resize_keeps_the_fish_swimming() -> void:
	var school: FishSchool = _school(0.0)
	school.count = 10
	var kept: Vector3 = school.fish_position(3)
	school.count = 9
	assert_eq(school.fish_drawn(), 9)
	assert_eq(school.fish_position(3), kept, "a loss does not reset the school")
	school.count = 12
	assert_eq(school.fish_position(3), kept)
	assert_eq(school.multimesh.instance_count, 12)
	school.free()


func test_fx_sprites_stay_in_the_water_and_expire() -> void:
	var fx: TankFx = _view.fx
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	fx.bubbles(Vector3(0.0, 0.3, 0.0), 10, 0.5, 1.0, rng, 0.0)
	fx.splash(Vector3(0.0, 1.0, 0.0), 10, 1.0, rng)
	fx.sparkles(Vector3(0.0, 1.3, 0.0), 4, 1.0, rng)
	assert_eq(fx.inside_count(), 10, "bubbles draw under the water")
	assert_eq(fx.sprite_count(), 24)
	for i: int in 240:
		fx.advance(1.0 / 60.0)
	assert_eq(fx.sprite_count(), 0, "everything pops, lands or fades within 4 s")


func test_fx_atlas_is_crisp_masks() -> void:
	var img: Image = TankFx.build_atlas()
	assert_eq(img.get_width(), TankFx.CELL_PX * TankFx.ATLAS.size())
	for y: int in img.get_height():
		for x: int in img.get_width():
			var a: float = img.get_pixel(x, y).a
			assert_true(is_equal_approx(a, 0.0) or is_equal_approx(a, 1.0) or absf(a - 0.5) < 0.01,
					"only empty, colour or highlight texels")


func _school(stress: float) -> FishSchool:
	var school: FishSchool = FishSchool.new()
	school.auto_process = false
	school.count = 20
	school.seed_value = 4
	school.stress = stress
	add_child(school)
	for i: int in 60:
		school.simulate(1.0 / 30.0)
	return school


func _mean_speed(school: FishSchool) -> float:
	var before: PackedVector3Array = PackedVector3Array()
	for i: int in school.fish_drawn():
		before.append(school.fish_position(i))
	school.simulate(0.1)
	var total: float = 0.0
	for i: int in school.fish_drawn():
		total += school.fish_position(i).distance_to(before[i])
	return total / float(school.fish_drawn())


func _mean_y(school: FishSchool) -> float:
	var total: float = 0.0
	for i: int in school.fish_drawn():
		total += school.fish_position(i).y
	return total / float(maxi(school.fish_drawn(), 1))


func test_school_buffer_matches_looking_at() -> void:
	var school: FishSchool = _school(0.0)
	school.fish_scale = 0.5
	school.simulate(0.0001)
	for i: int in school.fish_drawn():
		var xf: Transform3D = school.written_transform(i)
		assert_almost_eq(xf.origin.distance_to(school.fish_position(i)), 0.0, 0.0001, "origin")
		var head: Vector3 = -xf.basis.z.normalized()
		assert_gt(xf.basis.y.y, 0.0, "upright")
		var want: Basis = Basis.looking_at(head, Vector3.UP).scaled(Vector3.ONE * xf.basis.x.length())
		assert_almost_eq((want.x - xf.basis.x).length(), 0.0, 0.0001, "same basis as looking_at")
		assert_almost_eq((want.y - xf.basis.y).length(), 0.0, 0.0001)
		assert_almost_eq((want.z - xf.basis.z).length(), 0.0, 0.0001)
	school.free()
