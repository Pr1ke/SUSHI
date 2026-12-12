class_name RestaurantSystem
extends SimSystem
## The restaurants (TECH §3.3 slot 11, §4.5): one [RestaurantState] per
## interior map, keyed by map id. M1-09 builds the record (name, opening hours,
## menu, floor and wall styles) and the open/closed state; customers (M1-10)
## and the kitchen line (M1-11) extend this system.
## [codeblock]
## var rs: RestaurantSystem = RestaurantSystem.of(world)
## rs.restaurant(&"shack").name                     # "The old shack"
## RestaurantSystem.is_open_now(world, &"shack")    # from the clock, right now
## RestaurantSystem.surface_at(world, &"shack", Vector2i(3, 2)).id   # &"stone_tiles"
## [/codeblock]
## A restaurant appears for every interior map of the world on the first tick
## that sees it (or when a command touches it first), set up from its
## [MapDef]: name, [code]start_surfaces[/code], the default opening hours
## ([code]balance.json[/code] restaurant), and every dish unlocked at the start
## on the menu. The sim never knows which map the view shows: every restaurant
## updates every tick.
##
## Events (entity 0, data always has [code]map[/code]):
## [code]restaurant_opened[/code] / [code]restaurant_closed[/code] when the clock
## crosses an opening-hours boundary; [code]restaurant_renamed[/code] {name};
## [code]opening_hours_changed[/code] {hours: "11:00-14:30, ..."};
## [code]surface_painted[/code] {surface, tiles, rect: [x, y, w, h]}.

## System id (and save key).
const ID: StringName = &"restaurant"
## Pushed when a restaurant opens (the clock enters an opening window).
const EVENT_OPENED: StringName = &"restaurant_opened"
## Pushed when a restaurant closes.
const EVENT_CLOSED: StringName = &"restaurant_closed"
## Pushed by [RenameRestaurantCommand].
const EVENT_RENAMED: StringName = &"restaurant_renamed"
## Pushed by [SetOpeningHoursCommand].
const EVENT_HOURS_CHANGED: StringName = &"opening_hours_changed"
## Pushed by [PaintSurfaceCommand].
const EVENT_SURFACE_PAINTED: StringName = &"surface_painted"

var _restaurants: Dictionary[StringName, RestaurantState] = {}
var _seen_maps: int = -1
## The clock's total minutes when [method fast_forward] started (design §9):
## the 1-minute sub-steps replay the minutes between here and the end of the
## step. Refreshed by [method _sync] every tick and fast-forward step.
var _ff_start_total: float = 0.0
## Per interior map: the walkability grid the seating helpers use (built lazily,
## dropped on a structure event of that map; never saved).
var _path_grids: Dictionary[StringName, PathGrid] = {}


## The PathGrid of [param map_id] for the seating helpers: built on first use,
## dropped when a [code]structure_placed[/code] or [code]structure_removed[/code]
## event of that map is seen (design §4). Never saved. Null for an unknown map.
func path_grid(world: SimWorld, map_id: StringName) -> PathGrid:
	for e: SimEvent in world.events.items():
		if e.type != &"structure_placed" and e.type != &"structure_removed":
			continue
		if DataRead.as_string_name(e.data.get("map")) == map_id:
			_path_grids.erase(map_id)
	if not _path_grids.has(map_id):
		var built: PathGrid = PathGrid.build(world, map_id)
		if built == null:
			return null
		_path_grids[map_id] = built
	return _path_grids[map_id]


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return ID


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.RESTAURANT


## Creates restaurants for new interior maps and updates open/closed.
func tick(world: SimWorld, dt_min: float) -> void:
	_sync(world)
	_update_open(world)
	var minute: int = world.clock.minute_of_day_whole()
	for map_id: StringName in restaurant_ids():
		var r: RestaurantState = _restaurants[map_id]
		CustomerFlow.step(world, self, r, dt_min, minute)


