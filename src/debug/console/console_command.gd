@abstract
class_name ConsoleCommand
extends RefCounted
## Base class of every debug console command (TECH §10). Adding one needs no
## registration: any non-abstract [code]class_name[/code] subclass under
## [code]res://src/[/code] is found by [method ConsoleRegistry.shared], the same
## way systems, sim commands and metric sources are. So a system adds its own
## commands next to its code, and parallel tasks never edit a shared list.
## [codeblock]
## class_name WaterConsoleCommand
## extends ConsoleCommand
##
## func command_name() -> String:
##     return "water"                       # what the player types first (lower case)
##
## func usage() -> String:
##     return "water <network id>"
##
## func summary() -> String:
##     return "Show a water network's supply and demand."
##
## func run(ctx: ConsoleContext, args: PackedStringArray) -> ConsoleReply:
##     if args.size() != 1 or not args[0].is_valid_int():
##         return ConsoleReply.fail("usage: " + usage())
##     var water: WaterSystem = ctx.get_world().system(&"water") as WaterSystem
##     return ConsoleReply.ok(water.describe(args[0].to_int()))
## [/codeblock]
## Rules:
## - Read the world through [method ConsoleContext.get_world]; never write it.
##   Changes go through a [SimCommand] pushed with [method ConsoleContext.push_command]
##   (debug-only commands are fine, for example [DebugSetCoinsCommand]), so command
##   logs and determinism hold.
## - [code]_init[/code] must take no arguments. Keep no state between runs.
## - [param args] are the words after the command name (quotes group words);
##   [ConsoleArgs] parses durations, times and numbers.


## The word that runs the command: lower case, no spaces, unique.
@abstract func command_name() -> String


## One line for [code]help[/code], such as "Set the coin balance."
@abstract func summary() -> String


## Runs the command with the words after its name.
@abstract func run(ctx: ConsoleContext, args: PackedStringArray) -> ConsoleReply


## How to call it, such as [code]coins [<n> | +<n> | -<n>][/code]. Default: the name.
func usage() -> String:
	return command_name()


## Longer help for [code]help <command>[/code]. Default: usage and summary.
func details() -> String:
	return "%s\n  %s" % [usage(), summary()]


## The usage line as a failed reply, for bad arguments.
func usage_error(reason: String = "") -> ConsoleReply:
	var prefix: String = reason + "\n" if not reason.is_empty() else ""
	return ConsoleReply.fail("%susage: %s" % [prefix, usage()])
