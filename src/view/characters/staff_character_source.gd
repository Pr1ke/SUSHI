class_name StaffCharacterSource
extends CharacterSource
## The real people: one [CharacterSnapshot] per [class StaffMember] of the
## sim's [class StaffSystem] (the Owner and the hired staff, M1-06). [method
## refresh] copies each member's position and state into its snapshot in place,
## so the view keeps references between ticks; snapshots come and go with the
## members. Members in [constant StaffMember.TRANSFER] or
## [constant StaffMember.OFF_SHIFT] are hidden (they are absent from every
## map). The stub casts stay as view fixtures for their own scenarios until
## M1-10 (StubCasts); WorldView picks this source for every other world.

## Members in these states are between maps or past their shift: not shown.
const HIDDEN_STATES: Array[StringName] = [StaffMember.TRANSFER, StaffMember.OFF_SHIFT]

## The sim's staff roles mapped to [constant CharacterSnapshot.ROLES]: the sim's
## `farmer` is the view's `farmhand`; every other role keeps its name.
const ROLE_MAP: Dictionary[StringName, StringName] = {&"farmer": &"farmhand"}

## The job kind a member is WORKING on mapped to its pose. Kinds that carry
## instead (haul, serve, clear) and unknown kinds get [constant
## CharacterSnapshot.IDLE]; walking is implied by the moving position.
const ACTIVITY_MAP: Dictionary[StringName, StringName] = {
		Job.FEED: CharacterSnapshot.WORK_NET,
		Job.HARVEST_TANK: CharacterSnapshot.WORK_NET,
		Job.PLANT: CharacterSnapshot.WORK_PLANT,
		Job.HARVEST_PLOT: CharacterSnapshot.WORK_PLANT,
		Job.WATER: CharacterSnapshot.WORK_PLANT,
		Job.FLOOD: CharacterSnapshot.WORK_PLANT,
		Job.OPERATE: CharacterSnapshot.WORK_CHOP,
		Job.COOK: CharacterSnapshot.WORK_STIR,
		Job.WASH: CharacterSnapshot.WORK_STIR}

## Snapshots by member id, kept and reused across refreshes.
var _snaps: Dictionary[int, CharacterSnapshot] = {}
## The shown (id, role, map_id) triples as "id|role|map" strings, by id, in
## insertion order; the revision bumps when this set changes.
var _signature: Dictionary[int, String] = {}
var _revision: int = 0


## Copies every member of [param world]'s staff into its snapshot, creating and
## dropping snapshots as members come and go. Call once per sim tick (or bind
## [method bind_driver]).
func refresh(world: SimWorld) -> void:
	var staff: StaffSystem = StaffSystem.of(world)
	if staff == null:
		return
	var seen: Dictionary[int, bool] = {}
	for m: StaffMember in staff.members():
		if HIDDEN_STATES.has(m.state):
			continue
		var snap: CharacterSnapshot = _snaps.get(m.id, null)
		if snap == null:
			snap = CharacterSnapshot.make(m.id, view_role(m.role), m.map_id, m.pos_curr)
			_snaps[m.id] = snap
		snap.id = m.id
		snap.role = view_role(m.role)
		snap.map_id = m.map_id
		snap.pos_prev = m.pos_prev
		snap.pos_curr = m.pos_curr
		snap.facing = m.facing
		snap.activity = activity_for(m, staff)
		snap.held_item = m.carry[0].item if not m.carry.is_empty() else &""
		snap.bubble = CharacterSnapshot.BUBBLE_ALERT if m.alert else CharacterSnapshot.BUBBLE_NONE
		snap.bubble_item = &""
		snap.look_seed = m.look_seed
		seen[m.id] = true
	for id: int in _snaps.keys():
		if not seen.has(id):
			_snaps.erase(id)
	_check_revision()


## Follows [code]SimDriver.ticks_advanced[/code], calling [method refresh] with
## [member SimDriver.world] after every batch of ticks.
func bind_driver() -> void:
	if not SimDriver.ticks_advanced.is_connected(_on_ticks):
		SimDriver.ticks_advanced.connect(_on_ticks)


## Stops following SimDriver.
func unbind_driver() -> void:
	if SimDriver.ticks_advanced.is_connected(_on_ticks):
		SimDriver.ticks_advanced.disconnect(_on_ticks)


## The sim's [param sim_role] as a role of [constant CharacterSnapshot.ROLES].
static func view_role(sim_role: StringName) -> StringName:
	return ROLE_MAP.get(sim_role, sim_role)


## The pose of a member [param m]: its job's kind pose while [constant
## StaffMember.WORKING], otherwise [constant CharacterSnapshot.IDLE].
func activity_for(m: StaffMember, staff: StaffSystem) -> StringName:
	if m.state != StaffMember.WORKING or m.job_id == 0:
		return CharacterSnapshot.IDLE
	var job: Job = staff.board.job(m.job_id)
	if job == null:
		return CharacterSnapshot.IDLE
	return job_activity(job.kind)


## The pose of a job of [param kind]: [constant CharacterSnapshot.IDLE] for
## kinds that carry (haul, serve, clear) and unknown kinds.
static func job_activity(kind: StringName) -> StringName:
	return ACTIVITY_MAP.get(kind, CharacterSnapshot.IDLE)


func characters_on(map_id: StringName) -> Array[CharacterSnapshot]:
	var out: Array[CharacterSnapshot] = []
	for id: int in _snaps.keys():
		if _snaps[id].map_id == map_id:
			out.append(_snaps[id])
	out.sort_custom(func(a: CharacterSnapshot, b: CharacterSnapshot) -> bool: return a.id < b.id)
	return out


func revision() -> int:
	return _revision


func _on_ticks(_n: int, _events: Array[SimEvent]) -> void:
	refresh(SimDriver.world)


## Bumps [member _revision] when the shown (id, role, map_id) set differs from
## the last one, so the view rebuilds its beans.
func _check_revision() -> void:
	var signature: Dictionary[int, String] = {}
	for id: int in _snaps.keys():
		var snap: CharacterSnapshot = _snaps[id]
		signature[id] = "%d|%s|%s" % [id, String(snap.role), String(snap.map_id)]
	if signature.keys() != _signature.keys() or _signature_changed(signature):
		_revision += 1
	_signature = signature


## True when some id's role or map differs (key sets already match).
func _signature_changed(signature: Dictionary[int, String]) -> bool:
	for id: int in signature.keys():
		if _signature[id] != signature[id]:
			return true
	return false
