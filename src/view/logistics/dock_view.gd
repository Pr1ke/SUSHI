class_name DockView
extends Node3D
## The export docks of one map (M1-17, TECH §5): each `export_dock` structure
## drawn with the `logistics_export_dock` model, the crates of its inbox stacked
## on its deck, and a crate model that slides into the chute on every
## [constant DockSystem.EVENT_CRATE_SENT].
##
## It listens, it does not poll (like [TanksView]): the docks are rebuilt when
## the world is replaced or a structure is placed or removed; the deck is
## re-read on `crate_sent`, `crate_arrived`, `return_sent`, `return_arrived` and
## on `items_put` / `items_taken` on this map
## ([constant Inventory.EVENT_PUT], [constant Inventory.EVENT_TAKEN]).
##
##     var docks: DockView = DockView.new()
##     docks.map_id = &"farm"
##     world_view.add_child(docks)      # follows SimDriver by itself

## The model of an export dock.
const MODEL: String = "logistics_export_dock"
## Crates on a deck at most (3 wide, 2 rows deep).
const DECK_CRATES: int = 6
## Crates flying into the chute at most; the extras are dropped.
const MAX_FLYING: int = 8
## Seconds a crate takes to slide into the chute.
const FLY_SECONDS: float = 0.8
## Deck crate slots and the flight path, in the model's own space: the model
## faces -Z, so the front edge is at z = -1 and the chute mouth at z = +0.45.
const DECK_SLOTS: Array[Vector3] = [
	Vector3(-1.05, DECK_TOP_Y, -0.35), Vector3(-0.55, DECK_TOP_Y, -0.35), Vector3(-0.05, DECK_TOP_Y, -0.35),
	Vector3(-1.05, DECK_TOP_Y, 0.2), Vector3(-0.55, DECK_TOP_Y, 0.2), Vector3(-0.05, DECK_TOP_Y, 0.2),
]
## Top of the plinth plus the planks on it (m).
const DECK_TOP_Y: float = 0.22
## The flight: the crate starts on the roller ramp's front end and ends in the
## chute mouth (see asset_src/blender/logistics/logistics.py, export_dock).
const FLY_FROM: Vector3 = Vector3(0.15, 0.3, -0.95)
const FLY_TO: Vector3 = Vector3(0.55, FLY_FROM.y - 0.4, 0.45)
## Events that re-read a deck.
const STOCK_EVENTS: Array[StringName] = [
	DockSystem.EVENT_CRATE_SENT, DockSystem.EVENT_CRATE_ARRIVED,
	DockSystem.EVENT_RETURN_SENT, DockSystem.EVENT_RETURN_ARRIVED,
	Inventory.EVENT_PUT, Inventory.EVENT_TAKEN,
]

## The map drawn.
@export var map_id: StringName = &"farm"

var _world: SimWorld = null
var _terrain: WorldGridTerrainSource = null
## The dock models by structure id.
var _models: Dictionary[int, Node3D] = {}
## The deck crate models by structure id. Untyped: Godot has no nested typed
## collections.
var _crates: Dictionary[int, Array] = {}
## The crates in flight (parallel arrays, in spawn order).
var _fly_nodes: Array[Node3D] = []
var _fly_from: Array[Vector3] = []
var _fly_to: Array[Vector3] = []
var _fly_t: Array[float] = []


func _ready() -> void:
	SimDriver.world_changed.connect(show_world)
	SimDriver.ticks_advanced.connect(_on_ticks_advanced)
	show_world(SimDriver.world)


func _process(delta: float) -> void:
	update_flying(minf(delta, 0.1))


## Draws the docks of [param world]'s map (none when it has no such map).
func show_world(world: SimWorld) -> void:
	_world = world
	_terrain = WorldGridTerrainSource.new(world, map_id) if world != null else null
	rebuild()


## Rebuilds every dock model and deck from the grid.
func rebuild() -> void:
	for child: Node in get_children():
		child.free()
	_models.clear()
	_crates.clear()
	_clear_flying()
	var grid: WorldGrid = _world.map(map_id) if _world != null else null
	if grid == null:
		return
	for s: PlacedStructure in grid.structures():
		if not draws(s.def_id):
			continue
		var model: Node3D = _place(s)
		if model != null:
			_models[s.id] = model
			_read_dock(s.id)


## True when this view draws [param def_id], so [StructurePlaceholders] skips
## it the way it skips the tanks of [method TankView.has_model].
static func draws(def_id: StringName) -> bool:
	return def_id == DockSystem.DOCK_DEF


## Number of dock models drawn (tests).
func model_count() -> int:
	return _models.size()


## The model node of structure [param id], or null.
func model_of(id: int) -> Node3D:
	return _models.get(id, null)


## Number of deck crates (tests).
func crate_count() -> int:
	var n: int = 0
	for key: int in _crates:
		n += _deck_nodes(key).size()
	return n


## Number of crates in flight (tests).
func flying_count() -> int:
	return _fly_nodes.size()


## The crate model in flight at [param index], or null (tests).
func flying_at(index: int) -> Node3D:
	if index < 0 or index >= _fly_nodes.size():
		return null
	return _fly_nodes[index]


## Re-reads every deck (tests, and after a change that names no dock).
func refresh_deck() -> void:
	for id: int in _models:
		_read_dock(id)


## Advances the crates in flight by [param delta] seconds (`_process`; tests
## call it directly).
func update_flying(delta: float) -> void:
	var i: int = 0
	while i < _fly_nodes.size():
		var node: Node3D = _fly_nodes[i]
		var t: float = _fly_t[i] + delta
		var k: float = clampf(t / FLY_SECONDS, 0.0, 1.0)
		node.position = _fly_from[i].lerp(_fly_to[i], k)
		if k >= 1.0:
			node.free()
			_fly_nodes.remove_at(i)
			_fly_from.remove_at(i)
			_fly_to.remove_at(i)
			_fly_t.remove_at(i)
			continue
		_fly_t[i] = t
		i += 1


