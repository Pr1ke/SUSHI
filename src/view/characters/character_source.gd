class_name CharacterSource
extends RefCounted
## Where [CharacterView] gets its people from (abstract). A source keeps one
## [CharacterSnapshot] per character, updates it in place once per sim tick,
## and bumps [method revision] whenever characters are added or removed, or a
## role or a map_id changes, so the view knows to rebuild its list of beans.
##
## Today: [StubCharacterSource] (scripted beans, M1-07). M1-06 adds a source
## over the sim's staff (and M1-10 its customers): implement the two methods
## below and hand it to [method CharacterView.set_source]. Nothing else in the
## view changes.


## The characters on [param map_id], in a stable order. The returned snapshots
## are the source's own objects; the view reads them and never writes them.
func characters_on(_map_id: StringName) -> Array[CharacterSnapshot]:
	return []


## A counter that changes whenever characters are added or removed, or a
## role or map_id changes.
func revision() -> int:
	return 0
