extends GutTest
## M1-05: storage buildings, the inventory API (capacity, filters, roles),
## loose crates and the item-holder lookup by tile.

const MAP: StringName = StorageTestSupport.MAP
const SHELF: Vector2i = StorageTestSupport.SHELF
const COLD: Vector2i = StorageTestSupport.COLD

var world: SimWorld
var storage: StorageSystem


func before_each() -> void:
	world = StorageTestSupport.world()
	storage = StorageSystem.of(world)


func _run(command: SimCommand) -> String:
	return StorageTestSupport.run(world, command)


func _store(cell: Vector2i) -> ItemBuffer:
	return StorageTestSupport.store(world, cell)


# --- storage buildings ---------------------------------------------------------------

func test_storage_buildings_get_their_capacity_and_climate() -> void:
	var shelf: ItemBuffer = _store(SHELF)
	var cold: ItemBuffer = _store(Vector2i(9, 5))
	assert_eq([shelf.role, shelf.climate, shelf.capacity, shelf.cell], [ItemBuffer.STORE, &"ambient", 6, SHELF])
	assert_eq([cold.role, cold.climate, cold.capacity, cold.cell], [ItemBuffer.STORE, &"cold", 16, COLD],
			"found from any tile it covers")
	assert_eq(storage.stores_on(MAP).size(), 2)
	assert_null(storage.storage_at(world, MAP, Vector2i(12, 12)), "nothing there")
	assert_eq(WalletSystem.balance(world), GridTestSupport.COINS - 300 - 2500, "shelf 300, cold storage 2,500")


# --- capacity -----------------------------------------------------------------------

func test_put_respects_capacity_in_crates() -> void:
	var shelf: ItemBuffer = _store(SHELF)
	var rice: ItemStack = ItemStack.of(&"rice", 70)
	assert_eq(Inventory.put(world, shelf, rice), 60, "6 crates of 10")
	assert_eq(rice.qty, 10, "the caller keeps the rest")
	assert_eq(Inventory.room(world, shelf, &"rice"), 0)
	assert_eq(Inventory.take(world, shelf, &"rice", 15).size(), 1)
	assert_eq(shelf.units(&"rice"), 45, "5 crates in use")
	assert_eq(Inventory.room(world, shelf, &"cucumber"), 10, "one crate free for another item")
	assert_eq(Inventory.room(world, shelf, &"rice"), 15, "rice can top up its half crate too")
	assert_eq(Inventory.put(world, shelf, ItemStack.of(&"cucumber", 12)), 10)
	assert_eq(Inventory.room(world, shelf, &"rice"), 5, "only the half crate is left")
	assert_eq(shelf.crates_used(10), 6)


func test_put_respects_filters() -> void:
	var shelf: ItemBuffer = _store(SHELF)
	StorageTestSupport.put(world, SHELF, &"cucumber", 5)
	assert_eq(_run(SetStorageFilterCommand.new(MAP, Vector2i(9, 2), [&"rice", &"rice_bran"] as Array[StringName])), "")
	assert_eq(shelf.filters, [&"rice", &"rice_bran"] as Array[StringName])
	assert_eq(Inventory.put(world, shelf, ItemStack.of(&"cucumber", 5)), 0, "filtered out")
	assert_eq(Inventory.room(world, shelf, &"cucumber"), 0)
	assert_eq(Inventory.put(world, shelf, ItemStack.of(&"rice", 5)), 5)
	assert_eq(shelf.units(&"cucumber"), 5, "items already inside stay")
	assert_eq(Inventory.take(world, shelf, &"cucumber", 5)[0].qty, 5, "and can be taken out")
	assert_eq(_run(SetStorageFilterCommand.new(MAP, SHELF, [] as Array[StringName])), "")
	assert_eq(Inventory.put(world, shelf, ItemStack.of(&"cucumber", 5)), 5, "an empty filter accepts everything")


func test_filter_command_validation_and_log_form() -> void:
	assert_eq(_run(SetStorageFilterCommand.new(MAP, Vector2i(12, 12), [] as Array[StringName])), "That isn't a storage")
	assert_eq(_run(SetStorageFilterCommand.new(&"moon", SHELF, [] as Array[StringName])), "Unknown map \"moon\"")
	assert_eq(_run(SetStorageFilterCommand.new(MAP, SHELF, [&"gold"] as Array[StringName])), "Unknown item \"gold\"")
	var cmd: SetStorageFilterCommand = SetStorageFilterCommand.new(MAP, COLD, [&"salmon"] as Array[StringName])
	var parsed: Dictionary = DataRead.as_dict(JSON.parse_string(JSON.stringify(cmd.to_dict())))
	var back: SimCommand = SimCommand.from_dict(parsed)
	assert_eq(back.to_dict(), cmd.to_dict())
	assert_eq(cmd.args_to_dict(), {"map": "test", "x": 8, "y": 4, "items": ["salmon"]})


