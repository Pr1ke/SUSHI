extends GutTest
## IsoCamera as a node: projection setup, zoom limits, zoom-to-cursor, the
## tweened Q/E rotation, and picking after a real rotation. Also checks that
## IsoMath's rays agree with the engine's own Camera3D rays.

const VIEWPORT: Vector2i = Vector2i(1600, 900)
const FOCUS_XZ: Vector2 = Vector2(40.5, 60.5)
const FOCUS_TILE: Vector2i = Vector2i(40, 60)

var _viewport: SubViewport = null


func before_each() -> void:
	# A SubViewport gives the camera a known size, even in a headless run.
	_viewport = SubViewport.new()
	_viewport.size = VIEWPORT
	add_child_autofree(_viewport)


func _make_camera() -> IsoCamera:
	var cam: IsoCamera = IsoCamera.new()
	_viewport.add_child(cam)
	cam.snap_to(FOCUS_XZ, 0, IsoCamera.DEFAULT_SIZE)
	return cam


func _target_xform(cam: IsoCamera) -> Transform3D:
	return IsoMath.camera_transform(cam.target_focus, IsoMath.yaw_for_step(cam.get_yaw_step()),
			IsoMath.PITCH_DEG, IsoCamera.DISTANCE)


func test_ready_sets_an_orthographic_camera_at_the_art_angles() -> void:
	var cam: IsoCamera = _make_camera()
	assert_eq(cam.projection, Camera3D.PROJECTION_ORTHOGONAL)
	assert_almost_eq(cam.size, 22.0, 1e-4)
	var forward: Vector3 = -cam.global_transform.basis.z
	assert_almost_eq(rad_to_deg(asin(-forward.y)), 30.0, 1e-3, "pitch is -30°")
	assert_almost_eq(rad_to_deg(atan2(-forward.x, -forward.z)), 45.0, 1e-3, "yaw is 45°")


func test_isomath_rays_match_the_engine_camera() -> void:
	var cam: IsoCamera = _make_camera()
	for step: int in 4:
		cam.snap_to(FOCUS_XZ, step, 17.0)
		for screen: Vector2 in [Vector2(0, 0), Vector2(800, 450), Vector2(1599, 899), Vector2(250, 700)]:
			var engine_hit: Vector3 = IsoMath.intersect_ground(cam.project_ray_origin(screen),
					cam.project_ray_normal(screen))
			var ours: Vector3 = IsoMath.screen_to_ground(screen, Vector2(VIEWPORT), cam.global_transform, cam.size)
			assert_almost_eq(ours, engine_hit, Vector3.ONE * 1e-3, "step %d at %s" % [step, screen])
			assert_almost_eq(IsoMath.world_to_screen(ours, Vector2(VIEWPORT), cam.global_transform, cam.size),
					cam.unproject_position(ours), Vector2.ONE * 1e-2)


func test_zoom_is_clamped_to_8_and_60() -> void:
	var cam: IsoCamera = _make_camera()
	cam.zoom_at(Vector2(VIEWPORT) * 0.5, 100.0)
	assert_almost_eq(cam.target_size, 60.0, 1e-4)
	cam.zoom_at(Vector2(VIEWPORT) * 0.5, 0.0001)
	assert_almost_eq(cam.target_size, 8.0, 1e-4)


func test_zoom_keeps_the_ground_under_the_cursor() -> void:
	var cam: IsoCamera = _make_camera()
	var cursor: Vector2 = Vector2(300, 200)
	var before: Vector3 = IsoMath.screen_to_ground(cursor, Vector2(VIEWPORT), _target_xform(cam), cam.target_size)
	cam.zoom_at(cursor, 0.6)
	var after: Vector3 = IsoMath.screen_to_ground(cursor, Vector2(VIEWPORT), _target_xform(cam), cam.target_size)
	assert_almost_eq(after, before, Vector3.ONE * 1e-3)


func test_zoom_eases_toward_the_target() -> void:
	var cam: IsoCamera = _make_camera()
	cam.zoom_at(Vector2(VIEWPORT) * 0.5, 2.0)
	assert_almost_eq(cam.size, 22.0, 1e-4, "nothing moves before a frame passes")
	await wait_seconds(1.0)
	assert_almost_eq(cam.size, 44.0, 0.05)


