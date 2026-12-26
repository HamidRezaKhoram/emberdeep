class_name BiomeWords
extends RefCounted
## The biomes' words (0.12.0 T2, "the worlds' words"): what each biome is called, its line, its
## rooms' names and lines, and the offline storyteller's lines, in each world's own voice.
## docs/settings/README.md "Biomes".
##
## Where the words live:
## - a world's own biomes, and its own way of saying a shared one: `biomes.<id>` of its file in
##   data/settings/ ({name, line, rooms, offline} beside T1's `rules`; read by WorldSetting into
##   `biome_words` with read_world());
## - the shared biomes (cellars, overgrown, mines, crypt, fungal_deep), the classic dungeon's
##   words: data/rules/biome_words.json `biomes.<id>`, the same shape as data/rules/biomes.json
##   `biomes.<id>` (T1's rules), so the two merge by key; words found in biomes.json are read too,
##   biome_words.json's win.
## A world's words win over the shared ones; a world in a shared biome names its rooms its own way
## (the world's biome rooms, else its room_kinds), never the classic dungeon's.
##
## Which biome a room is in: its `region` (T1's DungeonGenerator), else the level's biome
## (Biomes.of(world, level, seed)), so STATE and narration work on any map. View and GM code only:
## nothing here changes the game.

const SHARED_PATH := "res://data/rules/biome_words.json"
const RULES_PATH := "res://data/rules/biomes.json"   # T1's: its name and line are read when ours has none
const OFFLINE_KEYS: Array[String] = ["biome_enter", "room"]
## The shared biomes' ids (the biome contract): a world may say them its own way, but needn't.
const SHARED_IDS: Array[String] = ["cellars", "overgrown", "mines", "crypt", "fungal_deep"]
const MAX_NAME := 40
const MAX_LINE := 300
## "Level 2 · The Root Hollows": the story page's heading on a level's first room.
const CHAPTER := "Level %d · %s"
## The text of a `biome_changed` GM event: this, then its facts as JSON.
const CHANGE_PREFIX := "The deep changes: "
const REVEALED_PREFIX := "A new area is revealed: "

## Problems in the shared words file, as "file: key: what is wrong" (tests check it is empty).
static var errors: Array[String] = []
static var _shared: Dictionary = {}
static var _loaded := false


# --- the words ----------------------------------------------------------------------------

## One biome's words for a world (null = the classic dungeon): {id, name, line, rooms: {kind:
## {name, lines}}, offline: {biome_enter: [..], room: [..]}}. Every key is there; lists may be
## empty. The name falls back to Biomes.info(id)'s, then "The <Id>".
static func entry(world: WorldSetting, id: String) -> Dictionary:
	var base := shared_entry(id)
	var own: Dictionary = world.biome_words.get(id, {}) if world != null else {}
	var out := {"id": id}
	out["name"] = str(own.get("name", base.get("name", "")))
	if out["name"] == "":
		out["name"] = _fallback_name(id, world)
	out["line"] = str(own.get("line", base.get("line", "")))
	out["rooms"] = own.get("rooms", {}) if world != null else base.get("rooms", {})
	var off := {}
	var own_off: Dictionary = own.get("offline", {})
	var base_off: Dictionary = base.get("offline", {})
	for k in OFFLINE_KEYS:
		var lines: Array = own_off.get(k, [])
		off[k] = lines if not lines.is_empty() else base_off.get(k, [])
	out["offline"] = off
	return out


## STATE `location.biome`: {id, name, line} ({} for no biome).
static func state(world: WorldSetting, id: String) -> Dictionary:
	if id == "":
		return {}
	var e := entry(world, id)
	return {"id": id, "name": str(e["name"]), "line": str(e["line"]).left(MAX_LINE)}


static func biome_name(world: WorldSetting, id: String) -> String:
	return str(entry(world, id)["name"]) if id != "" else ""


## This biome's name for a room kind ("" when it has none: the world's or the plain name then).
static func room_name(world: WorldSetting, id: String, kind: String) -> String:
	if id == "":
		return ""
	var rooms: Dictionary = entry(world, id)["rooms"]
	return str(rooms[kind].get("name", "")) if rooms.has(kind) else ""


## This biome's lines for a room kind ([] when it has none).
static func room_lines(world: WorldSetting, id: String, kind: String) -> Array:
	if id == "":
		return []
	var rooms: Dictionary = entry(world, id)["rooms"]
	return rooms[kind].get("lines", []) if rooms.has(kind) else []


