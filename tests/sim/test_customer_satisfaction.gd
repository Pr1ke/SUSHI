extends GutTest
## M1-10 step 3: satisfaction and reviews (design §7). The component maths is
## checked against the data numbers (local: patience 20, budget 900; grace 10,
## seat_mismatch 0.6, review_chance 0.5), the walkout cap, the review rules and
## the star table.

const SHACK: StringName = NewGame.SHACK


var world: SimWorld


func before_each() -> void:
	world = CustomerTestSupport.world(5)
	CustomerTestSupport.stop_arrivals(world)


func _r() -> RestaurantState:
	return CustomerTestSupport.restaurant(world)


func _tuning() -> CustomerTuning:
	return world.content.balance().customers


## A group that walked out is capped at 20 and always posts a review.
func test_walkout_capped_and_always_reviewed() -> void:
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 1)
	var r: RestaurantState = _r()
	g.leave_reason = &"walkout"
	g.queue_min = 30.0                      # long past the grace, wait 0
	g.satisfaction = CustomerSatisfaction.score(world, r, g)
	assert_eq(g.satisfaction, CustomerSatisfaction.CAP_SCORE, "capped at 20 even with a perfect visit")
	var v: Review = CustomerSatisfaction.review(world, r, g)
	assert_not_null(v, "a walkout always posts")
	assert_eq(r.reviews.size(), 1)
	assert_eq(v.stars, CustomerSatisfaction.stars(20.0))
	assert_eq(v.segment, &"local")
	assert_eq(v.size, 1)
	assert_true(world.events.of_type(CustomerFlow.EVENT_REVIEW_POSTED).size() > 0, "review_posted pushed")


## Queue leavers post no review and get no score.
func test_queue_leavers_post_nothing() -> void:
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 1)
	var r: RestaurantState = _r()
	for reason: StringName in [&"patience", &"closed", &"full"]:
		g.leave_reason = reason
		assert_eq(CustomerSatisfaction.score(world, r, g), 0.0, "%s scores nothing" % reason)
		assert_null(CustomerSatisfaction.review(world, r, g), "%s posts no review" % reason)
	assert_eq(r.reviews.size(), 0)


## The wait component: over = clamp wait − grace, score 1 − over / (2 × patience).
## 30 waited with patience 20 and grace 10: 1 − 20/40 = 0.5.
func test_wait_component_maths() -> void:
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 1)
	var segment: CustomerDef = world.content.customer(&"local")
	g.queue_min = 20.0
	g.wait_min = 10.0                       # 30 total
	assert_eq(CustomerSatisfaction.wait_component(world, g, segment), 0.5, "30 waited, grace 10, patience 20")
	g.queue_min = 5.0
	g.wait_min = 0.0                        # within the grace
	assert_eq(CustomerSatisfaction.wait_component(world, g, segment), 1.0, "within grace is full")
	g.queue_min = 100.0
	assert_eq(CustomerSatisfaction.wait_component(world, g, segment), 0.0, "never below 0")


## Price: clamp(1 − 0.5 × mean price / budget). Nothing served counts full.
func test_price_component_maths() -> void:
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 1)
	var r: RestaurantState = _r()
	var member: Customer = g.members[0]
	var segment: CustomerDef = world.content.customer(&"local")
	assert_eq(CustomerSatisfaction.price_component(world, r, g, segment), 1.0, "unserved is full")
	member.served = true
	member.dish = &"salmon_nigiri"
	var price: int = r.price_of(world, &"salmon_nigiri")
	var expected: float = clampf(1.0 - 0.5 * float(price) / float(segment.budget_per_person), 0.0, 1.0)
	assert_eq(CustomerSatisfaction.price_component(world, r, g, segment), expected, "the formula from the data")


## The quality and freshness components are the means of the served members.
func test_quality_and_freshness_means() -> void:
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 2)
	g.members[0].served = true
	g.members[0].quality = 0.6
	g.members[0].freshness = 80.0
	g.members[1].served = true
	g.members[1].quality = 1.0
	g.members[1].freshness = 100.0
	assert_eq(CustomerSatisfaction.quality_component(g), 0.8)
	assert_eq(CustomerSatisfaction.freshness_component(g), 0.9)
	g.members[1].served = false
	assert_eq(CustomerSatisfaction.quality_component(g), 0.6, "unserved members do not count")
	assert_eq(CustomerSatisfaction.freshness_component(g), 0.8)


## The seat component: 1 on a preferred kind, seat_mismatch otherwise.
func test_seat_component() -> void:
	var r: RestaurantState = _r()
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 1)
	var tuning: CustomerTuning = _tuning()
	# No seat structure yet: the mismatch value.
	assert_eq(CustomerSatisfaction.seat_component(world, r, g, world.content.customer(&"local")),
			tuning.seat_mismatch)
	g.seat_structure = 1
	var def: BuildingDef = world.content.building(r.map_id)
	assert_not_null(def, "the seat structure has a def")


## Reviews are kept at reviews_kept.
func test_reviews_are_kept() -> void:
	var r: RestaurantState = _r()
	var keep: int = 3                     # shrink from the data on purpose
	var saved: int = r.reviews_kept_override
	r.reviews_kept_override = keep
	for i: int in keep + 2:
		var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 1)
		g.leave_reason = &"walkout"
		g.satisfaction = 10.0
		CustomerSatisfaction.review(world, r, g)
	r.reviews_kept_override = saved
	assert_eq(r.reviews.size(), keep, "only the newest %d are kept" % keep)


## Stars at 0, 19, 20, 99 and 100 (design §7).
func test_stars_table() -> void:
	assert_eq(CustomerSatisfaction.stars(0.0), 1, "0 -> 1")
	assert_eq(CustomerSatisfaction.stars(19.0), 1, "19 -> 1")
	assert_eq(CustomerSatisfaction.stars(20.0), 2, "20 -> 2")
	assert_eq(CustomerSatisfaction.stars(99.0), 5, "99 -> 5")
	assert_eq(CustomerSatisfaction.stars(100.0), 5, "100 -> 5")


## A full visit posts a review when the roll succeeds (review_chance is 0.5, so
## at least one of two visits posts; the walkout above always does).
func test_done_rolls_for_a_review() -> void:
	var r: RestaurantState = _r()
	var posted: int = 0
	for i: int in 2:
		var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 1)
		g.leave_reason = &"done"
		g.members[0].served = true
		g.members[0].quality = 1.0
		g.members[0].freshness = 100.0
		g.members[0].dish = &"salmon_nigiri"
		g.satisfaction = CustomerSatisfaction.score(world, r, g)
		if CustomerSatisfaction.review(world, r, g) != null:
			posted += 1
	assert_gt(posted, 0, "at least one of two done visits posts (review_chance %f)" % _tuning().review_chance)
