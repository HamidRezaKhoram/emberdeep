class_name CatalogueTests
extends RefCounted
## The item catalogue (0.11.0 T1): data/srd/equipment.json and data/srd/magic_items.json, read by
## ItemCatalogue and offered by GameData.item() / items_by() / item_named() / register_items().
## Every entry has its fields and an SRD 5.2.1 page; at least 150 mundane and 200 magic items;
## keys unique across the files; prices and weights never negative; every rarity valid and every
## value from the SRD's Magic Item Rarities and Values table; a malformed entry fails the load;
## the engine's own weapons and armour (heroes.json) agree with the catalogue.
## Run from test_main.gd: CatalogueTests.run(self).

## The playable magic items the ROADMAP 0.11.0 names (T2 implements them; keys must exist here).
const ROADMAP_PLAYABLE: Array[String] = ["potion_of_healing", "potion_of_healing_greater", "potion_of_healing_superior",
	"potion_of_healing_supreme", "spell_scroll_cantrip", "spell_scroll_1", "ammunition_plus_1", "weapon_plus_1", "armor_plus_1",
	"cloak_of_protection", "bracers_of_archery", "brooch_of_shielding", "circlet_of_blasting", "boots_of_striding_and_springing",
	"adamantine_armor", "bag_of_holding", "gauntlets_of_ogre_power", "headband_of_intellect", "goggles_of_night",
	"eyes_of_the_eagle", "boots_of_elvenkind", "dust_of_sneezing_and_choking"]
## Named in the ROADMAP but not in the SRD 5.2.1 (so not in the catalogue; see docs/DATA.md, Items).
const NOT_SRD: Array[String] = ["gloves_of_thievery", "potion_of_fire_breath"]


static func run(t: Node) -> void:
	GameData.load_all()
	_test_loads_and_counts(t)
	_test_fields(t)
	_test_unique_keys(t)
	_test_numbers(t)
	_test_values(t)
	_test_variants(t)
	_test_malformed(t)
	_test_api(t)
	_test_engine_agrees(t)
	_test_register(t)
	GameData.load_all()


static func _raw(path: String) -> Array:
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d["items"] if typeof(d) == TYPE_DICTIONARY and typeof(d.get("items")) == TYPE_ARRAY else []


static func _test_loads_and_counts(t: Node) -> void:
	var errs := GameData.load_all()
	var mine := errs.filter(func(e): return EQUIPMENT_OR_MAGIC.any(func(p): return str(e).begins_with(p)))
	t.check(mine.is_empty(), "catalogue: the shipped files load cleanly (%s)" % str(mine.slice(0, 3)))
	var c: Dictionary = GameData.catalogue_counts
	t.check(int(c["mundane"]) >= 150, "catalogue: at least 150 mundane items (%d)" % int(c["mundane"]))
	t.check(int(c["magic"]) >= 200, "catalogue: at least 200 magic items (%d)" % int(c["magic"]))
	t.check(int(c["mundane"]) == _raw(GameData.EQUIPMENT_PATH).size() and int(c["magic"]) == _raw(GameData.MAGIC_ITEMS_PATH).size(),
		"catalogue: every entry of both files is in the catalogue (none left out)")
	var by := func(f: Dictionary) -> int: return GameData.items_by(f).size()
	t.check(by.call({"category": "weapon", "source": "equipment"}) == 38, "catalogue: the SRD's 38 weapons (%d)" % by.call({"category": "weapon", "source": "equipment"}))
	var groups := {}
	for w in GameData.items_by({"category": "weapon", "source": "equipment"}):
		var g := "%s_%s" % [w["weapon_kind"], w["attack"]]
		groups[g] = int(groups.get(g, 0)) + 1
	t.check(groups == {"simple_melee": 10, "simple_ranged": 4, "martial_melee": 18, "martial_ranged": 6}, "catalogue: 10 + 4 simple, 18 + 6 martial weapons (%s)" % str(groups))
	t.check(by.call({"category": "armor", "source": "equipment"}) == 12 and by.call({"category": "shield"}) == 1, "catalogue: 12 armours and the Shield")
	var kinds := {}
	for a in GameData.items_by({"category": "armor", "source": "equipment"}):
		kinds[a["kind"]] = int(kinds.get(a["kind"], 0)) + 1
	t.check(kinds == {"light": 3, "medium": 5, "heavy": 4}, "catalogue: 3 light, 5 medium, 4 heavy armours (%s)" % str(kinds))
	t.check(by.call({"category": "tool"}) >= 25, "catalogue: at least 25 tools (%d)" % by.call({"category": "tool"}))
	t.check(by.call({"category": "gear"}) + by.call({"category": "pack"}) >= 82, "catalogue: at least 82 pieces of adventuring gear and packs (%d)" % (by.call({"category": "gear"}) + by.call({"category": "pack"})))
	t.check(by.call({"category": "pack"}) == 7 and by.call({"category": "ammunition"}) == 5, "catalogue: the 7 equipment packs and 5 kinds of ammunition")
	var coins: Array = GameData.items_by({"category": "coin"}).map(func(x): return [x["symbol"], x["cost_cp"]])
	t.check(coins == [["cp", 1], ["sp", 10], ["ep", 50], ["gp", 100], ["pp", 1000]], "catalogue: the five coins and their worth in copper (%s)" % str(coins))
	var flagged := GameData.items_by({}).filter(func(x): return x.get("_check", false)).size()
	print("  catalogue: %d mundane, %d magic, %d played, %d flagged _check" % [int(c["mundane"]), int(c["magic"]), int(c["played"]), flagged])

