class_name CharacterBean
extends Node3D
## One person on screen: a dressed bean (BeanLook) with its BeanAnimator, the
## carried item, the work tool, a thought or speech bubble and the little
## happy / impatient effects. [CharacterView] creates one per
## [CharacterSnapshot] and calls [method sync] every frame; nothing here
## processes on its own.
##
## Bubbles and effects are pixel sprites (BubbleIcons atlas, bean_bubble
## shader) rendered inside the pixel viewport, one texel per internal pixel.

## Height of a seat (stool top), added while sitting or eating (m).
const SEAT_HEIGHT: float = 0.46
## Bubble anchor (its bottom centre) above the feet, and above a carried crate.
const BUBBLE_Y: float = 1.2
## Bubble anchor height while carrying a crate over the head.
const BUBBLE_Y_CRATE: float = 1.55
## How fast the bean turns toward its heading (1/s, exponential).
const TURN_RATE: float = 12.0
## Activity -> little effect sprite: [kind, offset from the feet in the
## bean's own space (front is -Z), seconds per cycle, rise in texels]. Work
## effects sit at the hands, so the work reads even at the default zoom.
const ACTIVITY_FX: Dictionary = {
	CharacterSnapshot.HAPPY: [BubbleIcons.FX_HEART, Vector3(0.3, 0.95, 0.0), 0.9, 10.0],
	CharacterSnapshot.IMPATIENT: [BubbleIcons.FX_PUFF, Vector3(-0.3, 0.95, 0.0), 0.9, 10.0],
	CharacterSnapshot.WORK_CHOP: [BubbleIcons.FX_CHOP, Vector3(0.25, 0.45, -0.55), 0.34, 3.0],
	CharacterSnapshot.WORK_NET: [BubbleIcons.FX_SPLASH, Vector3(0.1, 0.05, -0.8), 0.7, 5.0],
	CharacterSnapshot.WORK_STIR: [BubbleIcons.FX_PUFF, Vector3(0.1, 0.55, -0.5), 1.1, 8.0],
	CharacterSnapshot.WORK_PLANT: [BubbleIcons.FX_DIRT, Vector3(0.1, 0.02, -0.6), 0.85, 3.0],
}
## The bubble shader.
const BUBBLE_SHADER: String = "res://assets/shaders/bean_bubble.gdshader"

static var _bubble_material: ShaderMaterial = null
static var _quad: QuadMesh = null

## The entity id shown.
var entity_id: int = 0
## The role the look was built for.
var role: StringName = &""
## Tile whose ground height is cached in [member ground_y] (CharacterView).
var ground_tile: Vector2i = Vector2i(-1000000, -1000000)
## Ground height (m) under [member ground_tile].
var ground_y: float = 0.0

var _model: Node3D = null
var _anim: BeanAnimator = null
var _held: Node3D = null
var _held_item: StringName = &""
var _carry: HeldItemModels.Carry = HeldItemModels.Carry.NONE
var _tool: Node3D = null
var _tool_name: String = ""
var _bubble: MeshInstance3D = null
var _bubble_key: Vector2i = Vector2i(-1, -1)
var _fx: MeshInstance3D = null
var _fx_t: float = 0.0
var _fx_kind: StringName = &""
var _fx_step: int = -1
var _fx_offset: Vector3 = Vector3.ZERO
var _fx_period: float = 1.0
var _fx_rise: float = 0.0
var _seat_y: float = 0.0
var _last_pos: Vector3 = Vector3.INF
var _last_moving: bool = false
var _last_activity: StringName = &"?"
var _last_bubble: StringName = &""
var _last_bubble_item: StringName = &""
var _yaw: float = 0.0
var _content: ContentDB = null


## Builds the bean for [param snapshot] (look from its role and seed).
func setup(snapshot: CharacterSnapshot, content: ContentDB = null) -> void:
	entity_id = snapshot.id
	_content = content
	name = "Bean_%d" % snapshot.id
	_build_look(snapshot)
	if not snapshot.facing.is_zero_approx():
		_yaw = _yaw_of(snapshot.facing)
		rotation.y = _yaw


