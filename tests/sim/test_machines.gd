extends GutTest
## M1-08: machines run recipes from data with input and output buffers, a status
## and events; the machine side of processing v1 (operators and hauls are P03b).

## The fixture machine: 1 × 1, no operator, 2 crates in, 2 crates out (one per output item: chance outputs count at full qty).
const PRESS: Dictionary = {"id": "test_press", "name": "Test press", "category": "farm", "size": [1, 1],
		"recipe_group": "test_press", "minutes": 5.0, "needs_operator": false, "input_crates": 2,
		"output_crates": 2, "cost": 100, "unlock": "start"}
## The fixture machine with a large output (the fast-forward test).
const PRESS_BIG: Dictionary = {"id": "test_press_big", "name": "Test press, big", "category": "farm",
		"size": [1, 1], "recipe_group": "test_press", "minutes": 5.0, "needs_operator": false,
		"input_crates": 4, "output_crates": 10, "cost": 100, "unlock": "start"}
## The fixture machine with room for many batches (the chance-output test).
const PRESS_ROOMY: Dictionary = {"id": "test_press_roomy", "name": "Test press, roomy", "category": "farm",
		"size": [1, 1], "recipe_group": "test_press", "minutes": 5.0, "needs_operator": false,
		"input_crates": 10, "output_crates": 10, "cost": 100, "unlock": "start"}
## The fixture machine with a 4-crate output, sized so three separate per-item
## room checks pass but the batch's outputs together need more crates (the
## output_fits test: 2 + 2 + 2 = 6 > 4).
const PRESS_MIXED: Dictionary = {"id": "test_press_mixed", "name": "Test press, mixed", "category": "farm",
		"size": [1, 1], "recipe_group": "test_press_mixed", "minutes": 5.0, "needs_operator": false,
		"input_crates": 2, "output_crates": 4, "cost": 100, "unlock": "start"}
## The fixture recipe with three outputs (2 rice → 3 rice_bran + 1 fish_scraps +
## 1 salmon_roe at chance 0.5): on a 4-crate output holding one crate (10 units)
## of each item every per-item check passes, but the batch needs 6 crates.
const RECIPE_MIXED: Dictionary = {"id": "press_mixed", "name": "Press rice, mixed", "group": "test_press_mixed",
		"inputs": [{"item": "rice", "qty": 2}],
		"outputs": [{"item": "rice_bran", "qty": 3}, {"item": "fish_scraps", "qty": 1},
				{"item": "salmon_roe", "qty": 1, "chance": 0.5}]}
## The fixture recipe: 2 rice → 1 rice_bran + 1 fish_scraps at chance 0.5.
const RECIPE: Dictionary = {"id": "press_rice", "name": "Press rice", "group": "test_press",
		"inputs": [{"item": "rice", "qty": 2}],
		"outputs": [{"item": "rice_bran", "qty": 1}, {"item": "fish_scraps", "qty": 1, "chance": 0.5}]}
## The owned plot corner of the small map (tiles 0-7 × 0-7), clear of the rock at
## (5, 2) and the road on row 7.
const SPOT: Vector2i = Vector2i(6, 4)
## Game minutes of one live tick.
const TICK_MIN: float = GameClock.TICK_MINUTES
## Ticks for one 5-minute batch.
const BATCH_TICKS: int = 42   # ceil(5.0 / 0.12)

var world: SimWorld
var content: ContentDB


func before_each() -> void:
	content = GridTestSupport.content_with({"machines.json": [PRESS, PRESS_BIG, PRESS_ROOMY, PRESS_MIXED],
			"recipes.json": [RECIPE, RECIPE_MIXED]})
	world = GridTestSupport.small_world(content)


func _system() -> MachineSystem:
	return MachineSystem.of(world)


