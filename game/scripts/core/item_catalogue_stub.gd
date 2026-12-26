class_name ItemCatalogueStub
extends RefCounted
## STUB (0.11.0 T2): a few hand-made catalogue entries so the items engine can be tested before
## T1's data/srd/equipment.json and magic_items.json are merged. The integrator deletes this file and
## the two STUB functions at the end of game_data.gd (GameData.item(), GameData.items_by()); the
## shapes follow /home/claude/briefs/items-contract.md. Numbers: SRD 5.2.1 (CC-BY-4.0).

const ITEMS: Array = [
	{"key": "club", "name": "Club", "category": "weapon", "cost_cp": 10, "weight_lb": 2, "damage": "1d4", "damage_type": "bludgeoning", "properties": ["light"], "mastery": "slow", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "dagger", "name": "Dagger", "category": "weapon", "cost_cp": 200, "weight_lb": 1, "damage": "1d4", "damage_type": "piercing", "properties": ["finesse", "light", "thrown"], "mastery": "nick", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [20, 60]},
	{"key": "greatclub", "name": "Greatclub", "category": "weapon", "cost_cp": 20, "weight_lb": 10, "damage": "1d8", "damage_type": "bludgeoning", "properties": ["two_handed"], "mastery": "push", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "handaxe", "name": "Handaxe", "category": "weapon", "cost_cp": 500, "weight_lb": 2, "damage": "1d6", "damage_type": "slashing", "properties": ["light", "thrown"], "mastery": "vex", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [20, 60]},
	{"key": "javelin", "name": "Javelin", "category": "weapon", "cost_cp": 50, "weight_lb": 2, "damage": "1d6", "damage_type": "piercing", "properties": ["thrown"], "mastery": "slow", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [30, 120]},
	{"key": "light_hammer", "name": "Light Hammer", "category": "weapon", "cost_cp": 200, "weight_lb": 2, "damage": "1d4", "damage_type": "bludgeoning", "properties": ["light", "thrown"], "mastery": "nick", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [20, 60]},
	{"key": "mace", "name": "Mace", "category": "weapon", "cost_cp": 500, "weight_lb": 4, "damage": "1d6", "damage_type": "bludgeoning", "properties": [], "mastery": "sap", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "quarterstaff", "name": "Quarterstaff", "category": "weapon", "cost_cp": 20, "weight_lb": 4, "damage": "1d6", "damage_type": "bludgeoning", "properties": ["versatile"], "mastery": "topple", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "sickle", "name": "Sickle", "category": "weapon", "cost_cp": 100, "weight_lb": 2, "damage": "1d4", "damage_type": "slashing", "properties": ["light"], "mastery": "nick", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "spear", "name": "Spear", "category": "weapon", "cost_cp": 100, "weight_lb": 3, "damage": "1d6", "damage_type": "piercing", "properties": ["thrown", "versatile"], "mastery": "sap", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [20, 60]},
	{"key": "dart", "name": "Dart", "category": "weapon", "cost_cp": 5, "weight_lb": 0.25, "damage": "1d4", "damage_type": "piercing", "properties": ["finesse", "thrown"], "mastery": "vex", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [20, 60]},
	{"key": "light_crossbow", "name": "Light Crossbow", "category": "weapon", "cost_cp": 2500, "weight_lb": 5, "damage": "1d8", "damage_type": "piercing", "properties": ["ammunition", "loading", "two_handed"], "mastery": "slow", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [80, 320]},
	{"key": "shortbow", "name": "Shortbow", "category": "weapon", "cost_cp": 2500, "weight_lb": 2, "damage": "1d6", "damage_type": "piercing", "properties": ["ammunition", "two_handed"], "mastery": "vex", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [80, 320]},
	{"key": "sling", "name": "Sling", "category": "weapon", "cost_cp": 10, "weight_lb": 0, "damage": "1d4", "damage_type": "bludgeoning", "properties": ["ammunition"], "mastery": "slow", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [30, 120]},
	{"key": "battleaxe", "name": "Battleaxe", "category": "weapon", "cost_cp": 1000, "weight_lb": 4, "damage": "1d8", "damage_type": "slashing", "properties": ["versatile"], "mastery": "topple", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "flail", "name": "Flail", "category": "weapon", "cost_cp": 1000, "weight_lb": 2, "damage": "1d8", "damage_type": "bludgeoning", "properties": [], "mastery": "sap", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "glaive", "name": "Glaive", "category": "weapon", "cost_cp": 2000, "weight_lb": 6, "damage": "1d10", "damage_type": "slashing", "properties": ["heavy", "reach", "two_handed"], "mastery": "graze", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "greataxe", "name": "Greataxe", "category": "weapon", "cost_cp": 3000, "weight_lb": 7, "damage": "1d12", "damage_type": "slashing", "properties": ["heavy", "two_handed"], "mastery": "cleave", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "greatsword", "name": "Greatsword", "category": "weapon", "cost_cp": 5000, "weight_lb": 6, "damage": "2d6", "damage_type": "slashing", "properties": ["heavy", "two_handed"], "mastery": "graze", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "halberd", "name": "Halberd", "category": "weapon", "cost_cp": 2000, "weight_lb": 6, "damage": "1d10", "damage_type": "slashing", "properties": ["heavy", "reach", "two_handed"], "mastery": "cleave", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "lance", "name": "Lance", "category": "weapon", "cost_cp": 1000, "weight_lb": 6, "damage": "1d10", "damage_type": "piercing", "properties": ["heavy", "reach", "two_handed"], "mastery": "topple", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "longsword", "name": "Longsword", "category": "weapon", "cost_cp": 1500, "weight_lb": 3, "damage": "1d8", "damage_type": "slashing", "properties": ["versatile"], "mastery": "sap", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "maul", "name": "Maul", "category": "weapon", "cost_cp": 1000, "weight_lb": 10, "damage": "2d6", "damage_type": "bludgeoning", "properties": ["heavy", "two_handed"], "mastery": "topple", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "morningstar", "name": "Morningstar", "category": "weapon", "cost_cp": 1500, "weight_lb": 4, "damage": "1d8", "damage_type": "piercing", "properties": [], "mastery": "sap", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "pike", "name": "Pike", "category": "weapon", "cost_cp": 500, "weight_lb": 18, "damage": "1d10", "damage_type": "piercing", "properties": ["heavy", "reach", "two_handed"], "mastery": "push", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "rapier", "name": "Rapier", "category": "weapon", "cost_cp": 2500, "weight_lb": 2, "damage": "1d8", "damage_type": "piercing", "properties": ["finesse"], "mastery": "vex", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "scimitar", "name": "Scimitar", "category": "weapon", "cost_cp": 2500, "weight_lb": 3, "damage": "1d6", "damage_type": "slashing", "properties": ["finesse", "light"], "mastery": "nick", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "shortsword", "name": "Shortsword", "category": "weapon", "cost_cp": 1000, "weight_lb": 2, "damage": "1d6", "damage_type": "piercing", "properties": ["finesse", "light"], "mastery": "vex", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "trident", "name": "Trident", "category": "weapon", "cost_cp": 500, "weight_lb": 4, "damage": "1d8", "damage_type": "piercing", "properties": ["thrown", "versatile"], "mastery": "topple", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [20, 60]},
	{"key": "warhammer", "name": "Warhammer", "category": "weapon", "cost_cp": 1500, "weight_lb": 5, "damage": "1d8", "damage_type": "bludgeoning", "properties": ["versatile"], "mastery": "push", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "war_pick", "name": "War Pick", "category": "weapon", "cost_cp": 500, "weight_lb": 2, "damage": "1d8", "damage_type": "piercing", "properties": ["versatile"], "mastery": "sap", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "whip", "name": "Whip", "category": "weapon", "cost_cp": 200, "weight_lb": 3, "damage": "1d4", "damage_type": "slashing", "properties": ["finesse", "reach"], "mastery": "slow", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table"},
	{"key": "blowgun", "name": "Blowgun", "category": "weapon", "cost_cp": 1000, "weight_lb": 1, "damage": "1", "damage_type": "piercing", "properties": ["ammunition", "loading"], "mastery": "vex", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [25, 100]},
	{"key": "hand_crossbow", "name": "Hand Crossbow", "category": "weapon", "cost_cp": 7500, "weight_lb": 3, "damage": "1d6", "damage_type": "piercing", "properties": ["ammunition", "light", "loading"], "mastery": "vex", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [30, 120]},
	{"key": "heavy_crossbow", "name": "Heavy Crossbow", "category": "weapon", "cost_cp": 5000, "weight_lb": 18, "damage": "1d10", "damage_type": "piercing", "properties": ["ammunition", "heavy", "loading", "two_handed"], "mastery": "push", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [100, 400]},
	{"key": "longbow", "name": "Longbow", "category": "weapon", "cost_cp": 5000, "weight_lb": 2, "damage": "1d8", "damage_type": "piercing", "properties": ["ammunition", "heavy", "two_handed"], "mastery": "slow", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [150, 600]},
	{"key": "musket", "name": "Musket", "category": "weapon", "cost_cp": 50000, "weight_lb": 10, "damage": "1d12", "damage_type": "piercing", "properties": ["ammunition", "loading", "two_handed"], "mastery": "slow", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [40, 120]},
	{"key": "pistol", "name": "Pistol", "category": "weapon", "cost_cp": 25000, "weight_lb": 3, "damage": "1d10", "damage_type": "piercing", "properties": ["ammunition", "loading"], "mastery": "vex", "played": true, "_srd": "STUB: SRD 5.2.1 Weapons table", "range": [30, 90]},
	{"key": "padded_armor", "name": "Padded Armor", "category": "armor", "cost_cp": 500, "weight_lb": 8, "ac_base": 11, "kind": "light", "stealth_disadvantage": true, "played": true, "_srd": "STUB: SRD 5.2.1 Armor table"},
	{"key": "leather_armor", "name": "Leather Armor", "category": "armor", "cost_cp": 1000, "weight_lb": 10, "ac_base": 11, "kind": "light", "stealth_disadvantage": false, "played": true, "_srd": "STUB: SRD 5.2.1 Armor table"},
	{"key": "studded_leather_armor", "name": "Studded Leather Armor", "category": "armor", "cost_cp": 4500, "weight_lb": 13, "ac_base": 12, "kind": "light", "stealth_disadvantage": false, "played": true, "_srd": "STUB: SRD 5.2.1 Armor table"},
	{"key": "hide_armor", "name": "Hide Armor", "category": "armor", "cost_cp": 1000, "weight_lb": 12, "ac_base": 12, "kind": "medium", "stealth_disadvantage": false, "played": true, "_srd": "STUB: SRD 5.2.1 Armor table", "dex_cap": 2},
	{"key": "chain_shirt", "name": "Chain Shirt", "category": "armor", "cost_cp": 5000, "weight_lb": 20, "ac_base": 13, "kind": "medium", "stealth_disadvantage": false, "played": true, "_srd": "STUB: SRD 5.2.1 Armor table", "dex_cap": 2},
	{"key": "scale_mail", "name": "Scale Mail", "category": "armor", "cost_cp": 5000, "weight_lb": 45, "ac_base": 14, "kind": "medium", "stealth_disadvantage": true, "played": true, "_srd": "STUB: SRD 5.2.1 Armor table", "dex_cap": 2},
	{"key": "breastplate", "name": "Breastplate", "category": "armor", "cost_cp": 40000, "weight_lb": 20, "ac_base": 14, "kind": "medium", "stealth_disadvantage": false, "played": true, "_srd": "STUB: SRD 5.2.1 Armor table", "dex_cap": 2},
	{"key": "half_plate_armor", "name": "Half Plate Armor", "category": "armor", "cost_cp": 75000, "weight_lb": 40, "ac_base": 15, "kind": "medium", "stealth_disadvantage": true, "played": true, "_srd": "STUB: SRD 5.2.1 Armor table", "dex_cap": 2},
	{"key": "ring_mail", "name": "Ring Mail", "category": "armor", "cost_cp": 3000, "weight_lb": 40, "ac_base": 14, "kind": "heavy", "stealth_disadvantage": true, "played": true, "_srd": "STUB: SRD 5.2.1 Armor table", "dex_cap": 0},
	{"key": "chain_mail", "name": "Chain Mail", "category": "armor", "cost_cp": 7500, "weight_lb": 55, "ac_base": 16, "kind": "heavy", "stealth_disadvantage": true, "played": true, "_srd": "STUB: SRD 5.2.1 Armor table", "dex_cap": 0, "str_req": 13},
	{"key": "splint_armor", "name": "Splint Armor", "category": "armor", "cost_cp": 20000, "weight_lb": 60, "ac_base": 17, "kind": "heavy", "stealth_disadvantage": true, "played": true, "_srd": "STUB: SRD 5.2.1 Armor table", "dex_cap": 0, "str_req": 15},
	{"key": "plate_armor", "name": "Plate Armor", "category": "armor", "cost_cp": 150000, "weight_lb": 65, "ac_base": 18, "kind": "heavy", "stealth_disadvantage": true, "played": true, "_srd": "STUB: SRD 5.2.1 Armor table", "dex_cap": 0, "str_req": 15},
	{"key": "shield", "name": "Shield", "category": "shield", "cost_cp": 1000, "weight_lb": 6, "ac_base": 2, "kind": "shield", "played": true, "_srd": "STUB"},
	{"key": "cp", "name": "Copper Piece", "category": "coin", "cost_cp": 1, "weight_lb": 0.02, "played": true, "_srd": "STUB"},
	{"key": "sp", "name": "Silver Piece", "category": "coin", "cost_cp": 10, "weight_lb": 0.02, "played": true, "_srd": "STUB"},
	{"key": "ep", "name": "Electrum Piece", "category": "coin", "cost_cp": 50, "weight_lb": 0.02, "played": true, "_srd": "STUB"},
	{"key": "gp", "name": "Gold Piece", "category": "coin", "cost_cp": 100, "weight_lb": 0.02, "played": true, "_srd": "STUB"},
	{"key": "pp", "name": "Platinum Piece", "category": "coin", "cost_cp": 1000, "weight_lb": 0.02, "played": true, "_srd": "STUB"},
	{"key": "alchemists_fire", "name": "Alchemist's Fire", "category": "gear", "cost_cp": 5000, "weight_lb": 1, "played": true, "_srd": "STUB"},
	{"key": "holy_water", "name": "Holy Water", "category": "gear", "cost_cp": 2500, "weight_lb": 1, "played": true, "_srd": "STUB"},
	{"key": "acid", "name": "Acid", "category": "gear", "cost_cp": 2500, "weight_lb": 1, "played": true, "_srd": "STUB"},
	{"key": "oil", "name": "Oil", "category": "gear", "cost_cp": 10, "weight_lb": 1, "played": true, "_srd": "STUB"},
	{"key": "caltrops", "name": "Caltrops", "category": "gear", "cost_cp": 100, "weight_lb": 2, "played": true, "_srd": "STUB"},
	{"key": "ball_bearings", "name": "Ball Bearings", "category": "gear", "cost_cp": 100, "weight_lb": 2, "played": true, "_srd": "STUB"},
	{"key": "healers_kit", "name": "Healer's Kit", "category": "gear", "cost_cp": 500, "weight_lb": 3, "played": true, "_srd": "STUB"},
	{"key": "rope", "name": "Rope", "category": "gear", "cost_cp": 100, "weight_lb": 5, "played": false, "_srd": "STUB"},
	{"key": "torch", "name": "Torch", "category": "gear", "cost_cp": 1, "weight_lb": 1, "played": false, "_srd": "STUB"},
	{"key": "thieves_tools", "name": "Thieves' Tools", "category": "tool", "cost_cp": 2500, "weight_lb": 1, "played": false, "_srd": "STUB"},
	{"key": "potion_of_healing", "name": "Potion of Healing", "category": "potion", "rarity": "common", "attunement": false, "value_gp": 100, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "potion_of_healing_greater", "name": "Potion of Greater Healing", "category": "potion", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "potion_of_healing_superior", "name": "Potion of Superior Healing", "category": "potion", "rarity": "rare", "attunement": false, "value_gp": 4000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "potion_of_healing_supreme", "name": "Potion of Supreme Healing", "category": "potion", "rarity": "very_rare", "attunement": false, "value_gp": 40000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "spell_scroll_cantrip", "name": "Spell Scroll (Cantrip)", "category": "scroll", "rarity": "common", "attunement": false, "value_gp": 100, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "spell_scroll_level_1", "name": "Spell Scroll (Level 1)", "category": "scroll", "rarity": "common", "attunement": false, "value_gp": 100, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "spell_scroll_level_2", "name": "Spell Scroll (Level 2)", "category": "scroll", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "spell_scroll_level_3", "name": "Spell Scroll (Level 3)", "category": "scroll", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "ammunition_plus_1", "name": "Ammunition, +1", "category": "weapon", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "weapon_plus_1", "name": "Weapon, +1", "category": "weapon", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "weapon_plus_2", "name": "Weapon, +2", "category": "weapon", "rarity": "rare", "attunement": false, "value_gp": 4000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "weapon_plus_3", "name": "Weapon, +3", "category": "weapon", "rarity": "very_rare", "attunement": false, "value_gp": 40000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "armor_plus_1", "name": "Armor, +1", "category": "armor", "rarity": "rare", "attunement": false, "value_gp": 4000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "armor_plus_2", "name": "Armor, +2", "category": "armor", "rarity": "very_rare", "attunement": false, "value_gp": 40000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "armor_plus_3", "name": "Armor, +3", "category": "armor", "rarity": "legendary", "attunement": false, "value_gp": 200000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "adamantine_armor", "name": "Adamantine Armor", "category": "armor", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "mithral_armor", "name": "Mithral Armor", "category": "armor", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "sentinel_shield", "name": "Sentinel Shield", "category": "armor", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "cloak_of_protection", "name": "Cloak of Protection", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "ring_of_protection", "name": "Ring of Protection", "category": "ring", "rarity": "rare", "attunement": true, "value_gp": 4000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "stone_of_good_luck", "name": "Stone of Good Luck (Luckstone)", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "bracers_of_archery", "name": "Bracers of Archery", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "brooch_of_shielding", "name": "Brooch of Shielding", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "circlet_of_blasting", "name": "Circlet of Blasting", "category": "wondrous", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "boots_of_striding_and_springing", "name": "Boots of Striding and Springing", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "boots_of_elvenkind", "name": "Boots of Elvenkind", "category": "wondrous", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "cloak_of_elvenkind", "name": "Cloak of Elvenkind", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "eyes_of_the_eagle", "name": "Eyes of the Eagle", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "gloves_of_thievery", "name": "Gloves of Thievery", "category": "wondrous", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "gauntlets_of_ogre_power", "name": "Gauntlets of Ogre Power", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "headband_of_intellect", "name": "Headband of Intellect", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "amulet_of_health", "name": "Amulet of Health", "category": "wondrous", "rarity": "rare", "attunement": true, "value_gp": 4000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "belt_of_hill_giant_strength", "name": "Belt of Hill Giant Strength", "category": "wondrous", "rarity": "rare", "attunement": true, "value_gp": 4000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "goggles_of_night", "name": "Goggles of Night", "category": "wondrous", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "driftglobe", "name": "Driftglobe", "category": "wondrous", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "periapt_of_wound_closure", "name": "Periapt of Wound Closure", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "wand_of_magic_missiles", "name": "Wand of Magic Missiles", "category": "wand", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "wand_of_the_war_mage_plus_1", "name": "Wand of the War Mage, +1", "category": "wand", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "pearl_of_power", "name": "Pearl of Power", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "javelin_of_lightning", "name": "Javelin of Lightning", "category": "weapon", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "flame_tongue", "name": "Flame Tongue", "category": "weapon", "rarity": "rare", "attunement": true, "value_gp": 4000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "ring_of_free_action", "name": "Ring of Free Action", "category": "ring", "rarity": "rare", "attunement": true, "value_gp": 4000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "ring_of_resistance", "name": "Ring of Resistance", "category": "ring", "rarity": "rare", "attunement": true, "value_gp": 4000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "bag_of_holding", "name": "Bag of Holding", "category": "wondrous", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "dust_of_sneezing_and_choking", "name": "Dust of Sneezing and Choking", "category": "wondrous", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "potion_of_fire_breath", "name": "Potion of Fire Breath", "category": "potion", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "potion_of_giant_strength_hill", "name": "Potion of Giant Strength (Hill)", "category": "potion", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "potion_of_resistance", "name": "Potion of Resistance", "category": "potion", "rarity": "uncommon", "attunement": false, "value_gp": 400, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "potion_of_heroism", "name": "Potion of Heroism", "category": "potion", "rarity": "rare", "attunement": false, "value_gp": 4000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "elixir_of_health", "name": "Elixir of Health", "category": "potion", "rarity": "rare", "attunement": false, "value_gp": 4000, "played": true, "text": "STUB", "_srd": "STUB"},
	{"key": "necklace_of_fireballs", "name": "Necklace of Fireballs", "category": "wondrous", "rarity": "rare", "attunement": false, "value_gp": 4000, "played": true, "text": "STUB", "_srd": "STUB"}
]

static var _by_key: Dictionary = {}


static func _index() -> void:
	if not _by_key.is_empty():
		return
	for e in ITEMS:
		var d: Dictionary = (e as Dictionary).duplicate(true)
		if not d.has("rarity"):
			d["rarity"] = "mundane"
		d["value_cp"] = int(d.get("cost_cp", int(d.get("value_gp", 0)) * 100))
		_by_key[str(d["key"])] = d
	for k in _by_key:
		_by_key[k].make_read_only()


static func item(key: String) -> Dictionary:
	_index()
	return _by_key.get(key, {})


static func items_by(filter: Dictionary) -> Array:
	_index()
	var out: Array = []
	for k in _by_key:
		var e: Dictionary = _by_key[k]
		var ok := true
		for f in filter:
			if e.get(f) != filter[f]:
				ok = false
				break
		if ok:
			out.append(e)
	return out
