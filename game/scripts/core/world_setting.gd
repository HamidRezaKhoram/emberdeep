class_name WorldSetting
extends RefCounted
## One setting ("world"): the same dungeon, rules and SRD monsters, re-skinned with
## names, room lines, people and a tone. Never numbers (docs/LEGAL.md: settings only
## rename). Loaded and checked by GameData from game/data/settings/<id>.json; the
## schema and rules are in docs/settings/README.md.
##
## A problem is reported as "file: key: what is wrong" and replaced by a fallback
## (the classic room line, the SRD monster name, ...), so a typo never breaks a game.
## Only a file that can't be a setting at all (not an object, wrong schema or id) is
## left out of the menu.

const SCHEMA := 1
const OFFLINE_KINDS: Array[String] = ["check_result", "combat_over", "short_rest", "idle"]
## Optional offline lines (0.10.0 T4): the end of a delve, the GM's mercy, a talk, the lair; a
## world without them gets the classic ones (OfflineProvider.CLASSIC_LINES). {name} is a hero's
## name, {names} the fallen heroes' names.
const OPTIONAL_OFFLINE_KINDS: Array[String] = ["delve_won", "delve_wiped", "delve_mourn", "mercy", "parley_talked", "parley_failed", "lair"]
## Optional lines the engine adds to the log at a door (docs/settings/README.md).
const DOOR_KINDS: Array[String] = ["locked", "trapped", "secret", "stairs"]
## The engine writes "The <name> hits Ana", so creature names carry no article.
const ARTICLES: Array[String] = ["the ", "a ", "an "]
## Names that must never appear in content (docs/LEGAL.md).
const FORBIDDEN: Array[String] = ["d&d", "dungeons & dragons", "dungeons and dragons"]
const MAX_NAME := 40       # room and creature names (log lines, map labels)
const MAX_ITEM := 48       # same limit as a GM place_item name
const MAX_LINE := 300      # one room or offline line
const MAX_TEXT := 1500     # blurb, dungeon, gm_tone

var id: String
var name: String
var blurb: String
var dungeon: String
var tone: Array[String] = []
var gm_tone: String
var room_names: Dictionary = {}        # room kind -> name ("hall" -> "Feasting Hall")
var room_lines: Dictionary = {}        # room kind -> Array[String], 2+ lines
var monster_flavor: Dictionary = {}    # monster key -> {name, description, instinct, voice}
var items: Array[String] = []          # flavor item names (the curios' names, in table order)
## 0.11.0 T4: the world's d20 trinket table, row 1 first: [{key: "<world>__<key>", name, text, row}]
## (`items` in the file: objects {key, name, text?}; a bare name still reads, its key made from it).
var curios: Array = []
## 0.11.0 T4: the world's own magic items in the SRD's format: [{key: "<world>__<key>", name,
## category, rarity, attunement, value_gp, played, as?, text}] (Loot.world_entry() gives the
## catalogue entry; `as` names an SRD item whose effect it shares, so it plays when that one does).
var magic_items: Array = []
var potion_name: String                # display name of the Potion of Healing
var npcs: Array = []                   # [{name, role, want, fear, voice}]
var secrets: Array[String] = []
var portents: Array[String] = []
var offline: Dictionary = {}           # "check_result" | "combat_over" | "short_rest" | "idle" -> Array[String]
var door_lines: Dictionary = {}        # "locked" | "trapped" | "secret" | "stairs" -> Array[String] (optional)
## The storyteller's lines for conditions, spells, traits and Heroic Inspiration (optional):
## line key ("cast", "cast.evocation", "condition_on.prone") -> Array[String]; the families and
## placeholders are data/rules/storyteller.json's (Storyteller.read_lines checks them).
var event_lines: Dictionary = {}
## How this world sees each species (0.9.0): species id -> one line, for the GM's STATE and the
## hero creator (optional; every shipped world has a line for every species: tests/test_species.gd).
var folk: Dictionary = {}
## What the world took and from where (0.9.0 T4: the play page's world cards say "Based on" the
## first): [{title, author, license, used}], as read from the file's `sources`.
var sources: Array = []
## The delve's heart (0.10.0 T1, scripts/core/run.gd; optional, every shipped world has one):
## {creature: a monster key with lair: true, name: what the world calls it (no article), title:
## what a hero who lived through its fall is called, words: [what it says when the party first
## sees it], felled: [a line when it falls], escort: [monster keys], won: [closing lines, the
## offline end of a won delve], lost: [closing lines for a wipe]}; {} for none.
var lair: Dictionary = {}
## Havens (0.10.0 T1): room kinds where a long rest is safest, and the lines that warm the
## narration there. {kinds: [room kinds], lines: [..]}; empty for none.
var haven_kinds: Array[String] = []
var haven_lines: Array[String] = []
## The peddler (0.11.0 T3, scripts/core/shop.gd): {name: who trades at the stair landings, as the
## log writes it ("Pip Lanternbag", "a peddler"), line: how they greet the party}; {} for the
## classic one (data/rules/shop.json `peddler`).
var peddler: Dictionary = {}
## The biomes' words (0.12.0 T2, BiomeWords): biome id -> {name?, line?, rooms?: {kind: {name,
## lines}}, offline?: {biome_enter, room}}, read from the file's `biomes` (T1's `rules` beside
## them is Biomes'); {} for none.
var biome_words: Dictionary = {}


