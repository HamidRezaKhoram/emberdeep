class_name BiomeTests
extends RefCounted
## Biomes (0.12.0 T1, scripts/world/biomes.gd, data/rules/biomes.json, each world's `biomes`):
## which biome a level is (the same in three runs, on every peer, the contract's mapping), the
## data (every world at least three biomes with weights, names and lines from biomes.json, valid
## palettes, sounds), the loader's errors and warnings, the weighted pick (one draw), the room,
## trap and door weights in the generator, a v2 map rebuilt tile for tile (saves migrate), every
## biome's encounters within the SRD 5.2.1 XP budget for party levels 1-5, the creature weights
## showing, biome_changed on the stairs and in replays, the loot's biome gear, the dev jump.
## Run from test_main.gd: BiomeTests.run(self).

const WORLDS: Array[String] = ["", "hollow_hill", "merehall", "saltmill", "spindlefell"]
const CONTRACT := {
	"": ["cellars", "overgrown", "mines", "crypt", "fungal_deep"],
	"hollow_hill": ["root_hollows", "barrows", "under_court"],
	"merehall": ["howes", "sea_caves", "drowned_hall"],
	"saltmill": ["ice_graves", "black_river", "mill_deeps"],
	"spindlefell": ["old_workings", "warrens", "sump"],
}


static func run(t: Node) -> void:
	_test_data(t)
	_test_loader_checks(t)
	_test_which_biome(t)
	_test_peers(t)
	_test_pick(t)
	_test_room_and_door_weights(t)
	_test_v2_rebuild(t)
	_test_encounters(t)
	_test_creature_weights(t)
	_test_biome_changed(t)
	_test_loot(t)
	_test_jump_biome(t)
	_test_integration_seams(t)
	GameState.run_options = {}
	GameState.debug_enabled = false


# --- data ------------------------------------------------------------------------------------

static func _test_data(t: Node) -> void:
	var errs := GameData.load_all()
	t.check(errs.is_empty(), "biomes: the data loads without errors %s" % str(errs))
	t.check(Biomes.warnings.is_empty() and Biomes.skipped.is_empty(),
		"biomes: no monster weight is skipped: every creature a biome names exists (0.12.0 integration; %s)" % ", ".join(Biomes.skipped))
	# 0.12.0 integration: T5's biome_only creatures come only through the biomes that name them.
	var named := {}
	for w in [""] + GameData.settings.keys():
		for id in Biomes.all_for(str(w)):
			for k in Biomes.info(id, str(w))["monster_weights"]:
				if float(Biomes.info(id, str(w))["monster_weights"][k]) > 0.0:
					named[k] = true
	var only: Array = GameData.monsters.keys().filter(func(k): return GameData.monsters[k].biome_only)
	var unnamed: Array = only.filter(func(k): return not named.has(k))
	t.check(only.size() >= 10 and unnamed.is_empty() and only.all(func(k): return not GameData.in_common_pool(k)),
		"biomes: every biome-only creature (%d) is named by a biome's weights and never in the common pool %s" % [only.size(), str(unnamed)])
	for id in CONTRACT[""]:
		var e := Biomes.info(id)
		t.check(not e.is_empty() and str(e["name"]) != "" and str(e["line"]) != "", "biomes: the shared biome %s has a name and a line in biomes.json" % id)
	for w in WORLDS:
		var all := Biomes.all_for(w)
		var weighted := all.filter(func(id): return not Biomes.info(id, w)["monster_weights"].is_empty() and not Biomes.info(id, w)["room_weights"].is_empty())
		t.check(weighted.size() >= 3, "biomes: %s has %d biomes with room and creature weights (at least 3)" % [w if w != "" else "the classic dungeon", weighted.size()])
		var bad: Array = []
		for id in all:
			var e := Biomes.info(id, w)
			for k in Biomes.PALETTE_KEYS:
				if not Color.html_is_valid(str(e["palette"].get(k, ""))):
					bad.append("%s palette %s" % [id, k])
			if str(e["name"]) == "" or str(e["music"]) == "" or str(e["ambience"]) == "":
				bad.append("%s name or sound" % id)
			if e["trap_weights"].is_empty() or e["dressing"].is_empty():
				bad.append("%s traps or dressing" % id)
		t.check(bad.is_empty(), "biomes: every biome of %s has a full palette, a name, music, ambience, trap weights and dressing %s" % [w if w != "" else "classic", str(bad)])
	for w in CONTRACT:
		if w != "":
			t.check(Biomes.world_own.get(w, []) == CONTRACT[w], "biomes: %s's own biomes are the contract's, in level order (%s)" % [w, str(Biomes.world_own.get(w, []))])
	var ids := {}
	for w in WORLDS:
		for id in Biomes.all_for(w):
			ids[id] = true
	t.check(ids.size() == 17, "biomes: 17 biome ids in all (5 shared, 3 per world) (%d)" % ids.size())
	t.check(ids.keys().all(func(id): return WorldSetting.is_valid_id(str(id))), "biomes: every id is lower_snake_case")
	t.check(Biomes.info("nowhere").is_empty() and Biomes.info("barrows", "hollow_hill")["world"] == "hollow_hill" and Biomes.info("barrows")["world"] == "hollow_hill",
		"biomes: info() of an unknown id is {}; a world's own biome is found with or without its world")
	var copy := Biomes.info("mines")
	copy["monster_weights"]["goblin"] = 999.0
	t.check(float(Biomes.info("mines")["monster_weights"].get("goblin", 0)) != 999.0, "biomes: info() hands out a copy (the rules' own entry can't be changed through it)")


