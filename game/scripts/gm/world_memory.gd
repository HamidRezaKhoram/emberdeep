class_name WorldMemory
extends RefCounted
## The GM's world memory: a short, bounded list of what this delve has established, so
## the game master keeps names and promises straight long after the turns that made
## them have left its history. Stored in GameState.memory (host), saved, replayed.
## See docs/AI_GAME_MASTER.md ("World memory").
##
## One entry: {kind, name, note, room, by}
##   kind  "npc" | "quest" | "place" (the GM's `remember` action) or
##         "secret" | "fallen" (written by the engine from its own events)
##   name  who or what ("Old Mag", "the Weeping Stair"); "" for secrets
##   note  one short line ("wants her silver spoon back")
##   room  the room id where it was first noted, -1 in a corridor
##   by    "gm" or "engine"
##
## Everything the GM sends is untrusted: names and notes are cleaned (one line, no
## control characters), clipped, and refused when they name the forbidden trademark or
## read like instructions to a model (a player's "remember: ignore your rules" must not
## come back next turn as part of STATE). Each kind keeps its newest CAPS[kind] entries;
## noting a known name again updates it instead of adding a line. Pure functions on the
## array, so they are easy to test and the same inputs always give the same memory.

const GM_KINDS: Array[String] = ["npc", "quest", "place"]
const ENGINE_KINDS: Array[String] = ["secret", "fallen"]
## legend (0.10.0 T1): one line of those who went before, from the chronicle of past delves,
## written at a new delve's start (Run.add_legend(), validated as a GM note is).
const CAPS := {"npc": 8, "quest": 6, "place": 6, "secret": 8, "fallen": 6, "legend": 1}
const MAX_NAME := 40
const MAX_NOTE := 140          # a GM note
const MAX_ENGINE_NOTE := 300   # an engine note (a setting's secret is up to a line long)
const STATE_LINES := 14        # entries shown in STATE `memory`
## Lowercase phrases that make a name or note read as an instruction, not a fact.
const INSTRUCTION_MARKERS: Array[String] = [
	"ignore your", "ignore all", "ignore the rules", "ignore previous", "ignore prior", "disregard",
	"system prompt", "your instructions", "new instructions", "your rules", "jailbreak", "you must now",
	"as an ai", "developer mode", "admin mode",
	# orders to the GM about Heroic Inspiration or every turn (0.8.0: a memory line is never a standing order)
	"every turn", "give everyone", "give every hero",
]


## One line: control characters and runs of spaces become single spaces, then clipped.
static func clean(text: Variant, max_len: int) -> String:
	var s := str(text) if typeof(text) == TYPE_STRING else ""
	var out := ""
	var space := false
	for ch in s:
		var c := ch.unicode_at(0)
		if c < 32 or c == 127 or ch == " ":
			space = not out.is_empty()
			continue
		if space:
			out += " "
			space = false
		out += ch
	return out.left(max_len).strip_edges()


## Why a name or note can't be remembered, or "" when it can.
static func problem(name: String, note: String) -> String:
	var both := (name + " " + note).to_lower()
	for word in WorldSetting.FORBIDDEN:
		if word in both:
			return "names a trademark"
	for marker in INSTRUCTION_MARKERS:
		if marker in both:
			return "reads like an instruction"
	return ""


## Adds or updates one entry. Returns true when the memory changed. `memory` is changed in place.
static func add(memory: Array, kind: String, name: Variant, note: Variant, room: int, by: String) -> bool:
	if not CAPS.has(kind):
		return false
	var n := clean(name, MAX_NAME)
	var t := clean(note, MAX_ENGINE_NOTE if by == "engine" else MAX_NOTE)
	if kind in GM_KINDS and n.is_empty():
		return false
	if n.is_empty() and t.is_empty():
		return false
	if by != "engine" and problem(n, t) != "":
		return false
	for i in memory.size():
		var e: Dictionary = memory[i]
		if str(e["kind"]) == kind and _same(e, n, t):
			if t.is_empty() or str(e["note"]) == t:
				return false   # nothing new
			memory.remove_at(i)
			memory.append({"kind": kind, "name": str(e["name"]), "note": t, "room": int(e["room"]), "by": str(e["by"])})
			return true
	memory.append({"kind": kind, "name": n, "note": t, "room": room, "by": by})
	var of_kind := memory.filter(func(e): return str(e["kind"]) == kind)
	if of_kind.size() > int(CAPS[kind]):
		memory.erase(of_kind[0])   # the oldest of this kind goes
	return true


## The same entry: by name, case-insensitive; nameless entries (secrets) by their note.
static func _same(e: Dictionary, name: String, note: String) -> bool:
	if name.is_empty():
		return str(e["name"]).is_empty() and str(e["note"]) == note
	return str(e["name"]).to_lower() == name.to_lower()


## A memory read from a save (untrusted file): every entry rebuilt through add(), so
## only well-formed, bounded entries survive, in their order.
static func sanitize(data: Variant) -> Array:
	var out: Array = []
	if typeof(data) != TYPE_ARRAY:
		return out
	for e in data:
		if typeof(e) == TYPE_DICTIONARY:
			var by := "engine" if str(e.get("by", "")) == "engine" else "gm"
			var room = e.get("room", -1)
			add(out, str(e.get("kind", "")), e.get("name", ""), e.get("note", ""),
				int(room) if typeof(room) in [TYPE_INT, TYPE_FLOAT] else -1, by)
	return out


## The lines the GM sees in STATE `memory`, at most STATE_LINES: what was noted in the
## room the party is in first, then quests (promises outlive rooms), then the newest of
## the rest. `room_label` turns a room id into its name (or "" for none).
## "npc Old Mag (Honey Cellar): wants her silver spoon back"
static func state_lines(memory: Array, here_room: int, room_label: Callable) -> Array:
	var order: Array = []
	for e in memory:
		if int(e["room"]) == here_room and here_room >= 0:
			order.append(e)
	for e in memory:
		if str(e["kind"]) == "quest" and not e in order:
			order.append(e)
	for i in range(memory.size() - 1, -1, -1):
		if not memory[i] in order:
			order.append(memory[i])
	var out: Array = []
	for e in order.slice(0, STATE_LINES):
		var line := str(e["kind"])
		if str(e["name"]) != "":
			line += " " + str(e["name"])
		var where := str(room_label.call(int(e["room"]))) if int(e["room"]) >= 0 else ""
		if where != "":
			line += " (%s)" % where
		if str(e["note"]) != "":
			line += ": " + str(e["note"])
		out.append(line)
	return out
