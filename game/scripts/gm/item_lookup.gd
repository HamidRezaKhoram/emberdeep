class_name ItemLookup
extends RefCounted
## The item contract (0.11.0, /home/claude/briefs/items-contract.md) as T5 (the game master,
## icons, sound, the dev panel) reads it: one place that asks the catalogue and the inventory
## engine, so the GM, ItemIcons and the dev panel don't care which track's code is merged.
##
## - `item(key)` / `items_by(filter)` call `GameData.item()` / `GameData.items_by()` when the
##   catalogue track (T1) has added them to game_data.gd; until then a STUB catalogue below.
## - `add(hero, key, n)`, `remove()`, `count()`, `gold()`, `add_gold()` call the inventory
##   engine's `Inventory` (T2, scripts/core/inventory.gd) when it is there; until then a STUB
##   that keeps the contract's shapes (`inventory: [{key, n}]`, `gold_cp`).
##
## STUB: everything marked STUB in this file goes once T1 and T2 are merged; the delegation
## itself can stay (it costs one dictionary read per call).

## STUB (0.11.0 T5): a few hand-made entries in the contract's shape, so the GM's give_item,
## the icons and the dev panel can be built and tested before T1's catalogue lands. Values and
## rarities follow SRD 5.2.1 (Equipment; Magic Item Rarities and Values) as best known here.
const STUB_ITEMS := [
	{"key": "longsword", "name": "Longsword", "category": "weapon", "rarity": "mundane", "value_cp": 1500, "played": true},
	{"key": "dagger", "name": "Dagger", "category": "weapon", "rarity": "mundane", "value_cp": 200, "played": true},
	{"key": "handaxe", "name": "Handaxe", "category": "weapon", "rarity": "mundane", "value_cp": 500, "played": true},
	{"key": "shortbow", "name": "Shortbow", "category": "weapon", "rarity": "mundane", "value_cp": 2500, "played": true},
	{"key": "leather_armor", "name": "Leather Armor", "category": "armor", "rarity": "mundane", "value_cp": 1000, "played": true},
	{"key": "chain_mail", "name": "Chain Mail", "category": "armor", "rarity": "mundane", "value_cp": 7500, "played": true},
	{"key": "shield", "name": "Shield", "category": "shield", "rarity": "mundane", "value_cp": 1000, "played": true},
	{"key": "rope", "name": "Rope", "category": "gear", "rarity": "mundane", "value_cp": 100, "played": false},
	{"key": "torch", "name": "Torch", "category": "gear", "rarity": "mundane", "value_cp": 1, "played": false},
	{"key": "oil", "name": "Oil", "category": "gear", "rarity": "mundane", "value_cp": 10, "played": true},
	{"key": "caltrops", "name": "Caltrops", "category": "gear", "rarity": "mundane", "value_cp": 100, "played": true},
	{"key": "healers_kit", "name": "Healer's Kit", "category": "gear", "rarity": "mundane", "value_cp": 500, "played": true},
	{"key": "thieves_tools", "name": "Thieves' Tools", "category": "tool", "rarity": "mundane", "value_cp": 2500, "played": true},
	{"key": "gp", "name": "Gold Piece", "category": "coin", "rarity": "mundane", "value_cp": 100, "played": true},
	{"key": "potion_of_healing", "name": "Potion of Healing", "category": "potion", "rarity": "common", "value_cp": 5000, "played": true},
	{"key": "potion_of_healing_greater", "name": "Potion of Healing (Greater)", "category": "potion", "rarity": "uncommon", "value_cp": 40000, "played": true},
	{"key": "potion_of_healing_superior", "name": "Potion of Healing (Superior)", "category": "potion", "rarity": "rare", "value_cp": 400000, "played": true},
	{"key": "potion_of_healing_supreme", "name": "Potion of Healing (Supreme)", "category": "potion", "rarity": "very_rare", "value_cp": 4000000, "played": true},
	{"key": "spell_scroll_cantrip", "name": "Spell Scroll (Cantrip)", "category": "scroll", "rarity": "common", "value_cp": 5000, "played": true},
	{"key": "cloak_of_protection", "name": "Cloak of Protection", "category": "wondrous", "rarity": "uncommon", "value_cp": 40000, "played": true, "attunement": true},
	{"key": "bag_of_holding", "name": "Bag of Holding", "category": "wondrous", "rarity": "uncommon", "value_cp": 40000, "played": true},
	{"key": "wand_of_magic_missiles", "name": "Wand of Magic Missiles", "category": "wand", "rarity": "uncommon", "value_cp": 40000, "played": false},
	{"key": "ring_of_protection", "name": "Ring of Protection", "category": "ring", "rarity": "rare", "value_cp": 400000, "played": false, "attunement": true},
	{"key": "weapon_plus_1", "name": "Weapon, +1", "category": "weapon", "rarity": "uncommon", "value_cp": 40000, "played": true},
	{"key": "weapon_plus_3", "name": "Weapon, +3", "category": "weapon", "rarity": "very_rare", "value_cp": 4000000, "played": false},
	{"key": "hollow_hill__feast_cake", "name": "a feast-cake that is still warm", "category": "gear", "rarity": "mundane", "value_cp": 0, "played": false, "world": "hollow_hill"},
	{"key": "hollow_hill__rowan_twist", "name": "Rowan Twist", "category": "wondrous", "rarity": "uncommon", "value_cp": 40000, "played": false, "world": "hollow_hill"},
	{"key": "spindlefell__cold_pasty", "name": "a cold pasty wrapped in cloth", "category": "gear", "rarity": "mundane", "value_cp": 0, "played": false, "world": "spindlefell"},
	{"key": "classic__brass_key", "name": "a brass key with no lock", "category": "gear", "rarity": "mundane", "value_cp": 0, "played": false, "world": "classic"},
]
## Rarities from least to most (contract: "mundane" for equipment, then the SRD's).
const RARITIES: Array[String] = ["mundane", "common", "uncommon", "rare", "very_rare", "legendary", "artifact"]

