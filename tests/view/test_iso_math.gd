extends GutTest
## Picking and camera maths (IsoMath), checked headless at all four camera
## rotations. The expected tiles in the direction tests are worked out by hand
## from the ART §2 angles, not from IsoMath itself.

const VIEWPORT: Vector2 = Vector2(1600, 900)
const FOCUS: Vector3 = Vector3(10.5, 0.0, 20.5)
const FOCUS_TILE: Vector2i = Vector2i(10, 20)
const SIZE: float = 22.0
const DISTANCE: float = 80.0
const EPS: float = 1e-4


func _cam(step: int, focus: Vector3 = FOCUS) -> Transform3D:
	return IsoMath.camera_transform(focus, IsoMath.yaw_for_step(step), IsoMath.PITCH_DEG, DISTANCE)


func _pick(screen: Vector2, step: int, ortho_size: float = SIZE) -> Vector2i:
	return IsoMath.screen_to_tile(screen, VIEWPORT, _cam(step), ortho_size)


func test_yaw_steps_are_45_plus_quarter_turns() -> void:
	assert_almost_eq(IsoMath.yaw_for_step(0), 45.0, EPS)
	assert_almost_eq(IsoMath.yaw_for_step(1), 135.0, EPS)
	assert_almost_eq(IsoMath.yaw_for_step(2), 225.0, EPS)
	assert_almost_eq(IsoMath.yaw_for_step(3), 315.0, EPS)
	assert_almost_eq(IsoMath.yaw_for_step(4), 45.0, EPS, "wraps after 4 steps")
	assert_almost_eq(IsoMath.yaw_for_step(-1), 315.0, EPS, "negative steps wrap too")


func test_default_camera_looks_down_30_degrees_toward_minus_x_minus_z() -> void:
	var forward: Vector3 = -IsoMath.camera_basis(45.0, -30.0).z
	var h: float = cos(deg_to_rad(30.0)) * sin(deg_to_rad(45.0))
	assert_almost_eq(forward, Vector3(-h, -0.5, -h), Vector3.ONE * EPS)


func test_camera_sits_back_along_the_view_axis() -> void:
	var xform: Transform3D = _cam(0)
	assert_almost_eq(xform.origin.distance_to(FOCUS), DISTANCE, EPS)
	assert_gt(xform.origin.y, 0.0, "camera is above the ground")
	assert_almost_eq(IsoMath.ortho_ray_direction(xform), -xform.basis.z, Vector3.ONE * EPS)


func test_screen_centre_picks_the_focus_tile_at_every_rotation() -> void:
	for step: int in 4:
		for ortho: float in [8.0, 22.0, 60.0]:
			assert_eq(_pick(VIEWPORT * 0.5, step, ortho), FOCUS_TILE, "step %d size %s" % [step, ortho])


func test_screen_right_picks_the_expected_tile_at_every_rotation() -> void:
	# 4 m to the right on screen. Screen-right on the ground is (cos yaw, -sin yaw).
	var px: float = 4.0 * VIEWPORT.y / SIZE
	var expected: Array[Vector2i] = [Vector2i(13, 17), Vector2i(7, 17), Vector2i(7, 23), Vector2i(13, 23)]
	for step: int in 4:
		assert_eq(_pick(VIEWPORT * 0.5 + Vector2(px, 0.0), step), expected[step], "step %d" % step)


func test_screen_up_picks_the_expected_tile_at_every_rotation() -> void:
	# 4 m up on screen is 4 / sin(30°) = 8 m along the ground, along (-sin yaw, -cos yaw).
	var px: float = 4.0 * VIEWPORT.y / SIZE
	var expected: Array[Vector2i] = [Vector2i(4, 14), Vector2i(4, 26), Vector2i(16, 26), Vector2i(16, 14)]
	for step: int in 4:
		assert_eq(_pick(VIEWPORT * 0.5 - Vector2(0.0, px), step), expected[step], "step %d" % step)