const EQUIPMENT_OR_MAGIC := ["res://data/srd/equipment.json", "res://data/srd/magic_items.json"]


static func _test_fields(t: Node) -> void:
	var missing: Array = []
	var pages: Array = []
	var mundane_fields := ["key", "name", "category", "cost_cp", "weight_lb", "played", "_srd"]
	var magic_fields := ["key", "name", "category", "rarity", "attunement", "value_gp", "played", "text", "_srd"]
	var weapon_fields := ["weapon_kind", "attack", "damage", "damage_type", "properties", "mastery"]
	var armor_fields := ["kind", "ac_base"]
	var re := RegEx.create_from_string("^SRD 5\\.2\\.1 p\\.(\\d+); ")
	for path in EQUIPMENT_OR_MAGIC:
		var magic: bool = path == GameData.MAGIC_ITEMS_PATH
		for e in _raw(path):
			var need: Array = (magic_fields if magic else mundane_fields).duplicate()
			if not magic and e.get("category") == "weapon":
				need.append_array(weapon_fields)
				if e.get("attack") == "ranged" or "thrown" in e.get("properties", []):
					need.append("range")
			if not magic and e.get("category") == "armor":
				need.append_array(armor_fields)
			for f in need:
				if not e.has(f):
					missing.append("%s.%s" % [e.get("key", "?"), f])
			var m := re.search(str(e.get("_srd", "")))
			var lo := 204 if magic else 89
			var hi := 253 if magic else 103
			if m == null or int(m.get_string(1)) < lo or int(m.get_string(1)) > hi:
				pages.append("%s: %s" % [e.get("key", "?"), e.get("_srd", "")])
	t.check(missing.is_empty(), "catalogue: every entry has its fields (%s)" % str(missing.slice(0, 5)))
	t.check(pages.is_empty(), "catalogue: every entry cites its SRD 5.2.1 page in its chapter (Equipment 89-103, Magic Items 204-253) (%s)" % str(pages.slice(0, 3)))
	var api_missing: Array = []
	for e in GameData.items_by({}):
		for f in ["key", "name", "category", "rarity", "value_cp", "played", "weight_lb", "source", "world"]:
			if not e.has(f):
				api_missing.append("%s.%s" % [e["key"], f])
	t.check(api_missing.is_empty(), "catalogue: item() entries carry key, name, category, rarity, value_cp, played, weight_lb, source, world (%s)" % str(api_missing.slice(0, 5)))
	var forbidden: Array = []
	for e in GameData.items_by({}):
		for f in ["name", "text"]:
			var low := str(e.get(f, "")).to_lower()
			if WorldSetting.FORBIDDEN.any(func(w): return low.contains(w)):
				forbidden.append(e["key"])
	t.check(forbidden.is_empty(), "catalogue: no trademark in any name or text (%s)" % str(forbidden))


