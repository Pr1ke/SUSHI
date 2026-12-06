class_name DebugOverlay
extends PanelContainer
## The F3 overlay (TECH §10, debug builds): fps, tick ms (average and p99),
## ticks behind, entity counts per kind and the focus state, in a small box in
## the top-right corner. Built in code; owned by the [code]DebugTools[/code]
## autoload. It reads [code]SimDriver[/code] and [code]FocusManager[/code] and
## refreshes [constant REFRESH_SECONDS] times per second while shown; the text
## itself comes from [method compose], which is pure.

## Seconds between text refreshes.
const REFRESH_SECONDS: float = 0.25
## Entity kinds listed before the rest are summed up.
const MAX_KINDS: int = 12
## Font size of the overlay text.
const FONT_SIZE: int = 14
## Frames averaged for the fps reading.
const FPS_WINDOW_FRAMES: int = 60

var _label: Label
var _since_refresh: float = 0.0
var _frames: TickStats = TickStats.new(FPS_WINDOW_FRAMES)


func _init() -> void:
	name = "DebugOverlay"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_left = -12.0
	offset_right = -12.0
	offset_top = 12.0
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.09, 0.78)
	style.set_content_margin_all(8.0)
	add_theme_stylebox_override(&"panel", style)
	var font: SystemFont = SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "Courier New", "monospace"])
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override(&"font", font)
	_label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_label.add_theme_color_override(&"font_color", Color(0.9, 0.95, 0.85))
	add_child(_label)


## Shows or hides the overlay.
func toggle() -> void:
	visible = not visible
	if visible:
		refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	_frames.add_ms(delta * 1000.0)
	_since_refresh += delta
	if _since_refresh >= REFRESH_SECONDS:
		refresh()


## Rebuilds the text from the running game now.
func refresh() -> void:
	_since_refresh = 0.0
	var stepper: TickAccumulator = SimDriver.stepper
	var focus: String = FocusPolicy.state_name(FocusManager.state)
	if not FocusManager.is_rendering():
		focus += " (not rendering)"
	# Averaged over the last frames: Engine.get_frames_per_second() only updates
	# once a second and reads 1 right after startup.
	var frame_ms: float = _frames.average_ms()
	var fps: float = 1000.0 / frame_ms if frame_ms > 0.0 else Engine.get_frames_per_second()
	_label.text = "\n".join(compose(SimDriver.world, fps, SimDriver.tick_stats,
			stepper.backlog(), stepper.dropped_total, SimDriver.speed, SimDriver.paused, focus))


## The overlay lines for [param world] and the given runtime numbers.
static func compose(world: SimWorld, fps: float, ticks: TickStats, behind: float, dropped: float,
		speed: float, paused: bool, focus: String) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var frame_ms: float = 1000.0 / fps if fps > 0.0 else 0.0
	lines.append("fps %d (%.1f ms)" % [roundi(fps), frame_ms])
	lines.append("tick %.3f ms avg  %.3f p99  (%d ticks)" % [ticks.average_ms(), ticks.percentile_ms(99.0),
			ticks.count()])
	lines.append("behind %.1f ticks  dropped %d" % [behind, roundi(dropped)])
	lines.append("speed %sx%s" % [_num(speed), "  PAUSED" if paused else ""])
	lines.append("focus %s" % focus)
	if world == null:
		lines.append("no world")
		return lines
	lines.append("day %d %s  tick %d" % [world.clock.day(), world.clock.time_string(), world.tick])
	lines.append("entities %d" % world.entities.count())
	var kinds: Array[StringName] = world.entities.kinds()
	var rest: int = 0
	for i: int in kinds.size():
		var n: int = world.entities.count_of_kind(kinds[i])
		if i < MAX_KINDS:
			lines.append("  %-18s %d" % [kinds[i], n])
		else:
			rest += n
	if rest > 0:
		lines.append("  (%d more kinds) %d" % [kinds.size() - MAX_KINDS, rest])
	return lines


static func _num(value: float) -> String:
	return str(roundi(value)) if is_equal_approx(value, roundf(value)) else "%.2f" % value
