class_name DebugConsole
extends PanelContainer
## The backtick console (TECH §10, debug builds): a dark strip across the top of
## the window with the output above an input line. Built in code; owned by the
## [code]DebugTools[/code] autoload ([code]src/debug/debug_tools.gd[/code]), which
## toggles it.
## [codeblock]
## console.toggle()
## console.submit("ff 1d")     # same as typing it and pressing Enter
## [/codeblock]
## Enter runs the line; Up/Down walk the history; Tab completes a command name.
## Every line and reply is also printed to stdout as [code][console] ...[/code],
## so scripted runs ([code]--console-exec[/code]) leave a trace in the log.

## Fraction of the window height the console covers.
const HEIGHT_FRACTION: float = 0.42
## Output lines kept before the oldest are dropped.
const MAX_OUTPUT_LINES: int = 400
## Font size of the console text.
const FONT_SIZE: int = 15
## Colours: background, typed lines, replies, errors.
const BG_COLOR: Color = Color(0.05, 0.06, 0.09, 0.9)
## See [constant BG_COLOR].
const INPUT_COLOR: Color = Color(0.55, 0.85, 0.95)
## See [constant BG_COLOR].
const TEXT_COLOR: Color = Color(0.9, 0.92, 0.88)
## See [constant BG_COLOR].
const ERROR_COLOR: Color = Color(1.0, 0.55, 0.5)

## Commands available (default: [method ConsoleRegistry.shared]).
var registry: ConsoleRegistry = null
## What the commands act on (default: [DriverConsoleContext]).
var context: ConsoleContext = null

var _output: RichTextLabel
var _input: LineEdit
var _history: PackedStringArray = PackedStringArray()
var _history_index: int = 0
var _line_count: int = 0


func _init() -> void:
	name = "DebugConsole"
	visible = false
	_build()


func _ready() -> void:
	if registry == null:
		registry = ConsoleRegistry.shared()
	if context == null:
		context = DriverConsoleContext.new()
	print_line("Debug console. Type 'help' for the commands; ` closes it.", TEXT_COLOR)


## True while shown.
func is_open() -> bool:
	return visible


## Shows the console and focuses the input line.
func open() -> void:
	visible = true
	_input.grab_focus.call_deferred()


## Hides the console and gives the keyboard back to the game.
func close() -> void:
	_input.release_focus()
	visible = false


## Opens or closes the console.
func toggle() -> void:
	if visible:
		close()
	else:
		open()


## Runs [param line] as if it were typed: echoes it, runs it, shows the reply.
func submit(line: String) -> ConsoleReply:
	var text: String = line.strip_edges()
	if text.is_empty():
		return ConsoleReply.ok("")
	if _history.is_empty() or _history[_history.size() - 1] != text:
		_history.append(text)
	_history_index = _history.size()
	print_line("> " + text, INPUT_COLOR)
	var reply: ConsoleReply = registry.execute(text, context)
	if not reply.text.is_empty():
		print_line(reply.text, TEXT_COLOR if reply.success else ERROR_COLOR)
	return reply


## Appends [param text] (one or more lines) to the output in [param color], and
## prints it to stdout.
func print_line(text: String, color: Color = TEXT_COLOR) -> void:
	print("[console] " + text.replace("\n", "\n[console] "))
	_output.push_color(color)
	_output.add_text(text + "\n")
	_output.pop()
	_line_count += text.count("\n") + 1
	while _line_count > MAX_OUTPUT_LINES and _output.get_paragraph_count() > 1:
		_output.remove_paragraph(0)
		_line_count -= 1


func _build() -> void:
	set_anchors_preset(Control.PRESET_TOP_WIDE)
	anchor_bottom = HEIGHT_FRACTION
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = BG_COLOR
	style.set_content_margin_all(10.0)
	add_theme_stylebox_override(&"panel", style)
	var font: SystemFont = SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "Courier New", "monospace"])
	var box: VBoxContainer = VBoxContainer.new()
	add_child(box)
	_output = RichTextLabel.new()
	_output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_output.scroll_following = true
	_output.selection_enabled = true
	_output.focus_mode = Control.FOCUS_NONE
	_output.add_theme_font_override(&"normal_font", font)
	_output.add_theme_font_size_override(&"normal_font_size", FONT_SIZE)
	box.add_child(_output)
	_input = LineEdit.new()
	_input.placeholder_text = "command (help lists them)"
	_input.add_theme_font_override(&"font", font)
	_input.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_input.text_submitted.connect(_on_submitted)
	_input.gui_input.connect(_on_input_key)
	box.add_child(_input)


func _on_submitted(text: String) -> void:
	_input.clear()
	submit(text)


func _on_input_key(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	match key.keycode:
		KEY_UP:
			_recall(-1)
		KEY_DOWN:
			_recall(1)
		KEY_TAB:
			_complete()
		_:
			return
	_input.accept_event()


func _recall(step: int) -> void:
	if _history.is_empty():
		return
	_history_index = clampi(_history_index + step, 0, _history.size())
	_input.text = _history[_history_index] if _history_index < _history.size() else ""
	_input.caret_column = _input.text.length()


func _complete() -> void:
	var text: String = _input.text.strip_edges()
	if text.contains(" "):
		return
	var matches: PackedStringArray = registry.complete(text)
	if matches.size() == 1:
		_input.text = matches[0] + " "
		_input.caret_column = _input.text.length()
	elif matches.size() > 1:
		print_line("  ".join(matches), TEXT_COLOR)
