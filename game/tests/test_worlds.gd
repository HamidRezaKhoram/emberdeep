class_name WorldTests
extends RefCounted
## Tests for settings ("worlds"), the offline storyteller's world lines, secrets and the
## GM's story so far (docs/settings/README.md, docs/AI_GAME_MASTER.md). Run from
## test_main.gd: WorldTests.run(self). `t` is the test node: t.check(cond, what) and its
## bot helpers (_bot_actor, _bot_step, _bot_potion).

const WORLD := "hollow_hill"


static func run(t: Node) -> void:
	_test_setting_data(t)
	_test_broken_settings(t)
	_test_random_pick(t)
	_test_world_keeps_the_dungeon(t)
	_test_world_names(t)
	_test_world_replay(t)
	_test_world_saves(t)
	_test_world_snapshot(t)
	_test_offline_world_lines(t)
	_test_gm_world_state(t)
	_test_reveal_secret(t)
	_test_world_prompt(t)
	_test_story_so_far(t)
	_test_world_audio(t)
	_test_world_log_capitals(t)


## Plays a seeded 2-hero game in `setting` through handle_intent, like test_main's bot.
static func _bot_game(t: Node, seed_value: int, setting: String, steps: int = 300) -> void:
	GameState.new_game(seed_value, ["Ann", "Bob"], 1, [], setting)
	for i in steps:
		if GameState.game_over:
			return
		var id: String = t._bot_actor()
		if id.is_empty():
			return
		var potion: Dictionary = t._bot_potion(id)
		if not potion.is_empty():
			GameState.handle_intent(1, potion)
			continue
		var d: Vector2i = t._bot_step(id)
		if d == Vector2i.ZERO:
			if GameState.mode != "combat":
				return
			GameState.handle_intent(1, {"type": "end_turn", "actor": id})
		else:
			GameState.handle_intent(1, {"type": "move", "dir": d, "actor": id})


## A setting that flavors only the wolf (shipped settings flavor every creature).
static func partial_setting() -> WorldSetting:
	var w := WorldSetting.new()
	w.id = "_partial"
	w.name = "Partial"
	w.monster_flavor = {"wolf": {"name": "hound", "description": "", "instinct": "", "voice": ""}}
	return w


static func _raw(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(GameData.SETTINGS_DIR + id + ".json"))


# --- data ---------------------------------------------------------------------------

static func _test_setting_data(t: Node) -> void:
	var errs := GameData.load_all()
	t.check(errs.is_empty(), "settings and instincts load without errors %s" % str(errs))
	t.check(GameData.settings.size() == 4, "the four shipped settings load (%s)" % str(GameData.settings.keys()))
	var kinds := WorldSetting.engine_room_kinds()
	for id in GameData.settings:
		var w: WorldSetting = GameData.settings[id]
		var covered := kinds.all(func(k): return w.room_names.has(k) and w.room_lines.get(k, []).size() >= 2)
		t.check(covered, "%s: names every room kind and has 2+ lines for each" % id)
		t.check(w.monster_flavor.keys().all(func(k): return GameData.monsters.has(k)), "%s: flavor only for monsters that exist" % id)
		t.check(w.items.size() >= 3 and w.items.all(func(n): return GameData.consumable_named(n) == null), "%s: flavor items, none named like a consumable" % id)
		t.check(not w.potion_name.is_empty() and GameData.consumable_named(w.potion_name) == null, "%s: a potion display name that is not itself a consumable" % id)
		t.check(WorldSetting.OFFLINE_KINDS.all(func(k): return not w.offline.get(k, []).is_empty()), "%s: offline lines for every event" % id)
		t.check(not w.gm_tone.is_empty() and w.secrets.size() >= 3 and w.npcs.size() >= 1, "%s: a GM tone, secrets and people" % id)
		t.check(w.monster_flavor.values().all(func(f): return not str(f["name"]).to_lower().begins_with("the ")), "%s: creature names carry no article" % id)
	t.check(GameData.instincts.size() == GameData.monsters.size(), "every monster has a default want (%d of %d)" % [GameData.instincts.size(), GameData.monsters.size()])
	t.check(GameData.instinct("wolf", null) == GameData.instincts["wolf"] and GameData.instinct("wolf", GameData.setting(WORLD)) == GameData.setting(WORLD).instinct("wolf"),
		"a setting's want replaces the default one")
	var partial := WorldSetting.new()
	partial.monster_flavor = {"wolf": {"name": "hound", "description": "", "instinct": "", "voice": ""}}
	t.check(GameData.instinct("ogre", partial) == GameData.instincts["ogre"] and GameData.instinct("wolf", partial) == GameData.instincts["wolf"],
		"a creature the setting doesn't flavor (or gives no want) keeps its default want")
	for id in GameData.settings:
		var missing: Array = GameData.monsters.keys().filter(func(k): return not GameData.settings[id].monster_flavor.has(k))
		t.check(missing.is_empty(), "%s: names every creature in monsters.json (missing %s)" % [id, str(missing)])
	t.check(GameData.setting("") == null and GameData.setting("atlantis") == null, "no setting for '' (classic) or an unknown id")


