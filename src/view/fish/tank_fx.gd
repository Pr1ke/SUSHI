class_name TankFx
extends Node3D
## Pixel-art tank effects (ART §4a, §7, §8) for every tank of one map: splash
## droplets, feed pellets, bubbles and harvest sparkles. TanksView owns one and
## TankView calls the burst functions on sim events.
##
## Each sprite is one MultiMesh instance drawn by `pixel_particle.gdshader`:
## a 1 to 7 pixel shape from a tiny procedural atlas, on palette colours,
## snapped to the pixel grid, faded with a dither, never a soft blend. Two
## layers keep the water in the right place: bubbles draw before the tank
## water (so it tints them), droplets, pellets and sparkles after the glass.
## The motion is simple CPU physics on a few hundred sprites at most, updated
## only while sprites are alive; an idle TankFx costs nothing. Its owner calls
## [method advance] every frame (TanksView does).
##
##     fx.splash(Vector3(43.5, 1.0, 117.5), 10, 1.0, rng)
##     fx.bubbles(Vector3(43.5, 0.4, 117.5), 6, 0.5, 1.0, rng)

## Sprite shapes (atlas cells).
enum Shape { DOT, DROP, DROP_TALL, BUBBLE, BUBBLE_SMALL, SPARK_PLUS, SPARK_STAR, PELLET }
## How a sprite moves.
enum Motion { BALLISTIC, RISE, TWINKLE }

## Atlas: one 7 × 7 mask per Shape, row by row. "#" takes the sprite colour,
## "o" the highlight (sea_foam), "." is empty.
const ATLAS: Array[String] = [
	"......." + "......." + "......." + "...#..." + "......." + "......." + ".......",
	"......." + "......." + "......." + "...o#.." + "...##.." + "......." + ".......",
	"......." + "......." + "...o..." + "...#..." + "......." + "......." + ".......",
	"......." + "......." + "..##..." + ".#o.#.." + ".#..#.." + "..##..." + ".......",
	"......." + "......." + "......." + "...o#.." + "...##.." + "......." + ".......",
	"......." + "...#..." + "...#..." + ".##o##." + "...#..." + "...#..." + ".......",
	"...#..." + "...#..." + "...o..." + "##ooo##" + "...o..." + "...#..." + "...#...",
	"......." + "......." + "......." + "...##.." + "......." + "......." + ".......",
]
## Droplet shapes of a splash, in turn.
const SPLASH_SHAPES: Array[int] = [Shape.DROP, Shape.DOT, Shape.DROP_TALL]
## Sparkle frames: star, plus, dot, plus.
const TWINKLE_SHAPES: Array[int] = [Shape.SPARK_STAR, Shape.SPARK_PLUS, Shape.DOT, Shape.SPARK_PLUS]
## Texels per atlas cell edge.
const CELL_PX: int = 7
## Most sprites alive per layer; bursts past it are dropped.
const MAX_SPRITES: int = 1024
## Downward acceleration of droplets and pellets (m/s²): a little floaty.
const GRAVITY: float = 7.0
## Sideways wobble of rising bubbles (m).
const WOBBLE: float = 0.03
## Floats per instance: a 3 × 4 transform, a colour, custom data.
const STRIDE: int = 20
## The sprite shader.
const SHADER_PATH: String = "res://assets/shaders/pixel_particle.gdshader"

static var _atlas_tex: ImageTexture = null

var _inside: _Layer = null
var _above: _Layer = null
var _water_mat: ShaderMaterial = null


## One MultiMesh of sprites and their motion state.
class _Layer:
	var node: MultiMeshInstance3D = null
	var mat: ShaderMaterial = null
	var pos: PackedVector3Array = PackedVector3Array()
	var vel: PackedVector3Array = PackedVector3Array()
	var age: PackedFloat32Array = PackedFloat32Array()
	var life: PackedFloat32Array = PackedFloat32Array()
	var stop_y: PackedFloat32Array = PackedFloat32Array()
	var phase: PackedFloat32Array = PackedFloat32Array()
	var shape: PackedInt32Array = PackedInt32Array()
	var motion: PackedInt32Array = PackedInt32Array()
	var color: PackedColorArray = PackedColorArray()
	var lit: PackedFloat32Array = PackedFloat32Array()
	var buffer: PackedFloat32Array = PackedFloat32Array()

	func size() -> int:
		return pos.size()

	func add(p: Vector3, v: Vector3, delay: float, p_life: float, p_stop: float, p_phase: float,
			p_shape: int, p_motion: int, c: Color, p_lit: float) -> void:
		if pos.size() >= MAX_SPRITES:
			return
		pos.append(p)
		vel.append(v)
		age.append(-delay)
		life.append(p_life)
		stop_y.append(p_stop)
		phase.append(p_phase)
		shape.append(p_shape)
		motion.append(p_motion)
		color.append(c)
		lit.append(p_lit)

	func remove(i: int) -> void:
		var last: int = pos.size() - 1
		if i != last:
			pos[i] = pos[last]
			vel[i] = vel[last]
			age[i] = age[last]
			life[i] = life[last]
			stop_y[i] = stop_y[last]
			phase[i] = phase[last]
			shape[i] = shape[last]
			motion[i] = motion[last]
			color[i] = color[last]
			lit[i] = lit[last]
		pos.resize(last)
		vel.resize(last)
		age.resize(last)
		life.resize(last)
		stop_y.resize(last)
		phase.resize(last)
		shape.resize(last)
		motion.resize(last)
		color.resize(last)
		lit.resize(last)