static func _test_unique_keys(t: Node) -> void:
	var seen := {}
	var dupes: Array = []
	var bad: Array = []
	var re := RegEx.create_from_string(ItemCatalogue.KEY_RE)
	for path in EQUIPMENT_OR_MAGIC:
		for e in _raw(path):
			var k := str(e.get("key", ""))
			if seen.has(k):
				dupes.append(k)
			seen[k] = true
			if re.search(k) == null:
				bad.append(k)
	t.check(dupes.is_empty(), "catalogue: keys are unique across equipment.json and magic_items.json (%s)" % str(dupes))
	t.check(bad.is_empty(), "catalogue: every key is lower_snake_case (%s)" % str(bad))


static func _test_numbers(t: Node) -> void:
	var neg: Array = []
	var rar: Array = []
	for e in GameData.items_by({}):
		if int(e["value_cp"]) < 0 or float(e["weight_lb"]) < 0.0 or int(e.get("cost_cp", 0)) < 0 or int(e.get("value_gp", 0)) < 0:
			neg.append(e["key"])
		var r := str(e["rarity"])
		if (e["source"] == "equipment" and r != ItemCatalogue.MUNDANE) or (e["source"] == "magic" and not r in ItemCatalogue.RARITIES):
			rar.append("%s: %s" % [e["key"], r])
	t.check(neg.is_empty(), "catalogue: prices and weights are never negative (%s)" % str(neg))
	t.check(rar.is_empty(), "catalogue: every rarity is valid (mundane for equipment, common..artifact for magic) (%s)" % str(rar))
	var cats := {}
	for e in GameData.items_by({"source": "magic"}):
		cats[e["category"]] = true
		if not e["category"] in ItemCatalogue.MAGIC_CATEGORIES:
			rar.append(e["key"])
	t.check(cats.size() == ItemCatalogue.MAGIC_CATEGORIES.size(), "catalogue: every magic category has items (%s)" % str(cats.keys()))
	var w := GameData.item("longbow")
	t.check(w.get("cost_cp") == 5000 and is_equal_approx(float(w.get("weight_lb")), 2.0) and w.get("range") == [150, 600] and w.get("mastery") == "slow",
		"catalogue: the Longbow is 50 gp, 2 lb, 150/600 ft, Slow (SRD 5.2.1 Weapons table)")
	var plate := GameData.item("plate")
	t.check(plate.get("ac_base") == 18 and plate.get("dex_cap") == 0 and plate.get("str_req") == 15 and plate.get("stealth_disadvantage") == true and plate.get("cost_cp") == 150000,
		"catalogue: Plate Armor is AC 18, no Dexterity, Str 15, Stealth Disadvantage, 1,500 gp")
	t.check(GameData.item("dart").get("cost_cp") == 5 and is_equal_approx(float(GameData.item("dart").get("weight_lb")), 0.25), "catalogue: a Dart costs 5 cp and weighs 1/4 lb")