func test_every_visible_tile_round_trips_at_every_rotation_and_zoom() -> void:
	var checked: int = 0
	for step: int in 4:
		for ortho: float in [8.0, 22.0, 60.0]:
			var xform: Transform3D = _cam(step)
			for dy: int in range(-8, 9):
				for dx: int in range(-8, 9):
					var tile: Vector2i = FOCUS_TILE + Vector2i(dx, dy)
					# The centre and points near each corner must all land in the tile.
					for off: Vector2 in [Vector2.ZERO, Vector2(0.4, 0.4), Vector2(-0.4, 0.4),
							Vector2(0.4, -0.4), Vector2(-0.4, -0.4)]:
						var world: Vector3 = IsoMath.tile_center(tile) + Vector3(off.x, 0.0, off.y)
						var screen: Vector2 = IsoMath.world_to_screen(world, VIEWPORT, xform, ortho)
						if not Rect2(Vector2.ZERO, VIEWPORT).has_point(screen):
							continue
						var picked: Vector2i = IsoMath.screen_to_tile(screen, VIEWPORT, xform, ortho)
						if picked != tile:
							fail_test("step %d size %s: tile %s picked as %s" % [step, ortho, tile, picked])
							return
						checked += 1
	assert_gt(checked, 3000, "enough points were on screen to mean something")


func test_screen_to_ground_lands_on_the_plane() -> void:
	for step: int in 4:
		var p: Vector3 = IsoMath.screen_to_ground(Vector2(123, 456), VIEWPORT, _cam(step), SIZE, 0.0)
		assert_almost_eq(p.y, 0.0, EPS)
		var raised: Vector3 = IsoMath.screen_to_ground(Vector2(123, 456), VIEWPORT, _cam(step), SIZE, 0.7)
		assert_almost_eq(raised.y, 0.7, EPS)


func test_world_to_screen_inverts_screen_to_ground() -> void:
	for step: int in 4:
		var screen: Vector2 = Vector2(321.5, 654.25)
		var ground: Vector3 = IsoMath.screen_to_ground(screen, VIEWPORT, _cam(step), SIZE)
		assert_almost_eq(IsoMath.world_to_screen(ground, VIEWPORT, _cam(step), SIZE), screen,
				Vector2.ONE * 1e-2, "step %d" % step)


func test_ray_parallel_to_ground_has_no_hit() -> void:
	var hit: Vector3 = IsoMath.intersect_ground(Vector3(0, 5, 0), Vector3(1, 0, 0), 0.0)
	assert_false(hit.is_finite())


func test_world_to_tile_floors_negative_coordinates() -> void:
	assert_eq(IsoMath.world_to_tile(Vector3(-0.1, 0.0, 0.1)), Vector2i(-1, 0))
	assert_eq(IsoMath.world_to_tile(Vector3(2.999, 0.0, -3.0)), Vector2i(2, -3))
	assert_eq(IsoMath.tile_center(Vector2i(-1, 4), 0.5), Vector3(-0.5, 0.5, 4.5))


func test_drag_delta_keeps_the_ground_pinned_under_the_cursor() -> void:
	for step: int in 4:
		var yaw: float = IsoMath.yaw_for_step(step)
		var start: Vector2 = Vector2(500, 300)
		var delta: Vector2 = Vector2(-140, 85)
		var grabbed: Vector3 = IsoMath.screen_to_ground(start, VIEWPORT, _cam(step), SIZE)
		var moved: Vector3 = IsoMath.screen_delta_to_ground(delta, VIEWPORT.y, SIZE, yaw, IsoMath.PITCH_DEG)
		var new_focus: Vector3 = FOCUS - moved
		var after: Vector3 = IsoMath.screen_to_ground(start + delta, VIEWPORT, _cam(step, new_focus), SIZE)
		assert_almost_eq(after, grabbed, Vector3.ONE * 1e-3, "step %d" % step)


func test_ground_axes_are_unit_and_perpendicular() -> void:
	for step: int in 4:
		var yaw: float = IsoMath.yaw_for_step(step)
		assert_almost_eq(IsoMath.ground_right(yaw).length(), 1.0, EPS)
		assert_almost_eq(IsoMath.ground_up(yaw).length(), 1.0, EPS)
		assert_almost_eq(IsoMath.ground_right(yaw).dot(IsoMath.ground_up(yaw)), 0.0, EPS)


func test_rotated_footprint_swaps_on_odd_turns() -> void:
	var fp: Vector2i = Vector2i(2, 3)
	assert_eq(IsoMath.rotated_footprint(fp, 0), Vector2i(2, 3))
	assert_eq(IsoMath.rotated_footprint(fp, 1), Vector2i(3, 2))
	assert_eq(IsoMath.rotated_footprint(fp, 2), Vector2i(2, 3))
	assert_eq(IsoMath.rotated_footprint(fp, 3), Vector2i(3, 2))
	assert_eq(IsoMath.rotated_footprint(fp, -1), Vector2i(3, 2))