func _init() -> void:
	_inside = _make_layer("Inside", -1)
	_above = _make_layer("Above", 2)


## Sprites alive (both layers), including delayed ones not yet shown.
func sprite_count() -> int:
	return _inside.size() + _above.size()


## Sprites alive in the layer drawn under the water (bubbles).
func inside_count() -> int:
	return _inside.size()


## Water droplets flung up from [param at] (a point on the water surface):
## [param n] droplets, [param power] scales their height. They fall back and
## vanish at the surface.
func splash(at: Vector3, n: int, power: float, rng: RandomNumberGenerator, spread: float = 0.12,
		delay: float = 0.0) -> void:
	var foam: Color = Palette.color("sea_foam")
	var shallow: Color = Palette.color("sea_shallow")
	for i: int in n:
		var a: float = rng.randf() * TAU
		var r: float = rng.randf() * spread
		var out: float = rng.randf_range(0.2, 0.7) * power
		var v: Vector3 = Vector3(cos(a) * out, rng.randf_range(1.3, 2.4) * power, sin(a) * out)
		var shape: int = SPLASH_SHAPES[i % SPLASH_SHAPES.size()]
		_above.add(at + Vector3(cos(a) * r, 0.02, sin(a) * r), v, delay + rng.randf() * 0.08, 1.5,
				at.y - 0.01, 0.0, shape, Motion.BALLISTIC, shallow if i % 4 == 3 else foam, 1.0)


## Feed pellets tossed from [param from] (the hopper) toward [param to] (where
## they land on the water). They vanish at the surface.
func pellets(from: Vector3, to: Vector3, n: int, rng: RandomNumberGenerator) -> void:
	var c: Color = Palette.color("wood_mid")
	var c2: Color = Palette.color("wood_dark")
	for i: int in n:
		var target: Vector3 = to + Vector3(rng.randf_range(-0.2, 0.2), 0.0, rng.randf_range(-0.2, 0.2))
		var t: float = rng.randf_range(0.35, 0.5)
		# Ballistic launch that lands on target after t seconds.
		var v: Vector3 = (target - from) / t
		v.y = (target.y - from.y) / t + 0.5 * GRAVITY * t
		_above.add(from, v, float(i) * 0.05, t + 0.2, target.y, 0.0,
				Shape.PELLET if i % 2 == 0 else Shape.DOT, Motion.BALLISTIC, c if i % 3 else c2, 1.0)


## Bubbles rising from around [param at] (inside the water) to [param top_y],
## the water surface, where they pop. [param over] spreads their start in time.
func bubbles(at: Vector3, n: int, spread: float, top_y: float, rng: RandomNumberGenerator,
		over: float = 0.6) -> void:
	var c: Color = Palette.color("glass_tint")
	for i: int in n:
		var a: float = rng.randf() * TAU
		var r: float = sqrt(rng.randf()) * spread
		var v: Vector3 = Vector3(0.0, rng.randf_range(0.25, 0.45), 0.0)
		_inside.add(at + Vector3(cos(a) * r, 0.0, sin(a) * r), v, rng.randf() * over, 4.0, top_y,
				rng.randf() * TAU, Shape.BUBBLE if i % 3 == 0 else Shape.BUBBLE_SMALL, Motion.RISE, c, 1.0)


## Harvest sparkles: [param n] twinkles around [param at] within [param radius],
## staggered over about a second. They stay bright at night.
func sparkles(at: Vector3, n: int, radius: float, rng: RandomNumberGenerator) -> void:
	var c: Color = Palette.color("lantern_glow")
	for i: int in n:
		var a: float = rng.randf() * TAU
		var r: float = rng.randf_range(0.3, 1.0) * radius
		var p: Vector3 = at + Vector3(cos(a) * r, rng.randf_range(0.0, 0.5), sin(a) * r)
		_above.add(p, Vector3(0.0, 0.12, 0.0), float(i) * 0.12 + rng.randf() * 0.1,
				rng.randf_range(0.8, 1.1), -1000.0, rng.randf(), Shape.SPARK_STAR, Motion.TWINKLE, c, 0.0)


## Moves every sprite by [param dt] seconds and uploads both layers.
func advance(dt: float) -> void:
	if _water_mat != null:
		var light: Variant = _water_mat.get_shader_parameter(&"light_level")
		if light is float:
			_inside.mat.set_shader_parameter(&"light_level", light)
			_above.mat.set_shader_parameter(&"light_level", light)
	_step(_inside, dt)
	_step(_above, dt)


