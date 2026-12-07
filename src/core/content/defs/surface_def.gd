class_name SurfaceDef
extends ContentDef
## A floor or wall style the player paints inside a restaurant (GDD §9.1, M1-09).
## File: [code]data/surfaces.json[/code].
## [codeblock]
## {"id": "stone_tiles", "name": "Stone tiles", "kind": "floor", "pattern": "checker",
##  "swatches": ["stone:0", "stone"], "cost": 0, "unlock": "start", "default": false}
## [/codeblock]
## A floor style covers [code]floor[/code] tiles of an interior map, a wall style
## covers its [code]wall[/code] tiles ([PaintSurfaceCommand]). [member pattern]
## and [member swatches] are the look: the view builds the floor and walls from
## them (palette refs "name" or "name:tone", ART §3). Exactly one style of each
## kind is the [member is_default]: tiles nobody painted show it.

## What a style covers.
const KINDS: Array[StringName] = [&"floor", &"wall"]
## How the view lays out [member swatches]:
## - [code]checker[/code] (floor): half-metre tiles alternating swatch 0 and 1.
## - [code]boards[/code] (floor): boards along the depth, every third one swatch 1.
## - [code]wainscot[/code] (wall): swatch 0 wood below the rail, swatch 1 plaster above.
## - [code]panel[/code] (wall): swatch 0 boards to the top, swatch 1 for the rail.
const PATTERNS: Array[StringName] = [&"checker", &"boards", &"wainscot", &"panel"]

## Display name (English).
var name: String = ""
## One of [constant KINDS].
var kind: StringName = &"floor"
## One of [constant PATTERNS].
var pattern: StringName = &"checker"
## Palette refs for the pattern (one or two).
var swatches: PackedStringArray = PackedStringArray()
## Price in coins per painted tile.
var cost: int = 0
## [code]&"start"[/code] or the research node that unlocks it.
var unlock: StringName = &"start"
## True for the style unpainted tiles of this kind show.
var is_default: bool = false


## Reads an entry of [code]surfaces.json[/code].
static func read(r: ContentEntryReader) -> SurfaceDef:
	var def: SurfaceDef = SurfaceDef.new()
	def.id = r.id
	def.name = r.req_string("name")
	def.kind = r.req_enum("kind", KINDS)
	def.pattern = r.req_enum("pattern", PATTERNS)
	def.swatches = r.string_list("swatches", true)
	if def.swatches.size() < 1 or def.swatches.size() > 2:
		r.error("swatches", "expected 1 or 2 palette refs, got %d" % def.swatches.size())
	var floor_pattern: bool = def.pattern in [&"checker", &"boards"]
	if not def.kind.is_empty() and not def.pattern.is_empty() and floor_pattern != (def.kind == &"floor"):
		r.error("pattern", "\"%s\" is not a %s pattern" % [def.pattern, def.kind])
	def.cost = r.req_int("cost", 0)
	def.unlock = r.req_unlock()
	def.is_default = r.opt_bool("default", false)
	return def
