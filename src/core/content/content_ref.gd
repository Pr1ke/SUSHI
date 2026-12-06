class_name ContentRef
extends RefCounted
## A reference from one content entry to an id in another table, recorded while
## parsing and resolved by [ContentValidator] once every file is loaded.

## Where the reference was written (file, entry, field path), for the error.
var file: String = ""
## The referring entry (its id or [code]entry #N[/code]).
var entry: String = ""
## The field path, for example [code]ingredients[0].item[/code].
var field: String = ""
## The table the id must exist in, for example [code]&"items"[/code].
var table: StringName = &""
## The referenced id.
var target: StringName = &""


## Creates a reference to [param p_target] in [param p_table].
func _init(p_file: String = "", p_entry: String = "", p_field: String = "",
		p_table: StringName = &"", p_target: StringName = &"") -> void:
	file = p_file
	entry = p_entry
	field = p_field
	table = p_table
	target = p_target
