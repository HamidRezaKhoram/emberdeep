class_name DevTests
extends RefCounted
## The dev mode (docs/DEBUG.md, "Dev mode"; ROADMAP 0.7.0 T1/T2): every dev op changes the
## state as DebugOps.OPS says, is recorded, and a replay of a dev session reproduces its
## state hash; a peer other than 1, or debug_enabled off, is refused with the state
## unchanged; jumps keep the map rebuildable (saves load); the gallery has a sample for
## every event type in EVENTS.md and a row for every sound name; the panel fits and is
## usable by keyboard and pad alone. Run from test_main.gd: await DevTests.run(self).

const CLASSES := ["fighter", "rogue", "cleric", "wizard"]


static func run(t: Node) -> void:
	_test_refused(t)
	_test_every_op(t)
	_test_new_delve_replays(t)
	_test_jumps_keep_saves(t)
	_test_after_a_wipe(t)
	_test_old_debug_ops_unchanged(t)
	_test_gallery_covers_events(t)
	_test_gallery_covers_sounds(t)
	_test_asset_status(t)
	_test_dev_args(t)
	await _test_panel_layout(t)
	await _test_panel_keys_and_pad(t)
	await _test_sandbox_and_bots(t)
	GameState.debug_enabled = false


static func _party(seed_value: int = 777, world: String = "") -> void:
	var choices: Array = []
	var names: Array = []
	for c in CLASSES:
		choices.append(Character.suggested(c))
		names.append(str(c).capitalize())
	GameState.new_game(seed_value, names, 1, choices, world)


static func _op(op: String, extra: Dictionary = {}, sender: int = 1, actor: String = "") -> void:
	var intent := {"type": "debug", "op": op, "actor": actor if actor != "" else str(GameState.player_order[0])}
	intent.merge(extra, true)
	GameState.handle_intent(sender, intent)


## Sample arguments for every op (the ones the refusal test and the coverage check use).
static func _sample_args() -> Dictionary:
	var h1: String = GameState.player_order[1]
	return {
		"spawn": {"key": "goblin", "count": 2}, "heal": {}, "clear": {}, "doors": {},
		"new_delve": {"seed": 99, "world": "saltmill"}, "goto_level": {"level": 3}, "find_room": {"kind": "stairs"},
		"jump_biome": {"world": "hollow_hill", "biome": "barrows"},
		"arena": {}, "item": {"item": "a potion of healing"}, "door": {"door": 0, "feature": "lock"}, "stairs": {},
		"rebuild": {"target": h1, "class": "wizard"}, "weapon": {"target": h1, "weapon": "maul"}, "set_level": {"target": h1, "level": 4}, "set_hp": {"target": h1, "hp": 3},
		"set_xp": {"target": h1, "xp": 900}, "give": {"target": h1, "item": "a silver key"}, "take": {"target": h1, "index": 0}, "gold": {"target": h1, "cp": 1234},
		"down": {"target": h1}, "kill": {"target": h1}, "revive": {"target": h1}, "spells": {"target": h1}, "inspire": {"target": h1}, "god": {"on": true}, "free": {"on": true},
		"reveal": {"rooms": 2}, "teleport": {"room": 0}, "gm_event": {"kind": "player_action"}, "threat_next": {},
		"reveal_secret": {}, "remember": {"kind": "npc", "name": "Old Wenna", "note": "keeps the stair lamp"},
		"condition": {"target": h1, "id": "poisoned", "on": true},
		"spawn_item": {"target": h1, "key": "potion_of_healing", "n": 2},
	}


static func _test_refused(t: Node) -> void:
	GameState.debug_enabled = true
	_party(778, "hollow_hill")
	var friend: String = GameState.add_player("Friend", 2)
	var args := _sample_args()
	var bad: Array = []
	t.check(args.keys().size() == DebugOps.OPS.size() and args.keys().all(func(k): return DebugOps.OPS.has(k)), "dev: the tests have sample arguments for every op in DebugOps.OPS")
	for op in DebugOps.OPS:
		var before := GameState.state_hash()
		var ops_before: int = GameState._debug_ops
		_op(op, args[op], 2, friend)   # a friend's own hero, from the friend's peer
		if GameState.state_hash() != before and GameState._debug_ops == ops_before:
			pass
		if GameState._debug_ops != ops_before:
			bad.append("peer 2 ran " + op)
		# the recording keeps the refused input (inputs are recorded as they arrive), but nothing else moved
		var snap := GameState.state_hash()
		if snap != before:
			bad.append("peer 2 changed the state with " + op)
	t.check(bad.is_empty(), "dev: every op from a peer other than 1 is refused, the state unchanged %s" % str(bad))
	GameState.debug_enabled = false
	bad = []
	for op in DebugOps.OPS:
		var before := GameState.state_hash()
		_op(op, args[op])
		if GameState.state_hash() != before:
			bad.append(op)
	t.check(bad.is_empty(), "dev: with debug_enabled off every op is refused, the state unchanged %s" % str(bad))


