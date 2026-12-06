class_name PlacementSpec
extends RefCounted
## Where a placeable may stand (TECH §4.1): its occupancy layer, the terrain it
## may be built on, and the other layers it may share tiles with. Read from flat
## fields of a machine or building entry:
## [codeblock]
## {"id": "pipe", ..., "layer": "pipe", "terrain": ["land", "sand", "road"],
##  "stacks_with": ["ground", "belt"]}
## [/codeblock]
## Defaults: layer [code]building[/code], terrain land, sand and floor, stacks with
## nothing. Two structures on different layers may share a tile only when
## [b]both[/b] list the other's layer in [member stacks_with]; two structures on
## the same layer never overlap. Names are [constant WorldGrid.LAYER_NAMES] and
## [constant WorldGrid.TERRAIN_NAMES].

## Terrain allowed when the data doesn't say: dry ground on the farm and
## restaurant floors (never sea, rock, road or walls).
const DEFAULT_TERRAIN: Array[StringName] = [&"land", &"sand", &"floor"]

## Occupancy layer name.
var layer: StringName = &"building"
## Terrain names it may be built on.
var terrain: Array[StringName] = []
## Other layer names it may share tiles with.
var stacks_with: Array[StringName] = []
## [member layer] as a [enum WorldGrid.Layer] value.
var layer_index: int = WorldGrid.Layer.BUILDING

var _terrain_mask: int = 0
var _stack_mask: int = 0


## A spec from plain values (tests and defaults).
static func make(p_layer: StringName, p_terrain: Array[StringName], p_stacks: Array[StringName] = []) -> PlacementSpec:
	var spec: PlacementSpec = PlacementSpec.new()
	spec.layer = p_layer
	spec.terrain = p_terrain.duplicate()
	spec.stacks_with = p_stacks.duplicate()
	spec._update_masks()
	return spec


## Reads the placement fields of entry [param r]. [param default_layer] is used
## when it has no [code]layer[/code].
static func read(r: ContentEntryReader, default_layer: StringName = &"building") -> PlacementSpec:
	var spec: PlacementSpec = PlacementSpec.new()
	spec.layer = r.opt_enum("layer", WorldGrid.LAYER_NAMES, default_layer)
	spec.terrain = r.enum_list("terrain", WorldGrid.TERRAIN_NAMES, false)
	if not r.has("terrain"):
		spec.terrain = DEFAULT_TERRAIN.duplicate()
	elif spec.terrain.is_empty():
		r.error("terrain", "must not be empty")
	spec.stacks_with = r.enum_list("stacks_with", WorldGrid.LAYER_NAMES, false)
	if spec.stacks_with.has(spec.layer):
		r.error("stacks_with", "can't list its own layer \"%s\"" % spec.layer)
	spec._update_masks()
	return spec


## True when it may be built on [param terrain] (a [enum WorldGrid.Terrain] value).
func allows_terrain(terrain_value: int) -> bool:
	return terrain_value >= 0 and (_terrain_mask & (1 << terrain_value)) != 0


## True when it may share a tile with a structure on [param other_layer] (a
## [enum WorldGrid.Layer] value). Only one side of the check: see the class notes.
func stacks_on(other_layer: int) -> bool:
	return other_layer >= 0 and (_stack_mask & (1 << other_layer)) != 0


func _update_masks() -> void:
	layer_index = maxi(WorldGrid.LAYER_NAMES.find(layer), 0)
	_terrain_mask = 0
	for t: StringName in terrain:
		var v: int = WorldGrid.TERRAIN_NAMES.find(t)
		if v >= 0:
			_terrain_mask |= 1 << v
	_stack_mask = 0
	for l: StringName in stacks_with:
		var v: int = WorldGrid.LAYER_NAMES.find(l)
		if v >= 0:
			_stack_mask |= 1 << v
