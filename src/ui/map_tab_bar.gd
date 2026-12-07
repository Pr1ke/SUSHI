class_name MapTabBar
extends HBoxContainer
## The map tab bar (GDD §7, D4): one tab per map, the farm first, then every
## restaurant by its name. The tab of the map shown is lit; clicking a tab
## shows that map ([method WorldView.show_map]). It sits at the top left of the
## UI layer (full resolution, outside the pixel viewport) in the ART §9 colours
## (washi paper, ink, the coral accent). M1-13's HUD may restyle it.
## [codeblock]
## var tabs: MapTabBar = MapTabBar.new()
## ui.add_child(tabs)
## tabs.bind(world_view)
## [/codeblock]
## It refreshes when the view switches maps, when the world is replaced and
## when a restaurant is renamed.

const PAPER: Color = Color("#FFF3DC")
const INK: Color = Color("#3B2F2F")
const ACCENT: Color = Color("#E76F51")
const FONT_SIZE: int = 16

var _view: WorldView = null
## Map id per tab, in tab order.
var _ids: Array[StringName] = []


func _init() -> void:
	name = "MapTabBar"
	position = Vector2(12.0, 12.0)
	add_theme_constant_override(&"separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Shows the maps of [param view]'s world and follows its switches.
func bind(view: WorldView) -> void:
	_view = view
	view.map_changed.connect(_on_map_changed)
	SimDriver.world_changed.connect(_on_world_changed)
	SimDriver.ticks_advanced.connect(_on_ticks)
	refresh()


## Map ids of the tabs, in order (tests).
func tab_ids() -> Array[StringName]:
	return _ids.duplicate()


## The tab button of [param map_id], or null.
func tab(map_id: StringName) -> Button:
	var i: int = _ids.find(map_id)
	return get_child(i) as Button if i >= 0 else null


## Rebuilds the tabs from the world's maps.
func refresh() -> void:
	for child: Node in get_children():
		child.free()
	_ids.clear()
	var world: SimWorld = SimDriver.world
	if world == null:
		return
	var interiors: Array[StringName] = []
	for id: StringName in world.map_ids():
		if world.map(id).kind == WorldGrid.KIND_INTERIOR:
			interiors.append(id)
		elif id == NewGame.FARM:
			_add_tab(id, _farm_name(world))
	for id: StringName in interiors:
		var r: RestaurantState = RestaurantSystem.peek(world, id)
		_add_tab(id, r.name if r != null else String(id))


func _farm_name(world: SimWorld) -> String:
	var def: MapDef = world.content.map_def(NewGame.FARM)
	return def.name if def != null and not def.name.is_empty() else "Farm"


func _add_tab(map_id: StringName, label: String) -> void:
	var b: Button = Button.new()
	b.name = "Tab_%s" % map_id
	b.text = label
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.button_pressed = _view != null and _view.active_map() == map_id
	b.add_theme_font_size_override(&"font_size", FONT_SIZE)
	b.add_theme_stylebox_override(&"normal", _box(PAPER, INK.lerp(PAPER, 0.6)))
	b.add_theme_stylebox_override(&"hover", _box(PAPER.lightened(0.4), ACCENT))
	b.add_theme_stylebox_override(&"pressed", _box(PAPER, ACCENT))
	b.add_theme_stylebox_override(&"hover_pressed", _box(PAPER.lightened(0.4), ACCENT))
	for colour: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		b.add_theme_color_override(colour, INK)
	b.pressed.connect(_on_tab_pressed.bind(map_id))
	add_child(b)
	_ids.append(map_id)


func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(2)
	s.border_width_bottom = 4
	s.set_corner_radius_all(12)
	s.content_margin_left = 14.0
	s.content_margin_right = 14.0
	s.content_margin_top = 6.0
	s.content_margin_bottom = 6.0
	s.shadow_color = Color(INK, 0.25)
	s.shadow_size = 3
	s.shadow_offset = Vector2(0.0, 2.0)
	return s


func _on_tab_pressed(map_id: StringName) -> void:
	if _view != null:
		_view.show_map(map_id)
	_sync_pressed()


func _sync_pressed() -> void:
	for i: int in _ids.size():
		(get_child(i) as Button).set_pressed_no_signal(_view != null and _view.active_map() == _ids[i])


func _on_map_changed(_map_id: StringName) -> void:
	_sync_pressed()


func _on_world_changed(_world: SimWorld) -> void:
	refresh.call_deferred()


func _on_ticks(_ticks: int, events: Array[SimEvent]) -> void:
	for e: SimEvent in events:
		if e.type == RestaurantSystem.EVENT_RENAMED:
			refresh()
			return


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and SimDriver != null:
		if SimDriver.world_changed.is_connected(_on_world_changed):
			SimDriver.world_changed.disconnect(_on_world_changed)
		if SimDriver.ticks_advanced.is_connected(_on_ticks):
			SimDriver.ticks_advanced.disconnect(_on_ticks)
