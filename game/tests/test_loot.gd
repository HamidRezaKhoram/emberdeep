class_name LootTests
extends RefCounted
## Loot and starting items (0.11.0 T4): the curio tables and world items, loot.json, rolls by depth,
## world and biome, Rare things only in the lair or behind a deep secret door, the lair's hoard on
## the end screen, rolled starting items (the same on every peer and in replays; every d20 row
## 2-8 % over 1,000 seeds), the creator's reroll. Run from test_main.gd: LootTests.run(self).

const WORLDS: Array[String] = ["hollow_hill", "merehall", "saltmill", "spindlefell"]


static func run(t: Node) -> void:
	_test_data(t)
	_test_world_entries(t)
	_test_world_file_items(t)
	_test_starting_items(t)
	_test_starting_rows(t)
	_test_starting_in_game(t)
	_test_kit_roll(t)
	_test_rolls(t)
	_test_rare_rule(t)
	_test_room_loot(t)
	_test_pickup(t)
	_test_hoard(t)
	_test_uncommon_measure(t)
	GameState.run_options = {}


# --- data -------------------------------------------------------------------------------------

static func _test_data(t: Node) -> void:
	var errs := GameData.load_all()
	t.check(errs.is_empty(), "loot: data loads without errors %s" % str(errs))
	t.check(Loot.problems().is_empty(), "loot: every key loot.json and the worlds name is a catalogue item %s" % str(Loot.problems()))
	t.check(Loot.bands.size() == 3 and Loot.band_for_depth(0) == "shallow" and Loot.band_for_depth(5) == "middle" and Loot.band_for_depth(30) == "deep",
		"loot: three depth bands, picked by the room's depth (%s)" % str(Loot.bands))
	t.check(Loot.tables.has("secret") and Loot.tables.has("lair") and int(Loot.tables["lair"]["from_depth"]) == -1, "loot: a secret table and the lair's hoard")
	var keys := {}
	var count := Loot.classic_curios.size()
	for c in Loot.classic_curios:
		keys[c["key"]] = true
	for id in WORLDS:
		var w: WorldSetting = GameData.settings[id]
		t.check(w.curios.size() == Loot.TABLE_MAX and w.items.size() == Loot.TABLE_MAX, "loot: %s has a d20 trinket table" % id)
		t.check(w.curios.all(func(c): return str(c["key"]).begins_with(id + "__") and str(c["name"]).length() <= WorldSetting.MAX_ITEM and str(c["text"]) != ""),
			"loot: %s's curios are keyed <world>__<key>, named in 48 characters, each with a line" % id)
		t.check(w.magic_items.size() >= 3 and w.magic_items.size() <= 5, "loot: %s has three to five magic items of its own (%d)" % [id, w.magic_items.size()])
		count += w.curios.size()
		for c in w.curios:
			keys[c["key"]] = true
		for m in w.magic_items:
			var value: int = int({"common": 100, "uncommon": 400, "rare": 4000}.get(str(m["rarity"]), -1))
			t.check(str(m["key"]).begins_with(id + "__") and int(m["value_gp"]) == int(value) and str(m["text"]) != "" and typeof(m["attunement"]) in [TYPE_BOOL, TYPE_STRING],
				"loot: %s: %s is in the SRD's format (rarity, attunement, value by rarity, text)" % [id, m["key"]])
		t.check(w.magic_items.any(func(m): return m["rarity"] == "rare"), "loot: %s has a Rare thing for its lair" % id)
	t.check(Loot.classic_curios.size() == Loot.TABLE_MAX, "loot: the classic dungeon has its own d20 table")
	t.check(count == 100 and keys.size() == 100, "loot: 100 curios in all, every key different (%d, %d)" % [count, keys.size()])
	for g in Loot.starting_gear:
		t.check(GameData.item(str(g["key"])).get("category", "") in ["gear", "weapon", "tool", "potion"], "loot: starting gear %s is SRD gear (or the Potion of Healing)" % g["key"])


