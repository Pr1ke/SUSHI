class_name StubCasts
extends RefCounted
## STUB (M1-07): the scripted people some scenarios show until the sim has
## staff (M1-06) and customers (M1-10). WorldView asks [method source_for] with
## the running scenario's name; scenarios without a cast get no people.
##
## - `beans`: the Owner on a loop near the farmyard (walk, pick up a crate,
##   carry it, set it down, chop, net, plant, bow), and a line-up of every role
##   doing its signature activity with every bubble kind.
## - `stress_customers`: 300 beans on the lowlands lawn, all on screen at the
##   default zoom: walkers (some carrying), seated eaters with dish bubbles, an
##   impatient queue with clocks, happy hoppers, bowing greeters.
##
## Debug argument: `--stub-ticks=N` pre-advances the cast by N ticks (to take
## screenshots of later phases of the Owner's loop).

## Where the `beans` cast stands (tile space): the Owner's loop and the line-up.
const BEANS_ORIGIN: Vector2 = Vector2(56.0, 120.0)
## Centre of the `stress_customers` crowd (tile space).
const STRESS_CENTRE: Vector2 = Vector2(120.0, 124.0)
## Number of beans in `stress_customers` (M1-07 acceptance).
const STRESS_COUNT: int = 300


## The scripted cast for [param scenario_name], or null when it has none.
static func source_for(scenario_name: String, map_id: StringName = &"farm") -> StubCharacterSource:
	var src: StubCharacterSource = null
	match scenario_name:
		"beans":
			src = beans(map_id)
		"stress_customers":
			src = stress_customers(map_id)
	if src != null:
		src.advance_ticks(maxi(UserArgs.get_int("stub-ticks", 0), 0))
	return src


