extends GutTest
## M1-10: the seat and queue helpers ([class Seat], [class CustomerSeating]):
## seat cells, facings and approach tiles of the counter and the table, seat
## data under rotation, the entry tile and the queue line of the shack, and the
## seat choice of [method CustomerSeating.find_seats] (preferences, table
## exclusivity, best fit, runs of free seats).

var world: SimWorld


func before_each() -> void:
	world = NewGame.create_world(5)


func _structure(map_id: StringName, def_id: StringName) -> PlacedStructure:
	for s: PlacedStructure in world.map(map_id).structures():
		if s.def_id == def_id:
			return s
	return null


# --- seats_of ---------------------------------------------------------------------

func test_the_counter_has_four_seats_facing_north() -> void:
	var counter: PlacedStructure = _structure(NewGame.SHACK, &"counter")
	var seats: Array[Seat] = CustomerSeating.seats_of(world, counter)
	assert_eq(seats.size(), 4)
	for i: int in 4:
		var seat: Seat = seats[i]
		assert_eq(seat.index, i)
		assert_eq(seat.kind, &"counter")
		assert_eq(seat.cell, Vector2i(2 + i, 6), "the seat row is y 6, x 2..5")
		assert_eq(seat.facing, Vector2(0, -1), "guests face north over the counter")
		assert_true(seat.approach[0] == Vector2i(2 + i, 7), "the approach starts south of the seat")


func test_the_table_seats_face_each_other() -> void:
	var table: PlacedStructure = _structure(NewGame.SHACK, &"table_2")
	var seats: Array[Seat] = CustomerSeating.seats_of(world, table)
	assert_eq(seats.size(), 2)
	assert_eq(seats[0].cell, Vector2i(9, 7))
	assert_eq(seats[0].facing, Vector2(1, 0), "the west stool faces east")
	assert_eq(seats[1].cell, Vector2i(11, 7))
	assert_eq(seats[1].facing, Vector2(-1, 0), "the east stool faces west")


func test_seat_cells_and_facings_rotate_with_the_structure() -> void:
	# The counter is not for sale, so build the rotated structure by hand.
	var rotated: PlacedStructure = PlacedStructure.new()
	rotated.id = 999
	rotated.def_id = &"counter"
	rotated.origin = Vector2i(2, 2)
	rotated.size = Vector2i(2, 4)            # 4x2 turned by 1
	rotated.rotation = 1
	var seats: Array[Seat] = CustomerSeating.seats_of(world, rotated)
	assert_eq(seats.size(), 4)
	var def: BuildingDef = world.content.building(&"counter")
	# rotate_offset((x, y), (4, 2), 1) = (y, 4 - 1 - x) = (y, 3 - x): the seat
	# row runs north-south at x 2 and the guest tiles at x 3 stay outside the
	# rect, so every guest still faces east, over the former guest row.
	for i: int in 4:
		var local: Vector2i = def.seat_tiles[i]
		var expected: Vector2i = rotated.origin + WorldGrid.rotate_offset(local, def.size, 1)
		assert_eq(seats[i].cell, expected, "the cell follows rotate_offset")
	assert_eq(seats[0].cell, Vector2i(2, 2))
	assert_eq(seats[1].cell, Vector2i(2, 3))
	assert_eq(seats[2].cell, Vector2i(2, 4))
	assert_eq(seats[3].cell, Vector2i(2, 5))
	for seat: Seat in seats:
		assert_eq(seat.facing, Vector2(1, 0), "the guest tile stays east of the seat")


# --- entry tile and queue ----------------------------------------------------------

func test_the_shack_entry_tile_is_under_the_door() -> void:
	var grid: PathGrid = RestaurantSystem.of(world).path_grid(world, NewGame.SHACK)
	var entry: Vector2i = CustomerSeating.entry_tile(world, world.map(NewGame.SHACK), grid)
	assert_eq(entry, Vector2i(12, 10), "the tile north of the door at (12, 11)")


