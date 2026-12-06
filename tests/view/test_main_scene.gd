extends GutTest
## The main scene's pixel wiring (ART §4a, M0-10): WorldView renders inside a
## PixelViewport at scale 3 with pixel mode on, the UI layer stays outside at
## full resolution, and mouse picking lands on the tile that is drawn under
## the pointer even though the camera is snapped to the texel grid.

const MAIN_SCENE: String = "res://src/app/main.tscn"
## Stand-in window size (a headless run's real window is tiny).
const WINDOW: Vector2i = Vector2i(1600, 900)

var _main: Node = null


func before_each() -> void:
	var window: SubViewport = SubViewport.new()
	window.size = WINDOW
	add_child_autofree(window)
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	window.add_child(_main)
	await wait_process_frames(2)


func after_all() -> void:
	# The scene switched the shared materials to pixel mode; leave them smooth.
	PixelDetail.enable(false)


func _pixel_view() -> PixelViewport:
	return _main.get_node(^"PixelViewport") as PixelViewport


func _world_view() -> WorldView:
	return _main.get_node(^"PixelViewport/SubViewport/WorldView") as WorldView


func test_world_renders_inside_a_pixel_viewport_at_scale_3() -> void:
	var pv: PixelViewport = _pixel_view()
	assert_eq(pv.pixel_scale, 3)
	var expected: Vector2i = Vector2i(534, 300) + Vector2i(4, 4)
	assert_eq(pv.internal_size(), expected, "a third of the window plus the margins")
	assert_eq(pv.sub_viewport.size, expected)
	assert_eq(_world_view().get_viewport(), pv.sub_viewport, "WorldView is in the SubViewport")
	assert_eq(pv.sub_viewport.get_camera_3d(), _world_view().camera)


func test_pixel_mode_is_on_and_the_ui_stays_full_resolution() -> void:
	assert_true(_world_view().post_fx.pixel_mode, "1 px outlines")
	var toon: ShaderMaterial = ToonMaterials.get_material(ToonMaterials.TOON) as ShaderMaterial
	var detail: float = toon.get_shader_parameter(&"pixel_detail")
	assert_eq(detail, 1.0, "pixel texture detail")
	assert_eq(_pixel_view().sub_viewport.msaa_3d, Viewport.MSAA_DISABLED)
	var ui: CanvasLayer = _main.get_node(^"UI") as CanvasLayer
	assert_not_null(ui)
	assert_eq(ui.get_viewport(), _main.get_viewport(), "UI draws in the window, not the pixel layer")


func test_pixel_scale_1_turns_the_pixel_look_off() -> void:
	_main.call(&"set_pixel_scale", 1)
	assert_false(_world_view().post_fx.pixel_mode)
	var toon: ShaderMaterial = ToonMaterials.get_material(ToonMaterials.TOON) as ShaderMaterial
	var detail: float = toon.get_shader_parameter(&"pixel_detail")
	assert_eq(detail, 0.0)


func test_light_rig_follows_the_sim_clock() -> void:
	var clock: GameClock = SimDriver.world.clock
	assert_almost_eq(_world_view().rig.hour, float(clock.minute_of_day_whole()) / 60.0, 1e-4)


func test_picking_lands_on_the_tile_drawn_under_the_pointer() -> void:
	var pv: PixelViewport = _pixel_view()
	var cam: IsoCamera = _world_view().camera
	# A focus off the texel grid, so the snap and the image offset are not zero.
	cam.snap_to(Vector2(52.37, 121.81), 1, 22.0)
	await wait_process_frames(2)
	var vp: Vector2 = Vector2(pv.sub_viewport.size)
	# What IsoCamera holds during the frame, and what the PixelViewport drew with.
	var unsnapped: Transform3D = IsoMath.camera_transform(cam.focus, cam.yaw_deg, IsoMath.PITCH_DEG,
			IsoCamera.DISTANCE)
	var drawn: Transform3D = cam.global_transform
	assert_false(drawn.is_equal_approx(unsnapped), "the camera was snapped")
	for tile: Vector2i in [Vector2i(52, 121), Vector2i(48, 118), Vector2i(57, 125), Vector2i(50, 126)]:
		# Points 0.2 m inside each corner of the tile, where a one-pixel error
		# would pick the neighbour.
		for corner: Vector2 in [Vector2(0.2, 0.2), Vector2(0.8, 0.2), Vector2(0.8, 0.8), Vector2(0.2, 0.8)]:
			var p: Vector3 = Vector3(float(tile.x) + corner.x, 0.0, float(tile.y) + corner.y)
			# The window pixel where the upscaled, shifted image shows `p`.
			var screen: Vector2 = pv.internal_to_screen(IsoMath.world_to_screen(p, vp, drawn, cam.size))
			var ground: Vector3 = IsoMath.screen_to_ground(pv.screen_to_pick(screen), vp, unsnapped, cam.size)
			assert_eq(IsoMath.world_to_tile(ground), tile, "tile %s near corner %s" % [tile, corner])