## Same as [method tick]: opening hours are exact at any step length, and the
## customer flow runs in 1-minute sub-steps so arrivals, timers and walking stay
## exact (design §9). The clock has already moved to the end of the step, so the
## sub-steps replay the minutes it passed (the open state flips at the right
## minute, [method _set_open]).
func fast_forward(world: SimWorld, dt_min: float) -> void:
	_sync(world)
	var start: float = _ff_start_total
	var elapsed: float = 0.0
	while elapsed < dt_min - 1e-9:
		var step_min: float = minf(1.0, dt_min - elapsed)
		var minute: int = posmod(int(floori(start + elapsed + step_min)),
				GameClock.HOURS_PER_DAY * 60)
		for map_id: StringName in restaurant_ids():
			var r: RestaurantState = _restaurants[map_id]
			_set_open(world, map_id, r, RestaurantHours.is_open(r.opening_hours, minute))
			CustomerFlow.step(world, self, r, step_min, minute)
		elapsed += step_min


## See [method SimSystem.save_state].
func save_state() -> Dictionary:
	var list: Array = []
	for map_id: StringName in restaurant_ids():
		list.append(_restaurants[map_id].to_dict())
	return {"restaurants": list}


## See [method SimSystem.load_state].
func load_state(data: Dictionary) -> void:
	_restaurants.clear()
	_seen_maps = -1
	_path_grids.clear()
	for value: Variant in DataRead.as_array(data.get("restaurants")):
		var r: RestaurantState = RestaurantState.from_dict(DataRead.as_dict(value))
		if not r.map_id.is_empty():
			_restaurants[r.map_id] = r


# --- queries --------------------------------------------------------------------

## The restaurant system of [param world], or null (bare test worlds).
static func of(world: SimWorld) -> RestaurantSystem:
	return world.system(ID) as RestaurantSystem


## The restaurant of interior map [param map_id], or null when it has none yet.
func restaurant(map_id: StringName) -> RestaurantState:
	return _restaurants.get(map_id, null)


## Map ids of every restaurant, sorted.
func restaurant_ids() -> Array[StringName]:
	var names: Array[String] = []
	for key: StringName in _restaurants:
		names.append(String(key))
	names.sort()
	var out: Array[StringName] = []
	for n: String in names:
		out.append(StringName(n))
	return out


## True when [param map_id] is a restaurant open at this moment of
## [param world]'s clock (doesn't wait for the next tick).
static func is_open_now(world: SimWorld, map_id: StringName) -> bool:
	var r: RestaurantState = peek(world, map_id)
	return r != null and RestaurantHours.is_open(r.opening_hours, world.clock.minute_of_day_whole())


## The restaurant of [param map_id] without registering it: the existing one,
## or a fresh one set up from content when the map is an interior the system
## hasn't seen yet, or null. For validation and views; never changes the world.
static func peek(world: SimWorld, map_id: StringName) -> RestaurantState:
	var system: RestaurantSystem = of(world)
	if system != null and system._restaurants.has(map_id):
		return system._restaurants[map_id]
	var grid: WorldGrid = world.map(map_id)
	if grid == null or grid.kind != WorldGrid.KIND_INTERIOR:
		return null
	return create(world, grid)


## The style shown on [param cell] of interior map [param map_id]: the painted
## one, else the default of the tile's kind (floor or wall). Null off the map,
## on tiles that are neither floor nor wall, or when content has no default.
static func surface_at(world: SimWorld, map_id: StringName, cell: Vector2i) -> SurfaceDef:
	var grid: WorldGrid = world.map(map_id)
	var r: RestaurantState = peek(world, map_id)
	if grid == null or r == null or not grid.in_bounds(cell.x, cell.y):
		return null
	var kind: StringName = surface_kind(grid.terrain_at(cell.x, cell.y))
	if kind.is_empty():
		return null
	var painted: SurfaceDef = world.content.surface(r.surfaces.painted_at(cell))
	return painted if painted != null else world.content.default_surface(kind)


