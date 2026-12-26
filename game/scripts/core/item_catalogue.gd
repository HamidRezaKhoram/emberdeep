class_name ItemCatalogue
extends RefCounted
## The item catalogue (0.11.0 T1): every SRD 5.2.1 equipment entry (data/srd/equipment.json)
## and magic item (data/srd/magic_items.json), checked once at load, plus the items other data
## registers (a world's items and curios, the classic dungeon's: register()). Code reads it
## through GameData.item(key) and GameData.items_by(filter); this class only reads and checks.
## Fields: docs/DATA.md, Items. Item contract: every track codes against the same shapes.
##
## A malformed entry is reported as "file: items[i] (key): field: what is wrong" in
## GameData.errors and left out of the catalogue, so a typo never reaches a game.

const MUNDANE_CATEGORIES: Array[String] = ["weapon", "armor", "shield", "tool", "gear", "coin", "ammunition", "pack"]
const MAGIC_CATEGORIES: Array[String] = ["armor", "potion", "ring", "rod", "scroll", "staff", "wand", "weapon", "wondrous"]
## Categories a world's own items may use besides the two lists above (T4: trinkets and curios).
const EXTRA_CATEGORIES: Array[String] = ["trinket", "curio"]
const RARITIES: Array[String] = ["common", "uncommon", "rare", "very_rare", "legendary", "artifact"]
const MUNDANE := "mundane"
## SRD 5.2.1 Magic Item Rarities and Values (gp); an artifact is priceless (0 here).
const VALUE_GP := {"common": 100, "uncommon": 400, "rare": 4000, "very_rare": 40000, "legendary": 200000, "artifact": 0}
## SRD 5.2.1 Equipment, Weapons table: the properties a weapon may have.
const WEAPON_PROPERTIES: Array[String] = ["ammunition", "finesse", "heavy", "light", "loading", "range", "reach", "thrown", "two_handed", "versatile"]
const ARMOR_KINDS: Array[String] = ["light", "medium", "heavy"]
const KEY_RE := "^[a-z0-9]+(_[a-z0-9]+)*$"
const SRD_RE := "^SRD 5\\.2\\.1 p\\.(\\d+)"
const SRD_LAST_PAGE := 364
const MAX_TEXT := 300
static var _key_re: RegEx
static var _srd_re: RegEx

## Reads both files' "items" lists. Returns {items: key -> entry, order: [keys], counts}.
## Problems go to `errs`; a malformed entry is left out.
static func read(equipment: Dictionary, magic: Dictionary, errs: Array[String], equipment_path := "equipment.json", magic_path := "magic_items.json") -> Dictionary:
	var out := {"items": {}, "order": [], "counts": {"mundane": 0, "magic": 0, "played": 0}}
	_read_list(equipment, equipment_path, false, out, errs)
	_read_list(magic, magic_path, true, out, errs)
	_check_refs(out, equipment_path, errs)
	for k in out["order"]:
		_freeze(out["items"][k])
	return out


static func _read_list(raw: Dictionary, path: String, magic: bool, out: Dictionary, errs: Array[String]) -> void:
	if typeof(raw.get("items")) != TYPE_ARRAY:
		errs.append("%s: items: expected a list" % path)
		return
	var list: Array = raw["items"]
	for i in list.size():
		var e = list[i]
		var key := str(e.get("key", "")) if typeof(e) == TYPE_DICTIONARY else ""
		var where := "%s: items[%d] (%s)" % [path, i, key]
		var before := errs.size()
		var entry := check_entry(e, where, magic, errs)
		if errs.size() > before:
			continue
		if out["items"].has(key):
			errs.append("%s: key: '%s' is already an item (keys are unique across equipment.json and magic_items.json)" % [where, key])
			continue
		entry["source"] = "magic" if magic else "equipment"
		entry["world"] = ""
		out["items"][key] = entry
		out["order"].append(key)
		out["counts"]["magic" if magic else "mundane"] += 1
		if entry["played"]:
			out["counts"]["played"] += 1


