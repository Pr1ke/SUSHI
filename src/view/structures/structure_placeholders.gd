class_name StructurePlaceholders
extends Node3D
## PLACEHOLDER: draws every structure of one sim map as a flat-coloured box
## (M0-08), so scenarios and screenshots show what the commands built. The
## real views replace it: plots and crops (M1-04), the shack and interiors
## (M1-09), pipes (M2-02). Delete this node then. Tanks already have their
## real view (TanksView, M1-02) and the export dock its own (DockView, M1-17),
## so buildings with a TankView model or drawn by DockView are skipped.
##
## It rebuilds from [method WorldGrid.structures] when the world is replaced
## and after ticks that placed or removed a structure. Colours are palette
## swatches (ART §3); heights are rough guesses, not the model sizes.

## Swatch and box height (m) per definition id.
const STYLE: Dictionary[StringName, Array] = {
	&"round_tank": ["roof_teal", 1.2],
	&"well_pump": ["roof_red", 1.4],
	&"sea_intake": ["steel", 0.6],
	&"pipe": ["steel", 0.25],
	&"field_plot": ["soil", 0.08],
	&"paddy_plot": ["paddy_water", 0.08],
	&"shack": ["wood_mid", 2.5],
}
## Swatch and height per [enum WorldGrid.Layer] when the definition has no style.
const LAYER_STYLE: Array[Array] = [["soil", 0.08], ["wood_light", 1.0], ["steel", 0.25], ["steel", 0.2]]
## Gap left around each box (m) so neighbours stay readable.
const INSET: float = 0.12

## The map drawn.
@export var map_id: StringName = &"farm"

var _world: SimWorld = null
var _materials: Dictionary[String, StandardMaterial3D] = {}


func _ready() -> void:
	SimDriver.world_changed.connect(show_world)
	SimDriver.ticks_advanced.connect(_on_ticks_advanced)
	show_world(SimDriver.world)


## Draws the structures of [param world]'s map (none when it has no such map).
func show_world(world: SimWorld) -> void:
	_world = world
	rebuild()


## Rebuilds every box from the grid.
func rebuild() -> void:
	for child: Node in get_children():
		child.free()
	var grid: WorldGrid = _world.map(map_id) if _world != null else null
	if grid == null:
		return
	var terrain: WorldGridTerrainSource = WorldGridTerrainSource.new(_world, map_id)
	for s: PlacedStructure in grid.structures():
		if TankView.has_model(s.def_id) or DockView.draws(s.def_id) or MachineView.draws(s.def_id):
			continue
		add_child(_box(s, terrain))


## Number of boxes drawn (tests).
func box_count() -> int:
	return get_child_count()


func _on_ticks_advanced(_ticks: int, events: Array[SimEvent]) -> void:
	for e: SimEvent in events:
		if e.type == &"structure_placed" or e.type == &"structure_removed":
			rebuild()
			return


func _box(s: PlacedStructure, terrain: WorldGridTerrainSource) -> MeshInstance3D:
	var style: Array = STYLE.get(s.def_id, LAYER_STYLE[clampi(s.layer, 0, LAYER_STYLE.size() - 1)])
	var swatch: String = style[0]
	var height: float = style[1]
	var inset: float = INSET if s.layer != WorldGrid.Layer.PIPE else 0.3
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(maxf(s.size.x - inset * 2.0, 0.1), height, maxf(s.size.y - inset * 2.0, 0.1))
	mesh.material = _material(swatch)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "%s_%d" % [s.def_id, s.id]
	node.mesh = mesh
	var base: float = PlaceholderTiles.top_height(terrain.get_terrain(s.origin.x, s.origin.y))
	node.position = Vector3(s.origin.x + s.size.x * 0.5, base + height * 0.5, s.origin.y + s.size.y * 0.5)
	return node


func _material(swatch: String) -> StandardMaterial3D:
	if _materials.has(swatch):
		return _materials[swatch]
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Palette.color(swatch) if Palette.has(swatch) else Color(0.8, 0.8, 0.8)
	mat.roughness = 1.0
	_materials[swatch] = mat
	return mat