func test_the_shack_queue_runs_west_from_the_entry() -> void:
	var grid: PathGrid = RestaurantSystem.of(world).path_grid(world, NewGame.SHACK)
	var entry: Vector2i = CustomerSeating.entry_tile(world, world.map(NewGame.SHACK), grid)
	var tiles: Array[Vector2i] = CustomerSeating.queue_tiles(grid, entry, 8)
	assert_eq(tiles.size(), 8)
	var expected: Array[Vector2i] = []
	for i: int in 8:
		expected.append(Vector2i(12 - i, 10))
	assert_eq(tiles, expected, "row 10 from x 12 down to x 5")


# --- find_seats ----------------------------------------------------------------------

func _group(segment: StringName, size: int) -> CustomerGroup:
	var g: CustomerGroup = CustomerGroup.new()
	g.map_id = NewGame.SHACK
	g.segment = segment
	g.state = CustomerGroup.QUEUED
	for i: int in size:
		var c: Customer = Customer.new()
		g.members.append(c)
	return g


func _hold(seat_structure: int, indexes: Array[int]) -> CustomerGroup:
	## A group that already holds these seats (taken).
	var g: CustomerGroup = _group(&"office", indexes.size())
	g.state = CustomerGroup.EATING
	g.seat_structure = seat_structure
	g.seat_indexes = indexes
	return g


func _find(group: CustomerGroup) -> Dictionary:
	var grid: PathGrid = RestaurantSystem.of(world).path_grid(world, NewGame.SHACK)
	var entry: Vector2i = CustomerSeating.entry_tile(world, world.map(NewGame.SHACK), grid)
	var r: RestaurantState = RestaurantSystem.of(world).ensure(world, NewGame.SHACK)
	r.groups = [group]
	return CustomerSeating.find_seats(world, r, world.map(NewGame.SHACK), grid, group, entry)


func test_a_local_group_prefers_the_counter() -> void:
	var counter: PlacedStructure = _structure(NewGame.SHACK, &"counter")
	var seats: Dictionary = _find(_group(&"local", 2))
	var structure_id: int = seats.get("structure")
	var indexes: Array = seats.get("indexes")
	assert_eq(structure_id, counter.id)
	assert_eq(indexes, [0, 1], "the lowest free run of 2")


func test_a_family_gets_the_table() -> void:
	var table: PlacedStructure = _structure(NewGame.SHACK, &"table_2")
	var seats: Dictionary = _find(_group(&"family", 2))
	var structure_id: int = seats.get("structure")
	var indexes: Array = seats.get("indexes")
	assert_eq(structure_id, table.id)
	assert_eq(indexes, [0, 1])


func test_a_family_falls_back_to_the_counter_when_the_table_is_taken() -> void:
	var counter: PlacedStructure = _structure(NewGame.SHACK, &"counter")
	var table: PlacedStructure = _structure(NewGame.SHACK, &"table_2")
	var seated: CustomerGroup = _hold(table.id, [0])
	var family: CustomerGroup = _group(&"family", 2)
	var grid: PathGrid = RestaurantSystem.of(world).path_grid(world, NewGame.SHACK)
	var entry: Vector2i = CustomerSeating.entry_tile(world, world.map(NewGame.SHACK), grid)
	var r: RestaurantState = RestaurantSystem.of(world).ensure(world, NewGame.SHACK)
	r.groups = [seated, family]
	var seats: Dictionary = CustomerSeating.find_seats(world, r, world.map(NewGame.SHACK), grid, family, entry)
	var structure_id: int = seats.get("structure")
	var indexes: Array = seats.get("indexes")
	assert_eq(structure_id, counter.id, "a mismatch beats no seat")
	assert_eq(indexes, [0, 1])


