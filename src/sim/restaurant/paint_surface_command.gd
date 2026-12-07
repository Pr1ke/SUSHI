class_name PaintSurfaceCommand
extends RestaurantCommand
## Paints a floor or wall style over a rectangle of a restaurant's interior map
## (GDD §9.1). A floor style covers only the floor tiles of the rectangle, a
## wall style only its wall tiles; other tiles keep their style. The outer
## walls themselves are terrain, fixed by the room size: painting never adds
## or removes a wall.
## [codeblock]
## SimDriver.push_command(PaintSurfaceCommand.new(&"shack", &"wood_panel", Rect2i(0, 0, 16, 1)))
## {"type": "paint_surface", "args": {"map": "shack", "surface": "stone_tiles", "x": 1, "y": 1, "w": 14, "h": 3}}
## [/codeblock]
## Price: [member SurfaceDef.cost] per tile painted. Pushes
## [code]surface_painted[/code] {map, surface, tiles, rect} and, when it costs
## something, [code]coins_changed[/code].

## Id of the [SurfaceDef].
var surface_id: StringName = &""
## The tiles to paint.
var rect: Rect2i = Rect2i()


## A command painting [param p_surface] over [param p_rect] of map [param p_map].
func _init(p_map: StringName = &"", p_surface: StringName = &"", p_rect: Rect2i = Rect2i()) -> void:
	map_id = p_map
	surface_id = p_surface
	rect = p_rect


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"paint_surface"


## The tiles it would paint (empty when the command is invalid).
func cells(world: SimWorld) -> Array[Vector2i]:
	var grid: WorldGrid = world.map(map_id)
	var surface: SurfaceDef = world.content.surface(surface_id)
	if grid == null or surface == null:
		return []
	return RestaurantSystem.matching_cells(grid, surface, rect)


## The total price in coins.
func total_cost(world: SimWorld) -> int:
	var surface: SurfaceDef = world.content.surface(surface_id)
	return surface.cost * cells(world).size() if surface != null else 0


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = check_restaurant(world)
	if not reason.is_empty():
		return reason
	var surface: SurfaceDef = world.content.surface(surface_id)
	if surface == null:
		return "Unknown style \"%s\"" % surface_id
	if surface.unlock != &"start":
		return "%s is not unlocked yet" % surface.name
	if rect.size.x <= 0 or rect.size.y <= 0:
		return "The area is empty"
	if not world.map(map_id).contains_rect(rect):
		return "Outside the room"
	if cells(world).is_empty():
		return "No %s tiles there" % surface.kind
	return Placement.check_cost(world, total_cost(world))


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var surface: SurfaceDef = world.content.surface(surface_id)
	var cost: int = total_cost(world)
	var painted: int = RestaurantSystem.paint_surface(world, restaurant_state(world), surface, rect)
	WalletSystem.spend(world, cost, type_id())
	world.events.push(RestaurantSystem.EVENT_SURFACE_PAINTED, EntityStore.NONE, {"map": String(map_id),
			"surface": String(surface_id), "tiles": painted,
			"rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y]})


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "surface": String(surface_id), "x": rect.position.x, "y": rect.position.y,
			"w": rect.size.x, "h": rect.size.y}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	surface_id = DataRead.as_string_name(args.get("surface"))
	rect = Rect2i(DataRead.as_int(args.get("x")), DataRead.as_int(args.get("y")),
			DataRead.as_int(args.get("w")), DataRead.as_int(args.get("h")))
