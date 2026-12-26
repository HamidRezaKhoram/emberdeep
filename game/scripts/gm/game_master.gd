class_name GameMaster
extends Node
## Runs on the host only. Turns game events into GM requests, one at a time, and
## hands each structured reply to GameState, which validates and applies it.
## See docs/AI_GAME_MASTER.md for the prompt, schema and context strategy.

const MAX_HISTORY := 24            # messages kept (12 exchanges); older turns are dropped
const MAX_STORY := 10              # "story so far" lines kept from dropped turns
const STORY_LINE := 160            # characters per story line
const PROMPT_PATH := "res://data/prompts/gm_system.md"

## Every finished turn: {event, ok, raw, data, error, fallback, provider, usage}. `fallback`
## is true when the provider failed and the offline storyteller answered instead
## (`error` says why). For the eval harness and the debug overlay; GameState has
## already applied the reply when this fires.
signal turn_finished(info: Dictionary)

var provider: GMProvider
var fallback: OfflineProvider
var system_prompt := ""
var history: Array = []            # [{role, content: String}], alternating, user first
## What happened before the turns still in `history`, one short line per dropped turn,
## oldest first (the GM sees it as STATE story_so_far). Saved with the history.
var story: Array = []
var queue: Array = []              # pending events
var busy := false
var _current: Dictionary = {}
var _using_fallback := false
var _failure := ""                 # why the provider failed this turn, when it did
## What the dev overlay and --perf-log show (PerfCounters; view only): turns answered, the
## last and total request time (event handed to the provider until the reply is applied,
## retries and an offline fallback included), provider failures, turns the offline
## storyteller answered instead.
var perf := {"turns": 0, "last_ms": 0.0, "total_ms": 0.0, "failures": 0, "fallbacks": 0}
var _turn_usec := 0
## Fields added to STATE as they are, for what this build's GameState doesn't make yet (the eval
## harness's fixtures: a run goal before the run track lands). Empty in play.
var extra_state: Dictionary = {}
## The game's GameMaster (the one that listens to GameState), for PerfCounters.
static var _active: WeakRef = null


static func active() -> GameMaster:
	return _active.get_ref() as GameMaster if _active != null else null


## Requests waiting: queued events plus the one being answered.
func pending() -> int:
	return queue.size() + (1 if busy else 0)


## listen: answer every GameState.gm_event (the game). The eval harness passes false
## and hands events in itself with handle_event().
func setup(p: GMProvider, listen: bool = true) -> void:
	provider = p
	add_child(provider)
	provider.completed.connect(_on_completed)
	fallback = OfflineProvider.new()
	add_child(fallback)
	fallback.completed.connect(_on_completed)
	system_prompt = FileAccess.get_file_as_string(PROMPT_PATH)
	if listen:
		_active = weakref(self)
		GameState.gm_event.connect(_on_gm_event)
		GameState.add_log("system", "Game master: %s." % provider.display_name())


func handle_event(event: Dictionary) -> void:
	_on_gm_event(event)


