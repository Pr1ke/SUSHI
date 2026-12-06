class_name ConsoleReply
extends RefCounted
## What a [ConsoleCommand] answers: success or failure plus text for the console.
## [codeblock]
## return ConsoleReply.ok("coins: 20000 -> 500")
## return ConsoleReply.fail("usage: coins <n>")
## [/codeblock]

## True when the command did what was asked.
var success: bool = true
## Text shown in the console (may hold several lines).
var text: String = ""


## A reply with [param p_success] and [param p_text].
func _init(p_success: bool = true, p_text: String = "") -> void:
	success = p_success
	text = p_text


## A successful reply.
static func ok(p_text: String = "") -> ConsoleReply:
	return ConsoleReply.new(true, p_text)


## A failed reply: the reason, or the usage line.
static func fail(p_text: String) -> ConsoleReply:
	return ConsoleReply.new(false, p_text)


## Readable form for logs and test messages.
func _to_string() -> String:
	return "%s: %s" % ["ok" if success else "error", text]
