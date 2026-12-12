extends GutTest
## M1-06: HireStaffCommand hires from the fixed M1 candidate list (`staff.hire_candidates`).

var world: SimWorld

## The first candidate (Mika, fish_handler, skill 1, farm).
const C0: int = 0
## The fourth candidate (Aiko, cook, skill 2, shack).
const C3: int = 3


func before_each() -> void:
	world = NewGame.create_world(9)
	world.step()


func _run(command: SimCommand) -> String:
	return GridTestSupport.run(world, command)


func _staff() -> StaffSystem:
	return StaffSystem.of(world)


func test_hiring_the_first_candidate_adds_a_farm_member() -> void:
	assert_eq(_run(HireStaffCommand.new(C0)), "")
	var members: Array[StaffMember] = _staff().members()
	assert_eq(members.size(), 2)
	var m: StaffMember = members[1]
	assert_eq(m.display_name, "Mika")
	assert_eq(m.role, &"fish_handler")
	assert_eq(m.skill, 1)
	assert_eq(m.home_map, NewGame.FARM)
	assert_eq(m.cell(), Vector2i(60, 131))


func test_hiring_the_same_candidate_again_is_rejected() -> void:
	assert_eq(_run(HireStaffCommand.new(C0)), "")
	assert_eq(_run(HireStaffCommand.new(C0)), "Mika is already on the team")
	assert_eq(_staff().members().size(), 2)


func test_an_unknown_candidate_index_is_rejected() -> void:
	assert_eq(_run(HireStaffCommand.new(99)), "No such candidate")
	assert_eq(_staff().members().size(), 1)


func test_a_shack_candidate_starts_on_the_shack() -> void:
	assert_eq(_run(HireStaffCommand.new(C3)), "")
	var m: StaffMember = _staff().members()[1]
	assert_eq(m.display_name, "Aiko")
	assert_eq(m.home_map, NewGame.SHACK)
	assert_eq(m.cell(), Vector2i(12, 10))


func test_hiring_adds_daily_wages() -> void:
	var before: int = _staff().daily_wages(world)
	assert_eq(_run(HireStaffCommand.new(C3)), "")
	var b: BalanceDef = world.content.balance()
	assert_eq(_staff().daily_wages(world), before + b.wage_for(&"cook", 2))


func test_the_hired_index_is_saved_and_restored() -> void:
	assert_eq(_run(HireStaffCommand.new(C0)), "")
	assert_eq(_run(HireStaffCommand.new(C3)), "")
	var saved: Dictionary = _staff().save_state()
	var fresh: StaffSystem = StaffSystem.new()
	fresh.load_state(saved)
	assert_eq(fresh.hired_indices(), [C0, C3])


func test_the_command_round_trips_through_its_args() -> void:
	var c: HireStaffCommand = HireStaffCommand.new(C3)
	var args: Dictionary = c.args_to_dict()
	var copy: HireStaffCommand = HireStaffCommand.new()
	copy.args_from_dict(args)
	assert_eq(copy.candidate_index, C3)
	assert_eq(copy.type_id(), &"hire_staff")


func test_hiring_pushes_the_staff_hired_event() -> void:
	assert_eq(_run(HireStaffCommand.new(C0)), "")
	var events: Array[SimEvent] = world.events.of_type(&"staff_hired")
	assert_eq(events.size(), 1)
	var member_id: int = _staff().members()[1].id
	assert_eq(events[0].entity, member_id)
	assert_eq(DataRead.as_string_name(events[0].data.get("role")), &"fish_handler")
	assert_eq(DataRead.as_string_name(events[0].data.get("map")), NewGame.FARM)
