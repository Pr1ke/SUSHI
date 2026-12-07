class_name FarmMapView
extends MapView
## The farm's view root (D4): the `FarmMap` node of world_view.tscn holds the
## farm's nodes (the day/night rig, terrain, structure placeholders,
## characters, and the sea WorldView builds) so the whole farm leaves the
## scene tree while a restaurant is shown. WorldView still drives those nodes
## itself; this class reports the terrain and the start view and passes the
## hour to the rig.

## The terrain the farm draws (set by WorldView).
var source: TerrainSource = null


func _init() -> void:
	map_id = NewGame.FARM


## See [method MapView.terrain_source].
func terrain_source() -> TerrainSource:
	return source


## See [method MapView.set_hour]: the day/night rig.
func set_hour(hour: float) -> void:
	var rig: TimeOfDayRig = get_node_or_null(^"TimeOfDayRig") as TimeOfDayRig
	if rig != null:
		rig.hour = hour
