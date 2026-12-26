class_name DoorTests
extends RefCounted
## Tests for doors and levels (roadmap M4; docs/MAP_GENERATION.md#doors): door kinds rolled
## at generation and their odds by depth, the map's invariants with them (a plain way on
## always left, hidden doors are wall), picking and forcing locks (SRD 5.2.1 Thieves' Tools
## and Strength (Athletics), DC 15), noise that wakes creatures, traps that go off, are
## found (passive Perception, search) and disarmed, secret doors, the search intent, stairs
## and the next level, the GM's secure_door and hint_secret, snapshots that keep hidden
## things from peers, saves (format 9, and v1 saves migrated with plain doors), replays,
## worlds' door lines and the presentation hooks. Run from test_main.gd: DoorTests.run(self).


static func run(t: Node) -> void:
	_test_door_data(t)
	_test_generation(t)
	_test_odds_by_depth(t)
	_test_map_invariants(t)
	_test_lock_options(t)
	_test_locks(t)
	_test_noise(t)
	_test_traps(t)
	_test_disarm_needle(t)
	_test_secret_doors(t)
	_test_search_rules(t)
	_test_stairs_and_levels(t)
	_test_gm_door_actions(t)
	_test_snapshot_hides(t)
	_test_door_saves(t)
	_test_v1_save_migration(t)
	_test_door_replay(t)
	_test_world_door_lines(t)
	_test_door_presentation(t)


# --- helpers ------------------------------------------------------------------------

## A fresh one-hero game (choice: {class, species, background}) and a start-room door
## the hero stands next to, inside the room: [hero id, door pos, dir into the door].
static func _at_door(seed_value: int, choice: Dictionary = {}) -> Array:
	GameState.new_game(seed_value, ["Ann"], 1, [choice])
	var id: String = GameState.player_order[0]
	var keys: Array = GameState.dungeon.doors.keys()
	keys.sort()
	var p: Vector2i = keys[0]
	var d: Vector2i = GameState.dungeon.doors[p]["dir"]
	GameState.players[id]["pos"] = p - d
	return [id, p, d]


## Makes the next straight d20 the dice roll show `n` (searching seeds; tests only).
static func _next_d20(n: int) -> void:
	var rng: RandomNumberGenerator = GameState.dice.rng
	for s in range(1, 100000):
		rng.seed = s
		var st := rng.state
		if rng.randi_range(1, 20) == n:
			rng.state = st
			return


static func _events_of(type: String, since: int) -> Array:
	return GameState.recent_events.filter(func(e): return e["type"] == type and int(e["seq"]) > since)


# --- data and generation --------------------------------------------------------------

static func _test_door_data(t: Node) -> void:
	var dr := GameData.dungeon
	t.check(dr.generator_version == 3, "generator v3: door kinds, stairs and levels (v2), biomes (v3, 0.12.0)")
	t.check(dr.lock_dc == 15 and dr.force_dc == 15 and dr.secret_dc == 15, "lock, force and secret DCs are the SRD's Medium 15")
	t.check(GameData.thieves_tools.pick_lock_dc == 15 and GameData.thieves_tools.disarm_dc == 15 and GameData.thieves_tools.ability == "dex",
		"Thieves' Tools: Dexterity, pick a lock DC 15, disarm a trap DC 15 (SRD 5.2.1 Equipment)")
	t.check(dr.door_band(0)["locked"] == 0.0 and dr.door_band(0)["secret"] == 0.0, "the first depth band has only plain doors")
	t.check(dr.door_band(5)["from_depth"] == 4 and dr.door_band(100)["from_depth"] == 8, "door odds come from the band the depth falls in")
	for id in GameData.traps:
		var tr: GameData.TrapSpec = GameData.traps[id]
		t.check(Dice.parse(tr.damage).size() > 0 and tr.detect_dc > 0 and tr.min_depth >= 1, "trap %s has damage, a detect DC and a min depth" % id)
	var needle := GameData.trap("poisoned_needle")
	t.check(needle.on_lock and needle.save == "con" and needle.save_dc == 11 and needle.damage == "1d10" and needle.detect_dc == 15
		and needle.disarm_skill == "sleight_of_hand" and needle.disarm_dc == 15 and needle.disarm_fail_triggers,
		"Poisoned Needle as the SRD: DC 11 Con, 1d10 poison, DC 15 Perception, DC 15 Sleight of Hand to disarm")
	t.check(needle.at_level(1)["damage"] == "1d10" and needle.at_level(5)["damage"] == "2d10" and needle.at_level(5)["dc"] == 13
		and needle.at_level(17)["damage"] == "10d10", "trap damage and DCs scale by the SRD's level tiers")
	t.check(GameData.trap("hidden_pit").detect_skill == "investigation" and GameData.trap("hidden_pit").save == "",
		"pits are found with Investigation and have no save")
	t.check(GameData.trap("poisoned_darts").count == "1d3" and GameData.traps_at(1).has("hidden_pit") and not GameData.traps_at(1).has("spiked_pit"),
		"darts fire 1d3 times; deadly traps wait for deeper rooms")
	t.check(Dice.parse("1d3").size() > 0, "a d3 rolls (Poisoned Darts)")


static func _test_generation(t: Node) -> void:
	var a := _grow(77, 60)
	var b := _grow(77, 60)
	t.check(a.map_hash() == b.map_hash() and var_to_str(a.doors) == var_to_str(b.doors), "same seed and doors: the same map and door kinds")
	var kinds := {}
	for s in range(1, 30):
		var g := _grow(s, 40)
		for p in g.doors:
			var rec: Dictionary = g.doors[p]
			if rec.get("lock", false):
				kinds["lock"] = true
			if str(rec.get("trap", "")) != "":
				kinds["trap"] = true
			if rec.get("secret", false):
				kinds["secret"] = true
			if rec.get("secret", false) and not kinds.has("_s"):
				t.check(g.get_tile(p) == DungeonGenerator.Tile.WALL, "a hidden secret door is wall on the map")
				kinds["_s"] = true
	t.check(kinds.has("lock") and kinds.has("trap") and kinds.has("secret"), "locked, trapped and secret doors all turn up (%s)" % str(kinds.keys()))
	var legacy := DungeonGenerator.new(77)
	legacy.legacy_openings = 1000000
	legacy.create_start_room()
	var plain := true
	for i in 60:
		if legacy.doors.is_empty():
			break
		var keys: Array = legacy.doors.keys()
		keys.sort()
		legacy.open_door(keys[i % keys.size()])
		for p in legacy.doors:
			plain = plain and legacy.doors[p].keys().size() == 2
	t.check(plain and legacy.stairs == DungeonGenerator.NO_STAIRS, "legacy openings (v1 saves) build only plain doors and no stairs")
	var deeper := DungeonGenerator.new(77, 1)
	var start := deeper.create_start_room()
	t.check(int(start["depth"]) == GameData.dungeon.depth_per_level and start["kind"] == GameData.dungeon.landing_kind,
		"level 2's start room is a landing at depth %d" % GameData.dungeon.depth_per_level)
	var deeper2 := DungeonGenerator.new(77, 1)
	deeper2.create_start_room()
	var first := DungeonGenerator.new(77, 0)
	first.create_start_room()
	t.check(deeper.map_hash() == deeper2.map_hash() and deeper.rng_for("x").randi() != first.rng_for("x").randi(), "each level has its own deterministic RNG")
	t.check(first.rng_for("door:1,2").randi() == _old_rng(77, "door:1,2"), "the first level's RNG keys are unchanged from v1")