## One dev session that runs every op, each checked; then its recording replays to the
## same state hash.
static func _test_every_op(t: Node) -> void:
	GameState.debug_enabled = true
	_party(4242, "hollow_hill")
	var gs := GameState
	var a: String = gs.player_order[0]
	var r: String = gs.player_order[1]   # the Rogue
	var c: String = gs.player_order[2]
	var tested := {}
	var check := func(op: String, ok: bool, what: String) -> void:
		tested[op] = true
		t.check(ok, "dev op %s: %s" % [op, what])
		t.check(t._invariant_error().is_empty(), "dev op %s keeps the invariants (%s)" % [op, t._invariant_error()])

	_op("arena")
	var hall: int = gs.dungeon.room_at(gs.players[a]["pos"])
	var arena_ok: bool = hall == 0 and gs.dungeon.rooms.size() >= 2 and gs.player_order.all(func(id): return gs.dungeon.room_at(gs.players[id]["pos"]) == 0)
	var next_room: int = 1
	check.call("arena", arena_ok and gs.monsters.values().all(func(m): return int(m["room"]) != next_room) and gs.mode == "explore", "a room next to the entrance, empty, the party in the entrance")

	_op("spawn", {"key": "goblin", "count": 2, "awake": false})
	var asleep := gs.monsters.values().filter(func(m): return m["key"] == "goblin" and not m["awake"]).size()
	tested["spawn"] = true
	t.check(asleep == 2 and gs.mode == "explore", "dev op spawn: asleep creatures don't start a fight")
	_op("spawn", {"key": "goblin", "count": 1})
	check.call("spawn", gs.mode == "combat" and gs._awake_ids.size() == 1, "an awake creature starts a fight")
	_op("god", {"on": true})
	var actor_hero: String = gs.current_actor() if gs.players.has(gs.current_actor()) else a
	var hp_before: int = gs.players[a]["hp"]
	gs._hero_takes(gs.players[a], 5)
	check.call("god", gs.dev.has("god") and int(gs.players[a]["hp"]) == hp_before, "heroes take no damage")
	_op("god", {"on": false})
	t.check(not gs.dev.has("god"), "dev op god: off again")
	_op("free", {"on": true})
	tested["free"] = true
	# walk the acting hero further than its Speed
	var acting := gs.current_actor()
	if gs.players.has(acting):
		var h: Dictionary = gs.players[acting]
		var speed := int(h["speed"])
		var moved := 0
		for i in speed + 3:
			var p0: Vector2i = h["pos"]
			for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
				gs.handle_intent(1, {"type": "move", "dir": d, "actor": acting})
				if h["pos"] != p0:
					moved += 1
					break
			if gs.current_actor() != acting:
				break
		t.check(moved > speed and gs.current_actor() == acting, "dev op free: a hero walks past its Speed and keeps its turn (%d of %d)" % [moved, speed])
	_op("free", {"on": false})
	_op("condition", {"target": r, "id": "poisoned", "on": true})
	var poisoned := Conditions.has(gs.players[r], "poisoned")
	_op("condition", {"creature": true, "id": "prone", "until": "rounds", "rounds": 2})
	var foe_prone := gs._sorted_awake_ids().any(func(mid): return Conditions.has(gs.monsters[mid], "prone"))
	_op("condition", {"target": r, "id": "poisoned", "on": false})
	check.call("condition", poisoned and foe_prone and not Conditions.has(gs.players[r], "poisoned"),
		"Poisoned on the Rogue and off again; the nearest awake creature knocked Prone")
	_op("clear", {}, 1, actor_hero if gs.players.has(actor_hero) else a)
	check.call("clear", gs.mode == "explore" and gs._awake_ids.is_empty(), "the awake ones gone, the fight over")
	_op("heal")
	check.call("heal", gs.player_order.all(func(id): return int(gs.players[id]["hp"]) == int(gs.players[id]["max_hp"])), "everyone at full HP")

	_op("item", {"item": "a potion of healing"})
	check.call("item", gs.items.any(func(it): return it["name"] == "a potion of healing" and gs.dungeon.room_at(it["pos"]) == 0), "a potion on the floor of the room")
	var pack: int = gs.players[r]["inventory"].size()
	_op("give", {"target": r, "item": "a silver key"})
	check.call("give", gs.players[r]["inventory"].size() == pack + 1 and str(Inventory.stacks(gs.players[r]).back().get("name", "")) == "a silver key", "into the Rogue's pack")
	_op("take", {"target": r, "index": pack})
	check.call("take", gs.players[r]["inventory"].size() == pack, "out of it again")
	# 0.11.0 T5: catalogue items and gold (ItemLookup over T1's catalogue and T2's Inventory)
	_op("spawn_item", {"target": r, "key": "potion_of_healing", "n": 2})
	var spawned_ok: bool = ItemLookup.count(gs.players[r], "potion_of_healing") >= 2 and gs.recent_events.back().get("type") == "item_gained"
	var floor_before: int = gs.items.size()
	_op("spawn_item", {"key": "longsword", "floor": true})
	check.call("spawn_item", spawned_ok and gs.items.size() == floor_before + 1 and str(gs.items.back().get("key", "")) == "longsword",
		"two potions into the Rogue's pack, a longsword on the floor")
	_op("spawn_item", {"target": r, "key": "no_such_thing"})
	t.check(gs.log_entries.back()["text"].contains("no item"), "dev op spawn_item: an unknown key is refused with a line")
	var purse := Inventory.gold(gs.players[r])
	_op("gold", {"target": r, "cp": 1250})
	check.call("gold", Inventory.gold(gs.players[r]) == purse + 1250, "12.5 gp into the Rogue's purse")
	_op("gold", {"target": r, "cp": -999999})
	check.call("gold", Inventory.gold(gs.players[r]) == 0, "never below 0")

	_op("door", {"door": 0, "feature": "trap", "trap": "hidden_pit"})
	var doors: Array = gs._room_doors(0, false)
	var rec: Dictionary = gs.dungeon.doors[doors[0]] if not doors.is_empty() else {}
	tested["door"] = true
	t.check(rec.get("trap", "") == "hidden_pit" and rec.get("trap_found", false), "dev op door: a found trap on the first door of the room")
	_op("door", {"door": 0, "feature": "plain"})
	_op("door", {"door": 0, "feature": "lock"})
	rec = gs.dungeon.doors[doors[0]] if not doors.is_empty() else {}
	check.call("door", rec.get("lock", false) and str(rec.get("trap", "")) == "" and gs.dungeon.get_tile(doors[0]) == DungeonGenerator.Tile.DOOR_LOCKED, "a lock on it (the tile shows it)")
	_op("door", {"door": 0, "feature": "plain"})

	_op("set_level", {"target": c, "level": 4})
	var cl: Dictionary = gs.players[c]
	check.call("set_level", int(cl["level"]) == 4 and int(cl["xp"]) >= Character.xp_for_level(4) and int(cl["max_hp"]) > 10 and int(cl["hit_dice"]) == 4, "the Cleric at level 4 (HP, Hit Point Dice, XP)")
	var lvl4_hp: int = cl["max_hp"]
	_op("set_level", {"target": c, "level": 1})
	t.check(int(cl["level"]) == 1 and int(cl["max_hp"]) < lvl4_hp and int(cl["xp"]) == 0, "dev op set_level: back down to level 1")
	_op("set_xp", {"target": c, "xp": 900})
	check.call("set_xp", int(cl["xp"]) == 900 and int(cl["level"]) == 3, "900 XP out of a fight: level 3")
	var rogue_lvl: int = gs.players[r]["level"]
	_op("rebuild", {"target": r, "class": "wizard", "species": "elf"})
	var rw: Dictionary = gs.players[r]
	check.call("rebuild", rw["class_id"] == "wizard" and rw["species"] == "elf" and int(rw["level"]) == rogue_lvl and rw["name"] == "Rogue" and rw["id"] == r, "the Rogue becomes an elf Wizard, same name and level")
	_op("rebuild", {"target": r, "class": "rogue", "species": "halfling"})
	var fighter: String = gs.player_order[0]
	_op("weapon", {"target": fighter, "weapon": "maul"})
	var fm: Dictionary = gs.players[fighter]
	check.call("weapon", fm["weapon"] == "maul" and Character.mastery_of(fm, "maul") == "topple" and str(fm["damage"]).begins_with("2d6"), "the Fighter swings a maul: Topple")
	_op("weapon", {"target": fighter, "weapon": "longbow"})
	t.check(fm["weapon"] == "maul", "dev op weapon: a ranged weapon is refused")
	_op("rebuild", {"target": fighter, "style": "archery"})
	t.check(Character.style_of("fighter", gs.players[fighter]) == "archery", "dev op rebuild: a Fighting Style")
	_op("rebuild", {"target": c, "order": "protector"})
	t.check(Character.order_of("cleric", gs.players[c]) == "protector" and int(gs.players[c]["ac"]) == 18, "dev op rebuild: a Divine Order (Protector: AC 18)")

	_op("set_hp", {"target": r, "hp": 3})
	check.call("set_hp", int(gs.players[r]["hp"]) == 3, "3 HP")
	_op("down", {"target": r})
	check.call("down", int(gs.players[r]["hp"]) == 0 and gs.is_dying(gs.players[r]), "down and dying")
	_op("revive", {"target": r})
	check.call("revive", int(gs.players[r]["hp"]) == int(gs.players[r]["max_hp"]) and not gs.players[r].get("dead", false), "back up at full HP")
	var caster := ""
	for id in gs.player_order:
		if Spellcasting.is_caster(gs.players[id]):
			caster = id
			break
	var ch: Dictionary = gs.players[caster]
	ch["slots"][0] = 0
	ch["long_rest_level"] = gs.dungeon_level
	ch["can_prepare"] = false
	_op("spells", {"target": caster})
	check.call("spells", int(ch["slots"][0]) == Spellcasting.slots_max(ch)[0] and not ch.has("long_rest_level") and ch["can_prepare"], "slots full, a long rest and a new choice of spells free")
	_op("kill", {"target": r})
	check.call("kill", gs.players[r].get("dead", false) and int(gs.players[r]["hp"]) == 0, "dead")
	_op("revive", {"target": r})
	_op("inspire", {"target": r})
	var inspired_ok: bool = Inspiration.armed(gs.players[r])
	_op("inspire", {"target": r, "on": false})
	check.call("inspire", inspired_ok and not gs.players[r].has("inspiration") and not gs.players[r].has("inspiration_armed"), "Heroic Inspiration given, armed, then taken")

	_op("reveal", {"rooms": 2})
	var near := DebugOps._rooms_within(0, 2)
	check.call("reveal", gs.dungeon.rooms.size() > 2 and gs.dungeon.doors.keys().all(func(p): return not near.has(int(gs.dungeon.doors[p]["room"])) or int(near[int(gs.dungeon.doors[p]["room"])]) >= 2), "no unexplored door left in the rooms within 1 doorway")
	var far: int = gs.dungeon.rooms.size() - 1
	_op("teleport", {"room": far, "target": c})
	tested["teleport"] = true
	t.check(gs.dungeon.room_at(gs.players[c]["pos"]) == far, "dev op teleport: one hero to a room")
	_op("clear")
	_op("teleport", {"room": 0})
	check.call("teleport", gs.mode == "combat" or gs.player_order.all(func(id): return gs.dungeon.room_at(gs.players[id]["pos"]) == 0), "the party to a room")
	_op("clear")

	var kind: String = GameData.dungeon.room_kinds[3]
	_op("find_room", {"kind": kind})
	var where: int = gs.dungeon.room_at(gs.players[a]["pos"])
	check.call("find_room", where >= 0 and str(gs.dungeon.rooms[where]["kind"]) == kind, "a %s found and the party in it" % kind)
	_op("clear")
	_op("stairs")
	tested["stairs"] = true
	t.check(gs.dungeon.stairs != DungeonGenerator.NO_STAIRS, "dev op stairs: stairs on this level")
	check.call("stairs", gs.dungeon.get_tile(gs.dungeon.stairs) == DungeonGenerator.Tile.STAIRS_DOWN, "the tile shows them")

	_op("goto_level", {"level": 3})
	check.call("goto_level", gs.dungeon_level == 2 and gs.dungeon.level == 2 and gs.monsters.is_empty() and gs.mode == "explore", "level 3 of the deep")
	_op("jump_biome", {"world": "hollow_hill", "biome": "barrows"})   # 0.12.0 T1: this delve's own level 2
	check.call("jump_biome", gs.dungeon_level == 1 and gs.dungeon.biome() == "barrows" and str(gs.dungeon.rooms[0]["region"]) == "barrows"
		and gs.recent_events.any(func(e): return e["type"] == "biome_changed" and e["to"] == "barrows"), "to the barrows (level 2), the rooms' region barrows, biome_changed told")

	var threat_before: int = gs.threat
	_op("threat_next")
	@warning_ignore("integer_division")
	var every: int = maxi(1, GameData.balance.threat_max / gs.world().portents.size())
	check.call("threat_next", gs.portent_pending >= 0 and gs.threat > threat_before and gs.threat % every == 0, "the clock on its next portent step, the portent waiting for the GM")
	var known: int = gs.secrets_known.size()
	var inputs_before: int = gs.recording["inputs"].size()
	_op("reveal_secret")
	check.call("reveal_secret", gs.secrets_known.size() == known + 1 and gs.recording["inputs"].size() == inputs_before + 1, "one secret more, recorded once (the debug intent, not a second GM input)")
	var mem: int = gs.memory.size()
	_op("remember", {"kind": "npc", "name": "Old Wenna", "note": "keeps the stair lamp"})
	check.call("remember", gs.memory.size() == mem + 1 and gs.memory.back()["name"] == "Old Wenna", "a person in the world memory")
	var heard: Array = []
	var listen := func(ev: Dictionary) -> void: heard.append(ev)
	gs.gm_event.connect(listen)
	for k in DebugOps.GM_SAMPLES:
		_op("gm_event", {"kind": k})
	gs.gm_event.disconnect(listen)
	check.call("gm_event", heard.size() == DebugOps.GM_SAMPLES.size() and heard.all(func(e): return str(e["text"]) != ""), "every sample GM event reaches the game master, each with its words")
	_op("doors")
	tested["doors"] = true
	var final := gs.state_hash()
	var recd := gs.recording.duplicate(true)
	recd["final_hash"] = final
	GameState.debug_enabled = false
	var rp := Replay.run(recd)
	t.check(rp["error"] == "" and rp["matches"], "dev: a replay of the whole dev session reproduces its state hash (%s)" % rp["error"])
	GameState.debug_enabled = true
	_op("new_delve", {"seed": 99, "world": "saltmill"})
	tested["new_delve"] = true
	var missing: Array = DebugOps.OPS.keys().filter(func(k): return not tested.has(k))
	t.check(missing.is_empty(), "dev: every op in DebugOps.OPS is tested %s" % str(missing))


