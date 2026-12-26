class_name Inventory
extends RefCounted
## STUB (0.11.0 T4): the few Inventory calls loot and starting items make, until T2's inventory
## engine (scripts/core/inventory.gd, items-contract.md) is merged; the integrator takes T2's file.
## Here a hero's inventory is still 0.10.0's list of item names, so add() appends the item's words
## once per piece (a potion of healing stays usable by name); gold is hero.gold_cp.

static func add(hero: Dictionary, key: String, n: int) -> void:
	for i in maxi(0, n):
		hero["inventory"].append(Loot.item_words(key))


static func count(hero: Dictionary, key: String) -> int:
	return hero.get("inventory", []).count(Loot.item_words(key))


static func gold(hero: Dictionary) -> int:
	return int(hero.get("gold_cp", 0))


static func add_gold(hero: Dictionary, cp: int) -> void:
	hero["gold_cp"] = maxi(0, gold(hero) + cp)