static func _test_world_entries(t: Node) -> void:
	var c := GameData.item("hollow_hill__rowan_twist")
	t.check(c.get("name", "") == "a twist of rowan bound with red thread" and c.get("category", "") == "trinket" and c.get("rarity", "") == "mundane"
		and c.get("played", true) == false and int(c.get("row", 0)) == 2, "loot: a curio is a catalogue entry (trinket, mundane, its row)")
	var m := GameData.item("merehall__jarl_mantle")
	t.check(m.get("rarity", "") == "uncommon" and int(m.get("value_cp", 0)) == 40000 and m.get("as", "") == "cloak_of_protection" and m.get("played", false),
		"loot: a world item that plays as an SRD item is played when that item is (%s)" % str(m))
	t.check(not GameData.item("hollow_hill__rowan_ward").get("played", true), "loot: a world item with an effect of its own is not played yet")
	t.check(GameData.item("classic__rusted_key").get("name", "") == "a rusted key" and GameData.item("nowhere__x").is_empty(), "loot: classic curios too; unknown keys give {}")
	var uncommon := GameData.items_by({"rarity": "uncommon", "world": "saltmill"})
	t.check(not uncommon.is_empty() and uncommon.all(func(e): return str(e["key"]).begins_with("saltmill__")), "loot: items_by filters world items by world and rarity")


## A world file's items as bare names (before 0.11.0) still read; bad keys are reported.
static func _test_world_file_items(t: Node) -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GameData.SETTINGS_DIR + "hollow_hill.json"))
	raw["items"] = ["a dented gold cup", "an old shoe"]
	raw.erase("magic_items")
	var errs: Array[String] = []
	var w := WorldSetting.from_data(raw, "x.json", "hollow_hill", errs)
	t.check(errs.is_empty() and w.curios.size() == 2 and w.curios[0]["key"] == "hollow_hill__dented_gold_cup" and w.curios[1]["key"] == "hollow_hill__old_shoe",
		"loot: bare curio names still read, keyed from their words %s" % str(errs))
	raw["items"] = [{"key": "Bad Key", "name": "a thing"}, {"key": "ok", "name": "a thing"}, {"key": "ok", "name": "another"}]
	raw["magic_items"] = [{"key": "zap", "name": "Zap", "category": "laser", "rarity": "mythic", "attunement": 3, "value_gp": 1, "played": false, "text": "x"}]
	errs = []
	w = WorldSetting.from_data(raw, "x.json", "hollow_hill", errs)
	t.check(w.curios.size() == 1 and errs.size() >= 5, "loot: a bad key, a repeated key and a bad magic item are reported (%d)" % errs.size())
	var many: Array = []
	for i in 25:
		many.append({"key": "k%d" % i, "name": "a thing %d" % i})
	raw["items"] = many
	raw.erase("magic_items")
	errs = []
	w = WorldSetting.from_data(raw, "x.json", "hollow_hill", errs)
	t.check(w.curios.size() == Loot.TABLE_MAX and not errs.is_empty(), "loot: a table holds at most 20 rows")


# --- starting items -----------------------------------------------------------------------------

static func _test_starting_items(t: Node) -> void:
	var a := Loot.starting_items(42, 1, "fighter", "merehall")
	var b := Loot.starting_items(42, 1, "fighter", "merehall")
	t.check(a == b and a.size() == 2 and a[0]["what"] == "trinket" and a[1]["what"] == "gear", "loot: the same seed and place give the same trinket and gear (%s)" % str(a))
	t.check(str(a[0]["key"]).begins_with("merehall__") and Loot.starting_gear.any(func(g): return g["key"] == a[1]["key"]), "loot: the trinket is the world's, the gear the SRD table's")
	var differ := 0
	for i in 8:
		if Loot.starting_items(42, i, "fighter", "merehall") != a:
			differ += 1
	t.check(differ >= 6, "loot: heroes in other places roll their own (%d of 8 differ)" % differ)
	var classic := Loot.starting_items(42, 1, "wizard", "")
	t.check(str(classic[0]["key"]).begins_with("classic__"), "loot: the classic dungeon rolls on its own table")
	t.check(Loot.describe_starting(a) == "%s and %s" % [Loot.item_words(str(a[0]["key"])), Loot.item_words(str(a[1]["key"]), int(a[1]["n"]))],
		"loot: the rolled items in words (%s)" % Loot.describe_starting(a))