static func build_schema() -> Dictionary:
	var monster_keys: Array = [""]
	monster_keys.append_array(GameData.monsters.keys())
	var ability_keys: Array = [""]
	ability_keys.append_array(Rules.ABILITIES)
	var skill_keys: Array = [""]
	skill_keys.append_array(GameData.skills.keys())
	var memory_kinds: Array = [""]
	memory_kinds.append_array(WorldMemory.GM_KINDS)
	var trap_keys: Array = [""]
	trap_keys.append_array(GameData.traps.keys())
	return {
		"type": "object",
		"additionalProperties": false,
		"required": ["narration", "actions"],
		"properties": {
			"narration": {"type": "string", "description": "What the players see, hear and feel. 1-4 sentences, second person."},
			"actions": {
				"type": "array",
				"description": "Requests for the engine. Use an empty array when nothing mechanical happens.",
				"items": {
					"type": "object",
					"additionalProperties": false,
					"required": ["type", "ability", "skill", "dc", "mode", "monster", "count", "item", "secret", "kind", "name", "note", "door", "feature", "trap", "reason"],
					"properties": {
						"type": {"type": "string", "enum": ["ability_check", "spawn_monster", "place_item", "reveal_secret", "remember", "secure_door", "hint_secret", "inspire", "parley", "mercy", "give_item", "none"]},
						"ability": {"type": "string", "enum": ability_keys},
						"skill": {"type": "string", "enum": skill_keys, "description": "ability_check: the skill; parley: the Influence skill the hero uses (persuasion, deception, intimidation, performance), or \"\" for their best"},
						"dc": {"type": "integer"},
						"mode": {"type": "string", "enum": ["", "normal", "advantage", "disadvantage"]},
						"monster": {"type": "string", "enum": monster_keys, "description": "spawn_monster: which creature; parley: the kind the acting hero talks to (one in STATE location.creature_attitudes)"},
						"count": {"type": "integer", "description": "spawn_monster: how many (1-3); give_item: how many of a small thing (1-3); 0 otherwise"},
						"item": {"type": "string", "description": "place_item: a short name of a clue or curio; give_item: the item key of a Common or mundane thing (STATE give_item.rarities), e.g. \"torch\", \"potion_of_healing\""},
						"secret": {"type": "integer", "description": "reveal_secret: the id of one of STATE secrets; 0 otherwise"},
						"kind": {"type": "string", "enum": memory_kinds, "description": "remember: npc, quest or place; \"\" otherwise"},
						"name": {"type": "string", "description": "remember: who or what, as named in the story"},
						"note": {"type": "string", "description": "remember: one short line worth keeping"},
						"door": {"type": "integer", "description": "secure_door: the number of one of STATE location.doors; 0 otherwise"},
						"feature": {"type": "string", "enum": ["", "lock", "trap"], "description": "secure_door: lock it, or set a trap on it; \"\" otherwise"},
						"trap": {"type": "string", "enum": trap_keys, "description": "secure_door with feature trap: which trap, or \"\" to let the engine pick"},
						"reason": {"type": "string", "description": "ability_check: why, in a few words; inspire: what the acting hero did that earns it"},
					},
				},
			},
		},
	}


func _on_gm_event(event: Dictionary) -> void:
	queue.append(event)
	_pump()


func _pump() -> void:
	if busy or queue.is_empty():
		return
	_current = queue.pop_front()
	busy = true
	_using_fallback = false
	_failure = ""
	_trim_history(MAX_HISTORY - 1)   # room for this turn's message
	if GameState.portent_pending >= 0:
		_current["portent"] = GameState.portent_pending   # STATE shows it this turn (recorded with the reply)
	history.append({"role": "user", "content": build_message(_current)})
	_turn_usec = Time.get_ticks_usec()
	provider.request_turn(prompt_for(GameState.world()), history, build_schema(), _current)


## This turn's user message: the STATE block (GameState.summary_for_gm, plus the story so
## far) and the event. STATE is one line of JSON.
func build_message(event: Dictionary) -> String:
	var summary := GameState.summary_for_gm(str(event.get("actor", "")))
	add_rules_state(summary, event)
	add_run_state(summary)
	add_item_state(summary, event)
	add_biome_state(summary, event)
	summary.merge(extra_state, true)
	if not story.is_empty():
		summary["story_so_far"] = story.duplicate()
	return "STATE: %s\n\nEVENT (%s): %s" % [JSON.stringify(summary), event.get("kind", ""), event.get("text", "")]


