class_name IntentHarness
extends RefCounted
## The intent icons' honesty check (ROADMAP 0.9.0 pass criterion): bots play seeded games
## (the sensible Playtest bot) until `fights` fights are done; before every creature's turn
## the intent the player last saw (IntentPreview computed before the hero's last input) is
## compared with what the creature then did, read from the events and log lines of its turn
## alone (never from the preview's own code). Each mismatch is logged with its reason:
##   board changed   the board changed between the picture and its turn (a hero's last act,
##                   a creature before it in the same round): the preview made right then
##                   (just before its turn) named the deed
##   opportunity attack / fell / web save / turn-start save
##                   a roll during its own turn changed it (a blow as it walked, a save)
##   unexplained     neither: a bug in the preview
## Used by tests/test_intents.gd (a short run) and scripts/intent-check.sh (the full 200).

const SEEDS_FROM := 9000

var fights_wanted := 200
var verbose := false
## when false, nothing is previewed: the same games for the read-only check (state hashes)
var preview := true

# results
var fights := 0
var turns := 0            # creature turns with an icon shown before them
var shown_match := 0
var immediate_turns := 0
var immediate_match := 0
var unshown := 0          # creature turns with no icon shown (it joined the fight since)
var mismatches: Array = []
var reasons: Dictionary = {}
var hashes: Array = []    # each game's final GameState.state_hash()
var games := 0

var _shown: Dictionary = {}      # creature id -> intent the player last saw
var _shown_sig := ""             # the board when it was seen
var _burst_sig := ""             # the board when the first creature after that input began
var _turn: Dictionary = {}       # the creature turn being watched
var _events: Array = []
var _seed := 0


class _Bot:
	extends Playtest
	var harness

	func next_intent() -> Dictionary:
		harness._before_input()
		return super.next_intent()


## Plays games from SEEDS_FROM on (parties of 2-4, mixed classes) until `fights_wanted`
## fights have been fought. Returns summary().
func run() -> Dictionary:
	var mixes := [["fighter", "rogue"], ["cleric", "wizard", "fighter"], ["rogue", "wizard"], ["fighter", "cleric", "rogue", "wizard"],
		["wizard", "fighter", "fighter"], ["cleric", "rogue"]]
	GameState.game_event.connect(_on_event)
	GameState.creature_turn.connect(_on_creature_turn)
	var s := SEEDS_FROM
	while fights < fights_wanted and s < SEEDS_FROM + 400:
		_seed = s
		var bot := _Bot.new()
		bot.harness = self
		bot.room_goal = 10
		bot.max_steps = 6000
		bot.play_game(s, mixes[s % mixes.size()])
		hashes.append(GameState.state_hash())
		games += 1
		s += 1
	GameState.game_event.disconnect(_on_event)
	GameState.creature_turn.disconnect(_on_creature_turn)
	return summary()


func summary() -> Dictionary:
	return {"games": games, "fights": fights, "turns": turns, "shown_match": shown_match,
		"shown_rate": float(shown_match) / maxf(1.0, float(turns)),
		"immediate_turns": immediate_turns, "immediate_match": immediate_match,
		"immediate_rate": float(immediate_match) / maxf(1.0, float(immediate_turns)),
		"unshown": unshown, "reasons": reasons, "mismatches": mismatches}


## The picture the player has before an input: every awake creature's intent in a fight.
func _before_input() -> void:
	if not preview:
		return
	if GameState.mode != "combat" or not GameState.players.has(GameState.current_actor()):
		_shown.clear()
		return
	_shown = IntentPreview.all(GameState)
	_shown_sig = board()
	_burst_sig = ""


func _on_event(ev: Dictionary) -> void:
	if str(ev["type"]) == "combat_start":
		fights += 1
	if not _turn.is_empty():
		_events.append(ev)


func _on_creature_turn(id: String, begins: bool) -> void:
	if not preview:
		return
	if begins:
		_events = []
		if _burst_sig == "":
			_burst_sig = board()
		_turn = {"id": id, "log": GameState.log_seq, "now": IntentPreview.of(GameState, id), "sig": board(),
			"shown": _shown.get(id, {}), "round": GameState.round_num, "name": str(GameState.monsters[id]["name"]),
			"start": GameState.monsters[id]["pos"]}
		return
	if _turn.is_empty() or str(_turn["id"]) != id:
		return
	var did := deed(id, _events, _log_since(int(_turn["log"])), _turn["start"])
	var now: Dictionary = _turn["now"]
	var shown: Dictionary = _turn["shown"]
	if not now.is_empty():
		immediate_turns += 1
		if _matches(now, did):
			immediate_match += 1
		else:
			_log_case("just before its turn", now, did, _roll_reason(id, _events, did))
	if shown.is_empty():
		unshown += 1
	else:
		turns += 1
		if _matches(shown, did):
			shown_match += 1
		else:
			var why := ""
			if _turn["sig"] != _shown_sig:
				why = "board changed: the hero's last act" if _burst_sig == _turn["sig"] else "board changed: a creature before it"
			if why == "" or not _matches(now, did):
				why = _roll_reason(id, _events, did) if not _matches(now, did) else why
			if why == "":
				why = "unexplained"
			reasons[why] = int(reasons.get(why, 0)) + 1
			_log_case("shown", shown, did, why)
	_turn = {}


