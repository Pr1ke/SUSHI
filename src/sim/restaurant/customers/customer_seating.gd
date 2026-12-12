class_name CustomerSeating
extends RefCounted
## Seat and queue helpers (M1-10 design §4): the seats of a seating structure,
## which seats the groups hold, which seats a group takes, the entry tile next
## to the door and the queue line behind it. Pure helpers over the world state;
## the flow that calls them (P04b) lives in CustomerFlow.

## 4-neighbours in N, E, S, W order (x east, y south).
const NEIGHBOURS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]


## The seats of [param structure] in [member BuildingDef.seat_tiles] order, each
## with its rotated cell, its facing (toward the first 4-neighbour inside the
## rect that is not a seat tile) and its approach tiles (the 4-neighbours outside
## the rect, the one opposite the facing first, then N, E, S, W).
static func seats_of(world: SimWorld, structure: PlacedStructure) -> Array[Seat]:
    var out: Array[Seat] = []
    var def: BuildingDef = world.content.building(structure.def_id)
    if def == null or def.seat_tiles.is_empty():
        return out
    var rect: Rect2i = structure.rect()
    var seat_cells: Dictionary = {}
    for i: int in def.seat_tiles.size():
        var cell: Vector2i = structure.origin + WorldGrid.rotate_offset(def.seat_tiles[i], def.size, structure.rotation)
        seat_cells[cell] = i
    for cell: Vector2i in seat_cells:
        var seat: Seat = Seat.new()
        seat.structure = structure.id
        seat.index = seat_cells[cell]
        seat.kind = def.seat_kind
        seat.cell = cell
        seat.facing = _facing_of(cell, rect, seat_cells)
        seat.approach = _approach_of(cell, rect, seat.facing)
        out.append(seat)
    out.sort_custom(func(a: Seat, b: Seat) -> bool: return a.index < b.index)
    return out


## The seat indexes the groups of [param r] hold: structure id → the taken
## indexes. A group holds its seats from TO_SEAT on; a LEAVING group has
## released them already (design §4: free a group's seats when it enters LEAVING).
static func taken(r: RestaurantState) -> Dictionary:
    var out: Dictionary = {}
    for g: CustomerGroup in r.groups:
        if g.seat_structure == 0:
            continue
        if g.state != CustomerGroup.TO_SEAT and g.state != CustomerGroup.ORDERING \
                and g.state != CustomerGroup.WAITING and g.state != CustomerGroup.EATING:
            continue
        var indexes: Array = out.get(g.seat_structure, [] as Array[int])
        for index: int in g.seat_indexes:
            indexes.append(index)
        out[g.seat_structure] = indexes
    return out


## The seats [param group] takes, as [code]{"structure": id, "indexes": [...]},
## or [code]{}[/code] when nothing fits (design §4): tables are exclusive,
## counters shared; candidates rank by the seat kind's place in the segment's
## seat list, then fewest free seats (best fit), then structure id; counter
## seats are the lowest run of consecutive free seats, else the lowest free
## indexes; every chosen seat needs a walkable approach tile reachable from
## [param entry].
static func find_seats(world: SimWorld, r: RestaurantState, grid: WorldGrid, path_grid: PathGrid,
        group: CustomerGroup, entry: Vector2i) -> Dictionary:
    var segment: CustomerDef = world.content.customer(group.segment)
    var preferred: Array[StringName] = segment.seats if segment != null else []
    var held: Dictionary = taken(r)
    var options: Array[Dictionary] = []
    for s: PlacedStructure in grid.structures():
        var def: BuildingDef = world.content.building(s.def_id)
        if def == null or def.kind != &"seating":
            continue
        var seats: Array[Seat] = seats_of(world, s)
        if seats.is_empty():
            continue
        var free: Array[Seat] = []
        for seat: Seat in seats:
            if not (held.get(s.id, [] as Array[int]) as Array[int]).has(seat.index):
                free.append(seat)
        var is_counter_like: bool = seats[0].kind == &"counter" or seats[0].kind == &"belt"
        if not is_counter_like and free.size() != seats.size():
            continue                                  # a table with any taken seat is not free
        if free.size() < group.size():
            continue
        options.append({"structure": s.id, "kind": seats[0].kind, "free": free, "size": free.size()})
    options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
        var rank_a: int = _kind_rank(preferred, a.kind)
        var rank_b: int = _kind_rank(preferred, b.kind)
        if rank_a != rank_b:
            return rank_a < rank_b
        if a.size != b.size:
            return a.size < b.size
        if a.structure != b.structure:
            return a.structure < b.structure
        return false)
    for option: Dictionary in options:
        var free: Array[Seat] = option.free
        var indexes: Array[int] = _choose_indexes(free, group.size())
        var reachable: bool = true
        for index: int in indexes:
            var seat: Seat = free[index]
            if seat.approach.is_empty() or path_grid.find_path(entry, seat.approach[0]).is_empty():
                reachable = false
                break
        if reachable:
            return {"structure": option.structure, "indexes": indexes}
    return {}