func test_a_group_of_four_needs_all_four_counter_seats() -> void:
	var counter: PlacedStructure = _structure(NewGame.SHACK, &"counter")
	var seated: CustomerGroup = _hold(counter.id, [0])
	var crowd: CustomerGroup = _group(&"office", 4)
	var grid: PathGrid = RestaurantSystem.of(world).path_grid(world, NewGame.SHACK)
	var entry: Vector2i = CustomerSeating.entry_tile(world, world.map(NewGame.SHACK), grid)
	var r: RestaurantState = RestaurantSystem.of(world).ensure(world, NewGame.SHACK)
	r.groups = [seated, crowd]
	var seats: Dictionary = CustomerSeating.find_seats(world, r, world.map(NewGame.SHACK), grid, crowd, entry)
	assert_true(seats.is_empty(), "only 3 free counter seats: nothing fits")


func test_a_group_takes_the_first_run_of_free_seats() -> void:
	var counter: PlacedStructure = _structure(NewGame.SHACK, &"counter")
	var seated: CustomerGroup = _hold(counter.id, [1])
	var pair: CustomerGroup = _group(&"local", 2)
	var grid: PathGrid = RestaurantSystem.of(world).path_grid(world, NewGame.SHACK)
	var entry: Vector2i = CustomerSeating.entry_tile(world, world.map(NewGame.SHACK), grid)
	var r: RestaurantState = RestaurantSystem.of(world).ensure(world, NewGame.SHACK)
	r.groups = [seated, pair]
	var seats: Dictionary = CustomerSeating.find_seats(world, r, world.map(NewGame.SHACK), grid, pair, entry)
	var structure_id: int = seats.get("structure")
	var indexes: Array = seats.get("indexes")
	assert_eq(structure_id, counter.id)
	assert_eq(indexes, [2, 3], "the first run of 2 consecutive free seats")


func test_without_a_run_it_takes_the_lowest_free_indexes() -> void:
	var counter: PlacedStructure = _structure(NewGame.SHACK, &"counter")
	var first: CustomerGroup = _hold(counter.id, [1])
	var second: CustomerGroup = _hold(counter.id, [3])
	var pair: CustomerGroup = _group(&"local", 2)
	var grid: PathGrid = RestaurantSystem.of(world).path_grid(world, NewGame.SHACK)
	var entry: Vector2i = CustomerSeating.entry_tile(world, world.map(NewGame.SHACK), grid)
	var r: RestaurantState = RestaurantSystem.of(world).ensure(world, NewGame.SHACK)
	r.groups = [first, second, pair]
	var seats: Dictionary = CustomerSeating.find_seats(world, r, world.map(NewGame.SHACK), grid, pair, entry)
	var indexes: Array = seats.get("indexes")
	assert_eq(indexes, [0, 2], "no run: the lowest free indexes")


func test_a_table_with_one_seat_taken_is_not_offered() -> void:
	var table: PlacedStructure = _structure(NewGame.SHACK, &"table_2")
	var seated: CustomerGroup = _hold(table.id, [0])
	var r: RestaurantState = RestaurantState.new()
	r.groups = [seated]
	var held: Dictionary = CustomerSeating.taken(r)
	var held_indexes: Array[int] = held.get(table.id, [] as Array[int])
	var free: Array[int] = []
	for i: int in 2:
		if not held_indexes.has(i):
			free.append(i)
	assert_eq(free, [1], "one free seat is not a seat for a table")


func test_the_path_grid_is_dropped_when_a_structure_moves() -> void:
	var grid: PathGrid = RestaurantSystem.of(world).path_grid(world, NewGame.SHACK)
	assert_eq(grid.full_builds, 1, "the first grid is one build")
	var reason: String = GridTestSupport.run(world, PlaceStructureCommand.new(
			NewGame.SHACK, &"fridge", Vector2i(5, 3), 0))
	assert_eq(reason, "", "the fridge goes down on a free floor tile")
	var after: PathGrid = RestaurantSystem.of(world).path_grid(world, NewGame.SHACK)
	assert_true(after != grid, "a structure event rebuilds the grid")
	assert_eq(after.full_builds, 1, "the new grid was built again from scratch")
