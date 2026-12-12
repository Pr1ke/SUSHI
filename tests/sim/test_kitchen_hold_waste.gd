extends GutTest
## M1-11 (P05a step 3, design §5 and §8): the shari hold runs in
## [method Freshness.loss_per_minute] (every climate but the freezer), spoiled
## shari of a restaurant map counts in [member RestaurantState.wasted], compost
## leaves machines as a loose pile at their origin, the waste bin is a filtered
## STORE that the generic haul prefers for compost, and whole compost crates go
## from the bin to the hatch's returns every scan.

const COMPOST: StringName = &"compost"
## Units per compost crate at 100 freshness (CONTENT 6).
## Units per crate (balance.crate_units is 10 at the time of writing; the test
## reads it rather than hard-coding it).
const CRATE: int = 10

var world: SimWorld
var shack: WorldGrid
var bin: PlacedStructure


func before_each() -> void:
	world = NewGame.create_world(5)
	shack = world.map(NewGame.SHACK)
	bin = shack.structures_of(&"waste_bin")[0]
	world.step()   # the systems have seen the starting structures


func _ticks(n: int) -> void:
	for i: int in n:
		world.step()


func _buffer_of(id: int) -> ItemBuffer:
	for b: ItemBuffer in Inventory.buffers_on(world, NewGame.SHACK):
		if b.owner_id == id:
			return b
	return null


## Freshness of [param item] in a fresh [ItemBuffer] on the shack after a probe
## step.
func _fresh_of(item: StringName) -> float:
	var probe: ItemBuffer = ItemBuffer.create(ItemBuffer.STORE, NewGame.SHACK, Vector2i(1, 1), 99)
	probe.add(ItemStack.of(item, 1, 0))
	world.step()
	return probe.stacks[0].freshness if not probe.stacks.is_empty() else -1.0


## The waste bin's buffer: the STORE on the shack that filters for compost.
func _bin_buffer() -> ItemBuffer:
	var compost: StringName = world.content.balance().spoiled_item
	for b: ItemBuffer in StorageSystem.of(world).stores_on(NewGame.SHACK):
		if b.filters.has(compost):
			return b
	return null





func _machine(cell: Vector2i) -> MachineState:
	return MachineSystem.of(world).machine_at(world, NewGame.SHACK, cell)


func test_the_hold_rate_is_one_over_hold_hours_in_any_climate_but_freezer() -> void:
	var expect: float = 100.0 / (3.0 * 60.0)
	assert_true(is_equal_approx(Freshness.loss_per_minute(world.content, &"shari", Freshness.AMBIENT), expect))
	assert_true(is_equal_approx(Freshness.loss_per_minute(world.content, &"shari", Freshness.COLD), expect),
			"the hold is not slowed by cold")
	assert_eq(Freshness.loss_per_minute(world.content, &"shari", Freshness.FREEZER), 0.0)
	assert_eq(Freshness.loss_per_minute(world.content, &"rice", Freshness.AMBIENT), 0.0, "rice has no hold")
	assert_true(Freshness.loss_per_minute(world.content, &"cucumber", Freshness.AMBIENT) > 0.0, "produce still decays")


func test_shari_is_at_half_after_90_minutes_and_compost_after_three_hours() -> void:
	var shari: ItemStack = ItemStack.of(&"shari", 10, 0)
	var buf: ItemBuffer = ItemBuffer.create(ItemBuffer.STORE, NewGame.SHACK, Vector2i(1, 1), 7, Freshness.COLD, 4)
	buf.add(shari)
	assert_eq(Freshness.decay_buffer(world, buf, 90.0), 0)
	assert_eq(buf.stacks.size(), 1)
	assert_true(is_equal_approx(buf.stacks[0].freshness, 50.0), "50 after 90 minutes even in the cold fridge")
	assert_eq(Freshness.decay_buffer(world, buf, 91.0), 10)
	assert_eq(buf.stacks.size(), 1)
	assert_eq(DataRead.as_string_name(buf.stacks[0].item), "compost")
	assert_eq(buf.stacks[0].qty, 10)
	assert_eq(world.events.of_type(&"items_spoiled").size(), 1)
	assert_eq(DataRead.as_string_name(world.events.of_type(&"items_spoiled")[0].data.get("into")), "compost")


