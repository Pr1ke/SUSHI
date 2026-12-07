extends GutTest
## M1-05: freshness decay by climate and decay class, the grade and raw steps,
## and spoilage into compost (GDD §8.5, CONTENT §6).

const MAP: StringName = StorageTestSupport.MAP
const SHELF: Vector2i = StorageTestSupport.SHELF
const COLD: Vector2i = StorageTestSupport.COLD
const DAY: int = GameClock.TICKS_PER_DAY
const HOUR: int = GameClock.TICKS_PER_HOUR

var world: SimWorld
var b: BalanceDef


func before_each() -> void:
	world = StorageTestSupport.world()
	b = world.content.balance()


func _fresh(cell: Vector2i, item: StringName) -> float:
	for s: ItemStack in StorageTestSupport.store(world, cell).stacks:
		if s.item == item:
			return s.freshness
	return -1.0


# --- decay ----------------------------------------------------------------------------

func test_salmon_portions_reach_0_after_24_hours_ambient_and_96_hours_cold() -> void:
	assert_eq(StorageTestSupport.put(world, SHELF, &"salmon_portion", 12), 12)
	assert_eq(StorageTestSupport.put(world, COLD, &"salmon_portion", 12), 12)
	var shelf: ItemBuffer = StorageTestSupport.store(world, SHELF)
	var cold: ItemBuffer = StorageTestSupport.store(world, COLD)
	StorageTestSupport.ticks(world, DAY - 1)
	assert_eq(shelf.units(&"salmon_portion"), 12, "still there one tick before 24 h")
	assert_almost_eq(_fresh(SHELF, &"salmon_portion"), 100.0 / 12000.0, 0.000001)
	StorageTestSupport.ticks(world, 1)
	assert_eq(shelf.units(&"salmon_portion"), 0, "ambient: 0 freshness at 24 game hours")
	assert_eq(shelf.units(&"compost"), 12)
	assert_almost_eq(_fresh(COLD, &"salmon_portion"), 75.0, 0.0001, "cold decays at x0.25")
	StorageTestSupport.ticks(world, 3 * DAY - 1)
	assert_eq(cold.units(&"salmon_portion"), 12, "still there one tick before 96 h")
	StorageTestSupport.ticks(world, 1)
	assert_eq(cold.units(&"salmon_portion"), 0, "cold: 0 freshness at 96 game hours")
	assert_eq(cold.units(&"compost"), 12)


func test_produce_decays_at_half_the_seafood_rate_and_dry_goods_not_at_all() -> void:
	StorageTestSupport.put(world, SHELF, &"cucumber", 10)
	StorageTestSupport.put(world, SHELF, &"rice", 10)
	StorageTestSupport.ticks(world, DAY)
	assert_almost_eq(_fresh(SHELF, &"cucumber"), 50.0, 0.0001, "produce: 48 h to 0 at ambient")
	assert_eq(_fresh(SHELF, &"rice"), 100.0, "rice doesn't decay")
	assert_eq(Freshness.hours_left(world.content, ItemStack.of(&"cucumber", 1, 1, 50.0), Freshness.COLD), 96.0)
	assert_eq(Freshness.hours_left(world.content, ItemStack.of(&"rice", 1), Freshness.AMBIENT), INF)


func test_a_freezer_stops_decay() -> void:
	var freezer: ItemBuffer = ItemBuffer.create(ItemBuffer.STORE, MAP, Vector2i.ZERO, 0, Freshness.FREEZER)
	freezer.add(ItemStack.of(&"salmon_portion", 5, 1, 80.0))
	assert_eq(Freshness.decay_buffer(world, freezer, 10000.0), 0)
	assert_eq(freezer.stacks[0].freshness, 80.0)
	assert_eq(Freshness.loss_per_minute(world.content, &"salmon_portion", Freshness.FREEZER), 0.0)


func test_plot_and_tank_outputs_decay_as_ambient() -> void:
	StorageTestSupport.place(world, &"round_tank", Vector2i(12, 10))
	var ls: LivestockSystem = LivestockSystem.of(world)
	var tank: TankState = ls.tank(world.map(MAP).occupant(WorldGrid.Layer.BUILDING, 12, 10))
	tank.put_output(ItemStack.of(&"salmon", 3))
	var plot: CropPlot = CropTestSupport.paint(world, &"field_plot", Rect2i(12, 0, 2, 2))
	plot.add_output(ItemStack.of(&"cucumber", 8))
	StorageTestSupport.ticks(world, 12 * HOUR)
	assert_almost_eq(tank.output.stacks[0].freshness, 50.0 - 100.0 / 12000.0, 0.0001, "seafood, ambient")
	assert_almost_eq(plot.output.stacks[0].freshness, 75.0, 0.0001, "produce, ambient")


