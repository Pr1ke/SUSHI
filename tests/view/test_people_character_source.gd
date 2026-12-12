extends GutTest
## M1-10 view packet: PeopleCharacterSource merges the staff and the customer
## sources into one cast (design §8): both maps, sorted by id, revisions summed.

const SHACK: StringName = NewGame.SHACK

var world: SimWorld
var source: PeopleCharacterSource


func before_each() -> void:
	world = CustomerTestSupport.world(5)
	CustomerTestSupport.stop_arrivals(world)
	source = PeopleCharacterSource.new()


func _staff() -> StaffSystem:
	return StaffSystem.of(world)


func test_staff_and_customers_merge_sorted_by_id() -> void:
	var owner_member: StaffMember = _staff().add_member(world, StaffMember.OWNER, 5, "Owner",
			&"test", Vector2i(8, 8))
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 2)
	source.refresh(world)
	var ids: Array[int] = []
	for cast: Array[CharacterSnapshot] in [source.characters_on(&"test"), source.characters_on(SHACK)]:
		for snap: CharacterSnapshot in cast:
			ids.append(snap.id)
	var sorted_ids: Array[int] = ids.duplicate()
	sorted_ids.sort()
	assert_eq(ids, sorted_ids, "the merged cast is sorted by id")
	var all: int = 0
	for id: int in ids:
		all += 1
	assert_eq(all, 3, "the Owner plus the two guests")
	assert_true(ids.has(owner_member.id), "the Owner is there")
	for member: Customer in g.members:
		assert_true(ids.has(member.id), "guest %d is there" % member.id)
	assert_eq(source.staff().characters_on(&"test").size(), 1, "the staff part keeps the Owner")
	assert_eq(source.customers().characters_on(SHACK).size(), 2, "the customer part keeps the shack")


func test_revision_changes_when_a_group_arrives() -> void:
	_staff().add_member(world, StaffMember.OWNER, 5, "Owner", &"test", Vector2i(8, 8))
	source.refresh(world)
	var rev: int = source.revision()
	CustomerTestSupport.spawn(world, &"local", 2)
	source.refresh(world)
	assert_ne(source.revision(), rev, "a new group bumps the revision")
	rev = source.revision()
	CustomerTestSupport.advance(world, 1)
	source.refresh(world)
	assert_eq(source.revision(), rev, "a quiet tick does not")
