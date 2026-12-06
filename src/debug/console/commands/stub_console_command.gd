@abstract
class_name StubConsoleCommand
extends ConsoleCommand
## Base of the TECH §10 console commands whose systems don't exist yet. They are
## listed by [code]help[/code] and answer "not available until <task>". The task
## that builds the system replaces the stub with a real [ConsoleCommand] of the
## same name (delete the stub file; names must stay unique).


## The task (and what it adds) that makes the command work, for example
## "M1-10 (customers)".
@abstract func available_in() -> String


## See [method ConsoleCommand.run].
func run(_ctx: ConsoleContext, _args: PackedStringArray) -> ConsoleReply:
	return ConsoleReply.fail("'%s' is not available until %s." % [usage(), available_in()])