## A new delve keeps the party's classes and levels on the new seed and world; its own
## recording (starting at "new") replays, levels and switches included.
static func _test_new_delve_replays(t: Node) -> void:
	GameState.debug_enabled = true
	_party(31, "")
	var gs := GameState
	_op("set_level", {"target": gs.player_order[2], "level": 5})
	_op("god", {"on": true})
	_op("new_delve", {"seed": 4321, "world": "merehall"})
	t.check(gs.world_seed == 4321 and gs.setting_id == "merehall" and gs.player_order.size() == 4, "dev op new_delve: the seed and world asked for, the same four heroes")
	var classes: Array = gs.player_order.map(func(id): return gs.players[id]["class_id"])
	t.check(classes == CLASSES and int(gs.players[gs.player_order[2]]["level"]) == 5 and gs.dev.has("god"), "dev op new_delve: classes, the Cleric's level 5 and god mode carried over")
	t.check(gs.recording["start"]["kind"] == "new" and int(gs.recording["start"]["seed"]) == 4321 and gs.recording["start"]["debug"], "dev op new_delve: the recording starts again at the new delve")
	_op("find_room", {"kind": "stairs"})
	var final := gs.state_hash()
	var recd := gs.recording.duplicate(true)
	recd["final_hash"] = final
	var rp := Replay.run(recd)
	t.check(rp["matches"], "dev op new_delve: its replay reproduces (levels and god mode are recorded inputs)")
	gs.debug_enabled = true
	_op("new_delve", {"seed": 0, "world": "classic"})
	var s1: int = gs.world_seed
	t.check(s1 > 0 and gs.setting_id == "", "dev op new_delve: seed 0 picks one from the game (deterministic), classic for 'classic'")


