class_name Placement
extends RefCounted
## Placement rules shared by [PlaceStructureCommand], [PaintAreaCommand] and the
## starting-map builder ([NewGame]) (TECH §4.1). Every check returns "" when it
## passes, otherwise a short reason for the player.
##
## Order of checks, so a footprint gets the most useful reason:
## [br]1. the map exists, the definition exists and is for sale and unlocked;
## [br]2. the footprint lies on the map;
## [br]3. every tile has a terrain the definition allows;
## [br]4. every tile is owned (farm plots; interiors count as owned);
## [br]5. no tile is taken: never on the same layer, and on another layer only
##    when both definitions list each other's layer in
##    [member PlacementSpec.stacks_with];
## [br]6. the player can pay ([WalletSystem]).


## Checks that [param def_id] names something the player may build now:
## known, has a price ([method PlaceableDef.has_cost]) and is unlocked.
static func check_buildable(def: PlaceableDef, def_id: StringName) -> String:
	if def == null:
		return "Unknown building \"%s\"" % def_id
	if not def.has_cost():
		return "%s is not for sale" % def.name
	if def.unlock != &"start":
		return "%s is not unlocked yet" % def.name   # research arrives in M3
	return ""


## Checks bounds, terrain, ownership and overlaps of [param def] covering
## [param rect] on [param grid] (steps 2 to 5 above).
static func check_footprint(world: SimWorld, grid: WorldGrid, def: PlaceableDef, rect: Rect2i) -> String:
	if not grid.contains_rect(rect):
		return "Outside the map"
	var spec: PlacementSpec = def.placement
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			var terrain: int = grid.terrain_at(x, y)
			if not spec.allows_terrain(terrain):
				return "%s can't be built on %s" % [def.name, WorldGrid.terrain_name(terrain)]
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			if not grid.is_tile_owned(x, y):
				return "You don't own this land"
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			var blocker: String = _check_tile(world, grid, spec, x, y)
			if not blocker.is_empty():
				return blocker
	return ""


## Checks the wallet can pay [param amount] coins (step 6).
static func check_cost(world: SimWorld, amount: int) -> String:
	if WalletSystem.can_afford(world, amount):
		return ""
	return "Not enough coins (needs %d, you have %d)" % [amount, WalletSystem.balance(world)]


## Puts a new structure on [param grid] (no validation): allocates its entity
## (kind = the definition id), adds it, and pushes [code]structure_placed[/code].
static func build(world: SimWorld, grid: WorldGrid, def: PlaceableDef, rect: Rect2i, rotation: int,
		interior_map_id: StringName = &"") -> PlacedStructure:
	var s: PlacedStructure = PlacedStructure.new()
	s.id = world.entities.create(def.id)
	s.def_id = def.id
	s.origin = rect.position
	s.size = rect.size
	s.rotation = posmod(rotation, 4)
	s.layer = def.placement.layer_index
	s.interior_map_id = interior_map_id
	grid.add_structure(s)
	world.events.push(&"structure_placed", s.id, {"map": String(grid.id), "def": String(def.id),
			"origin": s.origin, "size": s.size, "rotation": s.rotation})
	return s


static func _check_tile(world: SimWorld, grid: WorldGrid, spec: PlacementSpec, x: int, y: int) -> String:
	for layer: int in WorldGrid.LAYER_NAMES.size():
		var other_id: int = grid.occupant(layer, x, y)
		if other_id == EntityStore.NONE:
			continue
		var other: PlacedStructure = grid.structure(other_id)
		var other_def: PlaceableDef = world.content.placeable(other.def_id) if other != null else null
		var other_name: String = other_def.name if other_def != null else "something"
		if layer == spec.layer_index:
			return "Blocked by %s" % other_name
		if not spec.stacks_on(layer) or other_def == null or not other_def.placement.stacks_on(spec.layer_index):
			return "Blocked by %s" % other_name
	return ""