func test_fast_forward_ages_items_like_live_ticks() -> void:
	var other: SimWorld = StorageTestSupport.world()
	for w: SimWorld in [world, other]:
		StorageTestSupport.put(w, SHELF, &"salmon_portion", 6)
		StorageTestSupport.put(w, COLD, &"salmon_portion", 6)
	StorageTestSupport.ticks(world, 30 * HOUR)
	for i: int in 60:
		other.fast_forward_step(30.0)
	assert_eq(StorageTestSupport.census(other), StorageTestSupport.census(world), "same spoilage")
	var cold_live: float = StorageTestSupport.store(world, COLD).stacks[0].freshness
	var cold_ff: float = StorageTestSupport.store(other, COLD).stacks[0].freshness
	assert_almost_eq(cold_ff, cold_live, 0.000001)
	assert_almost_eq(cold_live, 100.0 - 30.0 / 96.0 * 100.0, 0.0001)


# --- steps ----------------------------------------------------------------------------

func test_grade_steps_at_70_and_40() -> void:
	var at_70: ItemStack = ItemStack.of(&"salmon_portion", 1, 2, 70.0)
	var below_70: ItemStack = ItemStack.of(&"salmon_portion", 1, 2, 69.99)
	assert_eq(Freshness.effective_grade(at_70, b), 2, "70+: no penalty (A stays A)")
	assert_eq(Freshness.effective_grade(below_70, b), 1, "below 70: one grade lower")
	assert_eq(Freshness.effective_grade(ItemStack.of(&"rice", 1, 0, 50.0), b), 0, "never below C")
	assert_eq(Freshness.step(100.0, b), Freshness.Step.FRESH)
	assert_eq(Freshness.step(70.0, b), Freshness.Step.FRESH)
	assert_eq(Freshness.step(69.99, b), Freshness.Step.AGING)
	assert_eq(Freshness.step(40.0, b), Freshness.Step.AGING)
	assert_eq(Freshness.step(39.99, b), Freshness.Step.OLD)
	assert_eq(Freshness.step(0.0, b), Freshness.Step.SPOILED)
	var shelf: ItemBuffer = StorageTestSupport.store(world, SHELF)
	StorageTestSupport.put(world, SHELF, &"salmon_portion", 4, 2, 90.0)
	StorageTestSupport.put(world, SHELF, &"salmon_portion", 3, 2, 60.0)
	assert_eq(Inventory.count(world, shelf, &"salmon_portion", 2), 4, "grade A or better: only the fresh ones")
	assert_eq(Inventory.count(world, shelf, &"salmon_portion", 1), 7, "the aging ones count as B")


func test_no_raw_dish_below_40() -> void:
	assert_true(Freshness.can_serve_raw(ItemStack.of(&"salmon_portion", 1, 1, 40.0), b))
	assert_false(Freshness.can_serve_raw(ItemStack.of(&"salmon_portion", 1, 1, 39.99), b))
	var shelf: ItemBuffer = StorageTestSupport.store(world, SHELF)
	StorageTestSupport.put(world, SHELF, &"salmon_portion", 5, 1, 41.0)
	StorageTestSupport.put(world, SHELF, &"salmon_portion", 5, 1, 30.0)
	assert_eq(Inventory.count(world, shelf, &"salmon_portion", 0, b.freshness_raw_min), 5)
	var raw: Array[ItemStack] = Inventory.take(world, shelf, &"salmon_portion", 10, 0, b.freshness_raw_min)
	assert_eq(ItemStack.total(raw), 5, "a raw-dish request never gets old portions")
	for s: ItemStack in raw:
		assert_true(Freshness.can_serve_raw(s, b))
	assert_eq(shelf.units(&"salmon_portion"), 5, "the old ones stay for cooked dishes or feed")
	StorageTestSupport.ticks(world, 2 * HOUR)
	assert_eq(Inventory.count(world, shelf, &"salmon_portion", 0, b.freshness_raw_min), 0, "41 fell below 40")


func test_spoiled_stock_becomes_compost() -> void:
	var shelf: ItemBuffer = StorageTestSupport.store(world, SHELF)
	StorageTestSupport.put(world, SHELF, &"salmon_portion", 30, 1, 1.0)
	StorageTestSupport.put(world, SHELF, &"cucumber", 30, 1, 50.0)
	assert_eq(shelf.crates_used(b.crate_units), 6, "full")
	StorageTestSupport.ticks(world, 15 * HOUR)
	assert_eq(shelf.units(&"salmon_portion"), 0)
	assert_eq(shelf.units(&"compost"), 30, "unit for unit, in place, even though the shelf is full")
	assert_eq(StorageSystem.of(world).spoiled(&"salmon_portion"), 30)
	assert_eq(StorageSystem.of(world).spoiled(), 30)
	assert_eq(shelf.units(&"cucumber"), 30, "cucumbers still have hours left")
	StorageTestSupport.ticks(world, 9 * HOUR)
	assert_eq(shelf.units(&"compost"), 60, "the cucumbers follow at 24 h (48 h from 100)")
	assert_eq(shelf.units(), 60, "nothing lost")


func test_spoiling_pushes_an_event() -> void:
	StorageTestSupport.put(world, SHELF, &"salmon_portion", 3, 1, 0.005)
	world.step()
	var events: Array[SimEvent] = world.events.of_type(Freshness.EVENT_SPOILED)
	assert_eq(events.size(), 1)
	assert_eq(events[0].data, {"map": "test", "x": 8, "y": 2, "item": "salmon_portion", "qty": 3, "into": "compost"})
	assert_eq(events[0].entity, StorageTestSupport.store(world, SHELF).owner_id)
