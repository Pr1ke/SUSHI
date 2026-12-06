class_name IsoCamera
extends Camera3D
## The game camera (ART §2): orthographic, pitch -30°, yaw 45° plus 90° steps.
##
## - Pan: `cam_pan_*` actions (WASD, arrow keys) and `cam_pan_drag` (middle mouse).
## - Zoom: `cam_zoom_in` / `cam_zoom_out` (mouse wheel), ortho size 8 to 60, toward the cursor.
## - Rotate: `cam_rotate_cw` (E) / `cam_rotate_ccw` (Q), tweened over 0.35 s.
##   "cw" means the camera orbits clockwise seen from above, so the world
##   appears to turn counter-clockwise on screen.
##
## Input only moves *targets*. `_process` eases the real focus and size toward
## them (exponential damping), so every motion is smooth. Use snap_to() to jump
## without easing, for example for screenshot presets.
## All the maths lives in IsoMath, which is unit-tested.

## Emitted when a rotation step starts. `yaw_step` is the new step, 0 to 3.
signal rotation_started(yaw_step: int)

## Smallest ortho size (close-up of a tank), ART §2.
const MIN_SIZE: float = 8.0
## Largest ortho size (district view), ART §2.
const MAX_SIZE: float = 60.0
## Ortho size at startup, ART §2.
const DEFAULT_SIZE: float = 22.0
## Seconds a 90° rotation takes, ART §2.
const ROTATE_SECONDS: float = 0.35
## Distance from the focus point back to the camera, along the view axis. Only
## affects clipping and shadows: an orthographic image doesn't change with it.
const DISTANCE: float = 80.0

## Keyboard pan speed, in screen heights per second.
@export var pan_speed: float = 0.9
## Ortho size factor per wheel notch.
@export var zoom_factor: float = 1.15
## Damping rate (1/s) for focus and zoom. Higher is snappier.
@export var damping: float = 14.0
## The focus point is clamped to this rectangle on the ground (world X, Z).
## An empty rectangle disables the clamp.
@export var bounds: Rect2 = Rect2()

## Current, eased focus point on the ground.
var focus: Vector3 = Vector3.ZERO
## Where the focus point is heading.
var target_focus: Vector3 = Vector3.ZERO
## Where the ortho size is heading. `size` itself is the current, eased value.
var target_size: float = DEFAULT_SIZE
## Current yaw in degrees. Tweened during a rotation; may grow past 360.
var yaw_deg: float = IsoMath.BASE_YAW_DEG

var _yaw_step: int = 0
var _rotate_tween: Tween = null
var _dragging: bool = false


func _ready() -> void:
	projection = Camera3D.PROJECTION_ORTHOGONAL
	keep_aspect = Camera3D.KEEP_HEIGHT
	near = 1.0
	far = DISTANCE * 3.0
	size = target_size
	_apply_transform()


## Jumps straight to a view without easing. `focus_xz` is a ground point
## (world X, Z), `step` the rotation step (wraps), `ortho_size` is clamped.
func snap_to(focus_xz: Vector2, step: int, ortho_size: float) -> void:
	if _rotate_tween != null:
		_rotate_tween.kill()
		_rotate_tween = null
	_yaw_step = posmod(step, 4)
	yaw_deg = IsoMath.yaw_for_step(_yaw_step)
	target_size = clampf(ortho_size, MIN_SIZE, MAX_SIZE)
	size = target_size
	target_focus = _clamp_to_bounds(Vector3(focus_xz.x, 0.0, focus_xz.y))
	focus = target_focus
	_apply_transform()


## The rotation step the camera is at or heading to, 0 to 3.
func get_yaw_step() -> int:
	return _yaw_step


## Starts a tweened 90° rotation. `direction` +1 is counter-clockwise seen from
## above (Q), -1 is clockwise (E). Presses during a tween chain smoothly.
func rotate_step(direction: int) -> void:
	var turns: int = signi(direction)
	if turns == 0:
		return
	_yaw_step = posmod(_yaw_step + turns, 4)
	# Tween to the nearest equivalent angle in the pressed direction, so the
	# camera never spins the long way round.
	var target: float = IsoMath.yaw_for_step(_yaw_step)
	while target - yaw_deg > 180.0:
		target -= 360.0
	while target - yaw_deg < -180.0:
		target += 360.0
	if _rotate_tween != null:
		_rotate_tween.kill()
	_rotate_tween = create_tween()
	_rotate_tween.tween_property(self, "yaw_deg", target, ROTATE_SECONDS) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	rotation_started.emit(_yaw_step)