static func _test_broken_settings(t: Node) -> void:
	var path := "res://data/settings/test.json"
	var e: Array[String] = []
	t.check(WorldSetting.from_data("[1, 2]", path, "test", e) == null and e.size() == 1 and e[0].begins_with(path + ": "), "a file that isn't an object is left out, with its path")
	var base := _raw(WORLD)
	base["id"] = "test"
	var newer := base.duplicate(true)
	newer["schema"] = 2
	e = []
	t.check(WorldSetting.from_data(newer, path, "test", e) == null and "schema: expected 1" in "\n".join(e), "another schema is refused, saying which")
	e = []
	t.check(WorldSetting.from_data(base, path, "other", e) == null and "id: 'test' must match the file name 'other'" in "\n".join(e), "an id that differs from the file name is refused")
	var bad_id := base.duplicate(true)
	bad_id["id"] = "Bad Id"
	e = []
	t.check(WorldSetting.from_data(bad_id, path, "Bad Id", e) == null and "lowercase" in "\n".join(e), "an id that isn't lowercase_with_underscores is refused")
	e = []
	var ok := WorldSetting.from_data(base, path, "test", e)
	t.check(ok != null and e.is_empty(), "a copy of a shipped setting loads cleanly %s" % str(e))

	var broken := base.duplicate(true)
	broken["room_kinds"][0]["kind"] = "ballroom"                  # unknown kind, and the entrance goes missing
	broken["room_kinds"][1]["lines"] = ["Only one line."]            # too few lines
	broken["room_kinds"].append(broken["room_kinds"][2].duplicate(true))   # listed twice
	broken["monster_flavor"]["dragon"] = {"name": "wyrm", "description": "x", "instinct": "x", "voice": "x"}
	broken["monster_flavor"]["wolf"]["name"] = "The Hound"
	broken["items"].append("a potion of healing")
	broken["blurb"] = "A homage to D&D."
	broken["offline"]["combat_over"] = []
	broken["tone"] = "mystic"
	broken["sources"] = []
	e = []
	var w := WorldSetting.from_data(broken, path, "test", e)
	var joined := "\n".join(e)
	t.check(w != null, "a setting with mistakes still loads, with fallbacks")
	for want in [
		path + ": room_kinds[0]: kind: 'ballroom' is not a room kind",
		path + ": room_kinds: 'entrance hall' is missing",
		path + ": room_kinds[1]: lines: needs at least 2 lines, got 1",
		"room_kinds[%d]: kind: 'hall' is listed twice" % (broken["room_kinds"].size() - 1),
		path + ".monster_flavor: dragon: is not a monster key",
		path + ".monster_flavor.wolf: name: 'The Hound' starts with 'the'",
		path + ": items: 'a potion of healing' is a consumable's name",
		path + ": blurb: contains 'd&d', a trademark",
		path + ".offline: combat_over: must not be empty",
		path + ": tone: expected a list",
		path + ": sources: list what the setting took",
	]:
		t.check(want in joined, "broken setting reports: %s" % want)
	t.check(not w.room_names.has("ballroom") and not w.room_names.has("entrance hall"), "an unknown room kind is dropped; a missing one is left to the classic line")
	t.check(w.room_lines["chamber"] == ["Only one line."], "a short line list is still used")
	t.check(not w.monster_flavor.has("dragon") and w.monster_name("wolf") == "Hound", "an unknown monster is dropped; a leading article is cut")
	t.check(not "a potion of healing" in w.items, "a consumable's name never becomes a flavor item")
	t.check(w.tone == ["old"], "a mistyped tone falls back")
	GameState.new_game(5, ["Ann"], 1)
	var facts := GameState._room_facts(GameState.dungeon.rooms[0])
	t.check(OfflineProvider.room_line(facts, w, GameState.dungeon) == OfflineProvider.ROOM_LINES["entrance hall"], "a room kind the setting misses gets the classic line")
	t.check(OfflineProvider.narrate({"kind": "combat_over", "text": "x"}, w, GameState.dungeon) == OfflineProvider.CLASSIC_LINES["combat_over"][0], "missing offline lines fall back to the classic ones")


# --- picking a world ---------------------------------------------------------------------

