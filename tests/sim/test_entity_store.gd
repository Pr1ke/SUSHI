extends GutTest
## EntityStore: id allocation, kinds, queries and serialization.


func test_ids_start_at_one_increase_and_are_never_reused() -> void:
	var store: EntityStore = EntityStore.new()
	var a: int = store.create(&"tank")
	var b: int = store.create(&"field")
	assert_eq(a, 1)
	assert_eq(b, 2)
	assert_true(store.destroy(a))
	var c: int = store.create(&"tank")
	assert_eq(c, 3, "destroyed ids are not reused")
	assert_false(store.exists(a))
	assert_eq(store.peek_next_id(), 4)


func test_kinds_and_queries() -> void:
	var store: EntityStore = EntityStore.new()
	var t1: int = store.create(&"tank")
	var f1: int = store.create(&"field")
	var t2: int = store.create(&"tank")
	assert_eq(store.kind_of(t1), &"tank")
	assert_eq(store.kind_of(999), &"")
	assert_eq(store.ids_of_kind(&"tank"), [t1, t2] as Array[int])
	assert_eq(store.ids_of_kind(&"nothing"), [] as Array[int])
	assert_eq(store.count(), 3)
	assert_eq(store.count_of_kind(&"tank"), 2)
	assert_eq(store.kinds(), [&"field", &"tank"] as Array[StringName], "kinds sorted by name")
	assert_eq(store.all_ids(), [t1, f1, t2] as Array[int])
	store.destroy(f1)
	assert_eq(store.kinds(), [&"tank"] as Array[StringName], "empty kinds disappear")
	assert_eq(store.count_of_kind(&"field"), 0)


func test_destroying_a_missing_id_returns_false() -> void:
	var store: EntityStore = EntityStore.new()
	assert_false(store.destroy(5))
	assert_false(store.destroy(EntityStore.NONE))


func test_empty_kind_is_rejected() -> void:
	var store: EntityStore = EntityStore.new()
	assert_eq(store.create(&""), EntityStore.NONE)
	assert_push_error("kind must not be empty")
	assert_eq(store.count(), 0)


func test_round_trip_through_json_keeps_ids_kinds_and_next_id() -> void:
	var store: EntityStore = EntityStore.new()
	for kind: StringName in [&"tank", &"field", &"tank", &"bean"]:
		store.create(kind)
	store.destroy(2)
	store.destroy(4)   # the highest id: next_id must still be 5
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(store.to_dict()))
	var copy: EntityStore = EntityStore.from_dict(parsed)
	assert_eq(copy.all_ids(), [1, 3] as Array[int])
	assert_eq(copy.kind_of(3), &"tank")
	assert_eq(copy.peek_next_id(), 5)
	assert_eq(Canonical.to_text(copy.to_dict()), Canonical.to_text(store.to_dict()))
