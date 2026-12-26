class_name Loot
extends RefCounted
## Loot and starting items (0.11.0 T4, ROADMAP "Loot tables", "Random starting items", "Curios and
## world items"; DESIGN_NOTES 9.5; data/rules/loot.json, docs/DATA.md "Loot").
##
## What a new room holds is rolled by the engine when its door opens (GameState._populate_room
## calls populate()): one roll on the room's depth band, one more on `secret` for a room behind a
## secret door, and the lair's hoard (`lair`) in the delve's heart. Each roll draws on the
## dungeon's RNG for that room and table only (`loot:<room id>:<table>`), and the finds are laid
## on the floor on `loot-place:<room id>`, so the creatures a room holds never change with loot,
## and a seed reproduces every find on every peer and in replays. Rare things (loot.json
## rare_from) come up only in the lair, or behind a secret door from dungeon level rare_from_level.
##
## Every new hero starts with its class kit, balance.json starting_items, one trinket rolled on the
## world's d20 table (each world file's `items`; the classic dungeon's in loot.json) and one piece
## of useful gear from loot.json starting.gear: starting_items(), on the hero's own RNG from the
## delve's seed and the hero's place in the party, or from the choice's `kit_roll` when the player
## rolled in the hero creator (reroll()), so the creator can show what they will get.
##
## API (items-contract.md):
##   Loot.roll(gs, room_id, band, world, biome) -> [{key, n}, {gold_cp}]     one table's finds
##   Loot.populate(gs, room)                                                   the room hook
##   Loot.room_loot(gs, room_id) -> [{key, n, at: [x, y]}, {gold_cp, at}]      what lies there now
##   Loot.starting_items(seed, hero_index, class_id, world, kit_roll = 0) -> [{key, n, what, row}]
##   Loot.describe_starting(items, world) -> "a twist of rowan ... and a healer's kit"
##   Loot.choice_line(choice, world) -> the hero card's "Rolled for you: ..." line
##   Loot.reroll(choice, rng?) -> the choice with a new kit_roll (the creator, outside a game)
##   Loot.hoard_facts(gs) -> [{name, key?, n?, gold_cp?, rarity, taken}] (delve_over `hoard`)
##   Loot.world_entry(key) / world_entries(): world items and curios as catalogue entries
##
## Floor items (GameState.items) this adds: {id, name, pos, key, n} and coins {id, name, pos,
## gold_cp}; `name` is the words the log, the map and the GM see. T2's pick_up takes them.

const LOOT_PATH_NAME := "loot.json"
const TABLE_MAX := 20          # a world's trinket table is a d20
const KIT_ROLL_MAX := 999999   # a creator's roll (Character.choice keeps 1..this)
const MAGIC_CATEGORIES: Array[String] = ["armor", "potion", "ring", "rod", "scroll", "staff", "wand", "weapon", "wondrous"]
const KINDS: Array[String] = ["coins", "item", "magic", "trinket", "world"]
const NO_TILE := Vector2i(-99999, -99999)   # GameState.NO_TILE

static var tables: Dictionary = {}       # table id -> {from_depth (-1: not a depth band), chance, finds, always, entries}
static var bands: Array = []             # [[from_depth, table id]] by from_depth
static var rarities: Array[String] = []
static var rare_rank := 3
static var rare_from_level := 3
static var coin_units: Dictionary = {"cp": 1, "sp": 10, "ep": 50, "gp": 100, "pp": 1000}
static var starting_gear: Array = []     # [{key, n}]
static var classic_curios: Array = []    # [{key: "classic__<key>", name, text, row}]
static var classic_magic: Array = []     # the classic dungeon's own magic items (loot.json classic_magic_items), as a world's magic_items
static var curio_value_cp := 100
static var _pools: Dictionary = {}       # _magic_pool()'s answers (the catalogue doesn't change between loads)


# --- data ------------------------------------------------------------------------------------