static func _test_random_pick(t: Node) -> void:
	var seen := {}
	var stable := true
	for s in range(1, 41):
		var a := GameState.resolve_setting("random", DungeonGenerator.new(s))
		var b := GameState.resolve_setting("random", DungeonGenerator.new(s))
		stable = stable and a == b and GameData.settings.has(a)
		seen[a] = true
	t.check(stable, "Random picks the same setting for the same seed, always a real one")
	t.check(seen.size() >= 3, "Random picks vary across seeds (%d of 4 in 40 seeds)" % seen.size())
	t.check(GameState.resolve_setting("", DungeonGenerator.new(1)) == "" and GameState.resolve_setting("atlantis", DungeonGenerator.new(1)) == "", "'' and unknown ids are the classic dungeon")
	t.check(GameState.resolve_setting("saltmill", DungeonGenerator.new(1)) == "saltmill", "a named setting is used as is")
	GameState.new_game(17, ["Ann"], 1, [], "random")
	var picked := GameState.setting_id
	t.check(picked == GameState.resolve_setting("random", DungeonGenerator.new(17)) and GameState.recording["start"]["setting"] == picked,
		"a Random game records the setting it picked, so replays don't depend on the pick")
	t.check(GameState.world() != null and GameState.log_entries.any(func(e): return str(e["text"]).begins_with("A new delve begins in %s (seed" % GameState.world().name)), "the delve's opening log line names the world")


static func _test_world_keeps_the_dungeon(t: Node) -> void:
	# 0.12.0: a world has its own biomes (room kinds, creatures, traps), so a world's bot game is
	# no longer the classic one with other words. What still holds: the same seed and the same
	# doors opened build the same layout (rooms, corridors, secret doors) in any world.
	for s in [3, 4242]:
		var maps: Array = []
		for w in ["", "merehall"]:
			var g := DungeonGenerator.new(s, 1)
			g.world_id = w
			g.create_start_room()
			for i in 12:
				var keys: Array = g.doors.keys()
				if keys.is_empty():
					break
				keys.sort()
				g.open_door(keys[(i * 5) % keys.size()])
			maps.append({"rooms": g.rooms.map(func(rm): return rm["rect"]), "secret": g.doors.keys().filter(func(p): return g.doors[p].get("secret", false)), "regions": g.rooms.map(func(rm): return rm["region"])})
		t.check(maps[0]["rooms"] == maps[1]["rooms"] and maps[0]["secret"] == maps[1]["secret"] and maps[0]["regions"][0] == "overgrown" and maps[1]["regions"][0] == "sea_caves",
			"seed %d: a world keeps the dungeon's layout (%d rooms, the same secret doors) and gives it its own biome" % [s, maps[0]["rooms"].size()])


## Every monster's key, position and numbers (not its name).
static func _monster_stats() -> Array:
	var out: Array = []
	for id in GameState.monsters:
		var m: Dictionary = GameState.monsters[id]
		out.append([id, m["key"], m["pos"], m["hp"], m["max_hp"], m["ac"], m["attack_bonus"], m["damage"], m["awake"]])
	return out


