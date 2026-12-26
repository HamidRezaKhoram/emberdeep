class_name SpellTests
extends RefCounted
## Tests for spells, spell slots, Concentration, long rests and Arcane Recovery (roadmap 0.8.0
## track T2; scripts/core/spellcasting.gd, data/srd/spells.json). Every number checked here is
## the SRD 5.2.1's (each spell's _srd note in the data cites it). Run from test_main.gd:
## SpellTests.run(self). `t` is the test node. The arena is CombatTests' (a 40 x 15 hall at FAR
## with a wall at x = 20 for y < 10).

const FAR := CombatTests.FAR
const ALWAYS_FAIL := {"str": -40, "dex": -40, "con": -40, "int": -40, "wis": -40, "cha": -40}
const ALWAYS_SAVE := {"str": 40, "dex": 40, "con": 40, "int": 40, "wis": 40, "cha": 40}


static func run(t: Node) -> void:
	_test_data(t)
	_test_schema(t)
	_test_new_casters(t)
	_test_choice_and_clamping(t)
	_test_level_ups(t)
	_test_refusals(t)
	_test_ownership_and_turns(t)
	_test_slots_and_upcasting(t)
	_test_cantrips(t)
	_test_cleric_level_1(t)
	_test_cleric_level_2(t)
	_test_cleric_level_3(t)
	_test_wizard_level_1(t)
	_test_shield(t)
	_test_wizard_level_2(t)
	_test_wizard_level_3(t)
	_test_concentration(t)
	_test_long_rest(t)
	_test_arcane_recovery(t)
	_test_areas(t)
	_test_ui_contract(t)
	_test_spell_replays(t)
	_test_spell_save_migration(t)
	Hooks.reset()


# --- helpers ------------------------------------------------------------------------------------

static func _arena(classes: Array, level: int = 1) -> void:
	CombatTests._arena(classes)
	if level > 1:
		GameState.debug_enabled = true
		for id in GameState.player_order.duplicate():
			GameState.handle_intent(1, {"type": "debug", "op": "set_level", "actor": id, "level": level})
		GameState.debug_enabled = false
		for i in GameState.player_order.size():
			GameState.players[GameState.player_order[i]]["pos"] = FAR + Vector2i(2 + 2 * i, 12)


static func _h(i: int) -> Dictionary:
	return CombatTests._hero(i)


static func _foe(p: Vector2i, saves: Dictionary = ALWAYS_FAIL, hp: int = 500, key: String = "goblin", ac: int = 0) -> Dictionary:
	var id := CombatTests._creature(key, p, true, hp)
	var m: Dictionary = GameState.monsters[id]
	m["saves"] = saves.duplicate()
	m["ac"] = ac
	return m


## Gives `hero` the spell (prepared, or as a cantrip) and full slots, so a test can cast it.
static func _ready_spell(hero: Dictionary, id: String) -> void:
	var sp := GameData.spell(id)
	var key := "cantrips" if sp.level == 0 else "prepared"
	if not (id in hero[key]):
		hero[key].append(id)
	hero["slots"] = Spellcasting.slots_max(hero).duplicate()


static func _cast(hero: Dictionary, id: String, extra: Dictionary = {}) -> void:
	var i := {"type": "cast", "actor": hero["id"], "spell": id}
	i.merge(extra, true)
	GameState.handle_intent(int(hero["owner"]), i)


static func _since(type: String, seq: int) -> Array:
	return GameState.recent_events.filter(func(e): return e["type"] == type and int(e["seq"]) > seq)


static func _turn(hero: Dictionary) -> void:
	CombatTests._fight(str(hero["id"]))
	hero["slot_turn"] = false


static func _range(expr: String) -> Vector2i:
	var s := Dice.parse(expr)
	return Vector2i(int(s["count"]) + int(s["modifier"]), int(s["count"]) * int(s["sides"]) + int(s["modifier"]))


# --- data -----------------------------------------------------------------------------------------

static func _test_data(t: Node) -> void:
	t.check(GameData.errors.is_empty(), "spells: game data loads without errors (%s)" % str(GameData.errors))
	var curated := {
		"cleric": ["sacred_flame", "guidance", "spare_the_dying", "light", "bless", "cure_wounds", "guiding_bolt", "healing_word",
			"shield_of_faith", "inflict_wounds", "aid", "hold_person", "lesser_restoration", "prayer_of_healing", "spiritual_weapon",
			"spirit_guardians", "mass_healing_word", "revivify"],
		"wizard": ["fire_bolt", "ray_of_frost", "shocking_grasp", "light", "magic_missile", "shield", "sleep", "burning_hands",
			"thunderwave", "mage_armor", "ray_of_sickness", "misty_step", "scorching_ray", "hold_person", "web", "shatter",
			"fireball", "lightning_bolt"],
	}
	for cls in curated:
		for id in curated[cls]:
			var sp := GameData.spell(id)
			t.check(sp != null and cls in sp.classes, "spells: %s is on the %s list" % [id, cls])
	t.check(GameData.spells.size() == 36, "spells: the curated list holds 36 spells, none cut (0.10.0: Poison Spray and Chill Touch for the Tiefling; %d)" % GameData.spells.size())
	# SRD 5.2.1 Cleric and Wizard Features tables, levels 1-5
	for cls in ["cleric", "wizard"]:
		var c := GameData.caster(cls)
		t.check(Array(c.cantrips) == [3, 3, 3, 4, 4] and Array(c.prepared) == [4, 5, 6, 7, 9], "%s: cantrips 3,3,3,4,4 and prepared 4,5,6,7,9" % cls)
		var want := [[2], [3], [4, 2], [4, 3], [4, 3, 2]]
		var ok := true
		for lv in range(1, 6):
			ok = ok and Array(c.slots_at(lv)) == want[lv - 1]
		t.check(ok, "%s: spell slots 2; 3; 4,2; 4,3; 4,3,2 at levels 1-5" % cls)
		t.check(c.max_spell_level(1) == 1 and c.max_spell_level(3) == 2 and c.max_spell_level(5) == 3, "%s: level 2 spells at 3, level 3 at 5" % cls)
	t.check(GameData.caster("wizard").spellbook == 6 and GameData.caster("wizard").spellbook_per_level == 2 and GameData.caster("cleric").spellbook == 0,
		"the Wizard's spellbook: six level 1 spells, two more a level; the Cleric has none")
	t.check(is_equal_approx(GameData.caster("wizard").arcane_recovery_share, 0.5) and GameData.caster("cleric").arcane_recovery_share == 0.0, "Arcane Recovery is the Wizard's, half its level")
	t.check(GameData.caster("fighter") == null and GameData.caster("rogue") == null, "the Fighter and the Rogue cast no spells")
	# each spell's numbers (SRD 5.2.1 Spells): [level, casting, range ft, target, kind, save, half, damage, type, conc, duration rounds, area, count, per level]
	var table := {
		"guidance": [0, "action", 5, "ally", "effect", "", false, "", "", true, 10, "", 1, 0],
		"spare_the_dying": [0, "action", 15, "dying", "effect", "", false, "", "", false, 0, "", 1, 0],
		"light": [0, "action", 5, "self", "effect", "", false, "", "", false, 600, "", 1, 0],
		"ray_of_frost": [0, "action", 60, "foe", "attack", "", false, "1d8", "cold", false, 0, "", 1, 0],
		"shocking_grasp": [0, "action", 5, "foe", "attack", "", false, "1d8", "lightning", false, 0, "", 1, 0],
		"bless": [1, "action", 30, "ally", "effect", "", false, "", "", true, 10, "", 3, 1],
		"cure_wounds": [1, "action", 5, "ally", "heal", "", false, "", "", false, 0, "", 1, 0],
		"guiding_bolt": [1, "action", 120, "foe", "attack", "", false, "4d6", "radiant", false, 1, "", 1, 0],
		"healing_word": [1, "bonus", 60, "ally", "heal", "", false, "", "", false, 0, "", 1, 0],
		"shield_of_faith": [1, "bonus", 60, "ally", "effect", "", false, "", "", true, 100, "", 1, 0],
		"inflict_wounds": [1, "action", 5, "foe", "save", "con", true, "2d10", "necrotic", false, 0, "", 1, 0],
		"aid": [2, "action", 30, "ally", "effect", "", false, "", "", false, 4800, "", 3, 0],
		"hold_person": [2, "action", 60, "foe", "save", "wis", false, "", "", true, 10, "", 1, 1],
		"lesser_restoration": [2, "bonus", 5, "ally", "effect", "", false, "", "", false, 0, "", 1, 0],
		"prayer_of_healing": [2, "minutes", 30, "ally", "heal", "", false, "", "", false, 0, "", 5, 0],
		"spiritual_weapon": [2, "bonus", 60, "foe", "attack", "", false, "1d8", "force", true, 10, "", 1, 0],
		"spirit_guardians": [3, "action", 0, "self", "save", "wis", true, "3d8", "radiant", true, 100, "emanation 15", 1, 0],
		"mass_healing_word": [3, "bonus", 60, "ally", "heal", "", false, "", "", false, 0, "", 6, 0],
		"revivify": [3, "action", 5, "dead", "effect", "", false, "", "", false, 0, "", 1, 0],
		"magic_missile": [1, "action", 120, "foe", "auto", "", false, "1d4+1", "force", false, 0, "", 3, 1],
		"shield": [1, "reaction", 0, "self", "effect", "", false, "", "", false, 1, "", 1, 0],
		"sleep": [1, "action", 60, "point", "save", "wis", false, "", "", true, 10, "sphere 5", 1, 0],
		"burning_hands": [1, "action", 0, "self_area", "save", "dex", true, "3d6", "fire", false, 0, "cone 15", 1, 0],
		"thunderwave": [1, "action", 0, "self_area", "save", "con", true, "2d8", "thunder", false, 0, "cube 15", 1, 0],
		"mage_armor": [1, "action", 5, "ally", "effect", "", false, "", "", false, 4800, "", 1, 0],
		"ray_of_sickness": [1, "action", 60, "foe", "attack", "", false, "2d8", "poison", false, 0, "", 1, 0],
		"misty_step": [2, "bonus", 30, "space", "effect", "", false, "", "", false, 0, "", 1, 0],
		"scorching_ray": [2, "action", 120, "foe", "attack", "", false, "2d6", "fire", false, 0, "", 3, 1],
		"web": [2, "action", 60, "point", "save", "dex", false, "", "", true, 600, "cube 20", 1, 0],
		"shatter": [2, "action", 60, "point", "save", "con", true, "3d8", "thunder", false, 0, "sphere 10", 1, 0],
		"fireball": [3, "action", 150, "point", "save", "dex", true, "8d6", "fire", false, 0, "sphere 20", 1, 0],
		"lightning_bolt": [3, "action", 0, "self_area", "save", "dex", true, "8d6", "lightning", false, 0, "line 100", 1, 0],
	}
	for id in table:
		var r: Array = table[id]
		var sp := GameData.spell(id)
		var area := "" if sp.area.is_empty() else "%s %d" % [sp.area["shape"], sp.area["size"]]
		var got := [sp.level, sp.casting, sp.range, sp.target, sp.kind, sp.save, sp.half, sp.damage, sp.damage_type, sp.concentration, sp.duration, area, sp.count, sp.count_per_level]
		t.check(got == r, "spells: %s's numbers are the SRD's (%s)" % [id, str(got)])
	# upcasting (SRD 5.2.1 Using a Higher-Level Spell Slot)
	var up := {"cure_wounds": ["heal", "2d8"], "healing_word": ["heal", "2d4"], "guiding_bolt": ["damage", "1d6"], "inflict_wounds": ["damage", "1d10"],
		"prayer_of_healing": ["heal", "1d8"], "spiritual_weapon": ["damage", "1d8"], "spirit_guardians": ["damage", "1d8"], "mass_healing_word": ["heal", "1d4"],
		"burning_hands": ["damage", "1d6"], "thunderwave": ["damage", "1d8"], "ray_of_sickness": ["damage", "1d8"], "shatter": ["damage", "1d8"],
		"fireball": ["damage", "1d6"], "lightning_bolt": ["damage", "1d6"]}
	for id in up:
		var sp := GameData.spell(id)
		var got := sp.upcast_heal if up[id][0] == "heal" else sp.upcast_damage
		t.check(got == up[id][1], "spells: %s adds %s per slot level above its own (%s)" % [id, up[id][1], got])
	t.check(GameData.spell("aid").effect["amount"] == 5 and GameData.spell("aid").effect["per_level"] == 5, "Aid: +5 HP, +5 per slot level above 2")
	t.check(GameData.spell("shield").effect["amount"] == 5 and GameData.spell("shield_of_faith").effect["amount"] == 2, "Shield +5 AC, Shield of Faith +2")
	t.check(GameData.spell("mage_armor").effect["base"] == 13 and GameData.spell("thunderwave").effect["feet"] == 10 and GameData.spell("ray_of_frost").effect["feet"] == 10,
		"Mage Armor 13 + Dex, Thunderwave pushes 10 ft, Ray of Frost takes 10 ft of Speed")
	t.check(GameData.spell("spare_the_dying").range_at(1) == 15 and GameData.spell("spare_the_dying").range_at(5) == 30, "Spare the Dying: 15 ft, 30 ft from level 5")
	t.check(GameData.spell("ray_of_frost").damage_at(5) == "2d8" and GameData.spell("shocking_grasp").damage_at(5) == "2d8", "Ray of Frost and Shocking Grasp: 2d8 from level 5")
	t.check(GameData.spell("light").effect["bright"] == 20 and GameData.spell("light").effect["dim"] == 20, "Light: 20 ft bright, 20 more dim")
	t.check(GameData.spell("hold_person").creature_type == "humanoid" and Array(GameData.spell("shatter").disadvantage_types) == ["construct"],
		"Hold Person only on Humanoids; Constructs save against Shatter with Disadvantage")
	t.check(is_equal_approx(GameData.balance.long_rest_interrupt_chance, 0.2), "balance.json: a long rest is broken on 20 in 100")