static func _test_loader_checks(t: Node) -> void:
	var errs: Array[String] = []
	var r := GameData._Reader.new({
		"palette": {"floor": "not a colour", "wall": "#000000", "accent": "#111111", "torch": "#222222", "remembered": "#333333"},
		"room_weights": {"ballroom": 2, "crypt": 3},
		"monster_weights": {"dragon": 3, "goblin": 2, "owlbear": 1, "violet_fungus": 4},
		"trap_weights": {"boulder": 1, "hidden_pit": 2},
		"door_weights": {"locked": 1, "trapped": 2},
		"music": "Bad Name", "ambience": "ok_name", "dressing": ["roots"]}, "test.biome", errs)
	var had_violet := GameData.monsters.has("violet_fungus")
	var warn_before := Biomes.warnings.size()
	var e := Biomes._read_entry(r, "test_biome", true)
	var joined := "\n".join(errs)
	t.check(joined.contains("ballroom") and joined.contains("dragon") and joined.contains("owlbear") and joined.contains("boulder") and joined.contains("not a colour") and joined.contains("Bad Name"),
		"biomes: an unknown room kind, monster key, lair creature, trap, colour and sound name are errors (%s)" % joined)
	t.check(not joined.contains("violet_fungus") and (had_violet or Biomes.warnings.size() == warn_before + 1),
		"biomes: a candidate creature (biomes.json candidates) that isn't in monsters.json yet is a warning, not an error; violet_fungus is in")
	t.check(e["room_weights"] == {"crypt": 3.0} and e["monster_weights"].has("goblin") and not e["monster_weights"].has("dragon") and e["trap_weights"] == {"hidden_pit": 2.0}
		and e["music"] == "test_biome" and e["palette"]["floor"] == Biomes.DEFAULT_PALETTE["floor"], "biomes: what is wrong is left out or replaced by its default")
	GameData.load_all()   # the warnings as loaded


# --- which biome -----------------------------------------------------------------------------

