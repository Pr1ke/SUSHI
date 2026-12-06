class_name ScenarioConsoleCommand
extends StubConsoleCommand
## STUB: [code]scenario save <name>[/code] (TECH §10) exports the session as
## [code]scenarios/<name>.json[/code] through the ScenarioRecorder (TECH §10).
## No task builds the recorder yet; it needs per-command timing in the scenario
## format (M0-08 notes: an optional [code]"at_minute"[/code] per entry).


## See [method ConsoleCommand.command_name].
func command_name() -> String:
	return "scenario"


## See [method ConsoleCommand.usage].
func usage() -> String:
	return "scenario save <name>"


## See [method ConsoleCommand.summary].
func summary() -> String:
	return "Save this session as a scenario (stub)."


## See [method StubConsoleCommand.available_in].
func available_in() -> String:
	return "the ScenarioRecorder is built (no task yet, see TECH 10)"
