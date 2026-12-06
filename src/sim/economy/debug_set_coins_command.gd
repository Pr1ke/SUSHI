class_name DebugSetCoinsCommand
extends SimCommand
## Debug only: sets the player's coin balance (the console's [code]coins <n>[/code],
## TECH §10). It is an ordinary command, so it lands in command logs and replays
## like any other change to the sim.
## [codeblock]
## SimDriver.push_command(DebugSetCoinsCommand.new(500))
## [/codeblock]
## Pushes [code]coins_changed[/code] with reason [code]"debug_set_coins"[/code]
## (through [method WalletSystem.add]). Nothing in the game issues it; only the
## debug console does.

## The balance to set. Never negative (D10).
var coins: int = 0


## A command setting the balance to [param p_coins].
func _init(p_coins: int = 0) -> void:
	coins = p_coins


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"debug_set_coins"


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	if coins < 0:
		return "Coins can't be negative"
	if WalletSystem.of(world) == null:
		return "This world has no wallet"
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	WalletSystem.add(world, coins - WalletSystem.balance(world), type_id())


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"coins": coins}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	coins = DataRead.as_int(args.get("coins"))
