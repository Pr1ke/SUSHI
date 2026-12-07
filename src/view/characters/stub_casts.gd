class_name StubCasts
extends RefCounted
## STUB (M1-07): the scripted people some scenarios show until the sim has
## staff (M1-06) and customers (M1-10). WorldView asks [method source_for] with
## the running scenario's name; scenarios without a cast get no people.
##
## - `beans`: the Owner on a loop near the farmyard (walk, pick up a crate,
##   carry it, put it down, chop, net, plant, walk back, bow), and a line-up of
##   every role doing its signature activity with every bubble kind.
## - `stress_customers`: 300 beans on the lowlands lawn, all on screen at the
##   default zoom: walkers (some carrying), seated eaters with dish bubbles, an
##   impatient queue with clocks, happy hoppers, bowing greeters.
## - `shack` (M1-09): a lunch service inside the shack interior: cooks at the
##   line, a server carrying nigiri from the pass, customers at the table and
##   the counter (on the room's own stools), one bowing at the door.
##
## Debug argument: `--stub-ticks=N` pre-advances the cast by N ticks (to take
## screenshots of later phases of the Owner's loop, see OWNER_PHASES).

## Where the Owner's loop starts (tile space).
const BEANS_ORIGIN: Vector2 = Vector2(56.0, 120.0)
## First bean of the `beans` line-up (tile space).
const LINEUP_ORIGIN: Vector2 = Vector2(61.5, 121.5)
## Centre of the `stress_customers` crowd (tile space).
const STRESS_CENTRE: Vector2 = Vector2(120.0, 124.0)
## Number of beans in `stress_customers` (M1-07 acceptance).
const STRESS_COUNT: int = 300
## Tile-space direction that runs left to right on screen at yaw step 0.
const SCREEN_RIGHT: Vector2 = Vector2(1.0, -1.0)
## Tile-space direction that runs toward the camera at yaw step 0.
const TOWARD_CAMERA: Vector2 = Vector2(1.0, 1.0)
## Ticks into the Owner's loop at which each phase is well under way
## (screenshots pass them as --stub-ticks).
const OWNER_PHASES: Dictionary = {"walk": 10, "carry": 45, "chop": 95, "net": 135, "plant": 175, "bow": 250}


## The scripted cast for [param scenario_name], or null when it has none.
static func source_for(scenario_name: String, map_id: StringName = &"farm") -> StubCharacterSource:
	var src: StubCharacterSource = null
	match scenario_name:
		"beans":
			src = beans(map_id)
		"stress_customers":
			src = stress_customers(map_id)
		"shack":
			src = shack()
	if src != null:
		src.advance_ticks(maxi(UserArgs.get_int("stub-ticks", 0), 0))
	return src


## The `beans` cast: the Owner's loop plus the role line-up.
static func beans(map_id: StringName = &"farm") -> StubCharacterSource:
	var src: StubCharacterSource = StubCharacterSource.new()
	_owner_loop(src, map_id)
	var face: Vector2 = TOWARD_CAMERA
	var a: Vector2 = LINEUP_ORIGIN
	var r: Vector2 = SCREEN_RIGHT * 1.1
	# Staff row.
	_pose(src, 10, &"farmhand", map_id, a, CharacterSnapshot.WORK_PLANT, face)
	_pose(src, 11, &"fish_handler", map_id, a + r, CharacterSnapshot.WORK_NET, face)
	src.add_actor(CharacterSnapshot.make(12, &"porter", map_id, a + r * 2.0), [
		StubCharacterSource.walk_to(a + r * 2.0 + face * 1.5, &"rice"),
		StubCharacterSource.walk_to(a + r * 2.0, &"rice"),
	] as Array[StubCharacterSource.Step])
	_pose(src, 13, &"cook", map_id, a + r * 3.0, CharacterSnapshot.WORK_STIR, face)
	_pose(src, 14, &"chef", map_id, a + r * 4.0, CharacterSnapshot.WORK_CHOP, face)
	src.add_actor(CharacterSnapshot.make(15, &"server", map_id, a + r * 5.0), [
		StubCharacterSource.walk_to(a + r * 5.0 + face * 1.5, &"salmon_nigiri"),
		StubCharacterSource.walk_to(a + r * 5.0, &"salmon_nigiri"),
	] as Array[StubCharacterSource.Step])
	# Customer row, in front.
	var b: Vector2 = a + face * 2.6
	_pose(src, 20, &"customer", map_id, b, CharacterSnapshot.SIT, face, CharacterSnapshot.BUBBLE_DISH,
			&"salmon_nigiri")
	_pose(src, 21, &"customer", map_id, b + r, CharacterSnapshot.EAT, face)
	_pose(src, 22, &"customer", map_id, b + r * 2.0, CharacterSnapshot.HAPPY, face, CharacterSnapshot.BUBBLE_HEARTS)
	_pose(src, 23, &"customer", map_id, b + r * 3.0, CharacterSnapshot.IMPATIENT, face,
			CharacterSnapshot.BUBBLE_CLOCK)
	_pose(src, 24, &"customer", map_id, b + r * 4.0, CharacterSnapshot.SIT, face, CharacterSnapshot.BUBBLE_DISH,
			&"kappa_maki")
	_pose(src, 25, &"customer", map_id, b + r * 5.0, CharacterSnapshot.BOW, face, CharacterSnapshot.BUBBLE_GREET)
	return src