static func _test_schema(t: Node) -> void:
	var errs: Array[String] = []
	var bad := {"name": "X", "level": 1, "range": 30, "kind": "save", "save": "luck", "casting": "sometimes", "target": "everyone",
		"effect": {"kind": "explode"}, "area": {"shape": "donut", "size": 10}}
	var sp := GameData.SpellSpec.new(GameData._Reader.new(bad, "spells.x", errs))
	var text := " | ".join(errs)
	t.check("casting" in text and "target" in text and "save" in text and "explode" in text and "donut" in text,
		"spells.json is checked: casting, target, save, effect kind, area shape (%s)" % text)
	t.check(sp.casting == "action" and sp.target == "foe" and sp.save == "dex" and sp.area["shape"] == "sphere", "a bad entry falls back to safe values")
	errs.clear()
	GameData.SpellSpec.new(GameData._Reader.new({"name": "Y", "level": 2, "range": 60, "kind": "effect", "concentration": true}, "spells.y", errs))
	t.check(errs.size() == 1 and "duration" in errs[0], "a Concentration spell needs its duration (%s)" % str(errs))
	errs.clear()
	GameData.SpellSpec.new(GameData._Reader.new({"name": "Z", "level": 1, "range": 60, "kind": "save", "save": "dex", "target": "point"}, "spells.z", errs))
	t.check(errs.size() == 1 and "area" in errs[0], "a spell aimed at a point needs an area (%s)" % str(errs))


# --- heroes ---------------------------------------------------------------------------------------

static func _test_new_casters(t: Node) -> void:
	var wiz := Character.build({"class": "wizard"})
	var cle := Character.build({"class": "cleric"})
	var fig := Character.build({"class": "fighter"})
	t.check(wiz["cantrips"] == ["fire_bolt", "ray_of_frost", "light"] and wiz["slots"] == [2] and wiz["prepared"].size() == 4,
		"a level-1 Wizard: 3 cantrips (Fire Bolt, Ray of Frost, Light), 2 slots, 4 prepared (%s)" % str(wiz["prepared"]))
	t.check(wiz["spellbook"].size() == 6 and wiz["prepared"].all(func(s): return s in wiz["spellbook"]), "a Wizard prepares from its six-spell book (%s)" % str(wiz["spellbook"]))
	t.check(wiz["prepared"] == ["magic_missile", "sleep", "shield", "mage_armor"], "the Wizard's default picks: Magic Missile, Sleep, Shield, Mage Armor")
	t.check(cle["cantrips"] == ["sacred_flame", "guidance", "light", "spare_the_dying"] and cle["prepared"] == ["bless", "cure_wounds", "guiding_bolt", "healing_word"] and cle["slots"] == [2],
		"a level-1 Cleric (a Thaumaturge by default: one more cantrip): Sacred Flame, Guidance, Light, Spare the Dying; Bless, Cure Wounds, Guiding Bolt, Healing Word; 2 slots")
	var prot := Character.build({"class": "cleric", "order": "protector"})
	t.check(prot["cantrips"] == ["sacred_flame", "guidance", "light"], "a Protector Cleric knows the table's three cantrips (%s)" % str(prot["cantrips"]))
	t.check(not cle.has("spellbook") and wiz.get("arcane_recovery", false) and not cle.has("arcane_recovery"), "the Cleric has no spellbook and no Arcane Recovery")
	t.check(not fig.has("slots") and not fig.has("cantrips"), "a Fighter carries no spell keys")
	t.check(Spellcasting.save_dc(wiz) == 8 + 2 + Rules.ability_modifier(int(wiz["abilities"]["int"])) and Spellcasting.attack_bonus(cle) == 2 + Rules.ability_modifier(int(cle["abilities"]["wis"])),
		"spell save DC 8 + PB + modifier, spell attack PB + modifier (SRD 5.2.1 Spells)")


static func _test_choice_and_clamping(t: Node) -> void:
	var ch := Character.choice({"class": "wizard", "cantrips": ["shocking_grasp", "light", "fire_bolt"], "spellbook": ["burning_hands", "thunderwave", "magic_missile", "shield", "sleep", "ray_of_sickness"],
		"spells": ["burning_hands", "thunderwave", "shield", "magic_missile"]})
	t.check(ch.get("cantrips", []) == ["shocking_grasp", "light", "fire_bolt"] and ch.get("spells", []).size() == 4 and ch.get("spellbook", []).size() == 6, "a hand-picked Wizard's spells are kept (%s)" % str(ch))
	t.check(Character.choice(ch) == ch, "choice() of a choice with spells is itself")
	var hero := Character.build(ch)
	t.check(hero["cantrips"] == ["fire_bolt", "shocking_grasp", "light"] and hero["prepared"] == ["burning_hands", "thunderwave", "shield", "magic_missile"]
		and "ray_of_sickness" in hero["spellbook"], "the build casts what was picked; the class's own Fire Bolt is always known (%s %s)" % [str(hero["cantrips"]), str(hero["prepared"])])
	var bad := Character.choice({"class": "cleric", "cantrips": ["fire_bolt", "guidance"], "spells": ["bless", "fireball"]})
	t.check(not bad.has("cantrips") and not bad.has("spells"), "a part with a spell the class can't learn (Fire Bolt) or can't cast yet (Fireball) is dropped (%s)" % str(bad))
	var notbook := Character.choice({"class": "wizard", "spells": ["web"]})
	t.check(not notbook.has("spells"), "a Wizard can't prepare a level 2 spell at level 1")
	var too_many := Character.choice({"class": "cleric", "spells": ["bless", "cure_wounds", "guiding_bolt", "healing_word", "inflict_wounds"]})
	t.check(too_many.get("spells", []).size() == 4, "at most the table's four prepared spells are kept")
	t.check(Character.choice({"class": "fighter", "cantrips": ["fire_bolt"]}).has("cantrips") == false, "a Fighter's choice keeps no spells")
	t.check(Character.choice({"class": "wizard", "cantrips": "fire_bolt"}).has("cantrips") == false and Character.choice({"class": "wizard", "cantrips": [3, null]}).has("cantrips") == false,
		"spell picks of the wrong shape are dropped (hellos are untrusted)")


