class_name ChargenTests
extends RefCounted
## Tests for character creation by hand (roadmap M1): the SRD 5.2.1 rules a hand-picked
## choice must follow (Point Cost, the standard array in any order, the background's
## increase, class / species / Skilled skill picks, Versatile, Expertise, starting
## equipment), per-field clamping of hostile choices (a fuzz of random dicts), old
## choices unchanged, replays, saves, restarts and hellos with hand-picked heroes, and
## the HeroCreator screen (layout at every size and scale, keyboard only, settings).
## Run from test_main.gd: await ChargenTests.run(self). `t` is the test node.

const UI_SIZES := [Vector2(1280, 720), Vector2(1706, 720), Vector2(1280, 1024), Vector2(1600, 900)]   # as test_main.gd
const UI_SCALES := [0.75, 1.0, 1.5, 2.0]
const FIGHTER_PB := {"class": "fighter", "species": "human", "background": "soldier", "method": "pointbuy",
	"scores": {"str": 15, "dex": 14, "con": 14, "int": 8, "wis": 10, "cha": 8}}


static func run(t: Node) -> void:
	_test_chargen_data(t)
	_test_point_buy(t)
	_test_standard_array_any_order(t)
	_test_background_increase(t)
	_test_skill_picks(t)
	_test_feats_and_expertise(t)
	_test_equipment(t)
	_test_old_choices_unchanged(t)
	_test_used_up_skill_list(t)
	_test_fuzzed_choices(t)
	_test_custom_heroes_replay_and_save(t)
	_test_custom_hello(t)
	await _test_creator_screen(t)
	await _test_creator_layout(t)
	await _test_creator_keyboard(t)


# --- data -------------------------------------------------------------------------------

static func _test_chargen_data(t: Node) -> void:
	var h: GameData.HeroRules = GameData.heroes
	t.check(h.point_buy_budget == 27 and h.point_costs == {8: 0, 9: 1, 10: 2, 11: 3, 12: 4, 13: 5, 14: 7, 15: 9},
		"SRD 5.2.1 Point Cost: 27 points, 8 to 15 cost 0, 1, 2, 3, 4, 5, 7, 9")
	t.check(Character.point_cost({"str": 15, "dex": 14, "con": 13, "int": 12, "wis": 10, "cha": 8}) == 27, "the standard array is worth exactly 27 points")
	var f: GameData.HeroClass = GameData.classes["fighter"]
	t.check(f.kits.keys() == ["a", "b"] and f.kits["b"].weapon == "scimitar" and f.kits["b"].armor == "studded_leather" and f.kits["b"].ranged == "longbow",
		"Fighter: starting equipment A or B (B: Studded Leather Armor, Scimitar, Longbow)")
	for id in ["rogue", "cleric", "wizard"]:
		t.check(GameData.classes[id].kits.keys() == ["a"], "%s: one kit (the gold option is left out)" % id)
	t.check(GameData.weapons["longbow"].normal_range == 150 and GameData.weapons["longbow"].long_range == 600 and GameData.weapons["longbow"].damage == "1d8", "Longbow 1d8, 150/600 ft")
	t.check(GameData.weapons["scimitar"].finesse and GameData.armor["studded_leather"].base == 12 and GameData.armor["studded_leather"].dex_max == -1, "Scimitar finesse; Studded Leather 12 + Dex")
	t.check(GameData.species["human"].feat_choices == ["skilled", "alert", "savage_attacker"] and GameData.species["elf"].feat_choices.is_empty(), "Versatile: the Human picks among the Origin feats the engine plays")
	t.check(GameData.feats["skilled"].repeatable and not GameData.feats["alert"].repeatable and not GameData.feats["savage_attacker"].repeatable, "SRD: only Repeatable feats can be taken twice")
	# broken kit references are reported and fall back
	var errs: Array[String] = []
	var data := {"name": "K", "note": "", "hit_die": 8, "abilities": {"str": 15, "dex": 14, "con": 13, "int": 12, "wis": 10, "cha": 8},
		"ability_priority": ["str", "dex", "con", "int", "wis", "cha"], "skill_choices": [], "skill_count": 0, "skill_preference": [],
		"expertise_count": 0, "weapon": "dagger", "armor": "", "shield": false, "armored_ac_bonus": 0, "sneak_attack": "", "ranged": "", "spellcasting": "",
		"second_wind": {"uses": 0, "heal": "1d10"}, "suggested_species": "elf", "suggested_background": "sage",
		"equipment_options": {"b": {"name": "Bad", "weapon": "laser", "armor": "mithral", "shield": false, "ranged": "mace"}, "a": {"name": "x", "weapon": "dagger", "armor": "", "shield": false, "ranged": ""}}}
	var c := GameData.HeroClass.new(GameData._Reader.new(data, "h.json: classes.k", errs))
	t.check(c.kits.keys() == ["a", "b"] and "option ids are short and 'a' is the class's own kit" in "\n".join(errs), "an equipment option can't replace option A")
	t.check(GameData.load_all().is_empty(), "the shipped data still loads cleanly")


# --- ability scores ----------------------------------------------------------------------