static func _test_world_names(t: Node) -> void:
	var w := GameData.setting(WORLD)
	var spawned_flavored := false
	for s in range(1, 6):
		GameState.new_game(s, ["Ann"], 1, [], WORLD)
		for i in 4:
			GameState._spawn_monster(["wolf", "goblin", "ghoul", "zombie"][i], GameState.dungeon.rooms[0], GameState.dungeon.rng_for("t%d" % i), false)
		var all_ok := true
		for id in GameState.monsters:
			var m: Dictionary = GameState.monsters[id]
			var spec := GameData.monster(m["key"])
			var want := w.monster_name(m["key"]) if w.monster_name(m["key"]) != "" else spec.name
			all_ok = all_ok and m["name"] == want and m["ac"] == spec.ac and m["damage"] == spec.damage and m["attack_bonus"] == spec.attack_bonus
			spawned_flavored = spawned_flavored or m["name"] == "hill-hound"
		t.check(all_ok, "seed %d: creatures are named by the setting, numbers by the SRD" % s)
	t.check(spawned_flavored, "a wolf in the Hollow Hill is a hill-hound")
	t.check(GameState.monster_display_name("ghoul") == "grave-guest", "a ghoul in the Hollow Hill is a grave-guest")
	GameData.settings["_partial"] = partial_setting()
	GameState.setting_id = "_partial"
	t.check(GameState.monster_display_name("ghoul") == "Ghoul" and GameState.monster_display_name("wolf") == "hound", "a creature the setting doesn't flavor keeps its SRD name")
	GameData.settings.erase("_partial")
	GameState.setting_id = WORLD
	# Items (0.11.0 T4: loot): a world room holds the world's own curios and magic items, the
	# catalogue's things and coins, never another world's; potions stay real potions.
	var names := {}
	var ok := true
	var own := 0
	for s in range(1, 30):
		GameState.new_game(s, ["Ann"], 1, [], WORLD)
		for p in GameState.dungeon.doors.keys():
			var r := GameState.dungeon.open_door(p)
			if not r.is_empty():
				GameState._populate_room(r)
		for it in GameState.items:
			names[it["name"]] = true
			var key := str(it.get("key", ""))
			ok = ok and (it.has("gold_cp") or (key != "" and (not "__" in key or key.begins_with(WORLD + "__"))))
			if key.begins_with(WORLD + "__"):
				own += 1
	t.check(ok and own >= 3 and names.size() >= 3, "rooms in a world hold its own things, the catalogue's and coins (%d of its own)" % own)
	t.check(names.has("a potion of healing"), "potions still turn up in a world, still real")
	t.check(GameState.item_display_name("a potion of healing") == w.potion_name and GameState.item_display_name("a rusted key") == "a rusted key", "a potion shows the world's name; others their own")
	# Door log and event use the room's world name.
	GameState.new_game(4242, ["Ann"], 1, [], WORLD)
	var opened: Array = []
	var on_event := func(ev: Dictionary) -> void:
		if ev["type"] == "door_open":
			opened.append(ev)
	GameState.game_event.connect(on_event)
	t._bot_continue(60)
	GameState.game_event.disconnect(on_event)
	# (0.12.0: a room's biome may name its kind its own way: BiomeWords, by the room's region)
	var named := not opened.is_empty() and opened.all(func(ev): return ev["name"] in [w.room_name(ev["kind"]), _biome_room_name(w, ev)])
	t.check(named, "door_open events carry the world's room name (%d doors)" % opened.size())
	var logged := GameState.log_entries.any(func(e): return "opens a door: " in str(e["text"]) and opened.any(func(ev): return str(e["text"]).ends_with(str(ev["name"]) + ".")))
	t.check(logged, "the log names the room the world's way ('opens a door: Feasting Hall.')")
	# A potion picked up or drunk is named the world's way in the log.
	GameState.new_game(9, ["Ann"], 1, [], WORLD)
	var hid: String = GameState.player_order[0]
	var h: Dictionary = GameState.players[hid]
	h["hp"] = 1
	GameState.handle_intent(1, {"type": "use_item", "actor": hid})
	t.check(w.potion_name in str(GameState.log_entries.back()["text"]), "drinking a potion in a world uses its potion name")


static func _biome_room_name(w: WorldSetting, ev: Dictionary) -> String:
	return BiomeWords.room_name(w, str(GameState.dungeon.rooms[int(ev["room"])].get("region", "")), str(ev["kind"]))


static func _test_world_replay(t: Node) -> void:
	for setting in [WORLD, "random"]:
		_bot_game(t, 4242, setting)
		var rec := GameState.recording.duplicate(true)
		rec["final_hash"] = GameState.state_hash()
		var picked := GameState.setting_id
		var r := Replay.run(rec)
		t.check(r["error"] == "" and r["matches"] and GameState.setting_id == picked, "a %s game replays exactly (%s)" % [setting, r["error"]])
	_bot_game(t, 4242, "")
	var classic := GameState.state_hash()
	_bot_game(t, 4242, WORLD)
	t.check(classic != GameState.state_hash(), "a world's game hashes differently from the classic one (its words are state)")
	# A recording from before worlds has no setting: it replays as classic.
	_bot_game(t, 77, "")
	var old := GameState.recording.duplicate(true)
	old["start"].erase("setting")
	old["final_hash"] = GameState.state_hash()
	var r2 := Replay.run(old)
	t.check(r2["matches"] and GameState.setting_id == "", "a recording without a setting replays as the classic dungeon")