static func _test_level_ups(t: Node) -> void:
	for cls in ["cleric", "wizard"]:
		var h := Character.build({"class": cls})
		h["xp"] = 0
		var ok := true
		var at := {}
		for lv in range(2, 6):
			var r := Character.level_up(h)
			at[lv] = [h["slots"].duplicate(), h["prepared"].size(), h["cantrips"].size(), h.get("spellbook", []).size(), r["features"]]
		ok = at[2][0] == [3] and at[3][0] == [4, 2] and at[4][0] == [4, 3] and at[5][0] == [4, 3, 2]
		t.check(ok, "%s: slots after each level-up 3; 4,2; 4,3; 4,3,2 (fresh slots come ready) (%s)" % [cls, str(at)])
		t.check(at[2][1] == 5 and at[3][1] == 6 and at[4][1] == 7 and at[5][1] == 9, "%s: prepared 5, 6, 7, 9" % cls)
		if cls == "cleric":   # a Thaumaturge knows all four of the curated Cleric cantrips from level 1
			t.check(at[3][2] == 4 and at[4][2] == 4, "%s: four cantrips (Thaumaturge), the whole curated list (%s)" % [cls, str(at)])
		else:
			t.check(at[3][2] == 3 and at[4][2] == 4, "%s: a fourth cantrip at level 4" % cls)
		t.check("2nd-level spell slots" in at[3][4] and "3rd-level spell slots" in at[5][4], "%s: the level-up line names the new slot levels (%s)" % [cls, str(at[3][4])])
		var top := Spellcasting.max_spell_level(h)
		t.check(top == 3 and h["prepared"].all(func(s): return GameData.spell(s).level <= 3), "%s: every prepared spell is of a level with slots" % cls)
		if cls == "wizard":
			t.check(at[2][3] == 7 and at[3][3] == 9 and at[5][3] == 13, "the Wizard's book grows by two a level, of levels it has slots for (7 at 2: the curated list has seven level 1 spells) (%s)" % str(at))
	# a spent slot stays spent across a level-up; the new ones come ready
	var w := Character.build({"class": "wizard"})
	w["slots"] = [0]
	Character.level_up(w)
	Character.level_up(w)
	t.check(w["slots"] == [2, 2], "a level-up adds the new slots to what is left (0 of 2 at 1: 2 of 4 and 2 of 2 at 3) (%s)" % str(w["slots"]))


# --- casting: checks -------------------------------------------------------------------------------

static func _test_refusals(t: Node) -> void:
	_arena(["wizard", "cleric"])
	var wiz := _h(0)
	var cle := _h(1)
	var m := _foe(Vector2i(10, 12))
	_turn(wiz)
	var log0 := GameState.log_seq
	_cast(wiz, "fireball", {"point": m["pos"]})
	t.check(GameState.log_seq > log0 and wiz["slots"] == [2] and "no such spell" in str(GameState.log_entries[-1]["text"]), "a spell not prepared is refused (%s)" % GameState.log_entries[-1]["text"])
	_cast(wiz, "shield", {})
	t.check(wiz["slots"] == [2] and "Reaction" in str(GameState.log_entries[-1]["text"]), "Shield can't be cast by hand: it is a Reaction")
	var far := _foe(Vector2i(39, 12))
	_ready_spell(wiz, "ray_of_sickness")
	_cast(wiz, "ray_of_sickness", {"target": far["id"]})
	t.check(wiz["has_action"] and wiz["slots"] == [2] and "out of reach" in str(GameState.log_entries[-1]["text"]), "beyond its range (60 ft) a spell is refused, nothing spent")
	var behind := _foe(Vector2i(22, 2))
	_cast(wiz, "magic_missile", {"target": behind["id"]})
	t.check(wiz["has_action"] and wiz["slots"] == [2] and "can't see" in str(GameState.log_entries[-1]["text"]), "no line of sight (a wall), no spell (%s)" % GameState.log_entries[-1]["text"])
	_cast(wiz, "magic_missile", {"target": "m9999"})
	t.check(wiz["has_action"] and wiz["slots"] == [2], "an unknown target is refused")
	_cast(wiz, "magic_missile", {"target": cle["id"]})
	t.check(wiz["has_action"] and wiz["slots"] == [2], "a spell at foes can't be aimed at a friend")
	wiz["slots"] = [0]
	_cast(wiz, "magic_missile", {"target": m["id"]})
	t.check(wiz["has_action"] and "no spell slot" in str(GameState.log_entries[-1]["text"]), "no slot left, no spell (cantrips still work)")
	_cast(wiz, "fire_bolt", {"target": m["id"]})
	t.check(not wiz["has_action"] and wiz["slots"] == [0], "a cantrip needs no slot")
	_cast(wiz, "ray_of_frost", {"target": m["id"]})
	t.check("already used their action" in str(GameState.log_entries[-1]["text"]), "one action a turn: a second action spell is refused")
	# Hold Person: Humanoids only
	_arena(["cleric"], 3)
	var c := _h(0)
	_turn(c)
	_ready_spell(c, "hold_person")
	var wolf := _foe(Vector2i(6, 12), ALWAYS_FAIL, 500, "wolf")
	wolf["type"] = "beast"
	_cast(c, "hold_person", {"target": wolf["id"]})
	t.check(c["has_action"] and c["slots"] == [4, 2] and "Humanoid" in str(GameState.log_entries[-1]["text"]), "Hold Person refuses a Beast")
	# Prayer of Healing takes 10 minutes: not in a fight
	_ready_spell(c, "prayer_of_healing")
	_cast(c, "prayer_of_healing", {"target": c["id"]})
	t.check(c["slots"] == [4, 2] and "10 minutes" in str(GameState.log_entries[-1]["text"]), "Prayer of Healing can't be cast in a fight")
	# Mage Armor: only on someone wearing no armor
	_arena(["wizard", "fighter"])
	var w2 := _h(0)
	GameState.players[_h(1)["id"]]["pos"] = w2["pos"] + Vector2i(1, 0)
	_cast(w2, "mage_armor", {"target": _h(1)["id"]})
	t.check(w2["slots"] == [2] and "no armor" in str(GameState.log_entries[-1]["text"]), "Mage Armor refuses a Fighter in Chain Mail")


static func _test_ownership_and_turns(t: Node) -> void:
	_arena(["wizard", "cleric"])
	var wiz := _h(0)
	var cle := _h(1)
	var m := _foe(Vector2i(10, 12))
	_turn(wiz)
	cle["owner"] = 2
	var seq := GameState.event_seq
	GameState.handle_intent(2, {"type": "cast", "actor": wiz["id"], "spell": "magic_missile", "target": m["id"]})
	t.check(_since("spell_cast", seq).is_empty() and wiz["slots"] == [2], "a peer can't cast with another player's hero")
	GameState.handle_intent(2, {"type": "cast", "actor": cle["id"], "spell": "guiding_bolt", "target": m["id"]})
	t.check(_since("spell_cast", seq).is_empty() and cle["slots"] == [2] and "isn't" in str(GameState.log_entries[-1]["text"]), "not your turn: no spell")
	GameState.handle_intent(1, {"type": "cast", "actor": wiz["id"], "spell": "magic_missile", "target": m["id"], "targets": "nonsense", "level": "x"})
	t.check(_since("spell_cast", seq).size() == 1 and wiz["slots"] == [1], "junk fields in a cast fall back (targets ignored, level the lowest slot)")
	# outside a fight a spell costs no action, and a hostile one opens the fight
	_arena(["wizard"])
	var w := _h(0)
	var sleeper := CombatTests._creature("goblin", Vector2i(8, 12), false, 50)
	GameState.monsters[sleeper]["ac"] = 0
	_cast(w, "fire_bolt", {"target": sleeper})
	t.check(GameState.mode == "combat" and GameState.monsters.has(sleeper) and GameState.monsters[sleeper]["awake"], "a spell at a sleeping creature wakes it and starts the fight")


static func _test_slots_and_upcasting(t: Node) -> void:
	_arena(["cleric", "fighter"], 3)
	var c := _h(0)
	var f := _h(1)
	f["pos"] = c["pos"] + Vector2i(1, 0)
	f["hp"] = 1
	f["max_hp"] = 200
	_turn(c)
	_cast(c, "cure_wounds", {"target": f["id"], "level": 2})
	var ev := CombatTests._last("healed")
	var span := _range("4d8+%d" % Spellcasting.modifier(c))
	t.check(c["slots"] == [4, 1] and int(ev["rolled"]) >= span.x and int(ev["rolled"]) <= span.y and str(ev["dice"]) == "4d8%+d" % Spellcasting.modifier(c),
		"Cure Wounds with a level-2 slot heals 4d8 + Wisdom and spends that slot (%s)" % str(ev))
	_turn(c)
	_cast(c, "cure_wounds", {"target": f["id"]})
	t.check(c["slots"] == [3, 1], "with no level given, the lowest slot that fits is spent")
	_cast(c, "healing_word", {"target": f["id"]})
	t.check(c["slots"] == [3, 1] and "one a turn" in str(GameState.log_entries[-1]["text"]), "one spell slot a turn: a Bonus Action spell after a levelled spell is refused (SRD 5.2.1)")
	_turn(c)
	_cast(c, "sacred_flame", {"target": _foe(Vector2i(8, 12))["id"]})
	_cast(c, "healing_word", {"target": f["id"]})
	t.check(c["slots"] == [2, 1], "a cantrip and a Bonus Action spell with a slot in one turn are fine")
	_turn(c)
	_cast(c, "bless", {"targets": [c["id"], f["id"]], "level": 3})
	t.check(c["slots"] == [2, 1] and "no 3rd-level slot" in str(GameState.log_entries[-1]["text"]), "a slot level the hero doesn't have is refused")
	_cast(c, "bless", {"targets": [c["id"], f["id"]], "level": 2})
	t.check(c["slots"] == [2, 0], "a level-1 spell can take a level-2 slot")


# --- each spell ------------------------------------------------------------------------------------

