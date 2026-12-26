class_name BiomeWordTests
extends RefCounted
## 0.12.0 T2, "the worlds' words": every biome's name, line, rooms and offline lines in each
## world's voice (data/settings/*.json `biomes`, data/rules/biomes.json), the GM's STATE
## `location.biome`, the offline storyteller on the stairs (a change of biome, `biome_changed`),
## the delve's opening, rooms by their region, and the story page's heading "Level 2 · The Root
## Hollows". Run from test_main.gd: await BiomeWordTests.run(self). `t.check(cond, what)`.
## Biomes may be T2's STUB (scripts/world/biomes.gd) or T1's: only the contract's API is used.

## The biome contract's lists (/home/claude/briefs/biome-contract.md).
const SHARED := ["cellars", "overgrown", "mines", "crypt", "fungal_deep"]
const OWN := {
	"hollow_hill": ["root_hollows", "barrows", "under_court"],
	"merehall": ["howes", "sea_caves", "drowned_hall"],
	"saltmill": ["ice_graves", "black_river", "mill_deeps"],
	"spindlefell": ["old_workings", "warrens", "sump"],
}


static func run(t: Node) -> void:
	GameData.ensure_loaded()
	BiomeWords.reload()
	_test_load(t)
	_test_every_biome_has_words(t)
	_test_no_creatures_or_outsiders(t)
	_test_broken_words(t)
	_test_state(t)
	_test_stairs_narration(t)
	_test_biome_changed_event(t)
	_test_delve_opening(t)
	_test_rooms_by_region(t)
	_test_eval(t)
	await _test_chapter_heading(t)
	GameState.debug_enabled = false


static func _wid(w: WorldSetting) -> String:
	return w.id if w != null else ""


static func _worlds() -> Array:
	var out: Array = [null]
	for id in GameData.settings:
		out.append(GameData.settings[id])
	return out


static func _short(name: String) -> String:
	return name.to_lower().trim_prefix("the ")


# --- the data -----------------------------------------------------------------------------

static func _test_load(t: Node) -> void:
	t.check(BiomeWords.errors.is_empty(), "biome words: data/rules/biomes.json's words load without problems %s" % str(BiomeWords.errors.slice(0, 3)))
	var mine := GameData.errors.filter(func(e): return ".biomes" in e or "biome_words" in e)
	t.check(mine.is_empty(), "biome words: the worlds' biomes load without problems %s" % str(mine.slice(0, 3)))
	t.check(SHARED.all(func(id): return BiomeWords.shared_ids().has(id)), "biome words: the classic dungeon has words for all five shared biomes")
	for wid in OWN:
		var have: Array = Biomes.all_for(wid)
		t.check(OWN[wid].all(func(id): return have.has(id)), "biome words: %s's own biomes are the contract's %s (Biomes.all_for: %s)" % [wid, str(OWN[wid]), str(have)])
		var w := GameData.setting(wid)
		var stray: Array = w.biome_words.keys().filter(func(id): return not have.has(id))
		t.check(stray.is_empty(), "biome words: %s names only biomes it can reach (%s)" % [wid, str(stray)])


