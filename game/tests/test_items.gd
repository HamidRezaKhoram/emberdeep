class_name ItemTests
extends RefCounted
## Tests for 0.11.0 T2, the items engine (ROADMAP "0.11.0: Treasure", pass criteria for
## tests/test_items.gd; /home/claude/briefs/items-contract.md "Hero inventory"): stacks and gold,
## a new hero's kit in hand, equip and the numbers it changes, attunement (three, on a short
## rest), give to the ally next to you, drop and pick up, thrown gear, every item the engine
## plays (a case each: covered()), replays of item use, saves of 0.10.0. Run from test_main.gd:
## ItemTests.run(self). Uses CombatTests' arena (heroes at FAR + (2 + 2i, 12)).

const FAR := CombatTests.FAR

static var _covered := {}


static func run(t: Node) -> void:
	Hooks.reset()
	_covered.clear()
	_test_data(t)
	_test_stacks_and_gold(t)
	_test_new_hero_kit(t)
	_test_equip_numbers(t)
	_test_attunement(t)
	_test_give(t)
	_test_drop_and_pick_up(t)
	_test_potions(t)
	_test_scrolls(t)
	_test_weapons_and_ammo(t)
	_test_armour(t)
	_test_worn_items(t)
	_test_abilities(t)
	_test_charged_items(t)
	_test_potions_that_last(t)
	_test_area_items(t)
	_test_thrown_gear(t)
	_test_healers_kit_and_periapt(t)
	_test_action_bar(t)
	_test_bots(t)
	_test_replay(t)
	_test_old_save(t)
	_test_every_played_item_has_a_case(t)
	Hooks.reset()


# --- helpers -----------------------------------------------------------------------------------

static func _hero(i: int) -> Dictionary:
	return GameState.players[GameState.player_order[i]]


static func _cover(keys: Array) -> void:
	for k in keys:
		_covered[str(k)] = true


static func _arena(classes: Array) -> void:
	CombatTests._arena(classes)
	GameState.mode = "explore"


static func _do(hero: Dictionary, intent: Dictionary) -> void:
	var i := intent.duplicate(true)
	i["actor"] = hero["id"]
	GameState.handle_intent(int(hero["owner"]), i)


static func _last(type: String) -> Dictionary:
	return CombatTests._last(type)


static func _count(type: String, since: int) -> int:
	return CombatTests._count(type, since)


## A short rest: the party's, when it may rest; else (nobody hurt) the hook alone, as the rest runs it.
static func _rest(hero: Dictionary) -> void:
	if GameState.rest_problem() == "":
		GameState._intent_rest(hero)
	else:
		for id in GameState.living_players():
			Hooks.run("short_rest", GameState, {"hero": GameState.players[id], "told": []})


static func _long_rest(hero: Dictionary) -> void:
	Hooks.run("long_rest", GameState, {"hero": hero, "told": []})


## A creature that always fails (or always makes) its saves.
static func _foe(key: String, p: Vector2i, fails: bool = true, awake: bool = false) -> String:
	var id := CombatTests._creature(key, p, awake)
	var v := -40 if fails else 40
	GameState.monsters[id]["saves"] = {"str": v, "dex": v, "con": v, "int": v, "wis": v, "cha": v}
	return id


static func _atk_test(attacker: Dictionary, target: Dictionary, attack: String) -> Dictionary:
	return Resolve.attack_test(GameState, attacker, target, attack, {"preview": true})


static func _has(list: Array, text: String) -> bool:
	for r in list:
		if text in str(r):
			return true
	return false


static func _flat(test: Dictionary) -> int:
	return int(test.get("flat", 0))


static func _attune_now(hero: Dictionary, key: String) -> void:
	_do(hero, {"type": "attune", "key": key})
	Inventory.learn_attunements(hero)


# --- data ----------------------------------------------------------------------------------------

static func _test_data(t: Node) -> void:
	var r := Inventory.rules()
	t.check(int(r.get("attunement_max", 0)) == 3, "items: three attunements at most (SRD 5.2.1 Attunement)")
	var missing: Array = []
	for k in Inventory.played_keys():
		if GameData.item(k).is_empty():
			missing.append(k)
	t.check(missing.is_empty(), "items: every key the engine plays is in the catalogue (%s)" % str(missing))
	t.check(Inventory.played_keys().size() >= 40, "items: about 40 magic items and the thrown gear are playable (%d)" % Inventory.played_keys().size())
	var bad: Array = []
	for k in r["magic"]:
		if str(k).begins_with("_"):
			continue
		var m: Dictionary = r["magic"][k]
		if not m.has("_srd"):
			bad.append(k)
		var use: Dictionary = m.get("use", {})
		if use.has("spell") and GameData.spell(str(use["spell"])) == null:
			bad.append("%s: spell %s" % [k, use["spell"]])
		if use.has("dice") and Dice.parse(str(use["dice"])).is_empty():
			bad.append("%s: dice" % k)
		if m.has("default_base") and GameData.item(str(m["default_base"])).is_empty():
			bad.append("%s: base" % k)
	for lvl in r["scroll_spells"]:
		if str(lvl).begins_with("_"):
			continue
		for s in r["scroll_spells"][lvl]:
			if GameData.spell(str(s)) == null or GameData.spell(str(s)).level != int(lvl):
				bad.append("scroll %s: %s" % [lvl, s])
	t.check(bad.is_empty(), "items: every magic entry names its SRD source, real spells, dice and bases (%s)" % str(bad))
	Inventory.sync()
	t.check(GameData.weapons.has("rapier") and GameData.weapons["rapier"].finesse and GameData.weapons["rapier"].damage == "1d8"
		and GameData.tricks.weapon_mastery.get("rapier", "") == "vex", "items: the catalogue's weapons join GameData's, with their mastery (Rapier: 1d8, Finesse, Vex)")
	t.check(GameData.armor.has("plate_armor") and GameData.armor["plate_armor"].base == 18 and GameData.armor["plate_armor"].dex_max == 0
		and GameData.armor["half_plate_armor"].dex_max == 2, "items: the catalogue's armour joins GameData's (Plate 18, no Dex; Half Plate Dex max 2)")
	t.check(GameData.weapons["greatsword"].damage == "2d6" and GameData.weapons["longsword"].damage_type == "slashing", "items: heroes.json's weapons keep theirs")


# --- stacks and gold ---------------------------------------------------------------------------

static func _test_stacks_and_gold(t: Node) -> void:
	_arena(["fighter"])
	var h := _hero(0)
	var potions := Inventory.count(h, "potion_of_healing")
	Inventory.add(h, "potion_of_healing", 3)
	t.check(Inventory.count(h, "potion_of_healing") == potions + 3 and Inventory.stacks(h).filter(func(s): return s["key"] == "potion_of_healing").size() == 1,
		"inventory: potions stack (%s)" % str(h["inventory"]))
	Inventory.add(h, "ring_of_protection", 2)
	t.check(Inventory.stacks(h).filter(func(s): return s["key"] == "ring_of_protection").size() == 2, "inventory: one of a kind gear keeps a stack each")
	t.check(not Inventory.remove(h, "potion_of_healing", 99) and Inventory.count(h, "potion_of_healing") == potions + 3, "inventory: remove more than carried: false, nothing taken")
	t.check(Inventory.remove(h, "potion_of_healing", 2) and Inventory.count(h, "potion_of_healing") == potions + 1, "inventory: remove two")
	t.check(not Inventory.remove(h, "greatsword", 1) and Inventory.has(h, "greatsword"), "inventory: the last weapon in hand can't be taken (equip another first)")
	t.check(Inventory.gold(h) == 0 and h.has("gold_cp"), "gold: a new hero has 0 cp")
	Inventory.add(h, "gp", 5)
	Inventory.add(h, "sp", 3)
	t.check(Inventory.gold(h) == 530 and Inventory.count(h, "gp") == 0, "gold: coins gained are copper in gold_cp (5 gp 3 sp = 530 cp)")
	t.check(Inventory.add_gold(h, -10000) == -530 and Inventory.gold(h) == 0 and int(h["gold_cp"]) == 0, "gold: never below 0")
	h["gold_cp"] = -50
	t.check(Inventory.gold(h) == 0, "gold: a damaged negative reads 0")
	Inventory.add_gold(h, 1234)
	t.check(Inventory.gold_text(1234) == "12 gp" and Inventory.gold_text(1234, true) == "12 gp 3 sp 4 cp", "gold: shown as gold, coins on hover")
	var since := GameState.event_seq
	_do(h, {"type": "give", "to": h["id"], "gold_cp": 99999})
	t.check(Inventory.gold(h) == 1234 and _count("gold", since) == 0, "gold: giving to yourself is refused")
	t.check(Inventory.legacy_key("a rusted key", "") == "classic__a_rusted_key" and Inventory.legacy_key("a potion of healing", "hollow_hill") == "potion_of_healing"
		and Inventory.legacy_key("a horn of mead", "hollow_hill") == "hollow_hill__a_horn_of_mead", "inventory: old names become keys (the potion; <world>__<words>)")
	h["inventory"].append("a torn map fragment")
	t.check(Inventory.stacks(h).back()["key"] == "classic__a_torn_map_fragment" and Inventory.stacks(h).back()["name"] == "a torn map fragment",
		"inventory: an old name in an inventory reads as a stack that keeps its name")


# --- a new hero ---------------------------------------------------------------------------------