static func _test_cantrips(t: Node) -> void:
	_arena(["wizard", "cleric", "fighter"])
	var wiz := _h(0)
	var cle := _h(1)
	var fig := _h(2)
	_ready_spell(wiz, "shocking_grasp")
	var m := _foe(Vector2i(8, 12), ALWAYS_FAIL, 500, "goblin", 0)
	_turn(wiz)
	var seq := GameState.event_seq
	_cast(wiz, "ray_of_frost", {"target": m["id"]})
	var shot: Dictionary = _since("ranged_attack", seq)[0]
	t.check(shot["with"] == "ray_of_frost" and shot["spell"] and (not shot["hit"] or (int(shot["damage"]) >= 1 and int(shot["damage"]) <= 8)), "Ray of Frost: a ranged spell attack, 1d8 cold (%s)" % str(shot))
	if shot["hit"]:
		t.check(Spellcasting.monster_steps(GameState, m) == int(m["speed"]) - 2, "Ray of Frost takes 10 ft (2 squares) of its Speed")
		Resolve.start_hero_turn(GameState, wiz)
		t.check(Spellcasting.monster_steps(GameState, m) == int(m["speed"]), "... until the start of the caster's next turn")
	# Shocking Grasp: a melee spell attack (no Disadvantage with the foe beside you), no reactions
	var adj := _foe(Vector2i(2, 11), ALWAYS_FAIL, 500, "goblin", 0)
	_turn(wiz)
	seq = GameState.event_seq
	_cast(wiz, "shocking_grasp", {"target": adj["id"]})
	shot = _since("ranged_attack", seq)[0]
	t.check(shot.get("melee", false) and int(shot["mode"]) >= 0, "Shocking Grasp is a melee spell attack: a foe beside the caster gives no Disadvantage")
	if shot["hit"]:
		t.check(not adj["has_reaction"], "Shocking Grasp: no opportunity attacks until its turn")
	_turn(wiz)
	_cast(wiz, "shocking_grasp", {"target": m["id"]})
	t.check(wiz["has_action"] and "out of reach" in str(GameState.log_entries[-1]["text"]), "Shocking Grasp needs touch")
	# Light: on the caster, 40 ft of light; cast again it moves; a short rest (an hour) ends it
	_turn(wiz)
	_cast(wiz, "light", {})
	t.check(Spellcasting.light_feet(wiz) == 40 and Spellcasting.effects_of(wiz).filter(func(e): return e["kind"] == "light").size() == 1, "Light: 20 ft bright + 20 dim on the caster")
	_turn(wiz)
	_cast(wiz, "light", {})
	t.check(Spellcasting.effects_of(wiz).filter(func(e): return e["kind"] == "light").size() == 1, "cast again, Light doesn't stack")
	Spellcasting.end_all(GameState, wiz, 600)
	t.check(Spellcasting.light_feet(wiz) == 0, "an hour (a short rest) ends Light")
	# Guidance: +1d4 to checks with the chosen skill only
	_turn(cle)
	fig["pos"] = cle["pos"] + Vector2i(1, 0)
	_cast(cle, "guidance", {"target": fig["id"], "skill": "athletics"})
	var tst := Resolve.check_test(GameState, fig, "str", "athletics", 10)
	var other := Resolve.check_test(GameState, fig, "wis", "perception", 10)
	t.check(tst["bonus_dice"] == ["1d4"] and other["bonus_dice"].is_empty() and cle["concentration"]["spell"] == "guidance", "Guidance: +1d4 to Athletics checks only, with Concentration")
	# Spare the Dying: 15 ft, a dying hero becomes Stable
	fig["hp"] = 0
	fig["stable"] = false
	fig["death_successes"] = 0
	fig["death_failures"] = 0
	fig["pos"] = cle["pos"] + Vector2i(4, 0)
	_ready_spell(cle, "spare_the_dying")
	_turn(cle)
	_cast(cle, "spare_the_dying", {"target": fig["id"]})
	t.check(not fig["stable"] and cle["has_action"], "Spare the Dying reaches 15 ft only")
	fig["pos"] = cle["pos"] + Vector2i(3, 0)
	_cast(cle, "spare_the_dying", {"target": fig["id"]})
	t.check(fig["stable"] and not cle["has_action"], "Spare the Dying: the dying ally becomes Stable")
	_turn(cle)
	_cast(cle, "spare_the_dying", {"target": wiz["id"]})
	t.check(cle["has_action"] and "dying" in str(GameState.log_entries[-1]["text"]), "Spare the Dying needs someone at 0 HP")


static func _test_cleric_level_1(t: Node) -> void:
	_arena(["cleric", "fighter", "rogue", "wizard"])
	var c := _h(0)
	for i in range(1, 4):
		_h(i)["pos"] = c["pos"] + Vector2i(i, -1)
	var m := _foe(Vector2i(10, 12), ALWAYS_FAIL, 500, "goblin", 0)
	_turn(c)
	# Bless: three creatures, +1d4 to attack rolls and saves (death saves too), Concentration
	_cast(c, "bless", {"targets": [_h(1)["id"], _h(2)["id"], _h(3)["id"], c["id"]]})
	var blessed := [0, 1, 2, 3].filter(func(i): return not Spellcasting.effect_of(_h(i), "bless").is_empty())
	t.check(blessed == [1, 2, 3], "Bless: up to three creatures (%s)" % str(blessed))
	var at := Resolve.attack_test(GameState, _h(1), m, "melee")
	var sv := Resolve.save_test(GameState, _h(2), "dex", 12)
	var ds := Resolve.d20_test(GameState, {"test": "death_save", "roller": _h(3), "target": {}, "preview": false})
	t.check(at["bonus_dice"] == ["1d4"] and sv["bonus_dice"] == ["1d4"] and ds["bonus_dice"] == ["1d4"] and Resolve.check_test(GameState, _h(1), "str", "athletics", 10)["bonus_dice"].is_empty(),
		"Bless adds 1d4 to attack rolls and saving throws (death saves are saves), not to checks")
	t.check(c["concentration"]["spell"] == "bless" and c["concentration"]["targets"].size() == 3 and int(c["concentration"]["rounds"]) == 10, "Bless holds Concentration for up to a minute (10 rounds)")
	# upcast: one more creature per slot level above 1
	_arena(["cleric", "fighter", "rogue", "wizard"], 3)
	c = _h(0)
	for i in range(1, 4):
		_h(i)["pos"] = c["pos"] + Vector2i(i, -1)
	_turn(c)
	_cast(c, "bless", {"targets": [c["id"], _h(1)["id"], _h(2)["id"], _h(3)["id"]], "level": 2})
	t.check([0, 1, 2, 3].all(func(i): return not Spellcasting.effect_of(_h(i), "bless").is_empty()), "Bless with a level-2 slot: four creatures")
	# Cure Wounds: touch, 2d8 + Wisdom; it brings a dying ally back
	_arena(["cleric", "fighter"])
	c = _h(0)
	var f := _h(1)
	f["pos"] = c["pos"] + Vector2i(2, 0)
	f["hp"] = 1
	_turn(c)
	_cast(c, "cure_wounds", {"target": f["id"]})
	t.check(c["slots"] == [2] and "out of reach" in str(GameState.log_entries[-1]["text"]), "Cure Wounds is a touch: 10 ft is too far")
	f["pos"] = c["pos"] + Vector2i(1, 1)
	f["hp"] = 0
	_cast(c, "cure_wounds", {"target": f["id"]})
	var ev := CombatTests._last("healed")
	var span := _range("2d8%+d" % Spellcasting.modifier(c))
	t.check(int(f["hp"]) > 0 and int(ev["rolled"]) >= span.x and int(ev["rolled"]) <= span.y and ev["item_id"] == "cure_wounds", "Cure Wounds: 2d8 + Wisdom, a dying hero is back up (%s)" % str(ev))
	# Healing Word: a Bonus Action, 60 ft, 2d4 + Wisdom
	f["pos"] = c["pos"] + Vector2i(7, -1)   # in sight (the arena has no rooms: 8 squares, SRD 5.2.1 range 60 ft)
	f["hp"] = 1
	_turn(c)
	_cast(c, "healing_word", {"target": f["id"]})
	ev = CombatTests._last("healed")
	span = _range("2d4%+d" % Spellcasting.modifier(c))
	t.check(c["has_action"] and not c["has_bonus_action"] and int(ev["rolled"]) >= span.x and int(ev["rolled"]) <= span.y, "Healing Word: a Bonus Action at 35 ft, 2d4 + Wisdom")
	# Guiding Bolt: 4d6 radiant; the next attack roll against the target has Advantage
	_arena(["cleric", "fighter"])
	c = _h(0)
	var g := _foe(Vector2i(10, 12), ALWAYS_FAIL, 500, "goblin", 0)
	_turn(c)
	var seq := GameState.event_seq
	for i in 6:
		_cast(c, "guiding_bolt", {"target": g["id"]})
		if not _since("ranged_attack", seq).is_empty() and _since("ranged_attack", seq)[-1]["hit"]:
			break
		_turn(c)
		_ready_spell(c, "guiding_bolt")
	var bolt: Dictionary = _since("ranged_attack", seq)[-1]
	t.check(bolt["hit"] and int(bolt["damage"]) >= 4 and int(bolt["damage"]) <= (48 if bolt["crit"] else 24), "Guiding Bolt: 4d6 radiant on a hit (%s)" % str(bolt))
	var adv := Resolve.attack_test(GameState, _h(1), g, "melee")
	t.check("Guiding Bolt" in adv["advantage"], "the next attack roll against it has Advantage")
	Resolve.start_hero_turn(GameState, _h(1))
	GameState.handle_intent(1, {"type": "move", "actor": _h(1)["id"], "dir": Vector2i.ZERO})
	Resolve.after_attack(GameState, _h(1), g, "melee", {"hit": false, "crit": false}, 0, "x")
	t.check(Spellcasting.effect_of(g, "guiding_bolt").is_empty(), "... and only that one: an attack roll uses it up")
	# the mark lasts to the end of the caster's next turn, not this one
	_turn(c)
	_ready_spell(c, "guiding_bolt")
	seq = GameState.event_seq
	for i in 6:
		_cast(c, "guiding_bolt", {"target": g["id"]})
		if not _since("ranged_attack", seq).is_empty() and _since("ranged_attack", seq)[-1]["hit"]:
			break
		_turn(c)
		_ready_spell(c, "guiding_bolt")
	Resolve.turn_end(GameState, c["id"], c)
	t.check(not Spellcasting.effect_of(g, "guiding_bolt").is_empty(), "Guiding Bolt's mark outlasts the end of the turn it was cast in")
	Resolve.turn_end(GameState, c["id"], c)
	t.check(Spellcasting.effect_of(g, "guiding_bolt").is_empty(), "... and ends at the end of the caster's next turn")
	# upcast damage
	t.check(Spellcasting._damage_dice(c, GameData.spell("guiding_bolt"), 2) == "5d6" and Spellcasting._damage_dice(c, GameData.spell("inflict_wounds"), 3) == "4d10",
		"Guiding Bolt at level 2: 5d6; Inflict Wounds at 3: 4d10")
	# Shield of Faith: +2 AC, a Bonus Action, Concentration
	_turn(c)
	_h(1)["pos"] = c["pos"] + Vector2i(3, 0)
	_ready_spell(c, "shield_of_faith")
	var before := int(Resolve.attack_test(GameState, g, _h(1), "melee")["ac_plus"])
	_cast(c, "shield_of_faith", {"target": _h(1)["id"]})
	var after := int(Resolve.attack_test(GameState, g, _h(1), "melee")["ac_plus"])
	t.check(after - before == 2 and not c["has_bonus_action"] and c["concentration"]["spell"] == "shield_of_faith", "Shield of Faith: +2 AC to attacks on its target, a Bonus Action, Concentration (%d -> %d; %s)" % [before, after, GameState.log_entries[-1]["text"]])
	# Inflict Wounds: Con save, 2d10 necrotic, half on a success
	_arena(["cleric"])
	c = _h(0)
	var saver := _foe(Vector2i(3, 12), ALWAYS_SAVE, 500, "goblin")
	_turn(c)
	_ready_spell(c, "inflict_wounds")
	_cast(c, "inflict_wounds", {"target": saver["id"]})
	var s: Dictionary = CombatTests._last("save")
	t.check(s["success"] and s["ability"] == "con" and int(s["damage"]) >= 1 and int(s["damage"]) <= 10 and s["with"] == "inflict_wounds",
		"Inflict Wounds: a Constitution save; a success still takes half of 2d10 (%s)" % str(s))