## Over 1,000 seeds every row of each d20 table comes up 2-8 % (each 5 % in theory), and each row of
## the gear table near its 10 %.
static func _test_starting_rows(t: Node) -> void:
	for world in WORLDS + [""]:
		var rows := {}
		var gear := {}
		for s in range(1, 1001):
			var r := Loot.starting_items(s, 0, "fighter", world)
			rows[int(r[0]["row"])] = int(rows.get(int(r[0]["row"]), 0)) + 1
			gear[int(r[1]["row"])] = int(gear.get(int(r[1]["row"]), 0)) + 1
		var lo := 1000
		var hi := 0
		for row in range(1, 21):
			lo = mini(lo, int(rows.get(row, 0)))
			hi = maxi(hi, int(rows.get(row, 0)))
		t.check(rows.size() == 20 and lo >= 20 and hi <= 80, "loot: %s: every row of the d20 comes up 2-8 %% over 1,000 seeds (%.1f-%.1f %%)" % [world if world != "" else "classic", lo / 10.0, hi / 10.0])
		var glo := 1000
		var ghi := 0
		for row in range(1, Loot.starting_gear.size() + 1):
			glo = mini(glo, int(gear.get(row, 0)))
			ghi = maxi(ghi, int(gear.get(row, 0)))
		t.check(gear.size() == Loot.starting_gear.size() and glo >= 60 and ghi <= 140, "loot: %s: every gear row near 10 %% (%.1f-%.1f %%)" % [world, glo / 10.0, ghi / 10.0])


## In a game: the rolled items are in each hero's inventory, the same on a peer (the snapshot)
## and in a replay; another seed rolls others.
static func _test_starting_in_game(t: Node) -> void:
	GameState.new_game(5151, ["Ann", "Bob", "Cy"], 1, [], "spindlefell")
	var heroes := {}
	var ok := true
	for i in GameState.player_order.size():
		var id: String = GameState.player_order[i]
		var h: Dictionary = GameState.players[id]
		var want := Loot.starting_items(5151, i, str(h["class_id"]), "spindlefell")
		ok = ok and h.get("rolled", []) == want.map(func(e): return {"key": str(e["key"]), "n": int(e["n"])})
		for e in want:
			ok = ok and Inventory.count(h, str(e["key"])) >= int(e["n"])
		heroes[id] = h["inventory"].duplicate()
	t.check(ok, "loot: each hero starts with the trinket and gear rolled for their place in the party")
	var texts: Array = GameState.log_entries.map(func(e): return str(e["text"]))
	var begins := texts.find(texts.filter(func(x): return x.begins_with("A new delve begins"))[0]) if texts.any(func(x): return x.begins_with("A new delve begins")) else -1
	var told := texts.filter(func(x): return "(rolled for you)" in x)
	t.check(told.size() == 3 and begins >= 0 and texts.find(told[0]) > begins, "loot: the log says what was rolled for each hero, after the delve's first line (%s)" % str(told))
	# a friend's peer: the snapshot carries the same inventories
	var snap: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_snapshot(true)))
	t.check(GameState.player_order.all(func(id): return JSON.stringify(snap["players"][id]["inventory"]) == JSON.stringify(JSON.parse_string(JSON.stringify(heroes[id])))), "loot: a peer sees the same rolled items")
	# a friend who joins later rolls for their own place, recorded like any join
	var dee := GameState.add_player("Dee", 2, {"class": "cleric"})
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	var dee_items: Array = GameState.players[dee]["inventory"].duplicate()
	var r := Replay.run(rec)
	t.check(r["error"] == "" and r["matches"] and GameState.players[dee]["inventory"] == dee_items, "loot: a replay rolls the same starting items (%s)" % r["error"])
	GameState.new_game(5152, ["Ann", "Bob", "Cy"], 1, [], "spindlefell")
	var same := GameState.player_order.all(func(id): return GameState.players[id]["inventory"] == heroes.get(id, []))
	t.check(not same, "loot: another seed rolls other items")


