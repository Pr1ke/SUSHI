@abstract
class_name SimSystem
extends RefCounted
## Base class of every simulation system (TECH §3.2).
##
## A system owns the state of its domain (tanks, crops, belts...) and advances
## it in [method tick]. It reads other domains only through their query methods
## ([code]world.system(&"water") as WaterSystem[/code]) or through events.
##
## To add a system, create a script under [code]res://src/sim/[/code]:
## [codeblock]
## class_name CropSystem
## extends SimSystem
##
## func system_id() -> StringName:
##     return &"crops"                   # stable: it keys the system's save data
##
## func order() -> int:
##     return TickOrder.CROPS            # its slot in TECH §3.3
##
## func tick(world: SimWorld, dt_min: float) -> void: ...
## func fast_forward(world: SimWorld, dt_min: float) -> void: ...
## func save_state() -> Dictionary: ...
## func load_state(data: Dictionary) -> void: ...
## [/codeblock]
## [method SimWorld.create_default] finds it automatically (a [code]class_name[/code]
## is required, and [code]_init[/code] must work without arguments). There is no
## list to edit.
##
## Rules: no Nodes, no [code]Time[/code]/[code]OS[/code]/[code]Input[/code], no global
## random functions (use [method SimWorld.rng]), no signals (push events), and
## don't keep a reference to the world (it is passed in every call).


## Stable id. Keys this system's entry in saves and in [method SimWorld.system].
@abstract func system_id() -> StringName


## Slot in the fixed tick order: a [TickOrder] constant.
@abstract func order() -> int


## Advances one tick. [param dt_min] is [constant GameClock.TICK_MINUTES] (0.12).
@abstract func tick(world: SimWorld, dt_min: float) -> void


## Advances one coarse fast-forward step of [param dt_min] game minutes (30 by
## default) with an aggregate model (TECH §7). Must stay conservative: never more
## output than live ticks would give.
@abstract func fast_forward(world: SimWorld, dt_min: float) -> void


## The system's state as JSON-safe data (see [method SimWorld.to_dict]). Stateless
## systems keep the default.
func save_state() -> Dictionary:
	return {}


## Restores the state written by [method save_state]. Numbers may arrive as floats
## after a JSON round trip; read values with [DataRead] (for example
## [code]DataRead.as_int(data.get("count"))[/code]).
func load_state(_data: Dictionary) -> void:
	pass