# --- take, roles, merging ------------------------------------------------------------------

func test_take_gives_the_least_fresh_matching_units_first() -> void:
	var shelf: ItemBuffer = _store(SHELF)
	StorageTestSupport.put(world, SHELF, &"salmon_portion", 4, 1, 90.0)
	StorageTestSupport.put(world, SHELF, &"salmon_portion", 4, 1, 60.0)
	StorageTestSupport.put(world, SHELF, &"salmon_portion", 4, 2, 80.0)
	var taken: Array[ItemStack] = Inventory.take(world, shelf, &"salmon_portion", 6)
	assert_eq(taken.size(), 2)
	assert_eq([taken[0].freshness, taken[0].qty, taken[1].freshness, taken[1].qty], [60.0, 4, 80.0, 2])
	assert_eq(shelf.units(&"salmon_portion"), 6)
	assert_eq(Inventory.take(world, shelf, &"salmon_portion", 10, 2).size(), 1, "min grade A: the A stack")
	assert_eq(Inventory.take(world, shelf, &"nori_sheet", 10), [] as Array[ItemStack])
	var events: Array[SimEvent] = world.events.of_type(Inventory.EVENT_TAKEN)
	assert_eq(events.size(), 2)
	assert_eq(events[0].data, {"map": "test", "x": 8, "y": 2, "role": "store", "item": "salmon_portion", "qty": 6})


func test_close_stacks_merge_keeping_the_lower_freshness() -> void:
	var shelf: ItemBuffer = _store(SHELF)
	StorageTestSupport.put(world, SHELF, &"salmon_portion", 4, 1, 90.0)
	StorageTestSupport.put(world, SHELF, &"salmon_portion", 4, 1, 89.5)
	StorageTestSupport.put(world, SHELF, &"salmon_portion", 4, 1, 85.0)
	StorageTestSupport.put(world, SHELF, &"salmon_portion", 4, 2, 89.5)
	assert_eq(shelf.stacks.size(), 3)
	assert_eq([shelf.stacks[0].qty, shelf.stacks[0].freshness], [8, 89.5], "never fresher than its parts")


func test_roles_limit_take_and_put() -> void:
	var out: ItemBuffer = ItemBuffer.create(ItemBuffer.OUTPUT, MAP, Vector2i.ZERO)
	var inp: ItemBuffer = ItemBuffer.create(ItemBuffer.INPUT, MAP, Vector2i.ZERO, 0, Freshness.AMBIENT, 1)
	assert_eq(Inventory.put(world, out, ItemStack.of(&"rice", 5)), 0, "outputs are filled by their owner only")
	out.add(ItemStack.of(&"rice", 5))
	assert_eq(ItemStack.total(Inventory.take(world, out, &"rice", 9)), 5)
	assert_eq(Inventory.put(world, inp, ItemStack.of(&"rice", 15)), 10, "inputs accept up to capacity")
	assert_eq(Inventory.take(world, inp, &"rice", 5), [] as Array[ItemStack], "but nobody takes from them")
	inp.closed = true
	assert_eq(Inventory.put(world, inp, ItemStack.of(&"rice", 1)), 0, "a closed buffer takes nothing")


# --- holders by tile -------------------------------------------------------------------