## Every world has words for every biome in Biomes.all_for(world): a name, a line of one or two
## sentences, three or more biome_enter lines that each name it, ambient room lines, and rooms
## (the stair landing named in every biome below the first level).
static func _test_every_biome_has_words(t: Node) -> void:
	var total := 0
	var bad: Array = []
	for w in _worlds():
		var wid := _wid(w)
		var ids: Array = Biomes.all_for(wid)
		for id in ids:
			total += 1
			var e := BiomeWords.entry(w, id)
			var why := ""
			var own_words: bool = w == null or w.biome_words.has(id)   # the world's own voice, not the classic words
			var name := str(e["name"])
			var line := str(e["line"])
			var enter: Array = e["offline"]["biome_enter"]
			var ambient: Array = e["offline"]["room"]
			var rooms: Dictionary = e["rooms"]
			if not own_words:
				why = "no words of the world's own"
			elif name == "" or name.length() > 40 or not name.begins_with("The "):
				why = "name '%s'" % name
			elif line == "" or OfflineProvider.sentences(line) > 2:
				why = "line '%s'" % line
			elif enter.size() < 3:
				why = "%d biome_enter lines" % enter.size()
			elif not enter.all(func(l): return _short(name) in str(l).to_lower()):
				why = "a biome_enter line doesn't name it"
			elif not enter.all(func(l): return OfflineProvider.sentences(str(l)) <= 2):
				why = "a biome_enter line is over two sentences"
			elif ambient.size() < 2 or not ambient.all(func(l): return OfflineProvider.sentences(str(l)) == 1):
				why = "ambient room lines"
			elif rooms.size() < 2 or not rooms.values().all(func(r): return str(r.get("name", "")) != "" and r.get("lines", []).size() >= 2):
				why = "rooms %s" % str(rooms.keys())
			elif ids.find(id) > 0 and not rooms.has(GameData.dungeon.landing_kind) and Biomes.of(wid, 1, 1) != id:
				why = "no stair landing below the first level"
			if why != "":
				bad.append("%s/%s: %s" % [wid if wid != "" else "classic", id, why])
	t.check(bad.is_empty() and total >= 5 + 4 * 6, "biome words: every world has words for every biome it reaches (%d biomes) %s" % [total, str(bad.slice(0, 4))])
	# a world names a shared biome its own way (the Hollow Hill's mines are its Iron Seams)
	var hh := GameData.setting("hollow_hill")
	t.check(BiomeWords.biome_name(hh, "mines") != BiomeWords.biome_name(null, "mines") and BiomeWords.biome_name(null, "mines") == "The Old Mines",
		"biome words: a world calls a shared biome by its own name (%s, classic %s)" % [BiomeWords.biome_name(hh, "mines"), BiomeWords.biome_name(null, "mines")])
	# the biomes of one world all differ, in name and in their first lines
	for wid in OWN:
		var w := GameData.setting(wid)
		var names := {}
		for id in Biomes.all_for(wid):
			names[BiomeWords.biome_name(w, id)] = true
		t.check(names.size() == Biomes.all_for(wid).size(), "biome words: %s's biomes have different names %s" % [wid, str(names.keys())])
	# a world in a shared biome names its rooms its own way, never the classic dungeon's
	t.check(BiomeWords.room_name(hh, "mines", "barracks") == "" and BiomeWords.room_name(null, "mines", "barracks") == "Miners' Bunkhouse",
		"biome words: a world in a shared biome keeps its own room names where it has no biome name")


## The rules for room lines hold for the biomes' lines too: no creatures (the engine adds those),
## no names from another world, and nothing over 300 characters.
static func _test_no_creatures_or_outsiders(t: Node) -> void:
	var hits: Array = []
	for w in _worlds():
		var names: Array = []
		for key in GameData.monsters:
			names.append(str(GameData.monsters[key].name).to_lower())
			if w != null and w.monster_flavor.has(key):
				names.append(str(w.monster_flavor[key]["name"]).to_lower())
		names = names.filter(func(n): return not n in GMEval.COMMON_WORDS and n.length() >= 4)
		for id in Biomes.all_for(_wid(w)):
			var e := BiomeWords.entry(w, id)
			var texts: Array = [e["line"]] + e["offline"]["biome_enter"] + e["offline"]["room"]
			for kind in e["rooms"]:
				texts.append_array(e["rooms"][kind]["lines"])
			for text in texts:
				var low := str(text).to_lower()
				if str(text).length() > 300:
					hits.append("%s: too long" % id)
				for n in names:
					if RegEx.create_from_string("\\b%s\\b" % GMEval._escape(n)).search(low) != null:
						hits.append("%s: '%s'" % [id, n])
				var other := GMEval.outside_name(str(text), _wid(w))
				if other != "":
					hits.append("%s: names %s" % [id, other])
	t.check(hits.is_empty(), "biome words: no creatures, no other world's names, no line over 300 characters %s" % str(hits.slice(0, 4)))