static func _test_point_buy(t: Node) -> void:
	var b := Character.build(FIGHTER_PB)
	t.check(b["abilities"] == {"str": 16, "dex": 14, "con": 16, "int": 8, "wis": 10, "cha": 8}, "point buy 15/14/14/8/10/8 plus Soldier's best increase (+2 Con, +1 Str: two modifiers up): %s" % str(b["abilities"]))
	t.check(b["hp"] == 13 and b["ac"] == 17 and b["attack_bonus"] == 5 and b["choice"]["method"] == "pointbuy", "a point-buy Fighter: HP 13, AC 17, +5, and the hero keeps its choice")
	var all_15 := {"class": "fighter", "method": "pointbuy", "scores": {"str": 15, "dex": 15, "con": 15, "int": 8, "wis": 8, "cha": 8}}
	t.check(Character.choice(all_15).get("method") == "pointbuy", "three 15s and three 8s cost exactly 27")
	var cases := {
		"over the budget (28)": {"str": 15, "dex": 15, "con": 15, "int": 9, "wis": 8, "cha": 8},
		"a 16": {"str": 16, "dex": 8, "con": 8, "int": 8, "wis": 8, "cha": 8},
		"a 7": {"str": 7, "dex": 15, "con": 15, "int": 8, "wis": 8, "cha": 8},
		"a half point": {"str": 13.5, "dex": 8, "con": 8, "int": 8, "wis": 8, "cha": 8},
		"a missing ability": {"str": 15, "dex": 15, "con": 15, "int": 8, "wis": 8},
		"text": {"str": "15", "dex": 8, "con": 8, "int": 8, "wis": 8, "cha": 8},
	}
	for what in cases:
		var ch := Character.choice({"class": "fighter", "method": "pointbuy", "scores": cases[what]})
		t.check(not ch.has("method") and not ch.has("scores"), "point buy with %s falls back to the suggested scores" % what)
	t.check(Character.choice({"class": "fighter", "method": "pointbuy", "scores": {"str": 13.0, "dex": 13, "con": 13, "int": 13, "wis": 12, "cha": 8}})["scores"]["str"] == 13,
		"a whole number sent as a float (JSON) is a whole number")
	t.check(not Character.choice({"class": "fighter", "scores": all_15["scores"]}).has("scores"), "scores without a method are ignored")
	t.check(not Character.choice({"class": "fighter", "method": "roll", "scores": all_15["scores"]}).has("method"), "an unknown method (rolling is not offered) is ignored")
	# every point-buy assignment within the budget is accepted, every other refused
	var costs: Array = GameData.heroes.point_costs.keys()
	var accepted := 0
	var wrong := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in 600:
		var s := {}
		for a in Rules.ABILITIES:
			s[a] = rng.randi_range(6, 16)
		var cost := Character.point_cost(s)
		var ok: bool = cost >= 0 and cost <= 27
		var kept := Character.choice({"class": "rogue", "method": "pointbuy", "scores": s}).has("scores")
		accepted += 1 if kept else 0
		wrong += 0 if kept == ok else 1
		if kept:
			for a in Rules.ABILITIES:
				wrong += 0 if int(s[a]) in costs else 1
	t.check(wrong == 0 and accepted > 20, "600 random score sets: kept exactly when 8-15 and at most 27 points (%d kept)" % accepted)


static func _test_standard_array_any_order(t: Node) -> void:
	var dump := {"str": 8, "dex": 15, "con": 14, "int": 10, "wis": 13, "cha": 12}
	var ch := Character.choice({"class": "fighter", "species": "elf", "background": "criminal", "method": "array", "scores": dump})
	t.check(ch["method"] == "array" and ch["scores"] == dump, "the standard array in your own order (a Dexterity Fighter)")
	var b := Character.build(ch)
	t.check(int(b["abilities"]["dex"]) >= 15 and b["abilities"]["str"] == 8, "the array goes where you put it, then the background's increase")
	for bad in [{"str": 15, "dex": 15, "con": 13, "int": 12, "wis": 10, "cha": 8}, {"str": 15, "dex": 14, "con": 13, "int": 12, "wis": 10, "cha": 9},
			{"str": 15, "dex": 14, "con": 13, "int": 12, "wis": 10}]:
		t.check(not Character.choice({"class": "fighter", "method": "array", "scores": bad}).has("method"), "not a permutation of 15 14 13 12 10 8: refused (%s)" % str(bad.values()))
	# the class's own assignment by hand builds the suggested hero
	for id in GameData.classes:
		var by_hand := Character.build({"class": id, "method": "array", "scores": GameData.classes[id].abilities})
		var quick := Character.build({"class": id})
		by_hand.erase("choice")
		t.check(by_hand == quick, "%s: assigning the suggested array by hand builds the suggested hero" % id)


static func _test_background_increase(t: Node) -> void:
	var base := {"class": "fighter", "species": "human", "background": "soldier"}
	var opts := Character.increase_options("soldier")
	t.check(opts.size() == 7 and opts.has({"str": 2, "dex": 1}) and opts.has({"str": 1, "dex": 1, "con": 1}), "Soldier: six +2/+1 orders and one +1/+1/+1")
	for inc in opts:
		var ch := Character.choice(base.merged({"increase": inc}))
		t.check(ch.get("increase") == inc, "a valid increase is kept (%s)" % str(inc))
		var b := Character.build(ch)
		var total := 0
		for a in Rules.ABILITIES:
			total += int(b["abilities"][a]) - int(GameData.classes["fighter"].abilities[a])
		t.check(total == 3 and Character.increase_of(ch) == inc, "it adds 3 points where it says (%s)" % str(inc))
	var bad := {"+2 Int (not a Soldier ability)": {"int": 2, "str": 1}, "+3": {"str": 3}, "+2/+2": {"str": 2, "dex": 2},
		"four abilities": {"str": 1, "dex": 1, "con": 1, "int": 1}, "+1 only": {"str": 1}, "zero": {"str": 2, "dex": 1, "con": 0},
		"negative": {"str": 4, "dex": -1}, "a list": [2, 1], "text values": {"str": "2", "dex": "1"}, "int keys": {0: 2, 1: 1}}
	for what in bad:
		t.check(not Character.choice(base.merged({"increase": bad[what]})).has("increase"), "increase with %s falls back to the best one" % what)
	# never above the maximum: with a maximum of 16, +2 on a 15 is refused
	var keep := GameData.heroes.max_ability_score
	GameData.heroes.max_ability_score = 16
	t.check(not Character.choice(base.merged({"increase": {"str": 2, "con": 1}})).has("increase") and Character.choice(base.merged({"increase": {"str": 1, "con": 2}})).has("increase"),
		"no increase may raise a score above the maximum")
	GameData.heroes.max_ability_score = keep
	# a hand-picked increase on hand-picked scores
	var ch := Character.choice(FIGHTER_PB.merged({"increase": {"dex": 2, "con": 1}}))
	t.check(Character.final_abilities(ch) == {"str": 15, "dex": 16, "con": 15, "int": 8, "wis": 10, "cha": 8}, "point buy then +2 Dex +1 Con")


