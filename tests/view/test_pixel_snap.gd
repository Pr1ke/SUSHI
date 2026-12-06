extends GutTest
## PixelSnap: the camera lands on the texel grid, static points keep their
## internal pixel while the camera pans, and the image offset puts them back
## where the unsnapped camera would draw them (within one screen pixel).

const VIEWPORT: Vector2i = Vector2i(642, 362)
const ORTHO: float = 10.4
const SCALE: int = 3


func _cam(focus: Vector3, yaw_step: int = 0) -> Transform3D:
	return IsoMath.camera_transform(focus, IsoMath.yaw_for_step(yaw_step), IsoMath.PITCH_DEG, 30.0)


## Internal-pixel position (x right, y down, origin top-left) of a world point.
func _project(xform: Transform3D, texel: float, p: Vector3) -> Vector2:
	var d: Vector3 = p - xform.origin
	var x: float = d.dot(xform.basis.x.normalized()) / texel + float(VIEWPORT.x) * 0.5
	var y: float = float(VIEWPORT.y) * 0.5 - d.dot(xform.basis.y.normalized()) / texel
	return Vector2(x, y)


func test_texel_size_is_height_over_pixels() -> void:
	assert_almost_eq(PixelSnap.texel_size(9.0, Vector2i(640, 360)), 0.025, 1e-6)
	assert_almost_eq(PixelSnap.texel_size(16.0, Vector2i(640, 360), false), 0.025, 1e-6)


func test_snapped_camera_has_no_remainder() -> void:
	var texel: float = PixelSnap.texel_size(ORTHO, VIEWPORT)
	for i: int in 20:
		var xf: Transform3D = _cam(Vector3(1.37 * float(i), 0.0, -0.61 * float(i)), i % 4)
		var r: Vector2 = PixelSnap.remainder(xf, texel, VIEWPORT)
		assert_between(r.x, -0.5, 0.5)
		assert_between(r.y, -0.5, 0.5)
		var s: Transform3D = PixelSnap.snapped(xf, texel, VIEWPORT)
		assert_almost_eq(PixelSnap.remainder(s, texel, VIEWPORT), Vector2.ZERO, Vector2.ONE * 1e-3)
		assert_almost_eq(s.basis.z, xf.basis.z, Vector3.ONE * 1e-6, "snapping never rotates")


func test_static_point_keeps_its_pixel_phase_while_panning() -> void:
	# The fractional part of a point's internal pixel position is the same for
	# every snapped camera position: the scene never shimmers.
	var texel: float = PixelSnap.texel_size(ORTHO, VIEWPORT)
	var p: Vector3 = Vector3(2.31, 0.4, -1.77)
	var first: Vector2 = Vector2.INF
	for i: int in 30:
		var xf: Transform3D = PixelSnap.snapped(_cam(Vector3(0.013 * float(i), 0.0, 0.007 * float(i))), texel, VIEWPORT)
		var q: Vector2 = _project(xf, texel, p)
		var phase: Vector2 = Vector2(q.x - floorf(q.x), q.y - floorf(q.y))
		if first == Vector2.INF:
			first = phase
		assert_almost_eq(phase, first, Vector2.ONE * 1e-3)


func test_image_offset_restores_the_unsnapped_position() -> void:
	var texel: float = PixelSnap.texel_size(ORTHO, VIEWPORT)
	var p: Vector3 = Vector3(-0.8, 0.2, 1.1)
	for i: int in 25:
		var xf: Transform3D = _cam(Vector3(0.0171 * float(i), 0.0, -0.0093 * float(i)))
		var want: Vector2 = _project(xf, texel, p) * float(SCALE)
		var r: Vector2 = PixelSnap.remainder(xf, texel, VIEWPORT)
		var got: Vector2 = _project(PixelSnap.snapped(xf, texel, VIEWPORT), texel, p) * float(SCALE) \
				+ PixelSnap.image_offset(r, SCALE)
		assert_almost_eq(got, want, Vector2.ONE * 0.51, "within half a screen pixel")


func test_pixel_edges_land_on_the_grid() -> void:
	# The shader grid: pixel centres sit at k + 0.5 in world-anchored
	# view-plane pixel coordinates, for odd and even viewport sizes.
	for vp: Vector2i in [Vector2i(642, 362), Vector2i(481, 271)]:
		var texel: float = PixelSnap.texel_size(ORTHO, vp)
		var xf: Transform3D = PixelSnap.snapped(_cam(Vector3(3.3, 0.0, 1.7)), texel, vp)
		var left: float = xf.origin.dot(xf.basis.x.normalized()) / texel - float(vp.x) * 0.5
		var bottom: float = xf.origin.dot(xf.basis.y.normalized()) / texel - float(vp.y) * 0.5
		assert_almost_eq(left - roundf(left), 0.0, 1e-3)
		assert_almost_eq(bottom - roundf(bottom), 0.0, 1e-3)