static func _test_new_hero_kit(t: Node) -> void:
	for cls in ["fighter", "rogue", "cleric", "wizard"]:
		_arena([cls])
		var h := _hero(0)
		var b := Character.build({"class": cls})
		var k := Character.kit(b)
		var same: bool = int(h["ac"]) == int(b["ac"]) and int(h["attack_bonus"]) == int(b["attack_bonus"]) and str(h["damage"]) == str(b["damage"]) \
			and str(h["weapon"]) == str(b["weapon"]) and int(h["speed"]) == int(b["speed"]) and int(h["max_hp"]) == int(b["max_hp"])
		t.check(same, "new hero (%s): the kit in hand gives the numbers Character.build() gave (AC %d, %+d, %s)" % [cls, int(h["ac"]), int(h["attack_bonus"]), h["damage"]])
		t.check(str(h["equipped"].get("main_hand", "")) == k.weapon and Inventory.has(h, k.weapon), "new hero (%s): its weapon carried and in hand (%s)" % [cls, str(h["equipped"])])
		if k.armor != "":
			var key := str(Inventory.rules()["kit_keys"].get(k.armor, k.armor))
			t.check(str(h["equipped"].get("armor", "")) == key and Inventory.has(h, key), "new hero (%s): its armour worn (%s)" % [cls, key])
		t.check(h["equipped"].has("shield") == k.shield and Character.ranged_option(h).get("id", "") == Character.ranged_option(b).get("id", ""),
			"new hero (%s): its shield and its ranged attack as before" % cls)
	var fighter := Character.build({"class": "fighter", "equipment": "b"})
	_arena([])
	var id := GameState.add_player("Bee", 1, {"class": "fighter", "equipment": "b"})
	var h: Dictionary = GameState.players[id]
	t.check(str(h["equipped"].get("ranged", "")) == "longbow" and str(h["equipped"].get("armor", "")) == "studded_leather_armor" and int(h["ac"]) == int(fighter["ac"]),
		"new hero: kit B's longbow in the ranged slot and its studded leather worn (%s)" % str(h["equipped"]))


# --- equip -----------------------------------------------------------------------------------

static func _test_equip_numbers(t: Node) -> void:
	_arena(["fighter", "wizard", "rogue"])
	var f := _hero(0)
	var w := _hero(1)
	var r := _hero(2)
	var str_mod := Rules.ability_modifier(int(f["abilities"]["str"]))
	var prof := Rules.proficiency_bonus(1)
	Inventory.add(f, "longsword")
	var since := GameState.event_seq
	_do(f, {"type": "equip", "key": "longsword"})
	t.check(str(f["damage"]) == "1d8%+d" % str_mod and int(f["attack_bonus"]) == prof + str_mod and f["weapon"] == "longsword" and _count("equipped", since) == 1,
		"equip: a longsword: 1d8 + Str, Str + PB to hit (%s %+d)" % [f["damage"], int(f["attack_bonus"])])
	t.check(Character.mastery_of(f, "longsword") == "sap" and Character.weapon_ids(f)[0] == "longsword", "equip: Weapon Mastery follows the weapon (Longsword: Sap)")
	t.check(Character.min_damage_die(f, "longsword") == 1, "equip: Great Weapon Fighting isn't a Defense fighter's")
	_do(f, {"type": "equip", "key": "greatsword"})
	t.check(str(f["damage"]) == "2d6%+d" % str_mod, "equip: back to the greatsword")
	# armour: AC by the SRD 5.2.1 Armor table, Defense +1 in armour
	var dex := Rules.ability_modifier(int(f["abilities"]["dex"]))
	t.check(int(f["ac"]) == 16 + 1, "equip: Chain Mail 16 + Defense 1 (AC %d)" % int(f["ac"]))
	Inventory.add(f, "studded_leather_armor")
	_do(f, {"type": "equip", "key": "studded_leather_armor"})
	t.check(int(f["ac"]) == 12 + dex + 1, "equip: Studded Leather 12 + Dex + Defense (AC %d)" % int(f["ac"]))
	Inventory.add(f, "half_plate_armor")
	_do(f, {"type": "equip", "key": "half_plate_armor"})
	t.check(int(f["ac"]) == 15 + mini(dex, 2) + 1, "equip: Half Plate 15 + Dex (max 2) + Defense (AC %d)" % int(f["ac"]))
	_do(f, {"type": "unequip", "slot": "armor"})
	t.check(int(f["ac"]) == 10 + dex and not f["equipped"].has("armor"), "unequip: no armour: 10 + Dex, no Defense (AC %d)" % int(f["ac"]))
	# Strength requirement: Plate (Str 15) on a weaker hero takes 10 ft
	var speed := int(f["speed"])
	Inventory.add(f, "plate_armor")
	var keep := int(f["abilities"]["str"])
	f["abilities"]["str"] = 13
	_do(f, {"type": "equip", "key": "plate_armor"})
	t.check(int(f["ac"]) == 18 + 1 and int(f["speed"]) == speed - 2, "equip: Plate Armor 18 (+1); Str 13 below its 15: Speed -10 ft (%d -> %d)" % [speed, int(f["speed"])])
	_do(f, {"type": "unequip", "slot": "armor"})
	t.check(int(f["speed"]) == speed, "unequip: the Speed comes back")
	f["abilities"]["str"] = keep
	Inventory.refresh(f)
	# stealth Disadvantage (SRD 5.2.1 Armor table)
	_do(f, {"type": "equip", "key": "chain_mail"})
	var st := Resolve.check_test(GameState, f, "dex", "stealth", 10)
	t.check(_has(st["disadvantage"], "Chain Mail"), "equip: Chain Mail gives Disadvantage on Dexterity (Stealth) checks (%s)" % str(st["disadvantage"]))
	t.check(Resolve.check_test(GameState, f, "dex", "acrobatics", 10)["disadvantage"].is_empty(), "equip: but not on other checks")
	# training: SRD 5.2.1 class traits
	Inventory.add(w, "chain_mail")
	var ac := int(w["ac"])
	_do(w, {"type": "equip", "key": "chain_mail"})
	t.check(int(w["ac"]) == ac and not w["equipped"].has("armor") and "training" in str(GameState.log_entries.back()["text"]), "equip: a Wizard has no armour training: refused")
	Inventory.add(w, "longsword")
	_do(w, {"type": "equip", "key": "longsword"})
	t.check(str(w["equipped"]["main_hand"]) == "dagger", "equip: a Wizard isn't trained with martial weapons")
	Inventory.add(w, "quarterstaff")
	_do(w, {"type": "equip", "key": "quarterstaff"})
	t.check(str(w["equipped"]["main_hand"]) == "quarterstaff" and str(w["damage"]).begins_with("1d6"), "equip: a quarterstaff is simple: a Wizard wields it")
	Inventory.add(r, "rapier")
	Inventory.add(r, "greataxe")
	_do(r, {"type": "equip", "key": "greataxe"})
	t.check(str(r["equipped"]["main_hand"]) == "shortsword", "equip: a Rogue's martial weapons are Finesse or Light only (no greataxe)")
	_do(r, {"type": "equip", "key": "rapier"})
	var rdex := Rules.ability_modifier(int(r["abilities"]["dex"]))
	t.check(str(r["equipped"]["main_hand"]) == "rapier" and str(r["damage"]) == "1d8%+d" % rdex and Character.sneak_attack_dice(r) != "", "equip: a rapier: Dex (Finesse), Sneak Attack still")
	# two hands and a shield
	Inventory.add(f, "shield")
	_do(f, {"type": "equip", "key": "shield"})
	t.check(not f["equipped"].has("shield"), "equip: no shield with a two-handed greatsword")
	_do(f, {"type": "equip", "key": "longsword"})
	ac = int(f["ac"])
	_do(f, {"type": "equip", "key": "shield"})
	t.check(f["equipped"].has("shield") and int(f["ac"]) == ac + 2 and Character.min_damage_die(f, "longsword") == 1, "equip: a shield with the longsword: +2 AC")
	_do(f, {"type": "equip", "key": "greatsword"})
	t.check(str(f["equipped"]["main_hand"]) == "longsword", "equip: no two-handed weapon with a shield on")
	_do(f, {"type": "equip", "key": "longsword", "slot": "off_hand"})
	t.check(not f["equipped"].has("off_hand"), "equip: the off hand is refused (two-weapon fighting isn't played)")
	_do(f, {"type": "unequip", "slot": "main_hand"})
	t.check(str(f["equipped"].get("main_hand", "")) == "longsword", "unequip: the weapon in hand stays (swap instead)")
	# in a fight
	CombatTests._fight(f["id"])
	_do(f, {"type": "equip", "key": "chain_mail"})
	_do(f, {"type": "unequip", "slot": "chain_mail"})
	t.check(str(f["equipped"].get("armor", "")) == "chain_mail", "equip: no armour on or off in a fight")
	_do(f, {"type": "unequip", "slot": "shield"})
	_do(f, {"type": "equip", "key": "shield"})
	t.check(f["equipped"].has("shield") and not f["has_action"], "equip: a shield in a fight takes the action")
	GameState.mode = "explore"
	# another peer can't
	_do(r, {"type": "equip", "key": "shortsword"})
	GameState.handle_intent(7, {"type": "equip", "actor": r["id"], "key": "rapier"})
	t.check(str(r["equipped"]["main_hand"]) == "shortsword", "equip: only the hero's owner equips it")


# --- attunement ------------------------------------------------------------------------------