static func _test_broken_words(t: Node) -> void:
	var errs: Array[String] = []
	var e := BiomeWords.read_entry(GameData._Reader.new({"name": "", "line": "x".repeat(301), "rooms": {"ballroom": {"name": "Ballroom", "lines": ["a"]},
		"hall": {"name": "A".repeat(41), "lines": []}}, "offline": {"biome_enter": [], "song": ["la"]}, "rules": {"level": 9}}, "test: biomes.x", errs), true)
	var want := ["name: expected text", "line: is 301 characters", "ballroom: is not a room kind", "hall: name: is 41 characters",
		"lines: must not be empty", "song: is not a biome line key", "biome_enter: must not be empty"]
	var missing := want.filter(func(w): return not errs.any(func(x): return w in x))
	t.check(missing.is_empty(), "biome words: broken words are reported %s (got %s)" % [str(missing), str(errs)])
	t.check(not e.has("name") and str(e.get("line", "")).length() == 300 and not e["rooms"].has("ballroom"), "biome words: what's broken falls back (no name, the line cut, no unknown room)")
	t.check(not errs.any(func(x): return "rules" in x), "biome words: T1's `rules` beside the words is left alone")
	var errs2: Array[String] = []
	var ok := BiomeWords.read_entry(GameData._Reader.new({"name": "The Ash-Roots", "rules": {}}, "test: biomes.overgrown", errs2), false)
	t.check(errs2.is_empty() and ok == {"name": "The Ash-Roots"}, "biome words: a world's words for a shared biome may say only its name (%s)" % str(errs2))
	var fresh := BiomeWords.entry(null, "no_such_biome")
	t.check(str(fresh["name"]) != "" and fresh["offline"]["biome_enter"].is_empty(), "biome words: an unknown biome still has a name (%s)" % fresh["name"])


# --- STATE --------------------------------------------------------------------------------

static func _goto(level: int) -> Array:
	var seen: Array = []
	var cap := func(ev: Dictionary): seen.append(ev)
	GameState.gm_event.connect(cap)
	GameState.debug_enabled = true
	GameState.handle_intent(1, {"type": "debug", "op": "goto_level", "actor": GameState.player_order[0], "level": level})
	GameState.gm_event.disconnect(cap)
	return seen


## The landing's room_revealed among the GM events of a descent (the peddler's greeting comes
## after it since the 0.12.0 integration: the GM tells the arrival first).
static func _arrival(seen: Array) -> Dictionary:
	for i in range(seen.size() - 1, -1, -1):
		if str(seen[i].get("kind", "")) == "room_revealed":
			return seen[i]
	return {}


static func _state_of(event: Dictionary) -> Dictionary:
	var gm := GameMaster.new()
	var msg := gm.build_message(event)
	gm.free()
	var s = JSON.parse_string(msg.get_slice("\n\nEVENT", 0).trim_prefix("STATE: "))
	return s if typeof(s) == TYPE_DICTIONARY else {}


