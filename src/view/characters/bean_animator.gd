class_name BeanAnimator
extends Node
## Procedural animation for a bean (ART §6, D11). Add it as a child of a bean
## built by BeanLook; it finds the `body`, `eye_l`, `eye_r`, `hand_l` and
## `hand_r` nodes by name and animates them every frame. No rig, no clips.
##
## States (ART §6 table):
## - IDLE: breathing bob. WALK: 2 Hz bob of 0.06 m, ±4° lean.
## - SIT: settled on a seat, little sway, hands forward. EAT: sitting, a hand
##   to the mouth and a bounce on each bite.
## - WORK (chop), WORK_NET (dip a net), WORK_STIR (circle a paddle),
##   WORK_PLANT (crouch and push a seedling into the ground): 3 Hz squash and
##   stretch with the hand on a work-specific path. [CharacterBean] puts the
##   matching tool in `hand_r`.
## - CARRY: a crate held above the head in both hands (at CARRY_CRATE_POS).
##   CARRY_PLATE: a plate held out in front (at CARRY_PLATE_POS). Both bob
##   only while [member moving].
## - HAPPY: hops with the hands up. IMPATIENT: a foot tap (a quick side
##   rock), hands on the hips. BOW: a slow greeting bow every 2.4 s.
## Blink happens in every state, every 2–6 s at random (seeded).
##
## By default it animates itself in `_process`. A manager that drives many
## beans (CharacterView) sets [member autoplay] to false and calls [method advance].

## Animation states. Append new ones at the end (scenes store the index).
enum State { IDLE, SIT, WORK, WALK, CARRY_PLATE, CARRY, WORK_NET, WORK_STIR, WORK_PLANT, EAT, HAPPY,
		IMPATIENT, BOW }

## Where a carried plate sits, in the `body` part's space (between the hands).
const CARRY_PLATE_POS: Vector3 = Vector3(0.0, 0.5, -0.46)
## Where a carried crate sits (its bottom centre), in the `body` part's space:
## just above the head, hair and hats.
const CARRY_CRATE_POS: Vector3 = Vector3(0.0, 1.08, 0.0)
## How far a hop lifts the bean (m).
const HOP_HEIGHT: float = 0.16

## Current animation state.
@export var state: State = State.IDLE:
	set(value):
		if value != state:
			state = value
			_reset_hands()
## Seed for the blink timing and phase, so beans don't move in lockstep.
@export var seed_value: int = 0
## Playback speed multiplier (game speed can feed this).
@export var speed: float = 1.0
## Animate in `_process`. Off when a manager calls [method advance] itself.
@export var autoplay: bool = true
## For CARRY and CARRY_PLATE: walking (bob) or standing still with the load.
var moving: bool = true

var _body: Node3D
var _eyes: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _hand_rest: Array[Vector3] = []
var _body_rest: Vector3 = Vector3.ZERO
var _t: float = 0.0
var _phase: float = 0.0
var _blink_in: float = 3.0
var _blink_left: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	if _body == null:
		bind(get_parent())
	set_process(autoplay)


## Finds the animated parts under [param bean] (called from `_ready`; call it
## yourself to pose a bean that isn't in the tree yet).
func bind(bean: Node) -> void:
	_eyes.clear()
	_hands.clear()
	_hand_rest.clear()
	_body = bean.find_child("body", true, false) as Node3D
	if _body != null:
		_body_rest = _body.position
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
			_work_chop()
		State.WALK:
			_walk()
		State.CARRY_PLATE:
			_carry_plate()
		State.CARRY:
			_carry_crate()
		State.WORK_NET:
			_work_net()
		State.WORK_STIR:
			_work_stir()
		State.WORK_PLANT:
			_work_plant()
		State.EAT:
			_eat()
		State.HAPPY:
			_happy()
		State.IMPATIENT:
			_impatient()
		State.BOW:
			_bow()
	_blink(dt)


## The `body` part (null until bound).
func body() -> Node3D:
	return _body


## The right hand (tools go here), or null.
func hand_r() -> Node3D:
	return _hands[1] if _hands.size() == 2 else null


func _idle() -> void:
	var s: float = sin(_t * TAU * 0.5 + _phase)
	_pose(0.0, Vector3.ZERO, 1.0 + 0.025 * s)
	for i: int in _hands.size():
		_hands[i].position = _hand_rest[i] + Vector3(0.0, 0.02 * sin(_t * TAU * 0.5 + _phase + 0.7 + float(i)), 0.0)


