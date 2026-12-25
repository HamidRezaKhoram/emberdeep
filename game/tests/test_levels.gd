class_name LevelTests
extends RefCounted
## Tests for levels 1-5 (roadmap M4 "XP and levels 1-5"): the SRD 5.2.1 numbers in
## heroes.json (XP thresholds, Fixed Hit Points by Class, Proficiency Bonus, the features
## tables), XP sharing and level-up timing, each class feature of levels 2-5 the engine
## plays (Action Surge, Improved Critical, Remarkable Athlete, Extra Attack, Cunning Action,
## Steady Aim, Sneak Attack dice, Uncanny Dodge, Divine Spark, Scholar, Potent Cantrip,
## cantrip upgrades, the Ability Score Improvement), ownership and turns for the new
## intents, the class keys, replays, the save migration 7 -> 8, the HUD and presentation.
## Run from test_main.gd: LevelTests.run(self). `t` is the test node.

const FAR := CombatTests.FAR


static func run(t: Node) -> void:
	_test_level_data(t)
	_test_thresholds(t)
	_test_hp_per_level(t)
	_test_proficiency_and_cantrips(t)
	_test_asi(t)
	_test_level_functions_match_build(t)
	_test_xp_sharing(t)
	_test_level_up_timing(t)
	_test_action_surge(t)
	_test_extra_attack(t)
	_test_improved_critical_and_athlete(t)
	_test_cunning_action(t)
	_test_steady_aim(t)
	_test_sneak_attack_dice(t)
	_test_uncanny_dodge(t)
	_test_divine_spark(t)
	_test_scholar_and_potent_cantrip(t)
	_test_level_rest(t)
	_test_level_ownership(t)
	_test_class_keys(t)
	_test_restart_and_budget(t)
	_test_encounters_by_level(t)
	_test_level_replays(t)
	_test_level_save_migration(t)
	_test_level_presentation(t)


# --- helpers ----------------------------------------------------------------------------------

## The arena of CombatTests with one hero per class, each raised to `level` (through the
## real level_up(), so every number is what play would give).
static func _arena_at(classes: Array, level: int) -> void:
	CombatTests._arena(classes)
	for id in GameState.player_order:
		_raise(GameState.players[id], level)


static func _raise(h: Dictionary, level: int) -> void:
	while int(h["level"]) < level:
		h["xp"] = Character.xp_for_level(int(h["level"]) + 1)
		Character.level_up(h)


static func _hero(i: int) -> Dictionary:
	return CombatTests._hero(i)


static func _last(type: String) -> Dictionary:
	return CombatTests._last(type)


static func _count(type: String, since: int) -> int:
	return CombatTests._count(type, since)


## A Dice whose next d20 is `natural` (searching seeds), for rolls a test must control.
static func _dice_rolling(natural: int) -> Dice:
	for s in range(1, 5000):
		var d := Dice.new(s)
		if d.roll_die(20) == natural:
			return Dice.new(s)
	return Dice.new(1)


# --- data -------------------------------------------------------------------------------------

static func _test_level_data(t: Node) -> void:
	t.check(GameData.errors.is_empty(), "game data loads without errors with levels (%s)" % str(GameData.errors))
	var lv := GameData.levels
	t.check(lv.max_level == 5 and lv.xp_thresholds == ([0, 300, 900, 2700, 6500] as Array[int]),
		"SRD 5.2.1 Character Advancement: XP 0 / 300 / 900 / 2,700 / 6,500 for levels 1-5 (%s)" % str(lv.xp_thresholds))
	var want_hp := {"fighter": 6, "rogue": 5, "cleric": 5, "wizard": 4}
	for c in want_hp:
		t.check(lv.classes.has(c) and lv.classes[c].hp_per_level == want_hp[c] and want_hp[c] == GameData.classes[c].hit_die / 2 + 1,
			"Fixed Hit Points by Class: %s %d + Con a level (half the d%d + 1)" % [c, want_hp[c], GameData.classes[c].hit_die])
	t.check(lv.classes["fighter"].second_wind == ([2, 2, 2, 3, 3] as Array[int]) and lv.classes["fighter"].action_surge == ([0, 1, 1, 1, 1] as Array[int]),
		"Fighter Features table: Second Wind 2, 2, 2, 3, 3 and one Action Surge from level 2")
	t.check(lv.classes["rogue"].sneak_attack == (["1d6", "1d6", "2d6", "2d6", "3d6"] as Array[String]), "Rogue Features table: Sneak Attack 1d6, 1d6, 2d6, 2d6, 3d6")
	t.check(lv.classes["cleric"].channel_divinity == ([0, 2, 2, 2, 2] as Array[int]), "Cleric Features table: Channel Divinity twice from level 2")
	t.check(lv.asi_levels == ([4] as Array[int]) and lv.asi_patterns == [[2], [1, 1]], "the Ability Score Improvement at level 4: +2 to one score or +1 to two")
	t.check(Character.feature("extra_attack").attacks == 2 and Character.feature("improved_critical").crit_on == 19
		and Character.feature("divine_spark").dice == "1d8" and Character.feature("divine_spark").range == 30,
		"feature numbers: Extra Attack 2 attacks, Improved Critical 19-20, Divine Spark 1d8 at 30 feet")
	for c in lv.classes:
		for l in lv.classes[c].features:
			for f in lv.classes[c].features[l]:
				t.check(lv.features.has(f), "%s's level-%d feature '%s' is described" % [c, l, f])
	t.check(GameData.spell("fire_bolt").damage_at(4) == "1d10" and GameData.spell("fire_bolt").damage_at(5) == "2d10" and GameData.spell("fire_bolt").damage_at(17) == "4d10",
		"Fire Bolt's Cantrip Upgrade: 1d10, 2d10 from level 5, 4d10 from 17")
	t.check(GameData.spell("sacred_flame").damage_at(5) == "2d8" and GameData.spell("sacred_flame").damage_at(11) == "3d8", "Sacred Flame's Cantrip Upgrade: 2d8 at 5, 3d8 at 11")
	t.check(GameData.balance.xp_multiplier > 0.0, "advancement.xp_multiplier is set (%s)" % GameData.balance.xp_multiplier)
	var errs: Array[String] = []
	var bad := GameData.LevelRules.new(GameData._Reader.new({"max_level": 5, "xp_thresholds": [0, 900, 300], "asi": {"levels": [4], "patterns": [[7]]},
		"features": {}, "classes": {"fighter": {"hp_per_level": 6, "features": {"2": ["nope"]}, "second_wind": [2]}, "bard": {"hp_per_level": 5, "features": {}}}}, "levels", errs))
	t.check(errs.size() >= 4 and bad.xp_thresholds == ([0, 300, 900, 2700, 6500] as Array[int]), "bad level data is reported and falls back (%s)" % str(errs))


static func _test_thresholds(t: Node) -> void:
	var cases := {0: 1, 299: 1, 300: 2, 899: 2, 900: 3, 2699: 3, 2700: 4, 6499: 4, 6500: 5, 1000000: 5}
	for xp in cases:
		t.check(Character.level_for_xp(xp) == cases[xp], "%d XP is level %d" % [xp, cases[xp]])
	var h := Character.build({"class": "fighter"})
	h.merge(Character.level_state(h))
	t.check(int(h["xp"]) == 0 and Character.next_level_xp(h) == 300 and not Character.can_level_up(h), "a new hero: 0 XP, 300 to level 2")
	h["xp"] = 300
	t.check(Character.can_level_up(h), "300 XP: ready for level 2")
	_raise(h, 5)
	t.check(int(h["level"]) == 5 and Character.next_level_xp(h) == -1, "level 5 is the highest played: no next level")
	h["xp"] = 999999
	t.check(not Character.can_level_up(h), "no level past 5, whatever the XP")


