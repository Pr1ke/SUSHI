class_name Ticket
extends RefCounted
## One ordered plate, M1-10 design §3: the link between a seated guest and the
## kitchen. Ids come from [member RestaurantState.next_ticket] per restaurant.
## Open tickets wait in [member RestaurantState.tickets]; M1-11's servers serve
## them (design §5b).

## The dish ordered.
var dish: StringName = &""
## The order's [class CustomerGroup] entity id.
var group: int = 0
## Index of the ordering member in its group's [member CustomerGroup.members].
var member: int = 0
## Game tick the order was placed (the oldest ticket wins when dishes clash).
var tick: int = 0
## Per-restaurant ticket id, from [member RestaurantState.next_ticket].
var id: int = 0
## True when a server has taken a plate for it (M1-11 design §3): the ticket
## then no longer counts as open demand ([KitchenDemand.of]).
var taken: bool = false


## JSON-safe form.
func to_dict() -> Dictionary:
	return {"id": id, "dish": String(dish), "group": group, "member": member, "tick": tick, "taken": taken}


## Rebuilds a ticket from [method to_dict] output.
static func from_dict(d: Dictionary) -> Ticket:
	var t: Ticket = Ticket.new()
	t.id = DataRead.as_int(d.get("id"))
	t.dish = DataRead.as_string_name(d.get("dish"))
	t.group = DataRead.as_int(d.get("group"))
	t.member = DataRead.as_int(d.get("member"))
	t.tick = DataRead.as_int(d.get("tick"))
	t.taken = DataRead.as_bool(d.get("taken"))
	return t
