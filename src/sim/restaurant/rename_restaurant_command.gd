class_name RenameRestaurantCommand
extends RestaurantCommand
## Renames a restaurant (GDD §9.1: the player names the restaurant and its sign).
## [codeblock]
## SimDriver.push_command(RenameRestaurantCommand.new(&"shack", "Shiokaze Sushi"))
## [/codeblock]
## The name is trimmed; it must not be empty and has at most
## [constant MAX_LENGTH] characters. Pushes [code]restaurant_renamed[/code]
## {map, name}.

## Longest name, in characters.
const MAX_LENGTH: int = 32

## The new name.
var new_name: String = ""


## A command renaming the restaurant of [param p_map] to [param p_name].
func _init(p_map: StringName = &"", p_name: String = "") -> void:
	map_id = p_map
	new_name = p_name


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"rename_restaurant"


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = check_restaurant(world)
	if not reason.is_empty():
		return reason
	var text: String = new_name.strip_edges()
	if text.is_empty():
		return "The name can't be empty"
	if text.length() > MAX_LENGTH:
		return "The name is too long (at most %d characters)" % MAX_LENGTH
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var r: RestaurantState = restaurant_state(world)
	r.name = new_name.strip_edges()
	world.events.push(RestaurantSystem.EVENT_RENAMED, EntityStore.NONE, {"map": String(map_id), "name": r.name})


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "name": new_name}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	new_name = DataRead.as_string(args.get("name"))