## The offline storyteller's lines of a key ("biome_enter", "room") for this biome.
static func lines(world: WorldSetting, id: String, key: String) -> Array:
	if id == "":
		return []
	return entry(world, id)["offline"].get(key, [])


## "Level 2 · The Root Hollows".
static func chapter_title(level: int, name: String) -> String:
	return CHAPTER % [level, name]


## The story page's chapter heading for the room `room_id` of the game `gs` (GameState): the
## level and its biome on a level's first room ("Level 2 · The Root Hollows"), else the room's
## name. View only.
static func heading(gs: Node, room_id: int, first_of_level: bool) -> String:
	var gen: DungeonGenerator = gs.dungeon
	if gen == null or room_id < 0 or room_id >= gen.rooms.size():
		return ""
	if first_of_level:
		var w: WorldSetting = gs.world()
		var id := room_biome(gen, gen.rooms[room_id], w.id if w != null else "")
		if id != "":
			return chapter_title(int(gs.dungeon_level) + 1, biome_name(w, id))
	return gs.room_name(gen.rooms[room_id])


# --- which biome --------------------------------------------------------------------------

## The biome of a level (1-based) of the delve that `gen` builds (its seed), in a world ("" =
## classic).
static func level_biome(world_id: String, level: int, seed_value: int) -> String:
	return Biomes.of(world_id, level, seed_value)


## The biome a room is in: its `region` (T1), else its level's biome.
static func room_biome(gen: DungeonGenerator, room: Dictionary, world_id: String) -> String:
	var region := str(room.get("region", ""))
	if region != "":
		return region
	return level_biome(world_id, gen.level + 1, gen.world_seed) if gen != null else ""


## The biome of the room `room_id` of `gen` (or of its level, for a corridor: -1).
static func biome_of_room(gen: DungeonGenerator, room_id: int, world_id: String) -> String:
	if gen == null:
		return ""
	if room_id >= 0 and room_id < gen.rooms.size():
		return room_biome(gen, gen.rooms[room_id], world_id)
	return level_biome(world_id, gen.level + 1, gen.world_seed)


## The stairs' change of biome an event tells (pure): {from, to, level} for the landing's
## room_revealed (facts with `arrived_by` and `level`) into another biome than the level above's,
## or for a `biome_changed` event (GameMaster.biome_changed_event()); {} otherwise.
static func change_of(event: Dictionary, world: WorldSetting, gen: DungeonGenerator) -> Dictionary:
	var kind := str(event.get("kind", ""))
	var text := str(event.get("text", ""))
	var wid := world.id if world != null else ""
	if kind == "biome_changed":
		var f = JSON.parse_string(text.trim_prefix(CHANGE_PREFIX))
		if typeof(f) != TYPE_DICTIONARY or str(f.get("to", "")) == "":
			return {}
		return {"from": str(f.get("from", "")), "to": str(f["to"]), "level": int(f.get("level", 1))}
	if kind != "room_revealed" or gen == null:
		return {}
	var facts = JSON.parse_string(text.trim_prefix(REVEALED_PREFIX))
	if typeof(facts) != TYPE_DICTIONARY or not facts.has("arrived_by") or typeof(facts.get("level")) not in [TYPE_INT, TYPE_FLOAT]:
		return {}
	var level := int(facts["level"])
	if level < 2:
		return {}
	var to := biome_of_room(gen, int(facts.get("room_id", -1)), wid)
	var from := level_biome(wid, level - 1, gen.world_seed)
	if to == "" or to == from:
		return {}
	return {"from": from, "to": to, "level": level}


# --- reading ------------------------------------------------------------------------------

## The shared words of a biome ({} if none): biome_words.json, else biomes.json's name and line.
static func shared_entry(id: String) -> Dictionary:
	_ensure_shared()
	return _shared.get(id, {})


## Every biome the shared words name.
static func shared_ids() -> Array:
	_ensure_shared()
	return _shared.keys()


## Reads the shared words again (tests, a data reload).
static func reload() -> void:
	_loaded = false
	_ensure_shared()


