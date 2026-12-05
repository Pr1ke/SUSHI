extends Node3D
## Placeholder main scene (M0-01): an empty 3D world in a window titled after
## `application/config/name`. Later tasks (M0-08 boot, M0-06 camera) replace it.
##
## Debug builds (the editor binary we run with) show the title as
## "Reel to Roll (DEBUG)": the engine appends that suffix itself. Release exports
## show plain "Reel to Roll".


func _ready() -> void:
	print("[main] ready: window '%s', Godot %s" % [get_window().title, Engine.get_version_info()["string"]])