## One entry, checked; returns the normalised copy (with rarity, value_cp) or {} if it can't be read.
## Every problem is appended to `errs` as "<where>: field: what".
static func check_entry(e, where: String, magic: bool, errs: Array[String]) -> Dictionary:
	if typeof(e) != TYPE_DICTIONARY:
		errs.append("%s: expected an object" % where)
		return {}
	var r := GameData._Reader.new(e, where, errs)
	var key := r.str_("key", "")
	if not _is_key(key):
		r.fail("key", "'%s' is not a lower_snake_case key" % key)
	if r.str_("name", "").strip_edges() == "":
		r.fail("name", "must not be empty")
	var category := r.str_("category", "")
	var cats := MAGIC_CATEGORIES if magic else MUNDANE_CATEGORIES
	if not category in cats:
		r.fail("category", "'%s' is not one of %s" % [category, ", ".join(cats)])
	r.bool_("played", false)
	_check_srd(r)
	var out: Dictionary = e.duplicate(true)
	if magic:
		_check_magic(r, out)
	else:
		_check_mundane(r, category, out)
	if e.has("text") and (typeof(e["text"]) != TYPE_STRING or str(e["text"]).strip_edges() == "" or str(e["text"]).length() > MAX_TEXT):
		r.fail("text", "expected a short summary (1-%d characters)" % MAX_TEXT)
	if e.has("_check") and typeof(e["_check"]) != TYPE_BOOL:
		r.fail("_check", "expected true or false")
	return out


static func _check_srd(r: GameData._Reader) -> void:
	var srd := r.str_("_srd", "")
	if _srd_re == null:
		_srd_re = RegEx.create_from_string(SRD_RE)
	var m := _srd_re.search(srd)
	if m == null:
		r.fail("_srd", "'%s' doesn't start 'SRD 5.2.1 p.N'" % srd)
	elif int(m.get_string(1)) < 1 or int(m.get_string(1)) > SRD_LAST_PAGE:
		r.fail("_srd", "page %s is outside 1..%d" % [m.get_string(1), SRD_LAST_PAGE])


static func _check_mundane(r: GameData._Reader, category: String, out: Dictionary) -> void:
	out["cost_cp"] = r.int_("cost_cp", 0, 0, 100000000)
	out["weight_lb"] = r.float_("weight_lb", 0.0, 0.0, 10000.0)
	out["rarity"] = MUNDANE
	out["value_cp"] = out["cost_cp"]
	match category:
		"weapon":
			if r.str_("weapon_kind", "") not in ["simple", "martial"]:
				r.fail("weapon_kind", "expected simple or martial")
			var attack := r.str_("attack", "")
			if attack not in ["melee", "ranged"]:
				r.fail("attack", "expected melee or ranged")
			var dmg := r.str_("damage", "")
			if not dmg.is_valid_int() and Dice.parse(dmg).is_empty():
				r.fail("damage", "'%s' is not a dice expression like 1d8 (or a flat number)" % dmg)
			r.damage_type("damage_type", "bludgeoning")
			var props := r.array("properties")
			for p in props:
				if typeof(p) != TYPE_STRING or not str(p) in WEAPON_PROPERTIES:
					r.fail("properties", "'%s' is not a weapon property (%s)" % [str(p), ", ".join(WEAPON_PROPERTIES)])
			var mastery := r.str_("mastery", "")
			if not mastery in GameData.TrickRules.MASTERIES:
				r.fail("mastery", "'%s' is not a mastery property" % mastery)
			var ranged_like: bool = attack == "ranged" or "thrown" in props
			if ranged_like or r.data.has("range"):
				var rg := r.range_("range", Vector2i(5, 5), 5, 2000)
				out["range"] = [rg.x, rg.y]
			if r.data.has("versatile"):
				r.dice("versatile", "1d8")
		"armor":
			out["ac_base"] = r.int_("ac_base", 10, 10, 20)
			if r.str_("kind", "") not in ARMOR_KINDS:
				r.fail("kind", "expected one of %s" % ", ".join(ARMOR_KINDS))
			if r.data.has("dex_cap"):
				out["dex_cap"] = r.int_("dex_cap", 0, 0, 10)
			if r.data.has("str_req"):
				out["str_req"] = r.int_("str_req", 0, 0, 30)
			if r.data.has("stealth_disadvantage"):
				r.bool_("stealth_disadvantage", false)
		"shield":
			out["ac_bonus"] = r.int_("ac_bonus", 2, 1, 5)
		"ammunition":
			out["count"] = r.int_("count", 1, 1, 1000)
		"pack":
			if typeof(r.data.get("contents")) != TYPE_DICTIONARY or (r.data["contents"] as Dictionary).is_empty():
				r.fail("contents", "expected {item key: count}")
			else:
				for k in r.data["contents"]:
					var n = r.data["contents"][k]
					if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or int(n) < 1 or float(n) != floorf(float(n)):
						r.fail("contents", "%s: expected a count of 1 or more" % str(k))
				var contents := {}
				for k in r.data["contents"]:
					contents[str(k)] = int(r.data["contents"][k])
				out["contents"] = contents
		"tool":
			if r.data.has("ability") and not str(r.data["ability"]) in Rules.ABILITIES:
				r.fail("ability", "'%s' is not an ability" % str(r.data["ability"]))


