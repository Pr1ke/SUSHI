class_name FishSchool
extends MultiMeshInstance3D
## A school of fish in a round tank: boids (cohesion, alignment, separation,
## soft cylinder bounds) plus a circular current, drawn as one MultiMesh with the
## swim-cycle shader (ART §7, TECH §5). Visual only: the sim stores cohorts.
##
## Place it at the tank's pivot (bottom centre). TankView (M1-02) drives
## `count`, `fish_scale`, `stress` and `frenzy` from the cohort and calls
## [method simulate] itself (`auto_process = false`), so one view can spread
## the boids work of many tanks over frames.
##
##     var school := FishSchool.new()
##     school.model = "fish_salmon"
##     school.style = "cruise"
##     tank.add_child(school)

## Visual school styles (ART §7: salmon cruise, mackerel school tightly, octopus creep).
const STYLES: Dictionary = {
	"cruise": {"speed": 0.42, "current": 0.7, "cohesion": 0.12, "alignment": 0.7, "separation": 1.6,
		"sep_dist": 0.26, "turn": 2.2, "depth_band": 0.6, "orbit": 1.4},
	"tight": {"speed": 0.55, "current": 0.5, "cohesion": 1.4, "alignment": 1.6, "separation": 1.2,
		"sep_dist": 0.14, "turn": 3.5, "depth_band": 0.35, "orbit": 0.3},
	"creep": {"speed": 0.08, "current": 0.0, "cohesion": 0.0, "alignment": 0.0, "separation": 0.8,
		"sep_dist": 0.3, "turn": 0.8, "depth_band": 0.1, "orbit": 0.0},
}
## Most fish drawn per school (TECH §5).
const MAX_FISH: int = 40
## Neighbours each fish looks at per step (keeps the cost O(n)).
const NEIGHBOURS: int = 7
## Floats per instance in the MultiMesh buffer: a 3 × 4 transform plus custom data.
const STRIDE: int = 16
## Speed multiplier at full frenzy (fish dash to the pellets).
const FRENZY_SPEED: float = 2.2

## Model name in assets/models (head toward −Z).
@export var model: String = "fish_salmon"
## One of STYLES.
@export var style: String = "cruise"
## Fish drawn (clamped to MAX_FISH). Changing it keeps the fish already
## swimming and adds or drops fish at the end, so a loss never resets the school.
@export_range(0, 40) var count: int = 14:
	set(value):
		count = clampi(value, 0, MAX_FISH)
		if is_node_ready():
			_resize()
## Swimmable radius inside the tank (m).
@export var radius: float = 0.68
## Swimmable height band above the pivot (m).
@export var y_min: float = 0.45
@export var y_max: float = 0.9
## Visual size multiplier (scale by average weight).
@export var fish_scale: float = 0.85
## 0..1: stressed fish swim slowly and desaturate (ART §7).
@export_range(0.0, 1.0) var stress: float = 0.0
## 0..1: feeding frenzy. Fish rise to [member feed_point] and dart about.
@export_range(0.0, 1.0) var frenzy: float = 0.0
## Where pellets land, in the school's space (only its x and z are used).
@export var feed_point: Vector3 = Vector3(0.4, 0.0, 0.25)
## Seed for the starting positions, so screenshots repeat.
@export var seed_value: int = 1
## True: the school moves itself every frame. False: the owner calls
## [method simulate] (TankView does, under a frame budget).
@export var auto_process: bool = true

var _pos: PackedVector3Array = PackedVector3Array()
var _vel: PackedVector3Array = PackedVector3Array()
var _phase: PackedFloat32Array = PackedFloat32Array()
var _size: PackedFloat32Array = PackedFloat32Array()
## Each fish's preferred distance from the tank centre, so a cruising school
## spreads round the whole tank instead of bunching on one side.
var _orbit: PackedFloat32Array = PackedFloat32Array()
var _buffer: PackedFloat32Array = PackedFloat32Array()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _built: bool = false