static func load_from(r: GameData._Reader) -> void:
	_pools.clear()
	tables.clear()
	bands.clear()
	starting_gear.clear()
	classic_curios.clear()
	classic_magic.clear()
	rarities.assign(r.strings("rarities", ["mundane", "common", "uncommon", "rare", "very_rare", "legendary", "artifact"]))
	rare_rank = maxi(1, rarities.find(r.str_("rare_from", "rare")))
	rare_from_level = r.int_("rare_from_level", 3, 1, 99)
	curio_value_cp = r.int_("curio_value_cp", 100, 0, 100000) if r.data.has("curio_value_cp") else 100
	var units := r.child("coins")
	for u in ["cp", "sp", "ep", "gp", "pp"]:
		coin_units[u] = units.int_(u, int(coin_units[u]), 1, 1000000)
	var gear := r.child("starting").array("gear")
	for i in gear.size():
		var e := GameData._Reader.new(gear[i], "%s: starting.gear[%d]" % [r.path, i], r.errors)
		var key := e.str_("key", "")
		if key != "":
			starting_gear.append({"key": key, "n": e.int_("n", 1, 1, 20) if e.data.has("n") else 1})
	var t := r.child("tables")
	for id in t.keys():
		var tr := t.child(id)
		var table := {"from_depth": tr.int_("from_depth", 0, 0, 1000) if tr.data.has("from_depth") else -1,
			"chance": tr.float_("chance", 1.0, 0.0, 1.0), "finds": tr.str_("finds", "1"), "always": [], "entries": []}
		if not str(table["finds"]).is_valid_int() and Dice.parse(str(table["finds"])).is_empty():
			tr.fail("finds", "'%s' is not a number or dice like 1d2" % table["finds"])
			table["finds"] = "1"
		for part in ["always", "entries"]:
			if not tr.data.has(part):
				if part == "entries":
					tr.fail(part, "missing")
				continue
			var list := tr.array(part)
			for i in list.size():
				var e := _read_entry(GameData._Reader.new(list[i], "%s.%s[%d]" % [tr.path, part, i], r.errors), part == "entries")
				if not e.is_empty():
					table[part].append(e)
		tables[str(id)] = table
		if int(table["from_depth"]) >= 0:
			bands.append([int(table["from_depth"]), str(id)])
	bands.sort_custom(func(a, b): return int(a[0]) < int(b[0]))
	if bands.is_empty() or int(bands[0][0]) != 0:
		r.fail("tables", "one depth band must start at from_depth 0")
	var list := r.array("classic_curios")
	var seen := {}
	for i in mini(list.size(), TABLE_MAX):
		var e := GameData._Reader.new(list[i], "%s: classic_curios[%d]" % [r.path, i], r.errors)
		var key := e.str_("key", "")
		var item_name := e.str_("name", "")
		if not WorldSetting.is_valid_id(key) or seen.has(key) or item_name == "" or item_name.length() > WorldSetting.MAX_ITEM:
			e.fail("key", "'%s' must be a new lower_snake_case key with a name of 1-%d characters" % [key, WorldSetting.MAX_ITEM])
			continue
		seen[key] = true
		classic_curios.append({"key": "classic__" + key, "name": item_name, "text": str(e.data.get("text", "")).left(WorldSetting.MAX_LINE), "row": classic_curios.size() + 1})
	if list.size() > TABLE_MAX:
		r.fail("classic_curios", "at most %d (a d%d table)" % [TABLE_MAX, TABLE_MAX])
	if r.data.has("classic_magic_items"):   # 0.11.0 integration: the classic dungeon's own magic items (ours, not the SRD's)
		classic_magic = read_magic_items(GameData._Reader.new({"magic_items": r.data["classic_magic_items"]}, r.path + ": classic_magic_items", r.errors), "classic", seen)


static func _read_entry(e: GameData._Reader, weighted: bool) -> Dictionary:
	var kind := e.str_("kind", "")
	if not kind in KINDS:
		e.fail("kind", "'%s' is not one of %s" % [kind, ", ".join(KINDS)])
		return {}
	var out := {"kind": kind, "weight": e.int_("weight", 1, 1, 100000) if weighted else 0}
	match kind:
		"coins":
			out["dice"] = e.dice("dice", "1d6")
			out["unit"] = e.str_("unit", "gp")
			if not coin_units.has(out["unit"]):
				e.fail("unit", "'%s' is not cp, sp, ep, gp or pp" % out["unit"])
				out["unit"] = "gp"
		"item":
			var keys: Array = []
			if e.data.has("key"):
				keys.append(e.str_("key", ""))
			if e.data.has("keys"):
				keys.append_array(e.strings("keys", []))
			keys = keys.filter(func(k): return str(k) != "")
			if keys.is_empty():
				e.fail("key", "an item entry needs key or keys")
				return {}
			out["keys"] = keys
			out["n"] = str(e.data.get("n", "1"))
			if not out["n"].is_valid_int() and Dice.parse(out["n"]).is_empty():
				e.fail("n", "'%s' is not a number or dice" % out["n"])
				out["n"] = "1"
		"magic", "world":
			if e.data.has("rarity") or kind == "magic":
				out["rarity"] = e.str_("rarity", "common")
				if not out["rarity"] in rarities or out["rarity"] == "mundane":
					e.fail("rarity", "'%s' is not a magic item's rarity" % out["rarity"])
					out["rarity"] = "common"
			if e.data.has("category"):
				out["category"] = e.str_("category", "")
			if e.data.has("played"):
				out["played"] = e.bool_("played", false)
	for f in ["world", "biome"]:
		if e.data.has(f):
			out[f] = e.strings(f, [])
	if e.data.has("min_level"):
		out["min_level"] = e.int_("min_level", 1, 1, 99)
	return out