static func _test_values(t: Node) -> void:
	var off: Array = []
	# The Adventuring Gear table prices these three (SRD 5.2.1 Equipment); the rest follow the rarity table.
	var gear_priced := {"potion_of_healing": 50, "spell_scroll_cantrip": 30, "spell_scroll_1": 50}
	for e in GameData.items_by({"source": "magic"}):
		var want: int = ItemCatalogue.VALUE_GP[e["rarity"]]
		if e.get("consumable", false):
			want /= 2
		want = gear_priced.get(e["key"], want)
		if int(e["value_gp"]) != want or int(e["value_cp"]) != want * 100:
			off.append("%s: %d (want %d)" % [e["key"], int(e["value_gp"]), want])
		if e["rarity"] == "artifact" and not e.get("priceless", false):
			off.append("%s: an artifact is priceless" % e["key"])
	t.check(off.is_empty(), "catalogue: every magic item's value is the SRD's Magic Item Rarities and Values (halved for consumables) (%s)" % str(off.slice(0, 4)))
	t.check(GameData.item("cloak_of_protection").get("value_gp") == 400 and GameData.item("ring_of_protection").get("value_gp") == 4000,
		"catalogue: an Uncommon item is worth 400 gp, a Rare one 4,000 gp")


static func _test_variants(t: Node) -> void:
	var want: Array[String] = ["potion_of_healing", "potion_of_healing_greater", "potion_of_healing_superior", "potion_of_healing_supreme",
		"spell_scroll_cantrip"]
	for n in [1, 2, 3]:
		want.append_array(["weapon_plus_%d" % n, "armor_plus_%d" % n, "shield_plus_%d" % n, "ammunition_plus_%d" % n, "wand_of_the_war_mage_plus_%d" % n])
	for lv in range(1, 10):
		want.append("spell_scroll_%d" % lv)
	var absent := want.filter(func(k): return GameData.item(k).is_empty())
	t.check(absent.is_empty(), "catalogue: every strength is its own key (%s)" % str(absent))
	var heals: Array = ["potion_of_healing", "potion_of_healing_greater", "potion_of_healing_superior", "potion_of_healing_supreme"].map(func(k): return [GameData.item(k).get("heal"), GameData.item(k).get("rarity")])
	t.check(heals == [["2d4+2", "common"], ["4d4+4", "uncommon"], ["8d4+8", "rare"], ["10d4+20", "very_rare"]], "catalogue: the four healing potions heal 2d4+2 to 10d4+20, Common to Very Rare (%s)" % str(heals))
	var bonus_ok := true
	for n in [1, 2, 3]:
		for base in ["weapon", "armor", "shield", "ammunition"]:
			bonus_ok = bonus_ok and int(GameData.item("%s_plus_%d" % [base, n]).get("bonus", 0)) == n
	t.check(bonus_ok, "catalogue: each +N item carries bonus N")
	var scrolls: Array = range(1, 10).map(func(lv): return [GameData.item("spell_scroll_%d" % lv).get("rarity"), GameData.item("spell_scroll_%d" % lv).get("save_dc")])
	t.check(scrolls[0] == ["common", 13] and scrolls[2] == ["uncommon", 15] and scrolls[8] == ["legendary", 19], "catalogue: Spell Scroll rarity and save DC by level (%s)" % str(scrolls))
	var roadmap := ROADMAP_PLAYABLE.filter(func(k): return GameData.item(k).is_empty())
	t.check(roadmap.is_empty(), "catalogue: every playable item the ROADMAP names has a key (%s)" % str(roadmap))
	t.check(NOT_SRD.all(func(k): return GameData.item(k).is_empty()), "catalogue: items that aren't in the SRD 5.2.1 are not passed off as SRD")
	var att = GameData.item("pearl_of_power").get("attunement")
	t.check(att is String and str(att) == "by a spellcaster" and GameData.item("cloak_of_protection").get("attunement") == true and GameData.item("bag_of_holding").get("attunement") == false,
		"catalogue: attunement is true, false or who may attune")


