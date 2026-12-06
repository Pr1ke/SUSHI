class_name ItemDef
extends ContentDef
## An item: anything that sits in a crate, a buffer or a pantry (CONTENT §6).
## File: [code]data/items.json[/code].
## [codeblock]
## {"id": "salmon_portion", "name": "Salmon portion", "decay": "seafood"}
## {"id": "shari", "name": "Sushi rice (shari)", "decay": "none", "hold_hours": 3}
## [/codeblock]

## How freshness behaves (CONTENT §6). [code]seafood[/code]: reaches 0 after the
## storage's seafood time ([BalanceDef] freshness hours). [code]produce[/code]:
## decays at [member BalanceDef.produce_decay_factor] of the seafood rate.
## [code]none[/code]: dry goods and liquids, no decay.
const DECAY: Array[StringName] = [&"seafood", &"produce", &"none"]

## Display name (English; wrap with [code]tr()[/code] when shown).
var name: String = ""
## One of [constant DECAY].
var decay: StringName = &"none"
## Game hours after it is made before it is wasted, whatever its freshness
## (sushi rice: 3). 0 means no limit.
var hold_hours: float = 0.0


## Reads an entry of [code]items.json[/code].
static func read(r: ContentEntryReader) -> ItemDef:
	var def: ItemDef = ItemDef.new()
	def.id = r.id
	def.name = r.req_string("name")
	def.decay = r.req_enum("decay", DECAY)
	def.hold_hours = r.opt_float("hold_hours", 0.0, 0.0)
	return def
