extends GutTest
## M1-06: the job board survives a save round trip, and two worlds stepped the
## same ticks give the same state hash.

var world: SimWorld


func before_each() -> void:
	world = NewGame.create_world(4)


## The whole save → JSON → load round trip (the pattern of test_docks_save).
func _reload(w: SimWorld) -> SimWorld:
	var doc: SaveDocument = SaveDocument.from_json(SaveDocument.from_world(w).to_json())
	assert_true(doc.is_ok(), doc.error)
	return doc.to_world()


func _post_two_boards() -> void:
	var tuning: StaffTuning = world.content.balance().staff
	var board: JobBoard = StaffSystem.of(world).board
	board.post(Job.make(Job.FEED, NewGame.FARM, 3, Vector2i(2, 3), tuning), world.tick)
	board.post(Job.make(Job.WATER, NewGame.FARM, 0, Vector2i(62, 120), tuning), world.tick)


func test_a_world_with_jobs_saves_and_loads() -> void:
	world.step()                    # systems sync first
	_post_two_boards()
	assert_eq(StaffSystem.of(world).board.size(), 2)
	var loaded: SimWorld = _reload(world)
	assert_eq(StaffSystem.of(loaded).board.to_dict(), StaffSystem.of(world).board.to_dict(),
			"the board comes back unchanged")
	for i: int in 10:
		world.step()
		loaded.step()
	assert_eq(loaded.state_hash(), world.state_hash())


## A member walking a long haul keeps its position, its path and the rest of the
## world through a save: both worlds agree again afterwards. The Owner of the new
## game does the walking (one member per map keeps the job simple here).
func test_save_mid_walk_keeps_the_agent_on_track() -> void:
	var staff: StaffSystem = StaffSystem.of(world)
	var member: StaffMember = staff.owner()
	assert_not_null(member)
	member.place_at(Vector2i(60, 131))
	var tuning: StaffTuning = world.content.balance().staff
	staff.board.post(Job.make(Job.HAUL, NewGame.FARM, 0, Vector2i(90, 131), tuning), world.tick)
	for i: int in 20:
		world.step()
	assert_eq(member.state, StaffMember.WALKING, "still on its way")
	assert_eq(member.path.size(), 31, "a 30-tile path")
	var loaded: SimWorld = _reload(world)
	for i: int in 60:
		world.step()
		loaded.step()
	assert_eq(loaded.state_hash(), world.state_hash(), "the walk continues identically")
	var other: StaffMember = StaffSystem.of(loaded).member(member.id)
	assert_not_null(other)
	assert_eq(Canonical.to_text(other.to_dict()), Canonical.to_text(member.to_dict()),
			"the agent itself is saved exactly")
