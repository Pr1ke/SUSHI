class_name CustomerGroup
extends RefCounted
## A group of guests that arrived together ([class Customer] members), M1-10
## design §3. It moves through the states in [constant STATES] until it leaves;
## its seats live on [member seat_structure] and [member seat_indexes]. Created
## by the arrival generator (P04b); saved with the restaurant.

## Entity kind created for each group (TECH §4.5).
const ENTITY_KIND: StringName = &"customer_group"

## Waiting in line at the door ([method CustomerSeating.queue_tiles]).
const QUEUED: StringName = &"queued"
## Walking from the queue to its seats.
const TO_SEAT: StringName = &"to_seat"
## Seated, choosing dishes (after [member CustomerTuning.order_minutes]).
const ORDERING: StringName = &"ordering"
## Seated with tickets, waiting for the plates.
const WAITING: StringName = &"waiting"
## All plates served; eating (then paying and rating).
const EATING: StringName = &"eating"
## On the way out; the seats are free.
const LEAVING: StringName = &"leaving"

## All states, in flow order (LEAVING last).
const STATES: Array[StringName] = [QUEUED, TO_SEAT, ORDERING, WAITING, EATING, LEAVING]


## Id handed out by [member SimWorld.entities]; stable for the group's life.
var id: int = 0
## The interior map it dines in.
var map_id: StringName = &""
## The customer segment it came from ([class CustomerDef], e.g. [code]&"local"[/code]).
var segment: StringName = &""
## One of [constant STATES].
var state: StringName = QUEUED
## Its members, in arrival order.
var members: Array[Customer] = []
## The seating structure it holds seats on (entity id), 0 when none.
var seat_structure: int = 0
## Indexes into that structure's seats (see [class Seat.index]).
var seat_indexes: Array[int] = []
## Game minutes spent in the current state.
var state_min: float = 0.0
## Game minutes since it arrived (the watchdog compares to max_stay_minutes).
var age_min: float = 0.0
## Game minutes spent in the queue (satisfaction: the wait component).
var queue_min: float = 0.0
## Game minutes spent seated without all plates (satisfaction: the wait component).
var wait_min: float = 0.0
## True once it turned impatient (queue patience or serve wait, design §5).
var impatient: bool = false
## The final satisfaction score, 0..100 (0 until it leaves).
var satisfaction: float = 0.0
## Why it leaves: [code]patience[/code], [code]walkout[/code], [code]no_dish[/code],
## [code]closed[/code], [code]full[/code], [code]stuck[/code] or [code]done[/code].
var leave_reason: StringName = &""


## The number of members.
func size() -> int:
    return members.size()


## JSON-safe form.
func to_dict() -> Dictionary:
    var people: Array = []
    for c: Customer in members:
        people.append(c.to_dict())
    return {
        "id": id,
        "map": String(map_id),
        "segment": String(segment),
        "state": String(state),
        "members": people,
        "seat_structure": seat_structure,
        "seat_indexes": seat_indexes.duplicate(),
        "state_min": ExactFloat.encode(state_min),
        "age_min": ExactFloat.encode(age_min),
        "queue_min": ExactFloat.encode(queue_min),
        "wait_min": ExactFloat.encode(wait_min),
        "impatient": impatient,
        "satisfaction": ExactFloat.encode(satisfaction),
        "leave_reason": String(leave_reason),
    }


## Rebuilds a group from [method to_dict] output.
static func from_dict(d: Dictionary) -> CustomerGroup:
    var g: CustomerGroup = CustomerGroup.new()
    g.id = DataRead.as_int(d.get("id"))
    g.map_id = DataRead.as_string_name(d.get("map"))
    g.segment = DataRead.as_string_name(d.get("segment"))
    g.state = DataRead.as_string_name(d.get("state"), QUEUED)
    for value: Variant in DataRead.as_array(d.get("members")):
        g.members.append(Customer.from_dict(DataRead.as_dict(value)))
    g.seat_structure = DataRead.as_int(d.get("seat_structure"))
    for value: Variant in DataRead.as_array(d.get("seat_indexes")):
        g.seat_indexes.append(DataRead.as_int(value))
    g.state_min = ExactFloat.decode(d.get("state_min"))
    g.age_min = ExactFloat.decode(d.get("age_min"))
    g.queue_min = ExactFloat.decode(d.get("queue_min"))
    g.wait_min = ExactFloat.decode(d.get("wait_min"))
    g.impatient = DataRead.as_bool(d.get("impatient"))
    g.satisfaction = ExactFloat.decode(d.get("satisfaction"))
    g.leave_reason = DataRead.as_string_name(d.get("leave_reason"))
    return g