static func _ensure_shared() -> void:
	if _loaded:
		return
	_loaded = true
	_shared = {}
	errors = []
	if FileAccess.file_exists(RULES_PATH):   # T1's names and lines, if it has any
		var rules = JSON.parse_string(FileAccess.get_file_as_string(RULES_PATH))
		var section = rules.get("biomes", {}) if typeof(rules) == TYPE_DICTIONARY else {}
		if typeof(section) == TYPE_DICTIONARY:
			var quiet: Array[String] = []   # T1's file: T1's loader reports its problems
			for id in section:
				var e := read_entry(GameData._Reader.new(section[id], RULES_PATH + ": biomes." + str(id), quiet), false)
				if not e.is_empty():
					_shared[str(id)] = e
	var data = JSON.parse_string(FileAccess.get_file_as_string(SHARED_PATH))
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("biomes")) != TYPE_DICTIONARY:
		errors.append("%s: not a JSON object with `biomes` (missing file or syntax error?)" % SHARED_PATH)
		return
	var r := GameData._Reader.new(data["biomes"], SHARED_PATH + ": biomes", errors)
	for id in r.keys():
		if not WorldSetting.is_valid_id(str(id)):
			r.fail(str(id), "a biome id is lower case letters, digits and underscores")
			continue
		var e := read_entry(r.child(str(id)), true)
		var merged: Dictionary = _shared.get(str(id), {})
		merged.merge(e, true)
		_shared[str(id)] = merged
	WorldSetting.new()._check_forbidden(data, r)   # the trademark, nowhere (docs/LEGAL.md)


## A world file's `biomes` ({id: entry}; T1's `rules` in each is skipped): its own biomes need a
## name, a line and biome_enter lines; its words for a shared biome may say only some of them.
## Which ids belong to the world is checked once Biomes is loaded (tests/test_biome_words.gd).
static func read_world(r: GameData._Reader) -> Dictionary:
	var out := {}
	for id in r.keys():
		if not WorldSetting.is_valid_id(str(id)):
			r.fail(str(id), "a biome id is lower case letters, digits and underscores")
			continue
		var full := not SHARED_IDS.has(str(id))
		var e := read_entry(r.child(str(id)), full)
		if not e.is_empty():
			out[str(id)] = e
	return out


## One entry's words: name, line, rooms ({kind: {name, lines}}), offline ({biome_enter, room});
## keys it doesn't know (T1's rules, palette, weights, ...) are left alone. `full`: name, line
## and biome_enter are required. {} when it has no words at all.
static func read_entry(r: GameData._Reader, full: bool) -> Dictionary:
	var e := {}
	for k in ["name", "line"]:
		if full or r.data.has(k):
			var limit := MAX_NAME if k == "name" else MAX_LINE
			var t := _text(r, k, limit)
			if t != "":
				e[k] = t
	if r.data.has("rooms"):
		var rr := r.child("rooms")
		var kinds := WorldSetting.engine_room_kinds()
		var rooms := {}
		for kind in rr.keys():
			if not str(kind) in kinds:
				rr.fail(str(kind), "is not a room kind (%s)" % ", ".join(kinds))
				continue
			var kr := rr.child(str(kind))
			var room := {}
			var n := _text(kr, "name", MAX_NAME)
			if n != "":
				room["name"] = n
			var ls: Array[String] = []
			for line in kr.strings("lines", []):
				if line.length() > MAX_LINE:
					kr.fail("lines", "a line is %d characters, at most %d" % [line.length(), MAX_LINE])
				ls.append(line.left(MAX_LINE).strip_edges())
			room["lines"] = ls
			rooms[str(kind)] = room
		e["rooms"] = rooms
	if full or r.data.has("offline"):
		var orr := r.child("offline")
		var off := {}
		for k in orr.keys():
			if not str(k) in OFFLINE_KEYS:
				orr.fail(str(k), "is not a biome line key (%s)" % ", ".join(OFFLINE_KEYS))
		for k in OFFLINE_KEYS:
			if orr.data.has(k) or (full and k == "biome_enter"):
				var ls: Array[String] = []
				for line in orr.strings(k, []):
					if line.length() > MAX_LINE:
						orr.fail(k, "a line is %d characters, at most %d" % [line.length(), MAX_LINE])
					ls.append(line.left(MAX_LINE).strip_edges())
				off[k] = ls
		e["offline"] = off
	return e


static func _text(r: GameData._Reader, key: String, limit: int) -> String:
	if typeof(r.data.get(key)) != TYPE_STRING or str(r.data[key]).strip_edges() == "":
		r.fail(key, "expected text")
		return ""
	var t := str(r.data[key]).strip_edges()
	if t.length() > limit:
		r.fail(key, "is %d characters, at most %d" % [t.length(), limit])
		return t.left(limit)
	return t


static func _fallback_name(id: String, world: WorldSetting) -> String:
	var info := Biomes.info(id, world.id if world != null else "")
	var n := str(info.get("name", "")) if typeof(info) == TYPE_DICTIONARY else ""
	return n if n != "" else "The " + id.capitalize()
