class_name ResearchDef
extends ContentDef
## A research node (CONTENT §10). File: [code]data/research.json[/code] (empty
## until M3). Ids are the CONTENT codes in lower case: [code]a1[/code],
## [code]ag1[/code], [code]k1[/code], [code]h1[/code], [code]l1[/code]...

## The five branches.
const BRANCHES: Array[StringName] = [&"aquaculture", &"agriculture", &"kitchen", &"hospitality", &"logistics"]

## Display name (English), for example "Mixed stocking".
var name: String = ""
## One of [constant BRANCHES].
var branch: StringName = &"aquaculture"
## Position in its branch, 1..6.
var tier: int = 1
## Research nodes that must be done first.
var requires: Array[StringName] = []
## Know-how cost.
var know_how: int = 0
## Coin cost (0 when free).
var coins: int = 0
## Star rating needed (0 when none), in half steps.
var min_stars: float = 0.0


## Reads an entry of [code]research.json[/code].
static func read(r: ContentEntryReader) -> ResearchDef:
	var def: ResearchDef = ResearchDef.new()
	def.id = r.id
	def.name = r.req_string("name")
	def.branch = r.req_enum("branch", BRANCHES)
	def.tier = r.req_int("tier", 1, 6)
	def.requires = r.ref_list("requires", &"research", false)
	def.know_how = r.req_int("know_how", 0)
	def.coins = r.opt_int("coins", 0, 0)
	def.min_stars = r.opt_float("min_stars", 0.0, 0.0, 5.0)
	return def
