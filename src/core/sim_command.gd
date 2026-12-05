@abstract
class_name SimCommand
extends RefCounted
## Base class of every change the player (or a rule) makes to the sim (TECH §3.4).
##
## UI code builds a command and calls [code]SimDriver.push_command(cmd)[/code].
## At the start of the next tick, [CommandSystem] runs [method validate] and, if
## it returns an empty string, [method apply]. Commands queued in the same tick
## are validated and applied one by one in push order, so each one sees the
## effects of the ones before it.
##
## A subclass needs:
## [codeblock]
## class_name SetPriceCommand
## extends SimCommand
##
## var dish: StringName
## var price: int
##
## func type_id() -> StringName:
##     return &"set_price"              # stable: it is written into command logs
##
## func validate(world: SimWorld) -> String:
##     return "" if price > 0 else "price must be positive"
##
## func apply(world: SimWorld) -> void:
##     ...
##
## func args_to_dict() -> Dictionary:
##     return {"dish": String(dish), "price": price}
##
## func args_from_dict(args: Dictionary) -> void:
##     dish = DataRead.as_string_name(args.get("dish"))
##     price = DataRead.as_int(args.get("price"))
## [/codeblock]
## Any non-abstract subclass with a [code]class_name[/code] under
## [code]res://src/[/code] is found by [method CommandRegistry.shared], so command
## logs can be read back without a central list. Its [code]_init[/code] must work
## without arguments.


## Stable type name used in command logs, for example [code]&"place_structure"[/code].
@abstract func type_id() -> StringName


## Changes the world. Only called after [method validate] returned "".
@abstract func apply(world: SimWorld) -> void


## Returns "" when the command can be applied to [param world] right now,
## otherwise a short reason for the player ("Not enough coins").
func validate(_world: SimWorld) -> String:
	return ""


## The command's arguments as JSON-safe data (see [method SimWorld.to_dict]).
func args_to_dict() -> Dictionary:
	return {}


## Reads the arguments written by [method args_to_dict]. Numbers may arrive as
## floats after a JSON round trip; read them with [DataRead].
func args_from_dict(_args: Dictionary) -> void:
	pass


## Serializes the command as [code]{"type": ..., "args": {...}}[/code].
func to_dict() -> Dictionary:
	return {"type": String(type_id()), "args": args_to_dict()}


## Rebuilds a command from [method to_dict] output. Uses
## [method CommandRegistry.shared] unless [param registry] is given. Returns null
## (and reports an error) when the type is unknown.
static func from_dict(data: Dictionary, registry: CommandRegistry = null) -> SimCommand:
	var reg: CommandRegistry = registry if registry != null else CommandRegistry.shared()
	return reg.from_dict(data)


## Readable form for logs and test messages.
func _to_string() -> String:
	return "%s%s" % [type_id(), args_to_dict()]