## Every key loot.json and the worlds name that the catalogue (GameData.item) doesn't know, and
## every world item whose `as` isn't a catalogue item: ["loot.json: tables.shallow: 'x'", ...].
static func problems() -> Array[String]:
	var out: Array[String] = []
	for g in starting_gear:
		if GameData.item(str(g["key"])).is_empty():
			out.append("loot.json: starting.gear: '%s' is not a catalogue item" % g["key"])
	for id in tables:
		for part in ["always", "entries"]:
			for e in tables[id][part]:
				for k in e.get("keys", []):
					if GameData.item(str(k)).is_empty():
						out.append("loot.json: tables.%s: '%s' is not a catalogue item" % [id, k])
	for wid in GameData.settings:
		for m in (GameData.settings[wid] as WorldSetting).magic_items:
			if str(m.get("as", "")) != "" and GameData.item(str(m["as"])).is_empty():
				out.append("%s: magic_items: %s plays as '%s', which is not a catalogue item" % [wid, m["key"], m["as"]])
	out.append_array(key_problems())
	return out


## 0.11.0 integration: every item key the other files name that the catalogue doesn't know:
## items.json (magic, thrown, their bases and ammunition, coins, legacy_names), shop.json
## (always), heroes.json's kits (weapons, extra weapons, armour), balance.json's starting items,
## and every world's curios and magic items. [] when all are known.
static func key_problems() -> Array[String]:
	var out: Array[String] = []
	var rules := Inventory.rules()
	var named := {}   # key -> where it was named
	for sec in ["magic", "thrown"]:
		var d: Dictionary = rules.get(sec, {})
		for k in d:
			if str(k).begins_with("_"):
				continue
			named[str(k)] = "items.json: %s" % sec
			var m = d[k]
			if typeof(m) != TYPE_DICTIONARY:
				continue
			for f in ["default_base", "ammo"]:
				if typeof(m.get(f)) == TYPE_STRING and not str(m[f]) in ["armor", "weapon", "shield", ""]:
					named[str(m[f])] = "items.json: %s.%s.%s" % [sec, k, f]
			for b in m.get("bases", []):
				named[str(b)] = "items.json: %s.%s.bases" % [sec, k]
	for k in rules.get("coins", {}):
		named[str(k)] = "items.json: coins"
	for nm in rules.get("legacy_names", {}):
		named[str(rules["legacy_names"][nm])] = "items.json: legacy_names"
	for k in Shop.always:
		named[str(k)] = "shop.json: always"
	for k in GameData.weapons:
		if GameData.item(str(k)).is_empty() and not "__" in str(k):
			named[str(k)] = "heroes.json: weapons"
	for k in GameData.armor:
		named[str(rules.get("kit_keys", {}).get(k, k))] = "heroes.json: armor"
	for nm in GameData.balance.starting_items:
		named[Inventory.legacy_key(str(nm), "")] = "balance.json: starting_items"
	for k in named:
		if GameData.item(str(k)).is_empty():
			out.append("%s: '%s' is not a catalogue item" % [named[k], k])
	return out


## A world file's magic_items (WorldSetting._read_items): SRD-format entries keyed <world>__<key>.
static func read_magic_items(r: GameData._Reader, world: String, curio_keys: Dictionary) -> Array:
	var out: Array = []
	var list := r.array("magic_items")
	for i in list.size():
		var e := GameData._Reader.new(list[i], "%s: magic_items[%d]" % [r.path, i], r.errors)
		var key := e.str_("key", "")
		if not WorldSetting.is_valid_id(key) or curio_keys.has(key) or out.any(func(m): return m["key"] == "%s__%s" % [world, key]):
			e.fail("key", "'%s' must be a new lower_snake_case key" % key)
			continue
		var m := {"key": "%s__%s" % [world, key], "name": e.str_("name", key.capitalize()).left(WorldSetting.MAX_NAME),
			"category": e.str_("category", "wondrous"), "rarity": e.str_("rarity", "uncommon"),
			"attunement": e.data.get("attunement", false), "value_gp": e.int_("value_gp", 0, 0, 10000000),
			"played": e.bool_("played", false), "text": e.str_("text", "").left(WorldSetting.MAX_LINE * 2), "world": world}
		if not m["category"] in MAGIC_CATEGORIES:
			e.fail("category", "'%s' is not one of %s" % [m["category"], ", ".join(MAGIC_CATEGORIES)])
			m["category"] = "wondrous"
		if not m["rarity"] in ["common", "uncommon", "rare", "very_rare", "legendary", "artifact"]:
			e.fail("rarity", "'%s' is not a magic item's rarity" % m["rarity"])
			m["rarity"] = "uncommon"
		if typeof(m["attunement"]) not in [TYPE_BOOL, TYPE_STRING]:
			e.fail("attunement", "expected true, false or a requirement")
			m["attunement"] = false
		if e.data.has("as"):
			m["as"] = e.str_("as", "")
		out.append(m)
	if out.size() > 8:
		r.fail("magic_items", "at most 8")
		out.resize(8)
	return out


