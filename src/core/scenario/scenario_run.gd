class_name ScenarioRun
extends RefCounted
## Builds the world of a [Scenario] (TECH §10), headless and deterministic:
## [codeblock]
## var run: ScenarioRun = ScenarioRun.start(ScenarioLoader.load_named("style_frame"))
## if run.is_ok():
##     SimDriver.set_world(run.world)
## [/codeblock]
## Steps:
## 1. [method NewGame.create_world] with the scenario's seed (both start maps'
##    contents, starting coins).
## 2. The clock jumps to the scenario's [member Scenario.start_time], if any.
## 3. Every command is pushed, then one tick runs: they apply in log order.
##    A rejected command becomes one line in [member errors]; the run goes on.
## 4. [member Scenario.advance_minutes] of game time are simulated tick by tick.
## The same scenario always gives the same [method SimWorld.state_hash].

## The built world (null only when the scenario itself was invalid).
var world: SimWorld = null
## The scenario that was run.
var scenario: Scenario = null
## Problems: the scenario's load errors, or one line per rejected command
## ("<file>: commands[i] (<type>): rejected: <reason>").
var errors: PackedStringArray = PackedStringArray()


## True when the scenario loaded and every command applied.
func is_ok() -> bool:
	return world != null and errors.is_empty()


## Builds [param p_scenario]'s world. [param content] replaces the shared
## content (tests). An invalid scenario is not run: [member world] stays null
## and [member errors] holds its load errors.
static func start(p_scenario: Scenario, content: ContentDB = null) -> ScenarioRun:
	var run: ScenarioRun = ScenarioRun.new()
	run.scenario = p_scenario
	if not p_scenario.is_valid():
		run.errors = p_scenario.errors.duplicate()
		return run
	var w: SimWorld = NewGame.create_world(p_scenario.world_seed, content)
	run.world = w
	if p_scenario.has_start_time():
		w.clock.skip_to_time_of_day(p_scenario.start_time.x, p_scenario.start_time.y)
	var commands: Array[SimCommand] = p_scenario.make_commands()
	if not commands.is_empty():
		for command: SimCommand in commands:
			w.commands.push(command)
		w.step()
		for e: SimEvent in w.events.of_type(CommandSystem.EVENT_REJECTED):
			var command_obj: Object = e.data.get("command")
			var index: int = commands.find(command_obj as SimCommand)
			run.errors.append("%s.json: commands[%d] (%s): rejected: %s" % [p_scenario.name, index,
					DataRead.as_string(e.data.get("type")), DataRead.as_string(e.data.get("reason"))])
	for i: int in p_scenario.advance_ticks():
		w.step()
	return run