## Jumps (goto_level, find_room, reveal, teleport, arena) keep the map rebuildable from the
## seed and the doors: a save made after them loads with the same state hash.
static func _test_jumps_keep_saves(t: Node) -> void:
	GameState.debug_enabled = true
	_party(9001, "spindlefell")
	var gs := GameState
	_op("arena")
	_op("goto_level", {"level": 2})
	_op("find_room", {"kind": "library"})
	_op("clear")
	_op("reveal", {"rooms": 2})
	_op("clear")
	_op("teleport", {"room": 1})
	_op("clear")
	_op("door", {"door": 0, "feature": "trap", "trap": "spiked_pit"})
	_op("god", {"on": true})
	var save := gs.to_save()
	var h := gs.state_hash()
	var err := gs.load_save(save.duplicate(true))
	t.check(err == "", "dev: a save after the jumps loads (the map rebuilds from the seed, level and doors) %s" % err)
	t.check(gs.state_hash() == h, "dev: the loaded save has the same state hash, god mode included")
	t.check(gs.dev.has("god"), "dev: god mode is saved")


## After a wipe the dev ops still work (revive, new delve), while the old ones stay refused.
static func _test_after_a_wipe(t: Node) -> void:
	GameState.debug_enabled = true
	_party(55)
	var gs := GameState
	for id in gs.player_order:
		_op("down", {"target": id})
	t.check(gs.game_over, "dev: every hero down is a wipe")
	var before := gs.state_hash()
	_op("heal")
	t.check(gs.state_hash() == before, "dev: after a wipe the old debug commands stay refused (older replays reproduce)")
	_op("revive", {"target": gs.player_order[1]})
	t.check(not gs.game_over and int(gs.players[gs.player_order[1]]["hp"]) > 0, "dev op revive works after a wipe and ends it")