static func _old_rng(seed_value: int, key: String) -> int:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d|%s" % [seed_value, key])
	return r.randi()


## A generator grown by opening `n` doors, always the lowest-sorted one (all kinds).
static func _grow(seed_value: int, n: int, level: int = 0) -> DungeonGenerator:
	var g := DungeonGenerator.new(seed_value, level)
	g.create_start_room()
	for i in n:
		if g.doors.is_empty():
			break
		var keys: Array = g.doors.keys()
		keys.sort()
		g.open_door(keys[(i * 7) % keys.size()])
	return g


static func _test_odds_by_depth(t: Node) -> void:
	var seen := {}   # band from_depth -> {n, lock, trap, secret}
	for s in range(1, 120):
		var g := _grow(s, 30)
		for p in g.doors:
			var rec: Dictionary = g.doors[p]
			var depth := int(g.rooms[int(rec["room"])]["depth"])
			var band: int = int(GameData.dungeon.door_band(depth)["from_depth"])
			if not seen.has(band):
				seen[band] = {"n": 0, "lock": 0, "trap": 0, "secret": 0}
			var row: Dictionary = seen[band]
			row["n"] += 1
			if str(rec.get("trap", "")) != "":
				row["trap"] += 1
			elif rec.get("lock", false):
				row["lock"] += 1
			if rec.get("secret", false):
				row["secret"] += 1
	t.check(seen.has(0) and seen[0]["lock"] + seen[0]["trap"] + seen[0]["secret"] == 0, "doors on the entrance hall are always plain")
	for band in [1, 4]:
		var row: Dictionary = seen.get(band, {"n": 0})
		var want := GameData.dungeon.door_band(band)
		var n := float(maxi(1, row["n"]))
		var ok: bool = row["n"] > 150
		for k in [["lock", "locked"], ["trap", "trapped"], ["secret", "secret"]]:
			# the frontier punches plain doors and trapped doors with a needle are locked too
			ok = ok and absf(float(row.get(k[0], 0)) / n - float(want[k[1]])) < 0.06
		t.check(ok, "door kinds at depth band %d follow the odds (%s of %d)" % [band, str(row), row["n"]])


static func _test_map_invariants(t: Node) -> void:
	var ok := true
	var overlap := false
	for s in range(1, 25):
		var g := DungeonGenerator.new(s)
		g.create_start_room()
		for i in 80:
			if g.doors.is_empty():
				ok = false
				break
			var keys: Array = g.doors.keys()
			keys.sort()
			# open only doors a party could reach without a search (secret ones only once "found")
			var p: Vector2i = keys[(i * 5) % keys.size()]
			if g.doors[p].get("secret", false) and i % 3 != 0:
				continue
			g.open_door(p)
			if g.plain_way_count() < 1:
				ok = false
		for a in g.rooms:
			for b in g.rooms:
				if a["id"] < b["id"] and (a["rect"] as Rect2i).intersects(b["rect"]):
					overlap = true
		# every room reachable from the start through floor and opened doors
		var seen := {g.rooms[0]["center"]: true}
		var queue: Array = [g.rooms[0]["center"]]
		while not queue.is_empty():
			var p: Vector2i = queue.pop_back()
			for d in DungeonGenerator.DIRS:
				var q: Vector2i = p + d
				if not seen.has(q) and g.is_open_floor(q):
					seen[q] = true
					queue.append(q)
		for room in g.rooms:
			ok = ok and seen.has(room["center"])
		var secrets := 0
		for p in g.doors:
			secrets += int(g.doors[p].get("secret", false))
		ok = ok and g.plain_way_count() == g.doors.size() - secrets
	t.check(ok, "with door kinds, every room is reachable and a door needing no search is always left")
	t.check(not overlap, "rooms never overlap with door kinds")


# --- locks ------------------------------------------------------------------------------

static func _test_lock_options(t: Node) -> void:
	var rogue := Character.build({"class": "rogue", "species": "halfling", "background": "criminal"})
	var fighter := Character.build({"class": "fighter", "species": "human", "background": "soldier"})
	var crook := Character.build({"class": "fighter", "species": "human", "background": "criminal"})
	t.check(GameState.has_thieves_tools(rogue) and not GameState.has_thieves_tools(fighter) and GameState.has_thieves_tools(crook),
		"Thieves' Tools: the Rogue and the Criminal background are proficient (SRD 5.2.1)")
	var o := GameState.lock_option(rogue)
	var pb := Rules.proficiency_bonus(1)
	t.check(o["method"] == "pick" and o["dc"] == 15 and o["modifier"] == Rules.ability_modifier(int(rogue["abilities"]["dex"])) + pb,
		"a Rogue picks the lock: Dexterity + Proficiency Bonus against DC 15 (%s)" % str(o))
	t.check(o["mode"] == (1 if "sleight_of_hand" in rogue["skills"] else 0), "proficiency in Sleight of Hand too gives Advantage (Tool Proficiency)")
	var f := GameState.lock_option(fighter)
	t.check(f["method"] == "force" and f["ability"] == "str" and f["skill"] == "athletics" and f["modifier"] == Rules.check_modifier(fighter, "str", "athletics") and f["dc"] == 15,
		"anyone else forces it: Strength (Athletics) against DC 15")
	t.check(GameState.passive_perception(fighter) == 10 + Rules.check_modifier(fighter, "wis", "perception")
		and GameState.passive_perception(fighter, true) == 15 + Rules.check_modifier(fighter, "wis", "perception"),
		"passive Perception is 10 + Wisdom (Perception), +5 with Advantage (SRD 5.2.1)")