static func _test_kit_roll(t: Node) -> void:
	var ch := Character.choice({"class": "rogue", "kit_roll": 777})
	t.check(int(ch.get("kit_roll", 0)) == 777 and not Character.is_custom(ch) and Character.choice(ch) == ch, "loot: a choice keeps the creator's roll (not a hand-picked build)")
	for bad in [0, -3, 1.5, "7", Loot.KIT_ROLL_MAX + 1, null]:
		t.check(not Character.choice({"class": "rogue", "kit_roll": bad}).has("kit_roll"), "loot: a bad kit_roll (%s) is dropped" % str(bad))
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var rolled := Loot.reroll(ch, rng)
	t.check(int(rolled["kit_roll"]) != 777 and Loot.clean_kit_roll(rolled["kit_roll"]) > 0 and rolled["class"] == "rogue", "loot: reroll gives a new roll, the rest kept")
	var preview := Loot.choice_line(ch, "saltmill")
	var want := Loot.starting_items(0, 0, "rogue", "saltmill", 777)
	t.check(preview == "Rolled for you: %s." % Loot.describe_starting(want), "loot: the hero card shows what the roll gives in the world (%s)" % preview)
	t.check("trinket" in Loot.choice_line(ch, "random") and Loot.item_words(str(want[1]["key"]), int(want[1]["n"])) in Loot.choice_line(ch, "random"),
		"loot: with a random world the card names the gear and the trinket's row (%s)" % Loot.choice_line(ch, "random"))
	t.check("when the delve begins" in Loot.choice_line({"class": "rogue"}, "saltmill"), "loot: without a roll the card says it is rolled at the start")
	var lines := Loot.choice_lines(ch, "saltmill")
	t.check(lines.size() == 2 and lines[0] == "Trinket (d20: %d): %s" % [int(want[0]["row"]), Loot.item_words(str(want[0]["key"]))] and lines[1].begins_with("Gear (d10: "),
		"loot: the creator's Done step lists each roll with its die (%s)" % str(lines))
	t.check(Loot.item_words("healers_kit") == "a healer's kit" and Loot.item_words("torch", 3) == "3 torches",
		"loot: catalogue names read in a sentence (%s, %s)" % [Loot.item_words("healers_kit"), Loot.item_words("torch", 3)])
	# the roll decides, whatever the seed or place
	GameState.new_game(31, ["Ann"], 1, [ch], "saltmill")
	var a: Dictionary = GameState.players[GameState.player_order[0]]
	GameState.new_game(32, ["Zed", "Ann"], 1, [{}, ch], "saltmill")
	var b: Dictionary = GameState.players[GameState.player_order[1]]
	t.check(a["rolled"] == want.map(func(e): return {"key": str(e["key"]), "n": int(e["n"])}) and b["rolled"] == a["rolled"], "loot: a hero with a creator's roll starts with exactly what the card showed")


# --- loot ---------------------------------------------------------------------------------------

static func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r


