class_name RiskGuard
extends RefCounted
## Guards against the misclick (DESIGN_NOTES B15): a move, a click-to-move walk or the end
## of a turn that would give a foe a free swing, leave a dying friend with nobody beside
## them, or throw away a turn's moves and action asks once first. The same key, button or
## click again within CONFIRM_MS goes ahead; Esc, a right click or another action stays.
## Settings > Controls > "Ask before a risky move" (controls.confirm_risky, on by default)
## or the question's "Don't ask again" turns it off; the bots never ask (main.gd turns it
## off for them). View logic only: it decides whether to send the intent now, and the rules
## decide what the intent does.
##
## Known traps are not on this list on purpose: traps sit on doors, paths never cross a
## closed door, and walking into a found trap is a try at making it safe, which the tooltip
## names before the click.

const CONFIRM_MS := 4000

var enabled := true
## The action waiting for a second press: {key, text, at (ticks ms)}, or {}.
var pending: Dictionary = {}


## Should the action `key` (e.g. "move:1,0", "click:12,4", "end_turn") wait for a second
## press, given why it is risky (`reason`, "" for safe)? true: show `pending.text` and send
## nothing yet. A second ask with the same key soon after goes ahead (false).
func ask(key: String, reason: String, now_ms: int = -1) -> bool:
	var now := Time.get_ticks_msec() if now_ms < 0 else now_ms
	if not enabled or reason == "":
		pending = {}
		return false
	if not pending.is_empty() and str(pending["key"]) == key and now - int(pending["at"]) <= CONFIRM_MS:
		pending = {}
		return false   # asked, and pressed again: go
	pending = {"key": key, "text": reason, "at": now}
	return true


## Forget the question (Esc, the turn passed, the hero moved).
func clear() -> void:
	pending = {}


## The question shown, or "" (none, or it timed out).
func question(now_ms: int = -1) -> String:
	var now := Time.get_ticks_msec() if now_ms < 0 else now_ms
	if pending.is_empty() or now - int(pending["at"]) > CONFIRM_MS:
		return ""
	return str(pending["text"])


## Why stepping `hero` along `path` (tiles, the first is the next step) is risky, or "".
## shows: (p: Vector2i, awake: bool) -> bool, the creatures the map shows (a foe the party
## can't see is no reason to ask; the rules still swing). Only in a fight, on the hero's turn.
static func path_risk(hero: Dictionary, path: Array, shows: Callable = Callable()) -> String:
	if GameState.mode != "combat" or path.is_empty() or GameState.current_actor() != str(hero["id"]):
		return ""
	var free_swing := _free_swing(hero, path, shows)
	if free_swing != "":
		return free_swing
	return _leaves_dying(hero, path)


## Why ending `hero`'s turn now wastes it, or "": moves and the action both left, and a
## foe awake (in a fight it always is).
static func end_turn_risk(hero: Dictionary) -> String:
	if GameState.mode != "combat" or GameState.current_actor() != str(hero["id"]) or int(hero["hp"]) <= 0:
		return ""
	if bool(hero.get("has_action", false)) and int(hero.get("moves_left", 0)) > 0:
		return "End the turn with %d move%s and the action unused?" % [int(hero["moves_left"]), "" if int(hero["moves_left"]) == 1 else "s"]
	return ""


## The first step of `path` that leaves an awake, seen foe's reach (as GameState's
## opportunity attacks: a creature beside the square left, not beside the square entered),
## unless the hero Disengaged.
static func _free_swing(hero: Dictionary, path: Array, shows: Callable) -> String:
	if hero.get("disengaged", false):
		return ""
	var from: Vector2i = hero["pos"]
	for step in path:
		var to: Vector2i = step
		for dir in DungeonGenerator.DIRS:
			var mid := GameState.monster_at(from + dir)
			if mid == "":
				continue
			var m: Dictionary = GameState.monsters[mid]
			if not m.get("awake", true) or not m.get("has_reaction", true):
				continue
			if shows.is_valid() and not shows.call(from + dir, true):
				continue
			if absi(from.x + dir.x - to.x) + absi(from.y + dir.y - to.y) > 1:
				return "Leaving the %s's reach gives it a free swing (an opportunity attack). %s: Disengage first." % [m["name"], Hints.keys_for("disengage").get_slice(" ", 0)]
		from = to
	return ""


## A dying friend next to the hero, with no other friend standing beside them, whom the
## path takes the hero away from.
static func _leaves_dying(hero: Dictionary, path: Array) -> String:
	var start: Vector2i = hero["pos"]
	var end: Vector2i = path[path.size() - 1]
	for id in GameState.player_order:
		var ally: Dictionary = GameState.players[id]
		if id == str(hero["id"]) or not GameState.is_dying(ally) or ally.get("stable", false):
			continue
		var at: Vector2i = ally["pos"]
		if Rules.squares_between(start, at) != 1 or Rules.squares_between(end, at) <= 1:
			continue
		var others := false
		for oid in GameState.player_order:
			var o: Dictionary = GameState.players[oid]
			if oid != id and oid != str(hero["id"]) and int(o["hp"]) > 0 and Rules.squares_between(o["pos"], at) == 1:
				others = true
		if not others:
			return "%s is dying and nobody else is beside them. Walk away anyway?" % ally["name"]
	return ""