static func _test_which_biome(t: Node) -> void:
	var classic_ok := true
	var worlds_ok := true
	var same := true
	var choice := {}
	for w in WORLDS:
		for s in range(1, 81):
			for lv in range(1, 9):
				var a := Biomes.of(w, lv, s * 7919)
				same = same and a == Biomes.of(w, lv, s * 7919) and a == Biomes.of(w, lv, s * 7919)
				if w == "":
					classic_ok = classic_ok and a == CONTRACT[""][mini(lv, 5) - 1]
				elif lv <= 3:
					worlds_ok = worlds_ok and a == CONTRACT[w][lv - 1]
				elif lv == 4:
					worlds_ok = worlds_ok and a in ["overgrown", "mines"]
					choice[a] = int(choice.get(a, 0)) + 1
				else:
					worlds_ok = worlds_ok and a == "fungal_deep"
	t.check(same, "biomes: the biome of every (world, level, seed) is the same in three runs (5 worlds x 80 seeds x 8 levels)")
	t.check(classic_ok, "biomes: classic: level 1 cellars, 2 overgrown, 3 mines, 4 crypt, 5 and below fungal deep")
	t.check(worlds_ok, "biomes: a world: levels 1-3 its own three, level 4 overgrown or mines, 5 and below fungal deep")
	t.check(int(choice.get("overgrown", 0)) > 80 and int(choice.get("mines", 0)) > 80, "biomes: a world's level 4 is overgrown or mines by the seed, both often (%s)" % str(choice))
	# rooms carry their level's biome, start room, landing and lair included
	var regions_ok := true
	for w in WORLDS:
		for lv in [0, 1, 2, 3]:
			var g := Run.generator("standard", 4242, lv)
			g.world_id = w
			g.create_start_room()
			_open_some(g, 12)
			var want := Biomes.of(w, lv + 1, 4242)
			regions_ok = regions_ok and g.biome() == want and g.rooms.all(func(rm): return str(rm["region"]) == want)
	t.check(regions_ok, "biomes: every room of a level (the start, the landing, the lair) carries the level's biome as its region")


static func _open_some(g: DungeonGenerator, n: int) -> void:
	for i in n:
		if g.doors.is_empty():
			return
		var keys: Array = g.doors.keys()
		keys.sort()
		g.open_door(keys[(i * 5) % keys.size()])


static func _test_peers(t: Node) -> void:
	# a peer's copy of the map (DungeonGenerator.to_dict(true), as GameState's snapshot sends it)
	var g := DungeonGenerator.new(9090, 1)
	g.world_id = "saltmill"
	g.create_start_room()
	_open_some(g, 10)
	var peer := DungeonGenerator.new(9090, 1)
	peer.from_dict(g.to_dict(true))
	var same := peer.rooms.size() == g.rooms.size()
	for i in mini(peer.rooms.size(), g.rooms.size()):
		same = same and str(peer.rooms[i]["region"]) == str(g.rooms[i]["region"])
	peer.world_id = "saltmill"
	t.check(same and peer.biome() == "black_river" and str(peer.rooms[0]["region"]) == "black_river", "biomes: a peer's copy of the map has every room's region, and works out the same biome")
	# a peer's GameState from the host's snapshot
	_party(5150, "merehall")
	var snap: Dictionary = GameState.to_snapshot(true)
	var host_regions: Array = GameState.dungeon.rooms.map(func(rm): return str(rm["region"]))
	GameState.apply_snapshot(snap, true)
	t.check(GameState.dungeon.rooms.map(func(rm): return str(rm["region"])) == host_regions and GameState.dungeon.biome() == "howes",
		"biomes: a snapshot carries the regions and the biome to every peer")


# --- weights -----------------------------------------------------------------------------------

static func _test_pick(t: Node) -> void:
	var options := ["a", "b", "c", "d", "e"]
	var even_same := true
	for s in 200:
		var r1 := RandomNumberGenerator.new()
		r1.seed = s
		var r2 := RandomNumberGenerator.new()
		r2.seed = s
		even_same = even_same and Biomes.pick(r1, options, {}) == options[r2.randi() % options.size()] and r1.state == r2.state
	t.check(even_same, "biomes: no weights is the even pick it replaces, draw for draw")
	var one_draw := true
	var counts := {}
	for s in 4000:
		var r1 := RandomNumberGenerator.new()
		r1.seed = s
		var r2 := RandomNumberGenerator.new()
		r2.seed = s
		var x: String = Biomes.pick(r1, options, {"a": 6.0, "b": 0.0}, 1.0)
		r2.randi()
		one_draw = one_draw and r1.state == r2.state
		counts[x] = int(counts.get(x, 0)) + 1
	t.check(one_draw, "biomes: a weighted pick takes exactly one draw (a randi(), as the even pick)")
	t.check(not counts.has("b") and int(counts["a"]) > 2450 and int(counts["a"]) < 2850 and int(counts.get("c", 0)) > 300,
		"biomes: weights 6 : 0 : 1 : 1 : 1 come up about 6/9, never, 1/9 each (%s)" % str(counts))
	var r := RandomNumberGenerator.new()
	t.check(Biomes.pick(r, ["x", "y"], {"x": 0.0, "y": 0.0}) in ["x", "y"] and Biomes.pick(r, [], {"x": 1.0}) == null, "biomes: all weights 0 is even; no options is null")
	var odds := Biomes.door_odds({"locked": 0.12, "trapped": 0.06, "secret": 0.08}, "mines")
	t.check(absf(float(odds["locked"]) + float(odds["trapped"]) - 0.18) < 0.0001 and float(odds["secret"]) == 0.08 and float(odds["trapped"]) > 0.06,
		"biomes: door weights share out the band's locked + trapped odds (the mines: more traps), secret odds unchanged (%s)" % str(odds))


