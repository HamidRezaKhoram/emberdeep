class_name IntentTests
extends RefCounted
## Tests for the intent preview and icons (ROADMAP 0.9.0 T3; scripts/core/intent_preview.gd,
## scripts/view/intent_icons.gd): each kind in the arena against the creature's real turn
## right after, a Prone creature's shorter walk, the preview touching nothing (state hash,
## dice, the creature's own dictionary), the words and icon of every kind, the map's icon
## layer, and a short run of the honesty check (tests/intent_harness.gd: seeded bot fights,
## 95 % or more, every mismatch explained; the full 200 fights: scripts/intent-check.sh).
## Run from test_main.gd: IntentTests.run(self).

const FAR := CombatTests.FAR


static func run(t: Node) -> void:
	Hooks.reset()
	_test_kinds(t)
	_test_prone_and_skip(t)
	_test_flee_and_search(t)
	_test_read_only(t)
	_test_words_and_icons(t)
	_test_icon_layer(t)
	_test_harness(t)
	Hooks.reset()


static func _hero(i: int) -> Dictionary:
	return CombatTests._hero(i)


## Plays creature `mid`'s turn as GameState._advance_turn does (TraitTests._creature_turn).
static func _turn(mid: String) -> void:
	TraitTests._creature_turn(mid)


static func _events_since(seq: int) -> Array:
	return GameState.recent_events.filter(func(e): return int(e["seq"]) > seq)


## The intent, then the real turn: does the deed (read from the events) match?
static func _check_turn(t: Node, mid: String, what: String) -> Dictionary:
	var it := IntentPreview.of(GameState, mid)
	var seq := GameState.event_seq
	var log0 := GameState.log_seq
	var start: Vector2i = GameState.monsters[mid]["pos"]
	_turn(mid)
	var did := IntentHarness.deed(mid, _events_since(seq), GameState.log_entries.filter(func(e): return int(e["seq"]) > log0), start)
	t.check(IntentHarness._matches(it, did), "intent %s: the icon (%s %s) names the deed (%s %s)" % [what, it.get("kind", ""), it.get("target", ""), did["kind"], did["target"]])
	return it