# --- world items and curios as catalogue entries ------------------------------------------

## The trinket table of `world` ("" or "classic": the classic dungeon's).
static func curios_of(world: String) -> Array:
	GameData.ensure_loaded()
	var w: WorldSetting = GameData.settings.get(world)
	return w.curios if w != null and not w.curios.is_empty() else classic_curios


static func magic_of(world: String) -> Array:
	GameData.ensure_loaded()
	var w: WorldSetting = GameData.settings.get(world)
	return w.magic_items if w != null else classic_magic   # "" or "classic": the classic dungeon's


## A world item or curio as the catalogue gives items (items-contract.md: key, name, category,
## rarity, value_cp, played, plus text, world, row or attunement and as); {} for an unknown key.
## A world magic item with `as` plays when that catalogue item does.
static func world_entry(key: String) -> Dictionary:
	if not "__" in key:
		return {}
	return GameData.item(key)   # registered by register_catalogue() while the data loads


## The catalogue entry a curio or world magic item is registered as (GameData.register_items):
## items-contract.md's key, name, category, rarity, value, played, plus text, world, row or
## attunement and `as` (an SRD item whose effect it shares: Inventory.magic() follows it).
static func _entry_of(c: Dictionary, trinket: bool) -> Dictionary:
	if trinket:
		return {"key": c["key"], "name": c["name"], "category": "trinket", "rarity": "mundane", "value_cp": curio_value_cp,
			"played": false, "text": c["text"], "row": c["row"]}
	var out: Dictionary = c.duplicate()
	out.erase("world")
	if str(out.get("as", "")) != "" and not Inventory.magic(str(out["as"])).is_empty():
		out["played"] = true   # it plays as the item it names, so it is played when that one is
	return out


## Adds the classic dungeon's curios and every world's curios and magic items to T1's catalogue
## (0.11.0 integration; GameData.load_all, after load_from and the settings), so GameData.item()
## and items_by() know every `<world>__<key>` and `classic__<key>`.
static func register_catalogue() -> void:
	_pools.clear()
	var classic: Array = classic_curios.map(func(c): return _entry_of(c, true))
	classic.append_array(classic_magic.map(func(m): return _entry_of(m, false)))
	GameData.register_items("classic", classic, LOOT_PATH_NAME + ": classic_curios, classic_magic_items")
	for wid in GameData.settings:
		var w: WorldSetting = GameData.settings[wid]
		var list: Array = w.curios.map(func(c): return _entry_of(c, true))
		list.append_array(w.magic_items.map(func(m): return _entry_of(m, false)))
		GameData.register_items(str(wid), list, "%s.json: items, magic_items" % wid)


static func world_entries() -> Array:
	return GameData.items_by({"source": ["classic"] + GameData.settings.keys()})


## How an item reads in a sentence: "a healer's kit", "the Barrow-Seax", "a dented gold cup".
static func item_words(key: String, n: int = 1) -> String:
	if key == "potion_of_healing":
		var spec := GameData.consumable_named("a potion of healing")
		if spec != null:
			return spec.name if n == 1 else "%d potions of healing" % n
	var e := GameData.item(key)
	var nm := str(e.get("name", key.replace("_", " ")))
	if "__" in key:   # a curio ("a dented gold cup") or a world's named thing ("The Barrow-Seax"): as the world wrote it
		return nm if n == 1 else "%s (x%d)" % [nm, n]
	var low := nm.to_lower()   # a catalogue name in a sentence: "Healer's Kit" -> "a healer's kit"
	if n > 1:
		var plural := low if low.ends_with("s") else (low + "es" if low.ends_with("ch") or low.ends_with("sh") or low.ends_with("x") else low + "s")
		return "%d %s" % [n, plural]
	return ("an " if low.substr(0, 1) in ["a", "e", "i", "o", "u"] else "a ") + low


