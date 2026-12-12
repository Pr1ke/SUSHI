# Implementer cheatsheet

Read this before every packet. It condenses `CLAUDE.md` and `docs/TECH.md` §3. Where the two disagree, those files win. Ask in your report.

## The project in one paragraph
"Reel to Roll" is a cozy isometric automation game built with Godot 4.7.2 and typed GDScript:
- **Maps.** The farm is an outdoor map with fish tanks and crop plots. Each restaurant is its own interior map with a kitchen line. All maps simulate at all times.
- **Simulation.** It is plain data, advanced on a fixed 10 Hz tick (1 tick = 0.12 game minutes), and deterministic.
- **View and UI.** Views read the sim's state. The UI changes the sim only by queueing Commands.
- **Content.** Numbers and definitions live in `data/*.json`.

## Hard rules (a violation fails review)
1. **No engine state in the sim.** `src/core/` and `src/sim/` never use Nodes, the scene tree, signals, `Time`, `OS`, `Input`, `randf()`, `randi()` or `randomize()`.
   - Randomness comes from `world.rng(&"<stream>")` only.
   - The sim reports outward with `world.events.push(type, entity, data)`.
   - `tests/integration/test_sim_purity.gd` enforces this.
2. **Determinism.** The same seed plus the same commands must give the same `world.state_hash()`.
   - Iterate in a stable order: arrays, or dictionaries in insertion order. When the order could vary, sort ids first.
   - Break ties by id.
3. **Content in data.** No content numbers in code: no prices, durations, capacities or speeds.
   - Add the field to `data/*.json` with a `_note`.
   - Read it through the matching Def class in `src/core/content/defs/`. Fields there are validated with `r.req_int` and `r.opt_float`.
   - Add the number to the matching table in `docs/CONTENT.md`, if the packet says so.
4. **Typed GDScript.** Every variable, parameter, return value and loop variable has a type. Untyped code is a compile error in this project.
5. **Size and docs.**
   - At most about 400 lines per file. One `class_name` per file, file names in `snake_case.gd`.
   - Every public class, function, const and var gets a `##` doc comment.
6. **Persistence.**
   - State classes `extends RefCounted` and implement `to_dict()` and `static func from_dict(d: Dictionary)`.
   - Systems save through `save_state()` and `load_state()`.
   - Save every accumulating float with `ExactFloat.encode(value)` and read it with `ExactFloat.decode(value)`. Plain JSON floats can come back one bit off, which breaks the save → load hash test.
   - Save item stacks with `ItemBuffer.stacks_to_save()` or `ItemStack.to_save_dict()`, never with `to_dict()`.
7. **Background first.** Nothing may need player input to keep running. Every failure is gradual, raises an event, and can be recovered. Never lose items silently: they go back, wait, or become loose crates (`Inventory.drop_loose`).
8. **Address by tile.** Commands find a structure by `(map, cell)`, never by entity id. Ids shift when someone adds a starting structure.

## Idioms used here (copy these)
```gdscript
var stacks: Array[ItemStack] = []                    # typed arrays
var by_map: Dictionary[StringName, DockState] = {}   # typed dictionaries (Godot 4.4+)
const ID: StringName = &"docks"                      # StringName literals use &"..."
for i: int in n:                                     # typed loop variables
for map_id: StringName in world.map_ids():
var b: BalanceDef = world.content.balance()          # flat fields: b.crate_units
var def: BuildingDef = world.content.building(&"export_dock")
var grid: WorldGrid = world.map(NewGame.FARM)        # NewGame.FARM = &"farm", NewGame.SHACK = &"shack"
var x: int = DataRead.as_int(d.get("x"))             # reading saved or JSON data, always through DataRead
@warning_ignore("integer_division")                  # only on purpose, on the statement
```
- `:=` is almost never used (twice in the codebase). Write the type: `var n: int = 0`.
- To find another system, add `static func of(world: SimWorld) -> X: return world.system(ID) as X` to it.
- Systems don't touch each other's private state. Use the other system's query methods, `Inventory` (static), or events.