func test_spoiled_shari_counts_as_wasted_shari_of_the_restaurant() -> void:
	var cooker: PlacedStructure = shack.structures_of(&"rice_cooker")[0]
	var m: MachineState = _machine(cooker.origin)
	var shari: ItemStack = ItemStack.of(&"shari", 10, 0)
	m.output.stacks = [shari]   # fresh stacks; they hold for three hours
	var r: RestaurantState = RestaurantSystem.of(world).restaurant(NewGame.SHACK)
	assert_not_null(r)
	assert_eq(DataRead.as_int(r.wasted[&"shari"]), 0)
	var events: int = 0
	for i: int in 1810:
		world.step()
		events += world.events.of_type(Freshness.EVENT_SPOILED).size()
	assert_eq(events, 1, "the shari spoiled once (after three hours)")
	assert_eq(DataRead.as_int(m.output.units(&"shari")), 0, "no shari is left")
	assert_eq(DataRead.as_int(r.wasted[&"shari"]), 10)
	assert_eq(DataRead.as_int(r.wasted[&"other"]), 0)
	_ticks(20)
	assert_eq(DataRead.as_int(r.wasted[&"shari"]), 10, "nothing spoils twice")
	# Fast-forward: the whole step's events are counted once, at the step.
	var salmon: ItemStack = ItemStack.of(&"salmon_portion", 6, 0)
	salmon.freshness = 1.0
	_buffer_of(shack.structures_of(&"fridge")[0].id).stacks = [salmon]
	assert_eq(DataRead.as_int(r.wasted[&"other"]), 0)
	var ff_events: int = 0
	for i: int in 5:
		world.fast_forward_step(30.0)
		ff_events += world.events.of_type(Freshness.EVENT_SPOILED).size()
	assert_eq(ff_events, 1, "the salmon spoiled once in the fast-forward")
	assert_eq(DataRead.as_int(r.wasted[&"other"]), 6, "spoiled salmon in the fridge counts as other")
	assert_eq(DataRead.as_int(r.wasted[&"shari"]), 10)


func test_compost_leaves_a_machine_as_a_loose_pile_at_its_origin() -> void:
	var cooker: PlacedStructure = shack.structures_of(&"rice_cooker")[0]
	var m: MachineState = _machine(cooker.origin)
	m.input.add(ItemStack.of(COMPOST, 5, 0))
	m.output.add(ItemStack.of(COMPOST, 7, 0))
	m.output.add(ItemStack.of(&"shari", 3, 0))
	world.step()
	assert_eq(m.input.stacks.size(), 0, "compost leaves the input")
	assert_eq(m.output.units(), 3, "only the shari stays in the output")
	var pile: ItemBuffer = StorageSystem.of(world).loose_at(NewGame.SHACK, cooker.origin)
	assert_not_null(pile)
	assert_eq(pile.role, ItemBuffer.LOOSE)
	assert_eq(pile.units(COMPOST), 12)
	# Nothing composted, nothing dropped.
	var station: PlacedStructure = shack.structures_of(&"nigiri_station")[0]
	assert_null(StorageSystem.of(world).loose_at(NewGame.SHACK, station.origin))


func _haul_of_item(board: JobBoard, item: StringName) -> Job:
	for j: Job in board.jobs():
		if j.kind == Job.HAUL and DataRead.as_string_name(j.payload.get("item")) == item:
			return j
	var payload: String = str(board.jobs()[0].payload) if not board.jobs().is_empty() else "none"
	assert_true(payload.contains(String(item)), "the payload names the item")
	return null


func _shelf() -> PlacedStructure:
	var list: Array = shack.structures_of(&"storage_shelf")
	if not list.is_empty():
		return list[0]
	return shack.structures_of(&"fridge")[0]