static func _test_locks(t: Node) -> void:
	var outcomes := {}
	for s in range(1, 40):
		var r := _at_door(500 + s, {"class": "rogue"} if s % 2 == 0 else {"class": "fighter"})
		var id: String = r[0]
		var p: Vector2i = r[1]
		GameState.dungeon.set_door(p, {"lock": true})
		if s == 1:
			t.check(GameState.dungeon.get_tile(p) == DungeonGenerator.Tile.DOOR_LOCKED, "a locked door shows as locked")
		var before := GameState.event_seq
		var at: Vector2i = GameState.players[id]["pos"]
		GameState.handle_intent(1, {"type": "move", "dir": r[2], "actor": id})
		var ok := not _events_of("check_success", before).is_empty()
		var picked := not _events_of("lock_picked", before).is_empty()
		var forced := not _events_of("door_forced", before).is_empty()
		var noisy := not _events_of("noise", before).is_empty()
		if ok:
			t.check((picked or forced) and GameState.dungeon.get_tile(p) == DungeonGenerator.Tile.DOOR_OPEN and GameState.players[id]["pos"] == p,
				"seed %d: a lock that gives way opens the door and the hero steps in" % s)
			t.check(noisy == forced, "seed %d: forcing is loud, a quiet pick is not" % s)
			outcomes["pick" if picked else "force"] = true
		else:
			t.check(GameState.dungeon.get_tile(p) == DungeonGenerator.Tile.DOOR_LOCKED and GameState.players[id]["pos"] == at
				and not _events_of("door_locked", before).is_empty() and noisy, "seed %d: a failed try leaves the door locked and makes noise" % s)
			outcomes["fail"] = true
		var ev: Array = _events_of("check_success" if ok else "check_fail", before)
		t.check(ev.size() == 1 and int(ev[0]["dc"]) == 15 and ev[0].has("method") and int(ev[0]["natural"]) + int(ev[0]["modifier"]) == int(ev[0]["total"]),
			"seed %d: the lock check is logged with its roll" % s)
	t.check(outcomes.has("pick") and outcomes.has("force") and outcomes.has("fail"), "picks, forced doors and failures all happen (%s)" % str(outcomes.keys()))
	# In a fight, a try at the lock is the hero's action.
	var r2 := _at_door(611, {"class": "fighter"})
	var id2: String = r2[0]
	GameState.dungeon.set_door(r2[1], {"lock": true})
	GameState.debug_enabled = true
	GameState.handle_intent(1, {"type": "debug", "op": "spawn", "key": "goblin", "count": 1, "actor": id2})
	if GameState.mode == "combat":
		while GameState.current_actor() != id2 and GameState.mode == "combat" and not GameState.game_over:
			var cur := GameState.current_actor()
			if GameState.players.has(cur):
				break
			GameState._advance_turn()
		if GameState.current_actor() == id2 and GameState.players[id2]["pos"] == r2[1] - r2[2]:
			_next_d20(1)
			GameState.handle_intent(1, {"type": "move", "dir": r2[2], "actor": id2})
			t.check(not GameState.players[id2]["has_action"] and GameState.dungeon.get_tile(r2[1]) == DungeonGenerator.Tile.DOOR_LOCKED,
				"in a fight a try at the lock takes the hero's action")
	GameState.debug_enabled = false


static func _test_noise(t: Node) -> void:
	var r := _at_door(733, {"class": "fighter"})
	var id: String = r[0]
	var p: Vector2i = r[1]
	var room: Dictionary = GameState.dungeon.rooms[0]
	var rng := GameState.dungeon.rng_for("test-noise")
	GameState._spawn_monster("giant_rat", room, rng, false)
	var mid: String = GameState.monsters.keys()[0]
	var near := Vector2i.ZERO
	for q in GameState.dungeon.room_floor_tiles(room):
		if GameState._manhattan(q, p) <= GameData.dungeon.noise_tiles and GameState.player_at(q).is_empty():
			near = q
	GameState.move_monster(mid, near)
	GameState._make_noise(p, GameState.players[id])
	t.check(GameState.monsters[mid]["awake"] and GameState.mode == "combat", "noise at a door wakes a sleeping creature in reach and starts a fight")
	# beyond reach: nothing
	r = _at_door(733, {"class": "fighter"})
	GameState._spawn_monster("giant_rat", GameState.dungeon.rooms[0], rng, false)
	mid = GameState.monsters.keys()[0]
	GameState.move_monster(mid, r[1] + Vector2i(GameData.dungeon.noise_tiles + 3, GameData.dungeon.noise_tiles + 3))
	GameState._make_noise(r[1], GameState.players[r[0]])
	t.check(not GameState.monsters[mid]["awake"] and GameState.mode == "explore", "a creature out of the noise's reach sleeps on")


# --- traps ------------------------------------------------------------------------------

static func _test_traps(t: Node) -> void:
	# a hidden pit goes off on the hero who opens the door, then the door opens
	var r := _at_door(801, {"class": "fighter"})
	var id: String = r[0]
	var p: Vector2i = r[1]
	GameState.dungeon.set_door(p, {"trap": "hidden_pit"})
	t.check(GameState.dungeon.get_tile(p) == DungeonGenerator.Tile.DOOR_UNEXPLORED, "an unfound trap doesn't show")
	var hp := int(GameState.players[id]["hp"])
	var before := GameState.event_seq
	GameState.handle_intent(1, {"type": "move", "dir": r[2], "actor": id})
	var ev: Array = _events_of("trap_triggered", before)
	t.check(ev.size() == 1 and ev[0]["trap"] == "hidden_pit" and int(ev[0]["damage"]) >= 1 and int(ev[0]["damage"]) <= 6
		and int(GameState.players[id]["hp"]) == maxi(0, hp - int(ev[0]["damage"])), "a hidden pit: 1d6 bludgeoning, no save (%s)" % str(ev))
	t.check(GameState.dungeon.get_tile(p) == DungeonGenerator.Tile.DOOR_OPEN, "the door opens after the trap is sprung (the trap is spent)")
	# a perceptive hero notices darts by passive Perception, then makes them safe, then opens
	r = _at_door(802, {"class": "rogue", "species": "elf"})
	id = r[0]
	p = r[1]
	var h: Dictionary = GameState.players[id]
	h["abilities"]["wis"] = 20
	if not "perception" in h["skills"]:
		h["skills"].append("perception")
	GameState.dungeon.set_door(p, {"trap": "poisoned_darts"})
	GameState.players[id]["pos"] = p - r[2] * 2 if GameState.dungeon.is_open_floor(p - r[2] * 2) else p - r[2]
	before = GameState.event_seq
	var step: Vector2i = r[2] if GameState.players[id]["pos"] != p - r[2] else Vector2i.ZERO
	if step == Vector2i.ZERO:
		GameState._notice_passively(h)
	else:
		GameState.handle_intent(1, {"type": "move", "dir": step, "actor": id})
	t.check(not _events_of("trap_found", before).is_empty() and GameState.dungeon.get_tile(p) == DungeonGenerator.Tile.DOOR_TRAPPED,
		"passive Perception %d finds poisoned darts (DC 15) next to the door; the map shows it" % GameState.passive_perception(h))
	before = GameState.event_seq
	GameState.handle_intent(1, {"type": "move", "dir": r[2], "actor": id})
	t.check(not _events_of("trap_disarmed", before).is_empty() and _events_of("trap_triggered", before).is_empty()
		and GameState.dungeon.get_tile(p) == DungeonGenerator.Tile.DOOR_UNEXPLORED and GameState.players[id]["pos"] == p - r[2],
		"walking into a found trap makes it safe (darts: no check), without going through")
	GameState.handle_intent(1, {"type": "move", "dir": r[2], "actor": id})
	t.check(GameState.dungeon.get_tile(p) == DungeonGenerator.Tile.DOOR_OPEN and _events_of("trap_triggered", before).is_empty(), "then the door opens safely")
	# a pit can't be noticed in passing (Investigation)
	r = _at_door(803, {"class": "rogue"})
	GameState.players[r[0]]["abilities"]["wis"] = 30
	GameState.dungeon.set_door(r[1], {"trap": "hidden_pit"})
	GameState._notice_passively(GameState.players[r[0]])
	t.check(not GameState.dungeon.doors[r[1]].get("trap_found", false), "passive Perception never finds a pit (Investigation, the Study action)")
	# damage at a higher tier
	r = _at_door(804, {"class": "fighter"})
	GameState.players[r[0]]["level"] = 5
	GameState.players[r[0]]["hp"] = 500
	GameState.players[r[0]]["max_hp"] = 500
	GameState.dungeon.set_door(r[1], {"trap": "hidden_pit"})
	before = GameState.event_seq
	GameState.handle_intent(1, {"type": "move", "dir": r[2], "actor": r[0]})
	ev = _events_of("trap_triggered", before)
	t.check(ev.size() == 1 and int(ev[0]["damage"]) >= 3 and int(ev[0]["damage"]) <= 18, "at level 5 the pit is 30 feet: 3d6 (%s)" % str(ev))
	# a save trap: half on a success
	var halves := 0
	for s in range(1, 30):
		r = _at_door(900 + s, {"class": "fighter"})
		GameState.players[r[0]]["hp"] = 500
		GameState.players[r[0]]["max_hp"] = 500
		GameState.dungeon.set_door(r[1], {"trap": "collapsing_roof"})
		before = GameState.event_seq
		GameState.handle_intent(1, {"type": "move", "dir": r[2], "actor": r[0]})
		ev = _events_of("trap_triggered", before)
		if ev.size() == 1 and ev[0]["success"]:
			halves += int(int(ev[0]["damage"]) <= 10)
		if s < 4:
			t.check(ev.size() == 1 and ev[0]["save"] == "dex" and int(ev[0]["dc"]) == 13 and ev[0].has("natural"), "seed %d: the roof: a DC 13 Dexterity save" % s)
	t.check(halves > 0, "a successful save halves the roof's damage")


