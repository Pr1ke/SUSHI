extends GutTest
## M1-10 view packet: CustomerCharacterSource turns the sim's customer groups
## into CharacterSnapshots (design §8): one snapshot per member, the pose rules
## of pose_for, and the revision bumps when the shown set changes.

const SHACK: StringName = NewGame.SHACK

var world: SimWorld
var source: CustomerCharacterSource


func before_each() -> void:
	world = CustomerTestSupport.world(5)
	CustomerTestSupport.stop_arrivals(world)
	source = CustomerCharacterSource.new()


func _r() -> RestaurantState:
	return CustomerTestSupport.restaurant(world)


# --- pose_for (no world needed) ------------------------------------------------


func _group(state: StringName) -> CustomerGroup:
	var g: CustomerGroup = CustomerGroup.new()
	g.state = state
	g.impatient = false
	g.members.append(Customer.new())
	return g


func _pose(group: CustomerGroup, member: Customer) -> Array:
	return CustomerCharacterSource.pose_for(group, member)


func test_pose_for_queued() -> void:
	var g: CustomerGroup = _group(CustomerGroup.QUEUED)
	g.impatient = false
	var standing: Array = _pose(g, g.members[0])
	assert_eq(standing[0], CharacterSnapshot.IDLE, "queued: idle")
	assert_eq(standing[1], CharacterSnapshot.BUBBLE_NONE, "queued: no bubble")
	g.impatient = true
	var tapping: Array = _pose(g, g.members[0])
	assert_eq(tapping[0], CharacterSnapshot.IMPATIENT, "impatient queue: foot tap")
	assert_eq(tapping[1], CharacterSnapshot.BUBBLE_CLOCK, "impatient queue: clock bubble")


func test_pose_for_moving_and_seated_states() -> void:
	var g: CustomerGroup = _group(CustomerGroup.WAITING)
	var member: Customer = g.members[0]
	member.path = [Vector2i(5, 5)]
	member.path_index = 0
	var walking: Array = _pose(g, member)
	assert_eq(walking[0], CharacterSnapshot.WALK, "a path left to walk is WALK")
	member.path = []
	g.state = CustomerGroup.TO_SEAT
	assert_eq(_pose(g, member)[0], CharacterSnapshot.WALK, "TO_SEAT walks")
	g.state = CustomerGroup.ORDERING
	var ordering: Array = _pose(g, member)
	assert_eq(ordering[0], CharacterSnapshot.SIT, "ORDERING sits")
	assert_eq(ordering[1], CharacterSnapshot.BUBBLE_NONE, "ORDERING has no bubble")


func test_pose_for_waiting_dish_and_impatient() -> void:
	var g: CustomerGroup = _group(CustomerGroup.WAITING)
	var member: Customer = g.members[0]
	var no_dish: Array = _pose(g, member)
	assert_eq(no_dish[0], CharacterSnapshot.SIT, "WAITING sits")
	assert_eq(no_dish[1], CharacterSnapshot.BUBBLE_NONE, "no dish: no bubble")
	member.dish = &"salmon_portion"
	var with_dish: Array = _pose(g, member)
	assert_eq(with_dish[0], CharacterSnapshot.SIT, "WAITING sits")
	assert_eq(with_dish[1], CharacterSnapshot.BUBBLE_DISH, "the ordered dish shows a dish bubble")
	assert_eq(with_dish[2], &"salmon_portion", "bubble_item names the dish")
	g.impatient = true
	var tapping: Array = _pose(g, member)
	assert_eq(tapping[0], CharacterSnapshot.IMPATIENT, "impatient waiting: foot tap")
	assert_eq(tapping[1], CharacterSnapshot.BUBBLE_CLOCK, "impatient waiting: clock bubble")


func test_pose_for_eating() -> void:
	var g: CustomerGroup = _group(CustomerGroup.EATING)
	var pose: Array = _pose(g, g.members[0])
	assert_eq(pose[0], CharacterSnapshot.EAT, "EATING eats")
	assert_eq(pose[1], CharacterSnapshot.BUBBLE_NONE, "EATING has no bubble")


func test_pose_for_leaving() -> void:
	var g: CustomerGroup = _group(CustomerGroup.LEAVING)
	var member: Customer = g.members[0]
	member.path = [Vector2i(12, 10)]
	member.path_index = 0
	assert_eq(_pose(g, member)[0], CharacterSnapshot.WALK, "walking out is WALK")
	member.path = []
	# A happy visit: hearts for the first two game minutes.
	g.leave_reason = &"done"
	g.satisfaction = 85.0
	var happy: Array = _pose(g, member)
	assert_eq(happy[0], CharacterSnapshot.HAPPY, "a happy visit hops")
	assert_eq(happy[1], CharacterSnapshot.BUBBLE_HEARTS, "hearts bubble")
	g.state_min = 2.0
	assert_eq(_pose(g, member)[0], CharacterSnapshot.WALK, "after 2 minutes: WALK")
	# The unhappy reasons: IMPATIENT for the first two minutes.
	g.state_min = 0.0
	g.satisfaction = 0.0
	g.leave_reason = &"walkout"
	assert_eq(_pose(g, member)[0], CharacterSnapshot.IMPATIENT, "walkout: IMPATIENT")
	g.leave_reason = &"patience"
	assert_eq(_pose(g, member)[0], CharacterSnapshot.IMPATIENT, "patience: IMPATIENT")
	g.leave_reason = &"no_dish"
	assert_eq(_pose(g, member)[0], CharacterSnapshot.IMPATIENT, "no_dish: IMPATIENT")
	# A low-satisfaction done visit just walks out.
	g.state_min = 0.0
	g.leave_reason = &"done"
	g.satisfaction = 40.0
	assert_eq(_pose(g, member)[0], CharacterSnapshot.WALK, "a sad visit just leaves")


# --- refresh on a world ---------------------------------------------------------


func test_refresh_gives_one_snapshot_per_member() -> void:
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 2)
	source.refresh(world)
	var cast: Array[CharacterSnapshot] = source.characters_on(SHACK)
	assert_eq(cast.size(), 2, "two members on the shack")
	for i: int in 2:
		assert_eq(cast[i].id, g.members[i].id, "snapshot id is the member id")
		assert_eq(cast[i].role, &"customer", "role is customer")
		assert_eq(cast[i].map_id, SHACK, "map is the group's map")
		assert_eq(cast[i].pos_curr, g.members[i].pos_curr, "position copied")
		assert_eq(cast[i].pos_prev, g.members[i].pos_prev, "previous position copied")
		assert_eq(cast[i].look_seed, g.members[i].id, "look_seed is the member id")
	assert_eq(source.characters_on(NewGame.FARM).size(), 0, "nobody on the farm")


func test_revision_bumps_when_the_group_leaves_and_is_removed() -> void:
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 2)
	source.refresh(world)
	var rev: int = source.revision()
	# Movement alone: same revision.
	g.members[0].pos_curr += Vector2(1.0, 0.0)
	source.refresh(world)
	assert_eq(source.revision(), rev, "movement does not bump the revision")
	# The group leaves and the flow removes it: the snapshots go with it.
	g.state = CustomerGroup.LEAVING
	g.leave_reason = &"done"
	g.satisfaction = 90.0
	for member: Customer in g.members:
		member.pos_curr = Vector2(12, 10) + Vector2(0.5, 0.5)
	CustomerStates.remove(world, _r(), g)
	source.refresh(world)
	assert_ne(source.revision(), rev, "the removed group bumps the revision")
	assert_eq(source.characters_on(SHACK).size(), 0, "no snapshots left")
