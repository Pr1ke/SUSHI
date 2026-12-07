class_name CharacterView
extends Node3D
## Draws the people of one map (TECH §5, ART §6): a [CharacterBean] per
## [CharacterSnapshot] from a [CharacterSource], moved every frame by
## interpolating between the last two tick positions with SimDriver's alpha.
##
##     var view: CharacterView = CharacterView.new()
##     view.map_id = &"farm"
##     view.ground_height = func(pos: Vector2) -> float: return 0.0
##     view.set_source(StubCharacterSource.new())   # M1-06: the staff source
##
## The bean list is rebuilt only when the source's revision changes (people
## added, removed, a role or a map changed); every frame only positions,
## poses, bubbles and animation are updated. All beans are driven from this
## one `_process`, not one `_process` per bean.

## The map shown. Only characters whose map_id matches are drawn (D4).
@export var map_id: StringName = &"farm":
	set(value):
		if value != map_id:
			map_id = value
			_revision = -1
## Animation speed multiplier (1 at normal game speed).
@export var anim_speed: float = 1.0

## Ground height (m) under a tile-space position on [member map_id]. The
## default is flat ground at 0 (interiors). WorldView passes the terrain's.
var ground_height: Callable = Callable()
## Content used to tell dishes from crates (null: the shared content).
var content: ContentDB = null
## Interpolation factor override for tests and previews (negative: use
## SimDriver.alpha).
var alpha_override: float = -1.0

var _source: CharacterSource = null
var _revision: int = -1
var _beans: Dictionary[int, CharacterBean] = {}
var _shown: Array[CharacterSnapshot] = []
var _shown_beans: Array[CharacterBean] = []


## Shows the characters of [param source] (null: none).
func set_source(new_source: CharacterSource) -> void:
	_source = new_source
	_revision = -1
	if new_source == null:
		_clear()


## The current source, or null.
func source() -> CharacterSource:
	return _source


## Number of beans drawn.
func bean_count() -> int:
	return _beans.size()


## The bean drawn for entity [param id], or null.
func bean(id: int) -> CharacterBean:
	return _beans.get(id, null)


func _process(delta: float) -> void:
	update_beans(delta)


## Rebuilds the bean list if the source changed, then moves and animates every
## bean by [param delta] seconds. Called from `_process`; tests call it directly.
func update_beans(delta: float) -> void:
	if _source == null:
		return
	if _source.revision() != _revision:
		_rebuild()
	var alpha: float = alpha_override if alpha_override >= 0.0 else SimDriver.alpha
	var dt: float = delta * anim_speed
	for i: int in _shown.size():
		var s: CharacterSnapshot = _shown[i]
		var b: CharacterBean = _shown_beans[i]
		var p: Vector2 = s.position_at(alpha)
		var tile: Vector2i = Vector2i(floori(p.x), floori(p.y))
		if tile != b.ground_tile:
			b.ground_tile = tile
			b.ground_y = 0.0
			if ground_height.is_valid():
				b.ground_y = ground_height.call(Vector2(tile) + Vector2(0.5, 0.5))
		b.sync(s, p, dt, b.ground_y)


func _rebuild() -> void:
	_revision = _source.revision()
	_shown = _source.characters_on(map_id)
	var keep: Dictionary[int, bool] = {}
	for s: CharacterSnapshot in _shown:
		keep[s.id] = true
		if not _beans.has(s.id):
			var b: CharacterBean = CharacterBean.new()
			b.setup(s, content)
			add_child(b)
			_beans[s.id] = b
	for id: int in _beans.keys():
		if not keep.has(id):
			_beans[id].free()
			_beans.erase(id)
	_shown_beans.clear()
	for s: CharacterSnapshot in _shown:
		_shown_beans.append(_beans[s.id])


func _clear() -> void:
	for b: CharacterBean in _beans.values():
		b.free()
	_beans.clear()
	_shown.clear()
	_shown_beans.clear()