static func _test_hp_per_level(t: Node) -> void:
	for c in ["fighter", "rogue", "cleric", "wizard"]:
		var h := Character.build(Character.suggested(c))
		h.merge(Character.level_state(h))
		var con := Rules.ability_modifier(int(h["abilities"]["con"]))
		var tough: int = GameData.species_of(str(h["species"])).hp_per_level
		var hp1 := int(h["max_hp"])
		t.check(hp1 == Character.max_hp_at(h, 1, h["abilities"]), "%s: max_hp_at(1) is what build() gives (%d)" % [c, hp1])
		h["hp"] = hp1 - 3
		h["xp"] = 300
		var dice_before := int(h["hit_dice"])
		var r := Character.level_up(h)
		var want: int = GameData.levels.classes[c].hp_per_level + con + tough
		t.check(int(r["hp_gain"]) == want and int(h["max_hp"]) == hp1 + want and int(h["hp"]) == hp1 - 3 + want,
			"%s level 2: + %d HP (fixed %d, Con %+d, toughness %d), current HP too (%s)" % [c, want, GameData.levels.classes[c].hp_per_level, con, tough, str(r)])
		t.check(int(h["hit_dice"]) == dice_before + 1 and int(r["hit_dice"]) == dice_before + 1, "%s gains a Hit Point Die" % c)
	# a low Constitution still gives at least 1 HP a level; a hero at 0 HP gains only the maximum
	var frail := Character.build({"class": "wizard"})
	frail.merge(Character.level_state(frail))
	frail["abilities"]["con"] = 1   # -5
	t.check(Character.max_hp_at(frail, 3, frail["abilities"]) - Character.max_hp_at(frail, 2, frail["abilities"]) == 1, "Con -5: still 1 HP a level (SRD: minimum 1)")
	frail["hp"] = 0
	frail["xp"] = 300
	var before := int(frail["max_hp"])
	Character.level_up(frail)
	t.check(int(frail["hp"]) == 0 and int(frail["max_hp"]) == before + 1, "a hero at 0 HP gains the maximum, not current HP")
	# Dwarven Toughness: +1 every level
	var dwarf := Character.build({"class": "cleric", "species": "dwarf"})
	t.check(Character.max_hp_at(dwarf, 3, dwarf["abilities"]) - Character.max_hp_at(dwarf, 2, dwarf["abilities"]) == 5 + Rules.ability_modifier(int(dwarf["abilities"]["con"])) + 1,
		"a Dwarf Cleric's level: 5 + Con + 1 (Dwarven Toughness)")


static func _test_proficiency_and_cantrips(t: Node) -> void:
	t.check([1, 2, 3, 4, 5].map(func(l): return Rules.proficiency_bonus(l)) == [2, 2, 2, 2, 3], "Proficiency Bonus +2 at levels 1-4, +3 at 5")
	for c in ["fighter", "rogue", "cleric", "wizard"]:
		var h := Character.build({"class": c})
		h.merge(Character.level_state(h))
		_raise(h, 4)
		var at4 := int(h["attack_bonus"])
		var opt4 := Character.ranged_option(h)
		var mod4 := Character.attack_mod_for(Character.kit(h), h["abilities"])
		_raise(h, 5)
		t.check(int(h["attack_bonus"]) == at4 + 1 and int(h["attack_bonus"]) == 3 + Character.attack_mod_for(Character.kit(h), h["abilities"]) and mod4 == Character.attack_mod_for(Character.kit(h), h["abilities"]),
			"%s level 5: melee attack +1 with the Proficiency Bonus +3 (%d -> %d)" % [c, at4, h["attack_bonus"]])
		var opt5 := Character.ranged_option(h)
		if not opt5.is_empty():
			t.check(int(opt5["bonus"]) == int(opt4["bonus"]) + 1 and (int(opt5["dc"]) == int(opt4["dc"]) + 1 or int(opt5["dc"]) == 0),
				"%s level 5: %s to hit and save DC +1 (%s)" % [c, opt5["name"], str(opt5)])
	var wiz := Character.build({"class": "wizard"})
	wiz.merge(Character.level_state(wiz))
	_raise(wiz, 4)
	t.check(Character.ranged_option(wiz)["damage"] == "1d10", "a level-4 Wizard's Fire Bolt: 1d10")
	_raise(wiz, 5)
	t.check(Character.ranged_option(wiz)["damage"] == "2d10", "a level-5 Wizard's Fire Bolt: 2d10 (Cantrip Upgrade)")
	var cle := Character.build({"class": "cleric"})
	cle.merge(Character.level_state(cle))
	_raise(cle, 5)
	var co := Character.ranged_option(cle)
	t.check(co["damage"] == "2d8" and int(co["dc"]) == 8 + 3 + Rules.ability_modifier(int(cle["abilities"]["wis"])), "a level-5 Cleric's Sacred Flame: 2d8, DC 8 + 3 + Wisdom (%s)" % str(co))
	# a skill check adds the higher Proficiency Bonus
	t.check(Rules.skill_proficiency(cle, str(cle["skills"][0])) == 3, "skills use the level-5 Proficiency Bonus")


static func _test_asi(t: Node) -> void:
	for c in ["fighter", "rogue", "cleric", "wizard"]:
		var h := Character.build(Character.suggested(c))
		h.merge(Character.level_state(h))
		_raise(h, 3)
		var before: Dictionary = h["abilities"].duplicate()
		var ac3 := int(h["ac"])
		var hp3 := int(h["max_hp"])
		h["xp"] = 2700
		var r := Character.level_up(h)
		var added := 0
		var mods := 0
		for a in Rules.ABILITIES:
			added += int(h["abilities"][a]) - int(before[a])
			mods += Rules.ability_modifier(int(h["abilities"][a])) - Rules.ability_modifier(int(before[a]))
			t.check(int(h["abilities"][a]) <= GameData.heroes.max_ability_score, "%s ASI: no score above 20" % c)
		t.check(added == 2 and mods >= 1 and not r["asi"].is_empty() and "Ability Score Improvement" in r["features"],
			"%s level 4: the Ability Score Improvement adds 2 points and raises a modifier (%s -> %s)" % [c, str(before), str(h["abilities"])])
		var primary: String = GameData.classes[c].ability_priority[0]
		t.check(Rules.ability_modifier(int(h["abilities"][primary])) >= Rules.ability_modifier(int(before[primary])), "%s ASI never lowers the primary ability" % c)
		var cls: GameData.HeroClass = GameData.classes[c]
		t.check(int(h["ac"]) - ac3 == Character.armor_class_for(cls, Character.kit(h), h["abilities"]) - Character.armor_class_for(cls, Character.kit(h), before),
			"%s ASI: AC follows a Dexterity change" % c)
		t.check(int(h["max_hp"]) - hp3 == Character.max_hp_at(h, 4, h["abilities"]) - Character.max_hp_at(h, 3, before), "%s ASI: a Constitution change counts for every level" % c)
	# the pattern: a 17 primary and odd scores elsewhere take +1/+1 (two modifiers) over +2 (one)
	var f := Character.build({"class": "fighter"})
	f["abilities"] = {"str": 17, "dex": 13, "con": 15, "int": 8, "wis": 10, "cha": 12}
	t.check(Character.asi_increase(f) == {"str": 1, "con": 1}, "17 Str, 15 Con: +1 Str and +1 Con raise two modifiers (%s)" % str(Character.asi_increase(f)))
	f["abilities"] = {"str": 16, "dex": 14, "con": 14, "int": 8, "wis": 10, "cha": 12}
	t.check(Character.asi_increase(f) == {"str": 2}, "16 Str with even scores: +2 Str (%s)" % str(Character.asi_increase(f)))
	f["abilities"] = {"str": 20, "dex": 20, "con": 20, "int": 20, "wis": 20, "cha": 20}
	t.check(Character.asi_increase(f).is_empty(), "every score at 20: nothing to raise")


# --- XP ----------------------------------------------------------------------------------------


