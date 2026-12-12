class_name HireStaffCommand
extends SimCommand
## Hires one of the fixed M1 candidates (`staff.hire_candidates`, M1-06 design §7)
## onto its team: a [class StaffMember] with the candidate's role, skill and name
## stands at the staff entrance of the candidate's map.
## [codeblock]
## SimDriver.push_command(HireStaffCommand.new(0))    # Mika, fish_handler, farm
## [/codeblock]
## Hiring costs nothing up front; the wage is daily ([method StaffSystem.daily_wages],
## charged by [class EconomySystem]). The candidate index is recorded in
## [member StaffSystem.hired_indices] so a second hire of the same candidate is
## refused. Pushes `staff_hired` (entity = the new member id, data
## `{"role", "map"}`).
## Log args: [code]{"index"}[/code].

## The candidate to hire, an index into [member StaffTuning.hire_candidates].
var candidate_index: int = 0


## Hires the candidate [param p_index] of [member StaffTuning.hire_candidates].
func _init(p_index: int = 0) -> void:
	candidate_index = p_index


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"hire_staff"


## The candidate of [member candidate_index], or null when there is none.
func candidate(world: SimWorld) -> StaffCandidateDef:
	var list: Array[StaffCandidateDef] = world.content.balance().staff.hire_candidates
	if candidate_index < 0 or candidate_index >= list.size():
		return null
	return list[candidate_index]


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var staff: StaffSystem = StaffSystem.of(world)
	if staff == null:
		return "Staff isn't simulated in this world"
	var c: StaffCandidateDef = candidate(world)
	if c == null:
		return "No such candidate"
	for m: StaffMember in staff.members():
		if m.display_name == c.display_name:
			return "%s is already on the team" % c.display_name
	if world.map(c.map) == null:
		return "The %s map doesn't exist" % String(c.map)
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var c: StaffCandidateDef = candidate(world)
	if c == null:
		return
	var staff: StaffSystem = StaffSystem.of(world)
	var m: StaffMember = staff.add_member(world, c.role, c.skill, c.display_name, c.map,
			staff.entrance(world, c.map))
	staff.mark_hired(candidate_index)
	world.events.push(&"staff_hired", m.id, {"role": String(c.role), "map": String(c.map)})


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"index": candidate_index}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	candidate_index = DataRead.as_int(args.get("index"))