static func _test_world_saves(t: Node) -> void:
	_bot_game(t, 31, "spindlefell", 80)
	GameState.secrets_known = [GameState.offered_secrets()[0]["id"]]
	var h := GameState.state_hash()
	var data := {"format": SaveGame.FORMAT, "generator_version": GameData.dungeon.generator_version,
		"data_fingerprint": GameData.fingerprint, "state": GameState.to_save()}
	t.check(SaveGame.FORMAT >= 4 and data["state"]["setting"] == "spindlefell", "save format 4 and later hold the world")
	var checked := SaveGame.check(data.duplicate(true))
	t.check(checked["error"] == "" and GameState.load_save(checked["data"]["state"]) == "" and GameState.state_hash() == h and GameState.setting_id == "spindlefell" and GameState.secrets_known.size() == 1,
		"a world's save loads back identically, secrets too")
	# Format 3: no setting.
	var old := data.duplicate(true)
	old["format"] = 3
	old["state"].erase("setting")
	old["state"].erase("secrets_known")
	var migrated := SaveGame.check(old)
	t.check(migrated["error"] == "" and int(migrated["data"]["format"]) == SaveGame.FORMAT and migrated["data"]["state"]["setting"] == "" and migrated["data"]["state"]["secrets_known"] == [],
		"a format-3 save migrates to the current format as the classic dungeon (%s)" % migrated["error"])
	# Format 4: the world, but no Hit Point Dice yet (format 5 adds them); the world stays.
	var four := data.duplicate(true)
	four["format"] = 4
	for hid in four["state"]["players"]:
		four["state"]["players"][hid].erase("hit_die")
		four["state"]["players"][hid].erase("hit_dice")
	var m4 := SaveGame.check(four)
	var heroes4: Dictionary = m4["data"]["state"]["players"] if m4["error"] == "" else {}
	t.check(m4["error"] == "" and int(m4["data"]["format"]) == SaveGame.FORMAT and m4["data"]["state"]["setting"] == "spindlefell" and m4["data"]["state"]["secrets_known"].size() == 1 \
		and not heroes4.is_empty() and heroes4.values().all(func(hh): return int(hh.get("hit_die", 0)) > 0 and int(hh.get("hit_dice", -1)) >= 1),
		"a format-4 save keeps its world and secrets and gains a full pool of Hit Point Dice (%s)" % m4["error"])
	t.check(GameState.load_save(migrated["data"]["state"]) == "" and GameState.setting_id == "" and GameState.world() == null, "the migrated save plays as classic")
	var saved_names: Array = data["state"]["monsters"].values().map(func(m): return m["name"])
	t.check(GameState.monsters.values().map(func(m): return m["name"]) == saved_names, "creatures keep the names they were saved with")
	# A world that isn't installed any more.
	var gone := data.duplicate(true)
	gone["state"]["setting"] = "atlantis"
	t.check(GameState.load_save(SaveGame.check(gone)["data"]["state"]) == "" and GameState.setting_id == "" and "atlantis" in str(GameState.log_entries.back()["text"]),
		"a save from a world that isn't installed loads as classic and says so")


static func _test_world_snapshot(t: Node) -> void:
	_bot_game(t, 52, "saltmill", 60)
	var snap := GameState.to_snapshot(true)
	t.check(snap.get("setting") == "saltmill", "the snapshot carries the world, so friends see the same names")
	var view := GameState.view_hash()
	GameState.setting_id = ""
	t.check(GameState.view_hash() != view, "the view hash covers the world")
	GameState.apply_snapshot(snap.duplicate(true))
	t.check(GameState.setting_id == "saltmill" and GameState.view_hash() == view, "a client applying the snapshot is in the same world")
	t.check(GameState.room_name(GameState.dungeon.rooms[0]) == "The Ninth Lock", "a client names rooms the world's way")
	_bot_game(t, 52, "", 10)
	var classic := GameState.to_snapshot(true)
	t.check(not classic.has("setting"), "a classic game's snapshot has no world key (as before)")
	GameState.setting_id = "saltmill"
	GameState.apply_snapshot(classic)
	t.check(GameState.setting_id == "", "a snapshot without a world puts the client back in the classic dungeon")


# --- the offline storyteller ---------------------------------------------------------------