func test_loose_compost_is_hauled_to_the_waste_bin_not_the_fridge() -> void:
	var compost_cell: Vector2i = Vector2i(8, 8)
	var rice_cell: Vector2i = Vector2i(8, 9)
	var bin_buffer: ItemBuffer = _bin_buffer()
	assert_not_null(bin_buffer, "the shack has a waste bin")
	assert_eq(bin_buffer.capacity, world.content.balance().kitchen.waste_bin_crates, "capacity in crates")
	Inventory.drop_loose(world, NewGame.SHACK, compost_cell, [ItemStack.of(COMPOST, 8, 0)])
	Inventory.drop_loose(world, NewGame.SHACK, rice_cell, [ItemStack.of(&"rice", 8, 0)])
	var board: JobBoard = JobBoard.new()
	JobProducers.scan(world, board, world.content.balance().staff)
	var bin_structure: PlacedStructure = shack.structures_of(&"waste_bin")[0]
	var compost_haul: Job = _haul_of_item(board, COMPOST)
	var rice_haul: Job = _haul_of_item(board, &"rice")
	assert_not_null(compost_haul, "the compost pile gets a haul")
	assert_not_null(rice_haul, "the rice pile gets a haul")
	if compost_haul != null:
		assert_eq(DataRead.as_int(compost_haul.payload.get("to_owner")), bin_structure.id, "the compost goes to the bin")
	if rice_haul != null:
		# Rice feeds the rice cooker (a feed haul) or goes to storage: never into the bin.
		assert_ne(DataRead.as_int(rice_haul.payload.get("to_owner")), bin_structure.id, "rice never goes to the bin")


func test_the_waste_bin_is_a_filtered_store() -> void:
	var bin_buffer: ItemBuffer = _bin_buffer()
	assert_not_null(bin_buffer, "the waste bin has a buffer")
	assert_eq(bin_buffer.role, ItemBuffer.STORE)
	assert_eq(bin_buffer.capacity, world.content.balance().kitchen.waste_bin_crates)
	var filters: Array = DataRead.as_array(bin_buffer.filters)
	assert_eq(filters.size(), 1)
	assert_eq(DataRead.as_string_name(filters[0]), COMPOST)
	assert_eq(DataRead.as_int(bin_buffer.units(&"rice")), 0, "empty")
	assert_false(bin_buffer.allows(&"rice"), "it takes no rice")


func test_the_waste_bin_empties_into_the_hatch_returns_every_scan() -> void:
	var bin_buffer: ItemBuffer = _bin_buffer()
	assert_not_null(bin_buffer, "the waste bin has a buffer")
	var crate_units: int = world.content.balance().crate_units
	bin_buffer.add(ItemStack.of(COMPOST, CRATE, 0))
	bin_buffer.add(ItemStack.of(COMPOST, CRATE, 0))
	var dock: DockSystem = DockSystem.of(world)
	var returns: ItemBuffer = dock.hatch_returns(world, NewGame.SHACK)
	assert_not_null(returns, "the shack has a hatch with returns")
	var before: int = returns.units(COMPOST)
	for i: int in 200:
		world.step()
		if returns.units(COMPOST) > before:
			break
	assert_eq(DataRead.as_int(bin_buffer.units(COMPOST)), 0, "the bin is empty")
	assert_eq(DataRead.as_int(returns.units(COMPOST)) - before, 2 * crate_units, "the returns hold both crates")
	assert_eq(DataRead.as_int(Inventory.total_units(world, COMPOST)), 2 * crate_units, "nothing is lost")


func test_a_full_returns_leaves_the_rest_in_the_bin() -> void:
	var bin_buffer: ItemBuffer = _bin_buffer()
	var crate_units: int = world.content.balance().crate_units
	var returns: ItemBuffer = DockSystem.of(world).hatch_returns(world, NewGame.SHACK)
	# Fill the returns up to one free crate (with rice crates, so the compost count stays clear).
	@warning_ignore("integer_division")
	var free_crates: int = returns.room_for(COMPOST, crate_units) / crate_units
	for i: int in free_crates - 1:
		returns.add(ItemStack.of(&"rice", crate_units, 0))
	assert_eq(returns.room_for(COMPOST, crate_units), crate_units, "one crate of room left")
	bin_buffer.add(ItemStack.of(COMPOST, crate_units, 0))
	bin_buffer.add(ItemStack.of(COMPOST, crate_units, 0))
	# The helper itself (the scan cadence is the test above): stepping the world
	# would let the dock carry the returns to the farm and free room again.
	KitchenWaste.empty_bin(world, NewGame.SHACK)
	assert_eq(returns.units(COMPOST), crate_units, "exactly the free crate is filled")
	assert_eq(bin_buffer.units(COMPOST), crate_units, "the other crate stays in the bin")
	assert_eq(Inventory.total_units(world, COMPOST), 2 * crate_units, "nothing is lost")