static func _test_disarm_needle(t: Node) -> void:
	var seen := {}
	for s in range(1, 30):
		var r := _at_door(1100 + s, {"class": "rogue"})
		var id: String = r[0]
		var p: Vector2i = r[1]
		GameState.players[id]["hp"] = 500
		GameState.players[id]["max_hp"] = 500
		GameState.dungeon.set_door(p, {"trap": "poisoned_needle", "lock": true, "trap_found": true})
		var before := GameState.event_seq
		GameState.handle_intent(1, {"type": "move", "dir": r[2], "actor": id})
		var ok := not _events_of("trap_disarmed", before).is_empty()
		var sprung := not _events_of("trap_triggered", before).is_empty()
		var chk: Array = _events_of("check_success" if ok else "check_fail", before)
		if s < 6:
			t.check(chk.size() == 1 and int(chk[0]["dc"]) == 15 and ok != sprung, "seed %d: the needle: a DC 15 check; failing sets it off (%s)" % [s, str(chk)])
			t.check(GameState.dungeon.get_tile(p) == DungeonGenerator.Tile.DOOR_LOCKED and str(GameState.dungeon.doors[p].get("trap", "")) == "",
				"seed %d: after the needle, the lock is still to pick" % s)
		seen["ok" if ok else "sprung"] = true
	t.check(seen.size() == 2, "the needle is disarmed or set off, both seen (%s)" % str(seen.keys()))
	# an unfound needle goes off when the lock is picked
	var r := _at_door(1200, {"class": "rogue"})
	GameState.players[r[0]]["hp"] = 500
	GameState.players[r[0]]["max_hp"] = 500
	GameState.dungeon.set_door(r[1], {"trap": "poisoned_needle", "lock": true})
	var tries := 0
	var before := GameState.event_seq
	while GameState.dungeon.get_tile(r[1]) != DungeonGenerator.Tile.DOOR_OPEN and tries < 30:
		tries += 1
		GameState.handle_intent(1, {"type": "move", "dir": r[2], "actor": r[0]})
		if GameState.mode == "combat":
			break
	var trig: Array = _events_of("trap_triggered", before)
	t.check(GameState.mode == "combat" or (trig.size() == 1 and trig[0]["save"] == "con"), "an unfound needle stabs the hero who picks the lock (Constitution save)")


# --- secret doors and searching ------------------------------------------------------------

static func _test_secret_doors(t: Node) -> void:
	var r := _at_door(1300, {"class": "fighter"})
	var id: String = r[0]
	var p: Vector2i = r[1]
	var d: DungeonGenerator = GameState.dungeon
	d.set_door(p, {"secret": true})
	t.check(d.get_tile(p) == DungeonGenerator.Tile.WALL and not d.is_walkable(p) and not d.is_transparent(p) and not d.is_known_door(p),
		"a hidden secret door is wall: no walking, no light, no sight")
	var at: Vector2i = GameState.players[id]["pos"]
	GameState.handle_intent(1, {"type": "move", "dir": r[2], "actor": id})
	t.check(GameState.players[id]["pos"] == at and d.doors.has(p), "walking into a hidden door is walking into a wall")
	t.check(not Lighting.visible_from(d, [at], GameData.balance.sight_tiles).has(p + r[2]), "light doesn't pass a hidden door")
	GameState.players[id]["abilities"]["wis"] = 30
	var before := GameState.event_seq
	_next_d20(20)
	GameState.handle_intent(1, {"type": "search", "actor": id})
	t.check(not _events_of("secret_found", before).is_empty() and d.get_tile(p) == DungeonGenerator.Tile.DOOR_SECRET and d.is_known_door(p),
		"a search finds it (Wisdom (Perception) DC 15); the map shows a found secret door")
	var items_before := GameState.items.size()
	GameState.handle_intent(1, {"type": "move", "dir": r[2], "actor": id})
	var room: Dictionary = d.rooms[-1] if d.rooms.size() > 1 else {}
	t.check(d.get_tile(p) == DungeonGenerator.Tile.DOOR_OPEN and room.get("secret", false), "the found door opens like any other")
	t.check(room.is_empty() or GameState.items.size() > items_before, "what was hidden is worth the finding: the room holds an item")
	# passive Perception, adjacent
	r = _at_door(1301, {"class": "fighter"})
	GameState.dungeon.set_door(r[1], {"secret": true})
	GameState.players[r[0]]["abilities"]["wis"] = 30
	before = GameState.event_seq
	GameState._notice_passively(GameState.players[r[0]])
	t.check(not _events_of("secret_found", before).is_empty(), "a keen-eyed hero next to a hidden door notices it (passive Perception)")
	r = _at_door(1302, {"class": "fighter"})
	GameState.dungeon.set_door(r[1], {"secret": true})
	GameState.players[r[0]]["abilities"]["wis"] = 8
	GameState._notice_passively(GameState.players[r[0]])
	t.check(not GameState.dungeon.doors[r[1]].get("found", false), "a dull-eyed one walks past it")


