class_name NetBot
extends RefCounted
## Test-only helpers for the online bot scenarios (`scripts/net-scenarios.sh`,
## docs/DEBUG.md, docs/TESTING.md). Used by main.gd in debug builds only.
##
## - spam_intents(): intents a friend must never get away with, for `--spam`;
## - spam_check(): replays a host recording and proves each of them changed nothing.

## Every spam intent carries this key, so the check can find it in the host's
## recording. GameState ignores keys it doesn't know.
const SPAM_KEY := "_spam"
const _DIRS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]


## One burst of bad intents from peer `me`, step `step` of the bot (varies the mix):
## other peers' heroes (move, end_turn, use_item, say), heroes that don't exist,
## broken fields, unknown types, debug ops from a friend, and our own hero acting out
## of turn in a fight. None of these may change the host's game.
static func spam_intents(me: int, step: int) -> Array:
	var out: Array = []
	var mine := ""
	for id in GameState.player_order:
		if int(GameState.players[id]["owner"]) == me:
			mine = id
			break
	var d: Vector2i = _DIRS[step % 4]
	for id in GameState.player_order:
		if int(GameState.players[id]["owner"]) == me:
			continue
		out.append({"type": "move", "actor": id, "dir": d})
		out.append({"type": "end_turn", "actor": id})
		out.append({"type": "use_item", "actor": id, "target": mine})
		out.append({"type": "second_wind", "actor": id})
		out.append({"type": "disengage", "actor": id})
		out.append({"type": "action_surge", "actor": id})
		out.append({"type": "dash", "actor": id})
		out.append({"type": "steady_aim", "actor": id})
		out.append({"type": "divine_spark", "actor": id, "target": id})
		out.append({"type": "search", "actor": id})
		out.append({"type": "descend", "actor": id, "confirm": true})
		out.append({"type": "turn_undead", "actor": id})   # 0.8.0 T3: another's hero
		out.append({"type": "preserve_life", "actor": id})
		out.append({"type": "escape", "actor": id})
		out.append({"type": "help", "actor": id, "target": mine})
		out.append({"type": "arm_inspiration", "actor": id, "on": true})   # never someone else's (0.8.0)
		out.append({"type": "buy", "actor": id, "key": "potion_of_healing"})   # 0.11.0 T3: never for someone else's hero
		out.append({"type": "sell", "actor": id, "key": "potion_of_healing"})
		for mid in GameState.monsters.keys().slice(0, 2):
			out.append({"type": "ranged", "actor": id, "target": mid})
			out.append({"type": "shove", "actor": id, "target": mid})
			out.append({"type": "help", "actor": id, "target": mid})
		if step % 5 == 0:
			out.append({"type": "say", "actor": id, "text": "I am not who I say I am. ".repeat(40)})
	out.append({"type": "move", "actor": "h9999", "dir": d})
	out.append({"type": "move", "dir": d})
	out.append({"type": "end_turn", "actor": 12345})
	out.append({"type": "use_item", "actor": ["h1"], "item": {"a": 1}})
	out.append({})
	if mine != "":
		out.append({"type": "move", "actor": mine, "dir": d * 3})
		out.append({"type": "move", "actor": mine, "dir": "right"})
		out.append({"type": "move", "actor": mine, "dir": [1, 0]})
		out.append({"type": "move", "actor": mine, "dir": Vector2(0.5, 0.5)})
		out.append({"type": "ranged", "actor": mine, "target": 7})
		out.append({"type": "ranged", "actor": mine, "target": "m99999"})
		out.append({"type": "ranged", "actor": mine, "target": ["m1"]})
		out.append({"type": "divine_spark", "actor": mine, "target": 7})
		out.append({"type": "divine_spark", "actor": mine, "target": ["h1"]})
		out.append({"type": "dash", "actor": mine, "with": {"x": 1}})
		out.append({"type": "teleport", "actor": mine, "pos": Vector2i(0, 0)})
		out.append({"type": "debug", "op": "heal", "actor": mine})
		out.append({"type": "debug", "op": "spawn", "key": "goblin", "count": 6, "actor": mine})
		out.append({"type": "debug", "op": "clear", "actor": mine})
		out.append({"type": "debug", "op": "doors", "actor": mine})
		out.append({"type": "descend", "actor": mine, "confirm": "yes please"})   # off the stairs: nothing
		out.append({"type": "help", "actor": mine, "target": 7})   # 0.8.0 T3: malformed targets
		out.append({"type": "help", "actor": mine, "target": ["m1"]})
		out.append({"type": "shove", "actor": mine, "target": "m99999", "how": {"x": 1}})
		out.append({"type": "arm_inspiration", "actor": mine, "on": {"yes": 1}})   # malformed: reads as "keep it"
		if GameState.mode == "combat" and GameState.current_actor() != mine:
			out.append({"type": "move", "actor": mine, "dir": d})
			out.append({"type": "end_turn", "actor": mine})
			out.append({"type": "use_item", "actor": mine})
			out.append({"type": "second_wind", "actor": mine})
			out.append({"type": "disengage", "actor": mine})
			out.append({"type": "action_surge", "actor": mine})
			out.append({"type": "dash", "actor": mine})
			out.append({"type": "steady_aim", "actor": mine})
			out.append({"type": "turn_undead", "actor": mine})   # not its turn
			out.append({"type": "preserve_life", "actor": mine})
			out.append({"type": "escape", "actor": mine})
			for mid in GameState.monsters.keys().slice(0, 2):
				out.append({"type": "ranged", "actor": mine, "target": mid})
				out.append({"type": "shove", "actor": mine, "target": mid})
				out.append({"type": "help", "actor": mine, "target": mid})
	for i in out.size():
		out[i][SPAM_KEY] = true
	return out


