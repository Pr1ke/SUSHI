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
## Seconds per floating effect (a heart while happy, a puff while impatient).
const FX_PERIOD: float = 0.9
## How far an effect floats up over its life, in texels.
const FX_RISE: float = 10.0
## The bubble shader.
const BUBBLE_SHADER: String = "res://assets/shaders/bean_bubble.gdshader"

static var _bubble_material: ShaderMaterial = null
static var _quad: QuadMesh = null

## The entity id shown.
var entity_id: int = 0
## The role the look was built for.
var role: StringName = &""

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


## Updates the bean from [param snapshot]: position interpolated at
## [param alpha] between ticks, standing on [param ground_y]; pose, carried
## item, tool and bubble; then advances the animation by [param dt] seconds.
func sync(snapshot: CharacterSnapshot, alpha: float, dt: float, ground_y: float) -> void:
	if snapshot.role != role:
		_build_look(snapshot)
	var p: Vector2 = snapshot.position_at(alpha)
	var state: BeanAnimator.State = pose_for(snapshot, _carry_for(snapshot.held_item))
	var seated: bool = state == BeanAnimator.State.SIT or state == BeanAnimator.State.EAT
	position = Vector3(p.x, ground_y + (SEAT_HEIGHT if seated else 0.0), p.y)
	_turn(snapshot, dt)
	_anim.state = state
	_anim.moving = snapshot.is_moving()
	_sync_held(snapshot.held_item)
	_sync_tool(snapshot.activity)
	_sync_bubble(snapshot)
	_sync_fx(snapshot.activity, dt)
	_anim.advance(dt)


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
		_tool_name = ""
	role = snapshot.role
	_model = BeanLook.build(BeanLook.look_for(snapshot.role, snapshot.effective_seed()))
	add_child(_model)
	_anim = BeanAnimator.new()
	_anim.autoplay = false
	_anim.seed_value = snapshot.effective_seed()
	_model.add_child(_anim)
	_anim.bind(_model)


func _carry_for(item: StringName) -> HeldItemModels.Carry:
	if item == _held_item:
		return _carry
	return HeldItemModels.carry_of(item, _content)


func _turn(snapshot: CharacterSnapshot, dt: float) -> void:
	var dir: Vector2 = snapshot.pos_curr - snapshot.pos_prev if snapshot.is_moving() else snapshot.facing
	if dir.length_squared() > 1e-8:
		var target: float = _yaw_of(dir)
		_yaw = lerp_angle(_yaw, target, 1.0 - exp(-TURN_RATE * dt))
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
	_bubble.position.y = BUBBLE_Y_CRATE if _carry == HeldItemModels.Carry.CRATE else BUBBLE_Y
	if snapshot.activity == CharacterSnapshot.SIT or snapshot.activity == CharacterSnapshot.EAT:
		_bubble.position.y = BUBBLE_Y - 0.1
	_bubble.visible = true


func _sync_fx(activity: StringName, dt: float) -> void:
	var kind: StringName = &""
	if activity == CharacterSnapshot.HAPPY:
		kind = BubbleIcons.FX_HEART
	elif activity == CharacterSnapshot.IMPATIENT:
		kind = BubbleIcons.FX_PUFF
	if kind.is_empty():
		if _fx != null:
			_fx.visible = false
		_fx_t = 0.0
		return
	if _fx == null:
		_fx = _sprite("Fx")
	_fx_t = fposmod(_fx_t + dt, FX_PERIOD)
	var u: float = _fx_t / FX_PERIOD
	_fx.visible = true
	_fx.position = Vector3(0.3 if kind == BubbleIcons.FX_HEART else -0.3, 0.95, 0.0)
	_fx.set_instance_shader_parameter(&"cell", Vector2(BubbleIcons.cell_for(kind)))
	_fx.set_instance_shader_parameter(&"lift_px", u * FX_RISE)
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
