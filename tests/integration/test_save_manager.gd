extends GutTest
## SaveManager (M0-04): manual saves, loads into the driver, autosave rotation,
## the 5-minute interval, skipping unchanged worlds, playtime. The manager and
## driver under test are not in the tree; the test feeds real time with
## advance_time() and a fake UTC clock.

const SaveManagerScript := preload("res://src/app/save_manager.gd")
const SimDriverScript := preload("res://src/app/sim_driver.gd")

var _root: String
var _driver: SimDriverScript
var _manager: SaveManagerScript
var _now: float = 1796515200.0


func before_all() -> void:
	CommandRegistry.shared().register(CounterAddCommand)


func before_each() -> void:
	_root = SaveTestSupport.unique_root("manager")
	_now = 1796515200.0
	_driver = SimDriverScript.new()
	autofree(_driver)
	_driver.set_world(SaveTestSupport.counter_world(7))
	_manager = SaveManagerScript.new()
	autofree(_manager)
	_manager.store = SaveStore.new(_root)
	_manager.world_factory = SaveTestSupport.counter_factory()
	_manager.utc_clock = func() -> float: return _now
	_manager.capture_thumbnails = false
	_manager.autosave_enabled = true
	_manager.attach(_driver)


func after_each() -> void:
	SaveTestSupport.remove_root(_root)


## Runs the driver's world [param ticks] more ticks and moves the fake clock on.
func _play(ticks: int) -> void:
	SaveTestSupport.run_with_commands(_driver.world, _driver.world.tick + ticks)
	_now += 60.0


func test_save_then_load_installs_an_equal_world() -> void:
	_play(800)
	_manager.advance_time(12.5)
	var saved_hash: int = _driver.world.state_hash()
	watch_signals(_manager)
	watch_signals(_driver)
	assert_eq(_manager.save_slot("farm"), OK, _manager.store.last_error)
	assert_signal_emitted(_manager, "saved")
	_play(500)
	assert_ne(_driver.world.state_hash(), saved_hash)
	var before: SimWorld = _driver.world
	assert_eq(_manager.load_slot("farm"), OK, _manager.store.last_error)
	assert_ne(_driver.world, before, "a new world was installed")
	assert_eq(_driver.world.state_hash(), saved_hash)
	assert_signal_emitted(_driver, "world_changed")
	assert_signal_emitted(_manager, "loaded")
	assert_eq(_manager.playtime_sec, 12.5, "playtime comes back from meta.json")


func test_meta_records_reason_time_and_playtime() -> void:
	_play(100)
	_manager.advance_time(30.0)
	assert_eq(_manager.save_slot("farm"), OK)
	var meta: Dictionary = _manager.store.read_meta("farm")
	assert_eq(str(meta.get("reason")), "manual")
	assert_eq(DataRead.as_float(meta.get("saved_at_utc")), _now)
	assert_eq(DataRead.as_float(meta.get("playtime_sec")), 30.0)
	assert_eq(DataRead.as_int(meta.get("tick")), 100)
	assert_true(meta.has("thumbnail") and meta.get("thumbnail") == null, "no thumbnail without a viewport")
	assert_eq(str(meta.get("game_version")), str(ProjectSettings.get_setting("application/config/version")))


func test_autosave_names_are_reserved_for_autosaves() -> void:
	watch_signals(_manager)
	assert_eq(_manager.save_slot("autosave_1"), ERR_INVALID_PARAMETER)
	assert_signal_emitted(_manager, "save_failed")
	assert_false(_manager.has_slot("autosave_1"))


func test_autosaves_rotate_through_three_slots() -> void:
	var written: Array[String] = []
	for i: int in 4:
		_play(50)
		var slot: String = _manager.store.next_autosave_slot()
		assert_eq(_manager.autosave("focus_lost"), OK, _manager.store.last_error)
		written.append(slot)
	assert_eq(written, ["autosave_1", "autosave_2", "autosave_3", "autosave_1"] as Array[String])
	assert_eq(_manager.latest_slot(), "autosave_1")
	assert_eq(str(_manager.store.read_meta("autosave_1").get("reason")), "focus_lost")
	assert_eq(DataRead.as_int(_manager.store.read_meta("autosave_1").get("tick")), 200)
	assert_eq(_manager.list_slots().size(), 3)


func test_an_unchanged_world_is_not_autosaved_again() -> void:
	_play(50)
	assert_eq(_manager.autosave("focus_lost"), OK)
	assert_eq(_manager.autosave("focus_lost"), ERR_SKIP, "nothing changed")
	_driver.push_command(CounterAddCommand.new(1))   # queued while paused: a change
	assert_true(_manager.has_unsaved_changes())
	assert_eq(_manager.autosave("focus_lost"), OK)
	assert_eq(_manager.load_slot("autosave_2"), OK)
	assert_eq(_manager.autosave("focus_lost"), ERR_SKIP, "a freshly loaded world is saved already")
	_play(1)
	assert_eq(_manager.autosave("focus_lost"), OK)