static func _test_room_and_door_weights(t: Node) -> void:
	var kinds := {}
	var traps := {}
	var locks := {}
	for id in ["cellars", "crypt", "mines", "overgrown"]:
		kinds[id] = {}
		traps[id] = {}
		locks[id] = [0, 0]
	for s in range(1, 41):
		for lv in range(0, 4):
			var g := DungeonGenerator.new(s * 31, lv)
			g.create_start_room()
			_open_some(g, 14)
			var b := g.biome()
			for rm in g.rooms:
				kinds[b][rm["kind"]] = int(kinds[b].get(rm["kind"], 0)) + 1
			for p in g.doors:
				var rec: Dictionary = g.doors[p]
				if str(rec.get("trap", "")) != "":
					traps[b][rec["trap"]] = int(traps[b].get(rec["trap"], 0)) + 1
					locks[b][1] += 1
				elif rec.get("lock", false):
					locks[b][0] += 1
	var share := func(b: String, k: String) -> float:
		var total: int = kinds[b].values().reduce(func(a, x): return a + int(x), 0)
		return float(kinds[b].get(k, 0)) / maxf(1.0, float(total))
	t.check(share.call("cellars", "storeroom") > 2.0 * share.call("crypt", "storeroom") and share.call("crypt", "crypt") > 2.5 * share.call("cellars", "crypt")
		and share.call("overgrown", "kennel") > share.call("cellars", "kennel"),
		"biomes: room kinds follow the biome (storerooms in the cellars, crypts in the crypt, kennels in the overgrown level) (cellars storeroom %.2f, crypt crypt %.2f)" % [share.call("cellars", "storeroom"), share.call("crypt", "crypt")])
	var mine_traps: Dictionary = traps["mines"]
	var total_mine: int = mine_traps.values().reduce(func(a, x): return a + int(x), 0)
	t.check(total_mine > 0 and float(mine_traps.get("collapsing_roof", 0)) / total_mine > 0.45, "biomes: falling rocks (Collapsing Roof) are most of the mines' traps (%s)" % str(mine_traps))
	var pits: int = int(traps["overgrown"].get("hidden_pit", 0)) + int(traps["overgrown"].get("spiked_pit", 0))
	var total_green: int = traps["overgrown"].values().reduce(func(a, x): return a + int(x), 0)
	t.check(total_green > 0 and float(pits) / total_green > 0.6, "biomes: pits are most of the overgrown level's traps (%s)" % str(traps["overgrown"]))
	t.check(float(locks["overgrown"][1]) / maxf(1.0, locks["overgrown"][0]) > float(locks["cellars"][1]) / maxf(1.0, locks["cellars"][0]),
		"biomes: the overgrown level has more traps per lock than the cellars (%s vs %s)" % [str(locks["overgrown"]), str(locks["cellars"])])


