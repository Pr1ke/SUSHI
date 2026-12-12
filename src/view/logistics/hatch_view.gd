class_name HatchView
extends Node3D
## The crates of the import hatch of one interior map (M1-17): the full crates
## of its stock stacked on the hatch's output tiles, and a crate model that
## slides out of the hatch onto the tile on every
## [constant DockSystem.EVENT_CRATE_ARRIVED].
##
## The hatch itself is drawn by [InteriorFurniture] (its LOOKS entry for
## `import_hatch`), which is where this view is mounted; it only adds the moving
## crates. Like [DockView] it listens and does not poll: it rebuilds when the
## world is replaced or a structure is placed or removed, and re-reads the stock
## on `crate_arrived`, `return_sent`, `return_arrived`, `crate_sent` and on
## `items_put` / `items_taken` on this map ([constant Inventory.EVENT_PUT],
## [constant Inventory.EVENT_TAKEN]).
##
##     var hatches: HatchView = HatchView.new()
##     hatches.map_id = &"shack"
##     interior_map_view.add_child(hatches)

## Crates of the stock stacked at most (the two output tiles and the two behind
## them).
const MAX_STOCK_CRATES: int = 4
## Crates sliding out of the hatch at most; the extras are dropped.
const MAX_SLIDING: int = 4
## Seconds a crate takes to slide onto the output tile.
const SLIDE_SECONDS: float = 0.6
## The stock crates, in metres from the hatch structure's origin: the output
## tiles (2, 1) and (3, 1) of a 2 x 1 hatch in the north wall, and the two tiles
## behind them.
const STOCK_SLOTS: Array[Vector3] = [
	Vector3(0.5, 0.0, 1.5), Vector3(1.5, 0.0, 1.5), Vector3(0.5, 0.0, 2.3), Vector3(1.5, 0.0, 2.3),
]
## The slide: the crate starts in the hatch's outlet lip and lands on the first
## output tile.
const SLIDE_FROM: Vector3 = Vector3(0.5, 0.26, 0.05)
const SLIDE_TO: Vector3 = Vector3(0.5, 0.0, 1.5)
## Events that re-read the stock.
const STOCK_EVENTS: Array[StringName] = [
	DockSystem.EVENT_CRATE_ARRIVED, DockSystem.EVENT_RETURN_SENT, DockSystem.EVENT_RETURN_ARRIVED,
	DockSystem.EVENT_CRATE_SENT, Inventory.EVENT_PUT, Inventory.EVENT_TAKEN,
]

## The map drawn.
@export var map_id: StringName = &""

var _world: SimWorld = null
## The stock crate models.
var _stock: Array[Node3D] = []
## The crates sliding out of the hatch (parallel arrays, in spawn order).
var _slide_nodes: Array[Node3D] = []
var _slide_from: Array[Vector3] = []
var _slide_to: Array[Vector3] = []
var _slide_t: Array[float] = []


func _ready() -> void:
	SimDriver.world_changed.connect(show_world)
	SimDriver.ticks_advanced.connect(_on_ticks_advanced)
	show_world(SimDriver.world)


func _process(delta: float) -> void:
	update_sliding(minf(delta, 0.1))


## Draws the stock crates of [param world]'s map [param p_map_id] (none when it
## has no hatch there).
func build(world: SimWorld, p_map_id: StringName) -> void:
	_world = world
	map_id = p_map_id
	rebuild()


## See [method build].
func show_world(world: SimWorld) -> void:
	_world = world
	_clear_sliding()
	rebuild()


## Rebuilds the stock crates from the sim. The sliding crates are kept: a stock
## event comes almost every tick and would otherwise cut every slide short.
func rebuild() -> void:
	_clear(_stock)
	var hatch: HatchState = _hatch()
	if hatch == null:
		return
	position = Vector3(hatch.origin.x, 0.0, hatch.origin.y)
	var crate_units: int = _crate_units()
	var crates: int = clampi(hatch.stock.crates_used(crate_units), 0, mini(MAX_STOCK_CRATES, STOCK_SLOTS.size()))
	var items: Array[StringName] = hatch.stock.items()
	for i: int in crates:
		var item: StringName = items[mini(i, maxi(items.size() - 1, 0))] if not items.is_empty() else &""
		var node: Node3D = _crate_model(item)
		if node == null:
			continue
		node.position = STOCK_SLOTS[i]
		add_child(node)
		_stock.append(node)


