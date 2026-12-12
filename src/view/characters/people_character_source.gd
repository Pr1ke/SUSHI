class_name PeopleCharacterSource
extends CharacterSource
## The composite character source of the real world (M1-10 design §8): it holds
## a [class StaffCharacterSource] (the Owner and the hired staff) and a
## [class CustomerCharacterSource] (the guests of every restaurant) and presents
## them as one cast. [method characters_on] merges both lists sorted by id
## (entity ids are unique across kinds), [method revision] sums both revisions.
## [method refresh], [method bind_driver] and [method unbind_driver] call both
## parts. [class WorldView] uses this wherever it used to hold a
## StaffCharacterSource; the stub casts keep their own source.

## The staff half (the Owner and the hired staff).
var _staff: StaffCharacterSource = StaffCharacterSource.new()
## The customer half (the guests of every restaurant).
var _customers: CustomerCharacterSource = CustomerCharacterSource.new()


## Copies both halves of [param world]'s people into their snapshots.
func refresh(world: SimWorld) -> void:
	_staff.refresh(world)
	_customers.refresh(world)


## Follows [code]SimDriver.ticks_advanced[/code], calling [method refresh] with
## [member SimDriver.world] after every batch of ticks.
func bind_driver() -> void:
	_staff.bind_driver()
	_customers.bind_driver()


## Stops following SimDriver.
func unbind_driver() -> void:
	_staff.unbind_driver()
	_customers.unbind_driver()


## The staff half.
func staff() -> StaffCharacterSource:
	return _staff


## The customer half.
func customers() -> CustomerCharacterSource:
	return _customers


## Both halves on [param map_id], merged and sorted by id.
func characters_on(map_id: StringName) -> Array[CharacterSnapshot]:
	var out: Array[CharacterSnapshot] = []
	out.append_array(_staff.characters_on(map_id))
	out.append_array(_customers.characters_on(map_id))
	out.sort_custom(func(a: CharacterSnapshot, b: CharacterSnapshot) -> bool: return a.id < b.id)
	return out


## The sum of both halves' revisions.
func revision() -> int:
	return _staff.revision() + _customers.revision()
