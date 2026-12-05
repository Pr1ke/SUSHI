class_name IsoMath
extends RefCounted
## Pure maths for the isometric camera and mouse-to-tile picking (ART §2).
##
## No Nodes and no engine state: everything here is a static function of its
## arguments, so the picking maths can be unit-tested headless across all four
## camera rotations (tests/view/test_iso_math.gd).
##
## Conventions:
## - 1 tile = 1 m. Tile (x, y) covers world X in [x, x + 1) and world Z in [y, y + 1).
## - Yaw rotates about +Y. Pitch is negative when looking down.
## - The camera is orthographic and keeps its height: `ortho_size` is the
##   vertical extent of the view in metres (Camera3D.KEEP_HEIGHT, the default).

## Pitch of the game camera in degrees (ART §2). Friendlier than true isometric.
const PITCH_DEG: float = -30.0
## Yaw of rotation step 0 in degrees (ART §2).
const BASE_YAW_DEG: float = 45.0
## Degrees per Q/E rotation step.
const STEP_DEG: float = 90.0


## Yaw in degrees for a rotation step. Any integer works; it wraps every 4 steps.
static func yaw_for_step(step: int) -> float:
	return BASE_YAW_DEG + STEP_DEG * float(posmod(step, 4))


## Orientation of a camera with the given yaw and pitch (degrees). The camera
## looks along -Z of the returned basis.
static func camera_basis(yaw_deg: float, pitch_deg: float) -> Basis:
	var yaw: Basis = Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var pitch: Basis = Basis(Vector3.RIGHT, deg_to_rad(pitch_deg))
	return yaw * pitch


## Transform of a camera that looks at `focus` from `distance` metres away.
static func camera_transform(focus: Vector3, yaw_deg: float, pitch_deg: float, distance: float) -> Transform3D:
	var basis: Basis = camera_basis(yaw_deg, pitch_deg)
	return Transform3D(basis, focus + basis.z * distance)


## Unit vector on the ground (y = 0) that points "right" on screen.
static func ground_right(yaw_deg: float) -> Vector3:
	return Basis(Vector3.UP, deg_to_rad(yaw_deg)) * Vector3.RIGHT


## Unit vector on the ground (y = 0) that points "up" on screen (away from the viewer).
static func ground_up(yaw_deg: float) -> Vector3:
	return Basis(Vector3.UP, deg_to_rad(yaw_deg)) * Vector3.FORWARD


## Start of the picking ray through `screen_pos` (pixels, origin top-left) for an
## orthographic camera. Matches Camera3D.project_ray_origin() up to a shift
## along the view direction, which doesn't change where the ray meets the ground.
static func ortho_ray_origin(screen_pos: Vector2, viewport_size: Vector2, cam_xform: Transform3D,
		ortho_size: float) -> Vector3:
	var vsize: float = ortho_size
	var hsize: float = ortho_size * viewport_size.x / viewport_size.y
	var uv: Vector2 = screen_pos / viewport_size
	var local: Vector3 = Vector3(uv.x * hsize - hsize * 0.5, (1.0 - uv.y) * vsize - vsize * 0.5, 0.0)
	return cam_xform * local


## Direction of every picking ray of an orthographic camera: its forward axis.
static func ortho_ray_direction(cam_xform: Transform3D) -> Vector3:
	return -cam_xform.basis.z.normalized()


## Where the line `origin + t * dir` meets the horizontal plane y = `ground_y`.
## Returns Vector3.INF when the line is parallel to the plane.
static func intersect_ground(origin: Vector3, dir: Vector3, ground_y: float = 0.0) -> Vector3:
	if absf(dir.y) < 1e-6:
		return Vector3.INF
	var t: float = (ground_y - origin.y) / dir.y
	return origin + dir * t


## Ground point under a screen position. Vector3.INF if there is none.
static func screen_to_ground(screen_pos: Vector2, viewport_size: Vector2, cam_xform: Transform3D,
		ortho_size: float, ground_y: float = 0.0) -> Vector3:
	var origin: Vector3 = ortho_ray_origin(screen_pos, viewport_size, cam_xform, ortho_size)
	return intersect_ground(origin, ortho_ray_direction(cam_xform), ground_y)


## Tile under a screen position. Check `is_finite()` on screen_to_ground() first
## if the camera might be level with the ground; the game camera never is.
static func screen_to_tile(screen_pos: Vector2, viewport_size: Vector2, cam_xform: Transform3D,
		ortho_size: float, ground_y: float = 0.0) -> Vector2i:
	return world_to_tile(screen_to_ground(screen_pos, viewport_size, cam_xform, ortho_size, ground_y))


## Tile that contains a world position (floors, so negative positions work too).
static func world_to_tile(world: Vector3) -> Vector2i:
	return Vector2i(floori(world.x), floori(world.z))


## World position of a tile's centre at height `y`.
static func tile_center(tile: Vector2i, y: float = 0.0) -> Vector3:
	return Vector3(float(tile.x) + 0.5, y, float(tile.y) + 0.5)


## Screen position (pixels) of a world point for an orthographic camera. The
## inverse of ortho_ray_origin(); used by tests and for anchoring UI to the world.
static func world_to_screen(world: Vector3, viewport_size: Vector2, cam_xform: Transform3D,
		ortho_size: float) -> Vector2:
	var local: Vector3 = cam_xform.affine_inverse() * world
	var vsize: float = ortho_size
	var hsize: float = ortho_size * viewport_size.x / viewport_size.y
	var uv: Vector2 = Vector2((local.x + hsize * 0.5) / hsize, 1.0 - (local.y + vsize * 0.5) / vsize)
	return uv * viewport_size


## How far the ground under the cursor moves when the cursor moves `delta_px`
## pixels, for an orthographic camera with the given size, yaw and pitch.
## Drag-panning moves the focus by the negative of this, so the ground stays
## pinned under the cursor.
static func screen_delta_to_ground(delta_px: Vector2, viewport_height: float, ortho_size: float,
		yaw_deg: float, pitch_deg: float) -> Vector3:
	var metres_per_px: float = ortho_size / viewport_height
	# A screen-vertical step covers more ground than a horizontal one: the
	# ground is tilted away from the viewer by the pitch.
	var foreshortening: float = absf(sin(deg_to_rad(pitch_deg)))
	var right: Vector3 = ground_right(yaw_deg) * (delta_px.x * metres_per_px)
	var up: Vector3 = ground_up(yaw_deg) * (-delta_px.y * metres_per_px / foreshortening)
	return right + up


## Footprint size after `rotation` quarter turns: odd turns swap width and depth.
static func rotated_footprint(size: Vector2i, rotation: int) -> Vector2i:
	if posmod(rotation, 2) == 1:
		return Vector2i(size.y, size.x)
	return size
