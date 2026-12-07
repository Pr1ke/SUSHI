class_name LivestockMetrics
extends MetricSource
## Balance-run columns for the fish (M1-01): fish alive, their weight, how many
## are at market size, and the fish lost and harvested so far.


## See [method MetricSource.source_id].
func source_id() -> StringName:
	return &"livestock"


## See [method MetricSource.columns].
func columns() -> PackedStringArray:
	return PackedStringArray(["fish", "biomass_kg", "fish_market_size", "fish_lost", "fish_harvested"])


## See [method MetricSource.sample].
func sample(world: SimWorld) -> Array:
	var ls: LivestockSystem = LivestockSystem.of(world)
	if ls == null:
		return [0, 0.0, 0, 0, 0]
	return [ls.total_fish(), snappedf(ls.total_biomass_kg(world), 0.01), ls.total_market_ready(world),
			ls.fish_lost_total, ls.fish_harvested_total]