## A v3 map is the v2 map with biomes: the same tiles once the door records agree, the same
## secret doors, the same rooms (only kinds relabelled); so a v2 save migrates and loads.
static func _test_v2_rebuild(t: Node) -> void:
	var same := true
	for s in range(1, 31):
		for w in ["", "spindlefell"]:
			var v3 := DungeonGenerator.new(s * 101, s % 3)
			v3.world_id = w
			var v2 := DungeonGenerator.new(s * 101, s % 3)
			v2.world_id = w
			v2.biome_rules = false
			v3.create_start_room()
			v2.create_start_room()
			for i in 16:
				var keys: Array = v2.doors.keys()
				if keys.is_empty():
					break
				keys.sort()
				var p: Vector2i = keys[(i * 7) % keys.size()]
				same = same and v3.doors.has(p) and bool(v3.doors[p].get("secret", false)) == bool(v2.doors[p].get("secret", false))
				v3.open_door(p)
				v2.open_door(p)
			same = same and v3.rooms.size() == v2.rooms.size() and v3.doors.keys() == v2.doors.keys()
			for i in mini(v3.rooms.size(), v2.rooms.size()):
				same = same and v3.rooms[i]["rect"] == v2.rooms[i]["rect"]
			for p in v2.doors:
				var rec: Dictionary = v2.doors[p]
				v3.set_door(p, {"lock": rec.get("lock", false), "trap": rec.get("trap", ""), "trap_found": false})
			same = same and v3.map_hash() == v2.map_hash()
	t.check(same, "biomes: a v3 map is the v2 map tile for tile once its door records are the v2 ones (same rooms, same secret doors), 60 maps")
	# a v2 save (its doors and hash from the v2 rules) migrates and loads
	_party(6060, "spindlefell")
	for i in 6:
		var keys: Array = GameState.dungeon.doors.keys()
		keys.sort()
		GameState.dungeon.open_door(keys[(i * 3) % keys.size()])
	var state := GameState.to_save()
	var v2 := DungeonGenerator.new(6060, 0)
	v2.world_id = "spindlefell"
	v2.biome_rules = false
	v2.create_start_room()
	for p in state["opened_doors"]:
		v2.open_door(p)
	state["doors"] = v2.doors.duplicate(true)
	state["map_hash"] = v2.map_hash()
	var checked := SaveGame.check({"format": SaveGame.FORMAT, "generator_version": 2, "data_fingerprint": "0.11.0", "state": state})
	var err: String = GameState.load_save(checked["data"]["state"]) if checked["error"] == "" else str(checked["error"])
	t.check(checked["error"] == "" and int(checked["data"]["generator_version"]) == 3 and err == "" and GameState.dungeon.map_hash() == v2.map_hash(),
		"biomes: a generator-v2 save migrates to v3 and loads tile for tile, its saved doors kept (%s)" % err)
	var other := SaveGame.check({"format": SaveGame.FORMAT, "generator_version": 1, "data_fingerprint": "", "state": state.duplicate(true)})
	t.check(other["error"] != "", "biomes: a current-format save claiming generator v1 is still refused")
	var rec := {"format": Replay.FORMAT, "start": {"kind": "new", "seed": 1, "heroes": ["A"], "generator_version": 2}, "inputs": []}
	t.check(Replay.begin(rec).contains("generator v2"), "biomes: a 0.11.0 (generator v2) replay reports the mismatch")


# --- creatures ----------------------------------------------------------------------------------

## For every biome and party level 1-5 (parties of 1-6 at the biome's depths), the room's
## encounter is built within the SRD 5.2.1 XP budget (or is one of the cheapest creatures when
## the budget buys none), and some rooms hold one.
static func _test_encounters(t: Node) -> void:
	_party(3030, "")
	var bad: Array = []
	var built := {}
	var cheapest: int = GameData.monsters.values().filter(func(m): return not m.lair).map(func(m): return m.xp).min()
	for w in WORLDS:
		for b in Biomes.all_for(w):
			var lv := Biomes.level_of(w, b, 1)
			for s in range(2, 400):
				if lv > 0:
					break
				lv = Biomes.level_of(w, b, s)
			var depths: Array = range((lv - 1) * 4, (lv - 1) * 4 + 9)
			for plv in range(1, 6):
				for size in [1, 2, 3, 4, 6]:
					var levels: Array = []
					for i in size:
						levels.append(plv)
					for d in depths:
						for s in 6:
							var rng := RandomNumberGenerator.new()
							rng.seed = hash("%s|%d|%d|%d|%d" % [b, plv, size, d, s])
							var g := GameState.roll_monster_group(rng, int(d), levels, b)
							if g.is_empty():
								continue
							built["%s|%d" % [b, plv]] = true
							var over := float(g["xp"]) > float(g["budget"]) + 0.001
							if over and not (int(g["count"]) == 1 and not g.has("leader") and int(g["xp"]) <= maxi(cheapest, 50)):
								bad.append("%s L%d x%d d%d: %d XP > %.0f" % [b, plv, size, d, int(g["xp"]), float(g["budget"])])
	t.check(bad.is_empty(), "biomes: every biome's encounters for party levels 1-5 stay within the SRD XP budget %s" % str(bad.slice(0, 6)))
	var missing: Array = []
	for w in WORLDS:
		for b in Biomes.all_for(w):
			for plv in range(1, 6):
				if not built.has("%s|%d" % [b, plv]):
					missing.append("%s L%d" % [b, plv])
	t.check(missing.is_empty(), "biomes: an encounter can be built in every biome at every party level 1-5 %s" % str(missing))


