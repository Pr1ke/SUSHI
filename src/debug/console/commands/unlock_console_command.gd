class_name UnlockConsoleCommand
extends StubConsoleCommand
## STUB: [code]unlock all[/code] (TECH §10) unlocks every research node. Research
## and unlocks arrive with M3-05; that task replaces this file.


## See [method ConsoleCommand.command_name].
func command_name() -> String:
	return "unlock"


## See [method ConsoleCommand.usage].
func usage() -> String:
	return "unlock all"


## See [method ConsoleCommand.summary].
func summary() -> String:
	return "Unlock all research (stub)."


## See [method StubConsoleCommand.available_in].
func available_in() -> String:
	return "M3-05 (research and unlocks)"
