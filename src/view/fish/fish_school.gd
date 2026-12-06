class_name FishSchool
extends MultiMeshInstance3D
## A school of fish in a round tank: boids (cohesion, alignment, separation,
## soft cylinder bounds) plus a circular current, drawn as one MultiMesh with the
## swim-cycle shader (ART §7, TECH §5). Visual only: the sim stores cohorts.
##
## Place it at the tank's pivot (bottom centre). M1-02's TankView drives
## `count`, `fish_scale` and `stress` from the cohort.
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

## Model name in assets/models (head toward −Z).
@export var model: String = "fish_salmon"
## One of STYLES.
@export var style: String = "cruise"
## Fish drawn (clamped to MAX_FISH).
@export_range(0, 40) var count: int = 14:
	set(value):
		count = clampi(value, 0, MAX_FISH)
		if is_node_ready():
			_rebuild()
## Swimmable radius inside the tank (m).
@export var radius: float = 0.68
## Swimmable height band above the pivot (m).
@export var y_min: float = 0.45
@export var y_max: float = 0.9
## Visual size multiplier (scale by average weight).
@export var fish_scale: float = 0.85
## 0..1: stressed fish swim slowly and desaturate (ART §7).
@export_range(0.0, 1.0) var stress: float = 0.0
## Seed for the starting positions, so screenshots repeat.
@export var seed_value: int = 1

var _pos: PackedVector3Array = PackedVector3Array()
var _vel: PackedVector3Array = PackedVector3Array()
var _phase: PackedFloat32Array = PackedFloat32Array()
var _size: PackedFloat32Array = PackedFloat32Array()
## Each fish's preferred distance from the tank centre, so a cruising school
## spreads round the whole tank instead of bunching on one side.
var _orbit: PackedFloat32Array = PackedFloat32Array()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	material_override = ToonMaterials.get_material(ToonMaterials.FISH)
	set_instance_shader_parameter(&"caustics", 1.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rebuild()


func _process(delta: float) -> void:
	simulate(minf(delta, 0.05))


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
	var speed: float = s_speed * lerpf(1.0, 0.35, stress)
	var mid_y: float = (y_min + y_max) * 0.5
	var band: float = (y_max - y_min) * 0.5 * s_depth_band
	for i: int in n:
		var p: Vector3 = _pos[i]
		var v: Vector3 = _vel[i]
		var center: Vector3 = Vector3.ZERO
		var heading: Vector3 = Vector3.ZERO
		var push: Vector3 = Vector3.ZERO
		var seen: int = 0
		for k: int in range(1, mini(NEIGHBOURS, n - 1) + 1):
			var j: int = (i + k * 3) % n
			if j == i:
				continue
			var q: Vector3 = _pos[j]
			var d: Vector3 = p - q
			var dist: float = d.length()
			center += q
			heading += _vel[j]
			seen += 1
			if dist < s_sep_dist and dist > 0.0001:
				push += d / (dist * dist)
		var steer: Vector3 = Vector3.ZERO
		if seen > 0:
			steer += (center / float(seen) - p) * s_cohesion
			steer += (heading / float(seen) - v) * s_alignment
		steer += push * s_separation * 0.05
		# Circular current around the tank centre.
		var radial: Vector3 = Vector3(p.x, 0.0, p.z)
		var r: float = radial.length()
		if r > 0.001:
			var tangent: Vector3 = Vector3(-p.z, 0.0, p.x) / r
			steer += tangent * s_current
			var orbit: float = s.get("orbit", 0.0)
			steer -= radial / r * (r - _orbit[i]) * orbit
		# Soft cylinder walls and depth band.
		if r > radius * 0.75:
			steer -= radial / maxf(r, 0.001) * (r - radius * 0.75) * 9.0
		var target_y: float = mid_y + sin(_phase[i] * 6.28 + float(i)) * band
		steer.y += (target_y - p.y) * 1.6
		v += steer * s_turn * dt
		var vl: float = v.length()
		var want: float = speed * lerpf(0.85, 1.15, fmod(_phase[i] * 7.0, 1.0))
		if vl > 0.0001:
			v = v / vl * lerpf(vl, want, clampf(dt * 2.0, 0.0, 1.0))
		v.y = clampf(v.y, -0.12, 0.12)
		p += v * dt
		# Hard clamp so no fish ever leaves the glass.
		var h: Vector2 = Vector2(p.x, p.z)
		if h.length() > radius:
			h = h.normalized() * radius
			p.x = h.x
			p.z = h.y
		p.y = clampf(p.y, y_min, y_max)
		_pos[i] = p
		_vel[i] = v
	_write()


func _rebuild() -> void:
	_rng.seed = seed_value
	var mesh: Mesh = ModelLibrary.mesh(model)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	multimesh = mm
	_pos.resize(count)
	_vel.resize(count)
	_phase.resize(count)
	_size.resize(count)
	_orbit.resize(count)
	for i: int in count:
		# Evenly spread round the tank, with a little jitter.
		var a: float = (float(i) + _rng.randf_range(-0.3, 0.3)) / float(maxi(count, 1)) * TAU
		var r: float = _rng.randf_range(0.2, radius)
		_pos[i] = Vector3(cos(a) * r, _rng.randf_range(y_min, y_max), sin(a) * r)
		_vel[i] = Vector3(-sin(a), 0.0, cos(a)) * 0.3
		_phase[i] = _rng.randf()
		_size[i] = _rng.randf_range(0.85, 1.1)
		_orbit[i] = lerpf(radius * 0.35, radius * 0.9, fmod(float(i) * 0.618, 1.0))
	_write()


func _write() -> void:
	var mm: MultiMesh = multimesh
	var speed_factor: float = lerpf(1.0, 0.3, stress)
	for i: int in _pos.size():
		var v: Vector3 = _vel[i]
		var b: Basis = Basis.IDENTITY
		if v.length() > 0.001:
			var flat: Vector3 = Vector3(v.x, v.y * 0.6, v.z).normalized()
			b = Basis.looking_at(flat, Vector3.UP)
		b = b.scaled(Vector3.ONE * fish_scale * _size[i])
		mm.set_instance_transform(i, Transform3D(b, _pos[i]))
		mm.set_instance_custom_data(i, Color(_phase[i], speed_factor, stress, 0.0))
