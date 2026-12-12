class_name NewGame
extends RefCounted
## Builds the world a new game starts with (CONTENT §13): every system, the
## starting coins, and every map of [code]data/map.json[/code] marked
## [code]start[/code] (the farm and the shack's interior, D4), with its owned
## plots, starting structures and painted areas. Restaurant state for the
## interior maps (name, hours, floor and wall styles) is created by
## [RestaurantSystem] from the map definitions.
## [codeblock]
## var world: SimWorld = NewGame.create_world(seed)
## world.map(NewGame.FARM).structures_of(&"round_tank")   # the empty starting tank
## [/codeblock]
## Deterministic: it reads only content, in file order, and allocates entity ids
## in that order, so the same content always gives the same state hash.
## Starting structures go through the same footprint checks as the player's
## ([Placement]) but are free and may be "not for sale" (the shack facade).
## Structures placed here push no events that survive: the event queue is
## cleared, so systems that track structures must also read the grid
## (for example on their first tick and after a load).

## Id of the farm map.
const FARM: StringName = &"farm"
## Id of the starter restaurant's interior map (the shack).
const SHACK: StringName = &"shack"


## A new-game world for [param p_seed]. [param p_content] replaces the shared
## content (tests). Problems in the starting layout are reported with push_error.
static func create_world(p_seed: int, p_content: ContentDB = null) -> SimWorld:
	var world: SimWorld = SimWorld.create_default(p_seed, p_content)
	var wallet: WalletSystem = WalletSystem.of(world)
	if wallet != null:
		wallet.coins = world.content.balance().starting_coins
	for def: MapDef in world.content.all_map_defs():
		if not def.start:
			continue
		for problem: String in build_map(world, def):
			push_error("NewGame: map '%s': %s" % [def.id, problem])
	var staff: StaffSystem = StaffSystem.of(world)
	if staff != null:
		staff.add_owner(world)
	world.events.begin_tick(world.tick)
	return world


## Adds the map of [param def] to [param world] with its starting plots,
## structures and areas. Returns the problems found (empty when the layout is
## valid); an invalid starting structure is skipped.
static func build_map(world: SimWorld, def: MapDef) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var grid: WorldGrid = WorldGrid.new(def.id, def.size, def.kind, def.plot_size)
	if not grid.set_all_terrain(def.terrain):
		problems.append("terrain doesn't match the map size")
	for plot: Vector2i in def.start_owned_plots:
		grid.set_plot_owned(plot, true)
	world.add_map(grid)
	var placements: Array[MapPlacement] = []
	placements.append_array(def.start_structures)
	placements.append_array(def.start_areas)
	for p: MapPlacement in placements:
		var pdef: PlaceableDef = world.content.placeable(p.def_id)
		if pdef == null:
			problems.append("unknown building \"%s\"" % p.def_id)
			continue
		var rect: Rect2i = Rect2i(p.origin, p.area_size) if p.is_area() \
				else WorldGrid.footprint_rect(p.origin, pdef.size, p.rotation)
		var reason: String = Placement.check_footprint(world, grid, pdef, rect)
		if not reason.is_empty():
			problems.append("%s at %s: %s" % [p.def_id, rect, reason])
			continue
		Placement.build(world, grid, pdef, rect, p.rotation, p.interior_map)
	return problems