## The weights show: undead fill the crypt and beasts the overgrown level, at the same depth
## and party, far more often than in the other.
static func _test_creature_weights(t: Node) -> void:
	_party(3131, "")
	var count := func(b: String, keys: Array, depth: int, lv: int) -> float:
		var hit := 0
		var n := 0
		for s in 1500:
			var rng := RandomNumberGenerator.new()
			rng.seed = s
			var g := GameState.roll_monster_group(rng, depth, [lv, lv, lv], b)
			if g.is_empty():
				continue
			n += 1
			if str(g["key"]) in keys or str(g.get("leader", "")) in keys:
				hit += 1
		return float(hit) / maxf(1.0, n)
	var undead := ["skeleton", "zombie", "ghoul", "ghast", "shadow", "specter"]
	var beasts := ["wolf", "giant_spider", "giant_centipede", "stirge", "giant_bat", "swarm_of_insects", "swarm_of_bats"]
	for at in [[2, 1], [9, 3], [14, 4]]:
		var u_crypt: float = count.call("crypt", undead, at[0], at[1])
		var u_green: float = count.call("overgrown", undead, at[0], at[1])
		t.check(u_crypt > 0.4 and u_crypt > 3.0 * u_green, "biomes: the crypt's rooms are undead far more often (%.0f %% vs %.0f %% in the overgrown level; depth %d, party level %d)" % [100 * u_crypt, 100 * u_green, at[0], at[1]])
	for at in [[2, 1], [14, 4]]:
		var b_crypt: float = count.call("crypt", beasts, at[0], at[1])
		var b_green: float = count.call("overgrown", beasts, at[0], at[1])
		t.check(b_green > 0.5 and b_green > 3.0 * b_crypt, "biomes: the overgrown level's rooms are mostly beasts (%.0f %% vs %.0f %% in the crypt; depth %d, party level %d)" % [100 * b_green, 100 * b_crypt, at[0], at[1]])
	var same := true
	for s in 200:
		var r1 := RandomNumberGenerator.new()
		r1.seed = s
		var r2 := RandomNumberGenerator.new()
		r2.seed = s
		same = same and GameState.roll_monster_group(r1, 6, [2, 2], "mines") == GameState.roll_monster_group(r2, 6, [2, 2], "mines")
	t.check(same, "biomes: the weighted encounter roll is deterministic per seed")
	var no_biome := true
	for s in 200:
		var r1 := RandomNumberGenerator.new()
		r1.seed = s
		var r2 := RandomNumberGenerator.new()
		r2.seed = s
		var a := GameState.roll_monster_group(r1, 6, [2, 2])
		var b := GameState.roll_monster_group(r2, 6, [2, 2], "")
		no_biome = no_biome and a == b and r1.state == r2.state
	t.check(no_biome, "biomes: a room without a biome draws as before (the old even pick)")
	# in play: a room's creatures come from its region's weights
	_party(3232, "")
	GameState.debug_enabled = true
	GameState.handle_intent(1, {"type": "debug", "op": "goto_level", "level": 4, "actor": GameState.player_order[0]})
	GameState.debug_enabled = false
	var undead_rooms := 0
	var rooms_with := 0
	for i in 30:
		var keys: Array = GameState.dungeon.doors.keys()
		if keys.is_empty():
			break
		keys.sort()
		var room: Dictionary = GameState.dungeon.open_door(keys[(i * 3) % keys.size()])
		if room.is_empty():
			continue
		var before := GameState.monsters.size()
		GameState._populate_room(room)
		var ks: Array = GameState.monsters.values().slice(before).map(func(m): return str(m["key"]))
		if not ks.is_empty():
			rooms_with += 1
			if ks.any(func(k): return k in undead):
				undead_rooms += 1
	t.check(GameState.dungeon.biome() == "crypt" and rooms_with > 0 and undead_rooms * 2 > rooms_with, "biomes: in play, the crypt's rooms (level 4) hold mostly undead (%d of %d)" % [undead_rooms, rooms_with])