## Places [param def_id] at [constant SPOT]; returns the rejection reason ("").
## Note that the placement itself runs one tick, so the machine has advanced by
## one tick when this returns.
func _place(def_id: StringName, w: SimWorld = world) -> String:
	return GridTestSupport.run(w, PlaceStructureCommand.new(GridTestSupport.MAP, def_id, SPOT))


## Ticks [param n] times.
func _ticks(n: int, w: SimWorld = world) -> void:
	for i: int in n:
		w.step()


## Puts [param qty] [param item] into [param m]'s input; returns the units moved.
func _feed(m: MachineState, item: StringName, qty: int) -> int:
	return Inventory.put(world, m.input, ItemStack.of(item, qty))


func test_a_machine_registers_with_two_buffers() -> void:
	assert_eq(_place(&"test_press"), "")
	var m: MachineState = _system().machine_at(world, GridTestSupport.MAP, SPOT)
	assert_ne(m, null, "the machine registered")
	assert_eq([m.input.role, m.output.role], [ItemBuffer.INPUT, ItemBuffer.OUTPUT])
	assert_eq([m.input.capacity, m.output.capacity], [2, 2], "crates from the MachineDef")
	assert_eq([m.input.cell, m.output.cell], [SPOT, SPOT], "both at the origin")
	assert_eq([m.input.owner_id, m.output.owner_id], [m.id, m.id])
	var holders: Array[ItemBuffer] = Inventory.holders_at(world, GridTestSupport.MAP, SPOT)
	assert_eq(holders, [m.input, m.output], "Inventory finds both buffers at the origin")


func test_a_batch_takes_exactly_the_recipe_time() -> void:
	assert_eq(_place(&"test_press"), "")
	var m: MachineState = _system().machine_at(world, GridTestSupport.MAP, SPOT)
	assert_eq(_feed(m, &"rice", 2), 2, "the input takes the rice")
	assert_eq(m.input.units(&"rice"), 2)
	# The placement tick ran before the machine existed (it registered lazily),
	# so the batch needs the full 42 ticks from here.
	_ticks(BATCH_TICKS - 1)
	assert_eq(m.batches, 0, "one tick short: nothing yet")
	assert_eq(m.input.units(&"rice"), 2, "the inputs still sit in the buffer")
	world.step()
	assert_eq(m.batches, 1, "exactly one batch at 5 minutes")
	assert_eq(m.output.units(&"rice_bran"), 1)
	assert_eq(m.input.units(&"rice"), 0, "the input is empty afterwards")
	var done: Array[SimEvent] = world.events.of_type(MachineSystem.EVENT_BATCH_DONE)
	assert_eq(done.size(), 1, "one batch-done event")
	if done.is_empty():
		return
	assert_eq(DataRead.as_string_name(done[0].data.get("recipe")), &"press_rice")
	var made: Dictionary[StringName, int] = {}
	for entry: Variant in DataRead.as_array(done[0].data.get("outputs")):
		var d: Dictionary = DataRead.as_dict(entry)
		made[DataRead.as_string_name(d.get("item"))] = DataRead.as_int(d.get("qty"))
	assert_true(made.has(&"rice_bran") and made[&"rice_bran"] == 1, "the bran is listed, 1 unit")
	assert_true(made.has(&"fish_scraps"), "the chance output shows up when it rolls")
	assert_eq(made.size(), 2, "and only the outputs made are listed")


func test_no_input_means_no_progress() -> void:
	assert_eq(_place(&"test_press"), "")
	var m: MachineState = _system().machine_at(world, GridTestSupport.MAP, SPOT)
	_ticks(500)   # 60 game minutes
	assert_eq(m.batches, 0)
	assert_eq(m.status, MachineState.NO_INPUT)
	assert_eq(Inventory.total_units(world, &"rice_bran"), 0)


