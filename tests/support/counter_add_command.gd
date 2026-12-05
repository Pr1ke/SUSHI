class_name CounterAddCommand
extends SimCommand
## Test-only command (M0-02): adds [member amount] to [CounterSystem]'s value.
## Rejected when the amount is 0 or the value would leave 0..[constant CAP].

## Stable type id.
const TYPE: StringName = &"counter_add"
## Highest value the counter may reach.
const CAP: int = 100

## Amount to add (may be negative).
var amount: int = 0


## Creates the command. Registries call it without arguments.
func _init(p_amount: int = 0) -> void:
	amount = p_amount


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return TYPE


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var counter: CounterSystem = world.system(CounterSystem.ID) as CounterSystem
	if counter == null:
		return "no counter system"
	if amount == 0:
		return "amount must not be zero"
	if counter.value + amount > CAP:
		return "counter would exceed %d" % CAP
	if counter.value + amount < 0:
		return "counter would go below 0"
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var counter: CounterSystem = world.system(CounterSystem.ID) as CounterSystem
	counter.value += amount
	counter.history.append(amount)


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"amount": amount}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	amount = DataRead.as_int(args.get("amount"))