## The four commands that existed before DebugOps behave exactly as they did: the same
## log lines, in the same order, for the same inputs (so older replays reproduce).
static func _test_old_debug_ops_unchanged(t: Node) -> void:
	GameState.debug_enabled = true
	GameState.new_game(321, ["Dev", "Two"], 1)
	var gs := GameState
	var hid: String = gs.player_order[0]
	gs.handle_intent(1, {"type": "debug", "op": "spawn", "key": "hobgoblin_warrior", "count": 2, "actor": hid})
	gs.handle_intent(1, {"type": "debug", "op": "clear", "actor": gs.current_actor() if gs.players.has(gs.current_actor()) else hid})
	var texts: Array = gs.log_entries.map(func(e): return e["text"]).filter(func(x): return str(x).begins_with("[debug]") or str(x) == "The fight is over.")
	t.check(texts.size() >= 3 and texts[0] == "[debug] spawned 2 hobgoblin_warrior" and texts[1] == "[debug] removed 2 awake monsters" and texts[2] == "The fight is over.",
		"dev: /spawn and /clear log as before, in the same order %s" % str(texts))


# --- the gallery -------------------------------------------------------------------------

## The event types in docs/EVENTS.md's table ("| `type` | fields | when |"), "a / b" rows split.
static func events_md_types() -> Array:
	var text := ReadyTests._repo_file("docs/EVENTS.md")
	var out: Array = []
	var in_table := false
	for line in text.split("\n"):
		if line.begins_with("## Event types"):
			in_table = true
			continue
		if in_table and line.begins_with("## "):
			break
		if not in_table or not line.begins_with("| `"):
			continue
		var cell := line.split("|")[1]
		var parts := cell.split("`")
		for i in range(1, parts.size(), 2):
			out.append(parts[i])
	return out