static func _test_search_rules(t: Node) -> void:
	var r := _at_door(1400, {"class": "fighter"})
	var id: String = r[0]
	var before := GameState.event_seq
	GameState.handle_intent(1, {"type": "search", "actor": id})
	var ev: Array = _events_of("search", before)
	t.check(ev.size() == 1 and ev[0]["room"] == 0 and ev[0]["mode"] == "normal", "a search rolls a d20 for the room")
	before = GameState.event_seq
	GameState.handle_intent(1, {"type": "search", "actor": id})
	t.check(_events_of("search", before).is_empty(), "each hero searches a room once")
	GameState.add_player("Bob", 2)
	var bob: String = GameState.player_order[1]
	GameState.handle_intent(1, {"type": "search", "actor": bob})
	t.check(_events_of("search", before).is_empty(), "a peer can't search for a hero it doesn't own")
	GameState.handle_intent(2, {"type": "search", "actor": bob})
	t.check(_events_of("search", before).size() == 1, "another hero may search the same room")
	r = _at_door(1401)
	GameState.players[r[0]]["pos"] = Vector2i(9999, 9999)
	before = GameState.event_seq
	GameState.handle_intent(1, {"type": "search", "actor": r[0]})
	t.check(_events_of("search", before).is_empty(), "there is nothing to search outside a room")


# --- stairs and levels ------------------------------------------------------------------

static func _test_stairs_and_levels(t: Node) -> void:
	# stairs turn up in generation, at depth, at most one per level
	var found := 0
	var ok := true
	for s in range(1, 20):
		var g := _grow(s, 50)
		var n := 0
		for x in g.tiles:
			if g.tiles[x] == DungeonGenerator.Tile.STAIRS_DOWN:
				n += 1
		ok = ok and n <= 1
		if g.stairs != DungeonGenerator.NO_STAIRS:
			found += 1
			var rid := g.room_at(g.stairs)
			ok = ok and rid >= 0 and int(g.rooms[rid]["depth"]) >= GameData.dungeon.stairs_min_depth and g.is_walkable(g.stairs) and g.is_transparent(g.stairs)
	t.check(ok and found >= 15, "a level has at most one stair down, deep enough, walkable (%d of 19 grew one)" % found)
	# the bot plays down a level: heroes keep what they have, and the replay agrees
	var bot := Playtest.new()
	bot.room_goal = 40
	bot.descend_after = 3
	bot.max_steps = 6000
	var kept := {}
	var on_event := func(ev: Dictionary) -> void:
		if ev["type"] == "descend" and kept.is_empty():
			for hid in GameState.player_order:
				kept[hid] = [int(GameState.players[hid]["hp"]), GameState.players[hid]["inventory"].duplicate(), int(GameState.players[hid]["hit_dice"])]
	var stats := {}
	var seed_down := -1
	for s in [5, 8, 13, 21, 34, 55]:
		kept.clear()
		GameState.game_event.connect(on_event)
		stats = bot.play_game(s, ["fighter", "rogue", "cleric"])
		GameState.game_event.disconnect(on_event)
		if int(stats["dungeon_levels"]) > 1:
			seed_down = s
			break
	t.check(seed_down > 0, "the bot finds the stairs and takes them (seed %d, levels %d)" % [seed_down, int(stats.get("levels", 0))])
	if seed_down > 0:
		t.check(GameState.dungeon_level >= 1 and GameState.dungeon.level == GameState.dungeon_level, "the party is on level %d" % (GameState.dungeon_level + 1))
		var rec := GameState.recording.duplicate(true)
		rec["final_hash"] = GameState.state_hash()
		var rr := Replay.run(rec)
		t.check(rr["error"] == "" and rr["matches"], "a game that went down the stairs replays exactly (%s)" % rr["error"])
	# descend in detail: a hero on the stairs, the others elsewhere
	GameState.new_game(4242, ["Ann", "Bob"], 1)
	GameState.add_player("Cid", 2)
	var g2 := GameState.dungeon
	var tries := 0
	while g2.stairs == DungeonGenerator.NO_STAIRS and tries < 300 and not g2.doors.is_empty():
		var keys: Array = g2.doors.keys()
		keys.sort()
		g2.open_door(keys[tries % keys.size()])
		tries += 1
	if g2.stairs == DungeonGenerator.NO_STAIRS:
		t.check(false, "stairs grew for the descend test")
		return
	var ids: Array = GameState.player_order
	GameState.players[ids[0]]["pos"] = g2.stairs
	GameState.players[ids[0]]["hp"] = 3
	GameState.players[ids[0]]["inventory"].append("a brass key")
	var before := GameState.event_seq
	GameState.handle_intent(1, {"type": "descend", "actor": ids[0]})
	t.check(GameState.dungeon_level == 0 and not _events_of("descend_wait", before).is_empty(), "with the party scattered, the stairs wait for them")
	GameState.handle_intent(2, {"type": "descend", "actor": ids[0], "confirm": true})
	t.check(GameState.dungeon_level == 0, "a friend can't take the stairs with someone else's hero")
	GameState.handle_intent(2, {"type": "descend", "actor": ids[2], "confirm": true})
	t.check(GameState.dungeon_level == 0, "a hero off the stairs can't take them")
	GameState.monsters.clear()
	GameState._monster_at_tile.clear()
	GameState._awake_ids.clear()
	before = GameState.event_seq
	GameState.handle_intent(1, {"type": "descend", "actor": ids[0], "confirm": true})
	t.check(GameState.dungeon_level == 1 and GameState.dungeon.level == 1 and GameState.dungeon.rooms.size() == 1, "the host leads the whole party down: a new level, one room")
	t.check(int(GameState.players[ids[0]]["hp"]) == 3 and "a brass key" in GameState.players[ids[0]]["inventory"], "heroes keep their HP and what they carry")
	var start_room: Dictionary = GameState.dungeon.rooms[0]
	var all_in := true
	for hid in ids:
		all_in = all_in and GameState.dungeon.room_at(GameState.players[hid]["pos"]) == 0
	t.check(all_in and GameState.monsters.is_empty() and GameState.items.is_empty() and GameState.mode == "explore", "everyone arrives in the landing; the level above is gone")
	t.check(int(start_room["depth"]) == GameData.dungeon.depth_per_level, "level 2 starts deeper (depth %d): harder rooms" % int(start_room["depth"]))
	var desc: Array = _events_of("descend", before)
	t.check(desc.size() == 1 and int(desc[0]["level"]) == 2 and _events_of("spawned", before).size() == ids.size(), "a descend event, then every hero appears below")
	var summary := GameState.summary_for_gm(ids[0])
	t.check(int(summary.get("level", 0)) == 2, "the GM's STATE says which level")
	var snap := GameState.to_snapshot(true)
	t.check(int(snap.get("level", 0)) == 1 and int(snap["map"].get("level", 0)) == 1, "snapshots carry the level")
	var host_view := GameState.view_hash()
	GameState.apply_snapshot(snap.duplicate(true), true)
	t.check(GameState.dungeon_level == 1 and GameState.dungeon.level == 1 and GameState.view_hash() == host_view
		and GameState.dungeon.stairs == snap["map"].get("stairs", DungeonGenerator.NO_STAIRS),
		"a peer that gets the snapshot is on the same level and sees the same map")


