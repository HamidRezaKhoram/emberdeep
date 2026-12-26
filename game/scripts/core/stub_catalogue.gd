class_name StubCatalogue
extends RefCounted
## STUB (0.11.0 T3): a few hand-made catalogue entries in the shape of the 0.11.0 item contract
## (/home/claude/briefs/items-contract.md), so the peddler and the inventory panel can be built
## and tested before T1's catalogue (data/srd/equipment.json, magic_items.json) is merged.
## GameData.item() / items_by() (also STUB in game_data.gd) read these. The integrator deletes
## this file and the two STUB functions in game_data.gd and keeps T1's.
##
## Prices are the SRD 5.2.1 equipment prices and the Magic Item Rarities and Values table
## (Common 100 GP, Uncommon 400 GP, Rare 4,000 GP); T1's data is the authority.

const ENTRIES := [
	# weapons (SRD 5.2.1 Weapons table)
	{"key": "dagger", "name": "Dagger", "category": "weapon", "cost_cp": 200, "weight_lb": 1.0, "played": true, "damage": "1d4", "damage_type": "piercing"},
	{"key": "handaxe", "name": "Handaxe", "category": "weapon", "cost_cp": 500, "weight_lb": 2.0, "played": true, "damage": "1d6", "damage_type": "slashing"},
	{"key": "javelin", "name": "Javelin", "category": "weapon", "cost_cp": 50, "weight_lb": 2.0, "played": true, "damage": "1d6", "damage_type": "piercing"},
	{"key": "mace", "name": "Mace", "category": "weapon", "cost_cp": 500, "weight_lb": 4.0, "played": true, "damage": "1d6", "damage_type": "bludgeoning"},
	{"key": "quarterstaff", "name": "Quarterstaff", "category": "weapon", "cost_cp": 20, "weight_lb": 4.0, "played": true, "damage": "1d6", "damage_type": "bludgeoning"},
	{"key": "spear", "name": "Spear", "category": "weapon", "cost_cp": 100, "weight_lb": 3.0, "played": true, "damage": "1d6", "damage_type": "piercing"},
	{"key": "shortsword", "name": "Shortsword", "category": "weapon", "cost_cp": 1000, "weight_lb": 2.0, "played": true, "damage": "1d6", "damage_type": "piercing"},
	{"key": "longsword", "name": "Longsword", "category": "weapon", "cost_cp": 1500, "weight_lb": 3.0, "played": true, "damage": "1d8", "damage_type": "slashing"},
	{"key": "rapier", "name": "Rapier", "category": "weapon", "cost_cp": 2500, "weight_lb": 2.0, "played": true, "damage": "1d8", "damage_type": "piercing"},
	{"key": "battleaxe", "name": "Battleaxe", "category": "weapon", "cost_cp": 1000, "weight_lb": 4.0, "played": true, "damage": "1d8", "damage_type": "slashing"},
	{"key": "warhammer", "name": "Warhammer", "category": "weapon", "cost_cp": 1500, "weight_lb": 5.0, "played": true, "damage": "1d8", "damage_type": "bludgeoning"},
	{"key": "greatsword", "name": "Greatsword", "category": "weapon", "cost_cp": 5000, "weight_lb": 6.0, "played": true, "damage": "2d6", "damage_type": "slashing"},
	{"key": "shortbow", "name": "Shortbow", "category": "weapon", "cost_cp": 2500, "weight_lb": 2.0, "played": true, "damage": "1d6", "damage_type": "piercing"},
	{"key": "longbow", "name": "Longbow", "category": "weapon", "cost_cp": 5000, "weight_lb": 2.0, "played": true, "damage": "1d8", "damage_type": "piercing"},
	{"key": "light_crossbow", "name": "Light Crossbow", "category": "weapon", "cost_cp": 2500, "weight_lb": 5.0, "played": true, "damage": "1d8", "damage_type": "piercing"},
	# armour (SRD 5.2.1 Armor table)
	{"key": "padded_armor", "name": "Padded Armor", "category": "armor", "cost_cp": 500, "weight_lb": 8.0, "played": true, "ac_base": 11, "kind": "light"},
	{"key": "leather_armor", "name": "Leather Armor", "category": "armor", "cost_cp": 1000, "weight_lb": 10.0, "played": true, "ac_base": 11, "kind": "light"},
	{"key": "studded_leather_armor", "name": "Studded Leather Armor", "category": "armor", "cost_cp": 4500, "weight_lb": 13.0, "played": true, "ac_base": 12, "kind": "light"},
	{"key": "hide_armor", "name": "Hide Armor", "category": "armor", "cost_cp": 1000, "weight_lb": 12.0, "played": true, "ac_base": 12, "kind": "medium"},
	{"key": "chain_shirt", "name": "Chain Shirt", "category": "armor", "cost_cp": 5000, "weight_lb": 20.0, "played": true, "ac_base": 13, "kind": "medium"},
	{"key": "scale_mail", "name": "Scale Mail", "category": "armor", "cost_cp": 5000, "weight_lb": 45.0, "played": true, "ac_base": 14, "kind": "medium"},
	{"key": "ring_mail", "name": "Ring Mail", "category": "armor", "cost_cp": 3000, "weight_lb": 40.0, "played": true, "ac_base": 14, "kind": "heavy"},
	{"key": "chain_mail", "name": "Chain Mail", "category": "armor", "cost_cp": 7500, "weight_lb": 55.0, "played": true, "ac_base": 16, "kind": "heavy"},
	{"key": "shield", "name": "Shield", "category": "shield", "cost_cp": 1000, "weight_lb": 6.0, "played": true},
	# ammunition and tools
	{"key": "arrows", "name": "Arrows (20)", "category": "ammunition", "cost_cp": 100, "weight_lb": 1.0, "played": true},
	{"key": "bolts", "name": "Bolts (20)", "category": "ammunition", "cost_cp": 100, "weight_lb": 1.5, "played": true},
	{"key": "thieves_tools", "name": "Thieves' Tools", "category": "tool", "cost_cp": 2500, "weight_lb": 1.0, "played": true},
	{"key": "healers_kit", "name": "Healer's Kit", "category": "gear", "cost_cp": 500, "weight_lb": 3.0, "played": true},
	# adventuring gear (SRD 5.2.1 Adventuring Gear table)
	{"key": "alchemists_fire", "name": "Alchemist's Fire", "category": "gear", "cost_cp": 5000, "weight_lb": 1.0, "played": true},
	{"key": "holy_water", "name": "Holy Water", "category": "gear", "cost_cp": 2500, "weight_lb": 1.0, "played": true},
	{"key": "acid", "name": "Acid", "category": "gear", "cost_cp": 2500, "weight_lb": 1.0, "played": true},
	{"key": "oil", "name": "Oil", "category": "gear", "cost_cp": 10, "weight_lb": 1.0, "played": true},
	{"key": "caltrops", "name": "Caltrops", "category": "gear", "cost_cp": 100, "weight_lb": 2.0, "played": true},
	{"key": "ball_bearings", "name": "Ball Bearings", "category": "gear", "cost_cp": 100, "weight_lb": 2.0, "played": true},
	{"key": "antitoxin", "name": "Antitoxin", "category": "gear", "cost_cp": 5000, "weight_lb": 0.0, "played": false},
	{"key": "rope", "name": "Rope", "category": "gear", "cost_cp": 100, "weight_lb": 5.0, "played": false},
	{"key": "torch", "name": "Torch", "category": "gear", "cost_cp": 1, "weight_lb": 1.0, "played": false},
	{"key": "rations", "name": "Rations", "category": "gear", "cost_cp": 50, "weight_lb": 2.0, "played": false},
	{"key": "crowbar", "name": "Crowbar", "category": "gear", "cost_cp": 200, "weight_lb": 5.0, "played": false},
	{"key": "lantern_hooded", "name": "Hooded Lantern", "category": "gear", "cost_cp": 500, "weight_lb": 2.0, "played": false},
	{"key": "tinderbox", "name": "Tinderbox", "category": "gear", "cost_cp": 50, "weight_lb": 1.0, "played": false},
	# magic items (rarity and value; text: a short summary in our own words)
	{"key": "potion_of_healing", "name": "Potion of Healing", "category": "potion", "rarity": "common", "attunement": false, "value_gp": 50, "played": true,
		"text": "Drink it, or give it to an ally next to you, to regain 2d4 + 2 Hit Points."},
	{"key": "potion_of_climbing", "name": "Potion of Climbing", "category": "potion", "rarity": "common", "attunement": false, "value_gp": 100, "played": false,
		"text": "For an hour you climb as fast as you walk, with Advantage on checks to climb."},
	{"key": "potion_of_healing_greater", "name": "Potion of Greater Healing", "category": "potion", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true,
		"text": "Drink it to regain 4d4 + 4 Hit Points."},
	{"key": "potion_of_fire_breath", "name": "Potion of Fire Breath", "category": "potion", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true,
		"text": "For an hour, a Bonus Action exhales fire at a target within 30 feet: a Dexterity save or 4d6 Fire damage."},
	{"key": "cloak_of_protection", "name": "Cloak of Protection", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": true,
		"text": "+1 to Armor Class and saving throws while you wear it."},
	{"key": "weapon_plus_1", "name": "Weapon, +1", "category": "weapon", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true,
		"text": "+1 to attack and damage rolls made with this magic weapon."},
	{"key": "goggles_of_night", "name": "Goggles of Night", "category": "wondrous", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true,
		"text": "You see in the dark farther while you wear them."},
	{"key": "bag_of_holding", "name": "Bag of Holding", "category": "wondrous", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": false,
		"text": "A bag larger inside than out."},
	{"key": "potion_of_healing_superior", "name": "Potion of Superior Healing", "category": "potion", "rarity": "rare", "attunement": false, "value_gp": 4000, "played": true,
		"text": "Drink it to regain 8d4 + 8 Hit Points."},
	{"key": "hollow_hill__rowan_twist", "name": "Rowan Twist", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": false, "world": "hollow_hill",
		"text": "A knot of red-berried rowan that turns one charm aside."},
]


static var _by_key: Dictionary = {}


static func _index() -> void:
	if not _by_key.is_empty():
		return
	for e in ENTRIES:
		var d: Dictionary = (e as Dictionary).duplicate(true)
		if not d.has("rarity"):
			d["rarity"] = "mundane"
		d["value_cp"] = int(d["value_gp"]) * 100 if d.has("value_gp") else int(d.get("cost_cp", 0))
		if not d.has("world"):
			var k := str(d["key"])
			d["world"] = k.get_slice("__", 0) if "__" in k else ""
		_by_key[str(d["key"])] = d


static func item(key: String) -> Dictionary:
	_index()
	return (_by_key[key] as Dictionary).duplicate(true) if _by_key.has(key) else {}


static func items_by(filter: Dictionary) -> Array:
	_index()
	var out: Array = []
	for k in _by_key:
		var d: Dictionary = _by_key[k]
		var ok := true
		for f in filter:
			var want = filter[f]
			var have = d.get(f)
			if typeof(want) == TYPE_ARRAY:
				ok = ok and have in want
			else:
				ok = ok and have == want
		if ok:
			out.append(d.duplicate(true))
	return out
