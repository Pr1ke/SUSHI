class_name GridTestSupport
extends RefCounted
## Test worlds with small hand-made maps (M0-05).
##
## [method small_world] is a full default world (wallet included, real content)
## with one 16 × 16 outdoor map [code]&"test"[/code] in 8 × 8 plots:
## - every column x 0-1 is shallow, x 2-3 is sand, the rest is land;
## - a rock at (5, 2) and a road on row y 7, x 4-7;
## - plot (0, 0) = tiles 0-7 × 0-7 is owned; plots (1, 0), (0, 1), (1, 1) are not.

## Id of the small test map.
const MAP: StringName = &"test"
## Coins the small world starts with.
const COINS: int = 10000


## A default world with the small map and [constant COINS] coins.
static func small_world(content: ContentDB = null, world_seed: int = 7) -> SimWorld:
	var world: SimWorld = SimWorld.create_default(world_seed, content)
	world.add_map(small_map())
	WalletSystem.of(world).coins = COINS
	return world


## The small map on its own (see the class notes).
static func small_map(map_id: StringName = MAP) -> WorldGrid:
	var grid: WorldGrid = WorldGrid.new(map_id, Vector2i(16, 16), WorldGrid.KIND_OUTDOOR, 8)
	for y: int in 16:
		grid.set_terrain(0, y, WorldGrid.Terrain.SHALLOW)
		grid.set_terrain(1, y, WorldGrid.Terrain.SHALLOW)
		grid.set_terrain(2, y, WorldGrid.Terrain.SAND)
		grid.set_terrain(3, y, WorldGrid.Terrain.SAND)
	grid.set_terrain(5, 2, WorldGrid.Terrain.ROCK)
	for x: int in range(4, 8):
		grid.set_terrain(x, 7, WorldGrid.Terrain.ROAD)
	grid.set_plot_owned(Vector2i(0, 0), true)
	return grid


## Applies [param command] through a real tick and returns the rejection reason
## ("" when it was applied).
static func run(world: SimWorld, command: SimCommand) -> String:
	world.commands.push(command)
	world.step()
	for e: SimEvent in world.events.of_type(CommandSystem.EVENT_REJECTED):
		var reason: String = DataRead.as_string(e.data.get("reason"))
		return reason
	return ""


## Content = the real data plus extra [code]buildings.json[/code] entries.
static func content_with_buildings(extra: Array[Dictionary]) -> ContentDB:
	return content_with({"buildings.json": extra})


## Content = the real data with [param extra_by_file] entries appended to the
## listed data files, keyed by file name ([code]{"machines.json": [...]}[/code]).
static func content_with(extra_by_file: Dictionary) -> ContentDB:
	var texts: Dictionary[String, String] = ContentLoader.read_dir(ContentDB.DATA_DIR)
	for file: String in extra_by_file:
		var entries: Array = DataRead.as_array(JSON.parse_string(texts[file]))
		for entry: Variant in DataRead.as_array(extra_by_file[file]):
			entries.append(entry)
		texts[file] = JSON.stringify(entries)
	return ContentDB.from_texts(texts)