static var _stub_index: Dictionary = {}
static var _gd_has := {}            # method name -> bool, GameData's script asked once
static var _inventory: Script = null
static var _inventory_checked := false


## Any item by key: {key, name, category, rarity, value_cp, played, ...}; {} if unknown.
static func item(key: String) -> Dictionary:
	if _game_data_has("item"):
		var it = (GameData as Script).call("item", key)
		return it if typeof(it) == TYPE_DICTIONARY else {}
	if _stub_index.is_empty():
		for e in STUB_ITEMS:
			_stub_index[e["key"]] = e
	return (_stub_index.get(key, {}) as Dictionary).duplicate()


## Items matching every field of `filter` (category, rarity, played, world), in catalogue order.
static func items_by(filter: Dictionary = {}) -> Array:
	if _game_data_has("items_by"):
		var got = (GameData as Script).call("items_by", filter)
		return got if typeof(got) == TYPE_ARRAY else []
	var out: Array = []
	for e in STUB_ITEMS:
		var ok := true
		for k in filter:
			if k == "world":
				ok = ok and world_of(str(e["key"])) == str(filter[k])
			else:
				ok = ok and str(e.get(k, "")) == str(filter[k])
		if ok:
			out.append(e.duplicate())
	return out


## The world a key belongs to ("hollow_hill" for "hollow_hill__rowan_twist", "classic" for
## "classic__..."), "" for the SRD's own items.
static func world_of(key: String) -> String:
	return key.get_slice("__", 0) if "__" in key else ""


## 0 mundane .. 6 artifact; -1 for an unknown rarity.
static func rarity_rank(rarity: String) -> int:
	return RARITIES.find(rarity)


## An item's name for people: the catalogue's, else the key in words.
static func name_of(key: String) -> String:
	var it := item(key)
	return str(it.get("name", key.get_slice("__", 1 if "__" in key else 0).replace("_", " ")))


# --- the hero's things (Inventory, T2) ---------------------------------------------------

## Adds n of `key` to the hero's inventory (stacks {key, n}).
static func add(hero: Dictionary, key: String, n: int = 1) -> void:
	if _inv() != null:
		_inv().call("add", hero, key, n)
		return
	# STUB (until T2's Inventory): the contract's stacks
	var inv: Array = hero.get("inventory", [])
	hero["inventory"] = inv
	for s in inv:
		if typeof(s) == TYPE_DICTIONARY and str(s.get("key", "")) == key and not s.has("id"):
			s["n"] = int(s.get("n", 0)) + n
			return
	inv.append({"key": key, "n": n})


## How many of `key` the hero carries.
static func count(hero: Dictionary, key: String) -> int:
	if _inv() != null:
		return int(_inv().call("count", hero, key))
	var n := 0
	for s in hero.get("inventory", []):   # STUB
		if typeof(s) == TYPE_DICTIONARY and str(s.get("key", "")) == key:
			n += int(s.get("n", 1))
	return n


## The hero's coins, as copper.
static func gold(hero: Dictionary) -> int:
	if _inv() != null:
		return int(_inv().call("gold", hero))
	return maxi(0, int(hero.get("gold_cp", 0)))   # STUB


## Adds (or, negative, takes) copper; never below 0.
static func add_gold(hero: Dictionary, cp: int) -> void:
	if _inv() != null:
		_inv().call("add_gold", hero, cp)
		return
	hero["gold_cp"] = maxi(0, int(hero.get("gold_cp", 0)) + cp)   # STUB


## The hero's stacks in the contract's shape, legacy name strings ("a potion of healing", the
## 0.10.0 pack) turned into {name, n: 1} so readers never meet a bare string.
static func stacks(hero: Dictionary) -> Array:
	var out: Array = []
	for s in hero.get("inventory", []):
		if typeof(s) == TYPE_DICTIONARY and s.has("key"):
			out.append(s)
		elif typeof(s) == TYPE_STRING:
			out.append({"key": "", "name": str(s), "n": 1})
	return out


## "12 gp" (with "5 sp 3 cp" when there are smaller coins), for STATE and the dev panel.
static func gold_text(cp: int) -> String:
	cp = maxi(0, cp)
	@warning_ignore("integer_division")
	var gp := cp / 100
	@warning_ignore("integer_division")
	var sp := (cp % 100) / 10
	var c := cp % 10
	var parts: Array = ["%d gp" % gp]
	if sp > 0:
		parts.append("%d sp" % sp)
	if c > 0:
		parts.append("%d cp" % c)
	return " ".join(parts)


static func _game_data_has(method: String) -> bool:
	if not _gd_has.has(method):
		var found := false
		for m in (GameData as Script).get_script_method_list():
			if str(m["name"]) == method:
				found = true
				break
		_gd_has[method] = found
	return _gd_has[method]


static func _inv() -> Script:
	if not _inventory_checked:
		_inventory_checked = true
		for c in ProjectSettings.get_global_class_list():
			if str(c["class"]) == "Inventory":
				_inventory = load(str(c["path"])) as Script
	return _inventory


## Tests: forget what was found (after swapping a stub in or out).
static func reset_lookup() -> void:
	_gd_has.clear()
	_inventory = null
	_inventory_checked = false
	_stub_index.clear()