# --- events, loot, dev ---------------------------------------------------------------------------

static func _test_biome_changed(t: Node) -> void:
	_party(7171, "")
	var heard: Array = []
	var listen := func(ev: Dictionary) -> void:
		if ev["type"] in ["descend", "biome_changed"]:
			heard.append(ev)
	GameState.game_event.connect(listen)
	var hero: Dictionary = GameState.players[GameState.player_order[0]]
	GameState._descend(hero)
	GameState._descend(hero)
	GameState.game_event.disconnect(listen)
	t.check(heard.size() == 4 and heard[1]["type"] == "biome_changed" and heard[1]["from"] == "cellars" and heard[1]["to"] == "overgrown" and int(heard[1]["level"]) == 2
		and heard[3]["from"] == "overgrown" and heard[3]["to"] == "mines" and int(heard[3]["level"]) == 3,
		"biomes: biome_changed {from, to, level} right after each descend onto a new biome (cellars -> overgrown -> mines) %s" % str(heard.map(func(e): return e["type"])))
	# no event between two levels of the same biome (fungal deep below)
	var quiet := []
	var listen2 := func(ev: Dictionary) -> void:
		if ev["type"] == "biome_changed":
			quiet.append(ev)
	GameState.dungeon_level = 5
	GameState.dungeon = DungeonGenerator.new(GameState.world_seed, 5)
	GameState.dungeon.create_start_room()
	GameState.game_event.connect(listen2)
	GameState._descend(hero)
	GameState.game_event.disconnect(listen2)
	t.check(quiet.is_empty() and GameState.dungeon.biome() == "fungal_deep", "biomes: no biome_changed between two levels of the fungal deep")
	# recorded: a bot game that takes the stairs replays with its biome_changed events
	var bot := Playtest.new()
	bot.room_goal = 30
	bot.world = "hollow_hill"
	bot.play_game(41, ["fighter", "cleric", "rogue"])
	var events := GameState.recent_events.filter(func(e): return e["type"] == "biome_changed")
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	var rp := Replay.run(rec)
	t.check(rp["error"] == "" and rp["matches"], "biomes: a bot game in the Hollow Hill (%d levels, %d biome changes) replays to the same state hash (%s)" % [GameState.dungeon_level + 1, events.size(), rp["error"]])


static func _test_loot(t: Node) -> void:
	var unknown: Array = []
	for id in Loot.tables:
		for e in Loot.tables[id]["entries"]:
			for b in e.get("biome", []):
				if Biomes.info(str(b)).is_empty():
					unknown.append("%s: %s" % [id, b])
	t.check(unknown.is_empty(), "biomes: every loot biome filter names a biome %s" % str(unknown))
	var miners := ["lantern_hooded", "lamp", "shovel", "climbers_kit", "block_and_tackle", "masons_tools", "smiths_tools", "war_pick"]
	var count := func(biome: String) -> int:
		var n := 0
		for s in 3000:
			var rng := RandomNumberGenerator.new()
			rng.seed = s
			for f in Loot.roll_with(rng, "deep", "", biome, 3):
				if str(f.get("key", "")) in miners:
					n += 1
		return n
	var in_mines: int = count.call("mines")
	var in_cellars: int = count.call("cellars")
	t.check(in_mines > 25 and in_cellars == 0, "biomes: miner's gear turns up in the mines (%d in 3,000 deep rolls) and never in the cellars" % in_mines)
	var room := {"region": "mines"}
	t.check(Loot.biome_of(room) == "mines" and Loot.biome_of({}) == "", "biomes: a room's loot biome is its region")


