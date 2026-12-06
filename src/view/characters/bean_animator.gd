class_name BeanAnimator
extends Node
## Procedural animation for a bean (ART §6, D11). Add it as a child of a bean
## built by BeanLook; it finds the `body`, `eye_l`, `eye_r`, `hand_l` and
## `hand_r` nodes by name and animates them every frame. No rig, no clips.
##
## M0 states: IDLE (breathing bob), SIT (settled on a seat, little sway, hands
## forward), WORK (3 Hz squash and stretch with a chopping hand), WALK (2 Hz
## bob of 0.06 m, ±4° lean), CARRY_PLATE (a walk with both hands held out in
## front, for a server; parent the plate to the `body` part at
## CARRY_PLATE_POS). Blink happens in every state, every 2–6 s.
## M1-07 adds crate carry, eat, happy, impatient and bow.

enum State { IDLE, SIT, WORK, WALK, CARRY_PLATE }

## Where a carried plate sits, in the `body` part's space (between the hands).
const CARRY_PLATE_POS: Vector3 = Vector3(0.0, 0.5, -0.46)

## Current animation state.
@export var state: State = State.IDLE
## Seed for the blink timing and phase, so beans don't move in lockstep.
@export var seed_value: int = 0
## Playback speed multiplier (game speed can feed this).
@export var speed: float = 1.0

var _body: Node3D
var _eyes: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _hand_rest: Array[Vector3] = []
var _t: float = 0.0
var _phase: float = 0.0
var _blink_in: float = 3.0
var _blink_left: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	var bean: Node = get_parent()
	_body = bean.find_child("body", true, false) as Node3D
	for n: String in ["eye_l", "eye_r"]:
		var e: Node3D = bean.find_child(n, true, false) as Node3D
		if e != null:
			_eyes.append(e)
	for n: String in ["hand_l", "hand_r"]:
		var h: Node3D = bean.find_child(n, true, false) as Node3D
		if h != null:
			_hands.append(h)
			_hand_rest.append(h.position)
	_rng.seed = seed_value
	_phase = _rng.randf() * TAU
	_blink_in = _rng.randf_range(0.5, 4.0)


func _process(delta: float) -> void:
	advance(delta * speed)


## Advances the animation by `dt` seconds (also usable to pre-pose a bean).
func advance(dt: float) -> void:
	if _body == null:
		return
	_t += dt
	match state:
		State.IDLE:
			_idle()
		State.SIT:
			_sit()
		State.WORK:
			_work()
		State.WALK:
			_walk()
		State.CARRY_PLATE:
			_carry_plate()
	_blink(dt)


func _idle() -> void:
	var s: float = sin(_t * TAU * 0.5 + _phase)
	_squash(1.0 + 0.025 * s)
	_body.position.y = 0.0
	_body.rotation = Vector3.ZERO
	for i: int in _hands.size():
		_hands[i].position = _hand_rest[i] + Vector3(0.0, 0.02 * sin(_t * TAU * 0.5 + _phase + 0.7 + float(i)), 0.0)


func _sit() -> void:
	var s: float = sin(_t * TAU * 0.35 + _phase)
	_squash(0.96 + 0.015 * s)
	_body.position.y = 0.0
	_body.rotation = Vector3(0.0, 0.0, deg_to_rad(2.0) * s)
	# Hands rest forward on the counter or the lap.
	for i: int in _hands.size():
		var side: float = -1.0 if i == 0 else 1.0
		_hands[i].position = Vector3(side * 0.31, 0.39 + 0.01 * sin(_t * 2.0 + float(i)), -0.35)


func _work() -> void:
	var beat: float = _t * TAU * 3.0 + _phase
	var chop: float = absf(sin(beat))
	_squash(1.0 + 0.04 * sin(beat * 2.0))
	_body.position.y = 0.0
	_body.rotation = Vector3(deg_to_rad(-6.0), 0.0, 0.0)
	if _hands.size() == 2:
		_hands[0].position = Vector3(-0.25, 0.44, -0.41)
		_hands[1].position = Vector3(0.28, 0.44 + chop * 0.11, -0.44)


func _walk() -> void:
	var beat: float = _t * TAU * 2.0 + _phase
	_body.position.y = absf(sin(beat)) * 0.06
	_body.rotation = Vector3(0.0, 0.0, deg_to_rad(4.0) * sin(beat))
	_squash(1.0 + 0.03 * cos(beat * 2.0))
	for i: int in _hands.size():
		var side: float = -1.0 if i == 0 else 1.0
		_hands[i].position = _hand_rest[i] + Vector3(0.0, 0.0, 0.08 * sin(beat) * side)


func _carry_plate() -> void:
	# A careful walk: smaller bob, no lean, hands steady under the plate.
	var beat: float = _t * TAU * 2.0 + _phase
	_body.position.y = absf(sin(beat)) * 0.035
	_body.rotation = Vector3.ZERO
	_squash(1.0 + 0.02 * cos(beat * 2.0))
	for i: int in _hands.size():
		var side: float = -1.0 if i == 0 else 1.0
		_hands[i].position = Vector3(side * 0.17, CARRY_PLATE_POS.y - 0.06, CARRY_PLATE_POS.z + 0.02)


func _squash(sy: float) -> void:
	# Keep the volume: stretch up, slim down.
	var sxz: float = 1.0 / sqrt(maxf(sy, 0.01))
	_body.scale = Vector3(sxz, sy, sxz)


func _blink(dt: float) -> void:
	if _blink_left > 0.0:
		_blink_left -= dt
		if _blink_left <= 0.0:
			_set_eyes(1.0)
		return
	_blink_in -= dt
	if _blink_in <= 0.0:
		_blink_left = 0.12
		_blink_in = _rng.randf_range(2.0, 6.0)
		_set_eyes(0.12)


func _set_eyes(open: float) -> void:
	for e: Node3D in _eyes:
		e.scale = Vector3(1.0, open, 1.0)
