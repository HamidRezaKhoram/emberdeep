class_name GameMaster
extends Node
## Runs on the host only. Turns game events into GM requests, one at a time, and
## hands each structured reply to GameState, which validates and applies it.
## See docs/AI_GAME_MASTER.md for the prompt, schema and context strategy.

const MAX_HISTORY := 24            # messages kept (12 exchanges); older turns are dropped
const MAX_STORY := 10              # "story so far" lines kept from dropped turns
const STORY_LINE := 160            # characters per story line
const PROMPT_PATH := "res://data/prompts/gm_system.md"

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


func setup(p: GMProvider) -> void:
	provider = p
	add_child(provider)
	provider.completed.connect(_on_completed)
	fallback = OfflineProvider.new()
	add_child(fallback)
	fallback.completed.connect(_on_completed)
	system_prompt = FileAccess.get_file_as_string(PROMPT_PATH)
	GameState.gm_event.connect(_on_gm_event)
	GameState.add_log("system", "Game master: %s." % provider.display_name())


func build_schema() -> Dictionary:
	var monster_keys: Array = [""]
	monster_keys.append_array(GameData.monsters.keys())
	var ability_keys: Array = [""]
	ability_keys.append_array(Rules.ABILITIES)
	var skill_keys: Array = [""]
	skill_keys.append_array(GameData.skills.keys())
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
					"required": ["type", "ability", "skill", "dc", "mode", "monster", "count", "item", "secret", "reason"],
					"properties": {
						"type": {"type": "string", "enum": ["ability_check", "spawn_monster", "place_item", "reveal_secret", "none"]},
						"ability": {"type": "string", "enum": ability_keys},
						"skill": {"type": "string", "enum": skill_keys},
						"dc": {"type": "integer"},
						"mode": {"type": "string", "enum": ["", "normal", "advantage", "disadvantage"]},
						"monster": {"type": "string", "enum": monster_keys},
						"count": {"type": "integer"},
						"item": {"type": "string"},
						"secret": {"type": "integer", "description": "reveal_secret: the id of one of STATE secrets; 0 otherwise"},
						"reason": {"type": "string"},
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
	_trim_history(MAX_HISTORY - 1)   # room for this turn's message
	var summary := GameState.summary_for_gm(str(_current.get("actor", "")))
	if not story.is_empty():
		summary["story_so_far"] = story.duplicate()
	var msg := "STATE: %s\n\nEVENT (%s): %s" % [JSON.stringify(summary), _current.get("kind", ""), _current.get("text", "")]
	history.append({"role": "user", "content": msg})
	provider.request_turn(prompt_for(GameState.world()), history, build_schema(), _current)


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
		if not _using_fallback:  # the failed turn's user message was already removed
			history.append({"role": "assistant", "content": str(result["raw"])})
		GameState.apply_gm_response(result["data"], _current)
	else:
		history.pop_back()  # keep the history alternating user/assistant
		if not _using_fallback:
			GameState.add_log("system", "(GM unavailable: %s)" % result.get("error", "unknown error"))
			_using_fallback = true
			fallback.request_turn(prompt_for(GameState.world()), [], {}, _current)
			return
	busy = false
	_pump()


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
