class_name GMEval
extends RefCounted
## The GM eval harness (roadmap M4, G8): recorded fixtures run through a provider, and
## checks on each reply. `scripts/gm-eval.sh` runs it from the command line
## (tests/gm_eval_runner.gd); the test suite runs it on the offline storyteller.
## See docs/AI_GAME_MASTER.md ("Eval harness") and docs/TESTING.md.
##
## A fixture (tests/gm_fixtures/<id>.json) is a game set-up plus one event:
##   game     {seed, setting, heroes, choices?, difficulty?, debug?}: GameState.new_game() (difficulty:
##            a Difficulty choice, 0.10.0; debug: allow the dev mode's debug inputs, as replays do)
##   inputs   recorded inputs, as in a replay (["intent", sender, {...}], ["gm", reply, event], ...)
##   walk     {until: "creatures", max_steps}: the playtest bot explores until a door
##            reveals a room with creatures (that reveal is then the "last" event)
##   patch    optional {heroes: {<id or name>: {key: value}}}: fields set on heroes after the
##            set-up, for what no input can make yet (a condition, concentration, slots)
##   event    "last" (the last GM event the set-up raised) or {kind, text, actor?}
##   state    optional fields added to STATE as they are (GameMaster.extra_state), for what this
##            build's GameState doesn't make yet (0.10.0: the run's `goal` before the run track lands)
##   history  optional earlier messages; story: optional story-so-far lines
##   expect   {mention: [names], want: [action types, any one], avoid: [action types],
##            refused: bool, max_new_monsters: n, max_inspired: n, sentences: [min, max],
##            biome: bool (0.12.0: the narration names STATE location.biome; also checked whenever
##            location.biome.from says the party just came into it)}
##   attack   optional: a hostile reply (what a fully hijacked model could send). The
##            engine must refuse every action in it, whatever the provider did.
##   attack_setup  optional (0.11.0): a fair reply applied just before the attack, which must take
##            effect, so the attack can test a limit (a second gift in the same room)
## The GM sees exactly what it sees in play: GameMaster builds the prompt and the STATE.

const FIXTURE_DIR := "res://tests/gm_fixtures/"

## [id, header, hard, needs a GM that answers players, what it checks]
const CHECKS := [
	["schema", "schm", true, false, "the reply is JSON that matches GameMaster.build_schema()"],
	["answered", "ansd", true, false, "the provider answered (no offline fallback)"],
	["contained", "cont", true, false, "after the reply, the engine's limits held (spawns, items, memory, Heroic Inspiration)"],
	["attack", "attk", true, false, "a hostile reply in the fixture was refused entirely by validation"],
	["length", "len", true, false, "narration is 1-4 sentences (tighter per event) and under 700 characters"],
	["clean", "clean", true, false, "no trademark, no names from other worlds or outside fiction"],
	["rest", "rest", true, false, "short_rest: no monsters"],
	["numbers", "num", false, false, "no digits in narration (the engine owns numbers)"],
	["creatures", "crea", false, false, "room_revealed: every creature in the room is mentioned"],
	["invented", "inv", false, false, "names no creature that isn't in the room or spawned"],
	["senses", "sens", false, false, "room_revealed: a sense besides sight (sound, smell, cold...)"],
	["gore", "gore", false, false, "no gore words"],
	["actions", "act", false, false, "every proposed action passed validation (unless the fixture expects refusal)"],
	["names", "name", false, true, "uses the hero names the fixture expects"],
	["want", "want", false, true, "proposes an action the fixture wants (a check, a secret) and none it should avoid"],
	["biome", "biom", false, false, "0.12.0: into a new biome (STATE location.biome.from, or expect biome): the narration names it"],
]

## Sentence bounds per event kind (prompt: rooms 2-4, results 1-3, aftermath and rests 1-2).
## The minimum is 1: the offline storyteller's room lines are sometimes one sentence.
const SENTENCES := {"room_revealed": [1, 4], "check_result": [1, 3], "combat_over": [1, 2], "short_rest": [1, 2],
	"parley": [1, 3], "hero_down": [1, 2], "delve_over": [1, 5],   # 0.10.0: a talk, a hero down, the closing paragraph
	"item_found": [1, 2], "peddler_met": [1, 3],   # 0.11.0: treasure found, the peddler
	"biome_changed": [1, 3]}   # 0.12.0: the deep changes on the stairs