static func _test_rolls(t: Node) -> void:
	var a := Loot.roll_with(_rng(5), "lair", "merehall", "", 3)
	t.check(a == Loot.roll_with(_rng(5), "lair", "merehall", "", 3), "loot: the same RNG rolls the same finds")
	t.check(a.filter(func(f): return f.has("gold_cp")).size() >= 2 and a.size() >= 4, "loot: the hoard holds its coins and its finds (%s)" % str(a))
	var shapes_ok := true
	var kinds := {}
	var potions := 0
	var rooms := 4000
	for s in rooms:
		for f in Loot.roll_with(_rng(s), "shallow", "hollow_hill", "", 1):
			shapes_ok = shapes_ok and ((f.has("gold_cp") and int(f["gold_cp"]) > 0) or (f.has("key") and not GameData.item(str(f["key"])).is_empty() and int(f["n"]) >= 1))
			var k := "coins" if f.has("gold_cp") else (str(f["key"]).get_slice("__", 0) if "__" in str(f["key"]) else Loot.rarity_of(str(f["key"])))
			kinds[k] = int(kinds.get(k, 0)) + 1
			if str(f.get("key", "")) == "potion_of_healing":
				potions += 1
	t.check(shapes_ok, "loot: every find is {key, n} of a catalogue item or {gold_cp}")
	t.check(kinds.has("coins") and kinds.has("mundane") and kinds.has("hollow_hill") and kinds.has("common") and kinds.has("uncommon"),
		"loot: a band holds coins, gear, the world's things and magic (%s)" % str(kinds))
	var rate := float(potions) / rooms
	t.check(rate > 0.035 and rate < 0.065, "loot: about one room in twenty holds a potion, as before 0.11.0 (%.3f)" % rate)
	# world and biome filters
	var classic_world := 0
	for s in 2000:
		for f in Loot.roll_with(_rng(s), "deep", "", "", 3):
			if "__" in str(f.get("key", "")) and not str(f["key"]).begins_with("classic__"):
				classic_world += 1
	t.check(classic_world == 0, "loot: the classic dungeon finds no world's items")
	Loot.tables["test_filters"] = {"from_depth": -1, "chance": 1.0, "finds": "1", "always": [], "entries": [
		{"kind": "coins", "dice": "1d4", "unit": "cp", "weight": 1, "biome": ["green"]},
		{"kind": "item", "keys": ["rope"], "n": "1", "weight": 1, "world": ["merehall"]},
		{"kind": "item", "keys": ["torch"], "n": "1", "weight": 1}]}
	var seen := {}
	for s in 200:
		for f in Loot.roll_with(_rng(s), "test_filters", "saltmill", "", 1):
			seen[str(f.get("key", "coins"))] = true
	t.check(seen.keys() == ["torch"], "loot: an entry for another world or a biome the room hasn't is never drawn (%s)" % str(seen.keys()))
	seen.clear()
	for s in 200:
		for f in Loot.roll_with(_rng(s), "test_filters", "merehall", "green", 1):
			seen[str(f.get("key", "coins"))] = true
	t.check(seen.size() == 3, "loot: in its world and biome it is (%s)" % str(seen.keys()))
	Loot.tables.erase("test_filters")


## Rare things only in the lair, or behind a secret door from dungeon level 3.
static func _test_rare_rule(t: Node) -> void:
	var rare := {}
	for band in ["shallow", "middle", "deep", "secret", "lair"]:
		for level in range(1, 6):
			var n := 0
			for s in 600:
				for f in Loot.roll_with(_rng(s * 7 + level), band, "hollow_hill", "", level):
					if f.has("key") and Loot.is_rare(str(f["key"])):
						n += 1
			rare["%s@%d" % [band, level]] = n
	var outside := 0
	for band in ["shallow", "middle", "deep"]:
		for level in range(1, 6):
			outside += int(rare["%s@%d" % [band, level]])
	t.check(outside == 0, "loot: no Rare thing in an ordinary room at any level")
	t.check(int(rare["secret@1"]) == 0 and int(rare["secret@2"]) == 0, "loot: none behind a secret door on levels 1-2")
	t.check(int(rare["secret@3"]) > 0 and int(rare["lair@1"]) > 0 and int(rare["lair@3"]) > 0, "loot: Rare things behind a secret door from level 3, and in the lair (%s)" % str(rare))
	# in whole games: rooms opened on the first two levels hold nothing Rare, secret doors included
	var found := 0
	for s in range(1, 21):
		GameState.run_options = {"run_length": "standard"}
		GameState.new_game(s, ["Ann", "Bob"], 1, [], WORLDS[s % WORLDS.size()])
		for p in GameState.dungeon.doors.keys():
			var room := GameState.dungeon.open_door(p)
			if not room.is_empty():
				GameState._populate_room(room)
		found += GameState.items.filter(func(it): return it.has("key") and Loot.is_rare(str(it["key"]))).size()
	t.check(found == 0, "loot: 20 first levels, every door opened: nothing Rare (%d)" % found)