## Drops every crate in flight.
func _clear_flying() -> void:
	for node: Node3D in _fly_nodes:
		node.free()
	_fly_nodes.clear()
	_fly_from.clear()
	_fly_to.clear()
	_fly_t.clear()


## Reacts to one batch of sim events (SimDriver.ticks_advanced): rebuilds on
## structure changes, flies a crate into the chute on `crate_sent` of a dock of
## this map and re-reads the decks the stock events name.
func handle_events(events: Array[SimEvent]) -> void:
	var structures_changed: bool = false
	var dirty: Dictionary[int, bool] = {}
	for e: SimEvent in events:
		if e.type == &"structure_placed" or e.type == &"structure_removed":
			structures_changed = true
		elif e.type == DockSystem.EVENT_CRATE_SENT and _on_map(e) and _has_dock(e.entity):
			_send_crate(e)
			dirty[e.entity] = true
		elif e.type == Inventory.EVENT_PUT or e.type == Inventory.EVENT_TAKEN:
			if _on_map(e) and _has_dock(e.entity):
				dirty[e.entity] = true
		elif STOCK_EVENTS.has(e.type):
			dirty[-1] = true
	if structures_changed:
		rebuild()
		return
	for key: int in dirty:
		if key < 0:
			refresh_deck()
		else:
			_read_dock(key)


func _place(s: PlacedStructure) -> Node3D:
	if not ModelLibrary.exists(MODEL):
		return null
	var node: Node3D = ModelLibrary.instantiate(MODEL)
	node.name = "dock_%d" % s.id
	# The model faces -Z, so at rotation 0 it turns 180; a structure's quarter
	# turn is a negative yaw in Godot (as in InteriorFurniture.piece).
	node.rotation_degrees = Vector3(0.0, 180.0 - 90.0 * s.rotation, 0.0)
	node.position = Vector3(s.origin.x + s.size.x * 0.5, _ground(s.origin), s.origin.y + s.size.y * 0.5)
	add_child(node)
	return node


## The ground height under tile [param origin].
func _ground(origin: Vector2i) -> float:
	return PlaceholderTiles.top_height(_terrain.get_terrain(origin.x, origin.y)) if _terrain != null else 0.0


## Re-reads the inbox of the dock of structure [param id] onto its deck.
func _read_dock(id: int) -> void:
	var model: Node3D = _models.get(id, null)
	var dock: DockState = _dock(id)
	if model == null or dock == null:
		return
	var items: Array[StringName] = dock.inbox.items()
	var crates: int = clampi(dock.inbox.crates_used(_crate_units()), 0, mini(DECK_CRATES, DECK_SLOTS.size()))
	var old: Array[Node3D] = _deck_nodes(id)
	for i: int in crates:
		if i < old.size() and is_instance_valid(old[i]):
			continue
		var item: StringName = items[mini(i, maxi(items.size() - 1, 0))] if not items.is_empty() else &""
		var node: Node3D = _crate_model(item)
		if node == null:
			continue
		node.position = DECK_SLOTS[i]
		model.add_child(node)
		old.append(node)
	# The deck shrank: free the crate nodes past the new count (they would
	# otherwise stay on screen after the dock sent them).
	while old.size() > crates:
		var gone: Node3D = old.pop_back()
		gone.free()
	_crates[id] = old


## The deck crate models of structure [param id] (empty when it has none).
func _deck_nodes(id: int) -> Array[Node3D]:
	var raw: Array = _crates.get(id, [])
	var nodes: Array[Node3D] = []
	for v: Variant in raw:
		nodes.append(v)
	return nodes


## The live dock state of structure [param id], or null.
func _dock(id: int) -> DockState:
	var ds: DockSystem = _docks()
	return ds.dock(id) if ds != null else null


## The [DockSystem] of the world, or null.
func _docks() -> DockSystem:
	return DockSystem.of(_world) if _world != null else null


## Units per crate from the content.
func _crate_units() -> int:
	var b: BalanceDef = _world.content.balance() if _world != null else null
	return maxi(b.crate_units, 1) if b != null else 10


## True when structure [param id] is a dock of this map.
func _has_dock(id: int) -> bool:
	var ds: DockSystem = _docks()
	return ds != null and ds.dock(id) != null


## True when event [param e] concerns this map.
func _on_map(e: SimEvent) -> bool:
	return StringName(DataRead.as_string(e.data.get("map"))) == map_id


## Flies one crate of the dock named by [param e] into the chute.
func _send_crate(e: SimEvent) -> void:
	if _fly_nodes.size() >= MAX_FLYING:
		return
	var model: Node3D = _models.get(e.entity, null)
	if model == null:
		return
	var item: StringName = StringName(DataRead.as_string(e.data.get("item")))
	var node: Node3D = _crate_model(item)
	if node == null:
		return
	model.add_child(node)
	node.position = FLY_FROM
	_fly_nodes.append(node)
	_fly_from.append(FLY_FROM)
	_fly_to.append(FLY_TO)
	_fly_t.append(0.0)


## A crate model for [param item], or null when the model is missing.
func _crate_model(item: StringName) -> Node3D:
	var model: String = HeldItemModels.model_of(item, HeldItemModels.Carry.CRATE)
	if model.is_empty() or not ModelLibrary.exists(model):
		return null
	var node: Node3D = ModelLibrary.instantiate(model)
	node.scale = Vector3.ONE * HeldItemModels.CRATE_SCALE
	return node


func _on_ticks_advanced(_ticks: int, events: Array[SimEvent]) -> void:
	handle_events(events)
