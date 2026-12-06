extends Node
## Autoload [code]DebugTools[/code] (debug builds only; does nothing in release):
## the backtick console ([DebugConsole]) and the F3 overlay ([DebugOverlay]) on
## their own [CanvasLayer] above the game and the UI (TECH §10).
## [br]- Backtick (action [code]debug_console[/code], the key below Esc) opens and
##   closes the console. F3 (action [code]debug_overlay[/code]) toggles the overlay.
## [br]- Debug arguments (after [code]--[/code]): [code]--debug-console[/code] starts
##   with the console open, [code]--debug-overlay[/code] with the overlay shown, and
##   [code]--console-exec=<line>[;<line>...][/code] runs console lines at startup
##   (after [code]Boot[/code] has built any scenario), for scripted checks and
##   screenshots:
## [codeblock]
## tools/run.ps1 -Scenario empty -QuitAfter 120 "--console-exec=ff 1d;speed 16"
## [/codeblock]
## Registered after [code]Boot[/code] in [code]project.godot[/code].
## No [code]class_name[/code]: it would clash with the autoload name.

## Input action that toggles the console.
const CONSOLE_ACTION: StringName = &"debug_console"
## Input action that toggles the overlay.
const OVERLAY_ACTION: StringName = &"debug_overlay"
## Canvas layer of the debug tools: above the game UI, below the content-error panel.
const LAYER: int = 110

## The console (null in release builds).
var console: DebugConsole = null
## The overlay (null in release builds).
var overlay: DebugOverlay = null


func _ready() -> void:
	if not OS.is_debug_build():
		set_process_input(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "DebugLayer"
	layer.layer = LAYER
	add_child(layer)
	console = DebugConsole.new()
	layer.add_child(console)
	# Added last, so it draws over the console.
	overlay = DebugOverlay.new()
	layer.add_child(overlay)
	if UserArgs.has_flag("debug-overlay"):
		overlay.toggle()
	if UserArgs.has_flag("debug-console"):
		console.open()
	var exec: String = UserArgs.get_value("console-exec")
	for line: String in exec.split(";", false):
		console.submit(line)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if event.is_action_pressed(CONSOLE_ACTION):
		console.toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(OVERLAY_ACTION):
		overlay.toggle()
		get_viewport().set_input_as_handled()