## The Owner (id 1): walk -> pick up a crate -> carry it -> put it down ->
## chop -> net -> plant (with an alert) -> walk back -> bow.
static func _owner_loop(src: StubCharacterSource, map_id: StringName) -> void:
	var o: Vector2 = BEANS_ORIGIN
	var owner: CharacterSnapshot = CharacterSnapshot.make(1, &"owner", map_id, o + Vector2(0.5, 0.5))
	owner.facing = TOWARD_CAMERA
	src.add_actor(owner, [
		StubCharacterSource.walk_to(o + Vector2(4.5, 0.5)),
		StubCharacterSource.act(CharacterSnapshot.IDLE, 6, Vector2(0, -1)),
		StubCharacterSource.walk_to(o + Vector2(4.5, 4.5), &"salmon"),
		StubCharacterSource.walk_to(o + Vector2(0.5, 4.5), &"salmon"),
		StubCharacterSource.act(CharacterSnapshot.IDLE, 6, TOWARD_CAMERA, &"salmon"),
		StubCharacterSource.act(CharacterSnapshot.WORK_CHOP, 40, TOWARD_CAMERA),
		StubCharacterSource.act(CharacterSnapshot.WORK_NET, 40, TOWARD_CAMERA),
		StubCharacterSource.act(CharacterSnapshot.WORK_PLANT, 40, TOWARD_CAMERA, &"", CharacterSnapshot.BUBBLE_ALERT),
		StubCharacterSource.walk_to(o + Vector2(0.5, 0.5)),
		StubCharacterSource.act(CharacterSnapshot.BOW, 24, TOWARD_CAMERA, &"", CharacterSnapshot.BUBBLE_GREET),
	] as Array[StubCharacterSource.Step])
	# The crate stack the Owner picks up from, and the pile it adds to.
	src.add_prop("item_crate_salmon", o + Vector2(4.5, -0.25), 10.0)
	src.add_prop("item_crate_rice", o + Vector2(-0.4, 4.5), -15.0)
	src.add_prop("item_crate_salmon", o + Vector2(-0.4, 4.5), 5.0, 0.36)


## The `stress_customers` cast: [constant STRESS_COUNT] beans around
## [constant STRESS_CENTRE], one per tile on a 22 x 22 tile square.
static func stress_customers(map_id: StringName = &"farm") -> StubCharacterSource:
	var src: StubCharacterSource = StubCharacterSource.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 300
	var c: Vector2 = STRESS_CENTRE
	var roles: Array[StringName] = [&"server", &"porter", &"cook", &"chef", &"farmhand", &"fish_handler"]
	for i: int in STRESS_COUNT:
		var id: int = 1000 + i
		var kind: int = i % 10
		var cell: int = (i * 7919) % (22 * 22)
		var spot: Vector2 = c + Vector2(float(cell % 22) - 11.0, float(floori(cell / 22.0)) - 11.0) + Vector2(0.5, 0.5)
		var face: Vector2 = TOWARD_CAMERA.rotated(rng.randf_range(-1.2, 1.2))
		if kind <= 3:
			# Walkers on a two-point loop; every other one is staff carrying something.
			var role: StringName = &"customer" if kind % 2 == 0 else roles[i % roles.size()]
			var held: StringName = &""
			if role != &"customer":
				held = &"salmon_nigiri" if i % 3 == 0 else &"rice"
			var other: Vector2 = spot + Vector2(rng.randf_range(-5.0, 5.0), rng.randf_range(-5.0, 5.0))
			src.add_actor(CharacterSnapshot.make(id, role, map_id, spot), [
				StubCharacterSource.walk_to(other, held),
				StubCharacterSource.act(CharacterSnapshot.IDLE, rng.randi_range(3, 20)),
				StubCharacterSource.walk_to(spot, held),
			] as Array[StubCharacterSource.Step])
		elif kind <= 5:
			_pose(src, id, &"customer", map_id, spot, CharacterSnapshot.EAT, face)
		elif kind == 6:
			_pose(src, id, &"customer", map_id, spot, CharacterSnapshot.SIT, face, CharacterSnapshot.BUBBLE_DISH,
					&"salmon_nigiri" if i % 2 == 0 else &"kappa_maki")
		elif kind == 7:
			_pose(src, id, &"customer", map_id, spot, CharacterSnapshot.IMPATIENT, face, CharacterSnapshot.BUBBLE_CLOCK)
		elif kind == 8:
			_pose(src, id, &"customer", map_id, spot, CharacterSnapshot.HAPPY, face, CharacterSnapshot.BUBBLE_HEARTS)
		else:
			_pose(src, id, &"customer", map_id, spot, CharacterSnapshot.BOW, face, CharacterSnapshot.BUBBLE_GREET)
	return src


