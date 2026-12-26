class_name ItemLookup
extends RefCounted
## The item contract (0.11.0, docs/ARCHITECTURE.md "Items") as T5 (the game master, icons,
## sound, the dev panel) reads it: one place that asks T1's catalogue (GameData.item(),
## GameData.items_by()) and T2's inventory engine (Inventory), so the GM, ItemIcons and the dev
## panel read items one way. (Its STUB catalogue went at the 0.11.0 integration; the delegation
## stays: it costs one call per read.)

## Rarities from least to most (contract: "mundane" for equipment, then the SRD's).
const RARITIES: Array[String] = ["mundane", "common", "uncommon", "rare", "very_rare", "legendary", "artifact"]


## Any item by key: {key, name, category, rarity, value_cp, played, ...}; {} if unknown.
static func item(key: String) -> Dictionary:
	return GameData.item(key)


## Items matching `filter` (GameData.items_by: category, rarity, played, world, ...), in catalogue order.
static func items_by(filter: Dictionary = {}) -> Array:
	return GameData.items_by(filter)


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
	Inventory.add(hero, key, n)


## How many of `key` the hero carries.
static func count(hero: Dictionary, key: String) -> int:
	return Inventory.count(hero, key)


## The hero's coins, as copper.
static func gold(hero: Dictionary) -> int:
	return Inventory.gold(hero)


## Adds (or, negative, takes) copper; never below 0.
static func add_gold(hero: Dictionary, cp: int) -> void:
	Inventory.add_gold(hero, cp)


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