## The surface kind tiles of [param terrain] take: [code]floor[/code],
## [code]wall[/code], or [code]&""[/code] (not paintable).
static func surface_kind(terrain: int) -> StringName:
	if terrain == WorldGrid.Terrain.FLOOR:
		return &"floor"
	if terrain == WorldGrid.Terrain.WALL:
		return &"wall"
	return &""


# --- actions --------------------------------------------------------------------

## The restaurant of [param map_id], created and registered when the map is an
## interior that has none yet; null for other maps. For command [code]apply[/code].
func ensure(world: SimWorld, map_id: StringName) -> RestaurantState:
	if _restaurants.has(map_id):
		return _restaurants[map_id]
	var grid: WorldGrid = world.map(map_id)
	if grid == null or grid.kind != WorldGrid.KIND_INTERIOR:
		return null
	var r: RestaurantState = create(world, grid)
	_restaurants[map_id] = r
	return r


## Paints [param surface] on the tiles of [param rect] whose kind matches it
## (floor styles on floor, wall styles on wall). Returns the number of tiles
## painted. No validation ([PaintSurfaceCommand] checks first).
static func paint_surface(world: SimWorld, r: RestaurantState, surface: SurfaceDef, rect: Rect2i) -> int:
	var grid: WorldGrid = world.map(r.map_id)
	var painted: int = 0
	for cell: Vector2i in matching_cells(grid, surface, rect):
		r.surfaces.paint(cell, surface.id)
		painted += 1
	return painted


## The tiles of [param rect] on [param grid] that [param surface] may cover.
static func matching_cells(grid: WorldGrid, surface: SurfaceDef, rect: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r: Rect2i = rect.intersection(Rect2i(Vector2i.ZERO, grid.size))
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			if surface_kind(grid.terrain_at(x, y)) == surface.kind:
				out.append(Vector2i(x, y))
	return out


## A new restaurant for interior [param grid], set up from content (see the
## class notes). Not registered.
static func create(world: SimWorld, grid: WorldGrid) -> RestaurantState:
	var r: RestaurantState = RestaurantState.new()
	r.map_id = grid.id
	var def: MapDef = world.content.map_def(grid.id)
	r.name = def.name if def != null else String(grid.id)
	r.opening_hours = RestaurantHours.sorted(world.content.balance().opening_hours)
	for dish: DishDef in world.content.all_dishes():
		if dish.unlock == &"start":
			r.menu.append(dish.id)
	r.surfaces = InteriorSurfaces.new(grid.size)
	if def != null:
		for i: int in def.start_surface_ids.size():
			var surface: SurfaceDef = world.content.surface(def.start_surface_ids[i])
			if surface != null:
				paint_surface(world, r, surface, def.start_surface_rects[i])
	r.is_open = RestaurantHours.is_open(r.opening_hours, world.clock.minute_of_day_whole())
	return r


# Registers restaurants for interior maps that appeared since the last check.
func _sync(world: SimWorld) -> void:
	_ff_start_total = world.clock.total_minutes()
	if _seen_maps == world.maps.size():
		return
	_seen_maps = world.maps.size()
	for map_id: StringName in world.map_ids():
		ensure(world, map_id)


func _update_open(world: SimWorld) -> void:
	var minute: int = world.clock.minute_of_day_whole()
	for map_id: StringName in restaurant_ids():
		_set_open(world, map_id, _restaurants[map_id], RestaurantHours.is_open(_restaurants[map_id].opening_hours, minute))


## Flips [param r] to [param open], pushing the opened/closed event; when a
## restaurant closes, the QUEUED groups go home ([method CustomerFlow.close],
## design §5). Used by [method tick] and [method fast_forward].
func _set_open(world: SimWorld, map_id: StringName, r: RestaurantState, open: bool) -> void:
	if open == r.is_open:
		return
	r.is_open = open
	world.events.push(EVENT_OPENED if open else EVENT_CLOSED, EntityStore.NONE,
			{"map": String(map_id), "time": world.clock.time_string()})
	if not open:
		CustomerFlow.close(world, self, r)