static func _check_magic(r: GameData._Reader, out: Dictionary) -> void:
	var rarity := r.str_("rarity", "")
	if not rarity in RARITIES:
		r.fail("rarity", "'%s' is not one of %s" % [rarity, ", ".join(RARITIES)])
	var att = r.data.get("attunement")
	if typeof(att) != TYPE_BOOL and (typeof(att) != TYPE_STRING or str(att).strip_edges() == ""):
		r.fail("attunement", "expected true, false or who may attune (\"by a spellcaster\")")
	var value := r.int_("value_gp", 0, 0, 10000000)
	out["value_gp"] = value
	if value == 0 and not (rarity == "artifact" and r.data.get("priceless", false) == true):
		r.fail("value_gp", "only a priceless artifact is worth 0")
	if r.str_("text", "").strip_edges() == "":
		r.fail("text", "a short summary in our own words")
	if r.data.has("weight_lb"):
		out["weight_lb"] = r.float_("weight_lb", 0.0, 0.0, 10000.0)
	else:
		out["weight_lb"] = 0.0
	if r.data.has("heal"):
		r.dice("heal", "1d4")
	for k in ["bonus", "charges", "spell_level", "save_dc", "attack_bonus"]:
		if r.data.has(k):
			out[k] = r.int_(k, 0, 0, 50)
	if r.data.has("sets_score"):
		var scores := {}
		var raw = r.data["sets_score"]
		if typeof(raw) != TYPE_DICTIONARY:
			r.fail("sets_score", "expected {ability: score}")
		else:
			for ab in raw:
				if not str(ab) in Rules.ABILITIES or typeof(raw[ab]) not in [TYPE_INT, TYPE_FLOAT] or int(raw[ab]) < 1 or int(raw[ab]) > 30:
					r.fail("sets_score", "%s: expected an ability and a score of 1-30" % str(ab))
				else:
					scores[str(ab)] = int(raw[ab])
		out["sets_score"] = scores
	out["value_cp"] = value * 100


## Packs hold items that exist; a weapon's ammo is an item.
static func _check_refs(out: Dictionary, path: String, errs: Array[String]) -> void:
	var items: Dictionary = out["items"]
	for k in out["order"].duplicate():
		var e: Dictionary = items[k]
		var bad := ""
		if e["category"] == "pack":
			for c in e.get("contents", {}):
				if not items.has(str(c)):
					bad = "contents: '%s' is not an item" % str(c)
		elif e.has("ammo") and not items.has(str(e["ammo"])):
			bad = "ammo: '%s' is not an item" % str(e["ammo"])
		if bad != "":
			errs.append("%s: %s: %s" % [path, k, bad])
			items.erase(k)
			out["order"].erase(k)
			out["counts"]["mundane"] -= 1
			if e["played"]:
				out["counts"]["played"] -= 1