## Reads one setting file's JSON. Returns null when it can't be a setting at all;
## otherwise a setting with every problem reported in `errors` and replaced by a fallback.
## Needs GameData's dungeon, monsters and consumables loaded (it checks against them).
static func from_data(data: Variant, path: String, file_id: String, errors: Array[String]) -> WorldSetting:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("%s: not a JSON object (syntax error?)" % path)
		return null
	var r := GameData._Reader.new(data, path, errors)
	if typeof(data.get("schema")) not in [TYPE_INT, TYPE_FLOAT] or int(data["schema"]) != SCHEMA:
		r.fail("schema", "expected %d, got %s (this game reads schema %d only)" % [SCHEMA, str(data.get("schema")), SCHEMA])
		return null
	var s := WorldSetting.new()
	s.id = r.str_("id", "")
	if s.id != file_id:
		r.fail("id", "'%s' must match the file name '%s'" % [s.id, file_id])
		return null
	if not is_valid_id(s.id):
		r.fail("id", "'%s' must be lowercase letters, digits and underscores, starting with a letter" % s.id)
		return null
	s.name = _text(r, "name", s.id.capitalize(), MAX_NAME)
	s.blurb = _text(r, "blurb", "", MAX_TEXT)
	s.dungeon = _text(r, "dungeon", "", MAX_TEXT)
	s.gm_tone = _text(r, "gm_tone", "", MAX_TEXT)
	s.tone = r.strings("tone", ["old"])
	if s.tone.size() > 6:
		r.fail("tone", "at most 6 mood words")
		s.tone.resize(6)
	s._read_sources(r)
	s._read_rooms(r)
	s._read_monsters(r)
	s._read_items(r)
	s._read_people(r)
	s._read_offline(r.child("offline"))
	if data.has("door_lines"):
		s._read_door_lines(r.child("door_lines"))
	if data.has("event_lines"):
		s.event_lines = Storyteller.read_lines(r.child("event_lines"))
	if data.has("folk"):
		s._read_folk(r.child("folk"))
	if data.has("lair"):
		s._read_lair(r.child("lair"))
	if data.has("havens"):
		s._read_havens(r.child("havens"))
	if data.has("peddler"):
		s._read_peddler(r.child("peddler"))
	if data.has("biomes"):
		s.biome_words = BiomeWords.read_world(r.child("biomes"))   # 0.12.0 T2: the biomes' words
	s._check_forbidden(data, r)
	return s


## 0.11.0 T3: {name, line} of the world's peddler; a missing or too long field: the classic one's.
func _read_peddler(r: GameData._Reader) -> void:
	var n := _text(r, "name", "", MAX_NAME)
	var l := _text(r, "line", "", MAX_LINE)
	if n != "":
		peddler = {"name": n, "line": l}


static func is_valid_id(text: String) -> bool:
	var re := RegEx.create_from_string("^[a-z][a-z0-9_]{0,39}$")
	return re.search(text) != null


## The room kinds a setting must cover: the generator's kinds plus the start room's (and
## the start room's of every level below the first).
static func engine_room_kinds() -> Array[String]:
	var kinds: Array[String] = [GameData.dungeon.start_kind]
	if not GameData.dungeon.landing_kind in kinds:
		kinds.append(GameData.dungeon.landing_kind)
	if not GameData.dungeon.lair_kind in kinds:   # 0.10.0 T1: the delve's heart on its last level
		kinds.append(GameData.dungeon.lair_kind)
	for k in GameData.dungeon.room_kinds:
		if not k in kinds:
			kinds.append(k)
	return kinds


func room_name(kind: String) -> String:
	return str(room_names.get(kind, kind))


func monster_name(key: String) -> String:
	return str(monster_flavor[key]["name"]) if monster_flavor.has(key) else ""


func instinct(key: String) -> String:
	return str(monster_flavor[key].get("instinct", "")) if monster_flavor.has(key) else ""


# --- readers -----------------------------------------------------------------

