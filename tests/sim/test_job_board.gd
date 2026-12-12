extends GutTest
## M1-06: Job and JobBoard. Dedupe by key, one reserver per job, best-job order
## (clicked jobs to the Owner first), the unreachable cooldown and the save
## round trip. No world needed: jobs come from Job.make with the real tuning.

var tuning: StaffTuning


func before_each() -> void:
	tuning = ContentDB.shared().balance().staff


func _job(kind: StringName, map_id: StringName, cell: Vector2i, owner_only: bool = false) -> Job:
	return Job.make(kind, map_id, 0, cell, tuning, owner_only)


func test_post_dedupes_by_key() -> void:
	var board: JobBoard = JobBoard.new()
	var first: int = board.post(_job(Job.HAUL, &"farm", Vector2i(1, 1)), 0)
	var second: int = board.post(_job(Job.FEED, &"farm", Vector2i(2, 2)), 0)
	assert_eq(first, 1)
	assert_eq(second, 2)
	var again: int = board.post(_job(Job.HAUL, &"farm", Vector2i(1, 1)), 1)
	assert_eq(again, first, "the same key returns the first id")
	assert_eq(board.size(), 2)
	var other: int = board.post(_job(Job.HAUL, &"farm", Vector2i(1, 2)), 1)
	assert_eq(other, 3, "a different cell gives a new id")
	assert_eq(board.size(), 3)


func test_a_job_is_reserved_by_one_staff_member() -> void:
	var board: JobBoard = JobBoard.new()
	var id: int = board.post(_job(Job.FEED, &"farm", Vector2i(3, 3)), 0)
	assert_true(board.reserve(id, 7))
	assert_false(board.reserve(id, 8), "already reserved")
	assert_false(board.reserve(999, 8), "no such job")
	board.release(id)
	assert_true(board.reserve(id, 8))


func test_best_for_orders_by_priority_then_distance_then_id() -> void:
	var board: JobBoard = JobBoard.new()
	var haul: int = board.post(_job(Job.HAUL, &"farm", Vector2i(1, 0)), 0)
	var far_feed: int = board.post(_job(Job.FEED, &"farm", Vector2i(9, 9)), 0)
	var near_feed: int = board.post(_job(Job.FEED, &"farm", Vector2i(5, 5)), 0)
	var haul_priority: int = tuning.job_priority.get(&"haul", 0)
	var feed_priority: int = tuning.job_priority.get(&"feed", 0)
	assert_eq(haul_priority, 30)
	assert_eq(feed_priority, 60)
	var owner_best: Job = board.best_for(0, &"fish_handler", true, &"farm", Vector2i(0, 0))
	assert_eq(owner_best.id, near_feed, "highest priority, then nearest")
	var porter_best: Job = board.best_for(0, &"porter", false, &"farm", Vector2i(0, 0))
	assert_eq(porter_best.id, haul, "only the haul fits a porter")
	var farmer_best: Job = board.best_for(0, &"farmer", false, &"farm", Vector2i(0, 0))
	assert_true(farmer_best == null, "a farmer has nothing to do here")
	assert_true(board.reserve(near_feed, 1))
	var owner_second: Job = board.best_for(0, &"fish_handler", true, &"farm", Vector2i(0, 0))
	assert_eq(owner_second.id, far_feed, "the reserved feed is skipped")
	assert_ne(far_feed, haul)


func test_staff_never_get_clicked_jobs_and_the_owner_takes_them_in_click_order() -> void:
	var board: JobBoard = JobBoard.new()
	var auto: int = board.post(_job(Job.FEED, &"farm", Vector2i(4, 4)), 0)
	var clicked_a: int = board.post(_job(Job.FEED, &"shack", Vector2i(12, 11), true), 0)
	var clicked_b: int = board.post(_job(Job.FEED, &"farm", Vector2i(7, 7), true), 1)
	assert_eq(clicked_a, auto + 1)
	assert_eq(clicked_b, auto + 2)
	var owner_best: Job = board.best_for(0, &"fish_handler", true, &"farm", Vector2i(0, 0))
	assert_eq(owner_best.id, clicked_a, "lowest clicked id, even on another map")
	var handler_best: Job = board.best_for(1, &"fish_handler", false, &"farm", Vector2i(0, 0))
	assert_eq(handler_best.id, auto, "staff never get clicked jobs")
	assert_true(board.reserve(clicked_a, 3))
	assert_true(board.reserve(clicked_b, 4))
	var owner_fallback: Job = board.best_for(0, &"fish_handler", true, &"farm", Vector2i(0, 0))
	assert_eq(owner_fallback.id, 1, "with every click reserved, the Owner takes normal work")


func test_unreachable_cools_down_but_clicks_do_not() -> void:
	var board: JobBoard = JobBoard.new()
	var id: int = board.post(_job(Job.FEED, &"farm", Vector2i(4, 4)), 0)
	board.mark_unreachable(id, 100, 250)          # cooldown until tick 350
	assert_eq(board.size(), 0)
	assert_eq(board.post(_job(Job.FEED, &"farm", Vector2i(4, 4)), 200), 0, "cooling down")
	var again: int = board.post(_job(Job.FEED, &"farm", Vector2i(4, 4)), 350)
	assert_eq(again, 2, "past the cooldown it posts again")
	var d: Dictionary = board.to_dict()
	assert_eq(DataRead.as_dict(d.get("cooldown", {})), {}, "the expired cooldown is gone from the save")
	var clicked: int = board.post(_job(Job.FEED, &"farm", Vector2i(4, 4), true), 200)
	assert_eq(clicked, 2, "clicked jobs ignore the cooldown")
	assert_eq(DataRead.as_dict(board.to_dict().get("cooldown", {})), {},
			"a clicked post never cools down")


func test_a_click_promotes_an_open_auto_job() -> void:
	var board: JobBoard = JobBoard.new()
	var auto: int = board.post(_job(Job.FEED, &"farm", Vector2i(4, 4)), 0)
	var clicked: int = board.post(_job(Job.FEED, &"farm", Vector2i(4, 4), true), 1)
	assert_eq(clicked, auto, "the open job is not posted again")
	var job: Job = board.job(auto)
	assert_true(job.owner_only)
	assert_eq(job.priority, 100)
	assert_eq(board.size(), 1)


func test_board_round_trip() -> void:
	var board: JobBoard = JobBoard.new()
	board.post(_job(Job.FEED, &"farm", Vector2i(4, 4)), 0)
	board.post(_job(Job.HAUL, &"farm", Vector2i(1, 1)), 0)
	board.post(_job(Job.FEED, &"shack", Vector2i(12, 11), true), 0)
	board.reserve(1, 3)
	board.mark_unreachable(3, 10, 250)
	var copy: JobBoard = JobBoard.from_dict(board.to_dict())
	assert_eq(copy.to_dict(), board.to_dict())
	assert_eq(copy.job(1).reserved_by, 3)
	assert_eq(copy.size(), 2)
	var next_a: int = board.post(_job(Job.WATER, &"farm", Vector2i(8, 8)), 5)
	var next_b: int = copy.post(_job(Job.WATER, &"farm", Vector2i(8, 8)), 5)
	assert_eq(next_a, next_b, "both boards continue with the same id")
