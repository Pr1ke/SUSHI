class_name EchoConsoleCommand
extends ConsoleCommand
## Test-only console command (M0-11): replies with its arguments joined by "|".
## It lives under res://tests/, so [method ConsoleRegistry.shared] never sees it;
## tests register it on their own registry.


## See [method ConsoleCommand.command_name].
func command_name() -> String:
	return "echo"


## See [method ConsoleCommand.summary].
func summary() -> String:
	return "Repeat the arguments (test only)."


## See [method ConsoleCommand.run].
func run(_ctx: ConsoleContext, args: PackedStringArray) -> ConsoleReply:
	return ConsoleReply.ok("|".join(args))
