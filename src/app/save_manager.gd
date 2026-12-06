extends Node
## Autoload [code]SaveManager[/code]: saves and loads the running world (TECH §8).
##
## [codeblock]
## SaveManager.save_slot("my_farm")       # manual save; names: a-z 0-9 _ -
## SaveManager.autosave("focus_lost")     # next of autosave_1..3 (oldest first)
## SaveManager.load_slot("my_farm")       # replaces SimDriver.world
## SaveManager.load_latest()              # newest save that loads ("Continue")
## SaveManager.list_slots()               # metas, newest first, for a load menu
## [/codeblock]
## Every call returns an [enum Error]; [member SaveStore.last_error] on
## [member store] holds a sentence for the player, and the [signal save_failed]
## / [signal load_failed] signals carry it too.
##
## [b]Autosave.[/b] Every [member autosave_interval_sec] real seconds (5 min)
## and when the window is closed. [method autosave] is public so other triggers
## can call it: the FocusManager autoload's [code]autosave_requested(reason)[/code]
## (focus lost or minimized, throttled) is connected to it in [method _ready]. While
## FocusManager isn't rendering, the last thumbnail is reused. An autosave is skipped
## ([constant ERR_SKIP]) when the world hasn't changed since the last save or
## load. Autosaves are off in headless runs (tests, balance runs) and with the
## user argument [code]--no-autosave[/code], so they never touch the player's
## saves.
##
## [b]Threading.[/b] Saving is synchronous on the main thread, between ticks
## ([code]SimDriver[/code] steps in its own [code]_process[/code]). If stepping
## ever moves to a thread, [method SimWorld.to_dict] must run under that lock.
## No [code]class_name[/code]: it would clash with the autoload name.

## A save finished. [param meta] is the slot's [code]meta.json[/code].
signal saved(slot: String, meta: Dictionary)
## A save failed; the previous save in [param slot] is untouched.
signal save_failed(slot: String, message: String)
## A save was loaded and installed with [code]SimDriver.set_world[/code].
## [param meta] carries [code]saved_at_utc[/code] for offline catch-up (TECH §7).
signal loaded(slot: String, meta: Dictionary)
## A load failed; the running world is unchanged.
signal load_failed(slot: String, message: String)

const SimDriverScript := preload("res://src/app/sim_driver.gd")

## Real seconds between interval autosaves (TECH §6).
const AUTOSAVE_INTERVAL_SEC: float = 300.0
## Width of [code]thumb.png[/code] in pixels (the height keeps the aspect ratio).
const THUMBNAIL_WIDTH: int = 320
## [code]meta.json[/code] reason of [method save_slot].
const REASON_MANUAL: String = "manual"
## Reason of the timed autosave.
const REASON_INTERVAL: String = "interval"
## Reason of the autosave made when the window is closed.
const REASON_QUIT: String = "quit"

## The slots on disk. Tests replace it with a store over their own folder.
var store: SaveStore = SaveStore.new()
## The driver whose world is saved and replaced. The [code]SimDriver[/code]
## autoload unless set with [method attach] before [method _ready].
var driver: SimDriverScript = null
## False turns off every autosave (interval, quit and [method autosave]).
var autosave_enabled: bool = true
## Real seconds between interval autosaves.
var autosave_interval_sec: float = AUTOSAVE_INTERVAL_SEC
## Saves include a thumbnail of the viewport. Off in headless runs.
var capture_thumbnails: bool = true
## Real seconds played on the current world, saved in [code]meta.json[/code].
var playtime_sec: float = 0.0
## Builds the world on load: [code]func(seed: int) -> SimWorld[/code] with its
## systems. Empty means [method SimWorld.from_dict]. Tests use it to add their
## own systems.
var world_factory: Callable = Callable()
## Returns the current Unix time in seconds. Empty means
## [method Time.get_unix_time_from_system]. Tests inject a fake clock.
var utc_clock: Callable = Callable()
## Returns whether the viewport is drawing frames. Empty means always. The
## autoload uses [code]FocusManager.is_rendering[/code]; while it returns false
## (minimized), saves reuse the last thumbnail instead of reading a stale viewport.
var render_check: Callable = Callable()