static func _test_malformed(t: Node) -> void:
	var good_eq := {"key": "rope", "name": "Rope", "category": "gear", "cost_cp": 100, "weight_lb": 5, "played": false, "_srd": "SRD 5.2.1 p.97; Equipment"}
	var good_mg := {"key": "cloak_of_protection", "name": "Cloak of Protection", "category": "wondrous", "rarity": "uncommon", "attunement": true,
		"value_gp": 400, "played": false, "text": "+1 AC.", "_srd": "SRD 5.2.1 p.215; Magic Items"}
	var cases := [
		["no _srd page", false, {"key": "a_thing", "name": "A", "category": "gear", "cost_cp": 1, "weight_lb": 1, "played": false}],
		["a negative price", false, {"key": "a_thing", "name": "A", "category": "gear", "cost_cp": -5, "weight_lb": 1, "played": false, "_srd": "SRD 5.2.1 p.95"}],
		["a negative weight", false, {"key": "a_thing", "name": "A", "category": "gear", "cost_cp": 5, "weight_lb": -1, "played": false, "_srd": "SRD 5.2.1 p.95"}],
		["an unknown category", false, {"key": "a_thing", "name": "A", "category": "gizmo", "cost_cp": 5, "weight_lb": 1, "played": false, "_srd": "SRD 5.2.1 p.95"}],
		["a bad key", false, {"key": "A Thing", "name": "A", "category": "gear", "cost_cp": 5, "weight_lb": 1, "played": false, "_srd": "SRD 5.2.1 p.95"}],
		["a weapon with bad dice", false, {"key": "a_thing", "name": "A", "category": "weapon", "cost_cp": 5, "weight_lb": 1, "played": false, "_srd": "SRD 5.2.1 p.90",
			"weapon_kind": "simple", "attack": "melee", "damage": "lots", "damage_type": "slashing", "properties": [], "mastery": "vex"}],
		["a ranged weapon without range", false, {"key": "a_thing", "name": "A", "category": "weapon", "cost_cp": 5, "weight_lb": 1, "played": false, "_srd": "SRD 5.2.1 p.90",
			"weapon_kind": "simple", "attack": "ranged", "damage": "1d6", "damage_type": "piercing", "properties": ["ammunition"], "mastery": "vex"}],
		["a page past the SRD", false, {"key": "a_thing", "name": "A", "category": "gear", "cost_cp": 5, "weight_lb": 1, "played": false, "_srd": "SRD 5.2.1 p.999"}],
		["a pack of things that don't exist", false, {"key": "a_thing", "name": "A", "category": "pack", "cost_cp": 5, "weight_lb": 1, "played": false, "_srd": "SRD 5.2.1 p.95", "contents": {"unobtainium": 1}}],
		["an unknown rarity", true, {"key": "a_thing", "name": "A", "category": "wondrous", "rarity": "epic", "attunement": false, "value_gp": 5, "played": false, "text": "x", "_srd": "SRD 5.2.1 p.210"}],
		["attunement that is neither", true, {"key": "a_thing", "name": "A", "category": "wondrous", "rarity": "rare", "attunement": 3, "value_gp": 5, "played": false, "text": "x", "_srd": "SRD 5.2.1 p.210"}],
		["no text", true, {"key": "a_thing", "name": "A", "category": "wondrous", "rarity": "rare", "attunement": false, "value_gp": 5, "played": false, "_srd": "SRD 5.2.1 p.210"}],
		["a worthless non-artifact", true, {"key": "a_thing", "name": "A", "category": "wondrous", "rarity": "rare", "attunement": false, "value_gp": 0, "played": false, "text": "x", "_srd": "SRD 5.2.1 p.210"}],
		["a mundane category in magic items", true, {"key": "a_thing", "name": "A", "category": "coin", "rarity": "rare", "attunement": false, "value_gp": 5, "played": false, "text": "x", "_srd": "SRD 5.2.1 p.210"}],
		["a repeated key", true, good_eq.merged({}, true)],
		["not an object", false, "rope"],
	]
	for c in cases:
		var eq: Array = [good_eq]
		var mg: Array = [good_mg]
		if c[1]:
			mg.append(c[2])
		else:
			eq.append(c[2])
		var errs: Array[String] = []
		var got := ItemCatalogue.read({"items": eq}, {"items": mg}, errs)
		var kept: bool = got["items"].has("a_thing") or got["items"].has("A Thing")
		t.check(not errs.is_empty() and not kept and got["items"].has("rope") and got["items"].has("cloak_of_protection"),
			"catalogue: %s fails the load and is left out (%s)" % [c[0], errs[0] if not errs.is_empty() else "no error"])
	var errs2: Array[String] = []
	var got2 := ItemCatalogue.read({}, {"items": []}, errs2)
	t.check(not errs2.is_empty() and got2["items"].is_empty(), "catalogue: a file without an items list is reported")
	var shipped_eq = JSON.parse_string(FileAccess.get_file_as_string(GameData.EQUIPMENT_PATH))
	var shipped_mg = JSON.parse_string(FileAccess.get_file_as_string(GameData.MAGIC_ITEMS_PATH))
	var errs3: Array[String] = []
	var got3 := ItemCatalogue.read(shipped_eq, shipped_mg, errs3)
	t.check(errs3.is_empty() and got3["order"].size() == GameData.catalogue_order.size() - int(GameData.catalogue_counts["registered"]), "catalogue: the shipped files read the same outside GameData (the worlds' registered items aside) (%s)" % str(errs3.slice(0, 2)))


