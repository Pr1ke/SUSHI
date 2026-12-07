class_name StorageTestSupport
extends RefCounted
## Test worlds for items and storage (M1-05): [CropTestSupport]'s 16 x 16 map
## (land x 4-15, all owned) with a storage shelf at (8, 2) (2 x 1, ambient,
## 6 crates) and cold storage at (8, 4) (2 x 2, cold, 16 crates).

## Id of the test map.
const MAP: StringName = CropTestSupport.MAP
## A tile of the shelf.
const SHELF: Vector2i = Vector2i(8, 2)
## A tile of the cold storage.
const COLD: Vector2i = Vector2i(8, 4)


## A default world with the shelf and the cold storage placed (one tick run).
static func world(world_seed: int = 7) -> SimWorld:
	var w: SimWorld = CropTestSupport.world(world_seed)
	place(w, &"storage_shelf", SHELF)
	place(w, &"cold_storage", COLD)
	return w


## Places [param def] at [param origin] through a real tick.
static func place(w: SimWorld, def: StringName, origin: Vector2i) -> void:
	var reason: String = run(w, PlaceStructureCommand.new(MAP, def, origin, 0))
	assert(reason.is_empty(), reason)


## Applies [param command] through a real tick; "" when applied, else the reason.
static func run(w: SimWorld, command: SimCommand) -> String:
	return GridTestSupport.run(w, command)


## The storage buffer at [param cell].
static func store(w: SimWorld, cell: Vector2i) -> ItemBuffer:
	return StorageSystem.of(w).storage_at(w, MAP, cell)


## Puts [param qty] units of [param item] into the holder at [param cell]
## without a tick; returns the units accepted.
static func put(w: SimWorld, cell: Vector2i, item: StringName, qty: int, grade: int = 1,
		freshness: float = 100.0) -> int:
	return Inventory.put_at(w, MAP, cell, ItemStack.of(item, qty, grade, freshness))


## Runs [param n] ticks.
static func ticks(w: SimWorld, n: int) -> void:
	for i: int in n:
		w.step()


## Units of [param item] by buffer, plus the world total: a fingerprint for
## "nothing duplicated or lost" checks.
static func census(w: SimWorld) -> Dictionary:
	var out: Dictionary = {}
	for b: ItemBuffer in Inventory.all_buffers(w):
		for item: StringName in b.items():
			var key: String = "%s@%s:%d,%d" % [item, b.role, b.cell.x, b.cell.y]
			out[key] = b.units(item)
	out["total"] = Inventory.total_units(w)
	return out