## The level functions (max_hp_at, armor_class_for, attack_mod_for) are the ones build()
## uses, so at level 1 they give build()'s numbers for every class, kit and a sample of
## hand-picked choices; raised to level 5, a hero's numbers are still those functions' at
## level 5 with its own kit (a Fighter with kit B keeps its Scimitar, Studded Leather and
## Longbow).
static func _test_level_functions_match_build(t: Node) -> void:
	var samples: Array = [{},
		{"method": "pointbuy", "scores": {"str": 15, "dex": 15, "con": 15, "int": 8, "wis": 8, "cha": 8}},
		{"method": "pointbuy", "scores": {"str": 8, "dex": 15, "con": 14, "int": 10, "wis": 15, "cha": 8}},
		{"method": "array", "scores": {"str": 8, "dex": 15, "con": 13, "int": 10, "wis": 12, "cha": 14}},
		{"method": "array", "scores": {"str": 14, "dex": 12, "con": 15, "int": 8, "wis": 13, "cha": 10}, "feat": "alert"}]
	var bad: Array = []
	var checked := 0
	for c in GameData.classes:
		var cls: GameData.HeroClass = GameData.classes[c]
		for kit_id in ["a"] + cls.kits.keys().filter(func(k): return k != "a"):
			for sp in GameData.species:
				for extra in samples:
					var raw := {"class": c, "species": sp, "equipment": kit_id}
					raw.merge(extra)
					var h := Character.build(raw)
					var gear := Character.kit(h)
					var ab: Dictionary = h["abilities"]
					checked += 1
					if Character.max_hp_at(h, 1, ab) != int(h["max_hp"]) or Character.armor_class_for(cls, gear, ab) != int(h["ac"]) \
							or Rules.proficiency_bonus(1) + Character.attack_mod_for(gear, ab) != int(h["attack_bonus"]):
						bad.append("level 1 %s" % str(raw))
					h.merge(Character.level_state(h))
					_raise(h, 5)
					ab = h["abilities"]
					var w: GameData.WeaponSpec = GameData.weapon(gear.weapon)
					if Character.max_hp_at(h, 5, ab) != int(h["max_hp"]) or Character.armor_class_for(cls, gear, ab) != int(h["ac"]) \
							or Rules.proficiency_bonus(5) + Character.attack_mod_for(gear, ab) != int(h["attack_bonus"]) \
							or not str(h["damage"]).begins_with(w.damage) or str(h["weapon"]) != w.name:
						bad.append("level 5 %s: %s" % [str(raw), str(h)])
	t.check(bad.is_empty() and checked >= 80, "max HP, AC and attack from the level functions equal build() at level 1 and stay right to level 5 for every class x kit x species x %d choices (%d heroes) %s" % [samples.size(), checked, str(bad.slice(0, 3))])
	var archer := Character.build({"class": "fighter", "equipment": "b"})
	archer.merge(Character.level_state(archer))
	var ac1 := int(archer["ac"])
	_raise(archer, 5)
	var bow := Character.ranged_option(archer)
	t.check(str(archer["weapon"]).to_lower() == "scimitar" and str(archer["damage"]).begins_with("1d6") and bow.get("id", "") == "longbow"
			and int(bow["bonus"]) == 3 + Rules.ability_modifier(int(archer["abilities"]["dex"]))
			and int(archer["ac"]) == Character.armor_class_for(GameData.classes["fighter"], Character.kit(archer), archer["abilities"]) and int(archer["ac"]) >= ac1,
		"a level-5 Fighter with kit B: Scimitar, Studded Leather AC, Longbow at +3 + Dex (%s, AC %d, %s)" % [archer["weapon"], archer["ac"], str(bow)])

static func _test_xp_sharing(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue", "cleric", "wizard"])
	var ids: Array = GameState.player_order.duplicate()
	GameState.players[ids[3]]["dead"] = true
	GameState.players[ids[3]]["hp"] = 0
	GameState.players[ids[2]]["hp"] = 0   # dying: still shares
	var mid := CombatTests._creature("bandit", Vector2i(10, 12), true, 1)
	var m: Dictionary = GameState.monsters[mid]
	var seq := GameState.event_seq
	m["hp"] = 0
	GameState._monster_fell_check(m)
	var total := int(round(GameData.monster("bandit").xp * GameData.balance.xp_multiplier))
	var ev := _last("xp")
	@warning_ignore("integer_division")
	var each := total / 3
	t.check(_count("xp", seq) == 1 and int(ev["xp"]) == total and ev["shares"].size() == 3 and not ev["shares"].has(ids[3]),
		"a fallen bandit's %d XP is shared by the 3 heroes not dead, the dying one too (%s)" % [total, str(ev)])
	t.check(int(GameState.players[ids[0]]["xp"]) == each + (1 if total % 3 > 0 else 0) and int(GameState.players[ids[2]]["xp"]) == each and int(GameState.players[ids[3]]["xp"]) == 0,
		"each gets %d, a remainder to the first in party order, the dead nothing" % each)
	t.check(int(GameState.players[ids[0]]["xp"]) + int(GameState.players[ids[1]]["xp"]) + int(GameState.players[ids[2]]["xp"]) == total, "no XP is lost to rounding")
	t.check(GameState.log_entries[-1]["text"].contains("XP"), "the log says so (%s)" % GameState.log_entries[-1]["text"])
	# a creature that goes back to sleep or is removed by a debug command gives nothing
	var other := CombatTests._creature("goblin", Vector2i(14, 12), true, 9)
	seq = GameState.event_seq
	GameState._sleep(other)
	t.check(_count("xp", seq) == 0, "a creature that loses track gives no XP")


static func _test_level_up_timing(t: Node) -> void:
	CombatTests._arena(["fighter", "wizard"])
	var f := _hero(0)
	var w := _hero(1)
	f["xp"] = 290
	w["xp"] = 290
	var mid := CombatTests._creature("bandit", Vector2i(5, 12), true, 1)
	var keep := CombatTests._creature("bandit", Vector2i(30, 2), true, 500)
	CombatTests._fight(f["id"])
	var gm_events: Array = []
	var on_gm := func(e): gm_events.append(e)
	GameState.gm_event.connect(on_gm)
	var seq := GameState.event_seq
	GameState.monsters[mid]["hp"] = 0
	GameState._monster_fell_check(GameState.monsters[mid])
	t.check(GameState.mode == "combat" and int(f["level"]) == 1 and int(f["xp"]) >= 300 and _count("level_up", seq) == 0,
		"XP past 300 mid-fight: no level-up yet (levels come after the fight)")
	GameState._remove_monster(keep)
	GameState._check_combat_over()
	t.check(GameState.mode == "explore" and int(f["level"]) == 2 and int(w["level"]) == 2 and _count("level_up", seq) == 2,
		"the fight ends: both heroes reach level 2, one level_up event each")
	var lu := _last("level_up")
	t.check(lu.has("actor") and int(lu["level"]) == 2 and lu.has("hp_gain") and lu.has("features") and int(lu["next"]) == 900, "level_up carries level, hp_gain, features, next (%s)" % str(lu))
	var kinds: Array = gm_events.map(func(e): return e["kind"])
	t.check(kinds == ["combat_over", "level_up"] and str(gm_events[1]["text"]).contains("level 2") and str(gm_events[1]["text"]).contains("Action Surge"),
		"the GM hears the fight end, then one level_up event naming both (%s)" % str(gm_events))
	var lines := GameState.log_entries.slice(-4).map(func(e): return str(e["text"]))
	t.check(lines.any(func(l): return l.contains("reaches level 2") and l.contains("Action Surge")), "the log tells of it (%s)" % str(lines))
	# out of a fight, a creature felled by an opening blow: the level comes at once
	gm_events.clear()
	f["xp"] = 899
	var sleeper := CombatTests._creature("giant_rat", Vector2i(10, 2), false, 1)
	GameState.monsters[sleeper]["hp"] = 0
	GameState._monster_fell_check(GameState.monsters[sleeper])
	t.check(int(f["level"]) == 3 and GameState.mode == "explore" and gm_events.size() == 1, "out of a fight, a level comes as soon as the XP does")
	# several levels at once: one at a time, each with its event
	seq = GameState.event_seq
	w["xp"] = 2700
	GameState._check_level_ups()
	t.check(int(w["level"]) == 4 and _count("level_up", seq) == 2, "enough XP for two levels: two level-ups in a row")
	# the dead don't level, nor anyone once the party has fallen
	f["dead"] = true
	f["xp"] = 6500
	GameState._check_level_ups()
	t.check(int(f["level"]) == 3, "a dead hero gains no level")
	GameState.gm_event.disconnect(on_gm)


# --- the features -------------------------------------------------------------------------------

static func _test_action_surge(t: Node) -> void:
	_arena_at(["fighter", "wizard"], 2)
	var f := _hero(0)
	t.check(int(f["action_surge"]) == 1 and Character.action_surge_max(f) == 1, "a level-2 Fighter has one Action Surge")
	var mid := CombatTests._creature("bandit", Vector2i(3, 12), true, 500)   # next to the fighter at (2, 12)
	CombatTests._fight(f["id"])
	GameState.handle_intent(1, {"type": "action_surge", "actor": f["id"]})
	t.check(int(f["action_surge"]) == 1 and f["has_action"], "Action Surge waits until the action is spent")
	f["moves_left"] = 0
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.RIGHT, "actor": f["id"]})
	t.check(not f["has_action"] and GameState.current_actor() == f["id"], "after the blow, out of moves, the turn stays open: Action Surge is ready")
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "action_surge", "actor": f["id"]})
	t.check(f["has_action"] and int(f["action_surge"]) == 0 and _count("action_surge", seq) == 1, "Action Surge: the action is back, the use spent")
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.RIGHT, "actor": f["id"]})
	t.check(_count("attack", seq) == 1, "a second blow this turn")
	GameState.handle_intent(1, {"type": "action_surge", "actor": f["id"]})
	t.check(int(f["action_surge"]) == 0 and not f["has_action"], "no use left: refused")
	GameState.monsters.erase(mid)
	GameState._rebuild_indexes()
	# a level-1 Fighter, and out of a fight
	_arena_at(["fighter"], 1)
	var f1 := _hero(0)
	CombatTests._creature("bandit", Vector2i(3, 12), true, 500)
	CombatTests._fight(f1["id"])
	f1["has_action"] = false
	GameState.handle_intent(1, {"type": "action_surge", "actor": f1["id"]})
	t.check(not f1["has_action"] and GameState.log_entries[-1]["text"].contains("level 2"), "a level-1 Fighter has no Action Surge (%s)" % GameState.log_entries[-1]["text"])
	_arena_at(["fighter"], 2)
	var f2 := _hero(0)
	f2["has_action"] = false
	GameState.handle_intent(1, {"type": "action_surge", "actor": f2["id"]})
	t.check(int(f2["action_surge"]) == 1, "no Action Surge outside a fight")