func test_holders_at_finds_storage_outputs_and_loose_crates() -> void:
	StorageTestSupport.place(world, &"round_tank", Vector2i(12, 10))
	var plot: CropPlot = CropTestSupport.paint(world, &"field_plot", Rect2i(12, 0, 2, 2))
	plot.add_output(ItemStack.of(&"cucumber", 8))
	var tank_id: int = world.map(MAP).occupant(WorldGrid.Layer.BUILDING, 13, 11)
	LivestockSystem.of(world).tank(tank_id).put_output(ItemStack.of(&"salmon", 2))
	assert_eq(Inventory.holders_at(world, MAP, SHELF), [_store(SHELF)])
	assert_eq(Inventory.holder_at(world, MAP, Vector2i(13, 1), ItemBuffer.OUTPUT), plot.output, "a plot by any tile")
	assert_eq(Inventory.count_at(world, MAP, Vector2i(14, 12), &"salmon"), 2, "a tank by any tile")
	assert_eq(ItemStack.total(Inventory.take_at(world, MAP, Vector2i(12, 1), &"cucumber", 5)), 5)
	assert_eq(plot.output_count(&"cucumber"), 3)
	assert_eq(Inventory.put_at(world, MAP, Vector2i(12, 1), ItemStack.of(&"cucumber", 5)), 0, "outputs take no puts")
	assert_true(Inventory.drop_loose(world, MAP, Vector2i(12, 1), [ItemStack.of(&"rice", 4)] as Array[ItemStack]))
	var here: Array[ItemBuffer] = Inventory.holders_at(world, MAP, Vector2i(12, 1))
	assert_eq(here.size(), 2, "the plot output, then the loose crates on the tile")
	assert_eq(here[1].role, ItemBuffer.LOOSE)
	assert_eq(Inventory.holders_at(world, MAP, Vector2i(99, 99)), [] as Array[ItemBuffer])
	assert_eq(Inventory.buffers_on(world, MAP).size(), 5, "2 storages, 1 plot, 1 tank, 1 pile")


# --- loose crates ------------------------------------------------------------------------

func test_removing_a_storage_drops_its_items_as_loose_crates() -> void:
	var shelf: ItemBuffer = _store(SHELF)
	StorageTestSupport.put(world, SHELF, &"rice", 40)
	StorageTestSupport.put(world, SHELF, &"salmon_portion", 7, 2, 88.0)
	var id: int = shelf.owner_id
	assert_eq(_run(RemoveStructureCommand.new(MAP, id)), "")
	assert_null(storage.storage(id))
	assert_true(shelf.closed, "stale references can't be used")
	var pile: ItemBuffer = storage.loose_at(MAP, SHELF)
	assert_eq([pile.units(&"rice"), pile.units(&"salmon_portion")], [40, 7], "nothing lost (R1)")
	var dropped: Array[SimEvent] = world.events.of_type(StorageSystem.EVENT_DROPPED)
	assert_eq(dropped.size(), 1)
	assert_eq(dropped[0].entity, id)
	assert_eq(Inventory.put(world, pile, ItemStack.of(&"rice", 500)), 500, "loose piles have no limit")
	assert_eq(ItemStack.total(Inventory.take_at(world, MAP, SHELF, &"rice", 1000)), 540)
	Inventory.take_at(world, MAP, SHELF, &"salmon_portion", 10)
	world.step()
	assert_null(storage.loose_at(MAP, SHELF), "an empty pile disappears")
	assert_true(pile.closed)
	assert_eq(Inventory.put(world, pile, ItemStack.of(&"rice", 1)), 0, "so nothing can vanish into it")


func test_removing_a_tank_drops_its_harvest_as_loose_crates() -> void:
	StorageTestSupport.place(world, &"round_tank", Vector2i(12, 10))
	var tank_id: int = world.map(MAP).occupant(WorldGrid.Layer.BUILDING, 12, 10)
	LivestockSystem.of(world).tank(tank_id).put_output(ItemStack.of(&"salmon", 6))
	assert_eq(_run(RemoveStructureCommand.new(MAP, tank_id)), "")
	assert_eq(storage.loose_at(MAP, Vector2i(12, 10)).units(&"salmon"), 6)


func test_debug_spawn_fills_the_storage_and_overflows_as_loose_crates() -> void:
	assert_eq(_run(DebugSpawnItemsCommand.new(MAP, SHELF, &"paddy_rice", 75)), "")
	assert_eq(_store(SHELF).units(&"paddy_rice"), 60)
	assert_eq(storage.loose_at(MAP, SHELF).units(&"paddy_rice"), 15)
	assert_eq(_run(DebugSpawnItemsCommand.new(MAP, Vector2i(14, 14), &"salmon", 3, 2, 50.0)), "")
	var pile: ItemBuffer = storage.loose_at(MAP, Vector2i(14, 14))
	assert_eq([pile.stacks[0].qty, pile.stacks[0].grade], [3, 2])
	assert_eq(_run(DebugSpawnItemsCommand.new(MAP, SHELF, &"gold", 3)), "Unknown item \"gold\"")
	assert_eq(_run(DebugSpawnItemsCommand.new(MAP, SHELF, &"rice", 0)), "Nothing to spawn")
	assert_eq(_run(DebugSpawnItemsCommand.new(MAP, Vector2i(40, 0), &"rice", 1)), "Outside the map")