static func _test_jump_biome(t: Node) -> void:
	GameState.debug_enabled = true
	_party(8080, "")
	var actor: String = GameState.player_order[0]
	GameState.handle_intent(1, {"type": "debug", "op": "jump_biome", "world": "classic", "biome": "crypt", "actor": actor})
	t.check(GameState.dungeon_level == 3 and GameState.dungeon.biome() == "crypt", "biomes: jump_biome to the crypt of this classic delve goes to level 4")
	GameState.handle_intent(1, {"type": "debug", "op": "jump_biome", "world": "hollow_hill", "biome": "mines", "actor": actor})
	t.check(GameState.setting_id == "hollow_hill" and GameState.dungeon.biome() == "mines" and GameState.dungeon_level == 3 and str(GameState.dungeon.rooms[0]["region"]) == "mines",
		"biomes: jump_biome to another world's biome starts a delve there on a seed that reaches it (the Hollow Hill's mines, level 4, seed %d)" % GameState.world_seed)
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	GameState.debug_enabled = false
	var rp := Replay.run(rec)
	t.check(rp["error"] == "" and rp["matches"], "biomes: that delve's recording replays to the same state hash (%s)" % rp["error"])
	GameState.debug_enabled = true
	var before := [GameState.world_seed, GameState.setting_id, GameState.dungeon_level, GameState.dungeon.map_hash()]
	GameState.handle_intent(1, {"type": "debug", "op": "jump_biome", "world": "hollow_hill", "biome": "sea_caves", "actor": GameState.player_order[0]})
	t.check([GameState.world_seed, GameState.setting_id, GameState.dungeon_level, GameState.dungeon.map_hash()] == before and str(GameState.log_entries[-1]["text"]).contains("no biome"),
		"biomes: jump_biome to a biome the world doesn't have changes nothing but a log line")
	GameState.debug_enabled = false


static func _party(seed_value: int, world: String) -> void:
	GameState.run_options = {}
	GameState.new_game(seed_value, ["Ash", "Bryn", "Cass"], 1, [Character.suggested("fighter"), Character.suggested("cleric"), Character.suggested("rogue")], world)


# --- the 0.12.0 integration's seams -----------------------------------------------------------

## T5's biome-only creatures come up where a biome names them (the mines' Rust Monster, the
## cellars' Swarm of Rats) and nowhere else; a hero who gets up where another hero stands steps
## to a free tile (two standing heroes never share one).
static func _test_integration_seams(t: Node) -> void:
	_party(3131, "")
	var met := func(b: String, depth: int, lv: int) -> Dictionary:
		var out := {}
		for s in 1500:
			var rng := RandomNumberGenerator.new()
			rng.seed = s
			var g := GameState.roll_monster_group(rng, depth, [lv, lv, lv], b)
			for k in [str(g.get("key", "")), str(g.get("leader", ""))]:
				if k != "":
					out[k] = true
		return out
	var only: Array = GameData.monsters.keys().filter(func(k): return GameData.monsters[k].biome_only)
	var none: Dictionary = met.call("", 9, 3)
	t.check(only.all(func(k): return not none.has(k)), "biomes: with no biome, no biome-only creature comes up %s" % str(only.filter(func(k): return none.has(k))))
	var mines: Dictionary = met.call("mines", 9, 3)
	var cellars: Dictionary = met.call("cellars", 3, 1)
	var crypt: Dictionary = met.call("crypt", 9, 3)
	t.check(mines.has("rust_monster") and cellars.has("swarm_of_rats") and not crypt.has("rust_monster") and not crypt.has("swarm_of_rats"),
		"biomes: the mines meet the Rust Monster, the cellars the Swarm of Rats, the crypt neither (biome weights name them)")
	# two heroes on one tile after a revive
	GameState.new_game(5, ["Ann", "Bob"], 1)
	var a: Dictionary = GameState.players[GameState.player_order[0]]
	var b: Dictionary = GameState.players[GameState.player_order[1]]
	a["hp"] = 0
	b["pos"] = a["pos"]
	GameState._revive(a, 3)
	t.check(a["pos"] != b["pos"] and GameState.dungeon.get_tile(a["pos"]) == DungeonGenerator.Tile.FLOOR and int(a["hp"]) == 3,
		"a hero who gets up on another hero's tile steps to a free floor tile (%s, %s)" % [a["pos"], b["pos"]])