static func _test_extra_attack(t: Node) -> void:
	_arena_at(["fighter", "rogue"], 5)
	var f := _hero(0)
	t.check(Character.attacks_per_action(f) == 2 and Character.attacks_per_action(_hero(1)) == 1, "Extra Attack: a level-5 Fighter attacks twice, a Rogue once")
	var mid := CombatTests._creature("bandit", Vector2i(3, 12), true, 500)
	var mid2 := CombatTests._creature("bandit", Vector2i(2, 10), true, 500)
	GameState.monsters[mid]["has_reaction"] = false   # no opportunity attack as the Fighter steps away
	CombatTests._fight(f["id"])
	f["action_surge"] = 0   # keep Action Surge out of it
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.RIGHT, "actor": f["id"]})
	t.check(not f["has_action"] and int(f["attacks_left"]) == 1 and GameState.can_attack(f), "first blow: one attack left in the Attack action")
	# move between the attacks (SRD: you can move between them), then the second blow
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.UP, "actor": f["id"]})
	t.check(f["pos"] == FAR + Vector2i(2, 11) and GameState.current_actor() == f["id"], "moving between the attacks")
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.UP, "actor": f["id"]})
	t.check(_count("attack", seq) == 2 and int(f["attacks_left"]) == 0 and not GameState.can_attack(f), "the second blow, at another foe")
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.UP, "actor": f["id"]})
	t.check(_count("attack", seq) == 2, "a third is refused")
	# a level-4 Fighter: once
	_arena_at(["fighter"], 4)
	var f4 := _hero(0)
	CombatTests._creature("bandit", Vector2i(3, 12), true, 500)
	CombatTests._fight(f4["id"])
	f4["action_surge"] = 0
	seq = GameState.event_seq
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.RIGHT, "actor": f4["id"]})
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.RIGHT, "actor": f4["id"]})
	t.check(_count("attack", seq) == 1 and int(f4["attacks_left"]) == 0, "a level-4 Fighter attacks once")
	# a new turn resets it
	_arena_at(["fighter"], 5)
	var f5 := _hero(0)
	f5["attacks_left"] = 1
	f5["has_action"] = false
	CombatTests._creature("bandit", Vector2i(30, 2), true, 500)
	CombatTests._fight(f5["id"])
	GameState.turn_index = GameState.initiative.size() - 1
	GameState._advance_turn()
	t.check(GameState.current_actor() != f5["id"] or (int(f5["attacks_left"]) == 0 and f5["has_action"]), "a new turn: a fresh action, no attacks left over")
	t.check(mid != mid2, "two foes")


static func _test_improved_critical_and_athlete(t: Node) -> void:
	var f := Character.build({"class": "fighter"})
	f.merge(Character.level_state(f))
	t.check(Character.crit_on(f) == 20, "a level-1 Fighter crits on 20")
	_raise(f, 3)
	t.check(Character.crit_on(f) == 19 and Character.has_feature(f, "remarkable_athlete"), "Champion level 3: Improved Critical (19-20) and Remarkable Athlete")
	var r := Rules.attack_roll(_dice_rolling(19), 0, 30, 0, false, 19)
	t.check(r["natural"] == 19 and r["crit"] and r["hit"], "a natural 19 with Improved Critical is a Critical Hit, whatever the AC")
	var r20 := Rules.attack_roll(_dice_rolling(19), 0, 30)
	t.check(r20["natural"] == 19 and not r20["crit"] and not r20["hit"], "without it, a 19 is an ordinary roll")
	var r1 := Rules.attack_roll(_dice_rolling(1), 50, 10, 0, false, 19)
	t.check(not r1["hit"], "a natural 1 still misses")
	t.check(Character.crit_on(Character.build({"class": "rogue"})) == 20, "a Rogue crits on 20")
	# Remarkable Athlete: Advantage on Initiative (two d20s, the higher kept)
	_arena_at(["fighter"], 3)
	var hero := _hero(0)
	var d := Dice.new(77)
	GameState.dice = Dice.new(77)
	GameState._roll_initiative(hero["id"])
	var a := d.roll_die(20)
	var b := d.roll_die(20)
	t.check(int(GameState._init_order[hero["id"]][0]) == maxi(a, b) + Character.initiative_bonus(hero), "Remarkable Athlete: Initiative with Advantage (%d, %d)" % [a, b])