static func _test_attunement(t: Node) -> void:
	_arena(["fighter"])
	var h := _hero(0)
	for k in ["cloak_of_protection", "ring_of_protection", "stone_of_good_luck", "amulet_of_health"]:
		Inventory.add(h, k)
	var ac := int(h["ac"])
	_do(h, {"type": "attune", "key": "cloak_of_protection"})
	t.check(not Inventory.attuned(h, "cloak_of_protection") and "cloak_of_protection" in h.get("attune_pending", []) and int(h["ac"]) == ac,
		"attune: chosen, but learned only on a short rest (nothing yet)")
	_do(h, {"type": "attune", "key": "ring_of_protection"})
	_do(h, {"type": "attune", "key": "stone_of_good_luck"})
	_do(h, {"type": "attune", "key": "amulet_of_health"})
	t.check((h.get("attune_pending", []) as Array).size() == 3 and not "amulet_of_health" in h.get("attune_pending", [])
		and "no more than 3" in str(GameState.log_entries.back()["text"]), "attune: a fourth is refused (three at most)")
	var since := GameState.event_seq
	_rest(h)
	t.check(Inventory.attuned(h, "cloak_of_protection") and Inventory.attuned(h, "ring_of_protection") and Inventory.attuned(h, "stone_of_good_luck")
		and not h.has("attune_pending") and _count("attuned", since) == 3, "attune: the short rest attunes all three")
	t.check(int(h["ac"]) == ac + 2, "attune: Cloak and Ring of Protection: +1 AC each (AC %d)" % int(h["ac"]))
	t.check(Inventory.can_attune(h, "amulet_of_health") != "" and Inventory.can_attune(h, "potion_of_healing") != "", "can_attune: a reason for a fourth, and for an item that needs none")
	_do(h, {"type": "attune", "key": "amulet_of_health"})
	_rest(h)
	t.check(not Inventory.attuned(h, "amulet_of_health") and (h["attuned"] as Array).size() == 3, "attune: still three after another rest")
	_do(h, {"type": "attune", "key": "ring_of_protection", "off": true})
	t.check(not Inventory.attuned(h, "ring_of_protection") and int(h["ac"]) == ac + 1, "attune: off ends it at once (AC %d)" % int(h["ac"]))
	CombatTests._fight(h["id"])
	_do(h, {"type": "attune", "key": "ring_of_protection"})
	t.check(not h.has("attune_pending"), "attune: not in the middle of a fight")
	GameState.mode = "explore"
	Inventory.remove(h, "cloak_of_protection", 1)
	t.check(not Inventory.attuned(h, "cloak_of_protection") and int(h["ac"]) == ac, "attune: an item no longer carried is no longer attuned")


# --- give ------------------------------------------------------------------------------------

static func _test_give(t: Node) -> void:
	_arena(["fighter", "cleric", "rogue"])
	var a := _hero(0)
	var b := _hero(1)
	var c := _hero(2)
	Inventory.add(a, "potion_of_healing_greater", 2)
	b["pos"] = a["pos"] + Vector2i(1, 1)   # diagonal: within 5 feet
	c["pos"] = a["pos"] + Vector2i(3, 0)
	var since := GameState.event_seq
	_do(a, {"type": "give", "key": "potion_of_healing_greater", "n": 1, "to": b["id"]})
	t.check(Inventory.count(a, "potion_of_healing_greater") == 1 and Inventory.count(b, "potion_of_healing_greater") == 1
		and _count("item_lost", since) == 1 and _count("item_gained", since) == 1, "give: to the ally next to you (a diagonal is 5 feet)")
	_do(a, {"type": "give", "key": "potion_of_healing_greater", "n": 1, "to": c["id"]})
	t.check(Inventory.count(a, "potion_of_healing_greater") == 1 and Inventory.count(c, "potion_of_healing_greater") == 0, "give: not to an ally 15 feet away")
	_do(a, {"type": "give", "key": "potion_of_healing_greater", "n": 5, "to": b["id"]})
	t.check(Inventory.count(a, "potion_of_healing_greater") == 1, "give: not more than you carry")
	Inventory.add(a, "weapon_plus_1", 1, {"base": "longsword"})
	_do(a, {"type": "give", "key": "weapon_plus_1", "to": b["id"]})
	t.check(Inventory.stack_of(b, "weapon_plus_1").get("base", "") == "longsword", "give: a magic weapon keeps its base")
	_do(a, {"type": "give", "key": "greatsword", "to": b["id"]})
	t.check(Inventory.has(a, "greatsword"), "give: not the weapon in your hand")
	b["dead"] = true
	_do(a, {"type": "give", "key": "potion_of_healing_greater", "to": b["id"]})
	t.check(Inventory.count(a, "potion_of_healing_greater") == 1, "give: not to the dead")
	b["dead"] = false
	Inventory.add_gold(a, 300)
	_do(a, {"type": "give", "gold_cp": 120, "to": b["id"]})
	t.check(Inventory.gold(a) == 180 and Inventory.gold(b) == 120 and _last("gold").get("cp") == 120, "give: coins to the ally next to you")
	_do(a, {"type": "give", "gold_cp": 5000, "to": b["id"]})
	t.check(Inventory.gold(a) == 0 and Inventory.gold(b) == 300, "give: no more coins than you have (gold never negative)")
	CombatTests._fight(b["id"])
	_do(a, {"type": "give", "key": "potion_of_healing_greater", "to": b["id"]})
	t.check(Inventory.count(a, "potion_of_healing_greater") == 1, "give: in a fight only on your turn")
	GameState.mode = "explore"


# --- drop and pick up ------------------------------------------------------------------------

static func _test_drop_and_pick_up(t: Node) -> void:
	_arena(["fighter", "rogue"])
	var a := _hero(0)
	var b := _hero(1)
	Inventory.add(a, "potion_of_healing_greater", 2)
	Inventory.add(a, "wand_of_magic_missiles")
	Inventory.stack_of(a, "wand_of_magic_missiles")["charges"] = 3
	var at: Vector2i = a["pos"]
	var since := GameState.event_seq
	_do(a, {"type": "drop", "key": "potion_of_healing_greater", "n": 2})
	_do(a, {"type": "drop", "key": "wand_of_magic_missiles"})
	var here := Inventory.items_at(GameState, at)
	t.check(Inventory.count(a, "potion_of_healing_greater") == 0 and here.size() == 2 and int(here[0]["n"]) == 2 and _count("item_dropped", since) == 2,
		"drop: two potions and a wand lie on the floor (%s)" % str(here))
	t.check(int(here[1].get("charges", -1)) == 3, "drop: the wand keeps its charges on the floor")
	_do(a, {"type": "drop", "key": "greatsword"})
	t.check(Inventory.has(a, "greatsword"), "drop: not the weapon in your hand")
	# pick_up from the square next to you
	var p0: Vector2i = at + Vector2i(1, 0)
	b["pos"] = at + Vector2i(0, 1)
	_do(b, {"type": "pick_up", "at": at})
	t.check(Inventory.count(b, "potion_of_healing_greater") == 2 and int(Inventory.stack_of(b, "wand_of_magic_missiles").get("charges", 0)) == 3
		and Inventory.items_at(GameState, at).is_empty() and not _last("item_picked_up").is_empty(), "pick_up: from the square next to you, everything there")
	# walking onto an item picks it up
	b["pos"] = p0
	_do(b, {"type": "drop", "key": "potion_of_healing_greater", "n": 1})
	t.check(Inventory.count(b, "potion_of_healing_greater") == 1, "drop: standing on it doesn't pick it up again")
	a["pos"] = p0 + Vector2i(5, 0)
	_do(a, {"type": "pick_up", "at": p0})
	t.check(Inventory.count(a, "potion_of_healing_greater") == 0, "pick_up: not from afar")
	b["pos"] = p0 + Vector2i(3, 3)
	a["pos"] = p0 + Vector2i(0, -1)
	GameState._intent_move(a, Vector2i(0, 1))
	t.check(a["pos"] == p0 and Inventory.count(a, "potion_of_healing_greater") == 1, "walking onto an item picks it up")
	var floor_gold := Inventory.floor_item(GameState, Inventory.GOLD_KEY, 1, a["pos"] + Vector2i(1, 0), {"gold_cp": 250})
	GameState.items.append(floor_gold)
	var g := Inventory.gold(a)
	GameState._intent_move(a, Vector2i(1, 0))
	t.check(Inventory.gold(a) == g + 250 and _last("gold").get("from") == "floor", "pick up: coins on the floor go to gold_cp")


# --- the potions of healing ------------------------------------------------------------------

static func _test_potions(t: Node) -> void:
	_arena(["fighter", "cleric"])
	var a := _hero(0)
	var b := _hero(1)
	a["inventory"] = (a["inventory"] as Array).filter(func(st): return str(st["key"]) != "potion_of_healing")
	var dice := {"potion_of_healing": [4, 10], "potion_of_healing_greater": [8, 20], "potion_of_healing_superior": [16, 40], "potion_of_healing_supreme": [30, 60]}
	a["max_hp"] = 200
	for key in dice:
		var lo := 1000
		var hi := 0
		for s in 40:
			GameState.dice = Dice.new(500 + s)
			a["hp"] = 1
			Inventory.add(a, key)
			_do(a, {"type": "use_item", "key": key})
			var got := int(a["hp"]) - 1
			lo = mini(lo, got)
			hi = maxi(hi, got)
		t.check(lo >= int(dice[key][0]) and hi <= int(dice[key][1]) and Inventory.count(a, key) == 0 and _last("healed").get("item_id") == key,
			"use_item: %s heals %s..%s (seen %d..%d)" % [key, dice[key][0], dice[key][1], lo, hi])
	_cover(dice.keys())
	# give one to a dying ally next to you
	b["pos"] = a["pos"] + Vector2i(1, 0)
	b["hp"] = 0
	b["death_failures"] = 1
	Inventory.add(a, "potion_of_healing_superior")
	_do(a, {"type": "use_item", "key": "potion_of_healing_superior", "target": b["id"]})
	t.check(int(b["hp"]) > 0 and int(b["death_failures"]) == 0 and Inventory.count(a, "potion_of_healing_superior") == 0, "use_item: a Superior potion given to the dying ally next to you")
	# the first healing potion without a key; potion_count counts every strength
	a["inventory"] = []
	Inventory.add(a, "potion_of_healing_greater")
	Inventory.add(a, "potion_of_healing")
	t.check(GameState.potion_count(a) == 2, "potion_count: every strength of healing potion")
	a["hp"] = 1
	_do(a, {"type": "use_item"})
	t.check(Inventory.count(a, "potion_of_healing_greater") == 0 and Inventory.count(a, "potion_of_healing") == 1, "use_item: no key: the first healing potion carried")
	CombatTests._fight(a["id"])
	a["hp"] = 1
	_do(a, {"type": "use_item", "key": "potion_of_healing"})
	t.check(not a["has_bonus_action"] and a["has_action"], "use_item: a potion in a fight is a Bonus Action")
	GameState.mode = "explore"