static func _test_state(t: Node) -> void:
	GameState.new_game(12, ["Ann", "Bob"], 1, [], "hollow_hill")
	var w := GameState.world()
	var actor: String = GameState.player_order[0]
	var s := _state_of({"kind": "player_action", "text": "Ann says/does: hello", "actor": actor})
	var b: Dictionary = s.get("location", {}).get("biome", {})
	t.check(b.get("id") == "root_hollows" and b.get("name") == "The Root Hollows" and str(b.get("line", "")).begins_with("Under the Court's halls") and not b.has("from"),
		"STATE: location.biome on level 1 of the Hollow Hill is the Root Hollows (%s)" % str(b))
	var seen := _goto(2)
	var arrival: Dictionary = _arrival(seen)
	s = _state_of(arrival)
	b = s.get("location", {}).get("biome", {})
	t.check(str(arrival.get("kind", "")) == "room_revealed" and b.get("id") == "barrows" and b.get("from") == "The Root Hollows" and b.get("name") == BiomeWords.biome_name(w, "barrows"),
		"STATE: down the stairs, location.biome is the Barrows, from the Root Hollows (%s)" % str(b))
	s = _state_of({"kind": "player_action", "text": "Ann says/does: hello", "actor": actor})
	t.check(s.get("location", {}).get("biome", {}).get("id") == "barrows" and not s["location"]["biome"].has("from"), "STATE: a later turn on that level keeps the biome, without `from`")
	GameState.new_game(33, ["Ann"], 1, [], "")
	s = _state_of({"kind": "player_action", "text": "Ann says/does: hello", "actor": GameState.player_order[0]})
	t.check(s.get("location", {}).get("biome", {}) == {"id": "cellars", "name": "The Cellars", "line": BiomeWords.entry(null, "cellars")["line"]},
		"STATE: the classic dungeon's first level is the Cellars (%s)" % str(s.get("location", {}).get("biome", {})))
	# no room: a corridor still has its level's biome
	var room0: Dictionary = GameState.dungeon.rooms[0]
	var p: Vector2i = room0["rect"].position - Vector2i(3, 3)
	GameState.players[GameState.player_order[0]]["pos"] = p
	s = _state_of({"kind": "player_action", "text": "Ann says/does: hello", "actor": GameState.player_order[0]})
	t.check(s.get("location", {}).get("biome", {}).get("id") == "cellars", "STATE: outside any room, the level's biome")
	# the system prompt tells the GM what to do with it
	var prompt := FileAccess.get_file_as_string(GameMaster.PROMPT_PATH)
	t.check("location.biome" in prompt and "location.biome.from" in prompt, "gm_system.md says what location.biome and its `from` mean")


# --- the offline storyteller --------------------------------------------------------------

static func _test_stairs_narration(t: Node) -> void:
	for wid in ["hollow_hill", "merehall", "saltmill", "spindlefell", ""]:
		GameState.new_game(12, ["Ann", "Bob"], 1, [], wid)
		var w := GameState.world()
		for level in [2, 3]:
			var seen := _goto(level)
			var arrival: Dictionary = _arrival(seen)
			var to := Biomes.of(wid, level, 12)
			var told := OfflineProvider.narrate(arrival, w, GameState.dungeon)
			var again := OfflineProvider.narrate(arrival, w, GameState.dungeon)
			var enter: Array = BiomeWords.lines(w, to, "biome_enter")
			var name := BiomeWords.biome_name(w, to)
			t.check(enter.any(func(l): return told.begins_with(str(l))) and _short(name) in told.to_lower() and told == again,
				"stairs: %s level %d names the change (%s): %s" % [wid if wid != "" else "classic", level, name, told.left(90)])
			var change := BiomeWords.change_of(arrival, w, GameState.dungeon)
			t.check(change.get("to") == to and change.get("from") == Biomes.of(wid, level - 1, 12) and int(change.get("level", 0)) == level,
				"stairs: the change is %s -> %s on level %d (%s)" % [Biomes.of(wid, level - 1, 12), to, level, str(change)])
	# the same biome on the next level (deeper than the fungal deep): no change, the landing's own line
	GameState.new_game(12, ["Ann"], 1, [], "")
	var seen6 := _goto(6)
	var arrival6: Dictionary = _arrival(seen6)
	t.check(Biomes.of("", 5, 12) == Biomes.of("", 6, 12) and BiomeWords.change_of(arrival6, null, GameState.dungeon).is_empty(),
		"stairs: from a biome into the same one is no change")
	var told6 := OfflineProvider.narrate(arrival6, null, GameState.dungeon)
	t.check(not BiomeWords.lines(null, "fungal_deep", "biome_enter").any(func(l): return told6.begins_with(str(l))) and told6 != "",
		"stairs: no change, so no biome line, the landing's own: %s" % told6.left(80))
	# a different seed gives the same story for the same seed (salted only by the event)
	GameState.new_game(12, ["Ann", "Bob"], 1, [], "spindlefell")
	var a: Array = _goto(4)
	var first := OfflineProvider.narrate(_arrival(a), GameState.world(), GameState.dungeon)
	GameState.new_game(12, ["Ann", "Bob"], 1, [], "spindlefell")
	var b: Array = _goto(4)
	t.check(first == OfflineProvider.narrate(_arrival(b), GameState.world(), GameState.dungeon), "stairs: the same seed tells the same change (%s)" % first.left(70))