static func _test_cunning_action(t: Node) -> void:
	_arena_at(["rogue", "wizard"], 2)
	var r := _hero(0)
	var w := _hero(1)
	t.check(Character.has_feature(r, "cunning_action") and not Character.has_feature(w, "cunning_action"), "a level-2 Rogue has Cunning Action")
	CombatTests._creature("bandit", Vector2i(3, 12), true, 500)
	CombatTests._fight(r["id"])
	GameState.handle_intent(1, {"type": "disengage", "actor": r["id"]})
	t.check(r["disengaged"] and r["has_action"] and not r["has_bonus_action"] and _last("disengage").get("bonus", false),
		"Cunning Action: Disengage is a bonus action, the action is kept for an attack")
	GameState.handle_intent(1, {"type": "disengage", "actor": r["id"]})
	t.check(r["has_action"], "disengaging twice is refused")
	CombatTests._fight(r["id"])
	r["disengaged"] = false
	GameState.handle_intent(1, {"type": "disengage", "actor": r["id"], "with": "action"})
	t.check(r["disengaged"] and not r["has_action"] and r["has_bonus_action"], "with: action, it takes the action instead")
	CombatTests._fight(r["id"])
	var moves := int(r["moves_left"])
	GameState.handle_intent(1, {"type": "dash", "actor": r["id"]})
	t.check(int(r["moves_left"]) == moves + int(r["speed"]) and r["has_action"] and not r["has_bonus_action"] and _last("dash").get("bonus", false),
		"Cunning Action: Dash as a bonus action, a Speed more of moves")
	# a Wizard dashes with the action
	CombatTests._fight(w["id"])
	moves = int(w["moves_left"])
	GameState.handle_intent(1, {"type": "dash", "actor": w["id"]})
	t.check(int(w["moves_left"]) == moves + int(w["speed"]) and not w["has_action"] and w["has_bonus_action"], "anyone else's Dash takes the action")
	GameState.handle_intent(1, {"type": "dash", "actor": w["id"]})
	t.check(int(w["moves_left"]) == moves + int(w["speed"]), "no second Dash")
	# a level-1 Rogue disengages with the action
	_arena_at(["rogue"], 1)
	var r1 := _hero(0)
	CombatTests._creature("bandit", Vector2i(3, 12), true, 500)
	CombatTests._fight(r1["id"])
	GameState.handle_intent(1, {"type": "disengage", "actor": r1["id"]})
	t.check(r1["disengaged"] and not r1["has_action"] and r1["has_bonus_action"], "a level-1 Rogue's Disengage takes the action, as before")
	GameState.mode = "explore"
	_arena_at(["rogue"], 2)
	GameState.handle_intent(1, {"type": "dash", "actor": _hero(0)["id"]})
	t.check(int(_hero(0)["moves_left"]) == int(_hero(0)["speed"]), "no Dash outside a fight")


static func _test_steady_aim(t: Node) -> void:
	_arena_at(["rogue", "fighter"], 3)
	var r := _hero(0)
	var mid := CombatTests._creature("bandit", Vector2i(10, 12), true, 500)
	CombatTests._fight(r["id"])
	GameState.handle_intent(1, {"type": "steady_aim", "actor": r["id"]})
	t.check(r["steady_aim"] and int(r["moves_left"]) == 0 and not r["has_bonus_action"] and r["has_action"], "Steady Aim: a bonus action, Speed 0, Advantage waiting")
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "ranged", "actor": r["id"], "target": mid})
	var shot := _last("ranged_attack")
	t.check(_count("ranged_attack", seq) == 1 and int(shot["mode"]) == 1 and shot["rolls"].size() == 2 and "Steady Aim" in shot["reasons"] and not r["steady_aim"],
		"the shot rolls with Advantage, then it's used up (%s)" % str(shot))
	t.check(not shot["hit"] or int(shot["sneak_attack"]) > 0, "Advantage alone allows Sneak Attack (no ally next to the target)")
	# refused after moving, and for a level-2 Rogue
	CombatTests._fight(r["id"])
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.UP, "actor": r["id"]})
	GameState.handle_intent(1, {"type": "steady_aim", "actor": r["id"]})
	t.check(not r["steady_aim"] and r["has_bonus_action"], "Steady Aim only before moving")
	# Advantage and Disadvantage cancel: a foe within 5 feet
	r["pos"] = FAR + Vector2i(2, 12)
	var near := CombatTests._creature("bandit", Vector2i(2, 11), true, 500)
	CombatTests._fight(r["id"])
	GameState.handle_intent(1, {"type": "steady_aim", "actor": r["id"]})
	GameState.handle_intent(1, {"type": "ranged", "actor": r["id"], "target": mid})
	t.check(int(_last("ranged_attack")["mode"]) == 0, "Steady Aim's Advantage cancels a nearby foe's Disadvantage (%s; %s)" % [str(_last("ranged_attack")), str(GameState.log_entries.slice(-3).map(func(e): return e["text"]))])
	# in melee too
	CombatTests._fight(r["id"])
	GameState.handle_intent(1, {"type": "steady_aim", "actor": r["id"]})
	seq = GameState.event_seq
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.UP, "actor": r["id"]})
	var blow := _last("attack")
	t.check(_count("attack", seq) == 1 and int(blow.get("mode", 0)) == 1 and blow["rolls"].size() == 2, "a melee blow after Steady Aim has Advantage")
	_arena_at(["rogue"], 2)
	CombatTests._creature("bandit", Vector2i(10, 12), true, 500)
	CombatTests._fight(_hero(0)["id"])
	GameState.handle_intent(1, {"type": "steady_aim", "actor": _hero(0)["id"]})
	t.check(not _hero(0)["steady_aim"], "a level-2 Rogue has no Steady Aim")
	t.check(near != "", "a foe nearby")


static func _test_sneak_attack_dice(t: Node) -> void:
	var r := Character.build({"class": "rogue"})
	r.merge(Character.level_state(r))
	var want := {1: "1d6", 2: "1d6", 3: "2d6", 4: "2d6", 5: "3d6"}
	for lv in want:
		_raise(r, lv)
		t.check(Character.sneak_attack_dice(r) == want[lv] and Character.sneak_attack_dice(r, true) == want[lv], "a level-%d Rogue's Sneak Attack: %s" % [lv, want[lv]])
	t.check(Character.sneak_attack_dice(Character.build({"class": "fighter"})) == "", "a Fighter has none")


static func _test_uncanny_dodge(t: Node) -> void:
	_arena_at(["rogue"], 5)
	var r := _hero(0)
	var mid := CombatTests._creature("bandit", Vector2i(3, 12), true, 500)
	var m: Dictionary = GameState.monsters[mid]
	m["attack_bonus"] = 100
	r["hp"] = 100
	r["max_hp"] = 100
	var seq := GameState.event_seq
	GameState._monster_attacks(m, r)
	var dodge := _last("uncanny_dodge")
	@warning_ignore("integer_division")
	var half := int(dodge.get("before", 0)) / 2
	t.check(_count("uncanny_dodge", seq) == 1 and int(dodge["damage"]) == half and int(r["hp"]) == 100 - half and not r["has_reaction"] and int(_last("attack")["damage"]) == half,
		"Uncanny Dodge: a hit's damage is halved, rounded down, with the Reaction (%s)" % str(dodge))
	var hp := int(r["hp"])
	GameState._monster_attacks(m, r)
	t.check(_count("uncanny_dodge", seq) == 1 and int(r["hp"]) == hp - int(_last("attack")["damage"]), "the Reaction is spent: the next hit lands whole")
	r["has_reaction"] = true
	t.check(GameState._uncanny_dodge(r, m, 7) == 3 and not r["has_reaction"], "7 damage becomes 3")
	r["has_reaction"] = true
	r["pos"] = FAR + Vector2i(30, 2)   # behind the wall: the attacker isn't seen
	t.check(GameState._uncanny_dodge(r, m, 8) == 8 and r["has_reaction"], "an attacker it can't see: no dodge")
	_arena_at(["rogue"], 4)
	var r4 := _hero(0)
	var m4: Dictionary = GameState.monsters[CombatTests._creature("bandit", Vector2i(3, 12), true, 500)]
	t.check(GameState._uncanny_dodge(r4, m4, 8) == 8 and r4["has_reaction"], "a level-4 Rogue has no Uncanny Dodge")