static func _test_gallery_covers_events(t: Node) -> void:
	var types := events_md_types()
	t.check(types.size() > 50 and "door_open" in types and "lock_picked" in types and "party_fallen" in types, "dev gallery: EVENTS.md lists %d event types" % types.size())
	var samples := DevGallery.event_samples()
	var missing: Array = types.filter(func(ty): return not samples.any(func(s): return s["event"]["type"] == ty))
	t.check(missing.is_empty(), "dev gallery: a sample for every event type in EVENTS.md %s" % str(missing))
	var extra: Array = samples.filter(func(s): return not s["event"]["type"] in types).map(func(s): return s["event"]["type"])
	t.check(extra.is_empty(), "dev gallery: no sample for an event type EVENTS.md doesn't list %s" % str(extra))
	var named := ["natural 20", "natural 1", "Advantage", "Sacred Flame", "level up"]
	for n in named:
		t.check(samples.any(func(s): return n.to_lower() in str(s["name"]).to_lower()), "dev gallery: the effect '%s' has its own sample" % n)
	# every sample plays through a Presenter without an error and shows something
	var pr := Presenter.new()
	var quiet: Array = []
	for s in samples:
		pr.clear()
		for ev in DevGallery.stage_events(s):
			pr.push(ev)
		var played := [0]
		var count := func(_e): played[0] += 1
		pr.played.connect(count)
		for i in 200:
			pr.advance(0.05, func(): return DevGallery.stage_truth())
		pr.played.disconnect(count)
		if played[0] == 0:
			quiet.append(s["name"])
	t.check(quiet.is_empty(), "dev gallery: every sample plays through the Presenter %s" % str(quiet))


static func _test_gallery_covers_sounds(t: Node) -> void:
	var names := DevGallery.sound_names()
	# every name the mapping can ask for, from every sample event, by a hero and by a creature
	var asked := {}
	for s in DevGallery.event_samples():
		for ev in DevGallery.stage_events(s):
			for by_hero in [true, false]:
				for n in AudioDirector.sound_for(ev, by_hero):
					asked[n] = true
			for n in AudioDirector.roll_sound_for(ev) + AudioDirector.launch_sound_for(ev):
				asked[n] = true
	var missing: Array = asked.keys().filter(func(n): return not "sfx/" + n in names)
	t.check(missing.is_empty(), "dev gallery: the sound list has every name AudioDirector.sound_for() asks for %s" % str(missing.slice(0, 8)))
	var files := DirAccess.get_files_at("res://audio/sfx")
	var unlisted: Array = []
	for f in files:
		if f.ends_with(".import"):
			continue
		var stem := "sfx/" + f.get_basename()
		var base := stem
		var parts := stem.rsplit("_", true, 1)
		if parts.size() == 2 and parts[1].is_valid_int():
			base = parts[0]   # a variant: step_2
		if not stem in names and not base in names:
			unlisted.append(stem)
	t.check(unlisted.is_empty(), "dev gallery: every sound file in game/audio/sfx is in the sound list %s" % str(unlisted))
	for n in ["sfx/gm_speak", "music/explore", "music/combat", "music/defeat", "ambience/entrance_hall"]:
		t.check(n in names, "dev gallery: the sound list has %s" % n)
	for id in GameData.settings:
		t.check(("music/%s/explore" % id) in names, "dev gallery: the sound list has %s's own explore music" % id)
	# CONTENT_PLAN's audio contract names: each one is in the list
	var plan := ReadyTests._repo_file("docs/CONTENT_PLAN.md")
	var start := plan.find("| Event name | When |")
	var contract: Array = []
	if start >= 0:
		for line in plan.substr(start).split("\n").slice(2):
			if not line.begins_with("|"):
				break
			var parts := line.split("|")[1].split("`")
			for i in range(1, parts.size(), 2):
				if not "<" in parts[i]:
					contract.append(parts[i])
	var gone: Array = contract.filter(func(n): return not "sfx/" + n in names)
	t.check(contract.size() > 20 and gone.is_empty(), "dev gallery: every sound in CONTENT_PLAN's audio contract is in the list %s" % str(gone))


static func _test_asset_status(t: Node) -> void:
	var st := DevGallery.asset_status("res://audio/", "sfx/step")
	t.check(st["status"] in ["generated", "standin", "owner", "mixed"] and st["file"] != "", "dev gallery: step has a file and a status (%s)" % st["status"])
	t.check(DevGallery.asset_status("res://audio/", "sfx/no_such_sound_ever")["status"] == "missing", "dev gallery: a sound with no file is 'missing'")
	t.check(DevGallery.asset_status("res://art/", "tiles/floor")["file"] != "", "dev gallery: art has files too")
	# sounds: the gallery says what the sound manifest says, for every name and variant
	var m := SoundManifest.open()
	var differ: Array = []
	for n in DevGallery.sound_names():
		if not str(n).begins_with("sfx/"):
			continue
		var g := DevGallery.asset_status("res://audio/", n)
		var s := m.sound(str(n).trim_prefix("sfx/"))
		if g["status"] != s["status"] or g["files"].size() != s["files"].size():
			differ.append(n)
	t.check(differ.is_empty(), "dev gallery: every sound's status and variants come from the sound manifest %s" % str(differ.slice(0, 6)))
	t.check(st["files"].size() == m.sound("step")["files"].size() and st["files"].size() >= 2, "dev gallery: step lists its variants (%d)" % st["files"].size())
	# every name AudioDirector knows is in the gallery's list
	var names := DevGallery.sound_names()
	var absent: Array = AudioDirector.sound_names().filter(func(n): return not "sfx/" + n in names)
	t.check(absent.is_empty(), "dev gallery: the sound list has every name in AudioDirector.sound_names() %s" % str(absent))
	# pictures: data/dev/generated.json (scripts/list-generated.py) lists art only; sounds are in the manifest
	var gen := DevGallery.generated_hashes()
	t.check(gen.size() > 30, "dev gallery: the list of generated pictures is read (%d files)" % gen.size())
	t.check(gen.keys().all(func(k): return str(k).begins_with("art/")), "dev gallery: generated.json lists pictures only (sounds: audio/STANDINS.json)")
	t.check(DevGallery.asset_status("res://art/", "tiles/floor")["status"] == "generated" or not gen.has("art/tiles/floor.png"), "dev gallery: an untouched generated picture says 'generated'")