# --- Spell Scrolls ---------------------------------------------------------------------------

static func _test_scrolls(t: Node) -> void:
	_arena(["wizard", "fighter", "cleric"])
	var w := _hero(0)
	var f := _hero(1)
	var c := _hero(2)
	var foe := _foe("ogre", Vector2i(8, 12))
	Inventory.add(w, "spell_scroll_level_1", 1, {"spell": "magic_missile"})
	var since := GameState.event_seq
	var slots: Array = w["slots"].duplicate()
	_do(w, {"type": "use_item", "key": "spell_scroll_level_1", "target": foe})
	t.check(Inventory.count(w, "spell_scroll_level_1") == 0 and _count("spell_cast", since) == 1 and w["slots"] == slots and _count("spell_hit", since) == 3
		and "Spell Scroll" in str(GameState.log_entries.filter(func(e): return "casts Magic Missile" in str(e["text"])).back()["text"]),
		"scroll: a Wizard reads Magic Missile off a scroll: three darts, no slot spent")
	Inventory.add(f, "spell_scroll_level_1", 1, {"spell": "magic_missile"})
	_do(f, {"type": "use_item", "key": "spell_scroll_level_1", "target": foe})
	t.check(Inventory.count(f, "spell_scroll_level_1") == 1, "scroll: a Fighter can't read it (not on a class list)")
	Inventory.add(c, "spell_scroll_level_1", 1, {"spell": "magic_missile"})
	_do(c, {"type": "use_item", "key": "spell_scroll_level_1", "target": foe})
	t.check(Inventory.count(c, "spell_scroll_level_1") == 1, "scroll: a Cleric can't read a Wizard's spell")
	# a cantrip scroll: its own attack bonus (+5)
	Inventory.add(c, "spell_scroll_cantrip", 1, {"spell": "sacred_flame"})
	GameState.mode = "explore"
	_do(c, {"type": "use_item", "key": "spell_scroll_cantrip", "target": foe})
	var sv := _last("save")
	t.check(Inventory.count(c, "spell_scroll_cantrip") == 0 and int(sv.get("dc", 0)) == 13, "scroll: a cantrip scroll's save DC is 13 (%s)" % str(sv.get("dc")))
	GameState.mode = "explore"
	# above the level you can cast: an Arcana check, DC 10 + level
	Inventory.add(w, "spell_scroll_level_3", 1, {"spell": "fireball"})
	since = GameState.event_seq
	_do(w, {"type": "use_item", "key": "spell_scroll_level_3", "point": GameState.monsters[foe]["pos"]})
	var checked := GameState.log_entries.any(func(e): return "Arcana" in str(e["text"]) or "casts Fireball" in str(e["text"]))
	t.check(Inventory.count(w, "spell_scroll_level_3") == 0 and checked, "scroll: Fireball above a level-1 Wizard's slots: an Arcana check, the scroll used either way")
	GameState.mode = "explore"
	Inventory.add(w, "spell_scroll_level_2", 1, {"spell": "scorching_ray"})
	w["has_action"] = true
	_do(w, {"type": "use_item", "key": "spell_scroll_level_2", "target": foe})
	t.check(Inventory.count(w, "spell_scroll_level_2") == 0, "scroll: a level 2 scroll (Scorching Ray), read with a check or cast")
	var st: Dictionary = Inventory.add(w, "spell_scroll_level_1")[0]
	t.check(st.has("spell") and GameData.spell(str(st["spell"])).level == 1, "scroll: a scroll found without a spell gets one of its level (%s)" % str(st.get("spell")))
	t.check("Spell Scroll" in Inventory.display_name(null, st) and GameData.spell(str(st["spell"])).name in Inventory.display_name(null, st), "scroll: its name says its spell")
	_cover(["spell_scroll_cantrip", "spell_scroll_level_1", "spell_scroll_level_2", "spell_scroll_level_3"])
	GameState.mode = "explore"


# --- magic weapons, ammunition ---------------------------------------------------------------

static func _test_weapons_and_ammo(t: Node) -> void:
	_arena(["fighter", "rogue"])
	var f := _hero(0)
	var r := _hero(1)
	var foe := _foe("ogre", Vector2i(2, 9))
	var m: Dictionary = GameState.monsters[foe]
	for n in [1, 2, 3]:
		var key := "weapon_plus_%d" % n
		Inventory.add(f, key, 1, {"base": "longsword"})
		_do(f, {"type": "equip", "key": key})
		var test := _atk_test(f, m, "melee")
		var ctx := {"attacker": f, "target": m, "attack": "melee", "crit": false, "mode": 0, "with": f["weapon"], "extra": []}
		Hooks.run("attack_hit", GameState, ctx)
		t.check(_flat(test) == n and ctx["extra"].any(func(e): return int(e.get("amount", 0)) == n) and f["weapon"] == "longsword",
			"%s: +%d to hit and to damage with its longsword (flat %d, %s)" % [key, n, _flat(test), str(ctx["extra"])])
		t.check(Inventory.display_name(null, Inventory.stack_of(f, key)) == "Longsword +%d" % n, "%s: shown as Longsword +%d" % [key, n])
	_cover(["weapon_plus_1", "weapon_plus_2", "weapon_plus_3"])
	t.check(_flat(_atk_test(f, m, "ranged")) == 0, "a magic sword does nothing for a bow")
	# a +1 weapon found takes the kind of weapon its finder holds
	var got: Dictionary = Inventory.add(r, "weapon_plus_1")[0]
	t.check(str(got["base"]) == "shortsword", "weapon_plus_1: found by a Rogue with a shortsword, it is a shortsword (%s)" % got["base"])
	# Flame Tongue: attuned, +2d6 fire, light
	Inventory.add(f, "flame_tongue", 1, {"base": "longsword"})
	_do(f, {"type": "equip", "key": "flame_tongue"})
	var ctx2 := {"attacker": f, "target": m, "attack": "melee", "crit": false, "mode": 0, "with": f["weapon"], "extra": []}
	Hooks.run("attack_hit", GameState, ctx2)
	t.check(ctx2["extra"].is_empty(), "flame_tongue: not ablaze before attunement")
	_attune_now(f, "flame_tongue")
	ctx2["extra"] = []
	Hooks.run("attack_hit", GameState, ctx2)
	t.check(ctx2["extra"].any(func(e): return str(e.get("dice", "")) == "2d6" and str(e.get("type", "")) == "fire") and ItemEffects.light_feet(f) == 40,
		"flame_tongue: attuned, +2d6 fire on a hit and light 40 ft (%s)" % str(ctx2["extra"]))
	_cover(["flame_tongue"])
	# +1 Ammunition and Bracers of Archery with the Rogue's shortbow
	Inventory.add(r, "ammunition_plus_1", 3)
	var rt := _atk_test(r, m, "ranged")
	t.check(_flat(rt) == 1, "ammunition_plus_1: +1 to hit with the shortbow (%d)" % _flat(rt))
	t.check(_flat(_atk_test(r, m, "melee")) == 0, "ammunition_plus_1: nothing in melee")
	Inventory.add(r, "bracers_of_archery")
	_attune_now(r, "bracers_of_archery")
	var rc := {"attacker": r, "target": m, "attack": "ranged", "crit": false, "mode": 0, "with": "shortbow", "extra": []}
	Hooks.run("attack_hit", GameState, rc)
	var add := 0
	for e in rc["extra"]:
		add += int(e.get("amount", 0))
	t.check(add == 3, "bracers_of_archery and ammunition_plus_1: +2 and +1 damage with the shortbow (%s)" % str(rc["extra"]))
	r["pos"] = FAR + Vector2i(12, 12)
	var before := Inventory.count(r, "ammunition_plus_1")
	Resolve.hero_ranged(GameState, r, m, Character.ranged_option(r))
	t.check(Inventory.count(r, "ammunition_plus_1") == before - 1 and _last("item_used").get("key") == "ammunition_plus_1", "ammunition_plus_1: a piece is used a shot")
	_cover(["ammunition_plus_1", "bracers_of_archery"])
	# Javelin of Lightning: a bolt, once a long rest
	_arena(["fighter"])
	f = _hero(0)
	var target := _foe("ogre", Vector2i(10, 12))
	var other := _foe("goblin", Vector2i(6, 12))
	Inventory.add(f, "javelin_of_lightning")
	var hp_other := int(GameState.monsters[other]["hp"])
	_do(f, {"type": "use_item", "key": "javelin_of_lightning", "target": target})
	t.check(int(GameState.monsters[other]["hp"]) < hp_other and int(Inventory.stack_of(f, "javelin_of_lightning")["charges"]) == 0 and _last("item_effect").get("effect") == "bolt",
		"javelin_of_lightning: the bolt's line catches the goblin between (a failed save)")
	GameState.mode = "explore"
	_do(f, {"type": "use_item", "key": "javelin_of_lightning", "target": target})
	t.check("spent" in str(GameState.log_entries.back()["text"]), "javelin_of_lightning: once a long rest")
	_long_rest(f)
	t.check(int(Inventory.stack_of(f, "javelin_of_lightning")["charges"]) == 1, "javelin_of_lightning: back on a long rest")
	_do(f, {"type": "equip", "key": "javelin_of_lightning"})
	t.check(str(f["weapon"]) == "javelin" and str(f["damage"]).begins_with("1d6"), "javelin_of_lightning: a javelin in hand")
	_cover(["javelin_of_lightning"])
	GameState.mode = "explore"