## A world's or the classic dungeon's own items (`source` is the world id or "classic"): each
## key is "<source>__<key>", in the SRD shape (a magic item: rarity, attunement, value_gp, text;
## a mundane thing: cost_cp or value_cp; trinkets and curios may use category trinket/curio),
## no `_srd` needed. Returns {items, order} of the good ones; problems go to `errs`.
static func read_extra(source: String, entries: Array, where: String, taken: Dictionary, errs: Array[String]) -> Dictionary:
	var out := {"items": {}, "order": []}
	if not _is_key(source):
		errs.append("%s: '%s' is not a world id" % [where, source])
		return out
	for i in entries.size():
		var e = entries[i]
		var at := "%s[%d]" % [where, i]
		if typeof(e) != TYPE_DICTIONARY:
			errs.append("%s: expected an object" % at)
			continue
		var r := GameData._Reader.new(e, at, errs)
		var before := errs.size()
		var key := r.str_("key", "")
		var parts := key.split("__")
		if parts.size() != 2 or parts[0] != source or not _is_key(parts[1]):
			r.fail("key", "'%s' must be '%s__<lower_snake_key>'" % [key, source])
		if r.str_("name", "").strip_edges() == "":
			r.fail("name", "must not be empty")
		var category := r.str_("category", "")
		if not (category in MAGIC_CATEGORIES or category in MUNDANE_CATEGORIES or category in EXTRA_CATEGORIES):
			r.fail("category", "'%s' is not an item category" % category)
		r.bool_("played", false)
		var rarity := str(e.get("rarity", MUNDANE))
		if rarity != MUNDANE and not rarity in RARITIES:
			r.fail("rarity", "'%s' is not mundane or one of %s" % [rarity, ", ".join(RARITIES)])
		var value_cp := 0
		if e.has("value_gp"):
			value_cp = r.int_("value_gp", 0, 0, 10000000) * 100
		elif e.has("cost_cp"):
			value_cp = r.int_("cost_cp", 0, 0, 100000000)
		elif e.has("value_cp"):
			value_cp = r.int_("value_cp", 0, 0, 100000000)
		if rarity != MUNDANE:
			var att = e.get("attunement", false)
			if typeof(att) != TYPE_BOOL and (typeof(att) != TYPE_STRING or str(att).strip_edges() == ""):
				r.fail("attunement", "expected true, false or who may attune")
		if errs.size() > before:
			continue
		if taken.has(key) or out["items"].has(key):
			errs.append("%s: key: '%s' is already an item" % [at, key])
			continue
		var entry: Dictionary = e.duplicate(true)
		entry["rarity"] = rarity
		entry["value_cp"] = value_cp
		entry["weight_lb"] = float(e.get("weight_lb", 0.0))
		entry["source"] = source
		entry["world"] = source
		_freeze(entry)
		out["items"][key] = entry
		out["order"].append(key)
	return out


## Does `entry` pass `filter` (GameData.items_by)? Unknown filter keys match nothing.
static func matches(entry: Dictionary, filter: Dictionary) -> bool:
	for f in filter:
		var want = filter[f]
		match str(f):
			"category", "rarity", "source":
				if not _is_or_in(entry.get(f, ""), want):
					return false
			"world":
				if not _is_or_in(entry.get("world", ""), want):
					return false
			"played", "consumable", "priceless", "cursed":
				if bool(entry.get(f, false)) != bool(want):
					return false
			"attunement":
				var needs: bool = typeof(entry.get("attunement", false)) == TYPE_STRING or entry.get("attunement", false) == true
				if needs != bool(want):
					return false
			"magic":
				if (entry.get("rarity", MUNDANE) != MUNDANE) != bool(want):
					return false
			"min_value_cp":
				if int(entry.get("value_cp", 0)) < int(want):
					return false
			"max_value_cp":
				if int(entry.get("value_cp", 0)) > int(want):
					return false
			_:
				return false
	return true


static func _is_or_in(value, want) -> bool:
	if typeof(want) == TYPE_ARRAY:
		return value in want
	return value == want


