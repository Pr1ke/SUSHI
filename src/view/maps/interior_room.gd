class_name InteriorRoom
extends Node3D
## The shell of a restaurant interior (GDD §7.2, ART §2, §4a): the painted
## floor, a dark plinth around it and the walls along the room's edge. The two
## walls facing the camera are cut down to 0.5 m stubs so the floor is always
## visible (TECH §5); [method set_near_sides] swaps them as the camera turns.
## Built from an [InteriorLayout] with palette-UV boxes ([PaletteBoxes]), in
## the look of the G1 kitchen frame (room.py): wood wainscot, a dark rail,
## cream plaster, a dark top beam.
## [codeblock]
## var room: InteriorRoom = InteriorRoom.new()
## add_child(room)
## room.build(InteriorLayout.read(world, &"shack"))
## room.set_near_sides(InteriorLayout.near_sides(camera.yaw_deg))
## [/codeblock]

## Full wall height (m), ART §2.
const WALL_H: float = 2.7
## Height of a cut-away near wall (m), ART §2.
const STUB_H: float = 0.5
## Wall thickness (m), standing just outside the floor edge.
const THICK: float = 0.16
## Top of the wainscot (m).
const WAINSCOT: float = 0.95
## Height of the door opening (m), ART §2 doors are 1.0 x 2.0 m.
const DOOR_H: float = 2.0
## Width of the door opening inside its 1 m tile.
const DOOR_W: float = 0.8
## How far the plinth reaches past the walls (m).
const PLINTH_OUT: float = 0.14
## Depth of the plinth below the floor (m).
const PLINTH_DEPTH: float = 0.3

## The near-sides mask shown (see [method InteriorLayout.near_sides]).
var near_mask: int = -1

var _layout: InteriorLayout = null
## Per side: [full mesh instance, stub mesh instance].
var _walls: Array[Array] = []
## Per corner (NW, NE, SE, SW): [full, stub].
var _posts: Array[Array] = []
## Noren curtains per side (only shown on full walls).
var _curtains: Array[Array] = [[], [], [], []]


## Builds the floor and both versions of every wall from [param layout].
func build(layout: InteriorLayout) -> void:
	for child: Node in get_children():
		child.free()
	_layout = layout
	_walls.clear()
	_posts.clear()
	_curtains = [[], [], [], []]
	var floor_node: MeshInstance3D = _mesh_node("Floor", _floor_mesh())
	floor_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side: int in 4:
		var full: MeshInstance3D = _mesh_node("Wall%d" % side, _wall_mesh(side, WALL_H))
		var stub: MeshInstance3D = _mesh_node("Wall%dStub" % side, _wall_mesh(side, STUB_H))
		_walls.append([full, stub])
	var r: Rect2 = Rect2(_layout.floor_rect)
	var corners: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i: int in 4:
		var dx: float = -THICK if i == 0 or i == 3 else 0.0
		var dz: float = -THICK if i <= 1 else 0.0
		var lo: Vector3 = Vector3(corners[i].x + dx - 0.02, 0.0, corners[i].y + dz - 0.02)
		var posts: Array = []
		for h: float in [WALL_H + 0.08, STUB_H + 0.06]:
			var st: SurfaceTool = PaletteBoxes.begin()
			PaletteBoxes.box(st, lo, lo + Vector3(THICK + 0.04, h, THICK + 0.04), "wood_dark", "wood_dark:0")
			posts.append(_mesh_node("Post%d" % i, PaletteBoxes.commit(st)))
		_posts.append(posts)
	_add_curtains()
	var mask: int = near_mask
	near_mask = -1
	set_near_sides(mask if mask >= 0 else InteriorLayout.near_sides(IsoMath.BASE_YAW_DEG))


## Shows the walls of [param mask]'s sides as stubs and the others at full
## height. A corner post is full when either of its walls is.
func set_near_sides(mask: int) -> void:
	if mask == near_mask or _walls.is_empty():
		near_mask = mask
		return
	near_mask = mask
	for side: int in 4:
		var near: bool = (mask & InteriorLayout.BIT[side]) != 0
		var pair: Array = _walls[side]
		var full_wall: Node3D = pair[0]
		var stub_wall: Node3D = pair[1]
		full_wall.visible = not near
		stub_wall.visible = near
		for c: Node3D in _curtains[side]:
			c.visible = not near
	for i: int in 4:
		var near_a: bool = (mask & InteriorLayout.BIT[i]) != 0              # NW: north, NE: east ...
		var near_b: bool = (mask & InteriorLayout.BIT[(i + 3) % 4]) != 0    # ... and the side before
		var full: bool = not (near_a and near_b)
		var posts: Array = _posts[i]
		var full_post: Node3D = posts[0]
		var stub_post: Node3D = posts[1]
		full_post.visible = full
		stub_post.visible = not full


