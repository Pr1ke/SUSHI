class_name FakePayrollSystem
extends SimSystem
## Test double for M1-06's staff: offers [code]daily_wages[/code] like a real
## [code]StaffSystem[/code] will ([constant EconomySystem.WAGE_METHOD]).

## Coins of wages per day.
var wages: int = 0


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return &"fake_payroll"


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.JOBS


## Nothing to do.
func tick(_world: SimWorld, _dt_min: float) -> void:
	pass


## Nothing to do.
func fast_forward(_world: SimWorld, _dt_min: float) -> void:
	pass


## The wages due per day.
func daily_wages(_world: SimWorld) -> int:
	return wages
