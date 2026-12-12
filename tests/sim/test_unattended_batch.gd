extends GutTest
## M1-11: cook jobs and unattended machine batches. The rice cooker's cook job
## takes `operator_minutes` (2), then the machine runs the remaining 38 minutes
## alone and puts the shari out; an OPERATE machine (the rice mill) is unchanged.

var world: SimWorld


func before_each() -> void:
	world = NewGame.create_world(5)
	world.step()


## The shack's rice cooker machine state ( stocked by the caller).
func _rice_cooker() -> MachineState:
	var grid: WorldGrid = world.map(NewGame.SHACK)
	var structures: Array[PlacedStructure] = grid.structures_of(&"rice_cooker")
	assert_gt(structures.size(), 0, "the shack has a rice cooker")
	return MachineSystem.of(world).machine(structures[0].id)


## Puts the cook_shari inputs into the rice cooker.
func _stock_cooker(m: MachineState) -> void:
	m.input.add(ItemStack.of(&"rice", 2))
	m.input.add(ItemStack.of(&"rice_vinegar", 1))


func test_operate_starts_a_two_minute_load_then_runs_alone() -> void:
	var m: MachineState = _rice_cooker()
	_stock_cooker(m)
	assert_eq(MachineSystem.of(world).operate(world, m.id), "")
	assert_eq(m.input.units(&"rice"), 0)
	assert_eq(m.input.units(&"rice_vinegar"), 0)
	assert_eq(m.recipe_id, &"cook_shari")
	assert_eq(m.progress_min, 2.0, "the operator's 2 minutes are already spent")
	assert_eq(MachineSystem.of(world).can_run_now(world, m.id), "Busy", "no second batch while it runs")


func test_batch_finishes_alone_after_operator_minutes() -> void:
	var m: MachineState = _rice_cooker()
	_stock_cooker(m)
	MachineSystem.of(world).operate(world, m.id)
	var ticks: int = GameClock.ticks_from_minutes(38.0)
	for i: int in ticks:
		world.step()
	assert_eq(m.output.units(&"shari"), 10)
	assert_eq(m.recipe_id, &"")
	assert_eq(m.progress_min, 0.0)
	assert_eq(m.batches, 1)


func test_status_is_working_while_the_unattended_batch_runs() -> void:
	var m: MachineState = _rice_cooker()
	_stock_cooker(m)
	MachineSystem.of(world).operate(world, m.id)
	for i: int in 10:
		world.step()
	assert_eq(m.status, MachineState.WORKING)


func test_fast_forward_finishes_the_unattended_batch() -> void:
	var m: MachineState = _rice_cooker()
	_stock_cooker(m)
	MachineSystem.of(world).operate(world, m.id)
	world.fast_forward_step(60.0)
	assert_eq(m.output.units(&"shari"), 10)
	assert_eq(m.recipe_id, &"")


func test_cook_job_is_posted_for_the_rice_cooker() -> void:
	var m: MachineState = _rice_cooker()
	_stock_cooker(m)
	# The scan only posts when shari runs low and opening is near (M1-11 step 2);
	# a fresh world starts at dawn, before the shack's 11:00 opening.
	world.clock.skip_to_time_of_day(10, 30)
	DockSystem.of(world).hatch_on(NewGame.SHACK).stock.add(ItemStack.of(&"shari", 5))
	var staff: StaffSystem = StaffSystem.of(world)
	staff.auto_jobs = true
	JobProducers.scan(world, staff.board, world.content.balance().staff)
	var job: Job = null
	for j: Job in staff.board.jobs():
		if j.target_id == m.id:
			job = j
			break
	assert_not_null(job, "a job is posted for the rice cooker")
	if job == null:
		return
	assert_eq(job.kind, Job.COOK, "a cook machine gets a cook job")
	assert_eq(JobWork.work_minutes(world, job, world.content.balance().staff), 2.0,
			"the job's work is the operator minutes, not the batch time")


func test_rice_mill_keeps_its_operate_job() -> void:
	# The starting farm has no mill: build one on the owned plot of a test map.
	var small: SimWorld = GridTestSupport.small_world()
	small.step()
	var spot: Vector2i = Vector2i(6, 0)
	assert_eq(GridTestSupport.run(small, PlaceStructureCommand.new(GridTestSupport.MAP, &"rice_mill", spot)), "",
			"the mill places")
	var m: MachineState = MachineSystem.of(small).machine_at(small, GridTestSupport.MAP, spot)
	assert_not_null(m, "the machine system knows the new mill")
	if m == null:
		return
	var recipe: RecipeDef = small.content.recipes_in_group(&"rice_mill")[0]
	for amount: ItemAmount in recipe.inputs:
		m.input.add(ItemStack.of(amount.item, amount.qty))
	var staff: StaffSystem = StaffSystem.of(small)
	staff.auto_jobs = true
	JobProducers.scan(small, staff.board, small.content.balance().staff)
	var job: Job = null
	for j: Job in staff.board.jobs():
		if j.target_id == m.id:
			job = j
			break
	assert_not_null(job, "a job is posted for the rice mill")
	if job == null:
		return
	assert_eq(job.kind, Job.OPERATE, "an operator machine keeps its operate job")
	assert_eq(JobWork.work_minutes(small, job, small.content.balance().staff), 30.0,
			"an operate job works the whole batch time")