# --- magic armour and shields ----------------------------------------------------------------

static func _test_armour(t: Node) -> void:
	_arena(["fighter", "cleric"])
	var f := _hero(0)
	var c := _hero(1)
	for n in [1, 2, 3]:
		var key := "armor_plus_%d" % n
		var st: Dictionary = Inventory.add(f, key)[0]
		_do(f, {"type": "equip", "key": key})
		t.check(str(st["base"]) == "chain_mail" and int(f["ac"]) == 16 + 1 + n, "%s: Chain Mail +%d (the kind the Fighter wears): AC %d" % [key, n, int(f["ac"])])
	_cover(["armor_plus_1", "armor_plus_2", "armor_plus_3"])
	# Adamantine: a Critical Hit is a normal hit
	Inventory.add(f, "adamantine_armor", 1, {"base": "chain_mail"})
	_do(f, {"type": "equip", "key": "adamantine_armor"})
	var m := _foe("ogre", Vector2i(3, 12), true, true)
	var test := _atk_test(GameState.monsters[m], f, "melee")
	t.check(str(test.get("no_crit", "")) != "", "adamantine_armor: the attack test against its wearer carries no_crit")
	var seed := 0
	for s in 500:
		if Dice.new(s).d20(int(test["mode"]))["natural"] == 20:
			seed = s
			break
	GameState.dice = Dice.new(seed)
	var r := Resolve.roll_attack(GameState, 4, int(f["ac"]), test)
	t.check(r["hit"] and not r["crit"] and str(r.get("no_crit", "")) != "", "adamantine_armor: a natural 20 hits but isn't a Critical Hit")
	_cover(["adamantine_armor"])
	# Mithral: no Strength requirement, no Stealth Disadvantage
	var speed := int(f["speed"])
	f["abilities"]["str"] = 12
	Inventory.refresh(f)
	Inventory.add(f, "mithral_armor", 1, {"base": "plate_armor"})
	_do(f, {"type": "equip", "key": "mithral_armor"})
	t.check(int(f["ac"]) == 18 + 1 and int(f["speed"]) == speed and Resolve.check_test(GameState, f, "dex", "stealth", 10)["disadvantage"].is_empty(),
		"mithral_armor: Plate's AC, no Speed lost to Strength 12, no Stealth Disadvantage")
	_cover(["mithral_armor"])
	# Sentinel Shield: a shield, Advantage on Initiative and Perception
	var ac := int(c["ac"])
	var pp := GameState.passive_perception(c)
	Inventory.add(c, "sentinel_shield")
	_do(c, {"type": "equip", "key": "sentinel_shield"})
	var init := Resolve.d20_test(GameState, {"test": "initiative", "roller": c, "target": {}, "preview": true})
	t.check(int(c["ac"]) == ac and c["equipped"]["shield"] == "sentinel_shield" and _has(init["advantage"], "Sentinel Shield")
		and _has(Resolve.check_test(GameState, c, "wis", "perception", 10)["advantage"], "Sentinel") and GameState.passive_perception(c) == pp + 5,
		"sentinel_shield: still +2 AC, Advantage on Initiative and Perception, +5 passive Perception")
	_cover(["sentinel_shield"])


# --- worn items ------------------------------------------------------------------------------

static func _test_worn_items(t: Node) -> void:
	_arena(["rogue", "fighter"])
	var r := _hero(0)
	var f := _hero(1)
	var m := _foe("ogre", Vector2i(3, 9))
	# Cloak and Ring of Protection: +1 AC and saves (attuned)
	for key in ["cloak_of_protection", "ring_of_protection"]:
		_arena(["rogue"])
		r = _hero(0)
		Inventory.add(r, key)
		var ac := int(r["ac"])
		var sv := Resolve.save_test(GameState, r, "wis", 10, {"preview": true})
		t.check(_flat(sv) == 0, "%s: nothing before attunement" % key)
		_attune_now(r, key)
		sv = Resolve.save_test(GameState, r, "wis", 10, {"preview": true})
		t.check(int(r["ac"]) == ac + 1 and _flat(sv) == 1, "%s: +1 AC and +1 to saving throws" % key)
	_cover(["cloak_of_protection", "ring_of_protection"])
	Inventory.add(r, "stone_of_good_luck")
	_attune_now(r, "stone_of_good_luck")
	t.check(_flat(Resolve.check_test(GameState, r, "int", "arcana", 10)) == 1 and _flat(Resolve.save_test(GameState, r, "con", 10, {"preview": true})) == 2,
		"stone_of_good_luck: +1 to checks and saves (with the ring: +2 saves)")
	_cover(["stone_of_good_luck"])
	# Brooch of Shielding: Resistance to Force
	Inventory.add(r, "brooch_of_shielding")
	_attune_now(r, "brooch_of_shielding")
	t.check("force" in r.get("resistances", []) and int(Resolve.adjust_damage(GameState, r, 10, "force")["amount"]) == 5, "brooch_of_shielding: Force damage halved")
	_do(r, {"type": "attune", "key": "brooch_of_shielding", "off": true})
	t.check(not "force" in r.get("resistances", []), "brooch_of_shielding: gone with the attunement")
	_cover(["brooch_of_shielding"])
	# Boots of Elvenkind, Cloak of Elvenkind: Advantage on Stealth
	_arena(["rogue"])
	r = _hero(0)
	Inventory.add(r, "boots_of_elvenkind")
	t.check(_has(Resolve.check_test(GameState, r, "dex", "stealth", 10)["advantage"], "Boots of Elvenkind"), "boots_of_elvenkind: Advantage on Stealth (no attunement)")
	Inventory.add(r, "cloak_of_elvenkind")
	_attune_now(r, "cloak_of_elvenkind")
	t.check(_has(Resolve.check_test(GameState, r, "dex", "stealth", 10)["advantage"], "Cloak of Elvenkind"), "cloak_of_elvenkind: Advantage on Stealth (attuned)")
	_cover(["boots_of_elvenkind", "cloak_of_elvenkind"])
	# Eyes of the Eagle: Advantage on Perception, +5 passive
	var pp := GameState.passive_perception(r)
	Inventory.add(r, "eyes_of_the_eagle")
	_attune_now(r, "eyes_of_the_eagle")
	t.check(_has(Resolve.check_test(GameState, r, "wis", "perception", 10)["advantage"], "Eyes") and GameState.passive_perception(r) == pp + 5,
		"eyes_of_the_eagle: Advantage on Perception and +5 passive Perception")
	_cover(["eyes_of_the_eagle"])
	# Gloves of Thievery: +5 to Sleight of Hand and to picking locks
	Inventory.add(r, "gloves_of_thievery")
	t.check(_flat(Resolve.check_test(GameState, r, "dex", "sleight_of_hand", 10)) == 5 and _flat(Resolve.check_test(GameState, r, "dex", "", 15)) == 5
		and _flat(Resolve.check_test(GameState, r, "dex", "acrobatics", 10)) == 0, "gloves_of_thievery: +5 to Sleight of Hand and tool checks, not Acrobatics")
	_cover(["gloves_of_thievery"])
	# Goggles of Night and the Driftglobe: light
	Inventory.add(r, "driftglobe")
	t.check(ItemEffects.light_feet(r) == 40, "driftglobe: the Light spell's 40 ft")
	Inventory.add(r, "goggles_of_night")
	t.check(ItemEffects.light_feet(r) == 60, "goggles_of_night: 60 ft round you")
	_cover(["driftglobe", "goggles_of_night"])
	# Boots of Striding and Springing: Speed 30 ft at least, heavy armour no matter
	_arena(["fighter"])
	f = _hero(0)
	_do(f, {"type": "unequip", "slot": "armor"})
	f["abilities"]["str"] = 12
	Inventory.refresh(f)
	Inventory.add(f, "plate_armor")
	_do(f, {"type": "equip", "key": "plate_armor"})
	var slow := int(f["speed"])
	Inventory.add(f, "boots_of_striding_and_springing")
	_attune_now(f, "boots_of_striding_and_springing")
	t.check(slow == 4 and int(f["speed"]) == 6, "boots_of_striding_and_springing: Speed 30 ft in Plate with Str 12 (%d -> %d)" % [slow, int(f["speed"])])
	_cover(["boots_of_striding_and_springing"])
	# Ring of Free Action: no Paralyzed, no Restrained
	Inventory.add(f, "ring_of_free_action")
	_attune_now(f, "ring_of_free_action")
	t.check(not Conditions.apply(GameState, f, "paralyzed", {"id": "x", "name": "x"}) and not Conditions.has(f, "paralyzed")
		and not Conditions.apply(GameState, f, "restrained", {"id": "x", "name": "x"}), "ring_of_free_action: Paralyzed and Restrained can't take hold")
	_cover(["ring_of_free_action"])
	# Ring of Resistance: one type, the stack's
	Inventory.add(f, "ring_of_resistance", 1, {"damage_type": "cold"})
	_attune_now(f, "ring_of_resistance")
	t.check("cold" in f.get("resistances", []) and "cold" in Inventory.display_name(null, Inventory.stack_of(f, "ring_of_resistance")), "ring_of_resistance: Resistance to its gem's type (cold)")
	var found: Dictionary = Inventory.add(f, "potion_of_resistance")[0]
	t.check(str(found.get("damage_type", "")) in Inventory.rules()["resistance_types"], "a resistance item found gets one type of the d10 table (%s)" % str(found.get("damage_type")))
	_cover(["ring_of_resistance"])
	# Bag of Holding: carried, nothing to use (no encumbrance)
	Inventory.add(f, "bag_of_holding")
	var hash_before := JSON.stringify(f)
	_do(f, {"type": "use_item", "key": "bag_of_holding"})
	t.check(Inventory.has(f, "bag_of_holding") and Inventory.magic("bag_of_holding").get("slot") == "carried", "bag_of_holding: carried, cosmetic (%d)" % hash_before.length())
	_cover(["bag_of_holding"])


