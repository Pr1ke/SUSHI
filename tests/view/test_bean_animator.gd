extends GutTest
## M1-07: every procedural bean pose moves the body or the hands, the carry
## poses keep the load where it belongs, and blinking is seeded.

var _bean: Node3D = null
var _anim: BeanAnimator = null


func before_each() -> void:
	_bean = BeanLook.build({"role": "customer"})
	_anim = BeanAnimator.new()
	_anim.autoplay = false
	_anim.seed_value = 3
	_bean.add_child(_anim)
	add_child(_bean)


func after_each() -> void:
	_bean.free()


func _snapshot_pose() -> Array[Transform3D]:
	var out: Array[Transform3D] = [_anim.body().transform]
	for n: String in ["hand_l", "hand_r"]:
		var h: Node3D = _bean.find_child(n, true, false) as Node3D
		out.append(h.transform)
	return out


func test_every_state_animates() -> void:
	for state: int in BeanAnimator.State.values():
		_anim.state = state as BeanAnimator.State
		_anim.advance(0.11)
		var a: Array[Transform3D] = _snapshot_pose()
		var changed: bool = false
		for i: int in 12:
			_anim.advance(0.07)
			var b: Array[Transform3D] = _snapshot_pose()
			for k: int in a.size():
				if not a[k].is_equal_approx(b[k]):
					changed = true
		assert_true(changed, "state %s moves" % BeanAnimator.State.keys()[state])


func test_happy_hops_and_walk_bobs_within_limits() -> void:
	_anim.state = BeanAnimator.State.HAPPY
	var top: float = 0.0
	for i: int in 60:
		_anim.advance(1.0 / 60.0)
		top = maxf(top, _anim.body().position.y)
	assert_gt(top, BeanAnimator.HOP_HEIGHT * 0.8, "a real hop")
	assert_lte(top, BeanAnimator.HOP_HEIGHT + 0.001)
	_anim.state = BeanAnimator.State.WALK
	top = 0.0
	for i: int in 60:
		_anim.advance(1.0 / 60.0)
		top = maxf(top, _anim.body().position.y)
	assert_almost_eq(top, 0.06, 0.01, "ART 6: walk bob of 0.06 m")


func test_carry_holds_the_hands_above_the_head() -> void:
	_anim.state = BeanAnimator.State.CARRY
	_anim.advance(0.2)
	var hand: Node3D = _anim.hand_r()
	assert_gt(hand.position.y, 0.95, "hands up by the crate")
	_anim.moving = false
	_anim.advance(0.3)
	assert_almost_eq(_anim.body().position.y, 0.0, 0.0001, "no bob while standing")


func test_squash_keeps_the_volume() -> void:
	_anim.state = BeanAnimator.State.WORK
	for i: int in 10:
		_anim.advance(0.031)
		var s: Vector3 = _anim.body().transform.basis.get_scale()
		assert_almost_eq(s.x * s.y * s.z, 1.0, 0.01)


func test_blinks_happen_and_are_seeded() -> void:
	var closed_at: Array[int] = _blinks(_anim)
	assert_gt(closed_at.size(), 0, "blinks within 10 s")
	var other: Node3D = BeanLook.build({"role": "customer"})
	var twin: BeanAnimator = BeanAnimator.new()
	twin.autoplay = false
	twin.seed_value = 3
	other.add_child(twin)
	add_child(other)
	assert_eq(_blinks(twin), closed_at, "same seed, same blinks")
	other.free()


func _blinks(anim: BeanAnimator) -> Array[int]:
	var eye: Node3D = anim.get_parent().find_child("eye_l", true, false) as Node3D
	var out: Array[int] = []
	var was_open: bool = true
	for frame: int in 600:
		anim.advance(1.0 / 60.0)
		var open: bool = eye.scale.y > 0.5
		if was_open and not open:
			out.append(frame)
		was_open = open
	return out