static func _test_room_loot(t: Node) -> void:
	var a := _open_all(808, "merehall")
	var b := _open_all(808, "merehall")
	t.check(a == b and not a.is_empty(), "loot: the same seed and doors lay the same loot in the same places (%d finds)" % a.size())
	t.check(_open_all(809, "merehall") != a, "loot: another seed, other loot")
	var shaped := true
	for it in GameState.items:
		shaped = shaped and it.has("id") and it.has("pos") and str(it["name"]).length() <= WorldSetting.MAX_ITEM \
			and ((it.has("key") and int(it["n"]) >= 1) or it.has("gold_cp"))
	t.check(shaped, "loot: floor items carry {id, name, pos} and {key, n} or {gold_cp}")
	var rid := -1
	for it in GameState.items:
		rid = GameState.dungeon.room_at(it["pos"])
		if rid >= 0:
			break
	var listed := Loot.room_loot(GameState, rid)
	t.check(not listed.is_empty() and listed.all(func(e): return e.has("at") and e["at"].size() == 2 and (e.has("key") or e.has("gold_cp"))),
		"loot: room_loot gives the contract's shape (%s)" % str(listed.slice(0, 2)))
	# roll() is the room's own: rolling again changes nothing
	t.check(Loot.roll(GameState, 3, "middle", "merehall", "") == Loot.roll(GameState, 3, "middle", "merehall", ""), "loot: roll is deterministic for a room and table")
	# a world's game replays with its loot
	_bot_walk(t, 4343, "saltmill")
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	var r := Replay.run(rec)
	t.check(r["error"] == "" and r["matches"], "loot: a game with loot replays exactly (%s)" % r["error"])


static func _open_all(seed_value: int, world: String) -> Array:
	GameState.new_game(seed_value, ["Ann", "Bob"], 1, [], world)
	for p in GameState.dungeon.doors.keys():
		var room := GameState.dungeon.open_door(p)
		if not room.is_empty():
			GameState._populate_room(room)
	return GameState.items.map(func(it): return [it["pos"], it.get("key", ""), it.get("gold_cp", 0), it.get("n", 0)])


static func _bot_walk(t: Node, seed_value: int, world: String) -> void:
	GameState.new_game(seed_value, ["Ann", "Bob"], 1, [], world)
	for i in 250:
		if GameState.game_over:
			return
		var id: String = t._bot_actor()
		if id.is_empty():
			return
		t._bot_step(id)


static func _test_pickup(t: Node) -> void:
	GameState.new_game(77, ["Ann"], 1, [], "hollow_hill")
	var h: Dictionary = GameState.players[GameState.player_order[0]]
	var room: Dictionary = GameState.dungeon.rooms[0]
	var ids := Loot.place(GameState, room, [{"gold_cp": 1234}, {"key": "hollow_hill__guest_cup", "n": 1}], GameState.dungeon.rng_for("t"))
	t.check(ids.size() == 2 and ids.all(func(i): return i != ""), "loot: place lays finds on the floor")
	var coin: Dictionary = GameState.items.filter(func(it): return it["id"] == ids[0])[0]
	t.check(coin["name"] == "coins (12 gp 3 sp 4 cp)", "loot: coins read as gold and the rest (%s)" % coin["name"])
	var before := Inventory.gold(h)
	for it in GameState.items.filter(func(it): return it["id"] in ids):
		h["pos"] = it["pos"]
		GameState._pick_up_items(h)
	t.check(Inventory.gold(h) == before + 1234 and Inventory.count(h, "hollow_hill__guest_cup") == 1, "loot: picking up coins and an item (T2's floor items and walk_over)")