# --- ability scores ------------------------------------------------------------------------------

static func _test_abilities(t: Node) -> void:
	_arena(["wizard", "fighter"])
	var w := _hero(0)
	var f := _hero(1)
	var atk := int(w["attack_bonus"])
	var own := int(w["abilities"]["str"])
	var mod := maxi(Rules.ability_modifier(own), Rules.ability_modifier(int(w["abilities"]["dex"])))   # a dagger: Finesse
	Inventory.add(w, "gauntlets_of_ogre_power")
	_attune_now(w, "gauntlets_of_ogre_power")
	t.check(int(w["abilities"]["str"]) == 19 and int(w.get("item_abilities", {}).get("str", 0)) == 19 - own and int(w["attack_bonus"]) == atk + 4 - mod,
		"gauntlets_of_ogre_power: Strength 19 (%d), the dagger's attack follows (%+d)" % [int(w["abilities"]["str"]), int(w["attack_bonus"])])
	_do(w, {"type": "attune", "key": "gauntlets_of_ogre_power", "off": true})
	t.check(int(w["abilities"]["str"]) == own and int(w["attack_bonus"]) == atk and not w.has("item_abilities"), "gauntlets_of_ogre_power: off, the Wizard's own Strength again")
	_cover(["gauntlets_of_ogre_power"])
	Inventory.add(w, "headband_of_intellect")
	_attune_now(w, "headband_of_intellect")
	t.check(int(w["abilities"]["int"]) == 19 and Spellcasting.save_dc(w) == 8 + 2 + 4, "headband_of_intellect: Intelligence 19, spell save DC 14")
	_cover(["headband_of_intellect"])
	var hp := int(f["max_hp"])
	var con := Rules.ability_modifier(int(f["abilities"]["con"]))
	Inventory.add(f, "amulet_of_health")
	_attune_now(f, "amulet_of_health")
	t.check(int(f["abilities"]["con"]) == 19 and int(f["max_hp"]) == hp + (4 - con) * int(f["level"]), "amulet_of_health: Constitution 19, Hit Point maximum up %d" % (int(f["max_hp"]) - hp))
	_cover(["amulet_of_health"])
	Inventory.add(f, "belt_of_hill_giant_strength")
	_attune_now(f, "belt_of_hill_giant_strength")
	t.check(int(f["abilities"]["str"]) == 21 and str(f["damage"]).ends_with("+5"), "belt_of_hill_giant_strength: Strength 21, +5 damage (%s)" % f["damage"])
	_cover(["belt_of_hill_giant_strength"])
	# a level's Ability Score Improvement under the gauntlets
	_arena(["fighter"])
	f = _hero(0)
	var mine := int(f["abilities"]["str"])
	Inventory.add(f, "gauntlets_of_ogre_power")
	_attune_now(f, "gauntlets_of_ogre_power")
	f["abilities"]["str"] = int(f["abilities"]["str"]) + 2   # as an Ability Score Improvement does (Character.level_up)
	Inventory.refresh(f)
	t.check(int(f["abilities"]["str"]) == maxi(19, mine + 2) and int(f.get("item_abilities", {}).get("str", 0)) == maxi(0, 19 - (mine + 2)),
		"refresh: after an Ability Score Improvement the item's 19 stands over the hero's own %d" % (mine + 2))


# --- items with charges ------------------------------------------------------------------------

static func _test_charged_items(t: Node) -> void:
	_arena(["wizard", "fighter"])
	var w := _hero(0)
	var f := _hero(1)
	var foe := _foe("ogre", Vector2i(8, 12))
	# Wand of Magic Missiles: 7 charges; a charge a level
	var st: Dictionary = Inventory.add(f, "wand_of_magic_missiles")[0]
	t.check(int(st["charges"]) == 7, "wand_of_magic_missiles: 7 charges")
	var since := GameState.event_seq
	_do(f, {"type": "use_item", "key": "wand_of_magic_missiles", "target": foe, "level": 2})
	t.check(int(st["charges"]) == 5 and _count("spell_hit", since) == 4, "wand_of_magic_missiles: 2 charges cast it at level 2: four darts (a Fighter can use a wand)")
	GameState.mode = "explore"
	st["charges"] = 1
	_do(f, {"type": "use_item", "key": "wand_of_magic_missiles", "target": foe, "level": 3})
	t.check(int(st["charges"]) == 1, "wand_of_magic_missiles: not more charges than it has")
	st["charges"] = 0
	_long_rest(f)
	t.check(int(st["charges"]) >= 2 and int(st["charges"]) <= 7, "wand_of_magic_missiles: 1d6 + 1 back on a long rest (%d)" % int(st["charges"]))
	_cover(["wand_of_magic_missiles"])
	# Wand of the War Mage: +1 to spell attacks
	Inventory.add(w, "wand_of_the_war_mage_plus_1")
	_attune_now(w, "wand_of_the_war_mage_plus_1")
	t.check(_flat(_atk_test(w, GameState.monsters[foe], "spell")) == 1, "wand_of_the_war_mage_plus_1: +1 to spell attack rolls")
	_cover(["wand_of_the_war_mage_plus_1"])
	# Circlet of Blasting: Scorching Ray (+5) once a long rest
	Inventory.add(f, "circlet_of_blasting")
	since = GameState.event_seq
	_do(f, {"type": "use_item", "key": "circlet_of_blasting", "target": foe})
	var ray := _last("ranged_attack")
	t.check(_count("spell_cast", since) == 1 and int(ray.get("bonus", 0)) == 5 and int(Inventory.stack_of(f, "circlet_of_blasting")["charges"]) == 0,
		"circlet_of_blasting: Scorching Ray with +5 to hit (%s)" % str(ray.get("bonus")))
	GameState.mode = "explore"
	since = GameState.event_seq
	_do(f, {"type": "use_item", "key": "circlet_of_blasting", "target": foe})
	t.check(_count("spell_cast", since) == 0, "circlet_of_blasting: once a long rest")
	_long_rest(f)
	t.check(int(Inventory.stack_of(f, "circlet_of_blasting")["charges"]) == 1, "circlet_of_blasting: back on a long rest")
	_cover(["circlet_of_blasting"])
	# Necklace of Fireballs: a bead is a Fireball, DC 15
	GameState.mode = "explore"
	foe = _foe("ogre", Vector2i(11, 12))
	var neck: Dictionary = Inventory.add(f, "necklace_of_fireballs")[0]
	var hp := int(GameState.monsters[foe]["hp"])
	_do(f, {"type": "use_item", "key": "necklace_of_fireballs", "point": GameState.monsters[foe]["pos"]})
	t.check(int(neck["charges"]) == 5 and int(GameState.monsters[foe]["hp"]) < hp and int(_last("save").get("dc", 0)) == 15, "necklace_of_fireballs: a bead, a Fireball at DC 15")
	neck["charges"] = 1
	GameState.mode = "explore"
	_do(f, {"type": "use_item", "key": "necklace_of_fireballs", "point": GameState.monsters[foe]["pos"]})
	t.check(not Inventory.has(f, "necklace_of_fireballs"), "necklace_of_fireballs: the last bead gone, so is the necklace")
	_cover(["necklace_of_fireballs"])
	# Pearl of Power: a spent slot back
	GameState.mode = "explore"
	Inventory.add(w, "pearl_of_power")
	_attune_now(w, "pearl_of_power")
	w["slots"][0] = 0
	_do(w, {"type": "use_item", "key": "pearl_of_power"})
	t.check(int(w["slots"][0]) == 1 and int(Inventory.stack_of(w, "pearl_of_power")["charges"]) == 0, "pearl_of_power: a level 1 slot back, once a long rest")
	_cover(["pearl_of_power"])


# --- potions that last ---------------------------------------------------------------------------