## Copper as gold, then silver and copper (ROADMAP 0.11.0: coins shown as gold): "128 gp 5 sp"
## ("no coins" for 0).
static func coin_text(cp: int) -> String:
	var parts: Array = []
	var left := maxi(0, cp)
	for u in ["gp", "sp", "cp"]:
		var each := int(coin_units[u])
		var k := left / each
		if k > 0:
			parts.append("%d %s" % [k, u])
			left -= k * each
	return " ".join(parts) if not parts.is_empty() else "no coins"


# --- rolling ------------------------------------------------------------------------------

## The depth band (a table id) for a room at `depth`: the last band whose from_depth is at most it.
static func band_for_depth(depth: int) -> String:
	GameData.ensure_loaded()
	var id := ""
	for b in bands:
		if int(b[0]) <= depth:
			id = str(b[1])
	return id


## The biome of a room: its `region` (0.12.0 T1, DungeonGenerator; "" for a room built before).
static func biome_of(room: Dictionary) -> String:
	return str(room.get("region", room.get("biome", "")))


## One roll on table `band` for room `room_id`: [{key, n} | {gold_cp}], on the dungeon's RNG
## loot:<room id>:<band> (the same on every peer and in replays). `world` a setting id or ""
## (classic); `biome` "" for none.
static func roll(gs: Node, room_id: int, band: String, world: String, biome: String = "") -> Array:
	GameData.ensure_loaded()
	if not tables.has(band) or gs.dungeon == null:
		return []
	return roll_with(gs.dungeon.rng_for("loot:%d:%s" % [room_id, band]), band, world, biome, int(gs.dungeon_level) + 1)


## roll() with its own RNG and dungeon level (1 is the first): pure but for the RNG.
static func roll_with(rng: RandomNumberGenerator, band: String, world: String, biome: String, level: int) -> Array:
	var t: Dictionary = tables.get(band, {})
	if t.is_empty():
		return []
	var out: Array = []
	if float(t["chance"]) < 1.0 and rng.randf() >= float(t["chance"]):
		return out
	var rare_ok := band == "lair" or (band == "secret" and level >= rare_from_level)
	for e in t["always"]:
		_add_find(out, _draw(e, rng, world, rare_ok))
	var pool: Array = t["entries"].filter(func(e): return _fits(e, world, biome, level))
	var total := 0
	for e in pool:
		total += int(e["weight"])
	var finds := _count(str(t["finds"]), rng)
	for i in finds:
		if total <= 0:
			break
		var at := rng.randi_range(1, total)
		for e in pool:
			at -= int(e["weight"])
			if at <= 0:
				_add_find(out, _draw(e, rng, world, rare_ok))
				break
	return out


static func _add_find(out: Array, f: Dictionary) -> void:
	if not f.is_empty():
		out.append(f)


static func _fits(e: Dictionary, world: String, biome: String, level: int) -> bool:
	if e.has("world") and not (world if world != "" else "classic") in e["world"]:
		return false
	if e.has("biome") and not biome in e["biome"]:
		return false
	if int(e.get("min_level", 1)) > level:
		return false
	if e["kind"] == "world" and magic_of(world).is_empty():
		return false   # the classic dungeon has no world items: the draw is made on the rest
	return true


static func _count(expr: String, rng: RandomNumberGenerator) -> int:
	if expr.is_valid_int():
		return maxi(0, int(expr))
	var d := Dice.new(1)
	d.rng = rng
	return maxi(0, int(d.roll(expr).get("total", 0)))


static func _draw(e: Dictionary, rng: RandomNumberGenerator, world: String, rare_ok: bool) -> Dictionary:
	match str(e["kind"]):
		"coins":
			return {"gold_cp": _count(str(e["dice"]), rng) * int(coin_units[str(e["unit"])])}
		"item":
			var keys: Array = e["keys"]
			var key := str(keys[rng.randi_range(0, keys.size() - 1)])
			if GameData.item(key).is_empty():
				return {}
			return {"key": key, "n": maxi(1, _count(str(e["n"]), rng))}
		"trinket":
			var table := curios_of(world)
			return {} if table.is_empty() else {"key": str(table[rng.randi_range(0, table.size() - 1)]["key"]), "n": 1}
		"magic", "world":
			var rarity := str(e.get("rarity", ""))
			if rarity != "" and rarities.find(rarity) >= rare_rank and not rare_ok:
				rarity = rarities[rare_rank - 1]   # Rare things only in the lair or behind a deep secret door
			var pool := _magic_pool(str(e["kind"]), rarity, str(e.get("category", "")), e.get("played", null), world)
			if rarity == "" and not rare_ok:
				pool = pool.filter(func(k): return not is_rare(str(k)))   # a world draw of any rarity: not its Rare things here
			if pool.is_empty() and str(e["kind"]) == "world":
				pool = _magic_pool("magic", rarity, "", null, world)
			if pool.is_empty():
				return {}
			return {"key": str(pool[rng.randi_range(0, pool.size() - 1)]), "n": 1}
	return {}


