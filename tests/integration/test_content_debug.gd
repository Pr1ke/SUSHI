extends GutTest
## The ContentDebug autoload: startup error panel and the F5 hot reload. Tests use
## their own instance with its own target world, and restore the shared content.

const ContentDebugScript := preload("res://src/debug/content_debug.gd")
const MIN_DIR: String = "res://tests/fixtures/content_min"
const BROKEN: String = "res://tests/fixtures/content_broken/unknown_reference"

var _saved_shared: ContentDB
var _world: SimWorld
var _debug: ContentDebugScript


func before_each() -> void:
	_saved_shared = ContentDB.shared()
	_world = SimWorld.create_default(3)
	_debug = ContentDebugScript.new()
	_debug.target_world = _world
	add_child_autofree(_debug)


func after_each() -> void:
	ContentDB.set_shared(_saved_shared)


func _f5() -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.device = InputEvent.DEVICE_ID_KEYBOARD
	ev.keycode = KEY_F5
	ev.physical_keycode = KEY_F5
	ev.pressed = true
	return ev


func test_autoload_is_registered() -> void:
	assert_eq(str(ProjectSettings.get_setting("autoload/ContentDebug")), "*res://src/debug/content_debug.gd")
	assert_not_null(get_tree().root.get_node_or_null("ContentDebug"), "ContentDebug autoload exists")


func test_valid_data_shows_no_panel_at_startup() -> void:
	assert_not_null(_debug.panel, "debug builds get a panel")
	assert_false(_debug.panel.is_showing(), "data/ is valid, so nothing to show")


func test_f5_is_bound_to_the_reload_action() -> void:
	assert_true(InputMap.has_action(ContentDebugScript.RELOAD_ACTION))
	assert_true(InputMap.event_is_action(_f5(), ContentDebugScript.RELOAD_ACTION))


func test_invalid_reload_shows_errors_and_keeps_the_old_content() -> void:
	var old: ContentDB = _world.content
	assert_false(_debug.reload(MIN_DIR, BROKEN))
	assert_true(_debug.panel.is_showing())
	assert_string_contains(_debug.panel.list_text(),
			"dishes.json [salmon_nigiri] ingredients[0].item: unknown item \"tuna_portion\"")
	assert_same(_world.content, old, "the world keeps its content")
	assert_same(ContentDB.shared(), _saved_shared, "and so does the shared content")


func test_valid_reload_installs_content_and_hides_the_panel() -> void:
	_debug.reload(MIN_DIR, BROKEN)
	watch_signals(_debug)
	for i: int in 50:
		_world.step()
	var before: int = _world.state_hash()
	assert_true(_debug.reload(MIN_DIR))
	assert_false(_debug.panel.is_showing(), "fixed data hides the panel")
	assert_eq(_world.content.fingerprint, ContentDB.load_all(MIN_DIR).fingerprint, "the world uses the new content")
	assert_same(ContentDB.shared(), _world.content, "new worlds get it too")
	assert_signal_emitted(_debug, "content_reloaded")
	assert_eq(_world.state_hash(), before, "live state is untouched")


func test_pressing_f5_reloads_data() -> void:
	var old: ContentDB = _world.content
	_debug._unhandled_input(_f5())
	assert_not_same(_world.content, old, "a fresh ContentDB was installed")
	assert_true(_world.content.is_valid())
	assert_eq(_world.content.fingerprint, old.fingerprint, "from the same data/")