static func _test_potions_that_last(t: Node) -> void:
	_arena(["wizard", "fighter"])
	var w := _hero(0)
	var f := _hero(1)
	var foe := _foe("ogre", Vector2i(6, 12))
	Inventory.add(w, "potion_of_giant_strength_hill")
	_do(w, {"type": "use_item", "key": "potion_of_giant_strength_hill"})
	t.check(int(w["abilities"]["str"]) == 21 and Inventory.count(w, "potion_of_giant_strength_hill") == 0, "potion_of_giant_strength_hill: Strength 21")
	_rest(w)
	t.check(int(w["abilities"]["str"]) == 8, "potion_of_giant_strength_hill: until the next rest")
	_cover(["potion_of_giant_strength_hill"])
	Inventory.add(w, "potion_of_resistance", 1, {"damage_type": "fire"})
	_do(w, {"type": "use_item", "key": "potion_of_resistance"})
	t.check("fire" in w.get("resistances", []) and int(Resolve.adjust_damage(GameState, w, 9, "fire")["amount"]) == 4, "potion_of_resistance: Resistance to its type")
	_rest(w)
	t.check(not "fire" in w.get("resistances", []), "potion_of_resistance: gone after a rest")
	_cover(["potion_of_resistance"])
	Inventory.add(f, "potion_of_heroism")
	_do(f, {"type": "use_item", "key": "potion_of_heroism"})
	var test := _atk_test(f, GameState.monsters[foe], "melee")
	t.check(int(f.get("temp_hp", 0)) == 10 and test["bonus_dice"].has("1d4") and Resolve.save_test(GameState, f, "wis", 10, {"preview": true})["bonus_dice"].has("1d4"),
		"potion_of_heroism: 10 Temporary Hit Points and Bless's 1d4 on attacks and saves")
	_cover(["potion_of_heroism"])
	Conditions.apply(GameState, f, "poisoned", {"id": "x", "name": "a test"})
	Inventory.add(f, "elixir_of_health")
	_do(f, {"type": "use_item", "key": "elixir_of_health"})
	t.check(not Conditions.has(f, "poisoned") and Inventory.count(f, "elixir_of_health") == 0, "elixir_of_health: ends Poisoned")
	_cover(["elixir_of_health"])
	# Potion of Fire Breath: three breaths
	Inventory.add(f, "potion_of_fire_breath")
	var hp := int(GameState.monsters[foe]["hp"])
	_do(f, {"type": "use_item", "key": "potion_of_fire_breath", "target": foe})
	t.check(int(GameState.monsters[foe]["hp"]) < hp and Inventory.count(f, "potion_of_fire_breath") == 0 and ItemEffects._breaths_left(f) == 2,
		"potion_of_fire_breath: drunk, the first breath (4d6 fire), two left")
	GameState.mode = "explore"
	_do(f, {"type": "use_item", "key": "potion_of_fire_breath", "target": foe})
	t.check(ItemEffects._breaths_left(f) == 1, "potion_of_fire_breath: a second breath without a potion")
	_rest(f)
	t.check(ItemEffects._breaths_left(f) == 0, "potion_of_fire_breath: the breaths end on a rest")
	_cover(["potion_of_fire_breath"])
	GameState.mode = "explore"


# --- areas -----------------------------------------------------------------------------------

static func _test_area_items(t: Node) -> void:
	_arena(["fighter", "rogue"])
	var f := _hero(0)
	var r := _hero(1)
	r["pos"] = FAR + Vector2i(30, 2)   # out of the cloud
	var near := _foe("ogre", Vector2i(4, 12))
	var far := _foe("ogre", Vector2i(30, 12))
	f["saves"] = {"con": 40}
	Inventory.add(f, "dust_of_sneezing_and_choking")
	_do(f, {"type": "use_item", "key": "dust_of_sneezing_and_choking"})
	t.check(Conditions.has(GameState.monsters[near], "incapacitated") and not Conditions.has(GameState.monsters[far], "incapacitated")
		and Inventory.count(f, "dust_of_sneezing_and_choking") == 0, "dust_of_sneezing_and_choking: the ogre in the 30-ft Emanation is Incapacitated, the far one isn't")
	_cover(["dust_of_sneezing_and_choking"])
	GameState.mode = "explore"


# --- thrown gear -----------------------------------------------------------------------------

static func _test_thrown_gear(t: Node) -> void:
	_arena(["fighter"])
	var f := _hero(0)
	var dc := 8 + Rules.ability_modifier(int(f["abilities"]["dex"])) + 2
	var m := _foe("ogre", Vector2i(5, 12))
	Inventory.add(f, "alchemists_fire", 2)
	var hp := int(GameState.monsters[m]["hp"])
	_do(f, {"type": "throw", "key": "alchemists_fire", "at": GameState.monsters[m]["pos"]})
	var sv := _last("save")
	t.check(int(GameState.monsters[m]["hp"]) < hp and GameState.monsters[m].has("burning") and int(sv.get("dc", 0)) == dc and Inventory.count(f, "alchemists_fire") == 1,
		"alchemists_fire: a failed Dexterity save (DC 8 + Dex + PB = %d): 1d4 fire and Burning" % dc)
	hp = int(GameState.monsters[m]["hp"])
	Resolve.turn_start(GameState, m, GameState.monsters[m])
	t.check(int(GameState.monsters[m]["hp"]) < hp, "alchemists_fire: it burns at the start of its turn")
	Resolve.combat_end(GameState)
	t.check(not GameState.monsters[m].has("burning"), "alchemists_fire: the flames are out when the fight ends")
	GameState.mode = "explore"
	var far := _foe("ogre", Vector2i(12, 12))
	_do(f, {"type": "throw", "key": "alchemists_fire", "at": GameState.monsters[far]["pos"]})
	t.check(Inventory.count(f, "alchemists_fire") == 1 and "too far" in str(GameState.log_entries.back()["text"]), "throw: not beyond 20 ft")
	_cover(["alchemists_fire"])
	# Holy Water: only Fiends and Undead
	GameState.mode = "explore"
	var z := _foe("zombie", Vector2i(3, 10))
	var o := _foe("ogre", Vector2i(4, 13))
	Inventory.add(f, "holy_water", 2)
	var zhp := int(GameState.monsters[z]["hp"])
	var ohp := int(GameState.monsters[o]["hp"])
	_do(f, {"type": "throw", "key": "holy_water", "at": GameState.monsters[z]["pos"]})
	GameState.mode = "explore"
	_do(f, {"type": "throw", "key": "holy_water", "at": GameState.monsters[o]["pos"]})
	t.check(int(GameState.monsters[z]["hp"]) < zhp and int(GameState.monsters[o]["hp"]) == ohp, "holy_water: 2d8 radiant to the zombie (Undead), nothing to the ogre")
	_cover(["holy_water"])
	_arena(["fighter"])
	f = _hero(0)
	f["max_hp"] = 999
	f["hp"] = 999
	o = _foe("ogre", Vector2i(4, 13))
	Inventory.add(f, "acid")
	ohp = int(GameState.monsters[o]["hp"])
	_do(f, {"type": "throw", "key": "acid", "at": GameState.monsters[o]["pos"]})
	t.check(int(GameState.monsters[o]["hp"]) < ohp and _last("save").get("damage_type") == "acid", "acid: 2d6 acid on a failed save")
	_cover(["acid"])
	GameState.mode = "explore"
	Inventory.add(f, "oil")
	_do(f, {"type": "throw", "key": "oil", "at": GameState.monsters[o]["pos"]})
	var d := Resolve.adjust_damage(GameState, GameState.monsters[o], 3, "fire")
	t.check(GameState.monsters[o].has("oiled") and int(d["amount"]) == 8, "oil: covered, the next fire does 5 more (3 -> %d)" % int(d["amount"]))
	Resolve.take_damage(GameState, GameState.monsters[o], 8, "fire", f)
	t.check(not GameState.monsters[o].has("oiled"), "oil: burned off by that fire")
	_cover(["oil"])
	# caltrops and ball bearings: spread on the floor
	_arena(["fighter"])
	f = _hero(0)
	Inventory.add(f, "caltrops")
	Inventory.add(f, "ball_bearings")
	var spot: Vector2i = f["pos"] + Vector2i(1, 0)
	_do(f, {"type": "throw", "key": "caltrops", "at": spot})
	var hz := Inventory.items_at(GameState, spot)
	t.check(hz.size() == 1 and hz[0].has("hazard") and Inventory.count(f, "caltrops") == 0, "caltrops: spread on the square next to you")
	var gob := _foe("ogre", Vector2i(10, 2))
	var g: Dictionary = GameState.monsters[gob]
	var ghp := int(g["hp"])
	t.check(ItemEffects.stepped_on(GameState, g, spot) and int(g["hp"]) == ghp - 1, "caltrops: a creature stepping in fails its DC 15 save: 1 piercing and it stops")
	var bspot: Vector2i = f["pos"] + Vector2i(0, -2)
	_do(f, {"type": "throw", "key": "ball_bearings", "at": bspot})
	var cells: Array = Inventory.items_at(GameState, bspot)[0]["cells"]
	t.check(cells.size() == 4, "ball_bearings: a 10-ft square: four squares (%d)" % cells.size())
	t.check(ItemEffects.stepped_on(GameState, g, cells[3]) and Conditions.has(g, "prone"), "ball_bearings: a failed DC 10 save: Prone")
	var p0: Vector2i = f["pos"]
	GameState._intent_move(f, Vector2i(1, 0))
	t.check(Inventory.count(f, "caltrops") == 0, "caltrops: a hero walking over them doesn't gather them up")
	_do(f, {"type": "pick_up", "at": spot})
	t.check(Inventory.count(f, "caltrops") == 1, "caltrops: gathered up again with pick_up out of a fight")
	f["pos"] = p0
	_cover(["caltrops", "ball_bearings"])
	var e := ItemEffects.throw_entry(f, "alchemists_fire")
	t.check(e.get("throw_key") == "alchemists_fire" and int(e["range_tiles"]) == 4 and str(e["target"]) == "creature", "throw_entry: a spell-UI entry to aim it (20 ft)")
	t.check(SpellUi.cast_intent(f, ItemEffects.throw_entry(f, "ball_bearings"), 0, [], spot).get("type") == "throw", "throw_entry: the cast mode sends a throw intent")


# --- the Healer's Kit, the Periapt ----------------------------------------------------------

