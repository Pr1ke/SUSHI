extends GutTest
## Map switching in the main scene (M1-09, D4, GDD §7): one MapView root per
## map with only the active one in the tree, the camera remembered per map,
## `M` and the facade click, the tab bar, the interior's near walls following
## the camera, and every map ticking whichever is shown.

const MAIN_SCENE: String = "res://src/app/main.tscn"
const WINDOW: Vector2i = Vector2i(1280, 720)
## A tile of the shack's facade on the farm (map.json: 6 x 5 at 78, 150).
const FACADE_TILE: Vector2i = Vector2i(80, 152)

var _main: Node = null
var _saved_world: SimWorld = null
var _saved_paused: bool = false


func before_all() -> void:
	_saved_world = SimDriver.world
	_saved_paused = SimDriver.paused


func after_all() -> void:
	SimDriver.set_world(_saved_world)
	SimDriver.set_paused(_saved_paused)
	PixelDetail.enable(false)


func before_each() -> void:
	SimDriver.set_paused(true)
	SimDriver.set_world(NewGame.create_world(7))
	var window: SubViewport = SubViewport.new()
	window.size = WINDOW
	add_child_autofree(window)
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	window.add_child(_main)
	await wait_process_frames(2)


func _view() -> WorldView:
	return _main.get_node(^"PixelViewport/SubViewport/WorldView") as WorldView


func _map_roots() -> Array[MapView]:
	var out: Array[MapView] = []
	for child: Node in _view().get_children():
		if child is MapView:
			out.append(child as MapView)
	return out


func _shack_view() -> InteriorMapView:
	return _view().map_view(NewGame.SHACK) as InteriorMapView


func test_the_farm_shows_first_and_one_map_root_is_in_the_tree() -> void:
	var wv: WorldView = _view()
	assert_eq(wv.active_map(), NewGame.FARM)
	assert_eq(_map_roots().size(), 1)
	assert_true(_view().farm_view.is_inside_tree())
	assert_true(wv.show_map(NewGame.SHACK))
	await wait_process_frames(1)
	var roots: Array[MapView] = _map_roots()
	assert_eq(roots.size(), 1, "only the shown map is in the tree")
	assert_eq(roots[0].map_id, NewGame.SHACK)
	assert_false(wv.farm_view.is_inside_tree(), "the farm left the tree")
	assert_eq(wv.cursor.terrain, _shack_view().terrain_source(), "the cursor picks on the room")
	assert_eq(wv.camera.bounds, Rect2(0, 0, 16, 12))
	assert_true(wv.show_map(NewGame.FARM))
	assert_eq(_map_roots()[0], wv.farm_view)
	assert_false(_shack_view().is_inside_tree())
	assert_false(wv.show_map(&"attic"), "no such map")
	assert_eq(wv.active_map(), NewGame.FARM)


func test_the_shack_shows_its_start_layout() -> void:
	_view().show_map(NewGame.SHACK)
	var grid: WorldGrid = SimDriver.world.map(NewGame.SHACK)
	var doors: int = grid.structures_of(&"door").size()
	assert_eq(_shack_view().furniture.piece_count(), grid.structure_count() - doors,
			"one piece per structure; the room draws the door")
	assert_not_null(_shack_view().rig, "its own light rig")


func test_the_camera_is_remembered_per_map() -> void:
	var wv: WorldView = _view()
	wv.camera.snap_to(Vector2(60.5, 118.5), 1, 18.0)
	wv.show_map(NewGame.SHACK)
	assert_almost_eq(wv.camera.target_size, InteriorMapView.START_SIZE, 1e-4, "the room's start view")
	assert_eq(wv.camera.get_yaw_step(), 0)
	wv.camera.snap_to(Vector2(5.5, 4.5), 3, 10.0)
	wv.show_map(NewGame.FARM)
	assert_almost_eq(wv.camera.target_focus.x, 60.5, 1e-3)
	assert_almost_eq(wv.camera.target_focus.z, 118.5, 1e-3)
	assert_eq(wv.camera.get_yaw_step(), 1)
	assert_almost_eq(wv.camera.target_size, 18.0, 1e-4)
	wv.show_map(NewGame.SHACK)
	assert_almost_eq(wv.camera.target_focus.x, 5.5, 1e-3)
	assert_almost_eq(wv.camera.target_focus.z, 4.5, 1e-3)
	assert_eq(wv.camera.get_yaw_step(), 3)
	assert_almost_eq(wv.camera.target_size, 10.0, 1e-4)


func test_m_switches_farm_and_last_restaurant() -> void:
	var wv: WorldView = _view()
	watch_signals(wv)
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_M
	key.physical_keycode = KEY_M
	key.pressed = true
	wv._unhandled_input(key)
	assert_eq(wv.active_map(), NewGame.SHACK, "M from the farm opens the restaurant")
	assert_signal_emitted_with_parameters(wv, "map_changed", [NewGame.SHACK])
	wv._unhandled_input(key)
	assert_eq(wv.active_map(), NewGame.FARM, "and M goes back")
	assert_eq(wv.last_restaurant(), NewGame.SHACK)


