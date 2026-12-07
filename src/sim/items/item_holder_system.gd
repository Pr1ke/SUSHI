@abstract
class_name ItemHolderSystem
extends SimSystem
## Base of every system that owns [ItemBuffer]s: [StorageSystem] (storage
## buildings, loose crates), [CropSystem] (plot outputs), [LivestockSystem]
## (tank outputs), and later machines (M1-08) and the export dock and import
## hatch (M1-17).
##
## Extend it instead of [SimSystem] and override the two methods below; that is
## all [Inventory] needs to find your buffers by tile, and all [StorageSystem]
## needs to age them ([Freshness]). The owner still creates, saves and loads its
## buffers, and should set [member ItemBuffer.closed] and hand the items to
## [method Inventory.drop_loose] when their structure is removed (R1: nothing is
## lost).
## [codeblock]
## class_name MachineSystem
## extends ItemHolderSystem
##
## func item_buffers(structure_id: int) -> Array[ItemBuffer]:
##     var m: MachineState = _machines.get(structure_id, null)
##     return [m.input, m.output] if m != null else []
##
## func all_item_buffers() -> Array[ItemBuffer]: ...   # every buffer, stable order
## [/codeblock]


## The buffers of the structure with entity id [param _structure_id], in the
## order [Inventory] should try them (empty when it holds none).
func item_buffers(_structure_id: int) -> Array[ItemBuffer]:
	return []


## Every buffer this system owns, in a stable order (decay, metrics, haul searches).
func all_item_buffers() -> Array[ItemBuffer]:
	return []


## The item-holding systems of [param world], in tick order.
static func of_world(world: SimWorld) -> Array[ItemHolderSystem]:
	var out: Array[ItemHolderSystem] = []
	for s: SimSystem in world.systems:
		if s is ItemHolderSystem:
			out.append(s as ItemHolderSystem)
	return out