static func _test_api(t: Node) -> void:
	var ls := GameData.item("longsword")
	t.check(ls.get("key") == "longsword" and ls.get("name") == "Longsword" and ls.get("category") == "weapon" and ls.get("rarity") == "mundane"
		and ls.get("value_cp") == 1500 and ls.get("played") == true and ls.get("world") == "", "catalogue: item('longsword') is the SRD Longsword, mundane, 15 gp, played")
	var cp := GameData.item("cloak_of_protection")
	t.check(cp.get("rarity") == "uncommon" and cp.get("value_cp") == 40000 and cp.get("played") == true and cp.get("source") == "magic", "catalogue: item('cloak_of_protection') is Uncommon, 400 gp in copper, played (T2's engine)")
	t.check(GameData.item("no_such_item").is_empty() and GameData.item("").is_empty(), "catalogue: an unknown key gives {}")
	t.check(ls.is_read_only() and (ls["properties"] as Array).is_read_only(), "catalogue: entries are read-only, nested lists too")
	var commons: Array = GameData.items_by({"rarity": "common"}).map(func(x): return x["key"])
	t.check(commons.size() >= 4 and commons.all(func(k): return GameData.item(k)["rarity"] == "common"), "catalogue: items_by rarity (%d common)" % commons.size())
	var two := GameData.items_by({"rarity": ["common", "uncommon"], "category": "potion"})
	t.check(not two.is_empty() and two.all(func(x): return x["rarity"] in ["common", "uncommon"] and x["category"] == "potion"), "catalogue: items_by takes lists of values")
	var played := GameData.items_by({"played": true, "source": ["equipment", "magic"]})
	t.check(played.size() == GameData.catalogue_counts["played"] and played.all(func(x): return x["played"]), "catalogue: items_by played (%d SRD items)" % played.size())
	t.check(GameData.items_by({"world": ""}).size() == GameData.catalogue_counts["mundane"] + GameData.catalogue_counts["magic"], "catalogue: world '' is the SRD's items")
	t.check(GameData.items_by({"magic": false, "world": ""}).size() == GameData.catalogue_counts["mundane"], "catalogue: magic false is the equipment (and the worlds' curios)")
	var att := GameData.items_by({"attunement": true, "rarity": "uncommon"})
	t.check(not att.is_empty() and att.all(func(x): return x["attunement"] is String or x["attunement"] == true), "catalogue: items_by attunement")
	var cheap := GameData.items_by({"max_value_cp": 10})
	t.check(not cheap.is_empty() and cheap.all(func(x): return int(x["value_cp"]) <= 10), "catalogue: items_by max_value_cp (%d at 1 sp or less)" % cheap.size())
	t.check(GameData.items_by({"colour": "red"}).is_empty(), "catalogue: an unknown filter matches nothing")
	var all_keys: Array = GameData.items_by({}).map(func(x): return x["key"])
	t.check(all_keys == GameData.catalogue_order and all_keys[0] == "copper_piece", "catalogue: items_by keeps file order (the same on every peer)")
	t.check(GameData.item_named("a potion of healing").get("key") == "potion_of_healing" and GameData.item_named("THE LONGSWORD").get("key") == "longsword"
		and GameData.item_named("a rusted key").is_empty(), "catalogue: item_named matches a name, any case, without its article")