static func _test_cleric_level_2(t: Node) -> void:
	_arena(["cleric", "fighter", "wizard"], 3)
	var c := _h(0)
	var f := _h(1)
	var w := _h(2)
	f["pos"] = c["pos"] + Vector2i(1, -1)
	w["pos"] = c["pos"] + Vector2i(2, -1)
	_ready_spell(c, "aid")
	var before := [int(f["max_hp"]), int(f["hp"]), int(w["max_hp"])]
	_cast(c, "aid", {"targets": [f["id"], w["id"]], "level": 2})
	t.check(int(f["max_hp"]) == before[0] + 5 and int(f["hp"]) == before[1] + 5 and int(w["max_hp"]) == before[2] + 5, "Aid: +5 HP maximum and current, up to three")
	_ready_spell(c, "aid")
	_arena(["cleric", "fighter"], 5)
	c = _h(0)
	f = _h(1)
	f["pos"] = c["pos"] + Vector2i(1, -1)
	_ready_spell(c, "aid")
	var mx := int(f["max_hp"])
	_cast(c, "aid", {"target": f["id"], "level": 3})
	t.check(int(f["max_hp"]) == mx + 10, "Aid with a level-3 slot: +10")
	_cast(c, "aid", {"target": f["id"], "level": 2})
	t.check(int(f["max_hp"]) == mx + 10, "a weaker Aid doesn't replace a stronger one (Combining Spell Effects)")
	Spellcasting.end_all(GameState, f, 4800)
	t.check(int(f["max_hp"]) == mx and int(f["hp"]) <= mx, "Aid's eight hours end with a long rest; the HP maximum comes back down")
	# Hold Person: Wisdom save or Paralyzed; repeats the save at the end of its turns
	_arena(["cleric", "fighter"], 3)
	c = _h(0)
	_ready_spell(c, "hold_person")
	var bandit := _foe(Vector2i(8, 12), ALWAYS_FAIL, 500, "bandit")
	_turn(c)
	_cast(c, "hold_person", {"target": bandit["id"]})
	t.check(Conditions.has(bandit, "paralyzed") and c["concentration"]["spell"] == "hold_person", "Hold Person: a failed Wisdom save, Paralyzed")
	Resolve.turn_end(GameState, bandit["id"], bandit)
	t.check(Conditions.has(bandit, "paralyzed"), "... still held after failing again at the end of its turn")
	bandit["saves"] = ALWAYS_SAVE.duplicate()
	Resolve.turn_end(GameState, bandit["id"], bandit)
	t.check(not Conditions.has(bandit, "paralyzed") and c["concentration"].is_empty(), "a success at the end of its turn frees it, and the spell (no target left) ends")
	var two := _foe(Vector2i(9, 12), ALWAYS_FAIL, 500, "bandit")
	var three := _foe(Vector2i(10, 12), ALWAYS_FAIL, 500, "cultist")
	_arena(["cleric"], 5)
	c = _h(0)
	two = _foe(Vector2i(9, 12), ALWAYS_FAIL, 500, "bandit")
	three = _foe(Vector2i(10, 12), ALWAYS_FAIL, 500, "cultist")
	_ready_spell(c, "hold_person")
	_turn(c)
	_cast(c, "hold_person", {"targets": [two["id"], three["id"]], "level": 3})
	t.check(Conditions.has(two, "paralyzed") and Conditions.has(three, "paralyzed"), "Hold Person with a level-3 slot: two Humanoids")
	Spellcasting.end_concentration(GameState, c, "test")
	t.check(not Conditions.has(two, "paralyzed") and not Conditions.has(three, "paralyzed"), "Concentration ends: both are free")
	# Lesser Restoration: ends Poisoned (a Bonus Action, touch)
	_arena(["cleric", "fighter"], 3)
	c = _h(0)
	f = _h(1)
	f["pos"] = c["pos"] + Vector2i(1, 0)
	Conditions.apply(GameState, f, "poisoned", {"id": "m1", "name": "a test"}, {"until": "permanent"})
	_ready_spell(c, "lesser_restoration")
	_turn(c)
	_cast(c, "lesser_restoration", {"target": f["id"]})
	t.check(not Conditions.has(f, "poisoned") and not c["has_bonus_action"], "Lesser Restoration ends Poisoned")
	# Prayer of Healing: out of a fight, up to five, 2d8 each, once per long rest
	GameState.mode = "explore"
	GameState.initiative.clear()
	f["hp"] = 1
	c["hp"] = 1
	_ready_spell(c, "prayer_of_healing")
	_cast(c, "prayer_of_healing", {"targets": [c["id"], f["id"]]})
	t.check(int(f["hp"]) >= 3 and int(c["hp"]) >= 3 and f.get("prayer_healed", false) and c["slots"] == [4, 1], "Prayer of Healing: 2d8 each (no modifier), a level-2 slot")
	_cast(c, "prayer_of_healing", {"targets": [f["id"]]})
	t.check(c["slots"] == [4, 1] and "since their last long rest" in str(GameState.log_entries[-1]["text"]), "... not again before a long rest")
	# Spiritual Weapon: a Bonus Action, 1d8 + Wisdom force; later turns move it and strike, no slot
	_arena(["cleric"], 3)
	c = _h(0)
	_ready_spell(c, "spiritual_weapon")
	var a := _foe(Vector2i(6, 12), ALWAYS_FAIL, 500, "goblin", 0)
	var b := _foe(Vector2i(6, 8), ALWAYS_FAIL, 500, "goblin", 0)
	_turn(c)
	var seq := GameState.event_seq
	_cast(c, "spiritual_weapon", {"target": a["id"]})
	var swing: Array = _since("ranged_attack", seq)
	var mod := Spellcasting.modifier(c)
	t.check(swing.size() == 1 and swing[0]["melee"] and not c["has_bonus_action"] and c["has_action"] and c["slots"] == [4, 1]
		and (not swing[0]["hit"] or int(swing[0]["damage"]) >= 1 + mod), "Spiritual Weapon: a Bonus Action, a melee spell attack for 1d8 + Wisdom force, a level-2 slot")
	t.check(Rules.squares_between(c["concentration"]["weapon"], a["pos"]) == 1, "the force stands within 5 ft of its target")
	_turn(c)
	seq = GameState.event_seq
	_cast(c, "spiritual_weapon", {"target": b["id"]})
	t.check(_since("ranged_attack", seq).size() == 1 and c["slots"] == [4, 1] and Rules.squares_between(c["concentration"]["weapon"], b["pos"]) == 1,
		"next turn it moves 20 ft to another foe and strikes, with no slot")
	c["concentration"]["weapon"] = FAR + Vector2i(30, 2)   # the force is far off now
	_turn(c)
	_cast(c, "spiritual_weapon", {"target": a["id"]})
	t.check(c["has_bonus_action"], "... but no farther than 20 ft from where it was (%s)" % GameState.log_entries[-1]["text"])


static func _test_cleric_level_3(t: Node) -> void:
	_arena(["cleric", "fighter"], 5)
	var c := _h(0)
	var f := _h(1)
	f["pos"] = c["pos"] + Vector2i(1, 0)
	_ready_spell(c, "spirit_guardians")
	var near := _foe(Vector2i(2, 9), ALWAYS_FAIL, 500)
	var out := _foe(Vector2i(2, 5), ALWAYS_FAIL, 500)
	_turn(c)
	var seq := GameState.event_seq
	_cast(c, "spirit_guardians", {})
	var saves: Array = _since("save", seq)
	t.check(saves.size() == 1 and saves[0]["actor"] == near["id"] and int(saves[0]["damage"]) >= 3 and int(saves[0]["damage"]) <= 24,
		"Spirit Guardians: a foe within 15 ft saves (Wisdom) against 3d8 radiant; heroes and foes farther away don't (%s)" % str(saves))
	t.check(Spellcasting.monster_steps(GameState, near) == int(int(near["speed"]) / 2) and Spellcasting.monster_steps(GameState, out) == int(out["speed"]), "its Speed is halved in the Emanation")
	seq = GameState.event_seq
	Resolve.turn_end(GameState, near["id"], near)
	t.check(_since("save", seq).size() == 1, "a foe that ends its turn in the Emanation saves again")
	# Mass Healing Word: up to six, 2d4 + Wisdom, a Bonus Action
	f["hp"] = 1
	c["hp"] = 1
	_ready_spell(c, "mass_healing_word")
	_turn(c)
	_cast(c, "mass_healing_word", {"targets": [c["id"], f["id"]]})
	t.check(int(f["hp"]) >= 3 and int(c["hp"]) >= 3 and c["slots"] == [4, 3, 1] and not c["has_bonus_action"], "Mass Healing Word: 2d4 + Wisdom to each, a level-3 slot")
	# Revivify: a hero who died within the last minute (10 rounds) is back with 1 HP
	_ready_spell(c, "revivify")
	f["hp"] = 0
	f["dead"] = true
	f.erase("death_round")
	_turn(c)
	Resolve.turn_start(GameState, c["id"], c)
	_cast(c, "revivify", {"target": f["id"]})
	t.check(not f["dead"] and int(f["hp"]) == 1, "Revivify: a hero dead this fight is back with 1 HP")
	f["hp"] = 0
	f["dead"] = true
	f.erase("death_round")
	Resolve.turn_start(GameState, c["id"], c)
	GameState.round_num += 11
	Resolve.turn_start(GameState, c["id"], c)
	_turn(c)
	GameState.round_num = 20
	_ready_spell(c, "revivify")
	_cast(c, "revivify", {"target": f["id"]})
	t.check(f["dead"] and "within the last minute" in str(GameState.log_entries[-1]["text"]), "... not after more than a minute")


