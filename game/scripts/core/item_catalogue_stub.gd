class_name ItemCatalogueStub
extends RefCounted
## STUB (0.11.0 T4): a few hand-made catalogue entries so loot and starting items can be built and
## tested before T1's catalogue (data/srd/equipment.json, data/srd/magic_items.json) is merged.
## GameData.item() / GameData.items_by() (the STUB block at the end of game_data.gd) read these for
## any key without "__"; world items and curios come from Loot.world_entry(). The integrator
## deletes this file and the STUB block once T1's GameData.item / items_by are in.
## Entries: {key, name, category, rarity, value_cp, played, attunement?}. Prices and rarities after
## SRD 5.2.1 (Equipment; Magic Item Rarities and Values: Common 100 GP, Uncommon 400, Rare 4,000).

const ENTRIES: Array = [
	# adventuring gear (SRD 5.2.1 Equipment)
	{"key": "acid", "name": "Acid", "category": "gear", "value_cp": 2500, "played": true},
	{"key": "alchemists_fire", "name": "Alchemist's Fire", "category": "gear", "value_cp": 5000, "played": true},
	{"key": "antitoxin", "name": "Antitoxin", "category": "gear", "value_cp": 5000, "played": false},
	{"key": "ball_bearings", "name": "Ball Bearings", "category": "gear", "value_cp": 100, "played": true},
	{"key": "caltrops", "name": "Caltrops", "category": "gear", "value_cp": 100, "played": true},
	{"key": "chalk", "name": "Chalk", "category": "gear", "value_cp": 1, "played": false},
	{"key": "crowbar", "name": "Crowbar", "category": "gear", "value_cp": 200, "played": false},
	{"key": "healers_kit", "name": "Healer's Kit", "category": "gear", "value_cp": 500, "played": true},
	{"key": "holy_water", "name": "Holy Water", "category": "gear", "value_cp": 2500, "played": true},
	{"key": "hunting_trap", "name": "Hunting Trap", "category": "gear", "value_cp": 500, "played": false},
	{"key": "lantern_hooded", "name": "Hooded Lantern", "category": "gear", "value_cp": 500, "played": false},
	{"key": "oil", "name": "Oil", "category": "gear", "value_cp": 10, "played": true},
	{"key": "piton", "name": "Piton", "category": "gear", "value_cp": 5, "played": false},
	{"key": "potion_of_healing", "name": "Potion of Healing", "category": "gear", "rarity": "common", "value_cp": 5000, "played": true},
	{"key": "rations", "name": "Rations", "category": "gear", "value_cp": 50, "played": false},
	{"key": "rope", "name": "Rope", "category": "gear", "value_cp": 100, "played": false},
	{"key": "tinderbox", "name": "Tinderbox", "category": "gear", "value_cp": 50, "played": false},
	{"key": "torch", "name": "Torch", "category": "gear", "value_cp": 1, "played": false},
	{"key": "waterskin", "name": "Waterskin", "category": "gear", "value_cp": 20, "played": false},
	# weapons
	{"key": "dagger", "name": "Dagger", "category": "weapon", "value_cp": 200, "played": true},
	{"key": "handaxe", "name": "Handaxe", "category": "weapon", "value_cp": 500, "played": true},
	{"key": "javelin", "name": "Javelin", "category": "weapon", "value_cp": 50, "played": true},
	{"key": "light_hammer", "name": "Light Hammer", "category": "weapon", "value_cp": 200, "played": true},
	{"key": "sling", "name": "Sling", "category": "weapon", "value_cp": 10, "played": true},
	{"key": "shortsword", "name": "Shortsword", "category": "weapon", "value_cp": 1000, "played": true},
	{"key": "spear", "name": "Spear", "category": "weapon", "value_cp": 100, "played": true},
	{"key": "mace", "name": "Mace", "category": "weapon", "value_cp": 500, "played": true},
	{"key": "light_crossbow", "name": "Light Crossbow", "category": "weapon", "value_cp": 2500, "played": true},
	{"key": "shortbow", "name": "Shortbow", "category": "weapon", "value_cp": 2500, "played": true},
	# magic items (SRD 5.2.1 Magic Items; played as in ROADMAP 0.11.0's list, a guess until T2)
	{"key": "potion_of_climbing", "name": "Potion of Climbing", "category": "potion", "rarity": "common", "value_cp": 10000, "played": false},
	{"key": "spell_scroll_cantrip", "name": "Spell Scroll (Cantrip)", "category": "scroll", "rarity": "common", "value_cp": 10000, "played": true},
	{"key": "potion_of_healing_greater", "name": "Potion of Greater Healing", "category": "potion", "rarity": "uncommon", "value_cp": 40000, "played": true},
	{"key": "potion_of_fire_breath", "name": "Potion of Fire Breath", "category": "potion", "rarity": "uncommon", "value_cp": 40000, "played": true},
	{"key": "weapon_plus_1", "name": "Weapon +1", "category": "weapon", "rarity": "uncommon", "value_cp": 40000, "played": true},
	{"key": "cloak_of_protection", "name": "Cloak of Protection", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_cp": 40000, "played": true},
	{"key": "bracers_of_archery", "name": "Bracers of Archery", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_cp": 40000, "played": true},
	{"key": "boots_of_elvenkind", "name": "Boots of Elvenkind", "category": "wondrous", "rarity": "uncommon", "value_cp": 40000, "played": true},
	{"key": "boots_of_striding_and_springing", "name": "Boots of Striding and Springing", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_cp": 40000, "played": true},
	{"key": "gloves_of_thievery", "name": "Gloves of Thievery", "category": "wondrous", "rarity": "uncommon", "value_cp": 40000, "played": true},
	{"key": "goggles_of_night", "name": "Goggles of Night", "category": "wondrous", "rarity": "uncommon", "value_cp": 40000, "played": true},
	{"key": "eyes_of_the_eagle", "name": "Eyes of the Eagle", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_cp": 40000, "played": true},
	{"key": "gauntlets_of_ogre_power", "name": "Gauntlets of Ogre Power", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_cp": 40000, "played": true},
	{"key": "bag_of_holding", "name": "Bag of Holding", "category": "wondrous", "rarity": "uncommon", "value_cp": 40000, "played": false},
	{"key": "potion_of_healing_superior", "name": "Potion of Superior Healing", "category": "potion", "rarity": "rare", "value_cp": 400000, "played": true},
	{"key": "ring_of_protection", "name": "Ring of Protection", "category": "ring", "rarity": "rare", "attunement": true, "value_cp": 400000, "played": true},
	{"key": "weapon_plus_2", "name": "Weapon +2", "category": "weapon", "rarity": "rare", "value_cp": 400000, "played": true},
	{"key": "amulet_of_health", "name": "Amulet of Health", "category": "wondrous", "rarity": "rare", "attunement": true, "value_cp": 400000, "played": false},
]


static func item(key: String) -> Dictionary:
	for e in ENTRIES:
		if str(e["key"]) == key:
			var out: Dictionary = e.duplicate()
			out["rarity"] = str(e.get("rarity", "mundane"))
			return out
	return {}


static func all() -> Array:
	var out: Array = []
	for e in ENTRIES:
		out.append(item(str(e["key"])))
	return out