## The whole batch must fit together (design §2): with 1 crate (10 units) of each
## output item in a 4-crate output, every per-item room check passes (10 units of
## room each), but the batch's outputs together (bran 3, scraps 1, roe 1) need
## 2 + 2 + 2 = 6 crates, so can_run says "Output full" and no batch runs.
func test_output_room_is_checked_for_the_whole_batch() -> void:
	assert_eq(_place(&"test_press_mixed"), "")
	var m: MachineState = _system().machine_at(world, GridTestSupport.MAP, SPOT)
	assert_eq(_feed(m, &"rice", 4), 4, "the input takes two batches' worth")
	var crate: int = world.content.balance().crate_units
	assert_eq(crate, 10, "the fixture's crate size")
	m.output.add(ItemStack.of(&"rice_bran", crate))
	m.output.add(ItemStack.of(&"fish_scraps", crate))
	m.output.add(ItemStack.of(&"salmon_roe", crate))
	assert_eq(m.output.room_for(&"rice_bran", crate), 10, "every per-item check passes")
	assert_eq(m.output.room_for(&"fish_scraps", crate), 10)
	assert_eq(m.output.room_for(&"salmon_roe", crate), 10)
	assert_eq(_system().can_run_now(world, m.id), "Output full", "but the batch together needs 6 crates")
	_ticks(250)   # 30 game minutes: 6 batches' time
	assert_eq(m.batches, 0, "no batch runs")
	assert_eq(m.input.units(&"rice"), 4, "the input is untouched")
	assert_eq(m.output.crates_used(crate), 3, "the output keeps its 3 crates, never overfilled")
	assert_eq(m.status, MachineState.OUTPUT_FULL, "the machine says its output is full")


func test_a_batch_that_fits_runs_beside_other_items() -> void:
	assert_eq(_place(&"test_press_mixed"), "")
	var m: MachineState = _system().machine_at(world, GridTestSupport.MAP, SPOT)
	assert_eq(_feed(m, &"rice", 2), 2, "one batch's worth")
	var crate: int = world.content.balance().crate_units
	# One crate of an item the recipe doesn't make, and part of a crate of one
	# it does: after the batch 1 + 1 (bran 4 + 3) + 1 + 1 = 4 crates, a fit.
	m.output.add(ItemStack.of(&"cucumber", crate))
	m.output.add(ItemStack.of(&"rice_bran", 4))
	assert_eq(_system().can_run_now(world, m.id), "", "the batch fits the 4 crates")
	_ticks(250)
	assert_eq(m.batches, 1, "the batch ran")
	assert_lte(m.output.crates_used(crate), 4, "the output never goes over its 4 crates")


func test_a_full_output_stops_production_and_loses_nothing() -> void:
	assert_eq(_place(&"test_press"), "")
	var m: MachineState = _system().machine_at(world, GridTestSupport.MAP, SPOT)
	# Capacity is in crates of one item (ItemBuffer): 2 crates = 20 units.
	assert_eq(_feed(m, &"rice", 20), 20, "the input fills to its 2 crates")
	m.output.add(ItemStack.of(&"rice_bran", 20))   # the OUTPUT role: owners fill it
	assert_eq(m.output.units(&"rice_bran"), 20, "the output fills its 2 crates")
	assert_eq(m.output.room_for(&"rice_bran", world.content.balance().crate_units), 0, "no room left")
	var before: int = Inventory.total_units(world)
	_ticks(500)
	assert_eq(m.batches, 0, "a full output stops production")
	assert_eq(m.status, MachineState.OUTPUT_FULL, "the machine says its output is full")
	assert_eq(Inventory.total_units(world), before, "nothing lost")
	assert_eq(m.output.take_all().size(), 1, "the output is taken away")
	_ticks(50)   # 6 game minutes
	assert_gt(m.batches, 0, "production resumes")


