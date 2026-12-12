class_name InteriorMapView
extends MapView
## A restaurant interior (GDD §7.2, ART §13 kitchen frame): the interior light
## rig, the room shell ([InteriorRoom]: floor, walls cut low on the camera
## side), the placed pieces ([InteriorFurniture]) and the people on this map
## ([CharacterView] with this map's id). Built from sim state when first shown;
## it rebuilds its pieces when something is placed or removed on its map and
## its floor and walls when a style is painted.

## Ortho size the camera starts at: the whole 16 x 12 room on screen.
const START_SIZE: float = 14.0

## The room's light rig.
var rig: InteriorLightRig = null
## Floor and walls.
var room: InteriorRoom = null
## Stations, seating, storage.
var furniture: InteriorFurniture = null
## The crates of this map's import hatch.
var hatch: HatchView = null
## People on this map.
var characters: CharacterView = null

var _world: SimWorld = null
var _source: WorldGridTerrainSource = null


func _init(p_map_id: StringName = &"") -> void:
	map_id = p_map_id
	name = "Map_%s" % p_map_id


## See [method MapView.build].
func build(world: SimWorld) -> void:
	_world = world
	_source = WorldGridTerrainSource.new(world, map_id)
	if rig == null:
		rig = InteriorLightRig.new()
		rig.name = "InteriorLightRig"
		add_child(rig)
		room = InteriorRoom.new()
		room.name = "Room"
		add_child(room)
		furniture = InteriorFurniture.new()
		furniture.name = "Furniture"
		furniture.lamp_added.connect(_on_lamp)
		add_child(furniture)
		hatch = HatchView.new()
		hatch.name = "Hatch"
		add_child(hatch)
		hatch.build(world, map_id)
		characters = CharacterView.new()
		characters.name = "Characters"
		add_child(characters)
		SimDriver.ticks_advanced.connect(_on_ticks)
	characters.map_id = map_id
	characters.content = world.content if world != null else null
	rebuild_room()
	rebuild_furniture()


## Rebuilds the floor and walls from the sim (after a style was painted).
func rebuild_room() -> void:
	var mask: int = room.near_mask
	room.build(InteriorLayout.read(_world, map_id))
	if mask >= 0:
		room.set_near_sides(mask)


## Rebuilds the pieces and their lamps.
func rebuild_furniture() -> void:
	rig.clear_lamps()
	furniture.build(_world, map_id)


## See [method MapView.terrain_source].
func terrain_source() -> TerrainSource:
	return _source


## See [method MapView.camera_bounds]: the room.
func camera_bounds() -> Rect2:
	var grid: WorldGrid = _world.map(map_id) if _world != null else null
	return Rect2(Vector2.ZERO, Vector2(grid.size)) if grid != null else Rect2()


## See [method MapView.start_view]: the middle of the room, close enough for
## the whole room (walls included) to fill the screen.
func start_view(world: SimWorld) -> Array:
	var view: Array = super.start_view(world)
	var bounds: Rect2 = camera_bounds()
	if bounds.has_area():
		view[0] = bounds.get_center()
	view[2] = START_SIZE
	return view


## See [method MapView.set_hour].
func set_hour(hour: float) -> void:
	if rig != null:
		rig.hour = hour


## See [method MapView.follow_camera]: the walls facing the camera become stubs.
func follow_camera(yaw_deg: float) -> void:
	if room != null:
		room.set_near_sides(InteriorLayout.near_sides(yaw_deg))


func _on_lamp(pos: Vector3, energy: float, light_range: float) -> void:
	rig.add_lamp(pos, energy, light_range)


func _on_ticks(_ticks: int, events: Array[SimEvent]) -> void:
	if _world == null or _world != SimDriver.world:
		return
	if furniture.touches_map(events):
		rebuild_furniture()
	for e: SimEvent in events:
		if e.type == RestaurantSystem.EVENT_SURFACE_PAINTED and StringName(DataRead.as_string(e.data.get("map"))) == map_id:
			rebuild_room()
			return



func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and SimDriver != null and SimDriver.ticks_advanced.is_connected(_on_ticks):
		SimDriver.ticks_advanced.disconnect(_on_ticks)
