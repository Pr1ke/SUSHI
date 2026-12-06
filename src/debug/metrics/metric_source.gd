@abstract
class_name MetricSource
extends RefCounted
## A group of balance metrics read from a [SimWorld] (TECH §10, CONTENT §12).
## The balance harness ([BalanceRun]) samples every source once per game hour
## and writes one CSV column per metric.
##
## Adding metrics needs no registration line: any non-abstract subclass with a
## [code]class_name[/code] under [code]res://src/[/code] is found by
## [method MetricsRegistry.shared], like systems and commands.
## [codeblock]
## class_name LivestockMetrics
## extends MetricSource
##
## func source_id() -> StringName:
##     return &"livestock"
##
## func columns() -> PackedStringArray:
##     return ["fish_alive", "fish_kg"]
##
## func sample(world: SimWorld) -> Array:
##     var sys: LivestockSystem = world.system(&"livestock") as LivestockSystem
##     return [sys.alive_count(), sys.total_kg()] if sys != null else [0, 0.0]
## [/codeblock]
## Rules: read the world only (never change it), stay deterministic, return
## one number (int or float) per column in [method columns] order. Column names
## are [code]snake_case[/code] and unique across all sources.


## Stable id of this source, used for ordering ties and in messages.
@abstract func source_id() -> StringName


## The column names this source fills, in order.
@abstract func columns() -> PackedStringArray


## One value (int or float) per column of [method columns] for [param world].
@abstract func sample(world: SimWorld) -> Array


## Column position among sources: lower comes first (ties: by id). The core
## metrics use 0; domain sources default to 100.
func order() -> int:
	return 100
