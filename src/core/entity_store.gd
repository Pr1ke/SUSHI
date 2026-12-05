class_name EntityStore
extends RefCounted
## Allocates entity ids and remembers each entity's kind (TECH §3.1).
##
## Ids are positive ints handed out in increasing order and never reused, so an
## id stays unambiguous in saves, events and command logs. [constant NONE] (0)
## means "no entity". The store only knows id → kind; each system keeps its own
## per-entity data, keyed by id.
## [codeblock]
## var id: int = world.entities.create(&"tank")
## world.entities.kind_of(id)          # &"tank"
## world.entities.ids_of_kind(&"tank") # [id], ascending
## world.entities.destroy(id)
## [/codeblock]

## The "no entity" id. Never allocated.
const NONE: int = 0

var _next_id: int = 1
var _kinds: Dictionary[int, StringName] = {}
## kind → { id: true }, for per-kind queries and counts.
var _by_kind: Dictionary[StringName, Dictionary] = {}


## Allocates a new id of [param kind] and returns it.
func create(kind: StringName) -> int:
	if kind.is_empty():
		push_error("EntityStore.create: kind must not be empty")
		return NONE
	var id: int = _next_id
	_next_id += 1
	_insert(id, kind)
	return id


## Removes [param id]. Returns false when it doesn't exist.
func destroy(id: int) -> bool:
	if not _kinds.has(id):
		return false
	var kind: StringName = _kinds[id]
	_kinds.erase(id)
	var members: Dictionary = _by_kind[kind]
	members.erase(id)
	if members.is_empty():
		_by_kind.erase(kind)
	return true


## True when [param id] exists.
func exists(id: int) -> bool:
	return _kinds.has(id)


## The kind of [param id], or [code]&""[/code] when it doesn't exist.
func kind_of(id: int) -> StringName:
	return _kinds.get(id, &"")


## All ids of [param kind], ascending.
func ids_of_kind(kind: StringName) -> Array[int]:
	var ids: Array[int] = []
	if _by_kind.has(kind):
		for id: int in _by_kind[kind]:
			ids.append(id)
	ids.sort()
	return ids


## All ids, ascending.
func all_ids() -> Array[int]:
	var ids: Array[int] = []
	for id: int in _kinds:
		ids.append(id)
	ids.sort()
	return ids


## Number of live entities.
func count() -> int:
	return _kinds.size()


## Number of live entities of [param kind].
func count_of_kind(kind: StringName) -> int:
	if not _by_kind.has(kind):
		return 0
	return _by_kind[kind].size()


## Kinds that have at least one live entity, sorted by name.
func kinds() -> Array[StringName]:
	var names: Array[String] = []
	for kind: StringName in _by_kind:
		names.append(String(kind))
	names.sort()
	var result: Array[StringName] = []
	for name: String in names:
		result.append(StringName(name))
	return result


## The id the next [method create] call will return.
func peek_next_id() -> int:
	return _next_id


## Serializes the store: the next id plus [id, kind] pairs in ascending id order.
func to_dict() -> Dictionary:
	var pairs: Array = []
	for id: int in all_ids():
		pairs.append([id, String(_kinds[id])])
	return {"next_id": _next_id, "entities": pairs}


## Restores a store from [method to_dict] output (JSON floats are accepted).
static func from_dict(data: Dictionary) -> EntityStore:
	var store: EntityStore = EntityStore.new()
	var pairs: Array = DataRead.as_array(data.get("entities"))
	for pair: Variant in pairs:
		var entry: Array = DataRead.as_array(pair)
		if entry.size() == 2:
			store._insert(DataRead.as_int(entry[0]), DataRead.as_string_name(entry[1]))
	store._next_id = maxi(DataRead.as_int(data.get("next_id"), 1), 1)
	for id: int in store._kinds:
		store._next_id = maxi(store._next_id, id + 1)
	return store


func _insert(id: int, kind: StringName) -> void:
	_kinds[id] = kind
	if not _by_kind.has(kind):
		_by_kind[kind] = {}
	_by_kind[kind][id] = true