## The 0.8.0 rules in STATE (gm_system.md, "Spells, conditions and Heroic Inspiration"): each
## hero's conditions, concentration, spell slots and Heroic Inspiration (Storyteller.hero_state,
## only the keys that apply), the conditions of the creatures where the acting hero stands, and
## whether `inspire` is allowed this turn (only for the events it may answer). Nothing is added
## when nothing applies, so STATE reads as before 0.8.0 in a game without them.
static func add_rules_state(summary: Dictionary, event: Dictionary) -> void:
	for entry in summary.get("party", []):
		if GameState.players.has(str(entry.get("id", ""))):
			entry.merge(Storyteller.hero_state(GameState.players[str(entry["id"])]), true)
	var actor := str(event.get("actor", ""))
	if GameState.players.has(actor) and typeof(summary.get("location")) == TYPE_DICTIONARY:
		var rid := GameState.dungeon.room_at(GameState.players[actor]["pos"])
		var held: Array = []
		for id in GameState.monsters:
			var m: Dictionary = GameState.monsters[id]
			if int(m.get("room", -2)) == rid and rid >= 0:
				var conds := Storyteller.conditions_of(m)
				if not conds.is_empty():
					held.append("%s: %s" % [m["name"], ", ".join(conds)])
		if not held.is_empty():
			summary["location"]["creature_conditions"] = held
	if str(event.get("kind", "")) in Storyteller.gm_events:
		summary["inspire"] = Inspiration.gm_state(GameState, event)


## The delve's goal (0.10.0, the run track): STATE `goal`, when GameState can say it
## (`goal_for_gm()`: {levels, level, lair, creature, found, here}; docs/AI_GAME_MASTER.md, "The
## goal and the lair"). Left out when there is none, so STATE reads as before.
static func add_run_state(summary: Dictionary) -> void:
	if GameState.has_method("goal_for_gm"):
		var goal = GameState.call("goal_for_gm")
		if typeof(goal) == TYPE_DICTIONARY and not goal.is_empty():
			summary["goal"] = goal


## Items, gold and the peddler (0.11.0 T5; gm_system.md "Items, gold and the peddler"): each
## hero's `gold` and notable `items` (GMItems.add_state), whether `give_item` is allowed this
## turn, and the peddler where the shop track's GameState can say it (`peddler_for_gm()`:
## {name, here, ...}). Nothing is added for what doesn't apply.
static func add_item_state(summary: Dictionary, event: Dictionary) -> void:
	GMItems.add_state(GameState, summary, event)
	if GameState.has_method("peddler_for_gm"):
		var p = GameState.call("peddler_for_gm")
		if typeof(p) == TYPE_DICTIONARY and not p.is_empty():
			summary["peddler"] = p


## The biome (0.12.0 T2; gm_system.md "The deep changes"): STATE `location.biome` {id, name,
## line}, the biome of the acting hero's room (its region, else its level's: BiomeWords); on the
## stairs' arrival into another biome (BiomeWords.change_of: the landing's room_revealed, or a
## `biome_changed` event), `from` (the name of the biome left above), so the GM names the change.
static func add_biome_state(summary: Dictionary, event: Dictionary) -> void:
	var loc = summary.get("location")
	if typeof(loc) != TYPE_DICTIONARY or GameState.dungeon == null:
		return
	var w := GameState.world()
	var wid := w.id if w != null else ""
	var actor := str(event.get("actor", ""))
	var rid := GameState.dungeon.room_at(GameState.players[actor]["pos"]) if GameState.players.has(actor) else -1
	var b := BiomeWords.state(w, BiomeWords.biome_of_room(GameState.dungeon, rid, wid))
	if b.is_empty():
		return
	var change := BiomeWords.change_of(event, w, GameState.dungeon)
	if not change.is_empty() and str(change["to"]) == str(b["id"]):
		b["from"] = BiomeWords.biome_name(w, str(change["from"]))
	loc["biome"] = b


## The GM event for a change of biome on the stairs (0.12.0): T1's `biome_changed {from, to,
## level}` as one event whose text carries them as JSON (BiomeWords.CHANGE_PREFIX). The landing's
## own room_revealed already tells the change (BiomeWords.change_of), so raise this one only where
## no room is revealed with it.
static func biome_changed_event(actor: String, data: Dictionary) -> Dictionary:
	var clean := {"from": str(data.get("from", "")).left(40), "to": str(data.get("to", "")).left(40),
		"level": clampi(int(data.get("level", 1)) if typeof(data.get("level")) in [TYPE_INT, TYPE_FLOAT] else 1, 1, 99)}
	return {"kind": "biome_changed", "text": BiomeWords.CHANGE_PREFIX + JSON.stringify(clean), "actor": actor, "chain": 0}