static func _text(r: GameData._Reader, key: String, default: String, limit: int) -> String:
	if typeof(r.data.get(key)) != TYPE_STRING:
		r.fail(key, "expected text")
		return default
	var t := str(r.data[key]).strip_edges()
	if t.is_empty():
		r.fail(key, "must not be empty")
		return default
	if t.length() > limit:
		r.fail(key, "is %d characters, at most %d" % [t.length(), limit])
		return t.left(limit)
	return t


func _read_sources(r: GameData._Reader) -> void:
	var list := r.array("sources")
	if list.is_empty():
		r.fail("sources", "list what the setting took and from where (at least one source)")
	for i in list.size():
		var e := GameData._Reader.new(list[i], "%s: sources[%d]" % [r.path, i], r.errors)
		var entry := {}
		for key in ["title", "author", "license", "used"]:
			entry[key] = _text(e, key, "?", MAX_TEXT)
		sources.append(entry)


func _read_rooms(r: GameData._Reader) -> void:
	var kinds := engine_room_kinds()
	var list := r.array("room_kinds")
	for i in list.size():
		var e := GameData._Reader.new(list[i], "%s: room_kinds[%d]" % [r.path, i], r.errors)
		var kind := e.str_("kind", "")
		if not kind in kinds:
			e.fail("kind", "'%s' is not a room kind (dungeon.json room_kinds or the start room's '%s')" % [kind, GameData.dungeon.start_kind])
			continue
		if room_names.has(kind):
			e.fail("kind", "'%s' is listed twice" % kind)
			continue
		room_names[kind] = _text(e, "name", kind.capitalize(), MAX_NAME)
		var lines: Array[String] = []
		for line in e.strings("lines", []):
			if line.length() > MAX_LINE:
				e.fail("lines", "a line is %d characters, at most %d" % [line.length(), MAX_LINE])
				line = line.left(MAX_LINE)
			lines.append(line.strip_edges())
		if lines.size() < 2:
			e.fail("lines", "needs at least 2 lines, got %d" % lines.size())
		if not lines.is_empty():
			room_lines[kind] = lines
	for kind in kinds:
		if not room_names.has(kind):
			r.fail("room_kinds", "'%s' is missing (the classic description is used)" % kind)


func _read_monsters(r: GameData._Reader) -> void:
	var section := r.child("monster_flavor")
	for key in section.keys():
		var e := section.child(key)
		if not GameData.monsters.has(key):
			section.fail(key, "is not a monster key in monsters.json")
			continue
		var n := _text(e, "name", "", MAX_NAME)
		if n.is_empty():
			continue
		for a in ARTICLES:
			if n.to_lower().begins_with(a):
				e.fail("name", "'%s' starts with '%s'; the engine adds 'The' itself" % [n, a.strip_edges()])
				n = n.substr(a.length())
		monster_flavor[key] = {
			"name": n,
			"description": _text(e, "description", "", MAX_LINE),
			"instinct": _text(e, "instinct", "", MAX_LINE),
			"voice": _text(e, "voice", "", MAX_LINE),
		}


func _read_items(r: GameData._Reader) -> void:
	var list := r.array("items")
	if list.is_empty():
		r.fail("items", "must not be empty")
	if list.size() > Loot.TABLE_MAX:
		r.fail("items", "at most %d (a d%d table); the rest are left out" % [Loot.TABLE_MAX, Loot.TABLE_MAX])
	var keys := {}
	for i in list.size():
		var e = list[i]
		var entry := {}
		if typeof(e) == TYPE_STRING:
			entry = {"key": Loot.slug(e), "name": e, "text": ""}
		elif typeof(e) == TYPE_DICTIONARY:
			var er := GameData._Reader.new(e, "%s: items[%d]" % [r.path, i], r.errors)
			entry = {"key": er.str_("key", ""), "name": er.str_("name", ""), "text": str(e.get("text", "")).left(MAX_LINE) if typeof(e.get("text", "")) == TYPE_STRING else ""}
		var item_name := str(entry.get("name", ""))
		var key := str(entry.get("key", ""))
		if item_name == "":
			r.fail("items", "entry %d has no name" % i)
		elif GameData._consumable_by_name.has(item_name):   # (not consumable_named(): GameData is still loading)
			r.fail("items", "'%s' is a consumable's name and would be a real item; use potion_name for its display name" % item_name)
		elif item_name.length() > MAX_ITEM:
			r.fail("items", "'%s' is longer than %d characters" % [item_name, MAX_ITEM])
		elif not is_valid_id(key):
			r.fail("items", "'%s': key '%s' must be lowercase letters, digits and underscores" % [item_name, key])
		elif keys.has(key):
			r.fail("items", "key '%s' is repeated" % key)
		elif curios.size() < Loot.TABLE_MAX:
			keys[key] = true
			items.append(item_name)
			curios.append({"key": "%s__%s" % [id, key], "name": item_name, "text": entry["text"], "row": curios.size() + 1})
	potion_name = _text(r, "potion_name", "a potion of healing", MAX_ITEM)
	if r.data.has("magic_items"):
		magic_items = Loot.read_magic_items(r, id, keys)


