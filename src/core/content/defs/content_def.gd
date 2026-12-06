@abstract
class_name ContentDef
extends RefCounted
## Base class of the typed content definitions ([SpeciesDef], [ItemDef]...).
##
## Definitions are read-only data built once by [ContentDB] from
## [code]data/*.json[/code]. They are shared by every world and are never part of
## the saved state: never change a definition at run time. Systems look them up
## through [code]world.content[/code] each time they need them (rather than
## keeping references across ticks), so a debug hot reload (F5) takes effect.

## Unique id inside its table, lower_snake_case ([code]&"salmon"[/code]).
var id: StringName = &""