static func _test_dev_args(t: Node) -> void:
	var a := DevMode.parse_args(PackedStringArray(["--dev", "--dev-level=3", "--world=saltmill", "--seed=17"]))
	t.check(a["dev"] and a["level"] == 3 and a["world"] == "saltmill" and a["seed"] == 17, "dev: --dev --dev-level=3 --world=saltmill --seed=17")
	var b := DevMode.parse_args(PackedStringArray(["--dev", "--dev-level=9", "--world=nowhere"]))
	t.check(b["level"] == GameData.levels.max_level and b["world"] == "random", "dev: a level past the top is clamped, an unknown world is Random")
	t.check(not DevMode.parse_args(PackedStringArray(["--play"]))["dev"], "dev: no --dev, no dev mode")
	var line := DevMode.probe_line(true)
	t.check(line.begins_with("DEV=on tabs=") and "Jump" in line and "Gallery" in line and "Record" in line, "dev: a debug build's probe says DEV=on and the tabs (%s)" % line)
	t.check(DevMode.probe_line(false) == "DEV=off", "dev: a release build's probe says DEV=off")
	var choices := DevMode.party_choices()
	t.check(choices.map(func(c): return c["class"]) == CLASSES, "dev: the dev party is the four classes")


# --- the panel ---------------------------------------------------------------------------

## The panel at every window size and UI scale: inside the window, every tab's controls
## inside the panel's width, nothing in a tab wider than the panel.
static func _test_panel_layout(t: Node) -> void:
	var sizes := [Vector2(1280, 720), Vector2(1280, 800), Vector2(1920, 1080), Vector2(1706, 720)]
	var bad: Array = []
	for size in sizes:
		for scale in [0.75, 1.0, 1.5, 2.0]:
			var panel := DevPanel.new()
			var frame: Control = t._ui_frame(panel, size, scale)
			panel.open()
			for tab in panel.tab_count():
				panel.show_tab(tab)
				await t._settle()
				var area := Rect2(Vector2.ZERO, size)
				var box := panel.window_rect()
				if not t._inside(box, area):
					bad.append("panel %s off screen at %s x%.2f" % [box, size, scale])
				for c in panel.visible_controls():
					var r: Rect2 = c.get_global_rect()
					if r.size.x > box.size.x + 1.0 or r.position.x < box.position.x - 1.0 or r.end.x > box.end.x + 1.0:
						bad.append("%s '%s' outside the panel on tab %d at %s x%.2f" % [c.get_class(), str(c.get("text")).left(20), tab, size, scale])
			frame.queue_free()
	t.check(bad.is_empty(), "dev panel: fits at every window size and UI scale 0.75-2.0 %s" % str(bad.slice(0, 5)))


## Keyboard and pad alone: open it, step through the tabs with the shoulder buttons or
## Page Up / Down, move focus with the d-pad, close it with B.
static func _test_panel_keys_and_pad(t: Node) -> void:
	var panel := DevPanel.new()
	var frame: Control = t._ui_frame(panel, Vector2(1280, 720), 1.0)
	panel.open()
	await t._settle()
	t.check(panel.visible and t.get_viewport().gui_get_focus_owner() != null and panel.is_ancestor_of(t.get_viewport().gui_get_focus_owner()), "dev panel: opening it focuses one of its controls")
	var first: int = panel.current_tab()
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_RIGHT_SHOULDER
	pad.pressed = true
	t.get_viewport().push_input(pad)
	await t._settle()
	t.check(panel.current_tab() == (first + 1) % panel.tab_count(), "dev panel: the pad's right shoulder goes to the next tab")
	var key := InputEventKey.new()
	key.keycode = KEY_PAGEUP
	key.pressed = true
	t.get_viewport().push_input(key)
	await t._settle()
	t.check(panel.current_tab() == first, "dev panel: Page Up goes back a tab")
	var f0 := t.get_viewport().gui_get_focus_owner()
	var down := InputEventJoypadButton.new()
	down.button_index = JOY_BUTTON_DPAD_DOWN
	down.pressed = true
	t.get_viewport().push_input(down)
	await t._settle()
	t.check(t.get_viewport().gui_get_focus_owner() != f0 and panel.is_ancestor_of(t.get_viewport().gui_get_focus_owner()), "dev panel: the d-pad moves the focus inside the panel")
	var back := InputEventJoypadButton.new()
	back.button_index = JOY_BUTTON_B
	back.pressed = true
	t.get_viewport().push_input(back)
	await t._settle()
	t.check(not panel.visible, "dev panel: B closes it")
	frame.queue_free()