func test_outputs_inherit_the_consumed_inputs_quality() -> void:
	assert_eq(_place(&"test_press"), "")
	var m: MachineState = _system().machine_at(world, GridTestSupport.MAP, SPOT)
	# One stack of grade 1 and freshness 60 only: when it is taken, nothing else
	# describes the batch's inputs, so the output must come out just as poor.
	assert_eq(Inventory.put(world, m.input, ItemStack.of(&"rice", 2, 1, 60.0)), 2)
	_ticks(BATCH_TICKS)
	assert_eq(m.batches, 1, "one batch runs")
	var out: ItemStack = null
	for s: ItemStack in m.output.stacks:
		if s.item == &"rice_bran":
			out = s
	assert_ne(out, null, "the bran is there")
	if out == null:
		return
	assert_eq(out.grade, 1, "the bran is as poor as the rice it came from")
	# Freshness decays a little over the 5-minute batch.
	assert_gt(out.freshness, 59.0, "freshness barely moved")
	assert_lte(out.freshness, 60.0, "and never gained")


func test_chance_outputs_are_deterministic() -> void:
	var counts: Array[int] = []
	for seed_value: int in [11, 11]:
		var w: SimWorld = GridTestSupport.small_world(content, seed_value)
		assert_eq(_place(&"test_press_roomy", w), "")
		var m: MachineState = MachineSystem.of(w).machine_at(w, GridTestSupport.MAP, SPOT)
		assert_eq(Inventory.put(w, m.input, ItemStack.of(&"rice", 100)), 100, "the input fills")
		# 20 batches of BATCH_TICKS ticks; the placement tick found no machine.
		_ticks(20 * BATCH_TICKS, w)
		assert_eq(m.batches, 20, "20 batches run")
		assert_eq(m.output.units(&"rice_bran"), 20)
		counts.append(m.output.units(&"fish_scraps"))
	assert_eq(counts[0], counts[1], "the same seed rolls the same chance outputs")
	assert_gt(counts[0], 0, "the roll really happens (some scraps)")
	assert_lt(counts[0], 20, "and not all of them")


func test_removing_a_machine_drops_its_items_loose() -> void:
	assert_eq(_place(&"test_press"), "")
	var m: MachineState = _system().machine_at(world, GridTestSupport.MAP, SPOT)
	assert_eq(_feed(m, &"rice", 20), 20)
	m.output.add(ItemStack.of(&"rice_bran", 5))
	var total: int = Inventory.total_units(world)
	assert_eq(GridTestSupport.run(world, RemoveStructureCommand.new(GridTestSupport.MAP, m.id)), "",
			"removing the machine")
	assert_eq(_system().machine_at(world, GridTestSupport.MAP, SPOT), null, "the machine is gone")
	assert_eq(Inventory.total_units(world), total, "nothing lost")
	var loose: Array[ItemBuffer] = Inventory.holders_at(world, GridTestSupport.MAP, SPOT)
	assert_eq(loose.size(), 1, "one loose pile at the origin")
	assert_eq(loose[0].role, ItemBuffer.LOOSE)
	assert_eq(loose[0].units(&"rice"), 20)
	assert_eq(loose[0].units(&"rice_bran"), 5)


func test_save_and_load_mid_batch() -> void:
	assert_eq(_place(&"test_press"), "")
	var m: MachineState = _system().machine_at(world, GridTestSupport.MAP, SPOT)
	assert_eq(_feed(m, &"rice", 20), 20)
	_ticks(25)   # 3 game minutes, mid batch
	assert_eq(m.batches, 0)
	assert_gt(m.progress_min, 0.0)
	var restored: SimWorld = SimWorld.from_dict(world.to_dict())
	restored.content = content
	assert_eq(restored.state_hash(), world.state_hash(), "the hash survives the round trip")
	var m2: MachineState = MachineSystem.of(restored).machine(m.id)
	assert_ne(m2, null, "the machine is loaded")
	assert_eq(m2.batches, 0)
	assert_gt(m2.progress_min, 0.0)
	for i: int in 600 - 26:
		world.step()
		restored.step()
	assert_eq(restored.state_hash(), world.state_hash(), "same hash 600 ticks later")
	assert_eq(MachineSystem.of(restored).machine(m.id).batches, m.batches)
	assert_gt(m.batches, 0)


