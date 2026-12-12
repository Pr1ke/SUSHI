extends GutTest
## M1-06: StaffCharacterSource turns the sim's StaffSystem members (the Owner
## and hired staff) into CharacterSnapshots for the bean view. No scene nodes.

var world: SimWorld
var staff: StaffSystem
var source: StaffCharacterSource


func before_each() -> void:
	world = GridTestSupport.small_world()
	staff = StaffSystem.of(world)
	assert_not_null(staff)
	source = StaffCharacterSource.new()


func _owner(cell: Vector2i) -> StaffMember:
	return staff.add_member(world, StaffMember.OWNER, 5, "Owner", &"test", cell)


func _farmer(cell: Vector2i) -> StaffMember:
	return staff.add_member(world, &"farmer", 2, "Farm", &"test", cell)


func _post(member: StaffMember, kind: StringName) -> void:
	var tuning: StaffTuning = world.content.balance().staff
	var job: Job = Job.make(kind, &"test", 0, member.cell(), tuning)
	member.job_id = staff.board.post(job, world.tick)
	member.state = StaffMember.WORKING


func test_snapshots_follow_the_members() -> void:
	var owner_member: StaffMember = _owner(Vector2i(8, 8))
	var farmer: StaffMember = _farmer(Vector2i(10, 10))
	source.refresh(world)
	var cast: Array[CharacterSnapshot] = source.characters_on(&"test")
	assert_eq(cast.size(), 2)
	assert_eq(cast[0].id, owner_member.id)
	assert_eq(cast[0].role, &"owner")
	assert_eq(cast[1].id, farmer.id)
	assert_eq(cast[1].role, &"farmhand")   # the sim's farmer is the view's farmhand
	assert_eq(cast[0].pos_curr, owner_member.pos_curr)
	assert_eq(cast[0].pos_prev, owner_member.pos_prev)
	assert_eq(cast[1].pos_curr, farmer.pos_curr)
	assert_eq(cast[1].pos_prev, farmer.pos_prev)


func test_working_poses_and_carrying() -> void:
	var handler: StaffMember = staff.add_member(world, &"fish_handler", 2, "Fish", &"test",
			Vector2i(6, 6))
	_post(handler, Job.FEED)
	var porter: StaffMember = staff.add_member(world, &"porter", 2, "Porter", &"test",
			Vector2i(7, 6))
	porter.carry.append(ItemStack.of(&"rice", 3))
	var alarmed: StaffMember = staff.add_member(world, &"cook", 2, "Cook", &"test", Vector2i(8, 6))
	alarmed.alert = true
	source.refresh(world)
	var cast: Array[CharacterSnapshot] = source.characters_on(&"test")
	assert_eq(cast[0].activity, CharacterSnapshot.WORK_NET, "WORKING on feed is a dip-net pose")
	assert_eq(cast[1].held_item, &"rice", "carry[0].item shows up as held_item")
	assert_eq(cast[2].bubble, CharacterSnapshot.BUBBLE_ALERT, "alert shows an alert bubble")
	# Other job kinds map as decided.
	var farmer: StaffMember = staff.add_member(world, &"farmer", 2, "Farm", &"test", Vector2i(9, 6))
	_post(farmer, Job.PLANT)
	source.refresh(world)
	assert_eq(source.characters_on(&"test")[3].activity, CharacterSnapshot.WORK_PLANT)


func test_revision_changes_only_when_the_cast_changes() -> void:
	_owner(Vector2i(8, 8))
	source.refresh(world)
	var rev: int = source.revision()
	# Movement alone: same revision.
	var owner_member: StaffMember = staff.owner()
	owner_member.pos_curr += Vector2(1.0, 0.0)
	source.refresh(world)
	assert_eq(source.revision(), rev)
	# A new member: changes.
	var farmer: StaffMember = _farmer(Vector2i(10, 10))
	source.refresh(world)
	assert_ne(source.revision(), rev)
	rev = source.revision()
	# A member changing map_id: changes.
	farmer.map_id = &"other"
	source.refresh(world)
	assert_ne(source.revision(), rev)


func test_snapshot_objects_are_reused() -> void:
	var owner_member: StaffMember = _owner(Vector2i(8, 8))
	source.refresh(world)
	var first: CharacterSnapshot = source.characters_on(&"test")[0]
	owner_member.pos_curr += Vector2(2.0, 0.0)
	source.refresh(world)
	var second: CharacterSnapshot = source.characters_on(&"test")[0]
	assert_eq(first, second, "the view keeps references; snapshots update in place")


func test_transfer_and_off_shift_are_hidden() -> void:
	var member: StaffMember = _owner(Vector2i(8, 8))
	member.state = StaffMember.TRANSFER
	source.refresh(world)
	assert_eq(source.characters_on(&"test").size(), 0, "TRANSFER members are hidden")
	assert_eq(source.characters_on(&"farm").size(), 0)
	member.state = StaffMember.OFF_SHIFT
	source.refresh(world)
	assert_eq(source.characters_on(&"test").size(), 0, "OFF_SHIFT members are hidden")