## The `beans` cast: the Owner's loop plus the role line-up.
static func beans(map_id: StringName = &"farm") -> StubCharacterSource:
	var src: StubCharacterSource = StubCharacterSource.new()
	var o: Vector2 = BEANS_ORIGIN
	var up: Vector2 = Vector2(0, -1)
	var left: Vector2 = Vector2(-1, 0)
	# The Owner (id 1): walk -> pick up -> carry -> put down -> chop -> net -> plant -> bow.
	var owner: CharacterSnapshot = CharacterSnapshot.make(1, &"owner", map_id, o + Vector2(0.5, 0.5))
	var steps: Array[StubCharacterSource.Step] = [
		StubCharacterSource.walk_to(o + Vector2(4.5, 0.5)),
		StubCharacterSource.act(CharacterSnapshot.IDLE, 6, up),
		StubCharacterSource.walk_to(o + Vector2(4.5, 4.5), &"salmon"),
		StubCharacterSource.walk_to(o + Vector2(0.5, 4.5), &"salmon"),
		StubCharacterSource.act(CharacterSnapshot.IDLE, 6, left, &"salmon"),
		StubCharacterSource.act(CharacterSnapshot.WORK_CHOP, 40, left),
		StubCharacterSource.act(CharacterSnapshot.WORK_NET, 40, left),
		StubCharacterSource.act(CharacterSnapshot.WORK_PLANT, 40, left, &"", CharacterSnapshot.BUBBLE_ALERT),
		StubCharacterSource.walk_to(o + Vector2(0.5, 0.5)),
		StubCharacterSource.act(CharacterSnapshot.BOW, 24, Vector2(1, 1), &"", CharacterSnapshot.BUBBLE_GREET),
	]
	src.add_actor(owner, steps)
	# The line-up, two rows facing the camera's default view (south-east).
	var face: Vector2 = Vector2(1, 1)
	var row_a: Vector2 = o + Vector2(7.5, -1.5)
	_pose(src, 10, &"farmhand", map_id, row_a, CharacterSnapshot.WORK_PLANT, face)
	_pose(src, 11, &"fish_handler", map_id, row_a + Vector2(1.5, 1.5), CharacterSnapshot.WORK_NET, face)
	src.add_actor(CharacterSnapshot.make(12, &"porter", map_id, row_a + Vector2(3.0, 3.0)), [
		StubCharacterSource.walk_to(row_a + Vector2(3.0, 5.0), &"rice"),
		StubCharacterSource.walk_to(row_a + Vector2(3.0, 3.0), &"rice"),
	] as Array[StubCharacterSource.Step])
	_pose(src, 13, &"cook", map_id, row_a + Vector2(4.5, 4.5) + Vector2(1.5, 0.0), CharacterSnapshot.WORK_STIR, face)
	_pose(src, 14, &"chef", map_id, row_a + Vector2(6.0, 6.0) + Vector2(1.5, 0.0), CharacterSnapshot.WORK_CHOP, face)
	src.add_actor(CharacterSnapshot.make(15, &"server", map_id, row_a + Vector2(-1.5, 1.5)), [
		StubCharacterSource.walk_to(row_a + Vector2(-1.5, 4.5), &"salmon_nigiri"),
		StubCharacterSource.walk_to(row_a + Vector2(-1.5, 1.5), &"plate"),
	] as Array[StubCharacterSource.Step])
	var row_b: Vector2 = o + Vector2(5.0, 3.5)
	_pose(src, 20, &"customer", map_id, row_b, CharacterSnapshot.SIT, face, CharacterSnapshot.BUBBLE_DISH,
			&"salmon_nigiri")
	_pose(src, 21, &"customer", map_id, row_b + Vector2(1.5, 1.5), CharacterSnapshot.EAT, face)
	_pose(src, 22, &"customer", map_id, row_b + Vector2(3.0, 3.0), CharacterSnapshot.HAPPY, face,
			CharacterSnapshot.BUBBLE_HEARTS)
	_pose(src, 23, &"customer", map_id, row_b + Vector2(4.5, 4.5), CharacterSnapshot.IMPATIENT, face,
			CharacterSnapshot.BUBBLE_CLOCK)
	_pose(src, 24, &"customer", map_id, row_b + Vector2(0.0, 3.0), CharacterSnapshot.SIT, face,
			CharacterSnapshot.BUBBLE_DISH, &"kappa_maki")
	_pose(src, 25, &"customer", map_id, row_b + Vector2(1.5, 4.5), CharacterSnapshot.BOW, face,
			CharacterSnapshot.BUBBLE_GREET)
	return src


## The `stress_customers` cast: [constant STRESS_COUNT] beans around
## [constant STRESS_CENTRE].
static func stress_customers(map_id: StringName = &"farm") -> StubCharacterSource:
	var src: StubCharacterSource = StubCharacterSource.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 300
	var c: Vector2 = STRESS_CENTRE
	var roles: Array[StringName] = [&"server", &"porter", &"cook", &"chef", &"farmhand", &"fish_handler"]
	for i: int in STRESS_COUNT:
		var id: int = 1000 + i
		var kind: int = i % 10
		var spot: Vector2 = c + Vector2(rng.randf_range(-13.0, 13.0), rng.randf_range(-13.0, 13.0))
		spot = spot.floor() + Vector2(0.5, 0.5)
		var face: Vector2 = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
		if kind <= 3:
			# Walkers on a two-point loop; every other one is staff carrying something.
			var role: StringName = &"customer" if kind % 2 == 0 else roles[i % roles.size()]
			var held: StringName = &"" if role == &"customer" else (&"salmon_nigiri" if i % 3 == 0 else &"rice")
			var other: Vector2 = spot + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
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


## Adds a character that holds one activity forever.
static func _pose(src: StubCharacterSource, id: int, role: StringName, map_id: StringName, pos: Vector2,
		activity: StringName, facing: Vector2, bubble: StringName = &"", bubble_item: StringName = &"") -> void:
	var s: CharacterSnapshot = CharacterSnapshot.make(id, role, map_id, pos)
	s.facing = facing
	src.add_actor(s, [StubCharacterSource.act(activity, 1000000, facing, &"", bubble, bubble_item)]
			as Array[StubCharacterSource.Step])