static func _test_engine_agrees(t: Node) -> void:
	t.check(ItemCatalogue.check_engine(GameData.catalogue, "equipment.json").is_empty(), "catalogue: heroes.json's weapons, armour and Shield and items.json's potion agree with the catalogue")
	for id in GameData.weapons:
		t.check(GameData.item(id).get("played") == true, "catalogue: %s, a weapon the engine plays, is played" % id)
	var tampered: Dictionary = GameData.catalogue.duplicate()
	var dagger: Dictionary = GameData.item("dagger").duplicate(true)
	dagger["damage"] = "1d6"
	tampered["dagger"] = dagger
	var plate: Dictionary = GameData.item("chain_mail").duplicate(true)
	plate["ac_base"] = 17
	tampered["chain_mail"] = plate
	var errs := ItemCatalogue.check_engine(tampered, "equipment.json")
	t.check(errs.size() == 2 and str(errs[0]).contains("dagger") and str(errs[1]).contains("chain_mail"), "catalogue: a weapon or armour that disagrees with heroes.json is reported (%s)" % str(errs))
	var mastery_ok := true
	for id in GameData.tricks.weapon_mastery:
		mastery_ok = mastery_ok and GameData.item(id).get("mastery") == GameData.tricks.weapon_mastery[id]
	t.check(mastery_ok, "catalogue: every 0.8.0 Weapon Mastery agrees with the catalogue")


static func _test_register(t: Node) -> void:
	# 0.11.0 integration: the worlds' own items (T4) are registered by the load already, so this
	# registers made-up ones under keys no world file uses (hollow_hill__test_*)
	var before := GameData.catalogue_order.size()
	var world_before := GameData.items_by({"world": "hollow_hill"}).size()
	var errs := GameData.register_items("hollow_hill", [
		{"key": "hollow_hill__test_twist", "name": "Rowan Twist", "category": "wondrous", "rarity": "uncommon", "attunement": true, "value_gp": 400, "played": false, "text": "Turns aside one charm."},
		{"key": "hollow_hill__test_pebble", "name": "Odd Pebble", "category": "trinket", "played": false},
		{"key": "merehall__lamp", "name": "Wrong World", "category": "wondrous", "rarity": "common", "attunement": false, "value_gp": 100, "played": false},
		{"key": "hollow_hill__longsword_bad", "name": "Bad", "category": "wondrous", "rarity": "epic", "played": false},
	], "hollow_hill.json: items")
	var rt := GameData.item("hollow_hill__test_twist")
	t.check(rt.get("world") == "hollow_hill" and rt.get("value_cp") == 40000 and GameData.item("hollow_hill__test_pebble").get("rarity") == "mundane",
		"catalogue: a world registers its own items, found by item('<world>__<key>')")
	t.check(errs.size() == 2 and GameData.item("merehall__lamp").is_empty() and GameData.item("hollow_hill__longsword_bad").is_empty(),
		"catalogue: a world's item with another world's prefix or a bad rarity is refused (%s)" % str(errs))
	t.check(GameData.items_by({"world": "hollow_hill"}).size() == world_before + 2 and GameData.catalogue_order.size() == before + 2, "catalogue: items_by world gives the world's own items")
	var again := GameData.register_items("hollow_hill", [{"key": "hollow_hill__test_twist", "name": "Again", "category": "wondrous", "rarity": "common", "attunement": false, "value_gp": 100, "played": false}])
	t.check(again.size() == 1 and GameData.item("hollow_hill__test_twist")["name"] == "Rowan Twist", "catalogue: a registered key can't be registered twice")
	GameData.load_all()
	t.check(GameData.item("hollow_hill__test_twist").is_empty() and GameData.catalogue_order.size() == before, "catalogue: a reload starts from the files again")
