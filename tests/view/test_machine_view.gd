extends GutTest
## M1-08: MachineView draws the farm machines with their models (and no
## placeholder box), shows a status icon for a stopped machine, hides it while
## working, and pops one output crate on `machine_batch_done`.

var _view: MachineView = null


func before_each() -> void:
	_view = MachineView.new()
	add_child(_view)


func after_each() -> void:
	_view.free()


## A new-game world, plus one fillet station on the farm.
func _world_with_fillet() -> SimWorld:
	var world: SimWorld = NewGame.create_world(5)
	world.step()
	var reason: String = GridTestSupport.run(world,
			PlaceStructureCommand.new(NewGame.FARM, &"fillet_station", Vector2i(62, 120)))
	assert_eq(reason, "", "the fillet station goes down")
	world.step()
	return world


## 1. The fillet station gets its model; StructurePlaceholders skips it.
func test_the_fillet_station_gets_its_model_and_no_placeholder() -> void:
	var world: SimWorld = _world_with_fillet()
	_view.show_world(world)
	var station: PlacedStructure = world.map(NewGame.FARM).structures_of(&"fillet_station")[0]
	assert_eq(_view.model_count(), 1, "one model for the one machine")
	var model: Node3D = _view.model_of(station.id)
	assert_not_null(model, "the model node")
	if model != null:
		assert_almost_eq(model.position.x, station.origin.x + station.size.x * 0.5, 0.001,
				"footprint centre")
		assert_almost_eq(model.position.z, station.origin.y + station.size.y * 0.5, 0.001)
	assert_true(MachineView.draws(&"fillet_station"), "MachineView draws the fillet station")
	assert_true(MachineView.draws(&"rice_mill"), "and the rice mill")
	assert_false(MachineView.draws(&"export_dock"), "but not the dock")
	var boxes: StructurePlaceholders = StructurePlaceholders.new()
	boxes.map_id = NewGame.FARM
	add_child(boxes)
	boxes.show_world(world)
	assert_null(boxes.get_node_or_null("fillet_station_%d" % station.id), "no box for the machine")
	boxes.free()


## 2. Status icons: output_full and broken show the stopped icon, no_input and
## no_staff the warning, working and idle show none.
func test_status_icons_follow_machine_status_events() -> void:
	var world: SimWorld = _world_with_fillet()
	_view.show_world(world)
	var station: PlacedStructure = world.map(NewGame.FARM).structures_of(&"fillet_station")[0]
	var fresh: Texture2D = _view.icon_texture_of(station.id)
	assert_not_null(fresh, "an empty machine shows its status from the sim on show")
	if fresh != null:
		assert_eq(fresh.resource_path, "res://assets/icons/ui/status_warning.svg", "empty means no input: the warning triangle")
	_view.handle_events([_status(station.id, MachineState.OUTPUT_FULL)])
	assert_not_null(_view.icon_texture_of(station.id), "output full shows an icon")
	var stopped: Texture2D = _view.icon_texture_of(station.id)
	_view.handle_events([_status(station.id, MachineState.WORKING)])
	assert_null(_view.icon_texture_of(station.id), "working hides the icon")
	_view.handle_events([_status(station.id, MachineState.NO_INPUT)])
	var warn: Texture2D = _view.icon_texture_of(station.id)
	assert_not_null(warn, "no input shows the warning icon")
	if stopped != null and warn != null:
		assert_ne(stopped, warn, "the two icons are different textures")
	_view.handle_events([_status(station.id, MachineState.IDLE)])
	assert_null(_view.icon_texture_of(station.id), "idle shows no icon")


## 3. `machine_batch_done` pops one crate; it is gone after 0.8 s.
func test_batch_done_pops_one_crate_that_goes_away() -> void:
	var world: SimWorld = _world_with_fillet()
	_view.show_world(world)
	var station: PlacedStructure = world.map(NewGame.FARM).structures_of(&"fillet_station")[0]
	var done: SimEvent = SimEvent.new(MachineSystem.EVENT_BATCH_DONE, station.id,
			{"map": String(NewGame.FARM), "recipe": "fillet_salmon",
				"outputs": [{"item": "salmon_portion", "qty": 12}]})
	_view.handle_events([done])
	assert_eq(_view.pop_count(), 1, "one pop")
	for i: int in 45:
		_view.update_pops(1.0 / 60.0)
	assert_eq(_view.pop_count(), 1, "still rising before 0.8 s")
	for i: int in 10:
		_view.update_pops(1.0 / 60.0)
	assert_eq(_view.pop_count(), 0, "gone after 0.8 s")


## 4. A removed structure loses its model.
func test_structure_removed_takes_the_model_away() -> void:
	var world: SimWorld = _world_with_fillet()
	_view.show_world(world)
	var station: PlacedStructure = world.map(NewGame.FARM).structures_of(&"fillet_station")[0]
	var id: int = station.id
	world.step()
	GridTestSupport.run(world, RemoveStructureCommand.new(NewGame.FARM, id))
	assert_eq(world.map(NewGame.FARM).structure(id), null, "the grid dropped it")
	var events: Array[SimEvent] = []
	for e: SimEvent in world.events.of_type(&"structure_removed"):
		events.append(e)
	assert_eq(events.size(), 1, "one removal event")
	_view.handle_events(events)
	assert_eq(_view.model_count(), 0, "the model is gone")
	assert_null(_view.model_of(id), "and the lookup is empty")


## A fake `machine_status` event for structure [param id].
func _status(id: int, status: StringName) -> SimEvent:
	return SimEvent.new(MachineSystem.EVENT_STATUS, id,
			{"map": String(NewGame.FARM), "status": String(status)})