static func _test_wizard_level_1(t: Node) -> void:
	_arena(["wizard", "fighter"])
	var w := _h(0)
	var f := _h(1)
	var a := _foe(Vector2i(8, 12), ALWAYS_FAIL, 500)
	var b := _foe(Vector2i(7, 11), ALWAYS_FAIL, 500)
	_turn(w)
	var seq := GameState.event_seq
	_cast(w, "magic_missile", {"targets": [a["id"], b["id"]]})
	var darts: Array = _since("spell_hit", seq)
	t.check(darts.size() == 3 and darts.all(func(d): return int(d["damage"]) >= 2 and int(d["damage"]) <= 5) and darts.filter(func(d): return d["target"] == a["id"]).size() == 2,
		"Magic Missile: three darts that always hit, 1d4 + 1 force each, the last given target takes the rest (%s)" % str(darts))
	_turn(w)
	w["slots"] = [2]
	_arena(["wizard"], 3)
	w = _h(0)
	a = _foe(Vector2i(10, 12), ALWAYS_FAIL, 500)
	_turn(w)
	seq = GameState.event_seq
	_cast(w, "magic_missile", {"target": a["id"], "level": 2})
	t.check(_since("spell_hit", seq).size() == 4, "Magic Missile with a level-2 slot: four darts")
	# Sleep: Wisdom save or Incapacitated; failing again at the end of its turn, Unconscious; damage wakes it
	_arena(["wizard", "fighter"])
	w = _h(0)
	f = _h(1)
	var s1 := _foe(Vector2i(10, 12), ALWAYS_FAIL, 500)
	var s2 := _foe(Vector2i(11, 12), ALWAYS_FAIL, 500)
	var undead := _foe(Vector2i(10, 11), ALWAYS_FAIL, 500, "zombie")
	undead["condition_immunities"] = ["exhaustion", "poisoned"]
	f["pos"] = FAR + Vector2i(11, 11)
	_turn(w)
	_cast(w, "sleep", {"point": FAR + Vector2i(10, 12)})
	t.check(Conditions.has(s1, "incapacitated") and Conditions.has(s2, "incapacitated") and not Conditions.has(undead, "incapacitated") and not Conditions.has(f, "incapacitated"),
		"Sleep: foes in the 5-ft Sphere are Incapacitated; an ally there isn't (of your choice); one immune to Exhaustion never sleeps")
	Resolve.turn_end(GameState, s1["id"], s1)
	t.check(Conditions.has(s1, "unconscious"), "a second failed save: Unconscious")
	Resolve.take_damage(GameState, s1, 1, "slashing", f)
	t.check(not Conditions.has(s1, "unconscious") and not Conditions.has(s1, "incapacitated"), "damage ends the spell on it")
	# Burning Hands: a 15-ft Cone, Dexterity, 3d6 fire rolled once for all, half on a success; allies too
	_arena(["wizard", "fighter"])
	w = _h(0)
	f = _h(1)
	var origin: Vector2i = w["pos"]
	var c1 := _foe(Vector2i(3, 12) + Vector2i(0, 0), ALWAYS_FAIL, 500)
	var c2 := _foe(Vector2i(5, 12), ALWAYS_SAVE, 500)
	f["pos"] = origin + Vector2i(2, 1)
	_ready_spell(w, "burning_hands")
	_turn(w)
	seq = GameState.event_seq
	_cast(w, "burning_hands", {"point": origin + Vector2i(1, 0)})
	var saves: Array = _since("save", seq)
	var by := {}
	for s in saves:
		by[s["actor"]] = s
	t.check(by.has(c1["id"]) and by.has(c2["id"]) and by.has(f["id"]), "Burning Hands catches everyone in its Cone, the Fighter too (%s)" % str(by.keys()))
	if by.has(c1["id"]) and by.has(c2["id"]):
		t.check(int(by[c1["id"]]["damage"]) >= 3 and int(by[c1["id"]]["damage"]) <= 18 and int(by[c2["id"]]["damage"]) == int(by[c1["id"]]["damage"]) / 2,
			"3d6 fire rolled once for all: the one that saved takes half (%d, %d)" % [by[c1["id"]]["damage"], by[c2["id"]]["damage"]])
	# Thunderwave: a 15-ft Cube from you, Con save, 2d8 thunder and a 10-ft push on a failure
	_arena(["wizard"])
	w = _h(0)
	var t1 := _foe(Vector2i(3, 12), ALWAYS_FAIL, 500)
	var t2 := _foe(Vector2i(3, 11), ALWAYS_SAVE, 500)
	var p1: Vector2i = t1["pos"]
	var p2: Vector2i = t2["pos"]
	_ready_spell(w, "thunderwave")
	_turn(w)
	_cast(w, "thunderwave", {"point": w["pos"] + Vector2i(1, 0)})
	t.check(t1["pos"] == p1 + Vector2i(2, 0) and t2["pos"] == p2 and GameState.monster_at(t1["pos"]) == t1["id"], "Thunderwave: a failed save is pushed 10 ft away; a success isn't (%s)" % str(t1["pos"] - p1))
	# Mage Armor: base AC 13 + Dex for eight hours
	_arena(["wizard"])
	w = _h(0)
	var ac := int(w["ac"])
	_cast(w, "mage_armor", {})
	t.check(int(w["ac"]) == ac + 3, "Mage Armor: AC 13 + Dex instead of 10 + Dex (%d -> %d)" % [ac, w["ac"]])
	Spellcasting.end_all(GameState, w, 4800)
	t.check(int(w["ac"]) == ac, "it ends with a long rest")
	# Ray of Sickness: 2d8 poison and Poisoned until the end of the caster's next turn
	_arena(["wizard"])
	w = _h(0)
	_ready_spell(w, "ray_of_sickness")
	var r := _foe(Vector2i(8, 12), ALWAYS_FAIL, 500, "goblin", 0)
	_turn(w)
	seq = GameState.event_seq
	for i in 6:
		_cast(w, "ray_of_sickness", {"target": r["id"]})
		if _since("ranged_attack", seq)[-1]["hit"]:
			break
		_turn(w)
		_ready_spell(w, "ray_of_sickness")
	var ray: Dictionary = _since("ranged_attack", seq)[-1]
	t.check(ray["hit"] and Conditions.has(r, "poisoned"), "Ray of Sickness: a hit leaves it Poisoned")
	Resolve.turn_end(GameState, w["id"], w)
	t.check(Conditions.has(r, "poisoned"), "... through the end of this turn")
	Resolve.turn_end(GameState, w["id"], w)
	t.check(not Conditions.has(r, "poisoned"), "... until the end of the caster's next turn")


static func _test_shield(t: Node) -> void:
	_arena(["wizard"])
	var w := _h(0)
	var g := _foe(Vector2i(2, 11), ALWAYS_FAIL, 500, "goblin")
	g["attack_bonus"] = 0
	var ac := int(w["ac"])
	var cast := 0
	var blocked := 0
	for i in 60:
		w["slots"] = [2]
		w["has_reaction"] = true
		for e in Spellcasting.effects_of(w).duplicate():
			Spellcasting.end_effect(GameState, w, e)
		w["hp"] = int(w["max_hp"])
		var seq := GameState.event_seq
		Resolve.monster_melee(GameState, g, w)
		var att: Dictionary = _since("attack", seq)[0]
		var shield := _since("spell_cast", seq)
		if not shield.is_empty():
			cast += 1
			if not att["hit"]:
				blocked += 1
			t.check(int(att["ac"]) == ac + 5 and w["slots"] == [1] and not w["has_reaction"], "Shield: +5 AC against the attack that would hit, a slot and the Reaction spent")
			t.check(int(att["natural"]) + 0 < ac + 5 and int(att["natural"]) >= ac, "Shield only goes up when +5 turns the hit into a miss (rolled %d vs AC %d)" % [att["natural"], ac])
			break
	t.check(cast == 1 and blocked == 1, "a goblin's hit bounces off a Shield")
	t.check(int(Resolve.attack_test(GameState, g, w, "melee")["ac_plus"]) == 5, "Shield lasts: +5 AC against later attacks")
	Resolve.start_hero_turn(GameState, w)
	t.check(int(Resolve.attack_test(GameState, g, w, "melee")["ac_plus"]) == 0, "... until the start of the Wizard's next turn")
	GameState.handle_intent(1, {"type": "spell_options", "actor": w["id"], "auto_shield": false})
	w["slots"] = [2]
	var any := false
	for i in 40:
		var seq := GameState.event_seq
		w["hp"] = int(w["max_hp"])
		Resolve.monster_melee(GameState, g, w)
		any = any or not _since("spell_cast", seq).is_empty()
	t.check(not any and w["slots"] == [2], "with Shield turned off, it is never cast")