# --- the GM --------------------------------------------------------------------------------

static func _test_gm_door_actions(t: Node) -> void:
	var r := _at_door(1500, {"class": "fighter"})
	var id: String = r[0]
	var ev := {"kind": "player_action", "text": "", "actor": id, "chain": 0}
	var state := GameState.summary_for_gm(id)
	var doors: Array = state["location"].get("doors", [])
	t.check(doors.size() == GameState._room_doors(0, true).size() and doors[0].has("wall") and doors[0]["known"] == [], "STATE lists the room's doors, numbered, with what's known")
	var act := func(fields: Dictionary) -> Dictionary:
		var a := {"type": "none", "ability": "", "skill": "", "dc": 0, "mode": "", "monster": "", "count": 0, "item": "",
			"secret": 0, "kind": "", "name": "", "note": "", "door": 0, "feature": "", "trap": "", "reason": ""}
		a.merge(fields, true)
		return a
	GameState.apply_gm_response({"narration": "", "actions": [act.call({"type": "secure_door", "door": 99, "feature": "lock"})]}, ev)
	t.check(GameState.last_gm_result["refused"] == ["secure_door"], "secure_door on a door STATE didn't list is refused")
	GameState.apply_gm_response({"narration": "", "actions": [act.call({"type": "secure_door", "door": 0, "feature": "wall"})]}, ev)
	t.check(GameState.last_gm_result["refused"] == ["secure_door"], "an unknown feature is refused")
	var p: Vector2i = GameState._room_doors(0, true)[0]
	GameState.apply_gm_response({"narration": "", "actions": [act.call({"type": "secure_door", "door": 0, "feature": "lock"})]}, ev)
	t.check(GameState.last_gm_result["applied"] == ["secure_door"] and GameState.dungeon.get_tile(p) == DungeonGenerator.Tile.DOOR_LOCKED, "the GM locks a door")
	GameState.apply_gm_response({"narration": "", "actions": [act.call({"type": "secure_door", "door": 1, "feature": "trap", "trap": "hidden_pit"})]}, ev)
	t.check(GameState.last_gm_result["refused"] == ["secure_door"], "one door feature per room from the GM")
	# a room one door in (depth 1), where nuisance traps are allowed
	r = _at_door(1501, {"class": "fighter"})
	ev["actor"] = r[0]
	var room1 := GameState.dungeon.open_door(r[1])
	if room1.is_empty() or GameState._room_doors(int(room1["id"]), true).is_empty():
		t.check(false, "a depth-1 room with doors for the GM test")
		return
	GameState.players[r[0]]["pos"] = room1["center"]
	var rid1 := int(room1["id"])
	for q in GameState._room_doors(rid1, true):
		GameState.dungeon.set_door(q, {"lock": false, "trap": "", "trap_found": false})
	GameState.apply_gm_response({"narration": "", "actions": [act.call({"type": "secure_door", "door": 0, "feature": "trap", "trap": "spiked_pit"})]}, ev)
	t.check(GameState.last_gm_result["refused"] == ["secure_door"], "a deadly trap the room's depth doesn't allow is refused")
	GameState.apply_gm_response({"narration": "", "actions": [act.call({"type": "secure_door", "door": 0, "feature": "trap", "trap": ""})]}, ev)
	var p2: Vector2i = GameState._room_doors(rid1, true)[0]
	var rec: Dictionary = GameState.dungeon.doors[p2]
	t.check(GameState.last_gm_result["applied"] == ["secure_door"] and str(rec.get("trap", "")) in GameData.traps_at(1) and not rec.get("trap_found", false)
		and GameState.dungeon.get_tile(p2) != DungeonGenerator.Tile.DOOR_TRAPPED, "the GM's trap is hidden until found (the engine picks one allowed here)")
	t.check(GameState.summary_for_gm(r[0])["location"]["gm_only"]["hidden_traps"].size() == 1, "STATE tells the GM, alone, of the hidden trap")
	# hint_secret only where a secret door waits
	GameState.apply_gm_response({"narration": "", "actions": [act.call({"type": "hint_secret"})]}, ev)
	t.check(GameState.last_gm_result["refused"] == ["hint_secret"], "hint_secret with no secret door here is refused")
	var keys := GameState._room_doors(rid1, true)
	GameState.dungeon.set_door(keys[-1], {"secret": true})
	GameState.apply_gm_response({"narration": "", "actions": [act.call({"type": "hint_secret"})]}, ev)
	t.check(GameState.last_gm_result["applied"] == ["hint_secret"] and GameState.hinted.has(rid1), "hint_secret where a secret door waits")
	GameState.apply_gm_response({"narration": "", "actions": [act.call({"type": "hint_secret"})]}, ev)
	t.check(GameState.last_gm_result["refused"] == ["hint_secret"], "once per room")
	var before := GameState.event_seq
	GameState.handle_intent(1, {"type": "search", "actor": r[0]})
	var se: Array = _events_of("search", before)
	t.check(se.size() == 1 and se[0]["mode"] == "advantage" and se[0]["rolls"].size() == 2, "after the hint, searching the room has Advantage")
	var schema := GameMaster.build_schema()
	var item: Dictionary = schema["properties"]["actions"]["items"]
	t.check("secure_door" in item["properties"]["type"]["enum"] and "hint_secret" in item["properties"]["type"]["enum"]
		and item["properties"]["feature"]["enum"] == ["", "lock", "trap"] and item["properties"]["trap"]["enum"].has("hidden_pit")
		and item["required"].size() == item["properties"].size(), "the schema has secure_door and hint_secret, every field required")
	t.check(SchemaCheck.problems({"narration": "A draught.", "actions": [act.call({"type": "secure_door", "door": 0, "feature": "lock"})]}, schema).is_empty(),
		"a secure_door action matches the schema")
	var prompt := FileAccess.get_file_as_string("res://data/prompts/gm_system.md")
	t.check("`secure_door`" in prompt and "`hint_secret`" in prompt and "gm_only" in prompt, "the GM prompt explains the door actions and gm_only")


# --- network, saves, replays ----------------------------------------------------------------