static func _test_divine_spark(t: Node) -> void:
	_arena_at(["cleric", "fighter"], 2)
	var c := _hero(0)
	var f := _hero(1)   # at (4, 12): 2 squares away
	t.check(int(c["channel_divinity"]) == 2 and Character.channel_divinity_max(c) == 2, "a level-2 Cleric has two Channel Divinity uses")
	f["hp"] = 3
	t.check(GameState.divine_spark_target(c) == f["id"], "the class key picks the hurt ally")
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "divine_spark", "actor": c["id"], "target": f["id"]})
	var heal := _last("healed")
	t.check(int(c["channel_divinity"]) == 1 and _count("divine_spark", seq) == 1 and heal["item_id"] == "divine_spark" and int(f["hp"]) == 3 + int(heal["amount"]) and int(heal["amount"]) >= 1,
		"Divine Spark heals 1d8 + Wisdom (out of a fight it's free of the action) (%s)" % str(heal))
	# a dying ally, in a fight: back on their feet, with the action
	var mid := CombatTests._creature("bandit", Vector2i(10, 12), true, 500)
	CombatTests._fight(c["id"])
	f["hp"] = 0
	GameState.handle_intent(1, {"type": "divine_spark", "actor": c["id"]})
	t.check(int(f["hp"]) > 0 and not c["has_action"] and int(c["channel_divinity"]) == 0, "in a fight it takes the action; a dying ally gets up")
	GameState.handle_intent(1, {"type": "divine_spark", "actor": c["id"], "target": mid})
	t.check(int(GameState.monsters[mid]["hp"]) == 500, "no use left: refused")
	# harm: a Constitution save, half on a success
	c["channel_divinity"] = 2
	CombatTests._fight(c["id"])
	seq = GameState.event_seq
	GameState.monsters[mid]["pos"] = FAR + Vector2i(6, 12)
	GameState._rebuild_indexes()
	GameState.handle_intent(1, {"type": "divine_spark", "actor": c["id"], "target": mid})
	var sv := _last("save")
	t.check(_count("save", seq) == 1 and sv["with"] == "divine_spark" and sv["ability"] == "con" and int(sv["dc"]) == 8 + 2 + Rules.ability_modifier(int(c["abilities"]["wis"]))
		and int(GameState.monsters[mid]["hp"]) == 500 - int(sv["damage"]), "Divine Spark at a foe: a Constitution save against the spell save DC (%s)" % str(sv))
	# range: 30 feet = 6 squares, in sight
	CombatTests._fight(c["id"])
	f["hp"] = 1
	f["pos"] = FAR + Vector2i(30, 12)
	GameState.handle_intent(1, {"type": "divine_spark", "actor": c["id"], "target": f["id"]})
	t.check(int(f["hp"]) == 1 and c["has_action"], "beyond 30 feet: refused")
	_arena_at(["cleric"], 1)
	_hero(0)["hp"] = 1
	GameState.handle_intent(1, {"type": "divine_spark", "actor": _hero(0)["id"]})
	t.check(int(_hero(0)["hp"]) == 1, "a level-1 Cleric has no Channel Divinity")


static func _test_scholar_and_potent_cantrip(t: Node) -> void:
	var w := Character.build({"class": "wizard"})
	w.merge(Character.level_state(w))
	t.check(w["expertise"].is_empty(), "a level-1 Wizard has no Expertise")
	_raise(w, 2)
	t.check(w["expertise"].size() == 1 and str(w["expertise"][0]) in Character.feature("scholar").skills and str(w["expertise"][0]) in w["skills"],
		"Scholar: Expertise in one of its proficient scholarly skills (%s)" % str(w["expertise"]))
	t.check(Rules.skill_proficiency(w, str(w["expertise"][0])) == 4, "Expertise doubles the Proficiency Bonus")
	# Potent Cantrip: a level-3 Wizard's Fire Bolt that misses still deals half
	_arena_at(["wizard"], 3)
	var wz := _hero(0)
	var mid := CombatTests._creature("bandit", Vector2i(10, 12), true, 500)
	GameState.monsters[mid]["ac"] = 99
	var hits := 0
	var halves := 0
	for i in 12:
		CombatTests._fight(wz["id"])
		var before := int(GameState.monsters[mid]["hp"])
		GameState.handle_intent(1, {"type": "ranged", "actor": wz["id"], "target": mid})
		var ev := _last("ranged_attack")
		if ev["hit"]:
			hits += 1
		elif ev.get("potent", false):
			halves += 1
			t.check(before - int(GameState.monsters[mid]["hp"]) == int(ev["damage"]) and int(ev["damage"]) <= 5, "Potent Cantrip: a miss deals half (1d10 / 2 = %d)" % int(ev["damage"]))
	t.check(halves + hits == 12 and halves >= 10, "every miss of a level-3 Wizard deals half (%d of 12)" % halves)
	_arena_at(["wizard"], 2)
	var mid2 := CombatTests._creature("bandit", Vector2i(10, 12), true, 500)
	GameState.monsters[mid2]["ac"] = 99
	CombatTests._fight(_hero(0)["id"])
	GameState.handle_intent(1, {"type": "ranged", "actor": _hero(0)["id"], "target": mid2})
	var miss := _last("ranged_attack")
	t.check(miss["hit"] or (int(miss["damage"]) == 0 and not miss.get("potent", false)), "a level-2 Wizard's miss deals nothing")


static func _test_level_rest(t: Node) -> void:
	_arena_at(["fighter", "cleric"], 2)
	var f := _hero(0)
	var c := _hero(1)
	f["action_surge"] = 0
	c["channel_divinity"] = 0
	t.check(GameState.rest_problem() == "", "spent feature uses are reason enough to rest (%s)" % GameState.rest_problem())
	GameState.handle_intent(1, {"type": "rest", "actor": f["id"]})
	t.check(int(f["action_surge"]) == 1 and int(c["channel_divinity"]) == 1, "a short rest: Action Surge back, one Channel Divinity back")
	t.check(_last("feature_back").has("feature"), "a feature_back event says so")
	GameState.handle_intent(1, {"type": "rest", "actor": f["id"]})
	t.check(int(c["channel_divinity"]) == 2, "another rest: the second use")
	# level-ups give the new uses at once
	_arena_at(["fighter"], 3)
	var f3 := _hero(0)
	f3["second_wind"] = 1
	f3["xp"] = 2700
	Character.level_up(f3)
	t.check(int(f3["second_wind"]) == 2 and Character.second_wind_max(f3) == 3, "level 4: a third Second Wind use, ready at once (1 left + 1 new)")


static func _test_level_ownership(t: Node) -> void:
	_arena_at(["fighter", "rogue", "cleric"], 3)
	var f := _hero(0)
	var r := _hero(1)
	var c := _hero(2)
	r["owner"] = 2
	CombatTests._creature("bandit", Vector2i(3, 12), true, 500)
	CombatTests._fight(r["id"])
	# not your hero
	GameState.handle_intent(1, {"type": "steady_aim", "actor": r["id"]})
	GameState.handle_intent(1, {"type": "dash", "actor": r["id"]})
	t.check(not r["steady_aim"] and r["has_bonus_action"] and int(r["moves_left"]) == int(r["speed"]), "another peer's Rogue: its owner's intents only")
	# not your turn
	f["has_action"] = false
	GameState.handle_intent(1, {"type": "action_surge", "actor": f["id"]})
	c["hp"] = 1
	GameState.handle_intent(1, {"type": "divine_spark", "actor": c["id"], "target": c["id"]})
	t.check(int(f["action_surge"]) == 1 and not f["has_action"] and int(c["hp"]) == 1, "Action Surge and Divine Spark only on your own turn in a fight")
	GameState.handle_intent(2, {"type": "steady_aim", "actor": r["id"]})
	t.check(r["steady_aim"], "the owner may")
	# the dying can't
	CombatTests._fight(c["id"])
	c["hp"] = 0
	GameState.handle_intent(1, {"type": "divine_spark", "actor": c["id"], "target": c["id"]})
	t.check(int(c["channel_divinity"]) == 2, "a dying Cleric can't call on Divine Spark")


