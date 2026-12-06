class_name ContentErrorPanel
extends CanvasLayer
## Debug overlay listing content validation errors (TECH §9: "in debug builds, an
## error panel appears at startup"). Plain on purpose: a dark box over the game
## with one line per error, a hint to fix the files and press F5, and a close
## button. The game keeps running underneath. Built in code; owned by the
## [code]ContentDebug[/code] autoload ([code]src/debug/content_debug.gd[/code]).

## Drawn above every game and UI layer.
const LAYER: int = 120
## Lines shown before the rest are summarised (the full list is in the log).
const MAX_LINES: int = 200
## Height of the error list before it scrolls, in pixels.
const MAX_LIST_HEIGHT: float = 360.0
## Approximate height of one error line, in pixels.
const LINE_HEIGHT: float = 26.0

var _box: PanelContainer
var _title: Label
var _list: Label
var _scroll: ScrollContainer


func _init() -> void:
	layer = LAYER
	name = "ContentErrorPanel"
	_build()
	_box.visible = false


## Shows [param lines] under a title naming [param source] (for example
## [code]res://data[/code]). An empty list hides the panel.
func show_errors(lines: PackedStringArray, source: String) -> void:
	if lines.is_empty():
		hide_panel()
		return
	_title.text = "Content errors: %d in %s" % [lines.size(), source]
	var shown: PackedStringArray = lines.slice(0, MAX_LINES)
	if lines.size() > MAX_LINES:
		shown.append("... and %d more (see the log)" % (lines.size() - MAX_LINES))
	_list.text = "\n".join(shown)
	_scroll.custom_minimum_size.y = minf(MAX_LIST_HEIGHT, shown.size() * LINE_HEIGHT + 8.0)
	_box.visible = true


## Hides the panel.
func hide_panel() -> void:
	_box.visible = false


## True while the panel is on screen.
func is_showing() -> bool:
	return _box.visible


## The text of the error list (for tests).
func list_text() -> String:
	return _list.text


func _build() -> void:
	_box = PanelContainer.new()
	_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 24)
	_box.offset_top = 24.0
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.07, 0.08, 0.94)
	style.border_color = Color(0.85, 0.30, 0.30)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(16)
	_box.add_theme_stylebox_override(&"panel", style)
	add_child(_box)

	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 10)
	_box.add_child(column)

	var header: HBoxContainer = HBoxContainer.new()
	column.add_child(header)
	_title = Label.new()
	_title.add_theme_color_override(&"font_color", Color(1.0, 0.55, 0.50))
	_title.add_theme_font_size_override(&"font_size", 22)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var close: Button = Button.new()
	close.text = "Close"
	close.pressed.connect(hide_panel)
	header.add_child(close)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_list = Label.new()
	_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_color_override(&"font_color", Color(0.95, 0.92, 0.88))
	_scroll.add_child(_list)

	var hint: Label = Label.new()
	hint.text = "Fix the files in data/ and press F5 to reload. The game keeps the previous content until the data validates."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override(&"font_color", Color(0.75, 0.75, 0.80))
	column.add_child(hint)