## The keys a magic draw picks among, sorted (so a seed picks the same item whatever order the
## catalogue lists them in): the catalogue's (not a world's) or the world's own magic items.
static func _magic_pool(kind: String, rarity: String, category: String, played: Variant, world: String) -> Array:
	var ck := "%s|%s|%s|%s|%s" % [kind, rarity, category, str(played), world]
	if not _pools.has(ck):
		_pools[ck] = _magic_pool_uncached(kind, rarity, category, played, world)
	return _pools[ck]


static func _magic_pool_uncached(kind: String, rarity: String, category: String, played: Variant, world: String) -> Array:
	var keys: Array = []
	if kind == "world":
		for m in magic_of(world):
			if rarity == "" or m["rarity"] == rarity:
				keys.append(str(m["key"]))
	else:
		var filter := {"rarity": rarity}
		if category != "":
			filter["category"] = category
		for it in GameData.items_by(filter):
			var k := str(it.get("key", ""))
			if k == "" or "__" in k or str(it.get("rarity", "")) != rarity:
				continue
			if played != null and bool(it.get("played", false)) != bool(played):
				continue
			keys.append(k)
		if keys.is_empty() and played != null:
			return _magic_pool_uncached(kind, rarity, category, null, world)
	keys.sort()
	return keys


## Whether the finds may hold a Rare thing: for tests and the bot measure.
static func rarity_of(key: String) -> String:
	return str(GameData.item(key).get("rarity", "mundane"))


static func is_rare(key: String) -> bool:
	return rarities.find(rarity_of(key)) >= rare_rank


# --- the room hook ------------------------------------------------------------------------

## A new room's loot (GameState._populate_room, after its creatures): the depth band's roll, the
## `secret` roll behind a secret door (dungeon.json doors.secret_item), or the lair's hoard, laid
## on the floor. The lair's finds are remembered in run_state.hoard for the end screen.
static func populate(gs: Node, room: Dictionary) -> void:
	var rid := int(room["id"])
	var world := str(gs.setting_id)
	var biome := biome_of(room)
	var finds: Array = []
	var lair: bool = room.get("lair", false) and str(gs.run_length) != ""
	if lair:
		finds = roll(gs, rid, "lair", world, biome)
	else:
		finds = roll(gs, rid, band_for_depth(int(room["depth"])), world, biome)
		if room.get("secret", false) and GameData.dungeon.secret_item:
			finds.append_array(roll(gs, rid, "secret", world, biome))
	var ids := place(gs, room, finds, gs.dungeon.rng_for("loot-place:%d" % rid))
	if lair and typeof(gs.run_state) == TYPE_DICTIONARY and not gs.run_state.is_empty():
		var hoard: Array = []
		for i in ids.size():
			var f: Dictionary = finds[i].duplicate()
			f["id"] = ids[i]
			hoard.append(f)
		gs.run_state["hoard"] = hoard


## Lays `finds` on free floor tiles of `room` (a tile with no item if one turns up in a few
## tries). Returns the floor items' ids, "" where no floor was free (that find is lost).
static func place(gs: Node, room: Dictionary, finds: Array, rng: RandomNumberGenerator) -> Array:
	var ids: Array = []
	for f in finds:
		var p: Vector2i = NO_TILE
		for _try in 4:
			p = gs._random_free_tile(room, rng)
			if p == NO_TILE or not gs.items.any(func(it): return it["pos"] == p):
				break
		if p == NO_TILE:
			ids.append("")
			continue
		var it: Dictionary   # T2's floor items (Inventory.floor_item): coins are {key: "gold", gold_cp}
		if f.has("gold_cp"):
			it = Inventory.floor_item(gs, Inventory.GOLD_KEY, 1, p, {"gold_cp": int(f["gold_cp"]), "name": "coins (%s)" % coin_text(int(f["gold_cp"]))})
		else:
			it = Inventory.floor_item(gs, str(f["key"]), int(f.get("n", 1)), p, {"name": item_words(str(f["key"]), int(f.get("n", 1))).left(WorldSetting.MAX_ITEM)})
		var id := str(it["id"])
		gs.items.append(it)
		ids.append(id)
	return ids


