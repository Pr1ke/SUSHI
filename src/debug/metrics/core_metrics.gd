class_name CoreMetrics
extends MetricSource
## The metrics every balance run has (M0-08): the tick, the game day and hour,
## and the player's coins ([WalletSystem] until M1-12's economy replaces it).


## See [method MetricSource.source_id].
func source_id() -> StringName:
	return &"core"


## First among the sources.
func order() -> int:
	return 0


## See [method MetricSource.columns].
func columns() -> PackedStringArray:
	return PackedStringArray(["tick", "day", "hour", "coins"])


## See [method MetricSource.sample].
func sample(world: SimWorld) -> Array:
	return [world.tick, world.clock.day(), world.clock.hour(), WalletSystem.balance(world)]