static func _test_biome_changed_event(t: Node) -> void:
	GameState.new_game(8, ["Ann", "Bob"], 1, [], "merehall")
	_goto(2)
	var ev := GameMaster.biome_changed_event(GameState.player_order[0], {"from": "howes", "to": "sea_caves", "level": 2})
	t.check(ev["kind"] == "biome_changed" and str(ev["text"]).begins_with(BiomeWords.CHANGE_PREFIX), "biome_changed: the GM event carries the facts as JSON")
	var told := OfflineProvider.narrate(ev, GameState.world(), GameState.dungeon)
	t.check("sea-caves" in told.to_lower() and BiomeWords.lines(GameState.world(), "sea_caves", "biome_enter").has(told), "biome_changed: told with the new biome's line: %s" % told.left(80))
	var s := _state_of(ev)
	t.check(s.get("location", {}).get("biome", {}).get("from") == "The Howes", "biome_changed: STATE says where the party came from")
	var odd := GameMaster.biome_changed_event("h1", {"from": 3, "to": "x".repeat(200), "level": "deep"})
	var f = JSON.parse_string(str(odd["text"]).trim_prefix(BiomeWords.CHANGE_PREFIX))
	t.check(typeof(f) == TYPE_DICTIONARY and str(f["to"]).length() == 40 and int(f["level"]) == 1, "biome_changed: odd facts are clipped")
	t.check(OfflineProvider.narrate({"kind": "biome_changed", "text": "garbage"}, null, GameState.dungeon) != "", "biome_changed: broken facts still get a line")


static func _test_delve_opening(t: Node) -> void:
	for wid in ["hollow_hill", ""]:
		GameState.new_game(4242, ["Ann"], 1, [], wid)
		var w := GameState.world()
		var opening := OfflineProvider.narrate({"kind": "room_revealed", "text": GameState._describe_room(GameState.dungeon.rooms[0])}, w, GameState.dungeon)
		var first := Biomes.of(wid, 1, 4242)
		var lines: Array = w.room_lines[GameData.dungeon.start_kind] if w != null else [OfflineProvider.ROOM_LINES[GameData.dungeon.start_kind]]
		t.check(lines.any(func(l): return opening.begins_with(str(l))) and _short(BiomeWords.biome_name(w, first)) in opening.to_lower(),
			"opening: the delve's first room, then its biome (%s): %s" % [first, opening])
		t.check(GMEval.sentence_count(opening) <= 4, "opening: four sentences at most (%d)" % GMEval.sentence_count(opening))