## What lies in room `room_id` now, in the contract's shape: [{key, n, at: [x, y]}, {gold_cp, at}].
static func room_loot(gs: Node, room_id: int) -> Array:
	var out: Array = []
	for it in gs.items:
		if gs.dungeon.room_at(it["pos"]) != room_id:
			continue
		var at := [int(it["pos"].x), int(it["pos"].y)]
		if it.has("gold_cp"):
			out.append({"gold_cp": int(it["gold_cp"]), "at": at})
		elif it.has("key"):
			out.append({"key": str(it["key"]), "n": int(it.get("n", 1)), "at": at})
	return out


## The lair's hoard for the delve_over facts and the end screen: each find with its words, its
## rarity and whether a hero took it ([] when the lair was never opened).
static func hoard_facts(gs: Node) -> Array:
	var out: Array = []
	if typeof(gs.run_state) != TYPE_DICTIONARY:
		return out
	var here := {}
	for it in gs.items:
		here[str(it["id"])] = true
	for f in gs.run_state.get("hoard", []):
		var e := {"taken": str(f.get("id", "")) != "" and not here.has(str(f.get("id", "")))}
		if f.has("gold_cp"):
			e.merge({"gold_cp": int(f["gold_cp"]), "name": coin_text(int(f["gold_cp"])), "rarity": "mundane"})
		else:
			e.merge({"key": str(f["key"]), "n": int(f.get("n", 1)), "name": item_words(str(f["key"]), int(f.get("n", 1))), "rarity": rarity_of(str(f["key"]))})
		out.append(e)
	return out


## The hoard as one line for the end screen: "Taken: 44 gp, the Barrow-Seax (uncommon). Left
## behind: a dented gold cup." (a rarity from Uncommon up).
static func hoard_line(hoard: Array) -> String:
	var taken: Array = []
	var left: Array = []
	var coins := {true: 0, false: 0}   # taken? -> copper: the hoard's coins read as one sum
	for h in hoard:
		if h.has("gold_cp"):
			coins[bool(h.get("taken", false))] += int(h["gold_cp"])
	for t in [true, false]:
		if int(coins[t]) > 0:
			(taken if t else left).append(coin_text(int(coins[t])))
	for h in hoard:
		if h.has("gold_cp"):
			continue
		var r := str(h.get("rarity", "mundane"))
		var words := "%s%s" % [h.get("name", ""), " (%s)" % r.replace("_", " ") if rarities.find(r) >= rarities.find("uncommon") else ""]
		(taken if h.get("taken", false) else left).append(words)
	var parts: Array = []
	if not taken.is_empty():
		parts.append("Taken: " + ", ".join(taken) + ".")
	if not left.is_empty():
		parts.append("Left behind: " + ", ".join(left) + ".")
	return " ".join(parts)


# --- starting items -----------------------------------------------------------------------

## A creator's roll from anything (a hello is untrusted): 1..KIT_ROLL_MAX, or 0 for none.
static func clean_kit_roll(v: Variant) -> int:
	if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or float(v) != floorf(float(v)):
		return 0
	return int(v) if int(v) >= 1 and int(v) <= KIT_ROLL_MAX else 0


## The rolled part of a new hero's kit: one trinket on the world's d20 table and one piece of
## useful gear (loot.json starting.gear), each a uniform row. [{key, n, what: "trinket"|"gear",
## row}]. On the hero's own RNG: the delve's seed and the hero's place in the party (the dungeon's
## rng_for("starting-items:<index>") on the first level), or the creator's `kit_roll` alone.
## `class_id` is the contract's; every class rolls on the same table today.
static func starting_items(seed_value: int, hero_index: int, class_id: String, world: String, kit_roll: int = 0) -> Array:
	GameData.ensure_loaded()
	var _cls := class_id
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("kit-roll:%d" % kit_roll) if kit_roll > 0 else hash("%d|starting-items:%d" % [seed_value, hero_index])
	var out: Array = []
	var table := curios_of(world)
	if not table.is_empty():
		var row := rng.randi_range(1, table.size())
		out.append({"key": str(table[row - 1]["key"]), "n": 1, "what": "trinket", "row": row})
	if not starting_gear.is_empty():
		var row := rng.randi_range(1, starting_gear.size())
		out.append({"key": str(starting_gear[row - 1]["key"]), "n": int(starting_gear[row - 1]["n"]), "what": "gear", "row": row})
	return out


## "a twist of rowan bound with red thread and a healer's kit".
static func describe_starting(rolled: Array, _world: String = "") -> String:
	var parts: Array = []
	for e in rolled:
		parts.append(item_words(str(e["key"]), int(e.get("n", 1))))
	return " and ".join(parts)


