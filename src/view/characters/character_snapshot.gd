class_name CharacterSnapshot
extends RefCounted
## What [CharacterView] needs to know about one person (staff, the Owner or a
## customer): the view-side data shape of a mover (TECH §4.4) plus what the bean
## is doing. Plain data, written by a [CharacterSource] once per sim tick and
## read by the view every frame.
##
## The source owns the snapshot objects and updates them in place, so the view
## can keep references between frames. Positions are in tile space: tile
## [code](x, y)[/code] covers world [code]x..x+1[/code], [code]z = y..y+1[/code],
## so a bean standing in the middle of tile (3, 4) is at (3.5, 4.5).
##
## M1-06 (staff) and M1-10 (customers) fill these from their sim records; see
## the "Notes for next agent" of the M1-07 card for the field mapping.

# --- activities (what the bean is doing; the pose comes from this) ------------
## Standing still.
const IDLE: StringName = &"idle"
## Walking (also implied whenever pos_prev != pos_curr).
const WALK: StringName = &"walk"
## Work loop: knife chop (fillet station, nigiri station, prep).
const WORK_CHOP: StringName = &"work_chop"
## Work loop: dip net (feeding, tank harvest).
const WORK_NET: StringName = &"work_net"
## Work loop: stir with a paddle (rice cooker, pots, wash station).
const WORK_STIR: StringName = &"work_stir"
## Work loop: crouch and plant (planting, harvesting plots).
const WORK_PLANT: StringName = &"work_plant"
## Seated at a counter or table seat.
const SIT: StringName = &"sit"
## Seated and eating.
const EAT: StringName = &"eat"
## A happy hop (served, paid, liked the food).
const HAPPY: StringName = &"happy"
## Foot tap and steam puff (waiting too long).
const IMPATIENT: StringName = &"impatient"
## A greeting bow.
const BOW: StringName = &"bow"
## Every activity, in a fixed order.
const ACTIVITIES: Array[StringName] = [IDLE, WALK, WORK_CHOP, WORK_NET, WORK_STIR, WORK_PLANT, SIT,
		EAT, HAPPY, IMPATIENT, BOW]

# --- bubbles (thought and speech bubbles over the head) -------------------------
## No bubble.
const BUBBLE_NONE: StringName = &""
## Thought bubble with a dish icon ([member bubble_item] names the dish).
const BUBBLE_DISH: StringName = &"dish"
## Thought bubble with a clock (waiting).
const BUBBLE_CLOCK: StringName = &"clock"
## Thought bubble with hearts (happy).
const BUBBLE_HEARTS: StringName = &"hearts"
## Speech bubble with "!" (a problem: can't reach a job, no stock).
const BUBBLE_ALERT: StringName = &"alert"
## Speech bubble with a greeting (the bow: "irasshaimase!").
const BUBBLE_GREET: StringName = &"greet"

# --- roles (GDD §11) --------------------------------------------------------------
## Every role the view dresses, in a fixed order. Unknown roles dress as customers.
const ROLES: Array[StringName] = [&"owner", &"farmhand", &"fish_handler", &"processor", &"porter",
		&"mechanic", &"cook", &"chef", &"server", &"dishwasher", &"customer"]

## Stable entity id (the sim's id; never reused while the entity lives).
var id: int = 0
## Role, one of [constant ROLES]. Changing it rebuilds the bean's look.
var role: StringName = &"customer"
## The map the character is on (D4). The view shows only the active map.
var map_id: StringName = &"farm"
## Position at the start of the last tick, in tile space.
var pos_prev: Vector2 = Vector2.ZERO
## Position at the end of the last tick, in tile space. The view draws
## [code]pos_prev.lerp(pos_curr, SimDriver.alpha)[/code].
var pos_curr: Vector2 = Vector2.ZERO
## Direction to face (tile space) while not moving, for example toward the
## station being worked. Zero keeps the last heading. While moving the view
## faces the direction of travel.
var facing: Vector2 = Vector2.ZERO
## What the character is doing, one of [constant ACTIVITIES].
var activity: StringName = IDLE
## Item or dish id being carried, or empty. Dishes are carried as a plate in
## both hands, anything else as a crate over the head.
var held_item: StringName = &""
## Bubble kind ([constant BUBBLE_DISH] and the other BUBBLE_ constants), or empty.
var bubble: StringName = BUBBLE_NONE
## Dish id shown in a [constant BUBBLE_DISH] bubble.
var bubble_item: StringName = &""
## Seed for the look (palette swatches, hair, hats). 0 uses [member id].
var look_seed: int = 0


## A snapshot standing still at [param pos].
static func make(p_id: int, p_role: StringName, p_map: StringName, pos: Vector2) -> CharacterSnapshot:
	var s: CharacterSnapshot = CharacterSnapshot.new()
	s.id = p_id
	s.role = p_role
	s.map_id = p_map
	s.pos_prev = pos
	s.pos_curr = pos
	return s


## The seed the look is built from.
func effective_seed() -> int:
	return look_seed if look_seed != 0 else id


## True when the character moved during the last tick.
func is_moving() -> bool:
	return not pos_prev.is_equal_approx(pos_curr)


## Starts a new tick: the current position becomes the previous one. Call it
## once per tick before moving the character.
func begin_tick() -> void:
	pos_prev = pos_curr


## The interpolated position (tile space) at [param alpha] (0..1) between ticks.
func position_at(alpha: float) -> Vector2:
	return pos_prev.lerp(pos_curr, clampf(alpha, 0.0, 1.0))