## Zooms by `factor` (above 1 zooms out) keeping the ground point under
## `screen_pos` fixed on screen.
func zoom_at(screen_pos: Vector2, factor: float) -> void:
	var old_size: float = target_size
	var new_size: float = clampf(old_size * factor, MIN_SIZE, MAX_SIZE)
	if is_equal_approx(new_size, old_size):
		return
	var viewport_size: Vector2 = _viewport_size()
	var target_xform: Transform3D = IsoMath.camera_transform(
			target_focus, IsoMath.yaw_for_step(_yaw_step), IsoMath.PITCH_DEG, DISTANCE)
	var anchor: Vector3 = IsoMath.screen_to_ground(screen_pos, viewport_size, target_xform, old_size)
	target_size = new_size
	if anchor.is_finite():
		# In an orthographic view the anchor's offset from the focus scales
		# linearly with the size, so this keeps the anchor under the cursor.
		target_focus = _clamp_to_bounds(anchor + (target_focus - anchor) * (new_size / old_size))


## Moves the view as if the ground were dragged by `delta_px` screen pixels.
func pan_by_screen_delta(delta_px: Vector2) -> void:
	var ground: Vector3 = IsoMath.screen_delta_to_ground(
			delta_px, _viewport_size().y, target_size, yaw_deg, IsoMath.PITCH_DEG)
	target_focus = _clamp_to_bounds(target_focus - ground)


## Ground point under a screen position for the camera as currently drawn.
## Vector3.INF if there is none.
func screen_to_ground(screen_pos: Vector2, ground_y: float = 0.0) -> Vector3:
	return IsoMath.screen_to_ground(screen_pos, _viewport_size(), global_transform, size, ground_y)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cam_rotate_ccw"):
		rotate_step(1)
	elif event.is_action_pressed("cam_rotate_cw"):
		rotate_step(-1)
	elif event.is_action_pressed("cam_zoom_in"):
		zoom_at(_event_position(event), 1.0 / _wheel_factor(event))
	elif event.is_action_pressed("cam_zoom_out"):
		zoom_at(_event_position(event), _wheel_factor(event))
	elif event.is_action_pressed("cam_pan_drag"):
		_dragging = true
	elif event.is_action_released("cam_pan_drag"):
		_dragging = false
	elif _dragging and event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		pan_by_screen_delta(motion.relative)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var dir: Vector2 = Vector2.ZERO
	if not _text_field_focused():
		dir = Input.get_vector("cam_pan_left", "cam_pan_right", "cam_pan_up", "cam_pan_down")
	if dir != Vector2.ZERO:
		# Pan in screen space: the view moves at the same on-screen speed in
		# every direction. Moving the view right means dragging the ground left.
		var step_px: Vector2 = dir * pan_speed * _viewport_size().y * delta
		pan_by_screen_delta(-step_px)
	var t: float = 1.0 - exp(-damping * delta)
	focus = focus.lerp(target_focus, t)
	# Ease the zoom in log space so it feels even at every size.
	size = exp(lerpf(log(size), log(target_size), t))
	_apply_transform()


# True while a text field (the debug console, later a rename box) has the
# keyboard: WASD and the arrows type there instead of panning.
func _text_field_focused() -> bool:
	if not is_inside_tree():
		return false
	var owner_control: Control = get_tree().root.gui_get_focus_owner()
	return owner_control is LineEdit or owner_control is TextEdit


func _apply_transform() -> void:
	global_transform = IsoMath.camera_transform(focus, yaw_deg, IsoMath.PITCH_DEG, DISTANCE)


func _clamp_to_bounds(point: Vector3) -> Vector3:
	if bounds.size == Vector2.ZERO:
		return point
	return Vector3(clampf(point.x, bounds.position.x, bounds.end.x), point.y,
			clampf(point.z, bounds.position.y, bounds.end.y))


func _viewport_size() -> Vector2:
	return get_viewport().get_visible_rect().size


func _event_position(event: InputEvent) -> Vector2:
	if event is InputEventMouse:
		return (event as InputEventMouse).position
	return _viewport_size() * 0.5


func _wheel_factor(event: InputEvent) -> float:
	# Precise touchpads send fractional wheel steps in `factor`; 0 means "not set".
	var notches: float = 1.0
	if event is InputEventMouseButton:
		var f: float = (event as InputEventMouseButton).factor
		if f > 0.0:
			notches = f
	return pow(zoom_factor, notches)
