extends Node
## The game's main scene (ART §4a, D2 amended at G1):
##
##     Main
##     ├── PixelViewport (SubViewportContainer, pixel_scale 3)
##     │   └── SubViewport
##     │       └── WorldView   <- every 3D node: camera, light rig, outlines
##     └── UI (CanvasLayer)    <- full resolution, so text stays readable
##         └── MapTabBar       <- one tab per map (M1-09)
##
## The 3D world renders at a third of the window and is scaled up with
## nearest-neighbour filtering; WorldView.set_pixel_mode turns on the 1 px
## outlines, pixel texture detail and dithered bands to match.
##
## Debug argument (after `--`): `--pixel-scale=N` (1 to 8). 1 is the smooth
## full-resolution look without pixel detail (for comparisons).
##
## Debug builds (the editor binary we run with) show the title as
## "Reel to Roll (DEBUG)": the engine appends that suffix itself. Release exports
## show plain "Reel to Roll".

## Pixel scale chosen by the user at G1 (640 × 360 internal at 1080p).
const DEFAULT_PIXEL_SCALE: int = 3

@onready var pixel_view: PixelViewport = $PixelViewport
@onready var world_view: WorldView = $PixelViewport/SubViewport/WorldView
@onready var ui: CanvasLayer = $UI
## The map tab bar (M1-09) at the top left of the UI layer.
var map_tabs: MapTabBar = null


func _ready() -> void:
	set_pixel_scale(UserArgs.get_int("pixel-scale", DEFAULT_PIXEL_SCALE))
	map_tabs = MapTabBar.new()
	ui.add_child(map_tabs)
	map_tabs.bind(world_view)
	print("[main] ready: window '%s', Godot %s, pixel scale %d (%d x %d internal)" % [get_window().title,
			Engine.get_version_info()["string"], pixel_view.pixel_scale, pixel_view.internal_size().x,
			pixel_view.internal_size().y])


## Sets the pixel scale (screen pixels per world pixel, 1 to 8). Scale 1 turns
## the pixel look off (smooth, full resolution).
func set_pixel_scale(px_scale: int) -> void:
	pixel_view.pixel_scale = px_scale
	world_view.set_pixel_mode(pixel_view.pixel_scale > 1)