func _log_case(when: String, it: Dictionary, did: Dictionary, why: String) -> void:
	var line := {"seed": _seed, "round": _turn["round"], "creature": "%s %s" % [_turn["name"], _turn["id"]], "when": when,
		"icon": "%s %s%s" % [it["kind"], it["target"], (" unsure: " + ", ".join(it["unsure"])) if not (it["unsure"] as Array).is_empty() else ""],
		"did": "%s %s" % [did["kind"], did["target"]], "reason": why}
	mismatches.append(line)
	if verbose:
		print("INTENT mismatch %s" % JSON.stringify(line))


## Why the creature didn't do what the preview made just before its turn said: a roll in its
## own turn ("" when there was none: a bug).
static func _roll_reason(id: String, events: Array, did: Dictionary) -> String:
	for ev in events:
		if str(ev["type"]) == "opportunity_attack" and str(ev.get("target", "")) == id:
			return "opportunity attack" if str(did["kind"]) != "fell" else "fell to an opportunity attack"
	for ev in events:
		if str(ev["type"]) == "save" and str(ev.get("actor", "")) == id and str(ev.get("with", "")) == "web":
			return "web save"
		if str(ev["type"]) in ["save", "condition_save", "rider_save"] and str(ev.get("actor", "")) == id:
			return "turn-start save"
	if str(did["kind"]) == "fell":
		return "fell"
	return ""


## What creature `id` did in its turn, from its events and log lines alone:
## {kind (as IntentPreview's kinds, or "fell"), target}.
static func deed(id: String, events: Array, logs: Array, start: Vector2i) -> Dictionary:
	var name := ""
	if GameState.monsters.has(id):
		name = str(GameState.monsters[id]["name"])
	for e in logs:
		var t := str(e["text"])
		if "tears at the webs" in t:
			return {"kind": "tear_free", "target": ""}
		if "cowers from" in t:
			return {"kind": "flee", "target": ""}
		if "can't act this turn" in t and (name == "" or name in t):
			return {"kind": "skip", "target": ""}
	var moved := false
	var escaped := false
	var walk: Array = []
	for ev in events:
		match str(ev["type"]):
			"disengage":
				if str(ev.get("actor", "")) == id:
					escaped = true
			"moved":
				if str(ev.get("actor", "")) == id and not ev.get("pushed", false):
					moved = true
					walk.append(ev["to"])
			"attack":
				if str(ev.get("attacker", "")) == id and not ev.get("opportunity", false):
					return {"kind": "strike", "target": str(ev["target"])}
			"ranged_attack":
				if str(ev.get("attacker", "")) == id:
					return {"kind": "escape" if escaped else ("advance_shoot" if moved else "shoot"), "target": str(ev["target"])}
			"lost_track":
				if str(ev.get("actor", "")) == id:
					return {"kind": "search", "target": ""}
	if not GameState.monsters.has(id):
		return {"kind": "fell", "target": ""}
	if escaped:
		return {"kind": "escape", "target": ""}
	if moved:
		# closing in: on the hero it came nearest to (ties: party order)
		var here: Vector2i = GameState.monsters[id]["pos"]
		var best := ""
		var gain := 0
		for hid in GameState.player_order:
			var h: Dictionary = GameState.players[hid]
			var g := Rules.squares_between(start, h["pos"]) - Rules.squares_between(here, h["pos"])
			if int(h["hp"]) > 0 and (best == "" or g > gain):
				best = hid
				gain = g
		return {"kind": "advance", "target": best, "walk": walk}
	return {"kind": "search", "target": ""}


## An icon names the deed: the same kind and target; for closing in (whose target a walk
## alone doesn't show: a way round a wall leads away first) the very squares walked; a stall
## in place ("search": no route, or a blocked first step) is what an "advance" with no step
## to take does.
static func _matches(it: Dictionary, did: Dictionary) -> bool:
	if str(it["kind"]) == "advance" and str(did["kind"]) == "advance":
		return str(did.get("walk", [])) == str(it["path"])
	if str(it["kind"]) == "advance" and (it["path"] as Array).is_empty() and str(did["kind"]) == "search":
		return true   # it means to close in but can't take a step: it waits where it is
	if str(it["kind"]) == "escape" and str(did["kind"]) == "escape":
		return str(it["target"]) == str(did["target"])
	return IntentPreview.same(it, did)


static func _log_since(seq: int) -> Array:
	return GameState.log_entries.filter(func(e): return int(e["seq"]) > seq)


## The board as the preview reads it: every hero's square, HP and conditions, every awake
## creature's square, HP, conditions and spell effects, whose turn it is.
static func board() -> String:
	var parts: Array = []
	for hid in GameState.player_order:
		var h: Dictionary = GameState.players[hid]
		parts.append([hid, h["pos"], int(h["hp"]), _cond(h), h.get("concentration", {}).get("spell", "") if typeof(h.get("concentration")) == TYPE_DICTIONARY else ""])
	for mid in GameState._sorted_awake_ids():
		var m: Dictionary = GameState.monsters[mid]
		parts.append([mid, m["pos"], int(m["hp"]), _cond(m), (m.get("spell_effects", []) as Array).size(), m.get("turned_by", "")])
	return str(parts)


static func _cond(c: Dictionary) -> Array:
	var out: Array = []
	for e in c.get("conditions", []):
		out.append(str(e["id"]))
	return out