## Removes every sprite (world change, map switch).
func clear() -> void:
	for layer: _Layer in [_inside, _above]:
		while layer.size() > 0:
			layer.remove(layer.size() - 1)
		_upload(layer)


func _ready() -> void:
	_water_mat = ToonMaterials.get_material(ToonMaterials.WATER_TANK) as ShaderMaterial


func _step(layer: _Layer, dt: float) -> void:
	if layer.size() == 0:
		if layer.node.visible:
			_upload(layer)
		return
	var i: int = 0
	while i < layer.size():
		var a: float = layer.age[i] + dt
		layer.age[i] = a
		if a < 0.0:
			i += 1
			continue
		var p: Vector3 = layer.pos[i]
		var v: Vector3 = layer.vel[i]
		var dead: bool = a >= layer.life[i]
		match layer.motion[i]:
			Motion.BALLISTIC:
				v.y -= GRAVITY * dt
				p += v * dt
				dead = dead or (v.y < 0.0 and p.y <= layer.stop_y[i])
			Motion.RISE:
				p += v * dt
				dead = dead or p.y >= layer.stop_y[i]
			Motion.TWINKLE:
				p += v * dt
		layer.pos[i] = p
		layer.vel[i] = v
		if dead:
			layer.remove(i)
		else:
			i += 1
	_upload(layer)


func _upload(layer: _Layer) -> void:
	var n: int = layer.size()
	var mm: MultiMesh = layer.node.multimesh
	layer.node.visible = n > 0
	if n == 0:
		mm.instance_count = 0
		return
	if mm.instance_count != n:
		mm.instance_count = n
	layer.buffer.resize(n * STRIDE)
	var buf: PackedFloat32Array = layer.buffer
	for i: int in n:
		var a: float = layer.age[i]
		var p: Vector3 = layer.pos[i]
		var shape: int = layer.shape[i]
		var opacity: float = 0.0 if a < 0.0 else 1.0
		match layer.motion[i]:
			Motion.RISE:
				p.x += sin(a * 7.0 + layer.phase[i]) * WOBBLE
			Motion.TWINKLE:
				# Star, plus, dot, plus... then a dithered fade.
				var f: float = a / layer.life[i]
				var beat: int = int(a * 10.0 + layer.phase[i] * 4.0) % 4
				shape = TWINKLE_SHAPES[beat]
				if f > 0.6:
					opacity = minf(opacity, 1.0 - (f - 0.6) / 0.4)
		var c: Color = layer.color[i]
		var o: int = i * STRIDE
		buf[o] = 1.0
		buf[o + 1] = 0.0
		buf[o + 2] = 0.0
		buf[o + 3] = p.x
		buf[o + 4] = 0.0
		buf[o + 5] = 1.0
		buf[o + 6] = 0.0
		buf[o + 7] = p.y
		buf[o + 8] = 0.0
		buf[o + 9] = 0.0
		buf[o + 10] = 1.0
		buf[o + 11] = p.z
		buf[o + 12] = c.r
		buf[o + 13] = c.g
		buf[o + 14] = c.b
		buf[o + 15] = 1.0
		buf[o + 16] = float(shape)
		buf[o + 17] = opacity
		buf[o + 18] = layer.lit[i]
		buf[o + 19] = 0.0
	mm.buffer = buf


func _make_layer(layer_name: String, priority: int) -> _Layer:
	var layer: _Layer = _Layer.new()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(SHADER_PATH) as Shader
	mat.render_priority = priority
	mat.set_shader_parameter(&"atlas", atlas_texture())
	mat.set_shader_parameter(&"cells", float(ATLAS.size()))
	mat.set_shader_parameter(&"cell_px", float(CELL_PX))
	mat.set_shader_parameter(&"highlight", Palette.color("sea_foam"))
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = layer_name
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	layer.node = node
	layer.mat = mat
	return layer


## The shape atlas (one row of CELL_PX cells), built once from ATLAS.
static func atlas_texture() -> ImageTexture:
	if _atlas_tex == null:
		_atlas_tex = ImageTexture.create_from_image(build_atlas())
	return _atlas_tex


## Builds the atlas image: alpha 1 = sprite colour, 0.5 = highlight (tests).
static func build_atlas() -> Image:
	var img: Image = Image.create(CELL_PX * ATLAS.size(), CELL_PX, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for cell: int in ATLAS.size():
		var rows: String = ATLAS[cell]
		for y: int in CELL_PX:
			for x: int in CELL_PX:
				var ch: String = rows[y * CELL_PX + x]
				if ch == "#":
					img.set_pixel(cell * CELL_PX + x, y, Color(1.0, 1.0, 1.0, 1.0))
				elif ch == "o":
					img.set_pixel(cell * CELL_PX + x, y, Color(1.0, 1.0, 1.0, 0.5))
	return img
