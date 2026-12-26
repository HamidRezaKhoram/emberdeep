class_name Inventory
extends RefCounted
## STUB (0.11.0 T3): the functions of the 0.11.0 item contract that the peddler and the inventory
## panel call, over this branch's inventory (a list of item names, 0.10.0's shape), so the
## branch builds and its tests run before T2's engine is merged. T2 owns this file: the
## integrator takes T2's inventory.gd whole (stacks {key, n, id?}, gold_cp, equipped, attuned,
## the save migration). T3's code reads stacks only through Shop.stacks(), which takes both
## shapes, and calls only add / remove / count / gold / add_gold / can_attune.
##
## Here a stack is stored as one name per item: the legacy consumable name for a key that is a
## consumable ("a potion of healing" for potion_of_healing, so 0.10.0's use_item still drinks
## it), else the key itself.

const MAX_ATTUNED := 3


static func _name_for(key: String) -> String:
	var spec: GameData.ConsumableSpec = GameData.consumables.get(key)
	return spec.name if spec != null else key


static func _is(entry: Variant, key: String) -> bool:
	if typeof(entry) == TYPE_DICTIONARY:
		return str(entry.get("key", "")) == key
	return str(entry) == key or str(entry) == _name_for(key)


static func add(hero: Dictionary, key: String, n: int) -> void:
	if n <= 0 or key == "":
		return
	if not hero.has("inventory"):
		hero["inventory"] = []
	for i in n:
		hero["inventory"].append(_name_for(key))


static func remove(hero: Dictionary, key: String, n: int) -> bool:
	if n <= 0 or count(hero, key) < n:
		return false
	var inv: Array = hero["inventory"]
	var left := n
	for i in range(inv.size() - 1, -1, -1):
		if left > 0 and _is(inv[i], key):
			inv.remove_at(i)
			left -= 1
	return true


static func count(hero: Dictionary, key: String) -> int:
	var c := 0
	for e in hero.get("inventory", []):
		if _is(e, key):
			c += int(e.get("n", 1)) if typeof(e) == TYPE_DICTIONARY else 1
	return c


static func gold(hero: Dictionary) -> int:
	return maxi(0, int(hero.get("gold_cp", 0)))


static func add_gold(hero: Dictionary, cp: int) -> void:
	hero["gold_cp"] = maxi(0, gold(hero) + cp)


static func can_attune(hero: Dictionary, key: String) -> String:
	var it := GameData.item(key)
	if it.is_empty() or not it.get("attunement", false):
		return "It needs no attunement."
	if key in hero.get("attuned", []):
		return "Already attuned."
	if hero.get("attuned", []).size() >= MAX_ATTUNED:
		return "Already attuned to three items."
	if count(hero, key) <= 0:
		return "Not carried."
	return ""