static func _test_hoard(t: Node) -> void:
	GameState.debug_enabled = true
	GameState.run_options = {"run_length": "short"}
	GameState.new_game(11, ["Ann", "Bob", "Cy"], 1, [], "hollow_hill")
	RunTests._grow_until(func(): return GameState.dungeon.stairs != DungeonGenerator.NO_STAIRS)
	GameState._descend(GameState.players[GameState.player_order[0]])
	RunTests._grow_until(func(): return GameState.dungeon.lair_room >= 0)
	var hoard: Array = GameState.run_state.get("hoard", [])
	t.check(hoard.size() >= 4 and hoard.filter(func(f): return f.has("gold_cp")).size() >= 2, "loot: the lair holds its hoard (%s)" % str(hoard))
	var lair_room: int = GameState.dungeon.lair_room
	t.check(hoard.all(func(f): return GameState.items.any(func(it): return it["id"] == f["id"] and GameState.dungeon.room_at(it["pos"]) == lair_room)),
		"loot: the hoard lies on the lair's floor")
	# take one, then end the delve: the facts list the hoard, what was taken marked
	var h: Dictionary = GameState.players[GameState.player_order[0]]
	var first: Dictionary = GameState.items.filter(func(it): return it["id"] == hoard[0]["id"])[0]
	h["pos"] = first["pos"]
	GameState._pick_up_items(h)
	var events: Array = []
	var grab := func(ev): events.append(ev.duplicate(true))
	GameState.game_event.connect(grab)
	var boss := str(GameState.run_state.get("boss", ""))
	GameState._wake(boss, "notices Ann")
	GameState._start_combat()
	for id in GameState.monsters.keys():
		GameState.monsters[id]["hp"] = 0
		GameState._monster_fell_check(GameState.monsters[id])
	GameState.game_event.disconnect(grab)
	var over: Array = events.filter(func(e): return e["type"] == "delve_over")
	var facts: Array = over[0].get("hoard", []) if not over.is_empty() else []
	t.check(facts.size() == hoard.size() and facts[0]["taken"] and facts.slice(1).all(func(f): return not f["taken"]) and facts.all(func(f): return str(f["name"]) != ""),
		"loot: delve_over carries the hoard, with what was taken (%s)" % str(facts))
	var screen := EndScreen.new()
	screen.show_delve(over[0] if not over.is_empty() else {})
	var text := ""
	for c in screen.lines_box.get_children():
		if c is RichTextLabel:
			text += (c as RichTextLabel).get_parsed_text() + "\n"
	t.check("The hoard" in text and str(facts[0]["name"]) in text, "loot: the end screen lists the hoard")
	screen.free()
	var line := Loot.hoard_line([{"gold_cp": 4800, "taken": false}, {"gold_cp": 8000, "taken": false}, {"key": "x", "name": "a rose", "rarity": "rare", "taken": true},
		{"key": "y", "name": "a cup", "rarity": "mundane", "taken": false}])
	t.check(line == "Taken: a rose (rare). Left behind: 128 gp, a cup.", "loot: the hoard's line sums its coins and marks rarities from Uncommon (%s)" % line)
	GameState.debug_enabled = false
	GameState.run_options = {}


## The bot measure's own counter: Uncommon things per hero picked up (playtest summary).
static func _test_uncommon_measure(t: Node) -> void:
	var games := [{"size": 2, "uncommon_found": 3, "rare_early": 0}, {"size": 3, "uncommon_found": 4, "rare_early": 0}]
	var line := Playtest.loot_line(games)
	t.check("Uncommon per hero" in line and "1.4" in line, "loot: the playtest summary counts Uncommon things per hero (%s)" % line)