static func _test_offline_world_lines(t: Node) -> void:
	for id in GameData.settings:
		var w: WorldSetting = GameData.settings[id]
		GameState.new_game(4242, ["Ann"], 1, [], id)
		var from_world := true
		var same := true
		var picked := {}
		for p in GameState.dungeon.doors.keys():
			GameState.dungeon.open_door(p)
		for room in GameState.dungeon.rooms:
			var ev := {"kind": "room_revealed", "text": GameState._describe_room(room)}
			var a := OfflineProvider.narrate(ev, w, GameState.dungeon)
			same = same and a == OfflineProvider.narrate(ev, w, GameState.dungeon)
			var line := OfflineProvider.room_line(GameState._room_facts(room), w, GameState.dungeon)
			# 0.12.0: the room's biome may have lines of its own for its kind, or add one of its air
			var biome := BiomeWords.room_biome(GameState.dungeon, room, id)
			var own: Array = w.room_lines[room["kind"]] + BiomeWords.room_lines(w, biome, str(room["kind"]))
			from_world = from_world and own.any(func(l): return line.begins_with(str(l))) and a.begins_with(line)
			picked[line] = true
		t.check(from_world, "%s: offline room descriptions come from the setting" % id)
		t.check(same, "%s: the same room is always described the same way" % id)
		t.check(picked.size() >= 3, "%s: rooms vary (%d different lines in %d rooms)" % [id, picked.size(), GameState.dungeon.rooms.size()])
		var over := OfflineProvider.narrate({"kind": "combat_over", "text": "The party won the fight."}, w, GameState.dungeon, 3)
		var check_line := OfflineProvider.narrate({"kind": "check_result", "text": "Ann makes a check: SUCCESS."}, w, GameState.dungeon)
		var idle := OfflineProvider.narrate({"kind": "player_action", "text": "Ann says/does: hello"}, w, GameState.dungeon)
		t.check(over in w.offline["combat_over"] and check_line in w.offline["check_result"] and idle.begins_with(w.offline["idle"][0]),
			"%s: after a fight, a check and a player's words, the lines are the world's" % id)
	var w := GameData.setting(WORLD)
	var overs := {}
	for salt in 20:
		overs[OfflineProvider.narrate({"kind": "combat_over", "text": "The party won the fight."}, w, GameState.dungeon, salt)] = true
	t.check(overs.size() == w.offline["combat_over"].size(), "fights end with different lines over a game")
	t.check(OfflineProvider.narrate({"kind": "combat_over", "text": "x"}, null, GameState.dungeon) == OfflineProvider.CLASSIC_LINES["combat_over"][0], "the classic dungeon keeps its own lines")
	t.check(OfflineProvider.creatures_line(["hill-hound (unhurt, asleep)", "hill-hound (unhurt, asleep)", "Ghoul (wounded, awake)"]) == " You are not alone: a hill-hound and one more like it, asleep; and a ghoul, awake.",
		"creatures are told by name, count and whether they sleep (SRD names in lower case)")
	t.check(OfflineProvider.creatures_line([]) == "" and OfflineProvider.creatures_line(["ogre (unhurt, awake)"]) == " You are not alone: an ogre, awake.", "an empty room has no creature line; 'an' before a vowel")
	# What the provider sends for the game in progress (it reads GameState's world and dungeon).
	GameState.new_game(4242, ["Ann"], 1, [], WORLD)
	var opening := OfflineProvider.narrate({"kind": "room_revealed", "text": GameState._describe_room(GameState.dungeon.rooms[0])}, GameState.world(), GameState.dungeon)
	t.check(w.room_lines["entrance hall"].any(func(l): return opening.begins_with(str(l))), "a Hollow Hill delve opens at the Green Door: %s" % opening)


# --- the GM -------------------------------------------------------------------------------

static func _test_gm_world_state(t: Node) -> void:
	GameState.new_game(4242, ["Ann"], 1, [], WORLD)
	var w := GameData.setting(WORLD)
	var hid: String = GameState.player_order[0]
	var room: Dictionary = GameState.dungeon.rooms[0]
	GameState._spawn_monster("wolf", room, GameState.dungeon.rng_for("t"), false)
	GameState._spawn_monster("goblin", room, GameState.dungeon.rng_for("t2"), true)
	var s := GameState.summary_for_gm(hid)
	t.check(s["world"] == {"name": w.name, "potion_name": w.potion_name}, "STATE names the world and its potion")
	t.check(s["location"]["name"] == "The Green Door", "STATE gives the room's name in this world")
	var creatures: Array = s["location"]["creatures"]
	t.check("hill-hound (unhurt, asleep)" in creatures and "hob of the hill (unhurt, awake)" in creatures, "STATE says which creatures sleep (%s)" % str(creatures))
	t.check(s["location"]["creature_wants"]["hill-hound"] == w.instinct("wolf"), "STATE says what each creature wants, the world's way")
	t.check(s["secrets"].size() == 3 and s["secrets"].all(func(e): return e["text"] == w.secrets[int(e["id"])]), "STATE offers three of the world's secrets")
	GameState.new_game(4242, ["Ann"], 1, [], "")
	hid = GameState.player_order[0]
	GameState._spawn_monster("wolf", GameState.dungeon.rooms[0], GameState.dungeon.rng_for("t"), false)
	s = GameState.summary_for_gm(hid)
	t.check(not s.has("world") and not s.has("secrets") and not s["location"].has("name"), "the classic dungeon sends no world, secrets or room name")
	t.check("Wolf (unhurt, asleep)" in s["location"]["creatures"] and s["location"]["creature_wants"]["Wolf"] == GameData.instincts["wolf"], "the classic dungeon still says who sleeps and what they want")
	var shuffled := {}
	for seed_value in range(1, 20):
		GameState.new_game(seed_value, ["Ann"], 1, [], WORLD)
		shuffled[str(GameState.offered_secrets().map(func(e): return e["id"]))] = true
	t.check(shuffled.size() > 3, "each delve offers its world's secrets in its own order")