## A new hero's rolled items (GameState.add_player, once the hero is in the party): into the
## inventory, `rolled` on the hero ([{key, n}], for the sheet's "rolled for you"), a log line.
static func on_joined(gs: Node, hero_id: String, pick: Dictionary) -> void:
	var hero: Dictionary = gs.players[hero_id]
	var rolled := starting_items(int(gs.world_seed), gs.player_order.find(hero_id), str(hero.get("class_id", "")), str(gs.setting_id),
		clean_kit_roll(pick.get("kit_roll")))
	if rolled.is_empty():
		return
	for e in rolled:
		Inventory.add(hero, str(e["key"]), int(e["n"]))
	hero["rolled"] = rolled.map(func(e): return {"key": str(e["key"]), "n": int(e["n"])})
	if clean_kit_roll(pick.get("kit_roll")) > 0:
		hero["kit_roll"] = clean_kit_roll(pick.get("kit_roll"))   # the creator's roll, so New delve rolls the same for them
	if not gs._record_paused:   # a hero who joins a delve under way; new_game's own heroes are told after its first line (tell_party)
		gs.add_log("system", rolled_line(hero))


## "Mara carries a dented gold cup and a healer's kit (rolled for you)."
static func rolled_line(hero: Dictionary) -> String:
	return "%s carries %s (rolled for you)." % [hero["name"], describe_starting(hero.get("rolled", []))]


## new_game's heroes: a line each for what was rolled for them (GameState.new_game, after "A new
## delve begins"), so the log's top shows it.
static func tell_party(gs: Node) -> void:
	for id in gs.player_order:
		if not gs.players[id].get("rolled", []).is_empty():
			gs.add_log("system", rolled_line(gs.players[id]))


## The hero card's line for a choice (the play page and the creator, outside a game): what the
## creator's roll gives in `world` ("random": the world isn't known yet), or what is rolled when
## the delve begins.
static func choice_line(choice: Dictionary, world: String) -> String:
	var kr := clean_kit_roll(choice.get("kit_roll"))
	if kr <= 0:
		return "Rolled for you when the delve begins: a trinket from the world's d20 table and a piece of useful gear."
	var known := world != "random"
	var rolled := starting_items(0, 0, str(choice.get("class", "")), world if known else "", kr)
	var parts: Array = []
	for e in rolled:
		if e["what"] == "trinket" and not known:
			parts.append("the world's trinket %d of %d" % [int(e["row"]), TABLE_MAX])
		else:
			parts.append(item_words(str(e["key"]), int(e.get("n", 1))))
	return "Rolled for you: %s." % " and ".join(parts)


## The creator's Done step: the rolled items a line each, with the die rolled ("Trinket (d20: 7):
## a dented gold cup"), or what is rolled when the delve begins.
static func choice_lines(choice: Dictionary, world: String) -> Array:
	var kr := clean_kit_roll(choice.get("kit_roll"))
	if kr <= 0:
		return ["A trinket from the world's d20 table and a piece of useful gear are rolled for you when the delve begins. Reroll to roll them now and keep them."]
	var known := world != "random"
	var out: Array = []
	for e in starting_items(0, 0, str(choice.get("class", "")), world if known else "", kr):
		if e["what"] == "trinket":
			out.append("Trinket (d%d: %d): %s" % [TABLE_MAX, int(e["row"]), item_words(str(e["key"])) if known else "the world's trinket of that row (the world is picked when the delve begins)"])
		else:
			out.append("Gear (d%d: %d): %s" % [starting_gear.size(), int(e["row"]), item_words(str(e["key"]), int(e.get("n", 1)))])
	return out


## The choice with a new creator's roll (the creator's Reroll, outside a game: a UI's own dice,
## never the game's). `rng` for tests.
static func reroll(choice: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var r := rng
	if r == null:
		r = Dice.new(0).rng   # seeded from the clock: a player's roll outside a game, never the game's dice
	var out := choice.duplicate(true)
	var old := clean_kit_roll(choice.get("kit_roll"))
	var v := old
	while v == old:
		v = r.randi_range(1, KIT_ROLL_MAX)
	out["kit_roll"] = v
	return out


## A key for a bare curio name (a world file's older `items` strings): "a dented gold cup" -> "dented_gold_cup".
static func slug(text: String) -> String:
	var s := text.to_lower().strip_edges()
	for a in ["a ", "an ", "the "]:
		if s.begins_with(a):
			s = s.substr(a.length())
			break
	var out := ""
	for ch in s:
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif not out.ends_with("_") and out != "":
			out += "_"
	out = out.trim_suffix("_").left(40)
	return out if out != "" and out[0] >= "a" and out[0] <= "z" else "item_" + out
