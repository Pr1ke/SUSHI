class_name CoinsConsoleCommand
extends ConsoleCommand
## [code]coins[/code] shows the balance; [code]coins <n>[/code] sets it,
## [code]coins +<n>[/code] / [code]coins -<n>[/code] change it. The change is a
## [DebugSetCoinsCommand], applied on the next tick.


## See [method ConsoleCommand.command_name].
func command_name() -> String:
	return "coins"


## See [method ConsoleCommand.usage].
func usage() -> String:
	return "coins [<n> | +<n> | -<n>]"


## See [method ConsoleCommand.summary].
func summary() -> String:
	return "Show, set or change the coin balance."


## See [method ConsoleCommand.run].
func run(ctx: ConsoleContext, args: PackedStringArray) -> ConsoleReply:
	var world: SimWorld = ctx.get_world()
	var balance: int = WalletSystem.balance(world)
	if args.is_empty():
		return ConsoleReply.ok("coins: %d" % balance)
	if args.size() != 1 or not ConsoleArgs.is_int(args[0]):
		return usage_error()
	var text: String = args[0].strip_edges()
	var amount: int = text.to_int()
	var target: int = balance + amount if text.begins_with("+") or text.begins_with("-") else amount
	var command: DebugSetCoinsCommand = DebugSetCoinsCommand.new(target)
	var reason: String = command.validate(world)
	if not reason.is_empty():
		return ConsoleReply.fail(reason)
	ctx.push_command(command)
	return ConsoleReply.ok("coins: %d -> %d (%s)" % [balance, target, _when(ctx)])


static func _when(ctx: ConsoleContext) -> String:
	return "applies when the game resumes" if ctx.is_paused() else "applies on the next tick"