func test_rotate_steps_tween_through_all_four_angles() -> void:
	var cam: IsoCamera = _make_camera()
	var expected: Array[float] = [135.0, 225.0, 315.0, 45.0]
	for i: int in 4:
		cam.rotate_step(1)
		assert_eq(cam.get_yaw_step(), (i + 1) % 4)
		await wait_seconds(IsoCamera.ROTATE_SECONDS + 0.1)
		assert_almost_eq(fposmod(cam.yaw_deg, 360.0), expected[i], 1e-3)
	cam.rotate_step(-1)
	await wait_seconds(IsoCamera.ROTATE_SECONDS + 0.1)
	assert_eq(cam.get_yaw_step(), 3)
	assert_almost_eq(fposmod(cam.yaw_deg, 360.0), 315.0, 1e-3)


func test_rotation_is_smooth_not_instant() -> void:
	var cam: IsoCamera = _make_camera()
	cam.rotate_step(1)
	await wait_seconds(IsoCamera.ROTATE_SECONDS * 0.5)
	assert_between(cam.yaw_deg, 46.0, 134.0, "halfway through the tween")


func test_picking_returns_the_right_tile_after_rotating() -> void:
	var cam: IsoCamera = _make_camera()
	for i: int in 4:
		cam.rotate_step(-1)
		await wait_seconds(IsoCamera.ROTATE_SECONDS + 0.1)
		var centre: Vector3 = cam.screen_to_ground(Vector2(VIEWPORT) * 0.5)
		assert_eq(IsoMath.world_to_tile(centre), FOCUS_TILE, "centre after %d turns" % (i + 1))
		# A tile off to the side, located through the engine's own projection.
		var tile: Vector2i = FOCUS_TILE + Vector2i(3, -2)
		var screen: Vector2 = cam.unproject_position(IsoMath.tile_center(tile))
		assert_eq(IsoMath.world_to_tile(cam.screen_to_ground(screen)), tile, "side tile after %d turns" % (i + 1))


func test_pan_moves_against_the_drag_and_respects_bounds() -> void:
	var cam: IsoCamera = _make_camera()
	var before: Vector3 = cam.target_focus
	cam.pan_by_screen_delta(Vector2(100, 0))
	var moved: Vector3 = cam.target_focus - before
	assert_lt(moved.dot(IsoMath.ground_right(cam.yaw_deg)), 0.0, "dragging right moves the focus left")
	cam.bounds = Rect2(0, 0, 50, 70)
	cam.pan_by_screen_delta(Vector2(-100000, 0))
	assert_between(cam.target_focus.x, 0.0, 50.0)
	assert_between(cam.target_focus.z, 0.0, 70.0)


func test_zoom_steps_walk_the_discrete_levels() -> void:
	var cam: IsoCamera = _make_camera()
	var centre: Vector2 = Vector2(VIEWPORT) * 0.5
	cam.zoom_step_at(centre, 1)
	assert_almost_eq(cam.target_size, 28.0, 1e-4, "one level out from 22")
	cam.zoom_step_at(centre, -2)
	assert_almost_eq(cam.target_size, 17.0, 1e-4, "two levels in")
	cam.zoom_step_at(centre, -10)
	assert_almost_eq(cam.target_size, IsoCamera.MIN_SIZE, 1e-4, "stops at the closest level")
	cam.zoom_step_at(centre, 20)
	assert_almost_eq(cam.target_size, IsoCamera.MAX_SIZE, 1e-4, "stops at the farthest level")


func test_a_preset_size_between_levels_steps_to_its_neighbours() -> void:
	var cam: IsoCamera = _make_camera()
	cam.snap_to(FOCUS_XZ, 0, 40.0)
	assert_almost_eq(cam.target_size, 40.0, 1e-4, "snap_to keeps any size")
	cam.zoom_step_at(Vector2(VIEWPORT) * 0.5, -1)
	assert_almost_eq(cam.target_size, 36.0, 1e-4)
	cam.snap_to(FOCUS_XZ, 0, 40.0)
	cam.zoom_step_at(Vector2(VIEWPORT) * 0.5, 1)
	assert_almost_eq(cam.target_size, 46.0, 1e-4)


func test_zoom_steps_are_sorted_and_span_the_art_range() -> void:
	var steps: PackedFloat32Array = IsoCamera.ZOOM_STEPS
	assert_almost_eq(steps[0], IsoCamera.MIN_SIZE, 1e-4)
	assert_almost_eq(steps[steps.size() - 1], IsoCamera.MAX_SIZE, 1e-4)
	assert_true(steps.has(IsoCamera.DEFAULT_SIZE), "the default size is a level")
	for i: int in range(1, steps.size()):
		assert_gt(steps[i], steps[i - 1])