# --- skills, feats, expertise, gear -------------------------------------------------------

static func _test_skill_picks(t: Node) -> void:
	var base := {"class": "fighter", "species": "dwarf", "background": "soldier"}
	var ch := Character.choice(base.merged({"skills": ["history", "insight"]}))
	t.check(ch["skills"] == ["history", "insight"], "the Fighter picks two of its own list")
	var b := Character.build(ch)
	t.check(b["skills"] == ["athletics", "intimidation", "history", "insight"], "the background's two, then the picks (%s)" % str(b["skills"]))
	t.check(Character.choice(base.merged({"skills": ["history", "insight", "survival"]}))["skills"] == ["history", "insight"], "no more than the class's count (2)")
	t.check(Character.choice(base.merged({"skills": ["arcana", "history"]}))["skills"] == ["history"], "a skill not on the class's list is dropped")
	t.check(Character.choice(base.merged({"skills": ["athletics", "history"]}))["skills"] == ["history"], "a skill the background already gives is dropped")
	t.check(Character.choice(base.merged({"skills": ["history", "history"]}))["skills"] == ["history"], "the same skill twice counts once")
	var one := Character.build(base.merged({"skills": ["history"]}))
	t.check(one["skills"].size() == 4 and "history" in one["skills"] and one["skills"][3] == "perception", "a missing pick is filled from the class's preference (%s)" % str(one["skills"]))
	t.check(not Character.choice(base.merged({"skills": "history"})).has("skills") and not Character.choice(base.merged({"skills": []})).has("skills"), "skills must be a list; an empty list means picked for you")
	# Rogue: four picks
	t.check(Character.choice({"class": "rogue", "skills": ["deception", "persuasion", "insight", "athletics", "stealth"]})["skills"] == ["deception", "persuasion", "insight", "athletics"], "the Rogue picks four")
	# Elf: Keen Senses (Insight, Perception or Survival)
	t.check(Character.choice({"class": "wizard", "species": "elf", "species_skills": ["survival"]})["species_skills"] == ["survival"], "Keen Senses: Survival")
	t.check(not Character.choice({"class": "wizard", "species": "elf", "species_skills": ["stealth"]}).has("species_skills"), "Keen Senses offers only Insight, Perception or Survival")
	t.check(not Character.choice({"class": "wizard", "species": "dwarf", "species_skills": ["perception"]}).has("species_skills"), "a Dwarf has no species skill")
	# Human: Skillful (any skill) and Skilled (three of any)
	var hu := Character.choice({"class": "cleric", "species": "human", "background": "acolyte", "skills": ["medicine", "history"],
		"species_skills": ["stealth"], "feat_skills": ["arcana", "nature", "survival"]})
	t.check(hu["species_skills"] == ["stealth"] and hu["feat_skills"] == ["arcana", "nature", "survival"], "Skillful takes any skill, Skilled three")
	var hb := Character.build(hu)
	t.check(hb["skills"] == ["insight", "religion", "medicine", "history", "stealth", "arcana", "nature", "survival"], "a Human Cleric with every skill hand-picked (%s)" % str(hb["skills"]))
	t.check(Character.choice({"class": "cleric", "species": "human", "background": "acolyte", "skills": ["medicine"], "species_skills": ["medicine"]}).get("species_skills", []).is_empty(),
		"a species pick the class pick already took is dropped")
	# a hand-picked species skill beats the class's automatic pick of the same skill
	var pb := Character.build({"class": "fighter", "species": "elf", "background": "soldier", "species_skills": ["perception"]})
	t.check(pb["skills"].count("perception") == 1 and pb["skills"].size() == 5, "the class's automatic picks step around a hand-picked one (%s)" % str(pb["skills"]))


static func _test_feats_and_expertise(t: Node) -> void:
	var alert := Character.choice({"class": "fighter", "species": "human", "background": "soldier", "feat": "alert", "feat_skills": ["arcana"]})
	t.check(alert["feat"] == "alert" and not alert.has("feat_skills"), "Versatile: Alert instead of Skilled (and so no Skilled picks)")
	var b := Character.build(alert)
	t.check(Character.initiative_bonus(b) == 2 + 2 and Character.rerolls_damage(b) and b["skills"].size() == 5, "Alert adds proficiency to Initiative; Savage Attacker still comes from the Soldier")
	t.check(not Character.choice({"class": "rogue", "species": "human", "background": "criminal", "feat": "alert"}).has("feat"), "Alert twice (Criminal and Versatile) is refused: it isn't Repeatable")
	t.check(not Character.choice({"class": "wizard", "species": "human", "feat": "magic_initiate_wizard"}).has("feat"), "Magic Initiate isn't offered until it does something")
	t.check(not Character.choice({"class": "wizard", "species": "elf", "feat": "alert"}).has("feat"), "only a Human has Versatile")
	t.check(not Character.choice({"class": "wizard", "species": "human", "feat": "skilled"}).has("feat"), "picking the suggested feat stores nothing")
	t.check(not Character.choice({"class": "wizard", "species": "human", "feat": "dragon_blood"}).has("feat"), "an unknown feat is dropped")
	# Expertise: two of the Rogue's own skills
	var ex := Character.choice({"class": "rogue", "skills": ["acrobatics", "athletics", "deception", "insight"], "expertise": ["athletics", "sleight_of_hand"]})
	t.check(ex["expertise"] == ["athletics", "sleight_of_hand"], "Expertise in any two of the Rogue's skills")
	var r := Character.build(ex)
	t.check(Rules.skill_proficiency(r, "athletics") == 4 and Rules.skill_proficiency(r, "acrobatics") == 2, "Expertise doubles the proficiency bonus")
	t.check(Character.choice({"class": "rogue", "expertise": ["arcana", "stealth", "perception"]})["expertise"] == ["stealth", "perception"], "Expertise only in skills the hero has, at most two")
	t.check(not Character.choice({"class": "fighter", "expertise": ["athletics"]}).has("expertise"), "a Fighter has no Expertise")