func _ready() -> void:
	material_override = ToonMaterials.get_material(ToonMaterials.FISH)
	set_instance_shader_parameter(&"caustics", 1.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rebuild()


func _process(delta: float) -> void:
	if auto_process:
		simulate(minf(delta, 0.05))


## Number of fish currently drawn.
func fish_drawn() -> int:
	return _pos.size()


## Position of fish [param i] in the school's space (tests).
func fish_position(i: int) -> Vector3:
	return _pos[i]


## The transform last written for fish [param i], read back from the CPU copy
## of the MultiMesh buffer (tests; a headless renderer keeps no buffer).
func written_transform(i: int) -> Transform3D:
	var o: int = i * STRIDE
	var b: PackedFloat32Array = _buffer
	return Transform3D(Vector3(b[o], b[o + 4], b[o + 8]), Vector3(b[o + 1], b[o + 5], b[o + 9]),
			Vector3(b[o + 2], b[o + 6], b[o + 10]), Vector3(b[o + 3], b[o + 7], b[o + 11]))


## Advances the boids by `dt` seconds and updates the MultiMesh. Call it
## repeatedly with a fixed dt to pre-warm a school before a screenshot.
func simulate(dt: float) -> void:
	var n: int = _pos.size()
	if n == 0 or multimesh == null:
		return
	var s: Dictionary = STYLES.get(style, STYLES["cruise"])
	# Typed copies of the style numbers (reading a Variant into float() is an unsafe call).
	var s_speed: float = s["speed"]
	var s_depth_band: float = s["depth_band"]
	var s_sep_dist: float = s["sep_dist"]
	var s_cohesion: float = s["cohesion"]
	var s_alignment: float = s["alignment"]
	var s_separation: float = s["separation"]
	var s_current: float = s["current"]
	var s_turn: float = s["turn"]
	var s_orbit: float = s["orbit"]
	var speed: float = s_speed * lerpf(1.0, 0.35, stress) * lerpf(1.0, FRENZY_SPEED, frenzy)
	var mid_y: float = (y_min + y_max) * 0.5
	var band: float = (y_max - y_min) * 0.5 * s_depth_band
	var feed_xz: Vector3 = Vector3(feed_point.x, 0.0, feed_point.z)
	var wall: float = radius * 0.75
	var sep_sq: float = s_sep_dist * s_sep_dist
	var k_max: int = mini(NEIGHBOURS, n - 1)
	var blend: float = clampf(dt * 2.0, 0.0, 1.0)
	var climb: float = 0.12 + frenzy * 0.2
	for i: int in n:
		var p: Vector3 = _pos[i]
		var v: Vector3 = _vel[i]
		var center: Vector3 = Vector3.ZERO
		var heading: Vector3 = Vector3.ZERO
		var push: Vector3 = Vector3.ZERO
		var seen: int = 0
		for k: int in range(1, k_max + 1):
			var j: int = (i + k * 3) % n
			if j == i:
				continue
			var q: Vector3 = _pos[j]
			var d: Vector3 = p - q
			var dist_sq: float = d.length_squared()
			center += q
			heading += _vel[j]
			seen += 1
			if dist_sq < sep_sq and dist_sq > 0.00000001:
				push += d / dist_sq
		var steer: Vector3 = push * (s_separation * 0.05)
		if seen > 0:
			var inv: float = 1.0 / float(seen)
			steer += (center * inv - p) * s_cohesion + (heading * inv - v) * s_alignment
		# Circular current around the tank centre, each fish drawn to its orbit.
		var r: float = sqrt(p.x * p.x + p.z * p.z)
		if r > 0.001:
			var inv_r: float = 1.0 / r
			var pull: float = (r - _orbit[i]) * s_orbit
			steer.x += (-p.z * s_current - p.x * pull) * inv_r
			steer.z += (p.x * s_current - p.z * pull) * inv_r
			# Soft cylinder walls.
			if r > wall:
				var w: float = (r - wall) * 9.0 * inv_r
				steer.x -= p.x * w
				steer.z -= p.z * w
		var target_y: float = mid_y + sin(_phase[i] * 6.28 + float(i)) * band
		if frenzy > 0.0:
			# Feeding: rise to the surface and crowd the spot where pellets land.
			target_y = lerpf(target_y, y_max, frenzy)
			steer.x += (feed_xz.x - p.x) * frenzy * 4.0
			steer.z += (feed_xz.z - p.z) * frenzy * 4.0
		steer.y += (target_y - p.y) * 1.6
		v += steer * (s_turn * dt)
		var vl: float = v.length()
		var want: float = speed * lerpf(0.85, 1.15, fmod(_phase[i] * 7.0, 1.0))
		if vl > 0.0001:
			# Ease toward the wanted speed, never far above it (steering alone
			# must not make a slow, stressed school fast).
			v *= minf(lerpf(vl, want, blend), want * 1.4) / vl
		v.y = clampf(v.y, -climb, climb)
		p += v * dt
		# Hard clamp so no fish ever leaves the glass.
		var hr: float = sqrt(p.x * p.x + p.z * p.z)
		if hr > radius:
			p.x *= radius / hr
			p.z *= radius / hr
		p.y = clampf(p.y, y_min, y_max)
		_pos[i] = p
		_vel[i] = v
	_write()


func _rebuild() -> void:
	_rng.seed = seed_value
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = ModelLibrary.mesh(model)
	multimesh = mm
	_pos.resize(0)
	_vel.resize(0)
	_phase.resize(0)
	_size.resize(0)
	_orbit.resize(0)
	_built = true
	_resize()


## Matches the fish arrays to [member count]: new fish are appended (spread round
## the tank, seeded), dropped fish come off the end.
func _resize() -> void:
	if not _built:
		return
	var old: int = _pos.size()
	_pos.resize(count)
	_vel.resize(count)
	_phase.resize(count)
	_size.resize(count)
	_orbit.resize(count)
	for i: int in range(old, count):
		# Evenly spread round the tank, with a little jitter.
		var a: float = (float(i) + _rng.randf_range(-0.3, 0.3)) / float(maxi(count, 1)) * TAU
		var r: float = _rng.randf_range(0.2, radius)
		_pos[i] = Vector3(cos(a) * r, _rng.randf_range(y_min, y_max), sin(a) * r)
		_vel[i] = Vector3(-sin(a), 0.0, cos(a)) * 0.3
		_phase[i] = _rng.randf()
		_size[i] = _rng.randf_range(0.85, 1.1)
		_orbit[i] = lerpf(radius * 0.35, radius * 0.9, fmod(float(i) * 0.618, 1.0))
	multimesh.instance_count = count
	_buffer.resize(count * STRIDE)
	_write()


## Writes every fish into the MultiMesh in one buffer upload (much cheaper than
## one set_instance_transform call per fish).
func _write() -> void:
	var n: int = _pos.size()
	if n == 0:
		return
	var speed_factor: float = lerpf(1.0, 0.3, stress) * lerpf(1.0, 1.6, frenzy)
	for i: int in n:
		var v: Vector3 = _vel[i]
		var p: Vector3 = _pos[i]
		var sc: float = fish_scale * _size[i]
		# Basis.looking_at(heading, UP), scaled, written out by hand: the
		# columns are x = right, y = up, z = −heading (heads face −Z).
		var fy: float = v.y * 0.6
		var fl: float = sqrt(v.x * v.x + fy * fy + v.z * v.z)
		var zx: float = 0.0
		var zy: float = 0.0
		var zz: float = 1.0
		if fl > 0.001:
			zx = -v.x / fl
			zy = -fy / fl
			zz = -v.z / fl
		# right = UP × z = (zz, 0, −zx), normalised.
		var rl: float = sqrt(zz * zz + zx * zx)
		var xx: float = 1.0
		var xz: float = 0.0
		if rl > 0.0001:
			xx = zz / rl
			xz = -zx / rl
		# up = z × right.
		var yx: float = zy * xz
		var yy: float = zz * xx - zx * xz
		var yz: float = -zy * xx
		# The buffer is row-major 3 × 4 (basis rows plus origin), then custom data.
		var o: int = i * STRIDE
		_buffer[o] = xx * sc
		_buffer[o + 1] = yx * sc
		_buffer[o + 2] = zx * sc
		_buffer[o + 3] = p.x
		_buffer[o + 4] = 0.0
		_buffer[o + 5] = yy * sc
		_buffer[o + 6] = zy * sc
		_buffer[o + 7] = p.y
		_buffer[o + 8] = xz * sc
		_buffer[o + 9] = yz * sc
		_buffer[o + 10] = zz * sc
		_buffer[o + 11] = p.z
		_buffer[o + 12] = _phase[i]
		_buffer[o + 13] = speed_factor
		_buffer[o + 14] = stress
		_buffer[o + 15] = 0.0
	multimesh.buffer = _buffer