func _read_people(r: GameData._Reader) -> void:
	var list := r.array("npcs")
	for i in list.size():
		var e := GameData._Reader.new(list[i], "%s: npcs[%d]" % [r.path, i], r.errors)
		var person := {}
		for key in ["name", "role", "want", "fear", "voice"]:
			person[key] = _text(e, key, "", MAX_LINE)
		if not str(person["name"]).is_empty():
			npcs.append(person)
	secrets = r.strings("secrets", [])
	portents = r.strings("portents", [])
	if secrets.size() > 12:
		r.fail("secrets", "at most 12 (the GM sees three at a time)")
		secrets.resize(12)


func _read_offline(r: GameData._Reader) -> void:
	for kind in OFFLINE_KINDS:
		var lines: Array[String] = []
		for line in r.strings(kind, []):
			lines.append(line.left(MAX_LINE))
		offline[kind] = lines
	for kind in OPTIONAL_OFFLINE_KINDS:
		if r.data.has(kind):
			var lines: Array[String] = []
			for line in r.strings(kind, []):
				lines.append(line.left(MAX_LINE))
			offline[kind] = lines


func _read_door_lines(r: GameData._Reader) -> void:
	for key in r.keys():
		if not key in DOOR_KINDS:
			r.fail(key, "is not a door kind (%s)" % ", ".join(DOOR_KINDS))
	for kind in DOOR_KINDS:
		if not r.data.has(kind):
			continue
		var lines: Array[String] = []
		for line in r.strings(kind, []):
			if line.length() > MAX_LINE:
				r.fail(kind, "a line is %d characters, at most %d" % [line.length(), MAX_LINE])
			lines.append(line.left(MAX_LINE).strip_edges())
		door_lines[kind] = lines


## lair (0.10.0 T1): the dread creature, its words and the end's lines. The creature key is
## checked against monsters.json once the monsters are loaded (GameData._check_goal()).
func _read_lair(r: GameData._Reader) -> void:
	var out := {"creature": r.str_("creature", ""), "name": "", "title": "", "words": [], "felled": [], "escort": [], "won": [], "lost": []}
	var n := _text(r, "name", "", MAX_NAME)
	for a in ARTICLES:
		if n.to_lower().begins_with(a):
			r.fail("name", "'%s' starts with '%s'; the engine adds 'the' itself" % [n, a.strip_edges()])
			n = n.substr(a.length())
	out["name"] = n
	out["title"] = _text(r, "title", "", 24)
	for key in ["words", "felled", "won", "lost"]:
		var lines: Array = []
		for line in r.strings(key, []):
			if line.length() > MAX_LINE:
				r.fail(key, "a line is %d characters, at most %d" % [line.length(), MAX_LINE])
			lines.append(line.left(MAX_LINE).strip_edges())
		out[key] = lines
	out["escort"] = Array(r.strings("escort", []))
	lair = out


## havens (0.10.0 T1): {kinds: [room kinds], lines: [..]}.
func _read_havens(r: GameData._Reader) -> void:
	var known := engine_room_kinds()
	for k in r.strings("kinds", []):
		if k in known and k != GameData.dungeon.lair_kind:
			haven_kinds.append(k)
		else:
			r.fail("kinds", "'%s' is not a room kind a haven can be" % k)
	for line in r.strings("lines", []):
		haven_lines.append(line.left(MAX_LINE).strip_edges())


## folk: {species id: a line} (needs GameData's species loaded: heroes.json is read first).
func _read_folk(r: GameData._Reader) -> void:
	for key in r.keys():
		if not GameData.species.has(key):
			r.fail(key, "is not a species (%s)" % ", ".join(GameData.species.keys()))
			continue
		folk[key] = _text(r, key, "", MAX_LINE)


## Scans every text value (keys starting with "_" are notes and skipped).
func _check_forbidden(v: Variant, r: GameData._Reader, where: String = "") -> void:
	if v is Dictionary:
		for k in v:
			if not str(k).begins_with("_"):
				_check_forbidden(v[k], r, (where + "." if where != "" else "") + str(k))
	elif v is Array:
		for i in v.size():
			_check_forbidden(v[i], r, "%s[%d]" % [where, i])
	elif v is String:
		var low := (v as String).to_lower()
		for word in FORBIDDEN:
			if word in low:
				r.fail(where, "contains '%s', a trademark (docs/LEGAL.md)" % word)
