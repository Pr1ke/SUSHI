class_name StaffCandidateDef
extends RefCounted
## One fixed hire candidate of the M1 list (CONTENT §1, `staff.hire_candidates`),
## read into [member StaffTuning.hire_candidates]. The hiring board is M2-14.

## The name the player sees (for example "Mika").
var display_name: String = ""
## The wage role (one of [constant BalanceDef.WAGE_ROLES]) this candidate fills.
var role: StringName = &""
## Starting skill level, 1..5.
var skill: int = 1
## The map the candidate starts on.
var map: StringName = &""


## Reads one candidate object from the reader [param r] (the caller finishes it).
static func read(r: ContentEntryReader) -> StaffCandidateDef:
	var c: StaffCandidateDef = StaffCandidateDef.new()
	c.display_name = r.req_string("name")
	c.role = r.req_enum("role", BalanceDef.WAGE_ROLES)
	c.skill = r.req_int("skill", 1, 5)
	c.map = r.req_key("map")
	return c