func _sit() -> void:
	var s: float = sin(_t * TAU * 0.35 + _phase)
	_pose(0.0, Vector3(0.0, 0.0, 2.0 * s), 0.96 + 0.015 * s)
	# Hands rest forward on the counter or the lap.
	for i: int in _hands.size():
		_hands[i].position = Vector3(_side(i) * 0.31, 0.39 + 0.01 * sin(_t * 2.0 + float(i)), -0.35)


func _eat() -> void:
	# One bite every 1.4 s: the right hand comes up to the mouth, then the
	# whole bean bounces (chew).
	var cycle: float = fposmod(_t / 1.4 + _phase / TAU, 1.0)
	var lift: float = _bump(cycle, 0.1, 0.45)
	var chew: float = _bump(cycle, 0.45, 0.75)
	_pose(0.05 * chew * absf(sin(cycle * TAU * 6.0)), Vector3(-4.0 * lift, 0.0, 0.0), 0.96 - 0.05 * chew)
	if _hands.size() == 2:
		_hands[0].position = Vector3(-0.28, 0.4, -0.36)
		_hands[1].position = Vector3(0.28, 0.4, -0.36).lerp(Vector3(0.1, 0.6, -0.36), lift)


func _work_chop() -> void:
	var beat: float = _t * TAU * 3.0 + _phase
	var chop: float = absf(sin(beat))
	_pose(0.0, Vector3(-6.0 - 4.0 * chop, 0.0, 0.0), 1.0 + 0.07 * sin(beat * 2.0))
	if _hands.size() == 2:
		_hands[0].position = Vector3(-0.25, 0.44, -0.41)
		_hands[1].position = Vector3(0.28, 0.44 + chop * 0.16, -0.44)
		_hands[1].rotation = Vector3(deg_to_rad(25.0 * chop - 10.0), 0.0, 0.0)


func _work_net() -> void:
	# A slow scoop: dip the net forward and down, lift it up and back. 0.7 Hz.
	var cycle: float = fposmod(_t * 0.7 + _phase / TAU, 1.0)
	var dip: float = 0.5 - 0.5 * cos(cycle * TAU)
	var squash: float = 1.0 + 0.06 * sin(_t * TAU * 3.0 + _phase)
	_pose(0.0, Vector3(-14.0 * dip, 0.0, 0.0), squash - 0.05 * dip)
	if _hands.size() == 2:
		var reach: Vector3 = Vector3(0.0, -0.12 * dip, -0.1 * dip)
		_hands[0].position = Vector3(-0.08, 0.36, -0.42) + reach
		_hands[1].position = Vector3(0.16, 0.42, -0.4) + reach
		_hands[1].rotation = Vector3(deg_to_rad(lerpf(30.0, -38.0, dip)), 0.0, 0.0)


func _work_stir() -> void:
	# The paddle circles in a pot in front of the bean, 1.2 turns a second.
	var a: float = _t * TAU * 1.2 + _phase
	_pose(0.0, Vector3(-5.0, 0.0, 3.0 * sin(a)), 1.0 + 0.06 * sin(_t * TAU * 3.0 + _phase))
	if _hands.size() == 2:
		_hands[0].position = Vector3(-0.27, 0.4, -0.4)
		_hands[1].position = Vector3(0.08 + 0.09 * cos(a), 0.5, -0.47 + 0.07 * sin(a))
		_hands[1].rotation = Vector3(deg_to_rad(10.0), 0.0, deg_to_rad(8.0 * cos(a)))


func _work_plant() -> void:
	# Crouch, push a seedling into the soil in front, stand up. 0.6 Hz.
	var cycle: float = fposmod(_t * 0.6 + _phase / TAU, 1.0)
	var down: float = _bump(cycle, 0.05, 0.7)
	var squash: float = 1.0 + 0.05 * sin(_t * TAU * 3.0 + _phase)
	_pose(0.0, Vector3(-22.0 * down, 0.0, 0.0), squash - 0.14 * down)
	if _hands.size() == 2:
		_hands[0].position = Vector3(-0.3, 0.34 - 0.08 * down, -0.3)
		_hands[1].position = Vector3(0.14, 0.38, -0.4).lerp(Vector3(0.1, 0.08, -0.58), down)
		_hands[1].rotation = Vector3(deg_to_rad(-30.0 * down), 0.0, 0.0)