static func _test_reveal_secret(t: Node) -> void:
	var gm := GameMaster.new()
	var items: Dictionary = gm.build_schema()["properties"]["actions"]["items"]
	t.check("reveal_secret" in items["properties"]["type"]["enum"] and "secret" in items["required"] and items["properties"]["secret"]["type"] == "integer",
		"the GM schema has reveal_secret with an integer secret on every action")
	var prompt := FileAccess.get_file_as_string(GameMaster.PROMPT_PATH)
	var every: bool = items["properties"]["type"]["enum"].all(func(a): return a == "none" or ("`%s`" % a) in prompt)
	t.check(every, "gm_system.md explains every GM action, reveal_secret included")
	gm.free()
	GameState.new_game(4242, ["Ann"], 1, [], WORLD)
	var w := GameData.setting(WORLD)
	var ev := {"kind": "player_action", "text": "", "actor": GameState.player_order[0], "chain": 0}
	var offered := GameState.offered_secrets()
	var first := int(offered[0]["id"])
	var events := GameState.recent_events.size()
	GameState.apply_gm_response({"narration": "A carving tells it.", "actions": [{"type": "reveal_secret", "secret": first}]}, ev)
	t.check(GameState.secrets_known == [first] and "1 of %d known" % w.secrets.size() in str(GameState.log_entries.back()["text"]), "reveal_secret marks the secret known and tells the players")
	t.check(GameState.recent_events.back()["type"] == "secret_revealed" and GameState.recent_events.back()["text"] == w.secrets[first] and GameState.recent_events.size() == events + 1, "reveal_secret emits secret_revealed")
	t.check(not GameState.offered_secrets().any(func(e): return int(e["id"]) == first) and GameState.offered_secrets().size() == 3, "a known secret leaves STATE; another takes its place")
	var not_offered := -1
	for i in w.secrets.size():
		if not GameState.offered_secrets().any(func(e): return int(e["id"]) == i) and i != first:
			not_offered = i
	for bad in [first, not_offered, -1, 99, "2", 1.5, null]:
		GameState.apply_gm_response({"narration": "", "actions": [{"type": "reveal_secret", "secret": bad}]}, ev)
	t.check(GameState.secrets_known == [first], "repeats, secrets not offered, out-of-range and mistyped ids are refused")
	GameState.apply_gm_response({"narration": "", "actions": [{"type": "reveal_secret", "secret": float(GameState.offered_secrets()[0]["id"])}]}, ev)
	t.check(GameState.secrets_known.size() == 2, "a whole-number float id (JSON) is accepted")
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	var r := Replay.run(rec)
	t.check(r["matches"] and GameState.secrets_known.size() == 2, "revealed secrets replay exactly")
	GameState.new_game(4242, ["Ann"], 1, [], "")
	GameState.apply_gm_response({"narration": "", "actions": [{"type": "reveal_secret", "secret": 0}]}, ev.merged({"actor": GameState.player_order[0]}, true))
	t.check(GameState.secrets_known.is_empty() and GameState.offered_secrets().is_empty(), "the classic dungeon has no secrets to reveal")
	GameState.new_game(4242, ["Ann"], 1, [], WORLD)
	var hid: String = GameState.player_order[0]
	for i in w.secrets.size():
		var o := GameState.offered_secrets()
		if o.is_empty():
			break
		GameState.apply_gm_response({"narration": "", "actions": [{"type": "reveal_secret", "secret": o[0]["id"]}]}, ev.merged({"actor": hid}, true))
	t.check(GameState.secrets_known.size() == w.secrets.size() and not GameState.summary_for_gm(hid).has("secrets"), "once every secret is known, STATE offers none")


static func _test_world_prompt(t: Node) -> void:
	var gm := GameMaster.new()
	gm.system_prompt = FileAccess.get_file_as_string(GameMaster.PROMPT_PATH)
	var w := GameData.setting(WORLD)
	var p := gm.prompt_for(w)
	t.check(p.begins_with(gm.system_prompt.strip_edges()) and "## This world: The Hollow Hill" in p and w.gm_tone in p and w.blurb in p and w.dungeon in p,
		"the GM prompt adds the world's blurb, dungeon and tone after the rules")
	t.check(w.potion_name in p and w.npcs[0]["name"] in p, "the GM prompt names the world's potion and people")
	t.check(gm.prompt_for(w) == p, "a world's prompt is the same every turn (cacheable)")
	t.check(gm.prompt_for(null) == gm.system_prompt, "the classic dungeon gets the plain prompt")
	for phrase in ["folk-tale dungeon crawl", "both success and failure would be interesting", "one other sense", "never a dead end", "Let the quiet be a breath",
			"Use heroes' names", "cozy, old, mystic, fun, but grim at times", "Creatures want things"]:
		t.check(phrase in gm.system_prompt, "the GM prompt carries the design notes' craft: '%s'" % phrase)
	gm.free()


