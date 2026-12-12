extends GutTest
## M1-05 acceptance: no item is duplicated or lost across save and load, and
## items keep decaying identically afterwards. World: the `storage` scenario
## (a stocked shelf, filtered cold storage and loose crates on the farm) plus a
## harvested plot output and a removed shelf, mid-decay.

const MAP: StringName = &"farm"
const SHELF: Vector2i = Vector2i(62, 120)
const COLD: Vector2i = Vector2i(64, 120)


func _scenario_world() -> SimWorld:
	var run: ScenarioRun = ScenarioRun.start(ScenarioLoader.load_named("storage"))
	assert_true(run.is_ok(), "\n".join(run.errors))
	return run.world


func _reload(world: SimWorld) -> SimWorld:
	var doc: SaveDocument = SaveDocument.from_json(SaveDocument.from_world(world).to_json())
	assert_true(doc.is_ok(), doc.error)
	return doc.to_world()


func _advance(world: SimWorld, ticks: int) -> void:
	for i: int in ticks:
		world.step()


func test_the_scenario_stocks_both_storages_and_the_ground() -> void:
	var world: SimWorld = _scenario_world()
	var st: StorageSystem = StorageSystem.of(world)
	var shelf: ItemBuffer = st.storage_at(world, MAP, SHELF)
	var cold: ItemBuffer = st.storage_at(world, MAP, COLD)
	assert_eq([shelf.units(), shelf.climate, shelf.crates_used(10)], [58, &"ambient", 6])
	assert_eq([cold.units(), cold.climate, cold.filters.size()], [64, &"cold", 4])
	assert_eq(st.loose_on(MAP).size(), 2)
	assert_eq(Inventory.total_units(world), 156)


func test_no_item_is_duplicated_or_lost_across_save_and_load() -> void:
	var world: SimWorld = _scenario_world()
	StaffSystem.of(world).auto_jobs = false   # M1-06: this test is about spoilage and the save census, not the Owner's chores
	var crops: CropSystem = CropSystem.of(world)
	var field: CropPlot = crops.plot_at(world, MAP, Vector2i(70, 126))
	field.add_output(ItemStack.of(&"cucumber", 16, 1, 93.25))
	_advance(world, 7 * GameClock.TICKS_PER_HOUR + 13)
	world.commands.push(RemoveStructureCommand.new(MAP, StorageSystem.of(world).storage_at(world, MAP, SHELF).owner_id))
	_advance(world, 18 * GameClock.TICKS_PER_HOUR + 7)
	var before: Dictionary = StorageTestSupport.census(world)
	assert_gt(StorageSystem.of(world).spoiled(), 0, "some stock spoiled before the save")
	assert_eq(DataRead.as_int(before["total"]), 156 + 16, "nothing lost so far either")
	var loaded: SimWorld = _reload(world)
	assert_eq(loaded.state_hash(), world.state_hash(), "equal right after loading")
	assert_eq(StorageTestSupport.census(loaded), before, "every unit in the same place")
	var a: ItemBuffer = StorageSystem.of(world).storage_at(world, MAP, COLD)
	var b: ItemBuffer = StorageSystem.of(loaded).storage_at(loaded, MAP, COLD)
	for i: int in a.stacks.size():
		assert_eq(b.stacks[i].freshness, a.stacks[i].freshness, "bit-exact freshness (ExactFloat)")
	assert_eq(b.filters, a.filters, "filters survive")
	_advance(world, 80 * GameClock.TICKS_PER_HOUR)
	_advance(loaded, 80 * GameClock.TICKS_PER_HOUR)
	assert_eq(loaded.state_hash(), world.state_hash(), "both worlds stay equal 80 game hours later")
	assert_eq(DataRead.as_int(StorageTestSupport.census(loaded)["total"]), 172, "spoilage converts, never deletes")


func test_the_same_commands_give_the_same_hash() -> void:
	var a: SimWorld = _scenario_world()
	var b: SimWorld = _scenario_world()
	assert_eq(a.state_hash(), b.state_hash())
	for w: SimWorld in [a, b]:
		_advance(w, 3000)
		w.commands.push(SetStorageFilterCommand.new(MAP, COLD, [] as Array[StringName]))
		w.commands.push(DebugSpawnItemsCommand.new(MAP, COLD, &"salmon_roe", 7, 2, 77.7))
		_advance(w, 9000)
	assert_eq(a.state_hash(), b.state_hash())
	var reloaded: SimWorld = _reload(a)
	_advance(a, 2000)
	_advance(reloaded, 2000)
	assert_eq(reloaded.state_hash(), a.state_hash(), "a mid-run reload continues identically")
