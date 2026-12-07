class_name PaletteBoxes
extends RefCounted
## Code-built boxes and quads with palette-atlas UVs (ART §3), for meshes that
## depend on game state: interior floors and walls (M1-09). Each face takes one
## palette ref ("name" or "name:tone"), so the shared toon material, the
## PixelDetail patterns (wood grain, stone speckle, plaster) and the dithered
## bands apply exactly as on the Blender models.
## [codeblock]
## var st: SurfaceTool = PaletteBoxes.begin()
## PaletteBoxes.box(st, Vector3(0, 0, 0), Vector3(1, 2.7, 0.2), "hamachi_cream", "wood_dark")
## var mesh: ArrayMesh = PaletteBoxes.commit(st)   # material: ToonMaterials.TOON
## [/codeblock]


## A SurfaceTool ready for triangles.
static func begin() -> SurfaceTool:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## The mesh of [param st] with the shared toon material, or null when nothing
## was added.
static func commit(st: SurfaceTool) -> ArrayMesh:
	var mesh: ArrayMesh = st.commit()
	if mesh.get_surface_count() == 0:
		return null
	mesh.surface_set_material(0, ToonMaterials.get_material(ToonMaterials.TOON))
	return mesh


## An axis-aligned box from corner [param lo] to [param hi]: the top face in
## [param top], the four sides in [param side] (the bottom is left open: these
## boxes stand on something).
static func box(st: SurfaceTool, lo: Vector3, hi: Vector3, side: String, top: String = "") -> void:
	var t: String = top if not top.is_empty() else side
	quad(st, [Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z),
			Vector3(lo.x, hi.y, hi.z)], Vector3.UP, t)
	quad(st, [Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z),
			Vector3(lo.x, hi.y, hi.z)], Vector3.BACK, side)
	quad(st, [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z),
			Vector3(lo.x, hi.y, lo.z)], Vector3.FORWARD, side)
	quad(st, [Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z),
			Vector3(hi.x, hi.y, lo.z)], Vector3.RIGHT, side)
	quad(st, [Vector3(lo.x, lo.y, lo.z), Vector3(lo.x, lo.y, hi.z), Vector3(lo.x, hi.y, hi.z),
			Vector3(lo.x, hi.y, lo.z)], Vector3.LEFT, side)


## A horizontal quad at height [param y] over the rectangle [param x0]..[param x1]
## × [param z0]..[param z1], facing up.
static func floor_quad(st: SurfaceTool, x0: float, z0: float, x1: float, z1: float, y: float, swatch: String) -> void:
	quad(st, [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)], Vector3.UP, swatch)


## Adds a quad with a flat normal and one palette swatch. [param facing] only
## picks the front side; the winding follows Godot's clockwise-front convention
## (the same as ToonTiles).
static func quad(st: SurfaceTool, p: Array[Vector3], facing: Vector3, swatch: String) -> void:
	var normal: Vector3 = (p[1] - p[0]).cross(p[2] - p[0]).normalized()
	if normal.dot(facing) < 0.0:
		normal = -normal
	var order: PackedInt32Array = [0, 1, 2, 0, 2, 3]
	if (p[1] - p[0]).cross(p[2] - p[0]).dot(normal) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	var uv: Vector2 = Palette.uv_ref(swatch)
	for i: int in order:
		st.set_normal(normal)
		st.set_uv(uv)
		st.set_color(Color.WHITE)
		st.add_vertex(p[i])