static func _test_kinds(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	var r := _hero(1)
	for h in [f, r]:
		h["hp"] = 500
		h["max_hp"] = 500
	# strike: a Skeleton next to the fighter
	var s := CombatTests._creature("skeleton", Vector2i(2, 11))
	CombatTests._fight(f["id"])
	var it := _check_turn(t, s, "strike")
	t.check(it["kind"] == "strike" and it["target"] == f["id"] and (it["path"] as Array).is_empty(), "strike: next to the fighter, it strikes the fighter where it stands (%s)" % str(it))
	GameState._remove_monster(s)
	# advance: a Zombie far off (Speed 4) walks its 4 squares toward the nearest hero
	var z := CombatTests._creature("zombie", Vector2i(14, 12))
	it = IntentPreview.of(GameState, z)
	t.check(it["kind"] == "advance" and it["target"] == r["id"] and (it["path"] as Array).size() == 4, "advance: out of reach, it closes in on the nearest hero, 4 squares (%s)" % str(it))
	_check_turn(t, z, "advance")
	GameState._remove_monster(z)
	# a Zombie 3 squares off reaches and strikes this turn
	z = CombatTests._creature("zombie", Vector2i(7, 12))
	it = _check_turn(t, z, "walk and strike")
	t.check(it["kind"] == "strike" and it["target"] == r["id"] and (it["path"] as Array).size() == 2, "strike after a walk: 2 squares, then the blow (%s)" % str(it))
	GameState._remove_monster(z)
	# shoot: a Skeleton 6 squares off with a clear line shoots
	var a := CombatTests._creature("skeleton", Vector2i(10, 12))
	it = _check_turn(t, a, "shoot")
	t.check(it["kind"] == "shoot" and it["target"] == r["id"], "shoot: a bow and a clear line, it shoots the nearest hero (%s)" % str(it))
	GameState._remove_monster(a)
	# escape: a Goblin next to the fighter slips away and shoots
	var g := CombatTests._creature("goblin", Vector2i(3, 12))
	it = _check_turn(t, g, "Nimble Escape")
	t.check(it["kind"] == "escape" and it["trait"] == "nimble_escape" and it["target"] != "" and not (it["path"] as Array).is_empty(), "escape: Nimble Escape, a path away and a target (%s)" % str(it))
	GameState._remove_monster(g)
	# Multiattack: the Animated Armor's two Slams
	var arm := CombatTests._creature("animated_armor", Vector2i(2, 11))
	it = _check_turn(t, arm, "Multiattack")
	t.check(it["kind"] == "strike" and it["trait"] == "multiattack", "strike: an Animated Armor's Multiattack is named (%s)" % str(it))
	t.check("Multiattack" in IntentPreview.words(GameState, it), "words: Multiattack (%s)" % IntentPreview.words(GameState, it))
	GameState._remove_monster(arm)
	# the Ghoul's Claw: with a pack-mate beside the hero, the paralysing Claw
	var gh := CombatTests._creature("ghoul", Vector2i(2, 11))
	CombatTests._creature("ghoul", Vector2i(1, 12))
	it = IntentPreview.of(GameState, gh)
	t.check(it["kind"] == "strike" and it["trait"] == "rider" and str(it["attack"]).to_lower() == "claw", "strike: a Ghoul beside a pack-mate picks its Claw (%s)" % str(it))
	TraitTests._force("pass_saves")
	_check_turn(t, gh, "rider")
	TraitTests._unforce()


static func _test_prone_and_skip(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	f["hp"] = 500
	f["max_hp"] = 500
	var z := CombatTests._creature("skeleton", Vector2i(30, 12))
	var m: Dictionary = GameState.monsters[z]
	m.erase("ranged")   # a walker: no shot to take
	CombatTests._fight(f["id"])
	Conditions.apply(GameState, m, "prone", {"id": f["id"], "name": f["name"]})
	var it := IntentPreview.of(GameState, z)
	t.check(Conditions.has(m, "prone"), "the preview leaves a Prone creature Prone")
	t.check(it["kind"] == "advance" and (it["path"] as Array).size() == 3, "Prone: it stands up first, half its Speed: 3 of 6 squares (%d)" % (it["path"] as Array).size())
	_check_turn(t, z, "Prone walk")
	t.check(not Conditions.has(m, "prone"), "its turn stood it up")
	# can't act: Paralyzed
	Conditions.apply(GameState, m, "paralyzed", {"id": f["id"], "name": f["name"]})
	it = IntentPreview.of(GameState, z)
	t.check(it["kind"] == "skip" and "Paralyzed" in str(it["why"]), "skip: a Paralyzed creature can't act (%s)" % str(it))
	_check_turn(t, z, "skip")
	# a condition that ends at the start of its own turn doesn't hold it
	Conditions.remove(GameState, m, "paralyzed")
	Conditions.apply(GameState, m, "incapacitated", {"id": z, "name": m["name"]}, {"until": "turn_start", "owner": z})
	it = IntentPreview.of(GameState, z)
	t.check(it["kind"] == "advance", "a condition that ends as its turn starts: the preview knows it acts (%s)" % str(it))
	_check_turn(t, z, "ends at its turn's start")


static func _test_flee_and_search(t: Node) -> void:
	LevelTests._arena_at(["cleric", "fighter"], 2)
	var c := _hero(0)
	_hero(1)["pos"] = FAR + Vector2i(2, 2)
	var sk := CombatTests._creature("skeleton", Vector2i(5, 12))
	CombatTests._fight(c["id"])
	var m: Dictionary = GameState.monsters[sk]
	m["turned_by"] = c["id"]
	Conditions.apply(GameState, m, "frightened", {"id": c["id"], "name": c["name"]})
	Conditions.apply(GameState, m, "incapacitated", {"id": c["id"], "name": c["name"]})
	var it := _check_turn(t, sk, "flee")
	t.check(it["kind"] == "flee" and it["from"] == c["id"] and c["name"] in IntentPreview.words(GameState, it), "flee: a turned Undead flees from the Cleric (%s)" % IntentPreview.words(GameState, it))
	GameState._remove_monster(sk)
	# search: walled in, no route to anyone
	var w := CombatTests._creature("zombie", Vector2i(35, 2))
	for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		GameState.dungeon.tiles[GameState.monsters[w]["pos"] + d] = DungeonGenerator.Tile.WALL
	it = _check_turn(t, w, "search")
	t.check(it["kind"] == "search" and IntentPreview.words(GameState, it) != "", "search: no way to a hero, it looks for one (%s)" % str(it))


static func _test_read_only(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue", "wizard"])
	for i in 3:
		_hero(i)["hp"] = 500
	CombatTests._creature("goblin", Vector2i(3, 12))
	CombatTests._creature("skeleton", Vector2i(12, 12))
	var p := CombatTests._creature("zombie", Vector2i(25, 3))
	CombatTests._creature("ghoul", Vector2i(5, 11))
	CombatTests._fight(_hero(0)["id"])
	Conditions.apply(GameState, GameState.monsters[p], "prone", {"id": _hero(0)["id"], "name": "x"})
	var before := GameState.state_hash()
	var mons := JSON.stringify(GameState.monsters)
	var dice_state := GameState.dice.rng.state
	var seqs := [GameState.event_seq, GameState.log_seq]
	var all := IntentPreview.all(GameState)
	for i in 3:
		IntentPreview.all(GameState)
	t.check(all.size() == 4 and GameState.state_hash() == before and JSON.stringify(GameState.monsters) == mons and GameState.dice.rng.state == dice_state
		and [GameState.event_seq, GameState.log_seq] == seqs, "read-only: four previews change no state, no creature, no die, no event, no log line")
	# asleep or gone: no intent
	var sl := CombatTests._creature("zombie", Vector2i(30, 12), false)
	t.check(IntentPreview.of(GameState, sl).is_empty() and IntentPreview.of(GameState, "m999999").is_empty(), "no intent for a sleeping creature or one that isn't there")


static func _test_words_and_icons(t: Node) -> void:
	var missing: Array = []
	for kind in IntentPreview.KINDS:
		var it := {"kind": kind, "target": _hero(0)["id"], "from": _hero(0)["id"], "why": "Paralyzed", "attack": "Claw", "trait": "", "unsure": [], "path": []}
		var w := IntentPreview.words(GameState, it)
		var icon := IntentPreview.icon(it)
		if w == "" or icon == "" or not ResourceLoader.exists(IntentIcons.ART_DIR + icon + ".png"):
			missing.append("%s: '%s' %s" % [kind, w, icon])
	for extra in ["strike_multi", "strike_rider"]:
		if not ResourceLoader.exists(IntentIcons.ART_DIR + extra + ".png"):
			missing.append(extra)
	t.check(missing.is_empty(), "every intent kind has words and an icon file in art/ui/intents/ (%s)" % str(missing))
	t.check(IntentIcons.SHAPES.size() >= IntentPreview.KINDS.size(), "every icon has a drawn stand-in when its file is missing")


## The map's icon layer: one icon over each awake creature the party sees in a fight, none
## exploring, and each icon the preview's.
static func _test_icon_layer(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var a := CombatTests._creature("skeleton", Vector2i(2, 11))
	var b := CombatTests._creature("zombie", Vector2i(14, 12))
	var layer := IntentIcons.new()
	layer.sees = func(_p: Vector2i, _awake: bool) -> bool: return true
	GameState.mode = "explore"
	layer.refresh()
	t.check(layer.shown.is_empty(), "icons: none while exploring")
	CombatTests._fight(_hero(0)["id"])
	layer.refresh()
	t.check(layer.shown.size() == 2 and layer.shown[a]["kind"] == "strike" and layer.shown[b]["kind"] == "advance", "icons: one per awake creature in a fight, the preview's (%s)" % str(layer.shown.keys()))
	layer.sees = func(p: Vector2i, _awake: bool) -> bool: return p != GameState.monsters[b]["pos"]
	layer.refresh(true)
	t.check(layer.shown.size() == 1 and layer.shown.has(a), "icons: none over a creature the party can't see")
	layer.free()


static func _test_harness(t: Node) -> void:
	# 0.12.0 integration: 150 fights (was 60): with the biomes' creature mix the 60-fight sample's
	# rate swung around the 95 % line (94.5 % on 343 turns, 96.4 % on 887), so the bar is measured
	# on a sample big enough to be the preview's, not the seeds'.
	var h := IntentHarness.new()
	h.fights_wanted = 150
	var s := h.run()
	var plain := IntentHarness.new()
	plain.preview = false
	plain.fights_wanted = 150
	plain.run()
	t.check(int(s["fights"]) >= 150 and int(s["turns"]) > 200, "the honesty check plays seeded bot fights (%d fights, %d creature turns)" % [s["fights"], s["turns"]])
	t.check(float(s["shown_rate"]) >= 0.95, "intent icons: the icon shown before a creature's turn names what it did in %.1f %% of %d turns (95 %% or more)" % [100.0 * float(s["shown_rate"]), s["turns"]])
	t.check(int(s["reasons"].get("unexplained", 0)) == 0, "intent icons: every miss is explained (the board changed, or a roll in its turn): %s" % str(s["reasons"]))
	t.check(float(s["immediate_rate"]) >= 0.99, "intent icons: the preview made just before its turn names the deed in %.1f %% of turns" % (100.0 * float(s["immediate_rate"])))
	t.check(plain.hashes == h.hashes and not h.hashes.is_empty(), "intent icons: the same games with and without previews end in the same state hashes (read-only)")