## The GM event for the end of a delve (0.10.0): the run track's `delve_over` facts
## ({result: "won"|"wiped", world, levels, rooms, felled, fallen, lair}; docs/AI_GAME_MASTER.md,
## "The end of a delve") as one event whose text carries them as JSON, like a room's facts.
## The actor is the first hero still standing, else the first hero.
static func delve_over_event(gs: Node, facts_in: Dictionary) -> Dictionary:
	var facts := gm_facts_of_delve(facts_in)
	var clean := {"result": "won" if str(facts.get("result", "")) == "won" else "wiped"}
	for k in ["world", "lair"]:
		clean[k] = str(facts.get(k, "")).left(80)
	for k in ["levels", "rooms"]:
		clean[k] = maxi(0, int(facts.get(k, 0))) if typeof(facts.get(k)) in [TYPE_INT, TYPE_FLOAT] else 0
	var felled = facts.get("felled", {})
	clean["felled"] = {}
	if typeof(felled) == TYPE_DICTIONARY:
		for k in felled:
			if clean["felled"].size() < 12 and typeof(felled[k]) in [TYPE_INT, TYPE_FLOAT]:
				clean["felled"][str(k).left(40)] = maxi(0, int(felled[k]))
	clean["fallen"] = []
	if typeof(facts.get("fallen")) == TYPE_ARRAY:
		for n in facts["fallen"]:
			if clean["fallen"].size() < 8:
				clean["fallen"].append(str(n).left(24))
	var alive: Array = gs.living_players() if gs != null else []
	var actor := str(alive[0]) if not alive.is_empty() else (str(gs.player_order[0]) if gs != null and not gs.player_order.is_empty() else "")
	return {"kind": "delve_over", "text": DELVE_OVER_PREFIX + JSON.stringify(clean), "actor": actor, "chain": 0, "won": clean["result"] == "won"}


## The run track's `delve_over` game event (Run.delve_over(): {won, world_name, level,
## levels_total, lair, heroes, stats}) as the GM's facts {result, world, levels, rooms, felled,
## fallen, lair}; facts already in that shape (the eval fixtures, tests) pass through as they are.
static func gm_facts_of_delve(ev: Dictionary) -> Dictionary:
	if ev.has("result") or not ev.has("won"):
		return ev
	var stats: Dictionary = ev.get("stats", {}) if typeof(ev.get("stats")) == TYPE_DICTIONARY else {}
	var felled := {}
	var by_key = stats.get("felled", {})
	var names = stats.get("felled_names", {})
	if typeof(by_key) == TYPE_DICTIONARY:
		for k in by_key:
			var label := str(names.get(k, k)) if typeof(names) == TYPE_DICTIONARY else str(k)
			felled[label] = int(felled.get(label, 0)) + int(by_key[k])
	var fallen: Array = []
	if typeof(ev.get("heroes")) == TYPE_ARRAY:
		for h in ev["heroes"]:
			if typeof(h) == TYPE_DICTIONARY and not h.get("alive", true):
				fallen.append(str(h.get("name", "")))
	return {"result": "won" if ev.get("won", false) == true else "wiped", "world": str(ev.get("world_name", ev.get("world", ""))),
		"levels": int(ev.get("level", 0)), "rooms": int(stats.get("rooms", 0)), "felled": felled, "fallen": fallen,
		"lair": str(ev.get("lair", ""))}


const DELVE_OVER_PREFIX := "The delve is over: "