## Adds a character that holds one activity forever (on a stool when seated).
static func _pose(src: StubCharacterSource, id: int, role: StringName, map_id: StringName, pos: Vector2,
		activity: StringName, facing: Vector2, bubble: StringName = &"", bubble_item: StringName = &"") -> void:
	var s: CharacterSnapshot = CharacterSnapshot.make(id, role, map_id, pos)
	s.facing = facing
	src.add_actor(s, [StubCharacterSource.act(activity, 1000000, facing, &"", bubble, bubble_item)]
			as Array[StubCharacterSource.Step])
	if activity == CharacterSnapshot.SIT or activity == CharacterSnapshot.EAT:
		src.add_prop("restaurant_stool", pos, float(id * 37 % 90))


## The `shack` cast (M1-09): people on the shack interior map, placed around
## its start layout (map.json `shack`). Seated customers sit on the stools the
## room already draws, so no stool props.
static func shack() -> StubCharacterSource:
	var src: StubCharacterSource = StubCharacterSource.new()
	var m: StringName = NewGame.SHACK
	var north: Vector2 = Vector2(0.0, -1.0)
	_hold(src, 100, &"cook", m, Vector2(9.0, 2.45), CharacterSnapshot.WORK_CHOP, north)
	_hold(src, 101, &"chef", m, Vector2(11.0, 2.45), CharacterSnapshot.WORK_CHOP, north)
	_hold(src, 102, &"cook", m, Vector2(7.5, 2.45), CharacterSnapshot.WORK_STIR, north)
	src.add_actor(CharacterSnapshot.make(103, &"server", m, Vector2(9.5, 4.5)), [
		StubCharacterSource.act(CharacterSnapshot.IDLE, 8, north, &"salmon_nigiri"),
		StubCharacterSource.walk_to(Vector2(10.5, 6.45), &"salmon_nigiri"),
		StubCharacterSource.act(CharacterSnapshot.IDLE, 8, Vector2(0.0, 1.0), &"salmon_nigiri"),
		StubCharacterSource.walk_to(Vector2(9.5, 4.5)),
	] as Array[StubCharacterSource.Step])
	# table_2 at (9, 7): stools 0.95 m either side of its centre (10.5, 7.5).
	_hold(src, 110, &"customer", m, Vector2(9.55, 7.5), CharacterSnapshot.SIT, Vector2(1.0, 0.0),
			CharacterSnapshot.BUBBLE_DISH, &"salmon_nigiri")
	_hold(src, 111, &"customer", m, Vector2(11.45, 7.5), CharacterSnapshot.EAT, Vector2(-1.0, 0.0))
	# The counter at (2, 5): stools 0.6 m south of its 4 x 2 footprint centre.
	_hold(src, 112, &"customer", m, Vector2(3.5, 6.6), CharacterSnapshot.EAT, north)
	_hold(src, 113, &"customer", m, Vector2(4.5, 6.6), CharacterSnapshot.SIT, north, CharacterSnapshot.BUBBLE_DISH,
			&"kappa_maki")
	_hold(src, 114, &"customer", m, Vector2(12.5, 10.2), CharacterSnapshot.BOW, north, CharacterSnapshot.BUBBLE_GREET)
	return src


## Adds a character that holds one activity forever (no props).
static func _hold(src: StubCharacterSource, id: int, role: StringName, map_id: StringName, pos: Vector2,
		activity: StringName, facing: Vector2, bubble: StringName = &"", bubble_item: StringName = &"") -> void:
	var s: CharacterSnapshot = CharacterSnapshot.make(id, role, map_id, pos)
	s.facing = facing
	src.add_actor(s, [StubCharacterSource.act(activity, 1000000, facing, &"", bubble, bubble_item)]
			as Array[StubCharacterSource.Step])