func test_interval_autosave_every_five_real_minutes() -> void:
	_play(10)
	assert_eq(_manager.autosave_interval_sec, 300.0)
	for i: int in 299:
		_manager.advance_time(1.0)
	assert_false(_manager.has_slot("autosave_1"), "not yet at 299 s")
	_manager.advance_time(1.0)
	assert_true(_manager.has_slot("autosave_1"), "saved at 300 s")
	assert_eq(str(_manager.store.read_meta("autosave_1").get("reason")), "interval")
	assert_almost_eq(_manager.seconds_until_autosave(), 300.0, 0.001, "timer restarted")
	_play(10)
	_manager.advance_time(150.0)
	assert_eq(_manager.autosave("focus_lost"), OK, "another trigger saves...")
	assert_almost_eq(_manager.seconds_until_autosave(), 300.0, 0.001, "...and restarts the timer")


func test_autosaves_can_be_turned_off() -> void:
	_manager.autosave_enabled = false
	_play(10)
	assert_eq(_manager.autosave("focus_lost"), ERR_UNAVAILABLE)
	_manager.advance_time(1000.0)
	assert_eq(_manager.list_slots().size(), 0)
	assert_eq(_manager.playtime_sec, 1000.0, "playtime still counts")
	assert_eq(_manager.save_slot("farm"), OK, "manual saves still work")


func test_a_new_world_resets_playtime_and_counts_as_unsaved() -> void:
	_play(10)
	_manager.advance_time(40.0)
	assert_eq(_manager.save_slot("farm"), OK)
	assert_false(_manager.has_unsaved_changes())
	_driver.set_world(SaveTestSupport.counter_world(99))
	assert_eq(_manager.playtime_sec, 0.0)
	assert_true(_manager.has_unsaved_changes())


func test_a_failed_load_keeps_the_running_world() -> void:
	var running: SimWorld = _driver.world
	watch_signals(_manager)
	assert_eq(_manager.load_slot("missing"), ERR_FILE_NOT_FOUND)
	assert_signal_emitted(_manager, "load_failed")
	assert_eq(_driver.world, running)
	assert_string_contains(_manager.store.last_error, "no save called")


func test_load_latest_falls_back_past_a_damaged_save() -> void:
	_play(10)
	assert_eq(_manager.save_slot("older"), OK)
	var older_hash: int = _driver.world.state_hash()
	_play(10)
	assert_eq(_manager.save_slot("newer"), OK)
	var path: String = _manager.store.slot_dir("newer").path_join(SaveFormat.WORLD_FILE)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("damaged")
	file.close()
	_play(10)
	assert_eq(_manager.load_latest(), OK)
	assert_eq(_driver.world.state_hash(), older_hash)


func test_load_latest_with_no_saves() -> void:
	assert_eq(_manager.load_latest(), ERR_FILE_NOT_FOUND)


func test_the_autoload_is_inert_in_headless_runs() -> void:
	# The real autoload never autosaves in tests or balance runs, so it can't
	# touch the player's saves.
	var autoload: SaveManagerScript = get_tree().root.get_node("SaveManager") as SaveManagerScript
	assert_not_null(autoload)
	assert_false(autoload.autosave_enabled)
	assert_false(autoload.capture_thumbnails)
	assert_eq(autoload.store.root, SaveStore.DEFAULT_ROOT)
	assert_eq(autoload.autosave("focus_lost"), ERR_UNAVAILABLE)


func test_focus_manager_autosave_requests_save_the_game() -> void:
	var focus: Node = get_tree().root.get_node("FocusManager")
	assert_not_null(focus, "FocusManager autoload")
	_manager._attach_focus(focus)
	_play(20)
	focus.emit_signal(&"autosave_requested", "minimized")
	focus.disconnect(&"autosave_requested", _manager._on_autosave_requested)
	assert_true(_manager.has_slot("autosave_1"))
	assert_eq(str(_manager.store.read_meta("autosave_1").get("reason")), "minimized")


func test_the_autoload_listens_to_focus_manager() -> void:
	var autoload: SaveManagerScript = get_tree().root.get_node("SaveManager") as SaveManagerScript
	var focus: Node = get_tree().root.get_node("FocusManager")
	assert_true(focus.is_connected(&"autosave_requested", autoload._on_autosave_requested))
	assert_true(autoload.render_check.is_valid())


func test_no_fresh_thumbnail_while_not_rendering() -> void:
	_manager.render_check = func() -> bool: return false
	assert_null(_manager._thumbnail(), "nothing captured yet, and nothing read from a stale viewport")