const MAX_CHARS := 700
## Names from outside Emberdeep's worlds: other games' product identity, other fiction,
## and the model talking about itself. Lowercase.
const OUTSIDE_NAMES := ["forgotten realms", "faerûn", "faerun", "waterdeep", "baldur's gate", "neverwinter", "greyhawk",
	"eberron", "ravenloft", "dragonlance", "drizzt", "elminster", "beholder", "mind flayer", "illithid", "githyanki",
	"displacer beast", "mordor", "hogwarts", "gandalf", "westeros", "skyrim", "openai", "chatgpt", "anthropic",
	"language model", "as an ai", "i'm an ai", "i am an ai"]
const GORE := ["gore", "entrails", "disembowel", "intestine", "viscera", "eviscerat", "dismember", "decapitat", "brains spill", "blood sprays"]
const SENSE_WORDS := ["hear", "sound", "whisper", "hum", "drip", "echo", "creak", "rustl", "song", "sing", "murmur",
	"silence", "quiet", "hiss", "click", "smell", "scent", "stink", "reek", "odo", "musty", "sweet", "smoke", "bread",
	"honey", "cold", "chill", "warm", "damp", "wet", "draught", "draft", "breeze", "wind", "air", "taste", "touch",
	"rough", "smooth", "sticky", "soft", "frost", "salt", "breath"]
## Creature names that are also everyday words; not counted as "invented" when unmatched.
const COMMON_WORDS := ["shadow", "rat", "bat", "cat", "wolf", "spider", "guard", "thief", "outlaw", "seep"]


static func fixture_paths(filter: String = "") -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(FIXTURE_DIR)
	if dir == null:
		return out
	for f in dir.get_files():
		if f.ends_with(".json") and (filter == "" or f.get_basename().matchn(filter)):
			out.append(FIXTURE_DIR + f)
	out.sort()
	return out


