extends GutTest
## M1-10 step 2: the debug_stub_pass command (design §6) and the stub pass of
## [class CustomerFlow].

const SHACK: StringName = NewGame.SHACK


var world: SimWorld


func before_each() -> void:
	world = CustomerTestSupport.world(5)
	CustomerTestSupport.stop_arrivals(world)


func _r() -> RestaurantState:
	return CustomerTestSupport.restaurant(world)


func test_the_command_is_registered() -> void:
	assert_true(CommandRegistry.shared().has_type(&"debug_stub_pass"), "registered automatically")
	assert_true(CommandRegistry.shared().has_type(&"debug_set_arrivals"), "the arrivals switch too")


func test_validate() -> void:
	var cmd: DebugStubPassCommand = DebugStubPassCommand.new(SHACK, 5.0)
	assert_eq(cmd.validate(world), "", "the shack is a restaurant interior")
	assert_ne(DebugStubPassCommand.new(NewGame.FARM, 5.0).validate(world), "", "the farm is outdoor")
	assert_ne(DebugStubPassCommand.new(&"nowhere", 5.0).validate(world), "", "unknown map")
	assert_ne(DebugStubPassCommand.new(SHACK, 5.0, 1.5).validate(world), "", "quality above 1")
	assert_ne(DebugStubPassCommand.new(SHACK, 5.0, -0.1).validate(world), "", "quality below 0")
	assert_ne(DebugStubPassCommand.new(SHACK, 5.0, 0.5, 101.0).validate(world), "", "freshness above 100")
	assert_eq(DebugStubPassCommand.new(SHACK, 0.0).validate(world), "", "0 minutes is allowed (clears)")


func test_apply_sets_and_clears_the_stub_pass() -> void:
	var cmd: DebugStubPassCommand = DebugStubPassCommand.new(SHACK, 5.0, 0.75, 80.0)
	cmd.apply(world)
	assert_eq(_r().stub_pass, {"minutes": 5.0, "quality": 0.75, "freshness": 80.0}, "set")
	DebugStubPassCommand.new(SHACK, 0.0).apply(world)
	assert_eq(_r().stub_pass, {}, "0 clears")


func test_args_round_trip() -> void:
	var args: Dictionary = DebugStubPassCommand.new(SHACK, 3.0, 0.5, 50.0).args_to_dict()
	var cmd: DebugStubPassCommand = DebugStubPassCommand.new()
	cmd.args_from_dict(args)
	assert_eq(cmd.map_id, SHACK)
	assert_eq(cmd.minutes, 3.0)
	assert_eq(cmd.quality, 0.5)
	assert_eq(cmd.freshness, 50.0)


## A ticket older than the stub's minutes is served with the stub quality;
## younger tickets are left alone; the stub keeps serving every new ticket.
func test_the_stub_serves_oldest_tickets() -> void:
	DebugStubPassCommand.new(SHACK, 5.0, 0.75, 80.0).apply(world)
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 1)
	var ordered: bool = CustomerTestSupport.advance_until(world, func() -> bool: return not _r().tickets.is_empty(), 10.0)
	assert_true(ordered, "the group ordered")
	# Let the tick age past the 5 minute stub.
	for i: int in GameClock.ticks_from_minutes(6):
		world.step()
	assert_true(_r().tickets.is_empty(), "the old ticket was served")
	assert_true(g.members[0].served, "the member is served")
	assert_eq(g.members[0].quality, 0.75, "with the stub quality")
	assert_eq(g.members[0].freshness, 80.0, "and freshness")


## The stub survives save/load (design §6).
func test_stub_survives_save_load() -> void:
	DebugStubPassCommand.new(SHACK, 5.0, 0.6, 70.0).apply(world)
	var doc: SaveDocument = SaveDocument.from_json(SaveDocument.from_world(world).to_json())
	assert_true(doc.is_ok(), doc.error)
	var restored: SimWorld = doc.to_world()
	assert_eq(RestaurantSystem.of(restored).restaurant(SHACK).stub_pass,
			{"minutes": 5.0, "quality": 0.6, "freshness": 70.0}, "the stub passes through")
