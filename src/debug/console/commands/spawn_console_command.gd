class_name SpawnConsoleCommand
extends StubConsoleCommand
## STUB: [code]spawn customer <segment>[/code] (TECH §10) makes a customer of a
## segment arrive now. Customers arrive with M1-10; that task replaces this file.


## See [method ConsoleCommand.command_name].
func command_name() -> String:
	return "spawn"


## See [method ConsoleCommand.usage].
func usage() -> String:
	return "spawn customer <segment>"


## See [method ConsoleCommand.summary].
func summary() -> String:
	return "Make a customer arrive now (stub)."


## See [method StubConsoleCommand.available_in].
func available_in() -> String:
	return "M1-10 (customers)"