static func _test_equipment(t: Node) -> void:
	var b := Character.build({"class": "fighter", "species": "human", "background": "soldier", "equipment": "b"})
	t.check(b["weapon"] == "scimitar" and b["ac"] == 12 + 2 + 1 and b["damage"] == "1d6+3", "Fighter kit B: Scimitar (finesse), Studded Leather 12 + Dex 2 + Defense (AC %d)" % b["ac"])
	var r := Character.ranged_option(b)
	t.check(r["id"] == "longbow" and r["bonus"] == 2 + 2 and r["damage"] == "1d8+2" and r["normal_ft"] == 150 and r["long_ft"] == 600, "and a Longbow (Dex + proficiency, 150/600 ft)")
	t.check(Character.kit(b).id == "b" and Character.kit(Character.build({"class": "fighter"})).id == "a", "a hero remembers its kit")
	t.check(Character.ranged_option(Character.build({"class": "fighter"})).is_empty(), "kit A has no ranged attack (javelins are not played)")
	t.check(not Character.choice({"class": "rogue", "equipment": "b"}).has("equipment") and not Character.choice({"class": "fighter", "equipment": "a"}).has("equipment"),
		"an option the class lacks, or option A, stores nothing")
	# the kit reaches play: a Fighter with B shoots in a game, ownership as usual
	GameState.new_game(5150, ["Archer"], 1, [{"class": "fighter", "equipment": "b"}])
	var hero: Dictionary = GameState.players[GameState.player_order[0]]
	t.check(Character.ranged_option(hero)["id"] == "longbow" and hero["choice"]["equipment"] == "b", "in a game the hero carries kit B")


# --- old choices, hostile choices -------------------------------------------------------

static func _test_old_choices_unchanged(t: Node) -> void:
	var same := true
	for c in GameData.classes:
		for s in GameData.species:
			for b in GameData.backgrounds:
				var old := {"class": c, "species": s, "background": b}
				var ch := Character.choice(old)
				var hero := Character.build(old)
				same = same and ch == old and not hero.has("choice") and not Character.is_custom(ch)
	t.check(same, "every {class, species, background} clamps to itself and builds a hero without a stored choice (old hashes hold)")
	t.check(Character.choice({"class": "rogue", "nickname": "Pip", "hero_level": 20}) == Character.suggested("rogue"), "unknown keys are ignored")


static func _rand_value(rng: RandomNumberGenerator, depth: int = 0) -> Variant:
	var skills: Array = GameData.skills.keys()
	match rng.randi_range(0, 13 if depth < 2 else 9):
		0: return null
		1: return rng.randi_range(-100, 100)
		2: return rng.randf_range(-50.0, 50.0)
		3: return [INF, -INF, NAN, 1e300][rng.randi_range(0, 3)]
		4: return skills[rng.randi_range(0, skills.size() - 1)]
		5: return "x".repeat(rng.randi_range(0, 4000))
		6: return Rules.ABILITIES[rng.randi_range(0, 5)]
		7: return ["array", "pointbuy", "suggested", "a", "b", "alert", "skilled"][rng.randi_range(0, 6)]
		8: return rng.randi_range(0, 1) == 1
		9: return Vector2i(rng.randi_range(-5, 5), 3)
		10, 11:
			var a: Array = []
			for i in rng.randi_range(0, 40):
				a.append(_rand_value(rng, depth + 1) if rng.randf() < 0.4 else skills[rng.randi_range(0, skills.size() - 1)])
			return a
		_:
			var d := {}
			for i in rng.randi_range(0, 7):
				var k = Rules.ABILITIES[rng.randi_range(0, 5)] if rng.randf() < 0.7 else _rand_value(rng, depth + 1)
				d[k] = rng.randi_range(-3, 18) if rng.randf() < 0.7 else _rand_value(rng, depth + 1)
			return d


