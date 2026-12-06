extends Node
## Autoload [code]ContentDebug[/code] (debug builds only; does nothing in release):
## [br]- At startup, shows a [ContentErrorPanel] when [code]data/[/code] fails
##   validation ([method ContentDB.shared]).
## [br]- F5 (action [code]debug_reload_content[/code]) re-reads [code]data/[/code].
##   Valid content replaces the shared content and [code]SimDriver.world.content[/code];
##   live entities keep their state and use the new numbers from the next tick.
##   Invalid content is not installed: the panel lists the errors and the game
##   keeps the previous content.
## [br]- Debug arguments (after [code]--[/code]): [code]--content-dir=<res path>[/code]
##   loads content from another folder, [code]--content-overlay=<res path>[/code]
##   replaces same-named files of it (for example a broken fixture, to see the
##   panel). Content given this way is installed even when it has errors.
## No [code]class_name[/code]: it would clash with the autoload name.

## Emitted after new content was installed (views that cache content can rebuild).
signal content_reloaded(content: ContentDB)

## The input action that reloads content (F5).
const RELOAD_ACTION: StringName = &"debug_reload_content"

## The error panel (null in release builds).
var panel: ContentErrorPanel = null
## The world whose content is replaced. Null means [code]SimDriver.world[/code];
## tests set their own.
var target_world: SimWorld = null


func _ready() -> void:
	if not OS.is_debug_build():
		set_process_unhandled_input(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel = ContentErrorPanel.new()
	add_child(panel)
	var dir: String = UserArgs.get_value("content-dir", ContentDB.DATA_DIR)
	var overlay: String = UserArgs.get_value("content-overlay", "")
	if dir != ContentDB.DATA_DIR or not overlay.is_empty():
		var db: ContentDB = ContentDB.load_all(dir, overlay)
		install(db)
		report(db, _source(dir, overlay))
	else:
		report(ContentDB.shared(), ContentDB.DATA_DIR)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(RELOAD_ACTION):
		reload()
		get_viewport().set_input_as_handled()


## Re-reads [param dir] (with [param overlay] files replacing same-named ones).
## Installs the result and hides the panel when it is valid; otherwise shows the
## errors and keeps the current content. Returns true when installed.
func reload(dir: String = ContentDB.DATA_DIR, overlay: String = "") -> bool:
	var db: ContentDB = ContentDB.load_all(dir, overlay)
	if not db.is_valid():
		print("[content] reload of %s failed: %d error(s); keeping the previous content"
				% [_source(dir, overlay), db.errors.size()])
		report(db, _source(dir, overlay))
		return false
	install(db)
	report(db, _source(dir, overlay))
	print("[content] reloaded %s (fingerprint %s)" % [_source(dir, overlay), db.fingerprint])
	return true


## Makes [param db] the shared content and the target world's content.
func install(db: ContentDB) -> void:
	ContentDB.set_shared(db)
	var world: SimWorld = _world()
	if world != null:
		world.content = db
	content_reloaded.emit(db)


## Shows [param db]'s errors in the panel and the log, or hides the panel when
## there are none.
func report(db: ContentDB, source: String) -> void:
	if not db.is_valid():
		printerr("[content] %d content error(s) in %s:\n  %s"
				% [db.errors.size(), source, "\n  ".join(db.error_lines())])
	if panel != null:
		panel.show_errors(db.error_lines(), source)


func _world() -> SimWorld:
	if target_world != null:
		return target_world
	return SimDriver.world


static func _source(dir: String, overlay: String) -> String:
	return dir if overlay.is_empty() else "%s + %s" % [dir, overlay]