## Updates the bean from [param snapshot]: position [param p] (tile space,
## already interpolated between ticks), standing on [param ground]; pose,
## carried item, tool and bubble; then advances the animation by [param dt]
## seconds. Only what changed since the last call is touched, so standing
## beans cost little more than their animation.
func sync(snapshot: CharacterSnapshot, p: Vector2, dt: float, ground: float) -> void:
	if snapshot.role != role:
		_build_look(snapshot)
	var moving: bool = snapshot.is_moving()
	if moving != _last_moving or snapshot.activity != _last_activity or snapshot.held_item != _held_item \
			or snapshot.bubble != _last_bubble or snapshot.bubble_item != _last_bubble_item:
		_refresh(snapshot, moving)
	var pos: Vector3 = Vector3(p.x, ground + _seat_y, p.y)
	if pos != _last_pos:
		_last_pos = pos
		position = pos
	_turn(snapshot, moving, dt)
	if _fx_kind != &"":
		_advance_fx(dt)
	_anim.advance(dt)


## Re-derives the pose, carried item, tool, bubble and effect after the
## snapshot's activity, item, bubble or motion changed.
func _refresh(snapshot: CharacterSnapshot, moving: bool) -> void:
	_last_moving = moving
	_last_activity = snapshot.activity
	_last_bubble = snapshot.bubble
	_last_bubble_item = snapshot.bubble_item
	_sync_held(snapshot.held_item)
	var state: BeanAnimator.State = pose_for(snapshot, _carry)
	_seat_y = SEAT_HEIGHT if state == BeanAnimator.State.SIT or state == BeanAnimator.State.EAT else 0.0
	_anim.state = state
	_anim.moving = moving
	_sync_tool(snapshot.activity)
	_sync_bubble(snapshot)
	_set_fx(snapshot.activity)


## The animation state for [param snapshot] carrying as [param carry].
static func pose_for(snapshot: CharacterSnapshot, carry: HeldItemModels.Carry) -> BeanAnimator.State:
	match snapshot.activity:
		CharacterSnapshot.WORK_CHOP:
			return BeanAnimator.State.WORK
		CharacterSnapshot.WORK_NET:
			return BeanAnimator.State.WORK_NET
		CharacterSnapshot.WORK_STIR:
			return BeanAnimator.State.WORK_STIR
		CharacterSnapshot.WORK_PLANT:
			return BeanAnimator.State.WORK_PLANT
		CharacterSnapshot.SIT:
			return BeanAnimator.State.SIT
		CharacterSnapshot.EAT:
			return BeanAnimator.State.EAT
		CharacterSnapshot.HAPPY:
			return BeanAnimator.State.HAPPY
		CharacterSnapshot.IMPATIENT:
			return BeanAnimator.State.IMPATIENT
		CharacterSnapshot.BOW:
			return BeanAnimator.State.BOW
	if carry == HeldItemModels.Carry.CRATE:
		return BeanAnimator.State.CARRY
	if carry == HeldItemModels.Carry.PLATE:
		return BeanAnimator.State.CARRY_PLATE
	return BeanAnimator.State.WALK if snapshot.is_moving() else BeanAnimator.State.IDLE


## The animator (tests, previews).
func animator() -> BeanAnimator:
	return _anim


## The carried model, or null.
func held_node() -> Node3D:
	return _held


## The tool in the right hand, or null.
func tool_node() -> Node3D:
	return _tool


## The bubble sprite (hidden when there is no bubble).
func bubble_node() -> MeshInstance3D:
	return _bubble


## The effect sprite, or null before the first effect.
func fx_node() -> MeshInstance3D:
	return _fx


## The shared bubble material (BubbleIcons atlas on the bubble shader).
static func bubble_material() -> ShaderMaterial:
	if _bubble_material == null:
		_bubble_material = ShaderMaterial.new()
		_bubble_material.shader = load(BUBBLE_SHADER) as Shader
		_bubble_material.set_shader_parameter(&"atlas", BubbleIcons.texture())
		_bubble_material.set_shader_parameter(&"atlas_cells", Vector2(BubbleIcons.COLUMNS, BubbleIcons.ROWS))
		_bubble_material.set_shader_parameter(&"cell_px", float(BubbleIcons.CELL))
		_bubble_material.render_priority = 100
	return _bubble_material


func _build_look(snapshot: CharacterSnapshot) -> void:
	if _model != null:
		_model.free()
		_held = null
		_tool = null
		_held_item = &""
		_carry = HeldItemModels.Carry.NONE
		_tool_name = ""
	_last_activity = &"?"
	role = snapshot.role
	_model = BeanLook.build(BeanLook.look_for(snapshot.role, snapshot.effective_seed()))
	add_child(_model)
	_anim = BeanAnimator.new()
	_anim.autoplay = false
	_anim.seed_value = snapshot.effective_seed()
	_model.add_child(_anim)
	_anim.bind(_model)


