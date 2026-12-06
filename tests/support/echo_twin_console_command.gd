class_name EchoTwinConsoleCommand
extends EchoConsoleCommand
## Test-only (M0-11): another class that claims the name "echo" (or
## [member name_override]), to test the registry's name rules.

## Name to claim instead of "echo".
var name_override: String = ""


## See [method ConsoleCommand.command_name].
func command_name() -> String:
	return name_override if not name_override.is_empty() else super.command_name()