static func _is_key(key: String) -> bool:
	if _key_re == null:
		_key_re = RegEx.create_from_string(KEY_RE)
	return _key_re.search(key) != null


## Read-only all the way down, so a caller can't change the catalogue by accident.
static func _freeze(v) -> void:
	if typeof(v) == TYPE_DICTIONARY:
		for k in v:
			_freeze(v[k])
		(v as Dictionary).make_read_only()
	elif typeof(v) == TYPE_ARRAY:
		for x in v:
			_freeze(x)
		(v as Array).make_read_only()


## The engine's own weapons and armour (heroes.json) against the catalogue: same numbers.
## Returns the problems found (none for the shipped data).
static func check_engine(items: Dictionary, path: String) -> Array[String]:
	var errs: Array[String] = []
	for id in GameData.weapons:
		var w: GameData.WeaponSpec = GameData.weapons[id]
		var c: Dictionary = items.get(id, {})
		if c.is_empty() or c["category"] != "weapon":
			errs.append("%s: '%s' (a weapon in heroes.json) is not a weapon of the catalogue" % [path, id])
			continue
		var props: Array = c["properties"]
		if c["damage"] != w.damage or c["damage_type"] != w.damage_type or ("finesse" in props) != w.finesse:
			errs.append("%s: %s: damage %s %s finesse %s differs from heroes.json (%s %s finesse %s)" % [path, id, c["damage"], c["damage_type"], "finesse" in props, w.damage, w.damage_type, w.finesse])
		if w.is_ranged() and (c["attack"] != "ranged" or c.get("range", []) != [w.normal_range, w.long_range]):
			errs.append("%s: %s: range %s differs from heroes.json [%d, %d]" % [path, id, str(c.get("range", [])), w.normal_range, w.long_range])
		if not w.is_ranged() and c["attack"] != "melee":
			errs.append("%s: %s: heroes.json plays it as a melee weapon" % [path, id])
		if GameData.tricks != null:
			if GameData.tricks.weapon_mastery.get(id, c["mastery"]) != c["mastery"]:
				errs.append("%s: %s: mastery %s differs from heroes.json weapon_mastery (%s)" % [path, id, c["mastery"], GameData.tricks.weapon_mastery[id]])
			if GameData.tricks.weapon_properties.has(id):
				var mine: Array = props.duplicate()
				var theirs: Array = GameData.tricks.weapon_properties[id].duplicate()
				mine.sort()
				theirs.sort()
				if mine != theirs:
					errs.append("%s: %s: properties %s differ from heroes.json weapon_properties %s" % [path, id, str(mine), str(theirs)])
	for id in GameData.armor:
		var a: GameData.ArmorSpec = GameData.armor[id]
		var c: Dictionary = items.get(id, {})
		if c.is_empty() or c["category"] != "armor":
			errs.append("%s: '%s' (armor in heroes.json) is not armour of the catalogue" % [path, id])
			continue
		var cap := int(c.get("dex_cap", -1))
		if int(c["ac_base"]) != a.base or cap != a.dex_max:
			errs.append("%s: %s: AC %d + Dex (cap %d) differs from heroes.json (%d, cap %d)" % [path, id, int(c["ac_base"]), cap, a.base, a.dex_max])
	var shield: Dictionary = items.get("shield", {})
	if GameData.heroes != null and (shield.is_empty() or int(shield.get("ac_bonus", 0)) != GameData.heroes.shield_ac):
		errs.append("%s: shield: ac_bonus differs from heroes.json shield_ac (%d)" % [path, GameData.heroes.shield_ac])
	for id in GameData.consumables:
		var spec: GameData.ConsumableSpec = GameData.consumables[id]
		var c: Dictionary = items.get(id, {})
		if not c.is_empty() and spec.effect == "heal" and str(c.get("heal", spec.amount)) != spec.amount:
			errs.append("%s: %s: heal %s differs from items.json consumables (%s)" % [path, id, str(c.get("heal")), spec.amount])
	return errs
