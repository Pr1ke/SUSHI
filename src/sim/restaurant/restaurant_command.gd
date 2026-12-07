@abstract
class_name RestaurantCommand
extends SimCommand
## Base of the commands that change one restaurant (D4: the map id comes first,
## and a restaurant is named by its interior map).
## [codeblock]
## {"type": "rename_restaurant", "args": {"map": "shack", "name": "Shiokaze Sushi"}}
## [/codeblock]

## Interior map id of the restaurant ([code]&"shack"[/code]).
var map_id: StringName = &""


## "" when [member map_id] is a restaurant, else the reason.
func check_restaurant(world: SimWorld) -> String:
	if RestaurantSystem.of(world) == null:
		return "No restaurant system"
	var grid: WorldGrid = world.map(map_id)
	if grid == null:
		return "Unknown map \"%s\"" % map_id
	if grid.kind != WorldGrid.KIND_INTERIOR:
		return "\"%s\" is not a restaurant" % map_id
	return ""


## The restaurant without registering it: for [method SimCommand.validate].
## Call after [method check_restaurant] passed.
func restaurant_view(world: SimWorld) -> RestaurantState:
	return RestaurantSystem.peek(world, map_id)


## The registered restaurant, created on demand: for [method SimCommand.apply].
func restaurant_state(world: SimWorld) -> RestaurantState:
	return RestaurantSystem.of(world).ensure(world, map_id)
