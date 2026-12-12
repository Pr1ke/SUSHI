class_name Seat
extends RefCounted
## One guest seat of a seating structure (M1-10 design §4), built by
## [method CustomerSeating.seats_of] from the structure's [member BuildingDef.seat_tiles].
## Guests stand on [member cell], face along [member facing] and walk to one of
## the tiles of [member approach].

## The entity id of the seating structure (same as [member PlacedStructure.id]).
var structure: int = 0
## Index of this seat in the structure's seat list ([member BuildingDef.seat_tiles] order).
var index: int = 0
## The seat kind ([member BuildingDef.seat_kind]: counter, table or belt).
var kind: StringName = &""
## The tile the guest stands on (world coordinates).
var cell: Vector2i = Vector2i.ZERO
## The unit direction the guest faces (toward the structure's back).
var facing: Vector2 = Vector2.ZERO
## Walkable tiles outside the structure next to [member cell]; the first is the
## one opposite [member facing]. P04b paths to the first reachable one.
var approach: Array[Vector2i] = []