## Skeletons
**A system.** It is found automatically if it lives under `src/sim/` and has a `class_name`. `_init` must work without arguments.
```gdscript
class_name DockSystem
extends ItemHolderSystem          # or SimSystem if it holds no items
## One-paragraph doc: what it owns, slot in TECH §3.3, events it pushes.

## System id (and save key).
const ID: StringName = &"docks"

## See [method SimSystem.system_id].
func system_id() -> StringName:
	return ID

## See [method SimSystem.order].
func order() -> int:
	return TickOrder.LOGISTICS

## Advances one tick (dt_min = 0.12).
func tick(world: SimWorld, dt_min: float) -> void:
	pass

## Coarse step of dt_min minutes (30 by default). Never more output than live ticks.
func fast_forward(world: SimWorld, dt_min: float) -> void:
	pass

## See [method SimSystem.save_state].
func save_state() -> Dictionary:
	return {}

## See [method SimSystem.load_state]. Must accept {} (old saves).
func load_state(data: Dictionary) -> void:
	pass
```
**A command** (pattern from `src/sim/items/set_storage_filter_command.gd`). It is registered automatically.
- `_init(p_map: StringName = &"", p_cell: Vector2i = Vector2i.ZERO, ...)`: every argument has a default.
- `func type_id() -> StringName`: a stable snake_case id.
- `func validate(world: SimWorld) -> String`: return `""` when valid, otherwise a player-facing reason. It must **not** change the world.
- `func apply(world: SimWorld) -> void`
- `func args_to_dict() -> Dictionary` and `func args_from_dict(args: Dictionary) -> void`, with log args `{"map", "x", "y", ...}`

**A test** (GUT). Put it in `tests/sim/test_<thing>.gd` or `tests/integration/test_<thing>.gd`.
```gdscript
extends GutTest
## M1-17: what this file proves.

var world: SimWorld

func before_each() -> void:
	world = NewGame.create_world(5)

func _run(command: SimCommand) -> String:
	return GridTestSupport.run(world, command)     # queues it AND runs one tick; returns the rejection reason or ""

func _ticks(n: int) -> void:
	for i: int in n:
		world.step()

func test_something_specific() -> void:
	assert_eq(_run(PlaceStructureCommand.new(NewGame.FARM, &"storage_shelf", Vector2i(62, 120))), "")
	_ticks(500)    # 500 ticks = 60 game minutes
	assert_eq(world.events.of_type(&"crate_sent").size(), 0)   # events only hold the LAST tick
```
- Helpers already exist in `tests/support/`: `GridTestSupport`, `StorageTestSupport` (`put`, `store`, `census`), `LivestockTestSupport`, `CropTestSupport` and `SaveTestSupport`. Use them before writing new ones.
- Events are cleared at the start of every tick. To count events over many ticks, collect `world.events.of_type(...)` after each `world.step()`.
- Save round trip: copy the pattern from `tests/integration/test_storage_save.gd`. Determinism: copy it from `tests/integration/test_determinism.gd`.

## Commands (repo root)
```
pwsh -NoProfile -File tools/test.ps1                  # all tests; exit 0 = pass. Log: out/logs/test.log
pwsh -NoProfile -File tools/test.ps1 -Filter test_dock   # only matching test scripts
pwsh -NoProfile -File tools/lint.ps1                  # every warning is an error. Log: out/logs/lint.log
pwsh -NoProfile -File tools/run.ps1 -Scenario shack -QuitAfter 300
```
Until packet P00 is merged, these scripts don't run on Linux. Check `QUEUE.md`.

## Git
- Work on the packet's branch. Commit small, with messages like `M1-17: <what>`. Never commit `override.cfg`, `out/` or `.godot/`.
- Don't merge, rebase onto main, or push unless the packet says so.

## Where things are
| Need | Look at |
|---|---|
| Sim core contracts | `src/core/sim_system.gd`, `sim_command.gd`, `sim_world.gd`, `tick_order.gd` |
| Items, buffers, storage | `src/sim/items/` (`ItemBuffer`, `ItemHolderSystem`, `Inventory`, `StorageSystem`) |
| Grid, placement, new game | `src/sim/world/` (`WorldGrid`, `Placement`, `NewGame`, `PlaceStructureCommand`) |
| Content definitions | `src/core/content/defs/*.gd`, `data/*.json` |
| Scenarios | `scenarios/*.json` (TECH §10) |
| Views | `src/view/`, read-only consumers of sim state |