## Rooms carry their biome as `region` (T1's generator); the words follow it: the room's name in
## the log and STATE, the offline line.
static func _test_rooms_by_region(t: Node) -> void:
	GameState.new_game(4242, ["Ann"], 1, [], "hollow_hill")
	var w := GameState.world()
	for p in GameState.dungeon.doors.keys().slice(0, 4):
		GameState.dungeon.open_door(p)
	var room: Dictionary = {}
	for r in GameState.dungeon.rooms:
		if str(r["kind"]) == "cavern":
			room = r
	if room.is_empty():
		room = GameState.dungeon.rooms[GameState.dungeon.rooms.size() - 1]
		room["kind"] = "cavern"
	var before := GameState.room_name(room)
	room["region"] = "mines"
	t.check(GameState.room_name(room) == "Red Seam Gallery" and before == w.room_name("cavern"),
		"region: a cavern in the Hollow Hill's Iron Seams is its Red Seam Gallery (was %s)" % before)
	var facts := GameState._room_facts(room)
	t.check(str(facts.get("name", "")) == "Red Seam Gallery", "region: STATE's room name follows it")
	var line := OfflineProvider.room_line(facts, w, GameState.dungeon)
	t.check(BiomeWords.room_lines(w, "mines", "cavern").has(line), "region: the offline line is the biome's: %s" % line.left(70))
	room["region"] = "barrows"   # a kind the biome doesn't name: the world's own, with the biome's air after a one-sentence line
	room["kind"] = "library"
	var plain := OfflineProvider.room_line(GameState._room_facts(room), w, GameState.dungeon)
	t.check(w.room_lines["library"].any(func(l): return plain.begins_with(str(l))) and GameState.room_name(room) == w.room_name("library"),
		"region: a kind the biome doesn't name keeps the world's name and line: %s" % plain.left(70))
	GameState.new_game(4242, ["Ann"], 1, [], "")
	for p in GameState.dungeon.doors.keys().slice(0, 3):
		GameState.dungeon.open_door(p)
	var c: Dictionary = GameState.dungeon.rooms[GameState.dungeon.rooms.size() - 1]
	c["kind"] = "chamber"
	c["region"] = "crypt"
	var classic := OfflineProvider.room_line(GameState._room_facts(c), null, GameState.dungeon)
	t.check(classic.begins_with(OfflineProvider.ROOM_LINES["chamber"]) and BiomeWords.lines(null, "crypt", "room").any(func(l): return classic.ends_with(str(l))),
		"region: a plain classic line gets one of its biome's own after it: %s" % classic)
	t.check(GameState.room_name(c) == "chamber", "region: a classic kind its biome doesn't name keeps its plain name")
	c["region"] = ""


static func _test_eval(t: Node) -> void:
	var ids := GMEval.fixture_paths("biome*").map(func(p): return str(p).get_file())
	t.check(ids.size() >= 3, "gm eval: biome-change fixtures (%s)" % str(ids))


# --- the story page -----------------------------------------------------------------------

static func _test_chapter_heading(t: Node) -> void:
	t.check(BiomeWords.chapter_title(2, "The Root Hollows") == "Level 2 · The Root Hollows", "chapter: 'Level 2 · The Root Hollows'")
	GameState.new_game(12, ["Ann", "Bob"], 1, [], "hollow_hill")
	t.check(BiomeWords.heading(GameState, 0, true) == "Level 1 · The Root Hollows" and BiomeWords.heading(GameState, 0, false) == GameState.room_name(GameState.dungeon.rooms[0]),
		"chapter: a level's first room names the level and its biome, later ones the room")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	await t._settle()
	main.seed_edit.text = "12"
	main.heroes_spin.value = 2
	main.provider_option.select(0)
	main._start_local()
	await t._settle()
	var heads: Array = main.log_label.entries().filter(func(e): return e["kind"] == "chapter").map(func(e): return str(e["text"]))
	var w := GameState.world()
	var want := BiomeWords.chapter_title(1, BiomeWords.biome_name(w, Biomes.of(w.id if w != null else "", 1, GameState.world_seed)))
	t.check(heads.has(want), "chapter: the story page opens the delve with '%s' (%s)" % [want, str(heads)])
	GameState.debug_enabled = true
	GameState.handle_intent(1, {"type": "debug", "op": "goto_level", "actor": GameState.player_order[0], "level": 2})
	main._on_state_changed()
	await t._settle()
	heads = main.log_label.entries().filter(func(e): return e["kind"] == "chapter").map(func(e): return str(e["text"]))
	var want2 := BiomeWords.chapter_title(2, BiomeWords.biome_name(w, Biomes.of(w.id if w != null else "", 2, GameState.world_seed)))
	t.check(heads.has(want2), "chapter: down the stairs, '%s' (%s)" % [want2, str(heads)])
	var where: String = main.hud.where_label.text
	t.check(where.contains("Level 2") and where.contains(want2.get_slice(" · ", 1)), "where you are names the level's biome: %s" % where)
	GameState.debug_enabled = false
	main.queue_free()
	await t._settle()