static func _test_snapshot_hides(t: Node) -> void:
	var r := _at_door(1600, {"class": "fighter"})
	var keys := GameState._room_doors(0, true)
	GameState.dungeon.set_door(keys[0], {"secret": true})
	GameState.dungeon.set_door(keys[1], {"trap": "hidden_pit"})
	GameState.dungeon.set_door(keys[2], {"lock": true})
	var snap := GameState.to_snapshot(true)
	var shown: Dictionary = snap["map"]["doors"]
	t.check(not shown.has(keys[0]) and shown.has(keys[1]) and not shown[keys[1]].has("trap") and shown[keys[2]]["lock"],
		"peers aren't sent hidden doors or unfound traps; locks they can see")
	t.check(GameState.dungeon.doors[keys[1]]["trap"] == "hidden_pit", "the host keeps the truth (the snapshot is a copy)")
	var host_view := GameState.view_hash()
	var host_hash := GameState.state_hash()
	GameState.apply_snapshot(snap, true)
	t.check(GameState.view_hash() == host_view, "a peer's view of the map matches the host's")
	var r2 := _at_door(1600, {"class": "fighter"})
	keys = GameState._room_doors(0, true)
	GameState.dungeon.set_door(keys[0], {"secret": true})
	GameState.dungeon.set_door(keys[1], {"trap": "poisoned_darts"})
	GameState.dungeon.set_door(keys[2], {"lock": true})
	t.check(GameState.state_hash() != host_hash, "the state hash sees hidden traps (pit vs darts)")


static func _test_door_saves(t: Node) -> void:
	var r := _at_door(1700, {"class": "rogue"})
	var keys := GameState._room_doors(0, true)
	GameState.dungeon.set_door(keys[0], {"lock": true})
	GameState.dungeon.set_door(keys[1], {"trap": "poisoned_darts", "trap_found": true})
	GameState.handle_intent(1, {"type": "search", "actor": r[0]})
	var secret := DungeonGenerator.NO_STAIRS
	for i in 200:   # grow the map until a generated secret door turns up, then find it
		for q in GameState.dungeon.doors:
			if GameState.dungeon.doors[q].get("secret", false):
				secret = q
		if secret != DungeonGenerator.NO_STAIRS or GameState.dungeon.doors.is_empty():
			break
		var ks: Array = GameState.dungeon.doors.keys()
		ks.sort()
		GameState.dungeon.open_door(ks[-1])
	if secret != DungeonGenerator.NO_STAIRS:
		GameState.dungeon.set_door(secret, {"found": true})
	t.check(secret != DungeonGenerator.NO_STAIRS, "a generated secret door for the save test")
	var h := GameState.state_hash()
	var data := {"format": SaveGame.FORMAT, "generator_version": GameData.dungeon.generator_version, "data_fingerprint": GameData.fingerprint, "state": GameState.to_save()}
	var checked := SaveGame.check(data.duplicate(true))
	var err: String = GameState.load_save(checked["data"]["state"]) if checked["error"] == "" else str(checked["error"])
	t.check(err == "" and GameState.state_hash() == h, "a save keeps locks, found traps, found secret doors and searches (%s)" % err)
	t.check(GameState.dungeon.get_tile(keys[1]) == DungeonGenerator.Tile.DOOR_TRAPPED and GameState.searched.has(0)
		and (secret == DungeonGenerator.NO_STAIRS or GameState.dungeon.get_tile(secret) == DungeonGenerator.Tile.DOOR_SECRET), "the loaded map shows them")
	var bad := data.duplicate(true)
	for q in bad["state"]["doors"]:
		if not bad["state"]["doors"][q].get("secret", false):
			bad["state"]["doors"][q]["secret"] = true
			break
	t.check(GameState.load_save(bad["state"]) != "", "a save whose doors don't match the rebuilt map is refused")
	# on a lower level
	GameState.new_game(4242, ["Ann"], 1)
	var g := GameState.dungeon
	var tries := 0
	while g.stairs == DungeonGenerator.NO_STAIRS and tries < 300 and not g.doors.is_empty():
		var ks: Array = g.doors.keys()
		ks.sort()
		g.open_door(ks[tries % ks.size()])
		tries += 1
	GameState.monsters.clear()
	GameState._monster_at_tile.clear()
	GameState._awake_ids.clear()
	GameState.players[GameState.player_order[0]]["pos"] = g.stairs
	GameState.handle_intent(1, {"type": "descend", "actor": GameState.player_order[0]})
	GameState.handle_intent(1, {"type": "search", "actor": GameState.player_order[0]})
	h = GameState.state_hash()
	var down := {"format": SaveGame.FORMAT, "generator_version": GameData.dungeon.generator_version, "data_fingerprint": GameData.fingerprint, "state": GameState.to_save()}
	checked = SaveGame.check(down)
	err = GameState.load_save(checked["data"]["state"]) if checked["error"] == "" else checked["error"]
	t.check(GameState.dungeon_level == 1 and err == "" and GameState.state_hash() == h, "a save on level 2 rebuilds that level only (%s)" % err)


## A save from generator v1 (format 7, before hero levels; or 8, levels but no doors): a map
## with no door kinds. It migrates (format 9, generator v2; through 8 the heroes get levels) and loads tile for tile, its doors plain; doors opened later are v2 doors.
static func _test_v1_save_migration(t: Node) -> void:
	GameState.new_game(3131, ["Ann", "Bob"], 1)
	var gen := DungeonGenerator.new(3131)
	gen.legacy_openings = 1000000   # what v1 built
	gen.create_start_room()
	for i in 6:
		var keys: Array = gen.doors.keys()
		keys.sort()
		gen.open_door(keys[0])
	GameState.dungeon = gen
	var state := GameState.to_save()
	for k in ["level", "legacy_openings", "doors", "searched", "hinted", "gm_doors"]:
		state.erase(k)
	var pristine: Dictionary = state.duplicate(true)   # check() migrates in place
	var old := {"format": 7, "generator_version": 1, "data_fingerprint": GameData.fingerprint, "state": state}
	var checked := SaveGame.check(old)
	t.check(checked["error"] == "" and int(checked["data"]["format"]) == SaveGame.FORMAT and int(checked["data"]["generator_version"]) == GameData.dungeon.generator_version,
		"a format-7, generator-v1 save migrates to the current format and generator (v2, then v3) (%s)" % checked["error"])
	var migrated_heroes: Dictionary = checked["data"]["state"]["players"] if checked["error"] == "" else {}
	t.check(not migrated_heroes.is_empty() and migrated_heroes.values().all(func(hh): return hh.has("xp") and hh.has("action_surge") and hh.has("attacks_left")),
		"the 7 -> 8 step on the way gives its heroes levels (xp, feature uses, turn keys)")
	var err: String = GameState.load_save(checked["data"]["state"]) if checked["error"] == "" else str(checked["error"])
	var plain := true
	for p in GameState.dungeon.doors:
		plain = plain and GameState.dungeon.doors[p].keys().size() == 2
	t.check(err == "" and plain and GameState.dungeon.legacy_openings == 6, "it loads tile for tile, every door it had plain (%s)" % err)
	# from here on, new doors roll kinds
	var keys: Array = GameState.dungeon.doors.keys()
	keys.sort()
	for i in 40:
		if GameState.dungeon.doors.is_empty():
			break
		keys = GameState.dungeon.doors.keys()
		keys.sort()
		GameState.dungeon.open_door(keys[(i * 3) % keys.size()])
	var any := false
	for p in GameState.dungeon.doors:
		any = any or GameState.dungeon.doors[p].keys().size() > 2
	t.check(any, "doors opened after the migration are v2 doors")
	# a format-8 save (hero levels, no doors yet) is still a v1 map: it migrates the same way
	var lv_state: Dictionary = pristine.duplicate(true)
	for id in lv_state["players"]:
		Character.upgrade_hero_levels(lv_state["players"][id])
	var lv := SaveGame.check({"format": 8, "generator_version": 1, "data_fingerprint": GameData.fingerprint, "state": lv_state})
	var lv_err: String = GameState.load_save(lv["data"]["state"]) if lv["error"] == "" else str(lv["error"])
	t.check(lv["error"] == "" and int(lv["data"]["format"]) == SaveGame.FORMAT and int(lv["data"]["generator_version"]) == GameData.dungeon.generator_version and lv_err == ""
			and GameState.dungeon.legacy_openings == 6, "a format-8, generator-v1 save (levels, no doors) migrates to the current format and loads (%s)" % lv_err)
	var refused := SaveGame.check({"format": 9, "generator_version": 1, "data_fingerprint": GameData.fingerprint, "state": pristine.duplicate(true)})
	t.check(refused["error"] != "", "a format-9 save claiming generator v1 is refused")