## Fisher-Yates on the test's own generator (Array.shuffle() uses the global one, so a
## failing case would not come back on the next run).
static func _shuffle(rng: RandomNumberGenerator, a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = a[i]
		a[i] = a[j]
		a[j] = tmp


## A source whose own skill list earlier picks used up still gives its proficiency: an
## Elf Acolyte Fighter who hand-picks Perception and Survival (Acolyte has Insight) leaves
## Keen Senses nothing of its own, so it takes another skill (found by the fuzzer).
static func _test_used_up_skill_list(t: Node) -> void:
	var b := Character.build({"class": "fighter", "species": "elf", "background": "acolyte", "skills": ["perception", "survival"]})
	t.check(b["skills"].size() == 5 and "perception" in b["skills"] and "survival" in b["skills"] and "insight" in b["skills"],
		"Keen Senses with Insight, Perception and Survival all taken gives another skill (%s)" % str(b["skills"]))


## A few hundred random, broken and half-valid choices: never a crash, always a valid
## level-1 hero, clamping is idempotent and survives the wire (var_to_bytes).
static func _test_fuzzed_choices(t: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261225
	var problems: Array = []
	var custom_kept := 0
	var allowed: Array = ["class", "species", "background"] + Character.CUSTOM_KEYS
	for i in 400:
		var raw := {}
		var ids := [GameData.classes.keys(), GameData.species.keys(), GameData.backgrounds.keys()]
		for j in 3:
			if rng.randf() < 0.8:
				raw[["class", "species", "background"][j]] = ids[j][rng.randi_range(0, ids[j].size() - 1)] if rng.randf() < 0.85 else _rand_value(rng)
		for k in Character.CUSTOM_KEYS:
			if rng.randf() < 0.6:
				raw[k] = _rand_value(rng)
		if rng.randf() < 0.5:   # half-valid: real methods and scores, real skill lists
			raw["method"] = ["array", "pointbuy"][rng.randi_range(0, 1)]
			var arr: Array = GameData.heroes.standard_array.duplicate()
			_shuffle(rng, arr)
			var sc := {}
			for a in Rules.ABILITIES.size():
				sc[Rules.ABILITIES[a]] = arr[a] if raw["method"] == "array" else rng.randi_range(8, 15)
			raw["scores"] = sc
			var opts := Character.increase_options(str(raw.get("background", "soldier")))
			if not opts.is_empty():
				raw["increase"] = opts[rng.randi_range(0, opts.size() - 1)]
			var cls: GameData.HeroClass = GameData.classes.get(str(raw.get("class", "")), GameData.classes["fighter"])
			raw["skills"] = cls.skill_choices.duplicate()
			_shuffle(rng, raw["skills"])
			raw["equipment"] = ["a", "b", "c"][rng.randi_range(0, 2)]
		var ch := Character.choice(raw)
		for k in ch:
			if not k in allowed:
				problems.append("%d: unexpected key %s" % [i, k])
		if Character.is_custom(ch):
			custom_kept += 1
		if Character.choice(ch) != ch:
			problems.append("%d: not idempotent %s" % [i, str(ch)])
		var wire: Dictionary = bytes_to_var(var_to_bytes(ch))
		var b := Character.build(raw)
		if Character.build(wire) != b:
			problems.append("%d: the wire changes the hero" % i)
		var cls: GameData.HeroClass = GameData.classes[ch["class"]]
		var sp: GameData.SpeciesSpec = GameData.species[ch["species"]]
		var extra := 0
		for f in Character._feats_of(ch):
			extra += f.extra_skills
		var want_skills := 2 + cls.skill_count + sp.skill_count + extra
		if b["skills"].size() != want_skills or _dupes(b["skills"]):
			problems.append("%d: %d skills, wanted %d (%s)" % [i, b["skills"].size(), want_skills, str(b["skills"])])
		for s in b["skills"]:
			if not GameData.skills.has(s):
				problems.append("%d: unknown skill %s" % [i, s])
		if b["expertise"].size() != cls.expertise_count or _dupes(b["expertise"]):
			problems.append("%d: expertise %s" % [i, str(b["expertise"])])
		for s in b["expertise"]:
			if not s in b["skills"]:
				problems.append("%d: expertise in a skill the hero lacks" % i)
		var total := 0
		for a in Rules.ABILITIES:
			var v = b["abilities"][a]
			total += int(v)
			if typeof(v) != TYPE_INT or int(v) < 8 or int(v) > GameData.heroes.max_ability_score:
				problems.append("%d: %s = %s" % [i, a, str(v)])
		var base_total := 0
		for a in Rules.ABILITIES:
			base_total += int(Character.base_scores(ch)[a])
		if total - base_total != 3:
			problems.append("%d: the background added %d points" % [i, total - base_total])
		if Character.point_cost(Character.base_scores(ch)) > GameData.heroes.point_buy_budget or Character.point_cost(Character.base_scores(ch)) < 0:
			problems.append("%d: base scores outside the point-buy rules" % i)
		if int(b["hp"]) < 1 or int(b["ac"]) < 5 or Dice.parse(str(b["damage"])).is_empty() or int(b["speed"]) < 1:
			problems.append("%d: hp/ac/damage/speed %s %s %s %s" % [i, b["hp"], b["ac"], b["damage"], b["speed"]])
	t.check(problems.is_empty(), "400 fuzzed choices: always a valid hero, idempotent, the same after the wire %s" % str(problems.slice(0, 5)))
	t.check(custom_kept > 100, "and the half-valid ones keep their hand-picked parts (%d of 400)" % custom_kept)
	t.check(Character.choice({"class": "wizard", "skills": range(100000)}).get("skills", []).is_empty(), "a huge list is cut short, not walked")


static func _dupes(a: Array) -> bool:
	var seen := {}
	for v in a:
		if seen.has(v):
			return true
		seen[v] = true
	return false


# --- games: replays, saves, restarts, hellos ------------------------------------------------

static func _test_custom_heroes_replay_and_save(t: Node) -> void:
	var picks := [FIGHTER_PB.merged({"equipment": "b", "skills": ["acrobatics", "perception"], "feat": "alert"}),
		{"class": "rogue", "species": "elf", "background": "criminal", "method": "array", "scores": {"str": 8, "dex": 15, "con": 14, "int": 10, "wis": 13, "cha": 12},
			"species_skills": ["insight"], "expertise": ["acrobatics", "stealth"], "skills": ["acrobatics", "athletics", "deception", "perception"]}]
	GameState.new_game(8080, ["Ash", "Fen"], 1, picks)
	t.check(GameState.recording["start"]["choices"][0]["equipment"] == "b" and GameState.recording["start"]["choices"][1]["method"] == "array", "the recording's start keeps each hand-picked choice whole")
	GameState.add_player("Late", 7, {"class": "cleric", "species": "human", "method": "pointbuy", "scores": {"str": 14, "dex": 8, "con": 15, "int": 8, "wis": 15, "cha": 10},
		"increase": {"wis": 2, "cha": 1}, "species_skills": ["perception"], "bogus": 1})
	var join: Array = GameState.recording["inputs"].back()
	t.check(join[0] == "join" and join[3]["method"] == "pointbuy" and join[3]["increase"] == {"wis": 2, "cha": 1} and not join[3].has("bogus"), "the join records the clamped hand-picked choice")
	var late: Dictionary = GameState.players[GameState.player_order[2]]
	t.check(late["abilities"]["wis"] == 17 and late["abilities"]["cha"] == 11 and "perception" in late["skills"], "the late joiner is built as picked")
	t._bot_continue(140)
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	var r := Replay.run(rec)
	t.check(r["error"] == "" and r["matches"], "a game with hand-picked heroes replays exactly (%s)" % r["error"])
	t.check(Character.kit(GameState.players[GameState.player_order[0]]).id == "b", "the replayed Fighter has kit B")
	# saves keep the build: same hash after a round trip; kit and feat still work
	var h := GameState.state_hash()
	var good: Dictionary = {"format": SaveGame.FORMAT, "generator_version": GameData.dungeon.generator_version,
		"data_fingerprint": GameData.fingerprint, "state": GameState.to_save()}
	var loaded := SaveGame.check(bytes_to_var(var_to_bytes(good)))
	var owners := {}
	for id in GameState.players:
		owners[id] = GameState.players[id]["owner"]
	var lerr := GameState.load_save(loaded["data"]["state"])
	for id in owners:   # a loaded game is all the local player's (docs/SAVES.md): give the friend's hero back
		GameState.players[id]["owner"] = owners[id]
	t.check(loaded["error"] == "" and lerr == "" and GameState.state_hash() == h, "a save with hand-picked heroes loads back identically")
	var f: Dictionary = GameState.players[GameState.player_order[0]]
	t.check(Character.kit(f).id == "b" and Character.initiative_bonus(f) == Rules.ability_modifier(int(f["abilities"]["dex"])) + 2, "after loading: kit B and Alert still apply")
	# a restart keeps the whole build, for the host's heroes and a friend's
	for id in GameState.player_order:
		GameState.players[id]["dead"] = true
	var party := GameState.party_for_restart([7])
	t.check(party[0]["choice"]["equipment"] == "b" and party[1]["choice"]["method"] == "array" and party[2]["choice"]["method"] == "pointbuy", "a new delve keeps every hand-picked build")
	GameState.new_game_with_party(9, party)
	var again: Dictionary = GameState.players[GameState.player_order[2]]
	t.check(again["abilities"]["wis"] == 17 and again["owner"] == 7 and Character.kit(GameState.players[GameState.player_order[0]]).id == "b", "and builds the same heroes")
	# a hero from a save edited by hand: a broken stored choice can't do anything odd
	var odd: Dictionary = GameState.players[GameState.player_order[0]]
	odd["choice"] = {"equipment": "zz", "feat": "skilled"}
	t.check(Character.kit(odd).id == "a" and Character.initiative_bonus(odd) == Rules.ability_modifier(int(odd["abilities"]["dex"])), "a stored choice with unknown parts falls back (kit A, no Alert)")
	odd["choice"] = "garbage"
	odd.erase("equipped")   # 0.11.0: the choice's kit, not the gear in hand (Inventory.kit_for)
	t.check(Character.kit(odd).id == "a" and Character.ranged_option(odd).is_empty(), "a stored choice that isn't a dictionary is ignored")


static func _test_custom_hello(t: Node) -> void:
	var hero := {"class": "wizard", "species": "dwarf", "background": "soldier", "method": "pointbuy",
		"scores": {"str": 8, "dex": 14, "con": 15, "int": 15, "wis": 10, "cha": 8}, "increase": {"con": 2, "dex": 1}, "skills": ["nature", "religion"]}
	var info := {"name": "Ann", "proto": Net.PROTOCOL, "version": Net.my_version(), "hero": hero}
	var got := Net.hello_choice(bytes_to_var(var_to_bytes(info)))
	t.check(got == Character.choice(hero) and got["method"] == "pointbuy" and got["skills"] == ["nature", "religion"], "the hello carries the whole hand-picked build")
	var hostile := hero.duplicate(true)
	hostile["scores"]["int"] = 18
	hostile["increase"] = {"int": 2, "dex": 1}
	hostile["skills"] = ["arcana", "stealth", "nature", "religion", "history"]
	hostile["equipment"] = "b"
	hostile["expertise"] = ["arcana"]
	var clamped := Net.hello_choice({"name": "Eve", "hero": hostile})
	t.check(not clamped.has("method") and not clamped.has("increase") and clamped["skills"] == ["arcana", "nature"] and not clamped.has("equipment") and not clamped.has("expertise"),
		"a hostile hello: each part that breaks a rule falls back on its own (%s)" % str(clamped))
	GameState.new_game(31337, ["Host"], 1)
	GameState.add_player("Eve", 9, hostile)
	var eve: Dictionary = GameState.players[GameState.player_order[1]]
	t.check(eve["abilities"]["int"] <= 17 and eve["class"] == "Wizard" and eve["choice"]["skills"] == ["arcana", "nature"], "and the host builds a lawful hero from it")


# --- the screen ---------------------------------------------------------------------------

## The creator by its widgets: point buy's live points, swaps in the array, the class's
## skill count, Done / Back / Quick build, and the hero card and settings.
static func _test_creator_screen(t: Node) -> void:
	var cfg := Settings.load_config("user://test_chargen_missing.cfg")
	var title := TitleScreen.new(cfg)
	var frame: Control = t._ui_frame(title, Vector2(1280, 720), 1.0)
	title.show_sub("play")
	title.select_choice({"class": "fighter", "species": "human", "background": "soldier"})
	await t._settle()
	t.check(title.build_label.text.begins_with("Quick build: ") and title.quick_build_button.disabled, "the hero card starts on the quick build")
	title.open_creator()
	var c := title.creator
	await t._settle()
	t.check(c.visible and not title.margin.visible and c.step_id() == "looks" and t.get_viewport().gui_get_focus_owner() == c.looks_picker.options["skin"],
		"Make your hero opens the creator over the page on its first step, Looks, the first list focused")
	c.show_step(HeroCreator._index("abilities"))
	t.check(c.plus_buttons["str"].disabled and c.minus_buttons["str"].disabled and c.points_label.text.contains("suggested"), "on the class suggestion the scores can't be changed")
	c.method_buttons["pointbuy"].button_pressed = true   # a click on Point buy
	t.check(c.current["method"] == "pointbuy" and c.points_label.text.begins_with("Points left: 0 of 27"), "point buy starts from the suggested scores: 27 points spent")
	t.check(c.plus_buttons["str"].disabled and c.plus_buttons["dex"].disabled and not c.minus_buttons["str"].disabled and c.minus_buttons["str"].text == "− 2 pt",
		"with 0 points left plus is greyed out (Str is at 15, Dex 15 costs 2 more); minus shows the points it gives back (%s)" % c.minus_buttons["str"].text)
	c.minus_buttons["str"].pressed.emit()
	c.minus_buttons["str"].pressed.emit()
	t.check(int(c.current["scores"]["str"]) == 13 and c.points_label.text.begins_with("Points left: 4 of 27") and c.score_labels["str"].text == "13", "minus twice: Str 15 -> 13 gives 4 points back (%s)" % c.points_label.text)
	t.check(c.plus_buttons["dex"].text == "+ 2 pt" and c.minus_buttons["int"].disabled, "plus shows its cost; 8 has no minus")
	c._on_score("dex", 15)
	c._on_score("con", 15)
	t.check(c.current["scores"]["dex"] == 15 and c.current["scores"]["con"] == 13, "an unaffordable score is refused and the screen keeps the old one")
	c.method_buttons["array"].button_pressed = true
	c._on_score("str", 15)
	var arr: Array = c.current["scores"].values()
	arr.sort()
	t.check(c.current["method"] == "array" and arr == [8, 10, 12, 13, 14, 15], "standard array: a taken score swaps, so the six stay the array")
	var was_dex := int(c.current["scores"]["dex"])
	var up := c.next_score("dex", 1)
	c.plus_buttons["dex"].pressed.emit()
	arr = c.current["scores"].values()
	arr.sort()
	t.check(int(c.current["scores"]["dex"]) == up and up > was_dex and arr == [8, 10, 12, 13, 14, 15], "standard array: plus swaps with the next score up, still the array")
	# skills: the Fighter's two, then the rest greys out
	c.skill_checks["history"].button_pressed = true
	c.skill_checks["insight"].button_pressed = true
	t.check(c.current["skills"] == ["history", "insight"] and c.skill_checks["survival"].disabled and c.skill_checks["athletics"].disabled, "two Fighter skills picked: the others grey out (and Athletics is the background's)")
	c.skill_checks["history"].button_pressed = false
	t.check(not c.skill_checks["survival"].disabled and c.current["skills"] == ["insight"], "unpicking one frees the rest")
	c.equipment_option.select(1)
	c._changed()
	t.check(c.preview_label.text.contains("Longbow") and c.preview_label.text.contains("Studded Leather"), "the preview shows the kit's weapons and armor")
	t.check(c.feat_skill_pickers.size() == 3, "a Human with Skilled gets three Skilled pickers")
	c.feat_option.select(1)   # Alert
	c._changed()
	t.check(c.current.get("feat") == "alert" and c.feat_skill_pickers.is_empty() and c.preview_label.text.contains("Initiative +4"), "Alert instead: no Skilled pickers, Initiative in the preview")
	var expect := c.current.duplicate(true)
	c._done()
	await t._settle()
	t.check(not c.visible and title.margin.visible and title.my_choice() == expect and title.build_label.text.begins_with("Your build: "), "Done: back on the page, the card shows the hand-picked build")
	t.check(not title.quick_build_button.disabled and t.get_viewport().gui_get_focus_owner() == title.customize_button, "focus back on Customize; Quick build is offered")
	title.pick_background("acolyte")   # Acolyte: Soldier's skill picks still fit, the increase does not
	t.check(title.my_choice()["background"] == "acolyte" and title.my_choice().get("equipment") == "b" and not title.my_choice().has("increase"), "a new background keeps what still fits")
	title.pick_class("rogue")
	t.check(not Character.is_custom(title.my_choice()) and title.my_choice() == Character.suggested("rogue"), "a new class starts from its suggestion")
	title.select_choice(expect)
	title.open_creator()
	c._on_score("str", 8)
	c.close()
	t.check(title.my_choice() == expect, "Back drops the edits")
	title.open_creator()
	c._quick()
	t.check(title.my_choice() == {"class": "fighter", "species": "human", "background": "soldier"} and title.quick_build_button.disabled, "Quick build forgets the hand-picked parts")
	# settings: [player] build is read back on the next start
	cfg.set_value("player", "build", {"method": "array", "scores": {"str": 8, "dex": 15, "con": 14, "int": 10, "wis": 13, "cha": 12}, "equipment": "b"})
	cfg.set_value("player", "class", "fighter")
	var again := TitleScreen.new(cfg)
	t.check(again.my_choice().get("equipment") == "b" and again.my_choice()["scores"]["dex"] == 15, "a saved build comes back on the next start")
	cfg.set_value("player", "build", "not a build")
	var broken := TitleScreen.new(cfg)
	t.check(not Character.is_custom(broken.my_choice()), "a broken saved build is the quick build")
	again.free()
	broken.free()
	frame.queue_free()
	await t._settle()


## The creator fits every window size and UI scale: the buttons on screen, the cards
## inside the panel (no sideways overflow), every control reachable by scrolling.
static func _test_creator_layout(t: Node) -> void:
	var cfg := Settings.load_config("user://test_chargen_missing.cfg")
	var bad: Array = []
	for size in UI_SIZES:
		for scale in UI_SCALES:
			var title := TitleScreen.new(cfg)
			var frame: Control = t._ui_frame(title, size, scale)
			title.show_sub("host")
			title.select_choice({"class": "rogue", "species": "human", "background": "criminal"})   # the most pickers: 4 skills, Skillful, Skilled, Expertise
			await t._settle()
			var area := Rect2(Vector2.ZERO, size)
			for b in [title.customize_button, title.start_button]:
				title.scroll.ensure_control_visible(b)
				await t._settle()
				if not t._inside(b.get_global_rect(), area):
					bad.append("hero card %s at %s x%s: %s" % [b.text, size, scale, b.get_global_rect()])
			title.open_creator()
			var c := title.creator
			await t._settle()
			var where := "%dx%d x%.2f" % [size.x, size.y, scale]
			if not t._inside(c.panel.get_global_rect(), area):
				bad.append("panel at " + where)
			var inner := c.scroll.get_global_rect()
			for i in HeroCreator.STEPS.size():
				if not c.step_open(i):
					continue
				c.show_step(i)
				await t._settle()
				inner = c.scroll.get_global_rect()
				for card in c.cards:
					var r: Rect2 = card.get_global_rect()
					if card.visible and (r.position.x < inner.position.x - 1 or r.end.x > inner.end.x + 1):
						bad.append("step %s overflows sideways at %s" % [HeroCreator.STEPS[i][0], where])
				for f in c._focusables(c.pages[i]):
					c.scroll.ensure_control_visible(f)
					await t.get_tree().process_frame
					if not t._inside(f.get_global_rect(), inner.grow(2)):
						bad.append("can't scroll to a control of step %s at %s" % [HeroCreator.STEPS[i][0], where])
						break
				for b in [c.quick_button, c.back_button, c.next_button, c.done_button]:
					if b.visible and not t._inside(b.get_global_rect(), area):
						bad.append("%s off screen on step %s at %s" % [b.text, HeroCreator.STEPS[i][0], where])
			if scale == 1.0 and size == UI_SIZES[0]:
				c.show_step(HeroCreator._index("species"))
				await t._settle()
				var cards: Array = c.species_cards.values()
				if not c.hero_card.is_visible_in_tree() or cards[0].get_global_rect().position.y != cards[2].get_global_rect().position.y:
					bad.append("at 1280x720 the hero card shows beside the step, the species cards three to a row")
			frame.queue_free()
	t.check(bad.is_empty(), "the hero creator fits every window size and UI scale %s" % str(bad.slice(0, 6)))


## The real main scene by keys only: Play -> Customize -> change the method and a score
## -> Done -> Begin the delve: the game's hero is the hand-picked one.
static func _test_creator_keyboard(t: Node) -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	await t._settle()
	main.title.show_sub("play")
	main.title.select_choice({"class": "fighter", "species": "human", "background": "soldier"})
	main.title.focus_first([main.title.customize_button])
	await t._settle()
	t.check(t._focused_text() == "Make your hero...", "the hero card's Make your hero button takes the focus")
	await t._press(KEY_ENTER)
	var c: HeroCreator = main.title.creator
	t.check(c.visible and c.step_id() == "looks" and t.get_viewport().gui_get_focus_owner() == c.looks_picker.options["skin"], "Enter opens the creator on Looks")
	await t._press(KEY_ESCAPE)
	t.check(not c.visible and main.title.mode == "play" and t._focused_text() == "Make your hero...", "Esc in the creator goes back to the hero card (not the title)")
	await t._press(KEY_ENTER)
	for i in 4:
		await t._press(KEY_PAGEDOWN)   # Looks -> Species -> Class -> Background -> Abilities
	t.check(c.step_id() == "abilities" and t.get_viewport().gui_get_focus_owner() == c.method_buttons[""], "PgDn walks the steps: Abilities, its first button focused (%s)" % c.step_id())
	await t._press(KEY_RIGHT)
	await t._press(KEY_RIGHT)
	await t._press(KEY_ENTER)   # Point buy
	t.check(main.title.creator.current.get("method") == "pointbuy", "the method buttons work by keys: point buy (%s)" % str(main.title.creator.current.get("method")))
	for i in 4:   # Strength's minus: down from the method buttons, left from its plus
		var f := t.get_viewport().gui_get_focus_owner()
		if f == c.minus_buttons["str"]:
			break
		await t._press(KEY_LEFT if f == c.plus_buttons["str"] else KEY_DOWN)
	t.check(t.get_viewport().gui_get_focus_owner() == c.minus_buttons["str"], "Down moves to Strength's minus (%s)" % t._focused_text())
	await t._press(KEY_ENTER)
	await t._press(KEY_ENTER)   # 15 -> 13
	t.check(int(main.title.creator.current["scores"]["str"]) == 13, "a score lowered by keys (Str 13: %s)" % str(main.title.creator.current["scores"]["str"]))
	main.title.creator.done_button.grab_focus()
	await t._settle()
	await t._press(KEY_ENTER)
	t.check(not main.title.creator.visible and main.title.my_choice().get("method") == "pointbuy", "Done keeps the build")
	main.title.start_button.grab_focus()
	await t._settle()
	await t._press(KEY_ENTER)
	var hero: Dictionary = GameState.players[GameState.player_order[0]] if not GameState.player_order.is_empty() else {}
	t.check(main.in_game and hero.get("choice", {}).get("method") == "pointbuy" and int(Character.base_scores(hero["choice"])["str"]) == 13, "Begin the delve: the game's hero is the hand-picked one")
	Net.leave()
	main.queue_free()
	await t._settle()
