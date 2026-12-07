class_name InteriorLayout
extends RefCounted
## What an interior map's room looks like, read from the sim (GDD §7.2, §9.1):
## the floor tiles with their styles, and the wall segments along the room's
## edge with their styles and doors. Pure data for [InteriorRoom], so the
## near-wall rule can be tested headless.
## [codeblock]
## var layout: InteriorLayout = InteriorLayout.read(world, &"shack")
## layout.floor_rect                                # Rect2i(1, 1, 14, 10)
## InteriorLayout.near_sides(IsoMath.yaw_for_step(0))   # EAST | SOUTH bits
## [/codeblock]
## Conventions: tile (x, y) covers world X in [x, x + 1) and Z in [y, y + 1);
## north is -Z (y 0), east is +X. A wall segment sits on the edge between a
## wall tile and the floor tile next to it.

## Which wall of the room a segment belongs to.
enum Side { NORTH, EAST, SOUTH, WEST }
## Bit of [enum Side] in a near-sides mask.
const BIT: Array[int] = [1, 2, 4, 8]

## One wall segment, a tile long.
class Segment:
	extends RefCounted
	## The wall tile it belongs to.
	var cell: Vector2i = Vector2i.ZERO
	## The room side ([enum InteriorLayout.Side]).
	var side: int = 0
	## The style shown (painted or default), or null.
	var surface: SurfaceDef = null
	## True when the tile holds a door.
	var door: bool = false

## Bounding rectangle of the floor tiles.
var floor_rect: Rect2i = Rect2i()
## Every floor tile, row by row.
var floor_cells: Array[Vector2i] = []
## Floor style per floor tile (null when content has none).
var floor_surfaces: Array[SurfaceDef] = []
## Every wall segment, sides in [enum Side] order, then along the wall.
var segments: Array[Segment] = []


## Reads the room of interior map [param map_id] of [param world] (empty when
## the map is missing).
static func read(world: SimWorld, map_id: StringName) -> InteriorLayout:
	var layout: InteriorLayout = InteriorLayout.new()
	var grid: WorldGrid = world.map(map_id) if world != null else null
	if grid == null:
		return layout
	var first: bool = true
	for y: int in grid.size.y:
		for x: int in grid.size.x:
			if grid.terrain_at(x, y) != WorldGrid.Terrain.FLOOR:
				continue
			var cell: Vector2i = Vector2i(x, y)
			layout.floor_cells.append(cell)
			layout.floor_surfaces.append(RestaurantSystem.surface_at(world, map_id, cell))
			layout.floor_rect = Rect2i(cell, Vector2i.ONE) if first else layout.floor_rect.expand(cell + Vector2i.ONE)
			first = false
	var doors: Dictionary[Vector2i, bool] = {}
	for s: PlacedStructure in grid.structures():
		var b: BuildingDef = world.content.building(s.def_id)
		if b != null and b.kind == &"door":
			doors[s.origin] = true
	var steps: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for side: int in 4:
		for y: int in grid.size.y:
			for x: int in grid.size.x:
				var cell: Vector2i = Vector2i(x, y)
				var inner: Vector2i = cell - steps[side]
				if grid.terrain_at(x, y) != WorldGrid.Terrain.WALL or not grid.in_bounds(inner.x, inner.y):
					continue
				if grid.terrain_at(inner.x, inner.y) != WorldGrid.Terrain.FLOOR:
					continue
				var seg: Segment = Segment.new()
				seg.cell = cell
				seg.side = side
				seg.surface = RestaurantSystem.surface_at(world, map_id, cell)
				seg.door = doors.has(cell)
				layout.segments.append(seg)
	return layout


## The sides facing the camera at [param yaw_deg] (IsoCamera.yaw_deg), as a
## mask of [constant BIT]s: those walls are cut down to stubs (TECH §5). The
## camera sits at +X when sin(yaw) > 0 and at +Z when cos(yaw) > 0 (IsoMath),
## so at yaw 45 (step 0) the east and south walls are near.
static func near_sides(yaw_deg: float) -> int:
	var r: float = deg_to_rad(yaw_deg)
	var mask: int = 0
	mask |= BIT[Side.EAST] if sin(r) > 0.0 else BIT[Side.WEST]
	mask |= BIT[Side.SOUTH] if cos(r) > 0.0 else BIT[Side.NORTH]
	return mask
