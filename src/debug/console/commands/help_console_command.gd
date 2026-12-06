class_name HelpConsoleCommand
extends ConsoleCommand
## [code]help[/code] lists every console command; [code]help <command>[/code]
## shows one command's details.


## See [method ConsoleCommand.command_name].
func command_name() -> String:
	return "help"


## See [method ConsoleCommand.usage].
func usage() -> String:
	return "help [<command>]"


## See [method ConsoleCommand.summary].
func summary() -> String:
	return "List the commands, or explain one."


## See [method ConsoleCommand.run].
func run(ctx: ConsoleContext, args: PackedStringArray) -> ConsoleReply:
	var reg: ConsoleRegistry = ctx.registry if ctx.registry != null else ConsoleRegistry.shared()
	if args.size() > 1:
		return usage_error()
	if args.size() == 1:
		var command: ConsoleCommand = reg.find(args[0])
		if command == null:
			return ConsoleReply.fail("No command '%s'. Type 'help' for the list." % args[0])
		return ConsoleReply.ok(command.details())
	var lines: PackedStringArray = PackedStringArray()
	for name: String in reg.names():
		var command: ConsoleCommand = reg.find(name)
		lines.append("%-28s %s" % [command.usage(), command.summary()])
	return ConsoleReply.ok("\n".join(lines))
