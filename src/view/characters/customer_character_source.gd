class_name CustomerCharacterSource
extends CharacterSource
## The guests: one [CharacterSnapshot] per [class Customer] member of every
## [class CustomerGroup] of every restaurant (M1-10 design §8). Like
## [class StaffCharacterSource], [method refresh] copies each member's position
## and pose into its snapshot in place, so the view keeps references between
## ticks; snapshots come and go with the groups. The role is always
## [constant CharacterSnapshot.ROLES] `customer` and [member
## CharacterSnapshot.look_seed] is the member id, so every guest gets its own
## look. [method pose_for] holds the state → pose rules, so they can be tested
## without a world.

## The member role of every guest.
const ROLE: StringName = &"customer"

## Leave reasons that read as unhappy in the first moments of LEAVING.
const UNHAPPY_REASONS: Array[StringName] = [&"walkout", &"no_dish", &"patience"]

## Satisfaction at or above which a LEAVING group is happy (design §8).
const HAPPY_SATISFACTION: float = 70.0

## Game minutes of LEAVING that still show the happy/impatient pose (design §8).
const HAPPY_WINDOW_MIN: float = 2.0

## Snapshots by member id, kept and reused across refreshes.
var _snaps: Dictionary[int, CharacterSnapshot] = {}
## The shown (id, role, map_id) triples as "id|role|map" strings, by id, in
## insertion order; the revision bumps when this set changes.
var _signature: Dictionary[int, String] = {}
var _revision: int = 0


## Copies every member of every restaurant of [param world] into its snapshot,
## creating and dropping snapshots as groups come and go. Call once per sim
## tick (or bind [method bind_driver]).
func refresh(world: SimWorld) -> void:
	var restaurant: RestaurantSystem = RestaurantSystem.of(world)
	if restaurant == null:
		return
	var seen: Dictionary[int, bool] = {}
	for map_id: StringName in restaurant.restaurant_ids():
		var r: RestaurantState = restaurant.restaurant(map_id)
		for g: CustomerGroup in r.groups:
			for member: Customer in g.members:
				var snap: CharacterSnapshot = _snaps.get(member.id, null)
				if snap == null:
					snap = CharacterSnapshot.make(member.id, ROLE, g.map_id, member.pos_curr)
					_snaps[member.id] = snap
				snap.id = member.id
				snap.role = ROLE
				snap.map_id = g.map_id
				snap.pos_prev = member.pos_prev
				snap.pos_curr = member.pos_curr
				snap.facing = member.facing
				var pose: CustomerPose = pose_for(g, member)
				snap.activity = pose.activity
				snap.bubble = pose.bubble
				snap.bubble_item = pose.bubble_item
				snap.held_item = &""
				snap.look_seed = member.id
				seen[member.id] = true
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


## The pose of one member of [param group] (design §8), as a [class
## CustomerPose]:
## - moving ([method CustomerWalk.arrived] is false): WALK;
## - QUEUED: IDLE, or IMPATIENT with a clock bubble when [member
##   CustomerGroup.impatient];
## - TO_SEAT: WALK;
## - ORDERING: SIT;
## - WAITING: SIT with a dish bubble ([member Customer.dish] as
##   [member CharacterSnapshot.bubble_item]; no bubble when the member
##   ordered nothing), or IMPATIENT with a clock bubble when impatient;
## - EATING: EAT;
## - LEAVING: for the first [constant HAPPY_WINDOW_MIN] game minutes
##   ([member CustomerGroup.state_min]) HAPPY with a hearts bubble when
##   [member CustomerGroup.satisfaction] ≥ [constant HAPPY_SATISFACTION] and
##   the reason is `done`, IMPATIENT for the reasons [constant UNHAPPY_REASONS];
##   WALK after that.
static func pose_for(group: CustomerGroup, member: Customer) -> CustomerPose:
	if not CustomerWalk.arrived(member):
		return CustomerPose.new(CharacterSnapshot.WALK)
	match group.state:
		CustomerGroup.QUEUED:
			if group.impatient:
				return _impatient_pose()
			return CustomerPose.new(CharacterSnapshot.IDLE)
		CustomerGroup.TO_SEAT:
			return CustomerPose.new(CharacterSnapshot.WALK)
		CustomerGroup.ORDERING:
			return CustomerPose.new(CharacterSnapshot.SIT)
		CustomerGroup.WAITING:
			if group.impatient:
				return _impatient_pose()
			if member.dish.is_empty() or member.served:
				return CustomerPose.new(CharacterSnapshot.SIT)   # nothing ordered, or served and waiting for the others
			return CustomerPose.new(CharacterSnapshot.SIT, CharacterSnapshot.BUBBLE_DISH, member.dish)
		CustomerGroup.EATING:
			return CustomerPose.new(CharacterSnapshot.EAT)
		CustomerGroup.LEAVING:
			return _leaving_pose(group)
	return CustomerPose.new()


## The IMPATIENT pose with a clock bubble (design §8).
static func _impatient_pose() -> CustomerPose:
	return CustomerPose.new(CharacterSnapshot.IMPATIENT, CharacterSnapshot.BUBBLE_CLOCK)


## The LEAVING pose within [constant HAPPY_WINDOW_MIN] game minutes: hearts for
## a happy `done` visit, IMPATIENT for the unhappy reasons, otherwise WALK
## (design §8).
static func _leaving_pose(group: CustomerGroup) -> CustomerPose:
	if group.state_min >= HAPPY_WINDOW_MIN:
		return CustomerPose.new(CharacterSnapshot.WALK)
	if group.leave_reason == &"done" and group.satisfaction >= HAPPY_SATISFACTION:
		return CustomerPose.new(CharacterSnapshot.HAPPY, CharacterSnapshot.BUBBLE_HEARTS)
	if UNHAPPY_REASONS.has(group.leave_reason):
		return _impatient_pose()
	return CustomerPose.new(CharacterSnapshot.WALK)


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