static func _test_wizard_level_2(t: Node) -> void:
	_arena(["wizard"], 3)
	var w := _h(0)
	_ready_spell(w, "misty_step")
	var g := _foe(Vector2i(2, 11), ALWAYS_FAIL, 500)
	_turn(w)
	var from: Vector2i = w["pos"]
	var seq := GameState.event_seq
	_cast(w, "misty_step", {"point": from + Vector2i(5, -3)})
	t.check(w["pos"] == from + Vector2i(5, -3) and _since("opportunity_attack", seq).is_empty() and not w["has_bonus_action"] and w["slots"] == [4, 1],
		"Misty Step: 30 ft in a Bonus Action, no opportunity attack")
	_turn(w)
	_cast(w, "misty_step", {"point": w["pos"] + Vector2i(7, 0)})
	t.check(w["has_bonus_action"], "... no farther than 30 ft")
	_cast(w, "misty_step", {"point": g["pos"]})
	t.check(w["has_bonus_action"], "... only to an empty square")
	# Scorching Ray: three ranged spell attacks, 2d6 fire each; one more at level 3
	_turn(w)
	_ready_spell(w, "scorching_ray")
	seq = GameState.event_seq
	_cast(w, "scorching_ray", {"target": g["id"]})
	var rays: Array = _since("ranged_attack", seq)
	t.check(rays.size() == 3 and rays.all(func(r): return r["with"] == "scorching_ray" and (not r["hit"] or (int(r["damage"]) >= 2 and int(r["damage"]) <= 24))), "Scorching Ray: three attack rolls, 2d6 fire on each hit")
	_arena(["wizard"], 5)
	w = _h(0)
	_ready_spell(w, "scorching_ray")
	g = _foe(Vector2i(8, 12), ALWAYS_FAIL, 500)
	_turn(w)
	seq = GameState.event_seq
	_cast(w, "scorching_ray", {"target": g["id"], "level": 3})
	t.check(_since("ranged_attack", seq).size() == 4, "Scorching Ray with a level-3 slot: four rays")
	# Web: a 20-ft Cube, Dexterity save or Restrained, again at the start of a turn there; break free
	_arena(["wizard"], 3)
	w = _h(0)
	_ready_spell(w, "web")
	var in1 := _foe(Vector2i(10, 12), ALWAYS_FAIL, 500)
	var in2 := _foe(Vector2i(11, 11), ALWAYS_SAVE, 500)
	_turn(w)
	_cast(w, "web", {"point": FAR + Vector2i(10, 12)})
	t.check(Conditions.has(in1, "restrained") and not Conditions.has(in2, "restrained") and w["concentration"]["cells"].size() == 16, "Web: a 20-ft Cube (16 squares); a failed Dexterity save, Restrained")
	t.check(Spellcasting.monster_steps(GameState, in1) == 0, "a Restrained creature can't move")
	in2["saves"] = ALWAYS_FAIL.duplicate()
	var ctx := {"actor": in2["id"], "creature": in2, "hero": false, "acting": true, "skip": ""}
	Spellcasting._web_turn_start(GameState, ctx)
	t.check(Conditions.has(in2, "restrained"), "a creature starting its turn in the webs saves again")
	in1["str"] = 60
	ctx = {"actor": in1["id"], "creature": in1, "hero": false, "acting": true, "skip": ""}
	Spellcasting._web_turn_start(GameState, ctx)
	t.check(not Conditions.has(in1, "restrained") and ctx["skip"] != "", "with no hero in reach it spends its turn tearing free (Strength (Athletics) vs the DC)")
	Spellcasting.end_concentration(GameState, w, "test")
	t.check(not Conditions.has(in2, "restrained"), "the webs go with Concentration")
	# Shatter: a 10-ft Sphere, Con save half 3d8; a Construct saves with Disadvantage
	_arena(["wizard"], 3)
	w = _h(0)
	_ready_spell(w, "shatter")
	var arm := _foe(Vector2i(10, 12), {}, 500, "animated_armor")
	arm["type"] = "construct"
	_turn(w)
	seq = GameState.event_seq
	_cast(w, "shatter", {"point": arm["pos"]})
	var sv: Dictionary = _since("save", seq)[0]
	t.check(int(sv["mode"]) == -1 and sv["ability"] == "con", "Shatter: a Construct saves with Disadvantage (%s)" % str(sv))


static func _test_wizard_level_3(t: Node) -> void:
	_arena(["wizard", "fighter"], 5)
	var w := _h(0)
	var f := _h(1)
	_ready_spell(w, "fireball")
	_ready_spell(w, "lightning_bolt")
	var ids: Array = []
	for p in [Vector2i(7, 12), Vector2i(11, 12), Vector2i(7, 8), Vector2i(12, 13)]:
		ids.append(_foe(p, ALWAYS_FAIL, 500)["id"])
	f["pos"] = FAR + Vector2i(6, 13)
	w["pos"] = FAR + Vector2i(0, 12)
	_turn(w)
	var seq := GameState.event_seq
	_cast(w, "fireball", {"point": FAR + Vector2i(7, 12)})
	var by := {}
	for s in _since("save", seq):
		by[s["actor"]] = s
	t.check(by.has(ids[0]) and by.has(ids[1]) and by.has(ids[2]) and not by.has(ids[3]) and by.has(f["id"]),
		"Fireball: a 20-ft Sphere catches every creature within 4 squares of its point, the Fighter too; not one 5 squares off (%s)" % str(by.keys()))
	var d0 := int(by[ids[0]]["damage"])
	t.check(d0 >= 8 and d0 <= 48 and int(by[ids[1]]["damage"]) == d0, "8d6 fire, rolled once for all (%d)" % d0)
	t.check(Spellcasting._damage_dice(w, GameData.spell("fireball"), 4) == "9d6", "Fireball at level 4 would be 9d6")
	_turn(w)
	_ready_spell(w, "lightning_bolt")
	seq = GameState.event_seq
	_cast(w, "lightning_bolt", {"point": w["pos"] + Vector2i(1, 0)})
	var hit_ids := _since("save", seq).map(func(s): return s["actor"])
	t.check(ids[0] in hit_ids and ids[1] in hit_ids and not (ids[2] in hit_ids), "Lightning Bolt: a 100-ft Line east hits those in its row only (%s)" % str(hit_ids))


static func _test_concentration(t: Node) -> void:
	t.check(Spellcasting.concentration_dc(1) == 10 and Spellcasting.concentration_dc(21) == 10 and Spellcasting.concentration_dc(22) == 11
		and Spellcasting.concentration_dc(45) == 22 and Spellcasting.concentration_dc(100) == 30, "Concentration DC: 10 or half the damage (round down), at most 30")
	_arena(["cleric", "fighter"])
	var c := _h(0)
	var f := _h(1)
	f["pos"] = c["pos"] + Vector2i(1, 0)
	_turn(c)
	_cast(c, "bless", {"targets": [c["id"], f["id"]]})
	_turn(c)
	_cast(c, "guidance", {"target": f["id"]})
	t.check(c["concentration"]["spell"] == "guidance" and Spellcasting.effect_of(f, "bless").is_empty() and not Spellcasting.effect_of(f, "guidance").is_empty(),
		"one Concentration at a time: Guidance ends Bless")
	var seq := GameState.event_seq
	c["abilities"]["con"] = 1
	var kept := 0
	var lost := false
	for i in 20:
		if c["concentration"].is_empty():
			lost = true
			break
		c["hp"] = int(c["max_hp"])
		Resolve.take_damage(GameState, c, 1, "slashing", {})
		kept += 1
	var saves: Array = _since("concentration_save", seq)
	t.check(not saves.is_empty() and saves.all(func(s): return int(s["dc"]) == 10), "damage calls for a Constitution save against DC 10 (or half the damage)")
	t.check(lost, "a failed save ends Concentration (Constitution 1: it fails soon)")
	_turn(c)
	_cast(c, "bless", {"targets": [c["id"]]})
	c["hp"] = 3
	Resolve.take_damage(GameState, c, 5, "slashing", {})
	t.check(c["concentration"].is_empty() and Spellcasting.effect_of(c, "bless").is_empty(), "dropping to 0 HP ends Concentration")
	# rounds run out; the end of a fight ends a 1-minute spell
	_arena(["cleric"])
	c = _h(0)
	_turn(c)
	_cast(c, "bless", {"targets": [c["id"]]})
	c["concentration"]["rounds"] = 1
	Resolve.start_hero_turn(GameState, c)
	t.check(c["concentration"].is_empty(), "Concentration ends when its rounds run out")
	_turn(c)
	_cast(c, "bless", {"targets": [c["id"]]})
	Resolve.combat_end(GameState)
	t.check(c["concentration"].is_empty(), "the end of a fight ends a 1-minute spell")
	GameState.handle_intent(1, {"type": "end_concentration", "actor": c["id"]})
	t.check(c["concentration"].is_empty(), "end_concentration with nothing held is harmless")