var _since_autosave: float = 0.0
var _last_thumbnail: Image = null
var _saved_world: SimWorld = null
var _saved_tick: int = -1
var _saved_pending: int = -1
var _loading_world: SimWorld = null
var _loading_playtime: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var headless: bool = DisplayServer.get_name() == "headless"
	if headless or UserArgs.has_flag("no-autosave"):
		autosave_enabled = false
	capture_thumbnails = not headless
	if driver == null:
		attach(SimDriver)
		_attach_focus.call_deferred()


func _process(delta: float) -> void:
	advance_time(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		autosave(REASON_QUIT)


## Uses [param p_driver]'s world from now on. Its current world counts as new
## (playtime 0, unsaved).
func attach(p_driver: SimDriverScript) -> void:
	if driver != null and driver.world_changed.is_connected(_on_world_changed):
		driver.world_changed.disconnect(_on_world_changed)
	driver = p_driver
	driver.world_changed.connect(_on_world_changed)
	_on_world_changed(driver.world)


## Counts [param real_delta] seconds of playtime and runs the interval
## autosave when it is due. Called from [code]_process[/code]; tests call it
## with injected deltas.
func advance_time(real_delta: float) -> void:
	if not _has_world():
		return
	playtime_sec += real_delta
	if not autosave_enabled:
		return
	_since_autosave += real_delta
	if _since_autosave >= autosave_interval_sec:
		_since_autosave = 0.0
		autosave(REASON_INTERVAL)


## Real seconds until the next interval autosave.
func seconds_until_autosave() -> float:
	return maxf(autosave_interval_sec - _since_autosave, 0.0)


## Saves the world to the manual slot [param slot]. Names starting with
## [code]autosave_[/code] are reserved.
func save_slot(slot: String) -> Error:
	if SaveStore.is_autosave_slot(slot):
		return _save_failed(slot, ERR_INVALID_PARAMETER, "names starting with '%s' are reserved for autosaves"
				% SaveStore.AUTOSAVE_PREFIX)
	return _save(slot, REASON_MANUAL)


## Saves the world to the next autosave slot (an empty one, else the oldest of
## autosave_1..3). [param reason] is written to [code]meta.json[/code]
## ("interval", "focus_lost", "quit"...). Returns [constant ERR_SKIP] when the
## world hasn't changed since the last save or load, and
## [constant ERR_UNAVAILABLE] when autosaves are off. A successful autosave
## restarts the interval timer.
func autosave(reason: String) -> Error:
	if not autosave_enabled:
		return ERR_UNAVAILABLE
	if not _has_world():
		return ERR_UNCONFIGURED
	if not has_unsaved_changes():
		return ERR_SKIP
	return _save(store.next_autosave_slot(), reason)


## Loads [param slot] (migrating older schemas) and installs it with
## [code]SimDriver.set_world[/code]. On failure the running world stays.
func load_slot(slot: String) -> Error:
	if not store.has_slot(slot):
		var message: String = "there is no save called '%s'" % slot
		store.last_error = message
		load_failed.emit(slot, message)
		return ERR_FILE_NOT_FOUND
	var started: int = Time.get_ticks_msec()
	var meta: Dictionary = store.read_meta(slot)
	var world: SimWorld = store.load_world(slot, world_factory)
	if world == null:
		printerr("[save] can't load '%s': %s" % [slot, store.last_error])
		load_failed.emit(slot, store.last_error)
		return ERR_INVALID_DATA
	_loading_world = world
	_loading_playtime = DataRead.as_float(meta.get("playtime_sec"))
	driver.set_world(world)
	_loading_world = null
	_mark_saved(world)
	_since_autosave = 0.0
	print("[save] loaded '%s': tick %d, %d ms" % [slot, world.tick, Time.get_ticks_msec() - started])
	loaded.emit(slot, meta)
	return OK


## Loads the newest save that loads, trying older ones when the newest fails
## (each failure still emits [signal load_failed]). [constant ERR_FILE_NOT_FOUND]
## when none loads.
func load_latest() -> Error:
	for entry: Dictionary in store.list_slots():
		if load_slot(str(entry.get("slot"))) == OK:
			return OK
	return ERR_FILE_NOT_FOUND


## Every save, newest first (see [method SaveStore.list_slots]).
func list_slots() -> Array[Dictionary]:
	return store.list_slots()


## The newest slot, or "".
func latest_slot() -> String:
	return store.latest_slot()


## True when [param slot] holds a save.
func has_slot(slot: String) -> bool:
	return store.has_slot(slot)


## Deletes [param slot].
func delete_slot(slot: String) -> Error:
	return store.delete_slot(slot)


## True when the world changed since it was last saved or loaded: it is a
## different world, it ran ticks, or commands were queued.
func has_unsaved_changes() -> bool:
	if not _has_world():
		return false
	var world: SimWorld = driver.world
	return world != _saved_world or world.tick != _saved_tick or world.commands.size() != _saved_pending


func _save(slot: String, reason: String) -> Error:
	if not _has_world():
		return _save_failed(slot, ERR_UNCONFIGURED, "there is no world to save")
	var started: int = Time.get_ticks_msec()
	var world: SimWorld = driver.world
	var meta: Dictionary = SaveFormat.build_meta(world, slot, reason, _now_utc(), playtime_sec,
			str(ProjectSettings.get_setting("application/config/version", "")))
	var thumbnail: Image = _thumbnail() if capture_thumbnails else null
	var err: Error = store.write(slot, SaveDocument.from_world(world), meta, thumbnail)
	if err != OK:
		return _save_failed(slot, err, store.last_error)
	_mark_saved(world)
	_since_autosave = 0.0
	print("[save] saved '%s' (%s): tick %d, %d ms" % [slot, reason, world.tick, Time.get_ticks_msec() - started])
	saved.emit(slot, store.read_meta(slot))
	return OK


func _save_failed(slot: String, err: Error, message: String) -> Error:
	store.last_error = message
	printerr("[save] can't save '%s': %s" % [slot, message])
	save_failed.emit(slot, message)
	return err


func _capture_thumbnail() -> Image:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return null
	var texture: ViewportTexture = get_viewport().get_texture()
	if texture == null:
		return null
	var image: Image = texture.get_image()
	if image == null or image.is_empty() or image.get_width() <= 0:
		return null
	var height: int = maxi(1, roundi(float(image.get_height()) * THUMBNAIL_WIDTH / float(image.get_width())))
	image.convert(Image.FORMAT_RGB8)
	image.resize(THUMBNAIL_WIDTH, height, Image.INTERPOLATE_BILINEAR)
	return image


func _now_utc() -> float:
	if utc_clock.is_valid():
		return DataRead.as_float(utc_clock.call())
	return Time.get_unix_time_from_system()


func _has_world() -> bool:
	return driver != null and driver.world != null


func _mark_saved(world: SimWorld) -> void:
	_saved_world = world
	_saved_tick = world.tick
	_saved_pending = world.commands.size()


func _on_world_changed(world: SimWorld) -> void:
	_since_autosave = 0.0
	if world != null and world == _loading_world:
		playtime_sec = _loading_playtime
		return
	playtime_sec = 0.0
	_saved_world = null


## Connects to [param focus], by default the FocusManager autoload. The autoload
## calls it deferred from [method _ready], since FocusManager loads after it.
func _attach_focus(focus: Node = null) -> void:
	if focus == null and is_inside_tree():
		focus = get_node_or_null(^"/root/FocusManager")
	if focus == null or not focus.has_signal(&"autosave_requested"):
		return
	focus.connect(&"autosave_requested", _on_autosave_requested)
	render_check = Callable(focus, &"is_rendering")


func _on_autosave_requested(reason: String) -> void:
	autosave(reason)


## A fresh capture while rendering, else the last one taken (or null).
func _thumbnail() -> Image:
	if render_check.is_valid() and not DataRead.as_bool(render_check.call()):
		return _last_thumbnail
	var image: Image = _capture_thumbnail()
	if image != null:
		_last_thumbnail = image
	return _last_thumbnail