func test_fast_forward_matches_live_for_a_machine_without_an_operator() -> void:
	var live: SimWorld = GridTestSupport.small_world(content)
	var ff: SimWorld = GridTestSupport.small_world(content)
	for w: SimWorld in [live, ff]:
		assert_eq(_place(&"test_press_big", w), "")
	var m_live: MachineState = MachineSystem.of(live).machine_at(live, GridTestSupport.MAP, SPOT)
	var m_ff: MachineState = MachineSystem.of(ff).machine_at(ff, GridTestSupport.MAP, SPOT)
	# 4 crates = 40 units = 20 batches; 10 crates of output hold every bran.
	assert_eq(Inventory.put(live, m_live.input, ItemStack.of(&"rice", 40)), 40)
	assert_eq(Inventory.put(ff, m_ff.input, ItemStack.of(&"rice", 40)), 40)
	# One tick already ran with the placement, so 420 more ticks bring the live
	# machine to just over 50 game minutes: 10 whole batches.
	_ticks(420, live)
	ff.fast_forward_step(30.0)
	ff.fast_forward_step(20.0)   # 50 minutes
	assert_gt(m_live.batches, 0, "the live machine ran batches")
	assert_true(m_ff.batches <= m_live.batches, "never more than live (%d vs %d)" % [m_ff.batches, m_live.batches])
	assert_true(m_ff.batches >= m_live.batches - 1, "at most one batch behind (%d vs %d)"
			% [m_ff.batches, m_live.batches])


func test_fillet_station_and_rice_mill_are_machines() -> void:
	var w: SimWorld = NewGame.create_world(5)
	for def_id: StringName in [&"fillet_station", &"rice_mill"]:
		var def: MachineDef = w.content.machine(def_id)
		assert_ne(def, null, "%s exists" % def_id)
		var spot: Vector2i = _free_spot(w, def.size)
		assert_ne(spot, Vector2i(-1, -1), "a free owned land spot for %s" % def_id)
		assert_eq(GridTestSupport.run(w, PlaceStructureCommand.new(NewGame.FARM, def_id, spot)), "",
				"%s placed at %s" % [def_id, spot])
		assert_ne(MachineSystem.of(w).machine_at(w, NewGame.FARM, spot), null, "%s registers" % def_id)
	for m: MachineState in MachineSystem.of(w).machines():
		# Empty machines: no recipe has its inputs. NO_STAFF comes only when the
		# machine can run and its operate job is open (design §2 rule 4). Kitchen
		# stations make dishes to order (M1-11): with nothing ordered they idle.
		var expected: StringName = MachineState.IDLE if KitchenStations.is_assembler(w, m) else MachineState.NO_INPUT
		assert_eq(m.status, expected, "the empty %s reports %s, got %s" % [m.def_id, expected, m.status])


## The first tile of the farm whose [param size] footprint is free, on owned land
## and clear of other structures; Vector2i(-1, -1) when there is none.
func _free_spot(w: SimWorld, size: Vector2i) -> Vector2i:
	var grid: WorldGrid = w.map(NewGame.FARM)
	for y: int in range(0, grid.size.y - size.y + 1):
		for x: int in range(0, grid.size.x - size.x + 1):
			if not grid.is_plot_owned(grid.plot_of(x, y)):
				continue
			var ok: bool = true
			for dy: int in size.y:
				for dx: int in size.x:
					if grid.terrain_at(x + dx, y + dy) != WorldGrid.Terrain.LAND \
							or grid.occupant(WorldGrid.Layer.BUILDING, x + dx, y + dy) != 0:
						ok = false
			if ok:
				return Vector2i(x, y)
	return Vector2i(-1, -1)