## The live hatch of [member map_id], or null.
func _hatch() -> HatchState:
	var ds: DockSystem = DockSystem.of(_world) if _world != null else null
	return ds.hatch_on(map_id) if ds != null else null


## Units per crate from the content.
func _crate_units() -> int:
	var b: BalanceDef = _world.content.balance() if _world != null else null
	return maxi(b.crate_units, 1) if b != null else 10


## Number of stock crates (tests).
func crate_count() -> int:
	return _stock.size()


## Number of crates sliding out (tests).
func sliding_count() -> int:
	return _slide_nodes.size()


## The sliding crate at [param index], or null (tests).
func slide_at(index: int) -> Node3D:
	if index < 0 or index >= _slide_nodes.size():
		return null
	return _slide_nodes[index]


## Advances the sliding crates by [param delta] seconds (`_process`; tests call
## it directly).
func update_sliding(delta: float) -> void:
	var i: int = 0
	while i < _slide_nodes.size():
		var node: Node3D = _slide_nodes[i]
		var t: float = _slide_t[i] + delta
		var k: float = clampf(t / SLIDE_SECONDS, 0.0, 1.0)
		node.position = _slide_from[i].lerp(_slide_to[i], k)
		if k >= 1.0:
			node.free()
			_slide_nodes.remove_at(i)
			_slide_from.remove_at(i)
			_slide_to.remove_at(i)
			_slide_t.remove_at(i)
			continue
		_slide_t[i] = t
		i += 1


## Reacts to one batch of sim events (SimDriver.ticks_advanced): rebuilds on
## structure changes, slides a crate out of the hatch on `crate_arrived` of the
## hatch of this map and re-reads the stock on the other stock events.
func handle_events(events: Array[SimEvent]) -> void:
	var structures_changed: bool = false
	var stock_changed: bool = false
	var arrivals: Array[SimEvent] = []
	for e: SimEvent in events:
		if e.type == &"structure_placed" or e.type == &"structure_removed":
			if StringName(DataRead.as_string(e.data.get("map"))) == map_id:
				structures_changed = true
		elif e.type == DockSystem.EVENT_CRATE_ARRIVED:
			var h: HatchState = _hatch()
			if h != null and e.entity == h.id:
				arrivals.append(e)
				stock_changed = true
		elif STOCK_EVENTS.has(e.type):
			if (e.type == Inventory.EVENT_PUT or e.type == Inventory.EVENT_TAKEN) \
					and StringName(DataRead.as_string(e.data.get("map"))) != map_id:
				continue
			stock_changed = true
	if structures_changed:
		_clear_sliding()
	if structures_changed or stock_changed:
		rebuild()
	for e: SimEvent in arrivals:
		_slide_out(e)


## The slide of one crate of [param e], or false when none was made. The node is
## added to the tree here; [method handle_events] calls this after the rebuild of
## the same batch, so the slide is not freed with it.
func _slide_out(e: SimEvent) -> bool:
	if _slide_nodes.size() >= MAX_SLIDING:
		return false
	var item: StringName = StringName(DataRead.as_string(e.data.get("item")))
	var node: Node3D = _crate_model(item)
	if node == null:
		return false
	node.position = SLIDE_FROM
	add_child(node)
	_slide_nodes.append(node)
	_slide_from.append(SLIDE_FROM)
	_slide_to.append(SLIDE_TO)
	_slide_t.append(0.0)
	return true


## A crate model for [param item], or null when the model is missing.
func _crate_model(item: StringName) -> Node3D:
	var model: String = HeldItemModels.model_of(item, HeldItemModels.Carry.CRATE)
	if model.is_empty() or not ModelLibrary.exists(model):
		return null
	var node: Node3D = ModelLibrary.instantiate(model)
	node.scale = Vector3.ONE * HeldItemModels.CRATE_SCALE
	return node


## Frees and empties [param list].
func _clear(list: Array) -> void:
	for node: Node in list:
		node.free()
	list.clear()


## Frees and empties the sliding crates.
func _clear_sliding() -> void:
	for node: Node3D in _slide_nodes:
		node.free()
	_slide_nodes.clear()
	_slide_from.clear()
	_slide_to.clear()
	_slide_t.clear()


func _on_ticks_advanced(_ticks: int, events: Array[SimEvent]) -> void:
	handle_events(events)