static func _test_class_keys(t: Node) -> void:
	_arena_at(["fighter", "rogue", "cleric", "wizard"], 3)
	var types := func(slot: int) -> Array: return GameState.player_order.map(func(id): return GameState.class_action_intent(GameState.players[id], slot)["type"])
	t.check(types.call(1) == ["second_wind", "steady_aim", "divine_spark", "second_wind"], "C: Second Wind, Steady Aim, Divine Spark (a Wizard is told it has none) (%s)" % str(types.call(1)))
	t.check(types.call(2) == ["action_surge", "dash", "turn_undead", "dash"], "V: Action Surge for the Fighter, Turn Undead for the Cleric (0.8.0), Dash for the rest (%s)" % str(types.call(2)))
	_hero(3)["hp"] = 2
	t.check(GameState.class_action_intent(_hero(2), 1).get("target", "") == _hero(3)["id"], "the Cleric's key aims Divine Spark at the most hurt ally in reach")
	var b: Dictionary = InputBindings.bindings
	t.check(b.has("class_action_2") and "key:V" in b["class_action_2"], "class_action_2 is bound to V")
	t.check(InputBindings.help_text().contains("C/V: class"), "the help line names both class keys")
	_arena_at(["fighter"], 1)
	t.check(GameState.class_action_intent(_hero(0), 2)["type"] == "dash", "a level-1 Fighter's V dashes (no Action Surge yet)")


static func _test_restart_and_budget(t: Node) -> void:
	_arena_at(["fighter", "wizard"], 4)
	var party := GameState.party_for_restart([])
	GameState.new_game_with_party(77, party)
	t.check(GameState.player_order.all(func(id): return int(GameState.players[id]["level"]) == 1 and int(GameState.players[id]["xp"]) == 0),
		"a new delve starts every hero at level 1 again (a roguelite run)")
	t.check(is_equal_approx(GameState.encounter_budget(5, [3, 3, 3]), 3 * 225 * GameData.balance.band_for(5)["share"] * GameData.balance.share_for(3) * GameData.balance.share_for_size(3)),
		"a room's budget follows the heroes' levels (SRD XP Budget per Character, Moderate at level 3: 225)")
	for id in GameState.player_order:
		_raise(GameState.players[id], 3)
	t.check(GameState.party_levels() == ([3, 3] as Array[int]), "party_levels() reads the heroes' levels")



## Encounters at higher party levels (SRD 5.2.1 Gameplay Toolbox, Combat Encounter
## Difficulty): the CR cap rises with the party's (lowest) level, the kind picked spends
## enough of the budget, and from leaders.from_level a room may hold a leader and its
## minions: never over the cap or the group limits, two kinds at most, deterministic.
static func _test_encounters_by_level(t: Node) -> void:
	var b := GameData.balance
	t.check(b.max_cr_by_level.size() >= 5 and b.max_cr_by_level.all(func(c): return true), "max_cr_by_level covers levels 1-5")
	var lvl_ok := true
	for lv in range(1, b.max_cr_by_level.size() + 1):
		lvl_ok = lvl_ok and float(b.max_cr_by_level[lv - 1]) < float(lv)   # Powerful Creatures: below the party's level
	t.check(lvl_ok, "every level's CR cap stays below that level (SRD Troubleshooting: Powerful Creatures)")
	var bad: Array = []
	var mean := {}
	var led := {}
	var groups := {}
	for lv: int in [1, 3, 4, 5]:
		var levels: Array = [lv, lv, lv]
		var most := clampi(b.max_per_character * 3, 1, b.max_group)
		var total := 0
		var n_groups := 0
		var n_led := 0
		var n_full := 0
		for i in 2000:
			var rng := RandomNumberGenerator.new()
			rng.seed = hash("bylevel:%d:%d" % [lv, i])
			var depth := 6
			var g := GameState.roll_monster_group(rng, depth, levels)
			if g.is_empty():
				continue
			n_groups += 1
			var cap := b.max_cr_for(depth, lv)
			var kinds: Array = [g["key"]]
			var n := int(g["count"])
			var xp: int = GameData.monster(g["key"]).xp * n
			if g.has("leader"):
				n_led += 1
				kinds.append(g["leader"])
				n += 1
				xp += GameData.monster(g["leader"]).xp
				if GameData.monster(g["leader"]).cr <= GameData.monster(g["key"]).cr:
					bad.append("level %d: leader %s not stronger than its minions %s" % [lv, g["leader"], g["key"]])
				if lv < b.leader_from_level or g["breather"]:
					bad.append("level %d: a leader where none may be" % lv)
			for k in kinds:
				if GameData.monster(k).cr > cap + 0.0001:
					bad.append("level %d: %s CR %s over the cap %s" % [lv, k, GameData.monster(k).cr, cap])
			if n > most or n < 1 or int(g["xp"]) != xp:
				bad.append("level %d: group of %d (xp %d, field %d)" % [lv, n, xp, int(g["xp"])])
			if xp > float(g["budget"]) + 0.0001 and n > 1:
				bad.append("level %d: %d XP over the budget %s" % [lv, xp, g["budget"]])
			if not g.has("leader") and float(xp) >= b.min_spend_for(lv) * float(g["budget"]) - 0.0001:
				n_full += 1
			total += xp
		mean[lv] = float(total) / maxf(1.0, n_groups)
		led[lv] = float(n_led) / maxf(1.0, n_groups)
		groups[lv] = [n_groups, n_full, n_led]
	t.check(bad.is_empty(), "groups at levels 1-5 keep the CR cap by depth and level, the group limits and the budget %s" % str(bad.slice(0, 4)))
	# the table in docs/DATA.md (Encounters at higher levels): 3 heroes at depths 6 and 12
	var rows: Array[String] = ["| party level | depth | max CR | budget XP | mean group XP | mean creatures | led |", "|---|---|---|---|---|---|---|"]
	for depth: int in [6, 12]:
		for lv in range(1, 6):
			var lvls: Array = [lv, lv, lv]
			var sum_xp := 0
			var sum_n := 0
			var n_g := 0
			var n_l := 0
			for i in 2000:
				var rng := RandomNumberGenerator.new()
				rng.seed = hash("table:%d:%d:%d" % [depth, lv, i])
				var g := GameState.roll_monster_group(rng, depth, lvls)
				if g.is_empty():
					continue
				n_g += 1
				sum_xp += int(g["xp"])
				sum_n += int(g["count"]) + (1 if g.has("leader") else 0)
				n_l += 1 if g.has("leader") else 0
			rows.append("| %d | %d | %s | %.0f | %.0f | %.1f | %d%% |" % [lv, depth, str(snappedf(b.max_cr_for(depth, lv), 0.001)), GameState.encounter_budget(depth, lvls),
				float(sum_xp) / maxf(1.0, n_g), float(sum_n) / maxf(1.0, n_g), roundi(100.0 * n_l / maxf(1.0, n_g))])
	print("  encounters by party level (2000 rooms per row, 3 heroes):\n    " + "\n    ".join(rows))
	t.check(mean[1] < mean[3] and mean[3] < mean[4] and mean[4] < mean[5], "a higher-level party meets more XP of creatures (%s)" % str(mean))
	t.check(led[1] == 0.0 and led[3] == 0.0 and absf(led[5] - b.leader_chance * (1.0 - b.breather_chance)) < 0.08,
		"leaders lead only from level %d, in about %.0f%% of monster rooms (%s)" % [b.leader_from_level, 100 * b.leader_chance * (1.0 - b.breather_chance), str(led)])
	t.check(int(groups[5][1]) >= 0.8 * (int(groups[5][0]) - int(groups[5][2])), "at level 5 most single-kind groups spend the minimum share of the budget (%s)" % str(groups[5]))
	# deterministic, and a party at the leaders' level draws once more (leader or not)
	var same := true
	var draws_ok := true
	for i in 200:
		var r1 := RandomNumberGenerator.new()
		r1.seed = hash("lead:%d" % i)
		var r2 := RandomNumberGenerator.new()
		r2.seed = r1.seed
		same = same and GameState.roll_monster_group(r1, 8, [5, 5]) == GameState.roll_monster_group(r2, 8, [5, 5])
		var r3 := RandomNumberGenerator.new()
		r3.seed = r1.seed
		var g := GameState.roll_monster_group(r3, 8, [5, 5])
		var e := RandomNumberGenerator.new()
		e.seed = r1.seed
		if e.randf() < b.monster_chance:
			var breather := e.randf() < b.breather_chance
			var lead := e.randf() < b.leader_chance and not breather
			e.randi()   # the kind, or the leader
			if lead and g.has("leader"):
				e.randi()   # the minions
		draws_ok = draws_ok and (r3.state == e.state or (not g.has("leader") and r3.state != e.state and _led_fallback(e, r3)))
	t.check(same and draws_ok, "the roll is deterministic per seed and takes its documented draws at level 5")
	# a led room in play: the leader stands among its minions
	GameState.new_game(1234, ["A", "B", "C"], 1)
	for id in GameState.player_order:
		GameState.players[id].merge(Character.level_state(GameState.players[id]), false)
		_raise(GameState.players[id], 5)
	var found := false
	for i in 300:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var g := GameState.roll_monster_group(rng, 6, GameState.party_levels())
		if g.has("leader"):
			found = true
			break
	t.check(found, "a level-5 party meets led groups")