## The system prompt for a delve: the rules and style, then the setting's own section.
## The same text every turn of a game, so providers can cache it.
func prompt_for(world: WorldSetting) -> String:
	if world == null:
		return system_prompt
	var out := system_prompt.strip_edges() + "\n\n## This world: %s\n\n%s\n\n%s\n\nTone for this world: %s" % [
		world.name, world.blurb, world.dungeon, world.gm_tone]
	out += "\n\nCall the healing potion \"%s\" in narration; in actions it is still \"a potion of healing\"." % world.potion_name
	if not world.npcs.is_empty():
		var people: Array = []
		for p in world.npcs:
			people.append("- %s, %s. Wants %s; fears %s. Voice: %s." % [p["name"], p["role"], p["want"], p["fear"], p["voice"]])
		out += "\n\nPeople of this world (bring one in when it fits, and keep their names):\n" + "\n".join(people)
	return out + "\n"


func _on_completed(result: Dictionary) -> void:
	if not busy:
		return
	if result.get("ok", false):
		var data: Dictionary = result["data"].duplicate()
		data.erase("notice")   # only the engine's fallback notice, never a model's
		if _using_fallback:
			# Logged through the recorded reply, so replays show the same notice.
			data["notice"] = "(The game master didn't answer: %s. The offline storyteller tells this part.)" % _failure
		else:  # the failed turn's user message was already removed
			history.append({"role": "assistant", "content": str(result["raw"])})
		GameState.apply_gm_response(data, _current)
		_count_turn()
		turn_finished.emit({"event": _current, "ok": not _using_fallback, "raw": str(result["raw"]), "data": result["data"],
			"error": _failure, "fallback": _using_fallback, "provider": provider.display_name(), "usage": result.get("usage", {}),
			"attempts": provider.attempts})
	else:
		perf["failures"] += 1
		if not _using_fallback:
			history.pop_back()  # keep the history alternating user/assistant
			_failure = str(result.get("error", "unknown error")).left(160)
			print("GM: %s failed: %s; offline narration this turn" % [provider.display_name(), _failure])
			_using_fallback = true
			fallback.request_turn(prompt_for(GameState.world()), [], {}, _current)
			return
	busy = false
	_pump()


func _count_turn() -> void:
	var ms := (Time.get_ticks_usec() - _turn_usec) / 1000.0
	perf["turns"] += 1
	perf["last_ms"] = ms
	perf["total_ms"] += ms
	if _using_fallback:
		perf["fallbacks"] += 1


## Drops the oldest exchanges until at most `limit` messages are left. Because we only
## send text (no thinking blocks), dropping whole leading turns is safe; it does reset
## the prompt cache after the system prompt. Each dropped exchange becomes one line of
## the rolling story so far, so the GM still knows names and what happened.
func _trim_history(limit: int = MAX_HISTORY) -> void:
	while history.size() > limit and history.size() >= 2:
		var line := story_line(str(history[0].get("content", "")), str(history[1].get("content", "")))
		history.pop_front()
		history.pop_front()
		if not line.is_empty():
			story.append(line)
	while story.size() > MAX_STORY:
		story.pop_front()


## One short line for a past exchange: what a player did (if anything), then the
## first sentence of the GM's narration. Pure, so it is easy to test. Untrusted text:
## clipped to STORY_LINE characters.
static func story_line(user_msg: String, reply: String) -> String:
	var said := ""
	# STATE is one line of JSON (no raw newlines), so the first "\n\nEVENT" is the real one,
	# even if a player typed the same words.
	var marker := "\n\nEVENT (player_action): "
	var at := user_msg.find(marker)
	if at >= 0:
		said = user_msg.substr(at + marker.length()).strip_edges().replace(" says/does: ", ": ").left(60)
	var json := JSON.new()   # (not JSON.parse_string: a bad reply is expected here, not an error to print)
	var data = json.data if json.parse(reply) == OK else null
	var narration := str(data.get("narration", "")) if typeof(data) == TYPE_DICTIONARY else ""
	narration = narration.strip_edges().replace("\n", " ")
	var end := -1
	for mark in [". ", "! ", "? "]:
		var i := narration.find(mark)
		if i >= 0 and (end < 0 or i < end):
			end = i
	if end >= 0:
		narration = narration.left(end + 1)
	var line := (said + " -> " + narration) if said != "" else narration
	if line.length() > STORY_LINE:
		line = line.left(STORY_LINE - 3) + "..."
	return line