static func _test_healers_kit_and_periapt(t: Node) -> void:
	_arena(["fighter", "cleric"])
	var a := _hero(0)
	var b := _hero(1)
	b["pos"] = a["pos"] + Vector2i(1, 0)
	b["hp"] = 0
	b["death_failures"] = 2
	Inventory.add(a, "healers_kit")
	_do(a, {"type": "use_item", "key": "healers_kit"})
	t.check(b["stable"] and int(Inventory.stack_of(a, "healers_kit")["charges"]) == 9 and _last("stabilized").get("item") == "healers_kit", "healers_kit: stabilizes the dying ally next to you (9 uses left)")
	_do(a, {"type": "use_item", "key": "healers_kit"})
	t.check(int(Inventory.stack_of(a, "healers_kit")["charges"]) == 9, "healers_kit: no one else dying: nothing spent")
	_cover(["healers_kit"])
	# Periapt of Wound Closure
	b["hp"] = 5
	Inventory.add(b, "periapt_of_wound_closure")
	_attune_now(b, "periapt_of_wound_closure")
	b["hp"] = 0
	b["stable"] = false
	var rng_before := GameState.dice.rng.state
	Resolve.death_save(GameState, b)
	t.check(b["stable"] and GameState.dice.rng.state == rng_before, "periapt_of_wound_closure: dying at the start of a turn: stable, no death save rolled")
	var ctx := {"target": b, "by": b["id"], "item_id": "hit_dice", "rolled": 7, "amount": 7, "slot_level": 0}
	Hooks.run("healing", GameState, ctx)
	t.check(int(ctx["amount"]) == 14, "periapt_of_wound_closure: Hit Point Dice heal twice as much")
	_cover(["periapt_of_wound_closure"])


# --- bots ------------------------------------------------------------------------------------

static func _test_action_bar(t: Node) -> void:
	_arena(["fighter", "wizard"])
	var f := _hero(0)
	var w := _hero(1)
	t.check(ActionBar.entry(GameState, f, "use_gear").is_empty(), "action bar: no Use or throw button without an item to use")
	t.check(not ActionBar.entry(GameState, f, "use_item").is_empty(), "action bar: the potion button is still there")
	Inventory.add(f, "alchemists_fire")
	var e := ActionBar.entry(GameState, f, "use_gear")
	t.check(e["ok"] and "Alchemist" in str(e["name"]), "action bar: Use or throw: Alchemist's Fire (%s)" % str(e))
	Inventory.add(w, "spell_scroll_level_1", 1, {"spell": "cure_wounds"})
	var we := ActionBar.entry(GameState, w, "use_gear")
	t.check(not we["ok"] and "not a spell of" in str(we["why"]), "action bar: a Wizard's Cure Wounds scroll: dimmed, not on its list (%s)" % str(we.get("why")))
	CombatTests._fight(w["id"])
	e = ActionBar.entry(GameState, f, "use_gear")
	t.check(not e["ok"] and "not your turn" in str(e["why"]), "action bar: in a fight, not your turn")
	CombatTests._fight(f["id"])
	f["has_action"] = false
	f["attacks_left"] = 0
	e = ActionBar.entry(GameState, f, "use_gear")
	t.check(not e["ok"] and "no attack left" in str(e["why"]), "action bar: a throw takes an attack: none left (%s)" % str(e.get("why")))
	GameState.mode = "explore"
	var gear := ItemEffects.gear_entries(GameState, f)
	var m := _foe("ogre", Vector2i(5, 12))
	var intent := SpellUi.cast_intent(f, gear[0], 0, [m])
	t.check(intent.get("type") == "throw" and intent.get("key") == "alchemists_fire" and intent.get("at") == GameState.monsters[m]["pos"],
		"cast mode: aiming a flask sends the throw intent at the creature's square (%s)" % str(intent))
	GameState.handle_intent(1, intent)
	t.check(Inventory.count(f, "alchemists_fire") == 0, "cast mode: and the rules throw it")
	GameState.mode = "explore"
	Inventory.add(w, "wand_of_magic_missiles")
	var wand: Dictionary = ItemEffects.gear_entries(GameState, w).filter(func(x): return x.get("item_key") == "wand_of_magic_missiles")[0]
	var wi := SpellUi.cast_intent(w, wand, 1, [m])
	t.check(wi.get("type") == "use_item" and wi.get("key") == "wand_of_magic_missiles" and wi.get("target") == m and int(wand["uses_left"]) == 7,
		"cast mode: a wand's entry (7 charges) sends use_item at the creature (%s)" % str(wi))
	InputBindings.apply(null)
	t.check(InputMap.has_action("use_gear") and InputBindings.pad_via.get("use_gear", "") == "bar_next", "use_gear: its key (M) and the bar's way on a pad")


static func _test_bots(t: Node) -> void:
	_arena(["fighter", "wizard"])
	var f := _hero(0)
	t.check(Inventory.best_upgrade(GameState, f).is_empty(), "bots: nothing better to equip at the start")
	Inventory.add(f, "weapon_plus_2", 1, {"base": "greatsword"})
	t.check(Inventory.best_upgrade(GameState, f).get("key") == "weapon_plus_2", "bots: a +2 greatsword is better than the plain one")
	Inventory.add(f, "armor_plus_1", 1, {"base": "plate_armor"})
	var up := Inventory.best_upgrade(GameState, f)
	t.check(up.get("key") == "armor_plus_1" or up.get("key") == "weapon_plus_2", "bots: plate +1 (AC 19) or the sword is worth it (%s)" % str(up))
	var w := _hero(1)
	Inventory.add(w, "plate_armor")
	t.check(Inventory.best_upgrade(GameState, w).is_empty(), "bots: never armour the class isn't trained in")
	var gi := Playtest.gear_intent(f)
	t.check(gi.get("type") == "equip" and gi.get("key") == Inventory.best_upgrade(GameState, f).get("key"), "bots: the playtest bot equips the upgrade (%s)" % str(gi))
	Inventory.add(f, "cloak_of_protection")
	f["inventory"] = (f["inventory"] as Array).filter(func(st): return not str(st["key"]) in ["weapon_plus_2", "armor_plus_1"])
	t.check(Playtest.gear_intent(f).get("type") == "attune", "bots: and attunes to a cloak it carries")


# --- replays and saves -------------------------------------------------------------------------

static func _test_replay(t: Node) -> void:
	GameState.debug_enabled = true
	GameState.new_game(7171, ["Ann", "Bo"], 1, [{"class": "fighter"}, {"class": "rogue"}])
	var a: String = GameState.player_order[0]
	var b: String = GameState.player_order[1]
	for k in ["potion_of_healing_greater", "cloak_of_protection", "alchemists_fire", "longsword"]:
		GameState.handle_intent(1, {"type": "debug", "op": "give", "actor": a, "target": a, "item": k})
	GameState.handle_intent(1, {"type": "equip", "actor": a, "key": "longsword"})
	GameState.handle_intent(1, {"type": "attune", "actor": a, "key": "cloak_of_protection"})
	GameState.handle_intent(1, {"type": "rest", "actor": a})
	GameState.handle_intent(1, {"type": "give", "actor": a, "key": "potion_of_healing_greater", "to": b})
	GameState.handle_intent(1, {"type": "drop", "actor": a, "key": "alchemists_fire"})
	GameState.handle_intent(1, {"type": "use_item", "actor": b})
	var rec := GameState.recording.duplicate(true)
	var h := GameState.state_hash()
	var attuned := Inventory.attuned(GameState.players[a], "cloak_of_protection")
	var res := Replay.run(rec)
	t.check(res["error"] == "" and res["hash"] == h and attuned, "replay: equip, attune on a rest, give, drop and use reproduce the same state (%s)" % str(res["error"]))
	GameState.debug_enabled = false


static func _test_old_save(t: Node) -> void:
	GameState.new_game(7272, ["Old", "Timer"], 1, [{"class": "cleric"}, {"class": "fighter"}])
	var st: Dictionary = GameState.to_save().duplicate(true)
	var numbers := {}
	for id in st["players"]:
		var h: Dictionary = st["players"][id]
		numbers[id] = [int(h["ac"]), int(h["attack_bonus"]), str(h["damage"]), int(h["max_hp"])]
		h["inventory"] = ["a potion of healing", "a potion of healing", "a rusted key"]   # 0.10.0's names
		for k in ["equipped", "gold_cp", "item_fx", "attuned"]:
			h.erase(k)
	st["items"] = [{"id": "i900", "name": "a potion of healing", "pos": Vector2i(1, 1)}]
	var data := {"format": 14, "generator_version": GameData.dungeon.generator_version, "data_fingerprint": "old", "state": st}
	var r := SaveGame.check(data)
	t.check(r["error"] == "" and int(r["data"]["format"]) == SaveGame.FORMAT, "a 0.10.0 save (format 14) migrates (%s)" % r["error"])
	var err := GameState.load_save(r["data"]["state"])
	var ok := err == ""
	for id in GameState.players:
		var h: Dictionary = GameState.players[id]
		ok = ok and Inventory.count(h, "potion_of_healing") == 2 and Inventory.stack_of(h, "classic__a_rusted_key").get("name") == "a rusted key" \
			and h.has("equipped") and Inventory.gold(h) == 0 and [int(h["ac"]), int(h["attack_bonus"]), str(h["damage"]), int(h["max_hp"])] == numbers[id]
	t.check(ok, "a 0.10.0 save loads: two potions as one stack, the key kept by name, the kit in hand, the same numbers (%s)" % err)
	t.check(GameState.items[0].get("key") == "potion_of_healing" and int(GameState.items[0].get("n", 0)) == 1, "a 0.10.0 save's floor items get their key")
	# a replay that starts from such a save (no _migrate) upgrades too
	var hero: Dictionary = (st["players"].values()[0] as Dictionary).duplicate(true)
	Inventory.upgrade_hero(hero)
	t.check(Inventory.count(hero, "potion_of_healing") == 2 and hero.has("equipped"), "Inventory.upgrade_hero: for replays from an old save")


static func _test_every_played_item_has_a_case(t: Node) -> void:
	var missing: Array = []
	for k in Inventory.played_keys():
		if not _covered.has(k):
			missing.append(k)
	t.check(missing.is_empty(), "every item the engine plays has a case in tests/test_items.gd (%d keys; missing %s)" % [Inventory.played_keys().size(), str(missing)])