static func _test_long_rest(t: Node) -> void:
	# a real delve's first room: the landing (room 0)
	GameState.new_game(5150, ["W", "F"], 1, [{"class": "wizard"}, {"class": "fighter"}], "")
	GameState.debug_enabled = true
	for id in GameState.player_order.duplicate():
		GameState.handle_intent(1, {"type": "debug", "op": "set_level", "actor": id, "level": 2})
	GameState.debug_enabled = false
	var w := _h(0)
	var f := _h(1)
	var p: Vector2i = w["pos"]
	t.check(GameState.dungeon.room_at(w["pos"]) == 0 and GameState.dungeon.room_at(f["pos"]) == 0 and GameState.mode == "explore", "the heroes start in room 0, the landing")
	w["slots"] = [0]
	w["hp"] = 1
	f["hp"] = 2
	f["hit_dice"] = 0
	f["second_wind"] = 0
	w["arcane_recovery"] = false
	GameState.mode = "combat"
	GameState.handle_intent(1, {"type": "long_rest", "actor": w["id"]})
	t.check(w["slots"] == [0] and "fight" in str(GameState.log_entries[-1]["text"]), "no long rest in a fight")
	GameState.mode = "explore"
	var chance := GameData.balance.long_rest_interrupt_chance
	GameData.balance.long_rest_interrupt_chance = 0.0
	var f_at: Vector2i = f["pos"]
	f["pos"] = Vector2i(-5000, -5000)
	GameState.handle_intent(1, {"type": "long_rest", "actor": w["id"]})
	t.check(w["slots"] == [0] and "landing" in str(GameState.log_entries[-1]["text"]), "the whole party must be at the landing or the stairs (%s)" % GameState.log_entries[-1]["text"])
	f["pos"] = f_at
	var g := CombatTests._creature("goblin", Vector2i.ZERO, false)
	GameState.move_monster(g, p + Vector2i(0, 1) if GameState.dungeon.is_open_floor(p + Vector2i(0, 1)) else p + Vector2i(0, -1))
	GameState.handle_intent(1, {"type": "long_rest", "actor": w["id"]})
	t.check(w["slots"] == [0] and "isn't safe" in str(GameState.log_entries[-1]["text"]), "no long rest with a creature near")
	GameState._remove_monster(g)
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "long_rest", "actor": w["id"]})
	t.check(w["slots"] == [3] and int(w["hp"]) == int(w["max_hp"]) and int(f["hp"]) == int(f["max_hp"]) and int(f["hit_dice"]) == 2
		and int(f["second_wind"]) == Character.second_wind_max(f) and w["arcane_recovery"] and w["can_prepare"],
		"a long rest: all HP, all Hit Point Dice, slots, feature uses, Arcane Recovery, a new list of prepared spells")
	t.check(_since("long_rest", seq).size() == 1 and not _since("long_rest", seq)[0]["interrupted"], "long_rest is emitted")
	w["slots"] = [0]
	GameState.handle_intent(1, {"type": "long_rest", "actor": w["id"]})
	t.check(w["slots"] == [0] and "already had its long rest" in str(GameState.log_entries[-1]["text"]), "once per level of the deep")
	# interrupted: a seeded wandering-creature roll brings a group and the rest gives nothing
	for h in [w, f]:
		h.erase("long_rest_level")
	GameData.balance.long_rest_interrupt_chance = 1.0
	seq = GameState.event_seq
	var before := GameState.monsters.size()
	GameState.handle_intent(1, {"type": "long_rest", "actor": w["id"]})
	var broke: Array = _since("long_rest", seq)
	t.check(broke.size() == 1 and broke[0]["interrupted"] and w["slots"] == [0] and not w.has("long_rest_level"), "an interrupted long rest gives nothing and can be tried again")
	t.check(GameState.monsters.size() > before or GameState.mode == "combat", "wandering creatures come out of the dark (%d -> %d)" % [before, GameState.monsters.size()])
	GameData.balance.long_rest_interrupt_chance = chance
	# prepared spells change after a long rest, out of a fight
	_arena(["cleric"])
	var c := _h(0)
	GameState.mode = "explore"
	GameState.initiative.clear()
	GameState.handle_intent(1, {"type": "prepare", "actor": c["id"], "spells": ["bless", "inflict_wounds", "shield_of_faith", "healing_word"]})
	t.check(c["prepared"] == ["bless", "inflict_wounds", "shield_of_faith", "healing_word"], "a Cleric may change its prepared spells before the first fight")
	GameState.handle_intent(1, {"type": "prepare", "actor": c["id"], "spells": ["bless", "aid"]})
	t.check(c["prepared"].size() == 4 and not ("aid" in c["prepared"]), "... only to spells of a level it has slots for")
	_turn(c)
	Resolve.start_hero_turn(GameState, c)
	GameState.mode = "explore"
	GameState.handle_intent(1, {"type": "prepare", "actor": c["id"], "spells": ["bless", "cure_wounds", "guiding_bolt", "healing_word"]})
	t.check(c["prepared"][1] == "inflict_wounds", "after the first fight, only after a long rest")


static func _test_arcane_recovery(t: Node) -> void:
	_arena(["wizard"])
	var w := _h(0)
	GameState.mode = "explore"
	GameState.initiative.clear()
	w["slots"] = [0]
	t.check(GameState.rest_problem() == "", "a short rest is allowed when only a Wizard's slot is spent (Arcane Recovery)")
	GameState.handle_intent(1, {"type": "rest", "actor": w["id"]})
	t.check(w["slots"] == [1] and not w["arcane_recovery"], "Arcane Recovery at level 1: one level-1 slot (half of 1, rounded up)")
	w["slots"] = [0]
	GameState.handle_intent(1, {"type": "rest", "actor": w["id"]})
	t.check(w["slots"] == [0], "once per long rest")
	_arena(["wizard"], 4)
	w = _h(0)
	GameState.mode = "explore"
	GameState.initiative.clear()
	w["slots"] = [0, 0]
	Spellcasting.arcane_recovery(GameState, w)
	t.check(w["slots"] == [0, 1], "at level 4 (two levels' worth): one level-2 slot first (%s)" % str(w["slots"]))
	w["slots"] = [0, 3]
	w["arcane_recovery"] = true
	Spellcasting.arcane_recovery(GameState, w)
	t.check(w["slots"] == [2, 3], "... or two level-1 slots when no level-2 slot is spent (%s)" % str(w["slots"]))
	_arena(["wizard"], 5)
	w = _h(0)
	w["slots"] = [0, 0, 0]
	Spellcasting.arcane_recovery(GameState, w)
	t.check(w["slots"] == [0, 0, 1], "at level 5 (three levels' worth): one level-3 slot (%s)" % str(w["slots"]))


static func _test_areas(t: Node) -> void:
	# the rules use the one shared shape function (Rules.spell_area, 0.8.0 T4's)
	var sp := GameData.spell("fireball")
	var cells := Spellcasting.area_cells(GameState, sp, Vector2i(0, 0), Vector2i(10, 0))
	t.check(cells == Rules.spell_area({"area": {"shape": "sphere", "size_tiles": 4}, "target": "point"}, Vector2i(0, 0), Vector2i(10, 0), GameState.dungeon),
		"spell areas come from Rules.spell_area, the function the previews draw")
	_arena(["wizard"], 3)
	var w := _h(0)
	_ready_spell(w, "web")
	var p := Spellcasting.plan(GameState, w, {"spell": "web", "point": FAR + Vector2i(6, 10)})
	t.check(p["ok"] and p["cells"].size() == 16, "Web's 20-ft Cube is 4 x 4 squares (%s)" % str(p.get("cells", [])))
	_ready_spell(w, "burning_hands")
	_ready_spell(w, "thunderwave")
	p = Spellcasting.plan(GameState, w, {"spell": "burning_hands", "point": w["pos"] + Vector2i(3, 0)})
	t.check(p["ok"] and p["cells"].size() == 7, "Burning Hands' 15-ft Cone covers 7 squares (1, 3, 3)")
	p = Spellcasting.plan(GameState, w, {"spell": "thunderwave", "point": w["pos"] + Vector2i(0, -1)})
	t.check(p["ok"] and p["cells"].size() == 9 and not (w["pos"] in p["cells"]), "Thunderwave's 15-ft Cube: 3 x 3 squares beside the caster, not its own")
	p = Spellcasting.plan(GameState, w, {"spell": "web", "point": FAR + Vector2i(25, 2)})
	t.check(not p["ok"], "a point behind a wall can't be chosen")


static func _test_ui_contract(t: Node) -> void:
	_arena(["wizard"], 5)
	var w := _h(0)
	_ready_spell(w, "fireball")
	var entries := Spellcasting.ui_entries(w)
	var fb: Dictionary = {}
	for e in entries:
		if e["id"] == "fireball":
			fb = e
	t.check(not fb.is_empty() and fb["target"] == "point" and fb["range_tiles"] == 30 and fb["area"] == {"shape": "sphere", "size_tiles": 4}
		and fb["save"] == "dex" and fb["damage"] == "8d6" and fb["damage_at"]["4"] == "9d6" and fb["level"] == 3, "ui_entries: Fireball as the spell UI contract says (%s)" % str(fb))
	t.check(Spellcasting.ui_slots(w) == {1: [4, 4], 2: [3, 3], 3: [2, 2]}, "ui_slots: {level: [left, max]} (%s)" % str(Spellcasting.ui_slots(w)))
	var line := Spellcasting.describe(w, "fireball", 3)
	t.check("150 ft" in line and "20-ft Sphere" in line and "8d6 fire" in line and "Dexterity" in line, "describe() gives the numbers (%s)" % line)
	var m := _foe(Vector2i(10, 12), ALWAYS_FAIL)
	_turn(w)
	var opts := Spellcasting.options(GameState, w, "fireball")
	t.check(not opts.is_empty() and Spellcasting.plan(GameState, w, opts[0])["ok"] and opts[0]["point"] == m["pos"], "options() offers a cast at each foe in reach, each one allowed")


static func _test_spell_replays(t: Node) -> void:
	for mix in [["cleric", "wizard"], ["wizard", "cleric", "fighter"]]:
		var bot := Playtest.new()
		bot.room_goal = 12
		var g := bot.play_game(5, mix)
		var kinds := {}
		for op in GameState.recording["inputs"]:
			if op[0] == "intent":
				kinds[str(op[2].get("type", ""))] = true
		var rec := GameState.recording.duplicate(true)
		rec["final_hash"] = GameState.state_hash()
		var r := Replay.run(rec)
		t.check(r["error"] == "" and r["matches"], "a bot game of %s with spells replays exactly (%s)" % ["+".join(mix), r["error"]])
		t.check(kinds.has("cast") and int(g.get("spells", 0)) > 0, "the bots cast levelled spells in it (%d)" % int(g.get("spells", 0)))


static func _test_spell_save_migration(t: Node) -> void:
	GameState.new_game(5151, ["C", "W"], 1, [{"class": "cleric"}, {"class": "wizard"}], "")
	var data := {"format": SaveGame.FORMAT, "generator_version": GameData.dungeon.generator_version, "state": GameState.to_save()}
	var round_trip := SaveGame.check(data.duplicate(true))
	t.check(round_trip.get("error", "") == "", "a save with spells checks (%s)" % str(round_trip.get("error", "")))
	# a format-9 save: casters without slots or spells
	var old := {"format": 9, "generator_version": GameData.dungeon.generator_version, "state": GameState.to_save()}
	for id in old["state"]["players"]:
		for k in ["cantrips", "prepared", "spellbook", "slots", "concentration", "arcane_recovery", "can_prepare"]:
			old["state"]["players"][id].erase(k)
	var migrated := SaveGame._migrate(old.duplicate(true))
	var heroes: Dictionary = migrated["state"]["players"]
	var ok := true
	for id in heroes:
		ok = ok and heroes[id].has("slots") and heroes[id]["slots"] == [2] and heroes[id]["cantrips"].size() == (4 if heroes[id]["class_id"] == "cleric" else 3) and heroes[id]["prepared"].size() == 4
	t.check(int(migrated["format"]) == SaveGame.FORMAT and ok, "a format-9 save's casters get their spells and full slots (%s)" % str(heroes.values().map(func(h): return h.get("slots"))))
	var err := GameState.load_save(migrated["state"])
	t.check(err == "" and GameState.players[GameState.player_order[0]]["slots"] == [2], "and the game loads from it (%s)" % err)