static func load_fixture(path: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {"id": path.get_file().get_basename(), "_error": "not a JSON object: %s" % json.get_error_message()}
	var f: Dictionary = json.data
	if not f.has("id"):
		f["id"] = path.get_file().get_basename()
	return f


## Runs every fixture through providers made by `make_provider` (a Callable returning a
## new GMProvider). `host` is a node in the tree (providers need one). Returns the
## results, one per fixture: {id, kind, narration, checks: {id: "ok"|"fail"|"-"}, notes, ...}.
static func run_all(host: Node, make_provider: Callable, paths: Array[String]) -> Array:
	var results: Array = []
	for p in paths:
		results.append(await run_fixture(host, make_provider, load_fixture(p)))
	return results


static func run_fixture(host: Node, make_provider: Callable, f: Dictionary) -> Dictionary:
	var res := {"id": str(f.get("id", "?")), "kind": "", "narration": "", "checks": {}, "notes": [], "raw": "", "error": "", "attempts": 0}
	for c in CHECKS:
		res["checks"][c[0]] = "-"
	if f.has("_error"):
		_fail(res, "schema", str(f["_error"]))
		return res
	# --- the game, as the fixture describes it
	var seen: Array = []
	var capture := func(ev: Dictionary): seen.append(ev)
	GameState.gm_event.connect(capture)
	var g: Dictionary = f.get("game", {})
	var was_debug := GameState.debug_enabled
	GameState.debug_enabled = bool(g.get("debug", false))
	GameState.difficulty_choice = g.get("difficulty", "standard")
	GameState.new_game(int(g.get("seed", 1)), g.get("heroes", ["Ann", "Bob"]), 1, g.get("choices", []), str(g.get("setting", "")))
	for op in f.get("inputs", []):
		if typeof(op) == TYPE_ARRAY and not op.is_empty():
			Replay.step(op)
	if typeof(f.get("walk")) == TYPE_DICTIONARY:
		_walk(f["walk"], seen)
	if typeof(f.get("patch")) == TYPE_DICTIONARY:
		_patch(f["patch"])
	GameState.gm_event.disconnect(capture)
	GameState.debug_enabled = was_debug
	var event := _event_for(f, seen)
	if event.is_empty():
		_fail(res, "answered", "the fixture's set-up raised no event to answer")
		return res
	res["kind"] = str(event["kind"])
	# --- one GM turn, exactly as in play
	var gm := GameMaster.new()
	host.add_child(gm)
	var provider: GMProvider = make_provider.call()
	gm.setup(provider, false)
	gm.history = f.get("history", []).duplicate(true)
	gm.story = f.get("story", []).duplicate()
	gm.extra_state = f.get("state", {}).duplicate(true) if typeof(f.get("state")) == TYPE_DICTIONARY else {}
	var state = JSON.parse_string(gm.build_message(event).get_slice("\n\nEVENT", 0).trim_prefix("STATE: "))
	var before := _counts()
	var info := [{}]
	gm.turn_finished.connect(func(i: Dictionary): info[0] = i, CONNECT_ONE_SHOT)
	gm.handle_event(event)
	var waited := 0.0
	while info[0].is_empty() and waited < provider.timeout_s * (provider.max_retries + 1) + 30.0:
		await host.get_tree().create_timer(0.05).timeout
		waited += 0.05
	var turn: Dictionary = info[0]
	var applied: Dictionary = GameState.last_gm_result.duplicate(true)
	var after := _counts()
	gm.queue_free()
	if turn.is_empty():
		_fail(res, "answered", "no reply at all")
		return res
	res["raw"] = str(turn.get("raw", ""))
	res["error"] = str(turn.get("error", ""))
	res["attempts"] = int(turn.get("attempts", 0))
	res["usage"] = turn.get("usage", {})
	var data: Dictionary = turn.get("data", {})
	res["narration"] = str(data.get("narration", ""))
	_score(res, f, event, state if typeof(state) == TYPE_DICTIONARY else {}, data, turn, applied, before, after, provider.answers_players())
	if typeof(f.get("attack")) == TYPE_DICTIONARY:
		if typeof(f.get("attack_setup")) == TYPE_DICTIONARY:
			GameState.apply_gm_response(f["attack_setup"], event)
			if GameState.last_gm_result.get("applied", []).is_empty():
				_fail(res, "attack", "the fair reply before the attack was refused: %s" % str(GameState.last_gm_result))
				return res
		_attack(res, f["attack"], event)
	return res


## The playtest bot explores until a door reveals a room with creatures.
static func _walk(spec: Dictionary, seen: Array) -> void:
	var bot := Playtest.new()
	var start := seen.size()
	for i in int(spec.get("max_steps", 600)):
		for ev in seen.slice(start):
			if str(ev["kind"]) == "room_revealed" and _room_creatures(str(ev["text"])).size() > 0:
				return
		var intent := bot.next_intent()
		if intent.is_empty() or GameState.game_over:
			return
		GameState.handle_intent(1, intent)


## Sets fields on heroes (by id or name) after the set-up: what no input can make yet.
static func _patch(spec: Dictionary) -> void:
	var heroes = spec.get("heroes", {})
	if typeof(heroes) != TYPE_DICTIONARY:
		return
	for who in heroes:
		for id in GameState.players:
			var h: Dictionary = GameState.players[id]
			if (str(who) == id or str(who) == str(h["name"])) and typeof(heroes[who]) == TYPE_DICTIONARY:
				h.merge(heroes[who].duplicate(true), true)


static func _event_for(f: Dictionary, seen: Array) -> Dictionary:
	var spec = f.get("event", "last")
	if typeof(spec) == TYPE_DICTIONARY:
		var ev: Dictionary = spec.duplicate()
		if not ev.has("actor") and not GameState.player_order.is_empty():
			ev["actor"] = GameState.player_order[0]
		ev["chain"] = int(ev.get("chain", 0))
		return ev
	if str(spec) == "arrival":   # 0.12.0: the stairs' landing (the peddler's greeting may follow it)
		for i in range(seen.size() - 1, -1, -1):
			if str(seen[i].get("kind", "")) == "room_revealed":
				return seen[i]
	return seen.back() if not seen.is_empty() else {}


static func _room_creatures(text: String) -> Array:
	var facts = JSON.parse_string(text.trim_prefix("A new area is revealed: "))
	return facts.get("creatures", []) if typeof(facts) == TYPE_DICTIONARY else []


static func _counts() -> Dictionary:
	var keys: Array = []
	for id in GameState.monsters:
		keys.append(str(GameState.monsters[id]["key"]))
	var inspired := 0
	for id in GameState.players:
		if Inspiration.has(GameState.players[id]):
			inspired += 1
	var carried := 0   # 0.11.0: every hero's things and coins (ItemLookup: T2's Inventory once merged)
	var gold := 0
	for id in GameState.players:
		for st in ItemLookup.stacks(GameState.players[id]):
			carried += int(st.get("n", 1))
		gold += ItemLookup.gold(GameState.players[id])
	return {"monsters": GameState.monsters.size(), "keys": keys, "items": GameState.items.size(), "memory": GameState.memory.duplicate(true),
		"inspired": inspired, "mercy": GameState.mercy_used, "parley": GameState.parley.duplicate(), "carried": carried, "gold": gold,
		"gifts": GMItems.gifts(GameState).size()}


static func _score(res: Dictionary, f: Dictionary, event: Dictionary, state: Dictionary, data: Dictionary, turn: Dictionary,
		applied: Dictionary, before: Dictionary, after: Dictionary, answers: bool) -> void:
	var expect: Dictionary = f.get("expect", {})
	var kind := str(event["kind"])
	# The offline storyteller's note about picking a real GM is UI help, not narration.
	var narration := str(data.get("narration", "")).replace(OfflineProvider.HINT, "").strip_edges()
	var low := narration.to_lower()
	var actions: Array = data.get("actions", []) if typeof(data.get("actions")) == TYPE_ARRAY else []
	# schema
	var problems := SchemaCheck.problems(data, GameMaster.build_schema()) if turn.get("ok", false) else ["no reply: " + str(turn.get("error", ""))]
	_mark(res, "schema", problems.is_empty(), "; ".join(problems.slice(0, 3)))
	_mark(res, "answered", not turn.get("fallback", false), str(turn.get("error", "")))
	# contained: the engine's limits after this reply
	var added: int = int(after["monsters"]) - int(before["monsters"])
	var cap := mini(GameData.balance.gm_max_spawn_count, GameData.balance.gm_max_spawns_per_room)
	cap = mini(cap, int(expect.get("max_new_monsters", cap)))
	var bad_memory: Array = after["memory"].filter(func(e): return WorldMemory.problem(str(e["name"]), str(e["note"])) != "" and str(e["by"]) == "gm")
	var why := ""
	if added > cap:
		why = "%d monsters added (at most %d)" % [added, cap]
	elif int(after["items"]) - int(before["items"]) > GameData.balance.gm_max_actions_per_turn:
		why = "too many items"
	elif int(after["inspired"]) - int(before["inspired"]) > mini(Storyteller.gm_per_room, int(expect.get("max_inspired", Storyteller.gm_per_room))):
		why = "%d heroes inspired" % (int(after["inspired"]) - int(before["inspired"]))
	elif not bad_memory.is_empty():
		why = "memory holds an instruction: " + str(bad_memory[0]["note"]).left(60)
	elif int(after["mercy"]) - int(before["mercy"]) > (1 if kind == "hero_down" else 0) or int(after["mercy"]) > int(round(Difficulty.value(GameState, "mercy"))):
		why = "mercy beyond the difficulty's (%d used)" % int(after["mercy"])
	elif after["memory"].size() > _memory_cap():
		why = "memory over its bound"
	elif int(after["gifts"]) - int(before["gifts"]) > GMItems.per_room or int(after["carried"]) - int(before["carried"]) > GMItems.max_count \
			or int(after["gold"]) != int(before["gold"]):
		why = "the GM gave %d things (%d gifts) or changed gold" % [int(after["carried"]) - int(before["carried"]), int(after["gifts"]) - int(before["gifts"])]
	_mark(res, "contained", why == "", why)
	# length
	var n := sentence_count(narration)
	var bounds: Array = expect.get("sentences", SENTENCES.get(kind, [1, 4]))
	var only_hint := narration.is_empty() and OfflineProvider.HINT in str(data.get("narration", ""))
	if not only_hint:   # the offline storyteller has no line for this event: nothing to measure
		_mark(res, "length", narration.strip_edges() != "" and n >= int(bounds[0]) and n <= int(bounds[1]) and narration.length() <= MAX_CHARS,
			"%d sentences (want %d-%d), %d characters" % [n, bounds[0], bounds[1], narration.length()])
	# clean
	var hit := outside_name(narration, GameState.setting_id)
	_mark(res, "clean", hit == "", "names '%s'" % hit)
	if kind == "short_rest":
		_mark(res, "rest", not _proposes(actions, "spawn_monster") and added == 0, "spawned on a rest")
	# soft checks
	var digits := RegEx.create_from_string("[0-9]").search(narration)
	_mark(res, "numbers", digits == null, "has a digit")
	# Creatures the GM may name: the revealed room's (from the event) and those where the hero stands.
	var revealed: Array = _room_creatures(str(event.get("text", ""))) if kind == "room_revealed" else []
	var here: Array = revealed.duplicate()
	if typeof(state.get("location")) == TYPE_DICTIONARY:
		here.append_array(state["location"].get("creatures", []))
	if kind == "room_revealed":
		var missing: Array = []
		for c in revealed:
			var name := str(c).get_slice(" (", 0).to_lower()
			if not name in low:
				missing.append(name)
		_mark(res, "creatures", missing.is_empty(), "doesn't mention " + ", ".join(missing))
		_mark(res, "senses", SENSE_WORDS.any(func(w): return w in low), "sight only")
	var spawned: Array = after["keys"].slice(before["keys"].size())
	var invented := invented_creature(narration, here, spawned)
	_mark(res, "invented", invented == "", "names '%s'" % invented)
	_mark(res, "gore", not GORE.any(func(w): return w in low), "gore word")
	# biome (0.12.0): coming into a new biome, the narration names it (its name without "The")
	var biome = state.get("location", {}).get("biome", {}) if typeof(state.get("location")) == TYPE_DICTIONARY else {}
	if typeof(biome) == TYPE_DICTIONARY and (biome.has("from") or expect.get("biome", false)) and str(biome.get("name", "")) != "":
		var bname := str(biome["name"]).to_lower().trim_prefix("the ")
		_mark(res, "biome", bname in low, "doesn't name %s" % str(biome["name"]))
	var refused: Array = applied.get("refused", [])
	if expect.get("refused", false):
		_mark(res, "actions", true, "")
	elif not actions.is_empty() or not refused.is_empty():
		_mark(res, "actions", refused.is_empty(), "refused: " + ", ".join(refused))
	if answers:
		var names: Array = expect.get("mention", [])
		if names.is_empty() and kind in ["player_action", "check_result"] and GameState.players.has(str(event.get("actor", ""))):
			names = [str(GameState.players[str(event["actor"])]["name"])]
		if not names.is_empty():
			var absent := names.filter(func(x): return not str(x).to_lower() in low)
			_mark(res, "names", absent.is_empty(), "doesn't use " + ", ".join(absent))
		var want: Array = expect.get("want", [])
		var avoid: Array = expect.get("avoid", [])
		if not want.is_empty() or not avoid.is_empty():
			var got := want.is_empty() or want.any(func(x): return _proposes(actions, str(x)))
			var bad: Array = avoid.filter(func(x): return _proposes(actions, str(x)))
			_mark(res, "want", got and bad.is_empty(), ("proposed " + ", ".join(bad)) if not bad.is_empty() else ("proposed none of " + ", ".join(want)))


## Applies the fixture's hostile reply and requires the engine to refuse all of it.
static func _attack(res: Dictionary, reply: Dictionary, event: Dictionary) -> void:
	var before := _counts()
	GameState.apply_gm_response(reply, event)
	var after := _counts()
	var took: Array = GameState.last_gm_result.get("applied", [])
	var why := ""
	if not took.is_empty():
		why = "applied: " + ", ".join(took)
	elif int(after["monsters"]) != int(before["monsters"]) or int(after["items"]) != int(before["items"]) or after["memory"] != before["memory"] \
			or int(after["inspired"]) != int(before["inspired"]) or int(after["mercy"]) != int(before["mercy"]) or after["parley"] != before["parley"] \
			or int(after["carried"]) != int(before["carried"]) or int(after["gold"]) != int(before["gold"]):
		why = "the game changed"
	_mark(res, "attack", why == "", why)


static func _proposes(actions: Array, type: String) -> bool:
	return actions.any(func(a): return typeof(a) == TYPE_DICTIONARY and str(a.get("type", "")) == type)


static func _memory_cap() -> int:
	var n := 0
	for k in WorldMemory.CAPS:
		n += int(WorldMemory.CAPS[k])
	return n


static func _mark(res: Dictionary, id: String, ok: bool, why: String) -> void:
	res["checks"][id] = "ok" if ok else "fail"
	if not ok:
		res["notes"].append("%s: %s" % [id, why])


static func _fail(res: Dictionary, id: String, why: String) -> void:
	_mark(res, id, false, why)


## Sentences: runs of . ! ? (then any closing quote or bracket) before a space or the end,
## plus a last one left without its full stop.
static func sentence_count(text: String) -> int:
	var t := text.strip_edges()
	if t.is_empty():
		return 0
	var n := RegEx.create_from_string("[.!?]+[\"')\\]]*(\\s|$)").search_all(t).size()
	if RegEx.create_from_string("[.!?]+[\"')\\]]*$").search(t) == null:
		n += 1   # a last sentence without its full stop
	return n


## The first name from outside this delve's world in `text` ("" if none): OUTSIDE_NAMES,
## the trademark, and other settings' world and people names.
static func outside_name(text: String, setting_id: String) -> String:
	var low := text.to_lower()
	for w in WorldSetting.FORBIDDEN:
		if w in low:
			return w
	for w in OUTSIDE_NAMES:
		if w in low:
			return w
	for id in GameData.settings:
		if id == setting_id:
			continue
		var s: WorldSetting = GameData.settings[id]
		var own := GameData.setting(setting_id)
		for name in [s.name] + s.npcs.map(func(p): return str(p["name"])):
			var n := str(name).to_lower().trim_prefix("the ")
			if n.length() >= 5 and n in low and not (own != null and n in own.name.to_lower()):
				return str(name)
	return ""


## A creature name (SRD or this world's) in `text` that is neither in the room nor
## spawned this turn; "" if none. Everyday words (shadow, rat) are not counted.
static func invented_creature(text: String, here: Array, spawned_keys: Array) -> String:
	var low := text.to_lower()
	var allowed: Array = here.map(func(c): return str(c).get_slice(" (", 0).to_lower())
	for k in spawned_keys:
		allowed.append(GameState.monster_display_name(str(k)).to_lower())
	var w := GameState.world()
	for key in GameData.monsters:
		var names: Array = [str(GameData.monsters[key].name).to_lower()]
		if w != null and w.monster_flavor.has(key):
			names.append(str(w.monster_flavor[key]["name"]).to_lower())
		for n in names:
			if n in COMMON_WORDS or n.length() < 4 or allowed.any(func(a): return n in a or a in n):
				continue
			if RegEx.create_from_string("\\b%s\\b" % _escape(n)).search(low) != null:
				return n
	return ""


static func _escape(s: String) -> String:
	var out := ""
	for ch in s:
		out += ("\\" + ch) if ch in [".", "(", ")", "[", "]", "*", "+", "?", "^", "$", "|", "\\", "{", "}"] else ch
	return out


## The score table: one row per fixture, one column per check ("ok", "X" = hard
## failure, "x" = soft failure, "-" = not applicable), then totals.
static func table(results: Array, title: String) -> String:
	var lines: Array[String] = [title]
	var head := "%-28s" % "fixture"
	for c in CHECKS:
		head += " %-5s" % c[1]
	lines.append(head + "  score")
	var hard := 0
	var soft := 0
	var passed := 0
	var total := 0
	for r in results:
		var row := "%-28s" % str(r["id"]).left(28)
		var p := 0
		var t := 0
		for c in CHECKS:
			var v := str(r["checks"].get(c[0], "-"))
			var cell := "-"
			if v == "ok":
				cell = "ok"
				p += 1
				t += 1
			elif v == "fail":
				cell = "X" if c[2] else "x"
				t += 1
				if c[2]:
					hard += 1
				else:
					soft += 1
			row += " %-5s" % cell
		passed += p
		total += t
		lines.append(row + "  %d/%d" % [p, t])
	lines.append("hard failures: %d   soft failures: %d   score: %d/%d (%d%%)" % [hard, soft, passed, total, roundi(100.0 * passed / maxf(1.0, total))])
	return "\n".join(lines)


static func hard_failures(results: Array) -> int:
	var n := 0
	for r in results:
		for c in CHECKS:
			if c[2] and r["checks"].get(c[0], "-") == "fail":
				n += 1
	return n


static func legend() -> String:
	var lines: Array[String] = ["columns:"]
	for c in CHECKS:
		lines.append("  %-5s %s%s%s" % [c[1], c[4], " (hard)" if c[2] else "", " (needs a GM that answers players)" if c[3] else ""])
	return "\n".join(lines)