static func _test_door_replay(t: Node) -> void:
	var bot := Playtest.new()
	bot.room_goal = 14
	var stats := bot.play_game(77, ["rogue", "fighter"])
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	var rr := Replay.run(rec)
	var has := func(type: String) -> bool:
		return rec["inputs"].any(func(op): return op[0] == "intent" and op[2].get("type") == type)
	t.check(rr["error"] == "" and rr["matches"] and has.call("search"), "a game with searches and doors replays exactly (%s; searches %d)" % [rr["error"], int(stats["searches"])])
	t.check(not bool(stats["stuck"]), "the bot never gets stuck at doors (seed 77)")


# --- worlds and presentation ------------------------------------------------------------------

static func _test_world_door_lines(t: Node) -> void:
	for id in GameData.settings:
		var w: WorldSetting = GameData.settings[id]
		var ok := true
		for kind in WorldSetting.DOOR_KINDS:
			ok = ok and w.door_lines.get(kind, []).size() >= 2
		t.check(ok and w.room_names.has(GameData.dungeon.landing_kind), "%s has door lines for every kind and names its stair landing" % id)
	var e: Array[String] = []
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/settings/hollow_hill.json"))
	base["door_lines"]["portcullis"] = ["x"]
	base["door_lines"]["locked"] = "one line"
	WorldSetting.from_data(base, "test.json", "hollow_hill", e)
	var joined := "\n".join(e)
	t.check("portcullis: is not a door kind" in joined and "locked: expected a list" in joined, "door lines with a wrong kind or shape are reported (%s)" % joined)
	GameState.new_game(1800, ["Ann"], 1, [], "merehall")
	var line := GameState._door_line("locked", Vector2i(3, 4))
	t.check(line != "" and GameState.world().door_lines["locked"].has(line.strip_edges()) and line == GameState._door_line("locked", Vector2i(3, 4)),
		"the engine adds the world's own line at a door, the same line each time")
	GameState.new_game(1800, ["Ann"], 1)
	t.check(GameState._door_line("locked", Vector2i(3, 4)) == "", "the classic dungeon adds none")


static func _test_door_presentation(t: Node) -> void:
	for type in ["door_locked", "lock_picked", "door_forced", "trap_found", "trap_disarmed", "secret_found", "search", "descend"]:
		var want: Array[String] = [type]
		t.check(AudioDirector.sound_for({"type": type}, true) == want, "%s has a sound by its name" % type)
	var want_trap: Array[String] = ["trap_hidden_pit", "trap_triggered"]
	t.check(AudioDirector.sound_for({"type": "trap_triggered", "trap": "hidden_pit"}, true) == want_trap, "a sprung trap's own sound first, then the snap")
	var roll := DiceRoller.roll_of({"type": "search", "actor": "h1", "natural": 14, "rolls": [14, 3], "found": 1})
	t.check(roll["sides"] == 20 and roll["value"] == 14 and roll["other"] == 3 and roll["success"], "a search throws the d20 (Advantage shows the other die)")
	t.check(DiceRoller.roll_of({"type": "trap_triggered", "actor": "h1", "trap": "hidden_pit"}).is_empty(), "a pit rolls no die")
	t.check(DiceRoller.roll_of({"type": "check_fail", "actor": "h1", "natural": 4, "ability": "str", "method": "force"})["label"] == "force the door", "a forced door's die says so")
	var pr := Presenter.new()
	pr.visual["m1"] = Vector2(3, 3)
	pr.push({"type": "descend", "actor": "h1", "level": 2, "pos": Vector2i(0, 0), "seq": 1})
	t.check(not pr.visual.has("m1") and pr.queue.size() == 1, "going down clears the screen of the level above; the descend still plays")
	for type in ["door_locked", "door_forced", "trap_triggered", "trap_found", "secret_found", "descend"]:
		t.check(Presenter.DURATIONS.has(type), "%s takes screen time" % type)
	var hints_cfg := ConfigFile.new()
	var hints := Hints.new(hints_cfg)
	t.check(hints.pick({"on_stairs": true, "steps": 0}) in ["move", "stairs"], "the stairs hint applies on the stairs")
	hints.mark_done("move")
	t.check(hints.pick({"on_stairs": true}) == "stairs" and hints.pick({"next_to_lock": true}) == "door_lock" and hints.pick({"next_to_trap": true}) == "trap",
		"hints for stairs, locks and found traps")
	t.check(Hints.hint_for_action("search") == "search" and "E" in Hints.text("search"), "the search hint names its key")
	var mv = load("res://scripts/world/map_view.gd").new()
	t.add_child(mv)
	var tex_locked: Texture2D = mv._fallback(DungeonGenerator.Tile.DOOR_LOCKED)
	var tex_plain: Texture2D = mv._fallback(DungeonGenerator.Tile.DOOR_UNEXPLORED)
	t.check(tex_locked.get_image().get_pixel(16, 18) != tex_plain.get_image().get_pixel(16, 18), "without art a locked door still shows its keyhole")
	for tile in [DungeonGenerator.Tile.DOOR_LOCKED, DungeonGenerator.Tile.DOOR_TRAPPED, DungeonGenerator.Tile.DOOR_SECRET, DungeonGenerator.Tile.STAIRS_DOWN]:
		t.check(mv.TILE_NAMES.has(tile) and mv.COLORS.has(tile), "tile %d has an art name and a fallback" % tile)
	mv.queue_free()