## True when the wall of [param side] is drawn at full height.
func is_full(side: int) -> bool:
	if _walls.is_empty():
		return false
	var pair: Array = _walls[side]
	var full_wall: Node3D = pair[0]
	return full_wall.visible


func _mesh_node(node_name: String, mesh: ArrayMesh) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	add_child(mi)
	return mi


func _floor_mesh() -> ArrayMesh:
	var st: SurfaceTool = PaletteBoxes.begin()
	var r: Rect2 = Rect2(_layout.floor_rect)
	var out: float = THICK + PLINTH_OUT
	PaletteBoxes.box(st, Vector3(r.position.x - out, -PLINTH_DEPTH, r.position.y - out),
			Vector3(r.end.x + out, -0.004, r.end.y + out), "wood_dark:2", "wood_dark")
	for i: int in _layout.floor_cells.size():
		var c: Vector2i = _layout.floor_cells[i]
		var s: SurfaceDef = _layout.floor_surfaces[i]
		var a: String = s.swatches[0] if s != null and s.swatches.size() > 0 else "wood_light"
		var b: String = s.swatches[1] if s != null and s.swatches.size() > 1 else a
		if s != null and s.pattern == &"checker":
			for j: int in 2:
				for k: int in 2:
					var swatch: String = a if (c.x * 2 + k + c.y * 2 + j) % 2 == 0 else b
					PaletteBoxes.floor_quad(st, c.x + k * 0.5, c.y + j * 0.5, c.x + k * 0.5 + 0.5,
							c.y + j * 0.5 + 0.5, 0.0, swatch)
		else:
			# Boards running north-south, a quarter tile wide; every third one darker.
			for k: int in 4:
				var swatch: String = b if (c.x * 4 + k) % 3 == 1 else a
				PaletteBoxes.floor_quad(st, c.x + k * 0.25, c.y, c.x + k * 0.25 + 0.25, c.y + 1.0, 0.0, swatch)
	return PaletteBoxes.commit(st)


# The wall of `side` at height `h`, one segment per wall tile.
func _wall_mesh(side: int, h: float) -> ArrayMesh:
	var st: SurfaceTool = PaletteBoxes.begin()
	for seg: InteriorLayout.Segment in _layout.segments:
		if seg.side != side:
			continue
		var span: Vector2 = _span(seg)
		if seg.door:
			var gap: float = (1.0 - DOOR_W) * 0.5
			_segment(st, seg, span.x, span.x + gap, 0.0, h)
			_segment(st, seg, span.y - gap, span.y, 0.0, h)
			if h > DOOR_H:
				_segment(st, seg, span.x + gap, span.y - gap, DOOR_H, h)
			_door_frame(st, seg, span, minf(h, DOOR_H))
		else:
			_segment(st, seg, span.x, span.y, 0.0, h)
	return PaletteBoxes.commit(st)


# Start and end of a segment along its wall (x for north/south, z for east/west).
func _span(seg: InteriorLayout.Segment) -> Vector2:
	if seg.side == InteriorLayout.Side.NORTH or seg.side == InteriorLayout.Side.SOUTH:
		return Vector2(seg.cell.x, seg.cell.x + 1)
	return Vector2(seg.cell.y, seg.cell.y + 1)