## The real main scene: --dev's sandbox (four classes at a level, the arena), the panel's
## buttons through real intents, the gallery playing on the map, a screen opened and closed,
## autoplay (the smoke bot through key presses) and the balance bot in the background.
static func _test_sandbox_and_bots(t: Node) -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	await t._settle()
	var dm: DevMode = main.dev_mode
	t.check(dm != null and dm.panel != null, "dev: main.gd adds the dev mode in a debug build")
	dm.start_sandbox({"dev": true, "level": 2, "world": "saltmill", "seed": 606})
	await t._settle()
	var gs := GameState
	t.check(main.in_game and gs.world_seed == 606 and gs.setting_id == "saltmill" and gs.player_order.size() == 4, "dev sandbox: a game on the seed and world asked for, four heroes")
	t.check(gs.player_order.map(func(id): return gs.players[id]["class_id"]) == CLASSES and gs.player_order.all(func(id): return int(gs.players[id]["level"]) == 2), "dev sandbox: the four classes at level 2")
	t.check(gs.player_order.all(func(id): return gs.dungeon.room_at(gs.players[id]["pos"]) == 0) and gs.dungeon.rooms.size() >= 2, "dev sandbox: the party in the entrance, the arena opened next to it")
	t.check(dm.panel.visible and gs.debug_enabled, "dev sandbox: the panel is open, debug commands on")
	# a button press is a recorded debug intent
	var n0: int = gs.recording["inputs"].size()
	dm.panel.show_tab(DevPanel.TABS.find("Spawn"))
	dm.panel.count_spin.value = 2
	dm.panel.creature_pick.select(GameData.monsters.keys().find("zombie"))
	await t._settle()
	for b in dm.panel.visible_controls():
		if b is Button and b.text == "Spawn":
			b.pressed.emit()
	var last: Array = gs.recording["inputs"].back()
	t.check(gs.recording["inputs"].size() == n0 + 1 and last[0] == "intent" and last[2]["op"] == "spawn" and last[2]["key"] == "zombie", "dev panel: Spawn sends one recorded debug intent")
	t.check(gs.monsters.values().filter(func(m): return m["key"] == "zombie").size() == 2 and gs.mode == "combat", "dev panel: two zombies, awake, a fight")
	dm.panel.send("clear")
	# the gallery plays on the map, the rules untouched (once the game master has answered)
	var idle := func() -> void:
		var stop := Time.get_ticks_msec() + 10000
		while (main.gm.busy or not main.gm.queue.is_empty()) and Time.get_ticks_msec() < stop:
			await t.get_tree().process_frame
		await t._settle()
	await idle.call()
	var h := gs.state_hash()
	dm.play_sample(DevGallery.event_samples()[26])
	for i in 30:
		await t.get_tree().process_frame
	t.check(gs.state_hash() == h, "dev gallery: playing an effect leaves the rules untouched")
	dm.play_sound("sfx/door_open")
	dm.play_sound("music/combat")
	dm.play_sound("")
	t.check(gs.state_hash() == h, "dev gallery: playing sounds leaves the rules untouched")
	# a screen, then F10 brings the panel back
	dm.open_screen("settings")
	await t._settle()
	t.check(main.settings_screen.visible and not dm.panel.visible, "dev gallery: a screen opens over the game")
	dm.toggle()
	await t._settle()
	t.check(not main.settings_screen.visible and not main.pause_menu.visible and dm.panel.visible, "dev gallery: F10 closes the screen and the panel comes back")
	# autoplay: the smoke bot through key presses, while the panel is shut
	dm.panel.close()
	t.get_viewport().gui_release_focus()
	dm.panel.speed = 8
	dm.panel.autoplay = true
	var before: int = gs.recording["inputs"].size()
	for i in 90:
		await t.get_tree().process_frame
	var moves: int = gs.recording["inputs"].slice(before).filter(func(op): return op[0] == "intent" and op[2].get("type") != "debug").size()
	t.check(moves >= 5, "dev bots: autoplay plays the game through real inputs (%d in 90 frames)" % moves)
	t.check(is_equal_approx(main.map_view.presenter.time_scale, 8.0), "dev bots: autoplay x8 plays the animation 8 times as fast")
	dm.panel.autoplay = false
	await t._settle()
	t.check(is_equal_approx(main.map_view.presenter.time_scale, 1.0), "dev bots: autoplay off, the animation at its own speed again")
	# the balance bot, in a second process
	dm.panel.playtest_seeds.value = 1
	dm.panel.playtest_sizes.select(1)   # parties of 2
	dm.panel.run_playtest()
	var until := Time.get_ticks_msec() + 90000
	while dm.panel.playtest_button.disabled and Time.get_ticks_msec() < until:
		await t.get_tree().process_frame
	t.check("PLAYTEST bot=" in dm.panel.playtest_out.text and "exit 0" in dm.panel.playtest_out.text, "dev bots: the balance bot runs in the background and shows its table (%s)" % dm.panel.playtest_out.text.left(120))
	# Record
	dm.panel.send("heal")
	dm.panel.open()
	dm.panel.show_tab(DevPanel.TABS.find("Record"))
	dm.panel._update_hash()
	await t._settle()
	t.check(dm.panel.inputs_out.text.count("\n") >= 5 and "debug heal" in dm.panel.inputs_out.text, "dev record: the last inputs, debug ops named")
	t.check(gs.state_hash().left(32) in dm.panel.hash_label.text, "dev record: the state hash")
	main.queue_free()
	await t._settle()