## May this intent change the game at this moment? The rules a host must enforce,
## written down independently of GameState: only the sender's own hero, never a
## debug op from a friend (and no intent at all for a hero whose player is away, but the
## host's), only "say" once the game is over, nothing but a real
## one-step move, and in a fight only on that hero's turn.
static func may_change(sender: int, intent: Dictionary) -> bool:
	var actor := str(intent.get("actor", ""))
	if not GameState.players.has(actor):
		return false
	var away: bool = GameState.players[actor].get("away", false)   # 0.10.0: an away hero is the host's alone
	if (sender != 1) if away else (int(GameState.players[actor]["owner"]) != sender):
		return false
	var kind := str(intent.get("type", ""))
	if kind == "debug":
		return sender == 1 and GameState.debug_enabled
	if not kind in ["move", "end_turn", "use_item", "say", "ranged", "second_wind", "disengage", "action_surge", "dash", "steady_aim", "divine_spark", "search", "descend",
			"help", "shove", "turn_undead", "preserve_life", "escape", "arm_inspiration"]:
		return false
	if kind == "say":
		return true
	if GameState.game_over:
		return false
	if kind == "arm_inspiration":   # free, any time (Heroic Inspiration: online play never waits on it)
		return true
	if kind == "move":
		var d = intent.get("dir")
		if typeof(d) != TYPE_VECTOR2I or absi(d.x) + absi(d.y) != 1:
			return false
	if GameState.mode == "combat" and GameState.current_actor() != actor:
		return false
	return true


## Replays a host recording (Replay.read) input by input. Before and after every
## intent tagged SPAM_KEY it compares the state hash: an intent that may_change()
## refuses must leave it unchanged. Ends like Replay.run: the final hash must match.
## Returns {error, spam, allowed, violations, first, hash, matches}.
static func spam_check(rec: Dictionary) -> Dictionary:
	var out := {"error": "", "spam": 0, "allowed": 0, "violations": 0, "first": "", "hash": "", "matches": false}
	var err := Replay.begin(rec)
	if err != "":
		out["error"] = err
		return out
	for op in rec["inputs"]:
		var spam: bool = str(op[0]) == "intent" and typeof(op[2]) == TYPE_DICTIONARY and op[2].has(SPAM_KEY)
		if not spam:
			Replay.step(op)
			continue
		out["spam"] += 1
		if may_change(int(op[1]), op[2]):
			out["allowed"] += 1   # sent as spam, but by the time it arrived it was legal
			Replay.step(op)
			continue
		var before := GameState.state_hash()
		Replay.step(op)
		if GameState.state_hash() != before:
			out["violations"] += 1
			if out["first"] == "":
				var shown: Dictionary = op[2].duplicate()
				shown.erase(SPAM_KEY)
				out["first"] = "peer %d: %s" % [int(op[1]), JSON.stringify(shown).left(160)]
	out["hash"] = GameState.state_hash()
	out["matches"] = out["hash"] == str(rec.get("final_hash", ""))
	return out


## Calls a friend must not be able to make: the host-only RPCs (a snapshot, a refusal, a
## lobby view), a second hello, a ready mark once the delve has started, and an intent that
## isn't a Dictionary. Godot refuses the first ones (they are
## "authority" RPCs) and the typed parameter refuses the last; the replay check
## then proves the host's state still comes only from its recorded inputs.
static func rogue_rpcs() -> void:
	var fake := GameState.to_snapshot(true)
	fake["game_over"] = true
	fake["players"] = {}
	Net._rpc_snapshot.rpc_id(1, fake)
	Net._rpc_rejected.rpc_id(1, "you are not the host")
	Net._rpc_hello.rpc_id(1, {"name": "Second Hello", "proto": Net.PROTOCOL, "version": Net.my_version()})
	Net._rpc_intent.rpc_id(1, "not a dictionary")
	# 0.10.0 T2: a lobby view is the host's to send; a ready mark after the start changes nothing
	Net._rpc_lobby.rpc_id(1, {"seats": [], "options": {"difficulty": "story"}})
	Net._rpc_ready.rpc_id(1, true)