# The box from `a` to `b` along the wall, from height y0 to y1, `grow` metres
# thicker on both faces.
func _wall_box(st: SurfaceTool, seg: InteriorLayout.Segment, a: float, b: float, y0: float, y1: float,
		side_ref: String, top_ref: String, grow: float = 0.0) -> void:
	var inner: float = 0.0
	var outer: float = 0.0
	match seg.side:
		InteriorLayout.Side.NORTH:
			inner = seg.cell.y + 1.0
			outer = inner - THICK
		InteriorLayout.Side.SOUTH:
			inner = seg.cell.y
			outer = inner + THICK
		InteriorLayout.Side.EAST:
			inner = seg.cell.x
			outer = inner + THICK
		_:
			inner = seg.cell.x + 1.0
			outer = inner - THICK
	var lo_d: float = minf(inner, outer) - grow
	var hi_d: float = maxf(inner, outer) + grow
	if seg.side == InteriorLayout.Side.NORTH or seg.side == InteriorLayout.Side.SOUTH:
		PaletteBoxes.box(st, Vector3(a, y0, lo_d), Vector3(b, y1, hi_d), side_ref, top_ref)
	else:
		PaletteBoxes.box(st, Vector3(lo_d, y0, a), Vector3(hi_d, y1, b), side_ref, top_ref)


# One piece of wall in the segment's style: wainscot or panelling, the rail,
# plaster, and the dark beam on top.
func _segment(st: SurfaceTool, seg: InteriorLayout.Segment, a: float, b: float, y0: float, y1: float) -> void:
	if b - a < 0.001:
		return
	var s: SurfaceDef = seg.surface
	var low: String = s.swatches[0] if s != null and s.swatches.size() > 0 else "wood_mid"
	var high: String = s.swatches[1] if s != null and s.swatches.size() > 1 else "hamachi_cream"
	var panel: bool = s != null and s.pattern == &"panel"
	var top_y: float = y1 - 0.08
	if y0 < WAINSCOT:
		var wains_top: float = minf(WAINSCOT, top_y)
		_wall_box(st, seg, a, b, y0, wains_top, low, low)
		if top_y > WAINSCOT + 0.05:
			_wall_box(st, seg, a, b, WAINSCOT, WAINSCOT + 0.05, "wood_dark" if not panel else high, "wood_dark:0", 0.02)
			_wall_box(st, seg, a, b, WAINSCOT + 0.05, top_y, low if panel else high, low if panel else high)
	else:
		_wall_box(st, seg, a, b, y0, top_y, low if panel else high, low if panel else high)
	_wall_box(st, seg, a, b, top_y, y1, "wood_dark", "wood_dark:0", 0.03)


# Door posts, the lintel and a threshold.
func _door_frame(st: SurfaceTool, seg: InteriorLayout.Segment, span: Vector2, h: float) -> void:
	var gap: float = (1.0 - DOOR_W) * 0.5
	_wall_box(st, seg, span.x + gap - 0.03, span.x + gap + 0.06, 0.0, h + 0.06, "wood_dark", "wood_dark:0", 0.03)
	_wall_box(st, seg, span.y - gap - 0.06, span.y - gap + 0.03, 0.0, h + 0.06, "wood_dark", "wood_dark:0", 0.03)
	if h >= DOOR_H:
		_wall_box(st, seg, span.x + gap, span.y - gap, DOOR_H, DOOR_H + 0.1, "wood_dark", "wood_dark:0", 0.03)
	_wall_box(st, seg, span.x + gap, span.y - gap, 0.0, 0.03, "wood_dark", "wood_dark:0", 0.04)


func _add_curtains() -> void:
	if not ModelLibrary.exists("decor_noren_curtain"):
		return
	for seg: InteriorLayout.Segment in _layout.segments:
		if not seg.door:
			continue
		var n: Node3D = ModelLibrary.instantiate("decor_noren_curtain")
		var c: Vector2 = Vector2(seg.cell) + Vector2(0.5, 0.5)
		match seg.side:
			InteriorLayout.Side.NORTH:
				n.position = Vector3(c.x, 0.0, seg.cell.y + 1.0 - THICK * 0.5)
			InteriorLayout.Side.SOUTH:
				n.position = Vector3(c.x, 0.0, seg.cell.y + THICK * 0.5)
			InteriorLayout.Side.EAST:
				n.position = Vector3(seg.cell.x + THICK * 0.5, 0.0, c.y)
				n.rotation_degrees.y = 90.0
			_:
				n.position = Vector3(seg.cell.x + 1.0 - THICK * 0.5, 0.0, c.y)
				n.rotation_degrees.y = 90.0
		n.scale = Vector3(DOOR_W, 1.0, 1.0)
		add_child(n)
		_curtains[seg.side].append(n)