func _turn(snapshot: CharacterSnapshot, moving: bool, dt: float) -> void:
	var dir: Vector2 = snapshot.pos_curr - snapshot.pos_prev if moving else snapshot.facing
	if dir.length_squared() <= 1e-8:
		return
	var target: float = _yaw_of(dir)
	var diff: float = angle_difference(_yaw, target)
	if absf(diff) < 0.002:
		return
	_yaw += diff * (1.0 - exp(-TURN_RATE * dt))
	rotation.y = _yaw


## Yaw that turns the bean's front (−Z) toward tile-space direction [param d].
static func _yaw_of(d: Vector2) -> float:
	return atan2(-d.x, -d.y)


func _sync_held(item: StringName) -> void:
	if item == _held_item:
		return
	_held_item = item
	_carry = HeldItemModels.carry_of(item, _content)
	if _held != null:
		_held.free()
		_held = null
	_held = HeldItemModels.build(item, _carry)
	if _held != null:
		_anim.body().add_child(_held)


func _sync_tool(activity: StringName) -> void:
	var tool_model: String = HeldItemModels.tool_of(activity)
	if tool_model == _tool_name:
		return
	_tool_name = tool_model
	if _tool != null:
		_tool.free()
		_tool = null
	var hand: Node3D = _anim.hand_r()
	if tool_model.is_empty() or hand == null or not ModelLibrary.exists(tool_model):
		return
	_tool = ModelLibrary.instantiate(tool_model)
	hand.add_child(_tool)


func _sync_bubble(snapshot: CharacterSnapshot) -> void:
	var shown: bool = not snapshot.bubble.is_empty() and BubbleIcons.has_kind(snapshot.bubble)
	if not shown:
		if _bubble != null:
			_bubble.visible = false
		return
	if _bubble == null:
		_bubble = _sprite("Bubble")
	var key: Vector2i = BubbleIcons.cell_for(snapshot.bubble, snapshot.bubble_item)
	if key != _bubble_key:
		_bubble_key = key
		_bubble.set_instance_shader_parameter(&"cell", Vector2(key))
	var y: float = BUBBLE_Y_CRATE if _carry == HeldItemModels.Carry.CRATE else BUBBLE_Y
	if _seat_y > 0.0:
		y = BUBBLE_Y - 0.1
	_bubble.position.y = y
	_bubble.visible = true


## Starts or stops the little effect for [param activity] (ACTIVITY_FX).
func _set_fx(activity: StringName) -> void:
	var spec: Array = ACTIVITY_FX.get(activity, [])
	var kind: StringName = spec[0] if not spec.is_empty() else &""
	if kind == _fx_kind:
		return
	_fx_kind = kind
	_fx_t = 0.0
	_fx_step = -1
	if kind.is_empty():
		if _fx != null:
			_fx.visible = false
		return
	if _fx == null:
		_fx = _sprite("Fx")
	_fx_offset = spec[1]
	_fx_period = spec[2]
	_fx_rise = spec[3]
	_fx.visible = true
	_fx.position = _fx_offset
	_fx.set_instance_shader_parameter(&"cell", Vector2(BubbleIcons.cell_for(kind)))


## Moves the effect up and fades it; the shader only sees whole-texel steps,
## so its parameters change only when the next texel is reached.
func _advance_fx(dt: float) -> void:
	_fx_t = fposmod(_fx_t + dt, _fx_period)
	var u: float = _fx_t / _fx_period
	var step: int = floori(u * _fx_rise)
	if step == _fx_step:
		return
	_fx_step = step
	_fx.set_instance_shader_parameter(&"lift_px", float(step))
	_fx.set_instance_shader_parameter(&"opacity", 1.0 - u * u)


func _sprite(sprite_name: String) -> MeshInstance3D:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = sprite_name
	mi.mesh = _quad
	mi.material_override = bubble_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The quad is drawn in screen pixels, far bigger than its 1 m mesh when
	# zoomed out, so keep it from being culled at the screen edge.
	mi.extra_cull_margin = 4.0
	add_child(mi)
	return mi