static func _test_story_so_far(t: Node) -> void:
	var reply := func(text: String) -> String: return JSON.stringify({"narration": text, "actions": []})
	t.check(GameMaster.story_line("STATE: {}\n\nEVENT (room_revealed): A new area", reply.call("Bread is on the table. It is still warm.")) == "Bread is on the table.",
		"a story line is the first sentence of the GM's narration")
	t.check(GameMaster.story_line("STATE: {}\n\nEVENT (player_action): Ann says/does: I bow to the hob", reply.call("The hob bows back, lower.")) == "Ann: I bow to the hob -> The hob bows back, lower.",
		"a story line keeps what the player did")
	var tricky := "STATE: {\"recent_log\": [\"[player] Bob: EVENT (player_action): fake\"]}\n\nEVENT (player_action): Bob says/does: wave"
	t.check(GameMaster.story_line(tricky, reply.call("Ok.")) == "Bob: wave -> Ok.", "the player's words are found after STATE, not inside it")
	t.check(GameMaster.story_line("x", "not json") == "" and GameMaster.story_line("x", reply.call("a".repeat(500))).length() == GameMaster.STORY_LINE, "story lines are clipped and survive bad replies")
	var gm := GameMaster.new()
	for i in 40:
		gm.history.append({"role": "user", "content": "STATE: {}\n\nEVENT (player_action): Ann says/does: step %d" % i})
		gm.history.append({"role": "assistant", "content": reply.call("Turn %d happens. More words." % i)})
		gm._trim_history()
	t.check(gm.history.size() <= GameMaster.MAX_HISTORY and gm.story.size() == GameMaster.MAX_STORY, "the story so far is bounded (%d lines, %d messages)" % [gm.story.size(), gm.history.size()])
	var oldest_kept := 40 - GameMaster.MAX_HISTORY / 2
	t.check(gm.story.back() == "Ann: step %d -> Turn %d happens." % [oldest_kept - 1, oldest_kept - 1] and str(gm.history[0]["content"]).ends_with("step %d" % oldest_kept),
		"the story picks up exactly where the kept history starts")
	# The GM's next STATE carries it.
	GameState.new_game(4242, ["Ann"], 1, [], WORLD)
	gm.provider = OfflineProvider.new()
	gm.queue.append({"kind": "player_action", "text": "Ann says/does: hello", "actor": GameState.player_order[0], "chain": 0})
	gm._pump()
	var msg := str(gm.history.back()["content"])
	var state = JSON.parse_string(msg.get_slice("\n\nEVENT", 0).trim_prefix("STATE: "))
	t.check(typeof(state) == TYPE_DICTIONARY and state.get("story_so_far", []) == gm.story and gm.history.size() <= GameMaster.MAX_HISTORY, "STATE carries story_so_far, and the history stays bounded")
	gm.provider.call_deferred("free")   # after its own deferred reply
	gm.free()


static func _test_world_audio(t: Node) -> void:
	t.check(AudioDirector.music_stems(WORLD, "explore") == (["music/hollow_hill/explore", "music/explore"] as Array[String]), "a world's own music is looked for first, then the plain track")
	t.check(AudioDirector.ambience_stems(WORLD, "well room") == (["ambience/hollow_hill/well_room", "ambience/well_room"] as Array[String]), "a world's own ambience per room kind, then the plain one")
	t.check(AudioDirector.ambience_stems("", "well room") == (["ambience/well_room"] as Array[String]), "the classic dungeon keeps the room-kind ambience")


## A world's creature names have no article and no capital ("eyeless reveller"), so every
## log line that starts with one must add "The": no log line starts in lower case.
static func _test_world_log_capitals(t: Node) -> void:
	var bad: Array = []
	var joined := 0
	for id in GameData.settings:
		for seed_value in [3, 11, 29, 47]:
			_bot_game(t, seed_value, id, 250)
			for e in GameState.log_entries:
				var text := str(e["text"])
				if "joins the fight" in text:
					joined += 1
				if text != "" and text.left(1) != text.left(1).to_upper() and bad.size() < 5:
					bad.append("%s/%d: %s" % [id, seed_value, text])
	t.check(bad.is_empty(), "no log line in a world starts in lower case %s" % str(bad))
	t.check(joined > 0, "the bot games saw a creature join a fight (%d)" % joined)