## A led roll whose minions didn't fit falls back to a single kind: one more draw.
static func _led_fallback(e: RandomNumberGenerator, r: RandomNumberGenerator) -> bool:
	e.randi()
	return e.state == r.state

static func _test_level_replays(t: Node) -> void:
	# a bot game with plenty of XP: level-ups and the new features, replayed exactly
	var raw = JSON.parse_string(FileAccess.get_file_as_string(GameData.BALANCE_PATH))
	raw["advancement"]["xp_multiplier"] = 40.0
	var errors: Array[String] = []
	var keep := GameData.balance
	GameData.balance = GameData.Balance.new(GameData._Reader.new(raw, GameData.BALANCE_PATH, errors))
	for mix in [["fighter", "rogue", "cleric"], ["wizard", "fighter"]]:
		var bot := Playtest.new()
		bot.room_goal = 8
		var g := bot.play_game(11, mix)
		var rec := GameState.recording.duplicate(true)
		rec["final_hash"] = GameState.state_hash()
		var r := Replay.run(rec)
		t.check(r["error"] == "" and r["matches"], "a bot game with level-ups (%s) replays exactly (%s)" % ["+".join(mix), r["error"]])
		t.check(int(g["level_ups"]) > 0, "the heroes levelled in it (%d level-ups)" % int(g["level_ups"]))
	GameData.balance = keep


static func _test_level_save_migration(t: Node) -> void:
	GameState.new_game(5151, ["A", "B"], 1, [{"class": "fighter"}, {"class": "cleric"}])   # a real map: a save rebuilds it
	for id in GameState.player_order:
		_raise(GameState.players[id], 3)
	var f := _hero(0)
	f["action_surge"] = 0
	var h := GameState.state_hash()
	var good: Dictionary = {"format": SaveGame.FORMAT, "generator_version": GameData.dungeon.generator_version, "data_fingerprint": GameData.fingerprint, "state": GameState.to_save()}
	var loaded := SaveGame.check(good.duplicate(true))
	t.check(loaded["error"] == "" and GameState.load_save(loaded["data"]["state"]) == "" and GameState.state_hash() == h, "a levelled party saves and loads back identically")
	t.check(int(GameState.players[GameState.player_order[0]]["level"]) == 3 and int(GameState.players[GameState.player_order[0]]["action_surge"]) == 0, "levels and spent uses are kept")
	# a format-7 save: heroes without xp or feature uses
	GameState.new_game(5152, ["A", "B"], 1, [{"class": "fighter"}, {"class": "rogue"}])
	var state := GameState.to_save().duplicate(true)
	for id in state["players"]:
		for k in ["xp", "action_surge", "channel_divinity", "attacks_left", "steady_aim"]:
			state["players"][id].erase(k)
	var old: Dictionary = {"format": 7, "generator_version": GameData.dungeon.generator_version, "data_fingerprint": GameData.fingerprint, "state": state.duplicate(true)}
	var m := SaveGame.check(old)
	t.check(m["error"] == "" and int(m["data"]["format"]) == SaveGame.FORMAT, "a format-7 save migrates to %d (%s)" % [SaveGame.FORMAT, m["error"]])
	var mh: Dictionary = m["data"]["state"]["players"].values()[0]
	t.check(int(mh["xp"]) == 0 and int(mh["level"]) == 1 and int(mh["attacks_left"]) == 0 and mh["steady_aim"] == false and mh.has("action_surge"), "old heroes: level 1, 0 XP, the new keys (%s)" % str(mh.keys()))
	t.check(GameState.load_save(m["data"]["state"]) == "", "and it loads")
	# a replay that starts from an old save (no migration on that path): load_save fills the keys
	t.check(GameState.load_save(state.duplicate(true)) == "" and GameState.players.values().all(func(p): return p.has("xp") and p.has("attacks_left")),
		"load_save() fills in the level keys for replays from old saves")


static func _test_level_presentation(t: Node) -> void:
	var ev := {"type": "level_up", "actor": "h1", "level": 3}
	t.check(AudioDirector.sound_for(ev, true) == (["level_up_3", "level_up"] as Array[String]), "level_up sounds: level_up_<n>, then level_up (silence if neither file is there)")
	for type in ["action_surge", "dash", "steady_aim", "divine_spark", "uncanny_dodge"]:
		t.check(AudioDirector.sound_for({"type": type, "actor": "h1"}, true) == ([type] as Array[String]), "%s plays its own sound by name" % type)
	t.check(AudioDirector.sound_for({"type": "feature_back", "feature": "action_surge"}, true) == (["action_surge_back", "second_wind_back"] as Array[String]), "a feature back: <feature>_back, then second_wind_back")
	var p := Presenter.new()
	p.visual["h1"] = Vector2(3, 3)
	p._finish(ev)
	t.check(p.floaters.any(func(f): return f["text"] == "Level 3!") and p.rings.size() >= 2 and p.flashes.has("h1"), "the level-up flourish: gold rings, a flash and \"Level 3!\"")
	var e := {"name": "Ann", "title": "Human Fighter", "hp": 12, "max_hp": 19, "ac": 17, "hit_dice": 2, "level": 2, "xp": 420, "xp_next": 900,
		"uses": ["Action Surge 1/1"], "potions": 2, "potion_name": "a potion of healing", "second_wind": 2, "second_wind_max": 2}
	t.check(Hud.name_text(e) == "Ann, Human Fighter  ·  level 2", "HUD name line: the level (%s)" % Hud.name_text(e))
	t.check(Hud.gear_text(e).begins_with("XP 420/900  ·  2 × potion of healing") and not Hud.stats_text(e).contains("XP"), "HUD second line: XP toward the next level first (%s)" % Hud.gear_text(e))
	e["level"] = 5
	e["xp_next"] = -1
	t.check(Hud.xp_text(e) == "XP 420", "at level 5: just the XP")
	t.check(Hud.xp_text({"hp": 1}) == "", "no XP shown for an entry without it")
	t.check(Hud.gear_text(e).contains("Action Surge 1/1"), "HUD gear line: feature uses (%s)" % Hud.gear_text(e))
	t.check(OfflineProvider.narrate({"kind": "level_up", "text": "Ann reaches level 2."}, null, null) != "" and not OfflineProvider.narrate({"kind": "level_up", "text": "x"}, null, null).contains("(The offline"),
		"the offline storyteller has a line for a level-up")
