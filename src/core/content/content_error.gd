class_name ContentError
extends RefCounted
## One problem found while loading or validating [code]data/*.json[/code].
##
## [ContentDB] collects every error (it never stops at the first one), each with
## the file, the entry and the field it concerns. [method to_text] gives the line
## shown in the error panel and asserted by the tests:
## [codeblock]
## species.json [salmon] grow_days: must be > 0, got -1
## dishes.json [salmon_nigiri] ingredients[0].item: unknown item "tuna_portion"
## items.json [rice]: duplicate id (first defined at entry #6)
## species.json: invalid JSON at line 4: Expected ','
## [/codeblock]

## The file name, for example [code]species.json[/code].
var file: String = ""
## The entry: its id, or [code]entry #N[/code] (1-based) when it has no valid id.
## Empty for problems with the whole file.
var entry: String = ""
## The field path inside the entry, for example [code]inputs[1].qty[/code].
## Empty for problems with the whole entry.
var field: String = ""
## What is wrong, in plain words.
var message: String = ""


## Creates an error for [param p_file] / [param p_entry] / [param p_field].
func _init(p_file: String = "", p_entry: String = "", p_field: String = "", p_message: String = "") -> void:
	file = p_file
	entry = p_entry
	field = p_field
	message = p_message


## The one-line form: [code]file [entry] field: message[/code], leaving out the
## parts that are empty.
func to_text() -> String:
	var where: String = file
	if not entry.is_empty():
		where += " [%s]" % entry
	if not field.is_empty():
		where += " " + field
	return "%s: %s" % [where, message]
