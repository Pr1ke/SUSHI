class_name StorageMetrics
extends MetricSource
## Balance-run columns for items (M1-05): units in storage buildings (all, and
## the raw-servable seafood among them), units in loose crates, units spoiled
## so far, and compost anywhere ([StorageSystem], [Inventory]).


## See [method MetricSource.source_id].
func source_id() -> StringName:
	return &"storage"


## See [method MetricSource.columns].
func columns() -> PackedStringArray:
	return PackedStringArray(["stock_units", "stock_raw_seafood", "loose_units", "spoiled_units", "compost_units"])


## See [method MetricSource.sample].
func sample(world: SimWorld) -> Array:
	var st: StorageSystem = StorageSystem.of(world)
	if st == null:
		return [0, 0, 0, 0, 0]
	var b: BalanceDef = world.content.balance()
	var stock: int = 0
	var raw: int = 0
	for buf: ItemBuffer in st.stores():
		stock += buf.units()
		for s: ItemStack in buf.stacks:
			var def: ItemDef = world.content.item(s.item)
			if def != null and def.decay == &"seafood" and Freshness.can_serve_raw(s, b):
				raw += s.qty
	var loose: int = 0
	for buf: ItemBuffer in st.loose_on():
		loose += buf.units()
	return [stock, raw, loose, st.spoiled(), Inventory.total_units(world, b.spoiled_item)]