## The walkable 4-neighbour of the map's door structure in N, E, S, W order,
## or [code](-1, -1)[/code] when the map has no door or nothing walkable around it.
static func entry_tile(world: SimWorld, grid: WorldGrid, path_grid: PathGrid) -> Vector2i:
    if path_grid == null:
        return Vector2i(-1, -1)
    for s: PlacedStructure in grid.structures():
        var def: BuildingDef = world.content.building(s.def_id)
        if def == null or def.kind != &"door":
            continue
        for neighbour: Vector2i in NEIGHBOURS:
            var cell: Vector2i = s.origin + neighbour
            if path_grid.is_walkable(cell):
                return cell
    return Vector2i(-1, -1)


## Up to [param count] queue tiles starting at [param entry]: each next tile
## steps west if walkable and not already in the line, else north, else east;
## it stops when stuck (design §4). In the shack: row 10 from x 12 down to x 5.
static func queue_tiles(path_grid: PathGrid, entry: Vector2i, count: int) -> Array[Vector2i]:
    var out: Array[Vector2i] = []
    if entry.x < 0 or count <= 0:
        return out
    var cell: Vector2i = entry
    while out.size() < count:
        out.append(cell)
        var next: Vector2i = _queue_step(path_grid, cell, out)
        if next == Vector2i(-1, -1) or out.has(next):
            break
        cell = next
    return out


# --- helpers --------------------------------------------------------------------------


## The place of [param kind] in [param preferred]: its index, or the list size
## plus 1 when absent ([code]any[/code] matches every kind and ranks first).
static func _kind_rank(preferred: Array[StringName], kind: StringName) -> int:
    if preferred.has(&"any"):
        return 0
    var index: int = preferred.find(kind)
    return index if index >= 0 else preferred.size() + 1


## The seat indexes a group of [param group_size] takes among the free seats:
## the lowest-index run of consecutive free indexes of that length, else the
## lowest free indexes (design §4). [param free] is in index order.
static func _choose_indexes(free: Array[Seat], group_size: int) -> Array[int]:
    var indexes: Array[int] = []
    for seat: Seat in free:
        indexes.append(seat.index)
    var run: Array[int] = []
    var best: Array[int] = []
    for index: int in indexes:
        if not run.is_empty() and index == run[run.size() - 1] + 1:
            run.append(index)
        else:
            run = [index]
            if run.size() == group_size:
                best = run.duplicate()
                break
    if best.is_empty():
        for i: int in mini(group_size, indexes.size()):
            best.append(indexes[i])
    return best


## The 4-neighbour inside the rect that is not a seat tile (N, E, S, W order),
## or ZERO when every neighbour is a seat or outside.
static func _facing_of(cell: Vector2i, rect: Rect2i, seat_cells: Dictionary) -> Vector2:
    for neighbour: Vector2i in NEIGHBOURS:
        var target: Vector2i = cell + neighbour
        if rect.has_point(target) and not seat_cells.has(target):
            return Vector2(neighbour)
    return Vector2.ZERO


## The 4-neighbours of [param cell] outside [param rect]: the one opposite
## [param facing] first, then N, E, S, W.
static func _approach_of(cell: Vector2i, rect: Rect2i, facing: Vector2) -> Array[Vector2i]:
    var opposite: Vector2i = Vector2i(-facing.x, -facing.y)
    var candidates: Array[Vector2i] = []
    if opposite != Vector2i.ZERO:
        candidates.append(opposite)
    for neighbour: Vector2i in NEIGHBOURS:
        if not candidates.has(neighbour):
            candidates.append(neighbour)
    var out: Array[Vector2i] = []
    for candidate: Vector2i in candidates:
        var target: Vector2i = cell + candidate
        if not rect.has_point(target):
            out.append(target)
    return out


## The next queue tile after [param cell]: west, north or east, whichever is
## walkable and new; [code](-1, -1)[/code] when stuck (design §4).
static func _queue_step(path_grid: PathGrid, cell: Vector2i, line: Array[Vector2i]) -> Vector2i:
    for step: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0)]:
        var target: Vector2i = cell + step
        if path_grid.is_walkable(target) and not line.has(target):
            return target
    return Vector2i(-1, -1)
