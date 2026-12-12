class_name Customer
extends RefCounted
## One member of a customer group ([class CustomerGroup]), M1-10 design §3.
## Moves along [member path] like a staff member ([class StaffMember]), stands on
## one seat of the group's structure ([member seat]), and orders one dish
## ([member dish], [member ticket]). Created by the arrival generator (P04b);
## saved with the restaurant (one entity id each, kind [constant ENTITY_KIND]).

## Entity kind created for each member (TECH §4.5).
const ENTITY_KIND: StringName = &"customer"

## Id handed out by [member SimWorld.entities]; stable for the member's life.
var id: int = 0
## Where it stood at the end of the previous tick (walking interpolation).
var pos_prev: Vector2 = Vector2.ZERO
## Where it stands now, in tile units (cell centre = Vector2(cell) + 0.5).
var pos_curr: Vector2 = Vector2.ZERO
## The direction of the last step (a unit vector).
var facing: Vector2 = Vector2.ZERO
## The tiles left to walk; [member path_index] is the one being walked to.
var path: Array[Vector2i] = []
## Index into [member path] of the next tile.
var path_index: int = 0
## Index into the group's [member CustomerGroup.seat_indexes], -1 when it has none.
var seat: int = -1
## The dish it ordered (empty before ORDERING ends).
var dish: StringName = &""
## Its [class Ticket] id, 0 when it has none.
var ticket: int = 0
## True once a plate for it was served.
var served: bool = false
## Quality of the served plate, 0..1 (0 when none).
var quality: float = 0.0
## Freshness of the served plate, 0..100.
var freshness: float = 0.0
## True when its first ordering pick was sold out (M1-11 fills it; M1-10 reads it).
var first_pick_sold_out: bool = false


## JSON-safe form (vectors and floats through [ExactFloat]).
func to_dict() -> Dictionary:
	var tiles: Array = []
	for cell: Vector2i in path:
		tiles.append([cell.x, cell.y])
	return {
		"id": id,
		"pos_prev": [ExactFloat.encode(pos_prev.x), ExactFloat.encode(pos_prev.y)],
		"pos_curr": [ExactFloat.encode(pos_curr.x), ExactFloat.encode(pos_curr.y)],
		"facing": [ExactFloat.encode(facing.x), ExactFloat.encode(facing.y)],
		"path": tiles,
		"path_index": path_index,
		"seat": seat,
		"dish": String(dish),
		"ticket": ticket,
		"served": served,
		"quality": ExactFloat.encode(quality),
		"freshness": ExactFloat.encode(freshness),
		"first_pick_sold_out": first_pick_sold_out,
	}


## Rebuilds a member from [method to_dict] output.
static func from_dict(d: Dictionary) -> Customer:
	var c: Customer = Customer.new()
	c.id = DataRead.as_int(d.get("id"))
	c.pos_prev = _vec2(d.get("pos_prev"))
	c.pos_curr = _vec2(d.get("pos_curr"))
	c.facing = _vec2(d.get("facing"))
	for value: Variant in DataRead.as_array(d.get("path")):
		var pair: Array = DataRead.as_array(value)
		if pair.size() == 2:
			c.path.append(Vector2i(DataRead.as_int(pair[0]), DataRead.as_int(pair[1])))
	c.path_index = DataRead.as_int(d.get("path_index"))
	c.seat = DataRead.as_int(d.get("seat"), -1)
	c.dish = DataRead.as_string_name(d.get("dish"))
	c.ticket = DataRead.as_int(d.get("ticket"))
	c.served = DataRead.as_bool(d.get("served"))
	c.quality = ExactFloat.decode(d.get("quality"))
	c.freshness = ExactFloat.decode(d.get("freshness"))
	c.first_pick_sold_out = DataRead.as_bool(d.get("first_pick_sold_out"))
	return c


## A saved [x, y] pair as a Vector2 (ZERO when malformed).
static func _vec2(value: Variant) -> Vector2:
	var pair: Array = DataRead.as_array(value)
	if pair.size() < 2:
		return Vector2.ZERO
	return Vector2(ExactFloat.decode(pair[0]), ExactFloat.decode(pair[1]))