func test_clicking_the_facade_opens_the_shack() -> void:
	var wv: WorldView = _view()
	assert_false(wv.open_structure_at(Vector2i(10, 10)), "no building there")
	assert_eq(wv.active_map(), NewGame.FARM)
	assert_true(wv.open_structure_at(FACADE_TILE))
	assert_eq(wv.active_map(), NewGame.SHACK)


func test_near_walls_turn_with_the_camera() -> void:
	var n: int = InteriorLayout.BIT[InteriorLayout.Side.NORTH]
	var e: int = InteriorLayout.BIT[InteriorLayout.Side.EAST]
	var s: int = InteriorLayout.BIT[InteriorLayout.Side.SOUTH]
	var w: int = InteriorLayout.BIT[InteriorLayout.Side.WEST]
	assert_eq(InteriorLayout.near_sides(45.0), e | s, "step 0 looks from the south-east")
	assert_eq(InteriorLayout.near_sides(135.0), e | n)
	assert_eq(InteriorLayout.near_sides(225.0), w | n)
	assert_eq(InteriorLayout.near_sides(315.0), w | s)
	var wv: WorldView = _view()
	wv.show_map(NewGame.SHACK)
	await wait_process_frames(1)
	var room: InteriorRoom = _shack_view().room
	assert_true(room.is_full(InteriorLayout.Side.NORTH))
	assert_true(room.is_full(InteriorLayout.Side.WEST))
	assert_false(room.is_full(InteriorLayout.Side.SOUTH), "the near walls are stubs")
	assert_false(room.is_full(InteriorLayout.Side.EAST))
	wv.camera.snap_to(Vector2(8.0, 6.0), 2, 14.0)
	await wait_process_frames(1)
	assert_false(room.is_full(InteriorLayout.Side.NORTH), "turned: the back wall is near now")
	assert_false(room.is_full(InteriorLayout.Side.WEST))
	assert_true(room.is_full(InteriorLayout.Side.SOUTH))
	assert_true(room.is_full(InteriorLayout.Side.EAST))


func test_every_map_ticks_whichever_is_shown() -> void:
	var wv: WorldView = _view()
	var world: SimWorld = SimDriver.world
	wv.show_map(NewGame.SHACK)
	var farm: WorldGrid = world.map(NewGame.FARM)
	var farm_count: int = farm.structure_count()
	SimDriver.push_command(PlaceStructureCommand.new(NewGame.FARM, &"round_tank", Vector2i(52, 106), 0))
	SimDriver.fast_forward(5.0 * 60.0 + 30.0, false)
	assert_eq(farm.structure_count(), farm_count + 1, "a farm command applied while the shack is shown")
	assert_true(RestaurantSystem.is_open_now(world, NewGame.SHACK), "11:30: the shack opened")
	assert_true(RestaurantSystem.of(world).restaurant(NewGame.SHACK).is_open)
	wv.show_map(NewGame.FARM)
	var shack: WorldGrid = world.map(NewGame.SHACK)
	SimDriver.push_command(PlaceStructureCommand.new(NewGame.SHACK, &"pass", Vector2i(3, 8), 0))
	SimDriver.fast_forward(3.0 * 60.0, false)
	assert_false(RestaurantSystem.of(world).restaurant(NewGame.SHACK).is_open, "14:30: closed again, unseen")
	assert_eq(shack.structures_of(&"pass").size(), 2, "a shack command applied while the farm is shown")
	wv.show_map(NewGame.SHACK)
	var doors: int = shack.structures_of(&"door").size()
	assert_eq(_shack_view().furniture.piece_count(), shack.structure_count() - doors, "the room shows it")


func test_the_light_follows_the_clock_on_the_shown_map() -> void:
	var wv: WorldView = _view()
	wv.show_map(NewGame.SHACK)
	SimDriver.fast_forward(90.0, false)
	await wait_process_frames(1)
	var minute: int = SimDriver.world.clock.minute_of_day_whole()
	assert_almost_eq(_shack_view().rig.hour, float(minute) / 60.0, 1e-4)


func test_the_tab_bar_lists_the_maps_and_switches() -> void:
	var tabs: MapTabBar = _main.get_node(^"UI/MapTabBar") as MapTabBar
	assert_not_null(tabs)
	assert_eq(tabs.tab_ids(), [NewGame.FARM, NewGame.SHACK] as Array[StringName])
	assert_eq(tabs.tab(NewGame.SHACK).text, "The old shack")
	assert_true(tabs.tab(NewGame.FARM).button_pressed)
	tabs.tab(NewGame.SHACK).pressed.emit()
	assert_eq(_view().active_map(), NewGame.SHACK)
	assert_true(tabs.tab(NewGame.SHACK).button_pressed)
	assert_false(tabs.tab(NewGame.FARM).button_pressed)
	_view().toggle_map()
	assert_true(tabs.tab(NewGame.FARM).button_pressed, "follows M too")
	SimDriver.push_command(RenameRestaurantCommand.new(NewGame.SHACK, "Shiokaze Sushi"))
	SimDriver.fast_forward(1.0, false)
	assert_eq(tabs.tab(NewGame.SHACK).text, "Shiokaze Sushi", "renamed")


func test_every_surface_swatch_is_in_the_palette() -> void:
	for s: SurfaceDef in SimDriver.world.content.all_surfaces():
		for ref: String in s.swatches:
			assert_true(Palette.has(ref.get_slice(":", 0)), "%s: %s" % [s.id, ref])
