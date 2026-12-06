class_name SaveTestSupport
extends RefCounted
## Test helpers for the save tests (M0-04).
##
## [code]user://[/code] is shared by every worktree and by the real game, so
## each test writes under its own folder from [method unique_root] and deletes
## it with [method remove_root].

## Parent of every test save folder.
const TEST_ROOT: String = "user://test_saves"

static var _counter: int = 0


## A fresh, unused folder under [constant TEST_ROOT], unique to this process
## and call.
static func unique_root(tag: String) -> String:
	_counter += 1
	return TEST_ROOT.path_join("%s_%d_%d_%d" % [tag, OS.get_process_id(), Time.get_ticks_usec(), _counter])


## Deletes [param root] and, when nothing else is left in it, [constant TEST_ROOT].
static func remove_root(root: String) -> void:
	SaveStore.remove_tree(root)
	if DirAccess.dir_exists_absolute(TEST_ROOT) and DirAccess.get_directories_at(TEST_ROOT).is_empty() \
			and DirAccess.get_files_at(TEST_ROOT).is_empty():
		DirAccess.remove_absolute(TEST_ROOT)


## A bare world with [CounterSystem] (the factory the save tests load with).
static func counter_world(world_seed: int) -> SimWorld:
	var world: SimWorld = SimWorld.new(world_seed)
	world.add_system(CounterSystem.new())
	return world


## [method counter_world] as a [SaveDocument.to_world] factory.
static func counter_factory() -> Callable:
	return func(world_seed: int) -> SimWorld: return counter_world(world_seed)


## Runs [param world] from its current tick up to [param until_tick], pushing a
## [CounterAddCommand] before every 97th tick (some get rejected at the cap).
static func run_with_commands(world: SimWorld, until_tick: int) -> void:
	var amounts: Array[int] = [5, 12, -3, 40, -20, 70, 9, -100, 2]
	while world.tick < until_tick:
		if world.tick % 97 == 11:
			world.commands.push(CounterAddCommand.new(amounts[world.tick % amounts.size()]))
		world.step()