func _walk() -> void:
	var beat: float = _t * TAU * 2.0 + _phase
	_pose(absf(sin(beat)) * 0.06, Vector3(0.0, 0.0, 4.0 * sin(beat)), 1.0 + 0.03 * cos(beat * 2.0))
	for i: int in _hands.size():
		_hands[i].position = _hand_rest[i] + Vector3(0.0, 0.0, 0.08 * sin(beat) * _side(i))


func _carry_plate() -> void:
	# A careful walk: smaller bob, no lean, hands steady under the plate.
	var beat: float = _t * TAU * 2.0 + _phase
	var bob: float = absf(sin(beat)) * 0.035 if moving else 0.0
	_pose(bob, Vector3.ZERO, 1.0 + (0.02 * cos(beat * 2.0) if moving else 0.0))
	for i: int in _hands.size():
		_hands[i].position = Vector3(_side(i) * 0.17, CARRY_PLATE_POS.y - 0.06, CARRY_PLATE_POS.z + 0.02)


func _carry_crate() -> void:
	# Arms up, the crate on top; a heavier, slower bob than the plain walk.
	var beat: float = _t * TAU * 1.8 + _phase
	var bob: float = absf(sin(beat)) * 0.045 if moving else 0.0
	var lean: float = 2.5 * sin(beat) if moving else 0.0
	_pose(bob, Vector3(0.0, 0.0, lean), 0.98 + (0.025 * cos(beat * 2.0) if moving else 0.0))
	for i: int in _hands.size():
		_hands[i].position = Vector3(_side(i) * 0.23, CARRY_CRATE_POS.y + 0.04, CARRY_CRATE_POS.z)


func _happy() -> void:
	# Two hops a second (with a squash on landing), hands up.
	var cycle: float = fposmod(_t * 1.6 + _phase / TAU, 1.0)
	var air: float = sin(cycle * PI)
	var land: float = 1.0 - air
	_pose(air * HOP_HEIGHT, Vector3.ZERO, 1.0 + 0.08 * air - 0.1 * land * land * land)
	for i: int in _hands.size():
		_hands[i].position = Vector3(_side(i) * 0.4, 0.62 + 0.1 * air, -0.1)


func _impatient() -> void:
	# A quick foot tap: rock onto one side, tap down, 3 taps a second.
	var tap: float = absf(sin(_t * TAU * 1.5 + _phase))
	_pose(0.015 * tap, Vector3(0.0, 0.0, -5.0 * tap), 1.0 - 0.02 * tap)
	for i: int in _hands.size():
		_hands[i].position = Vector3(_side(i) * 0.41, 0.3, 0.06)


func _bow() -> void:
	# Down in 0.4 s, hold 0.6 s, up in 0.4 s, then 1 s upright: 2.4 s per bow.
	var cycle: float = fposmod(_t / 2.4, 1.0)
	var down: float = _bump(cycle, 0.0, 0.58)
	_pose(0.0, Vector3(-28.0 * down, 0.0, 0.0), 1.0 - 0.03 * down)
	for i: int in _hands.size():
		_hands[i].position = Vector3(_side(i) * 0.12, 0.3, -0.36)


## Sets the body's lift, rotation (degrees) and squash in one go.
func _pose(lift: float, rot_deg: Vector3, squash: float) -> void:
	# One transform write (not position, rotation and scale separately), so
	# the body's children are notified once per frame.
	var sxz: float = 1.0 / sqrt(maxf(squash, 0.01))
	var b: Basis = Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	_body.transform = Transform3D(b * Basis.from_scale(Vector3(sxz, squash, sxz)), Vector3(_body_rest.x, lift, _body_rest.z))


## 0 outside [a, b] of a 0..1 cycle, rising and falling smoothly inside it.
static func _bump(cycle: float, a: float, b: float) -> float:
	if cycle <= a or cycle >= b:
		return 0.0
	var u: float = (cycle - a) / (b - a)
	return smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.7, 1.0, u))


static func _side(i: int) -> float:
	return -1.0 if i == 0 else 1.0


func _reset_hands() -> void:
	for h: Node3D in _hands:
		h.rotation = Vector3.ZERO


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
