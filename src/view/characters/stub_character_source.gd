class_name StubCharacterSource
extends CharacterSource
## STUB (M1-07): scripted people for screenshots and benchmarks until the sim
## has staff (M1-06) and customers (M1-10). Each actor loops through a list of
## [StubCharacterSource.Step]s: walk to a point, or do an activity for a number
## of ticks. It moves on the sim's tick like a real mover would (pos_prev and
## pos_curr per tick, TECH §4.4), so the view's interpolation is exercised for
## real. Deterministic: no randomness here at all.
##
##     var src: StubCharacterSource = StubCharacterSource.new()
##     var owner: CharacterSnapshot = CharacterSnapshot.make(1, &"owner", &"farm", Vector2(60.5, 120.5))
##     src.add_actor(owner, [
##         StubCharacterSource.walk_to(Vector2(64.5, 120.5)),
##         StubCharacterSource.act(CharacterSnapshot.WORK_CHOP, 30, Vector2(0, -1)),
##     ])
##     src.bind_driver()   # advance with SimDriver's ticks
##
## Delete it (and StubCasts) once the sim sources exist.

## Sim ticks per second at 1x (TECH §3: 10 Hz).
const TICKS_PER_SECOND: float = 10.0
## Default walking speed, tiles per second at 1x.
const WALK_SPEED: float = 1.6


## One scripted step: walk to [member to] (when finite), or hold
## [member activity] for [member ticks] ticks.
class Step:
	extends RefCounted
	## Target in tile space, or Vector2.INF for an activity step.
	var to: Vector2 = Vector2.INF
	## Walking speed, tiles per second.
	var speed: float = WALK_SPEED
	## Activity while the step runs.
	var activity: StringName = CharacterSnapshot.IDLE
	## Duration of an activity step, in ticks.
	var ticks: int = 0
	## Facing while doing the activity (zero: keep).
	var facing: Vector2 = Vector2.ZERO
	## Item carried during the step.
	var held: StringName = &""
	## Bubble shown during the step.
	var bubble: StringName = &""
	## Dish shown in a dish bubble.
	var bubble_item: StringName = &""


var _snaps: Array[CharacterSnapshot] = []
var _steps: Array[Array] = []
var _index: PackedInt32Array = PackedInt32Array()
var _left: PackedInt32Array = PackedInt32Array()
## Scenery the cast needs (stools, a table, crates), as {model, pos (tile
## space), yaw (degrees), y (height above the ground)}. WorldView places them.
var props: Array[Dictionary] = []
var _revision: int = 0
var _ticks: int = 0


## A walking step to [param to] (tile space).
static func walk_to(to: Vector2, held: StringName = &"", bubble: StringName = &"",
		speed: float = WALK_SPEED) -> Step:
	var s: Step = Step.new()
	s.to = to
	s.activity = CharacterSnapshot.WALK
	s.held = held
	s.bubble = bubble
	s.speed = speed
	return s


## An activity step of [param duration] ticks.
static func act(activity: StringName, duration: int, facing: Vector2 = Vector2.ZERO, held: StringName = &"",
		bubble: StringName = &"", bubble_item: StringName = &"") -> Step:
	var s: Step = Step.new()
	s.activity = activity
	s.ticks = maxi(duration, 1)
	s.facing = facing
	s.held = held
	s.bubble = bubble
	s.bubble_item = bubble_item
	return s


## Adds a character that loops through [param steps] (none: it stands still).
## Returns the snapshot.
func add_actor(snapshot: CharacterSnapshot, steps: Array[Step]) -> CharacterSnapshot:
	_snaps.append(snapshot)
	var list: Array = []
	list.assign(steps)
	_steps.append(list)
	_index.append(0)
	_left.append(-1)
	_revision += 1
	if not steps.is_empty():
		_enter(_snaps.size() - 1)
	return snapshot


## Removes the character with id [param id].
func remove_actor(id: int) -> void:
	for i: int in _snaps.size():
		if _snaps[i].id == id:
			_snaps.remove_at(i)
			_steps.remove_at(i)
			_index.remove_at(i)
			_left.remove_at(i)
			_revision += 1
			return


## Adds a model for the cast to use: [param model] at tile-space [param pos],
## turned by [param yaw] degrees, [param y] metres above the ground.
func add_prop(model: String, pos: Vector2, yaw: float = 0.0, y: float = 0.0) -> void:
	props.append({"model": model, "pos": pos, "yaw": yaw, "y": y})


## Every snapshot, in the order added.
func all() -> Array[CharacterSnapshot]:
	return _snaps.duplicate()


## Ticks advanced so far.
func ticks() -> int:
	return _ticks


## Advances every actor by [param n] ticks.
func advance_ticks(n: int) -> void:
	for t: int in n:
		_ticks += 1
		for i: int in _snaps.size():
			_snaps[i].begin_tick()
			if not _steps[i].is_empty():
				_step(i)


## Advances with SimDriver: one stub tick per sim tick.
func bind_driver() -> void:
	if not SimDriver.ticks_advanced.is_connected(_on_ticks):
		SimDriver.ticks_advanced.connect(_on_ticks)


## Stops following SimDriver.
func unbind_driver() -> void:
	if SimDriver.ticks_advanced.is_connected(_on_ticks):
		SimDriver.ticks_advanced.disconnect(_on_ticks)


func characters_on(map_id: StringName) -> Array[CharacterSnapshot]:
	var out: Array[CharacterSnapshot] = []
	for s: CharacterSnapshot in _snaps:
		if s.map_id == map_id:
			out.append(s)
	return out


func revision() -> int:
	return _revision


func _on_ticks(n: int, _events: Array[SimEvent]) -> void:
	advance_ticks(n)


func _step(i: int) -> void:
	var snap: CharacterSnapshot = _snaps[i]
	var step: Step = _steps[i][_index[i]]
	if step.to.is_finite():
		var to_go: Vector2 = step.to - snap.pos_curr
		var stride: float = step.speed / TICKS_PER_SECOND
		if to_go.length() <= stride:
			snap.pos_curr = step.to
			_next(i)
		else:
			snap.pos_curr += to_go.normalized() * stride
		return
	_left[i] -= 1
	if _left[i] <= 0:
		_next(i)


func _next(i: int) -> void:
	_index[i] = (_index[i] + 1) % _steps[i].size()
	_enter(i)


func _enter(i: int) -> void:
	var snap: CharacterSnapshot = _snaps[i]
	var step: Step = _steps[i][_index[i]]
	snap.activity = step.activity
	snap.held_item = step.held
	snap.bubble = step.bubble
	snap.bubble_item = step.bubble_item
	if not step.facing.is_zero_approx():
		snap.facing = step.facing
	_left[i] = step.ticks
