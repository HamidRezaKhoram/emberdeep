class_name TraitTests
extends RefCounted
## Tests for creature traits and the class features of 0.8.0 track T3 (scripts/core/traits.gd;
## docs/DATA.md "Creature traits", "Weapon Mastery", "Fighting Styles", "Divine Order"): every
## creature trait, every Weapon Mastery property, the Fighting Styles and Divine Orders, Turn
## Undead and Sear Undead, Preserve Life and Disciple of Life, Help, Shove, escaping a grapple,
## surprise; the data checks, ownership, replays and saves. Run from test_main.gd:
## TraitTests.run(self). Uses CombatTests' arena; the creature's saves are forced through its
## `saves` and rolls through a test "d20" provider where a test needs one outcome.

const FAR := CombatTests.FAR


static func run(t: Node) -> void:
	Hooks.reset()
	_test_data(t)
	_test_bad_data(t)
	_test_pack_tactics(t)
	_test_advantage_damage(t)
	_test_nimble_escape(t)
	_test_undead_fortitude(t)
	_test_multiattack_and_typed_damage(t)
	_test_paralysing_claw(t)
	_test_wolf_and_centipede(t)
	_test_grab_and_escape(t)
	_test_stench(t)
	_test_masteries(t)
	_test_cleave_push_topple(t)
	_test_fighting_styles(t)
	_test_divine_orders(t)
	_test_turn_undead(t)
	_test_preserve_life(t)
	_test_help(t)
	_test_shove(t)
	_test_surprise(t)
	_test_ownership(t)
	_test_traits_seen_and_saves(t)
	_test_replays(t)
	Hooks.reset()


static func _hero(i: int) -> Dictionary:
	return CombatTests._hero(i)


static func _last(type: String) -> Dictionary:
	return CombatTests._last(type)


static func _count(type: String, since: int) -> int:
	return CombatTests._count(type, since)


static func _log_has(text: String, last_n: int = 12) -> bool:
	for e in GameState.log_entries.slice(maxi(0, GameState.log_entries.size() - last_n)):
		if text in str(e["text"]):
			return true
	return false


## A test provider that forces every saving throw (`fail`: true fails them, false passes them),
## or every attack roll to hit (`what` "hit") or miss ("miss"). Remove with _unforce().
static func _force(what: String) -> void:
	Hooks.add("d20", "test_force", _forced.bind(what), 1)


static func _forced(_gs: Node, t: Dictionary, what: String) -> void:
	match what:
		"fail_saves":
			if t["test"] == "save":
				t["auto_fail"] = "test"
		"pass_saves":
			if t["test"] == "save":
				t["bonuses"].append({"amount": 100, "why": "test"})
		"hit":
			if t["test"] == "attack":
				t["bonuses"].append({"amount": 100, "why": "test"})
		"miss":
			if t["test"] == "attack":
				t["bonuses"].append({"amount": -100, "why": "test"})
		"advantage":
			if t["test"] == "attack":
				t["advantage"].append("test")


static func _unforce() -> void:
	Hooks.remove("d20", "test_force")


## A monster's turn now (as _advance_turn plays it: turn start, its turn, turn end).
static func _creature_turn(mid: String) -> void:
	var m: Dictionary = GameState.monsters[mid]
	GameState._acting_monster = mid
	if Resolve.turn_start(GameState, mid, m) == "":
		GameState._monster_turn(m)
	if GameState.monsters.has(mid):
		Resolve.turn_end(GameState, mid, m)
	GameState._acting_monster = ""


# --- data -----------------------------------------------------------------------------------

static func _test_data(t: Node) -> void:
	t.check(GameData.errors.is_empty(), "traits data: game data loads without errors (%s)" % str(GameData.errors))
	var undead := []
	for key in GameData.monsters:
		var sp: GameData.MonsterSpec = GameData.monsters[key]
		if sp.ctype == "undead":
			undead.append(key)
		if not sp.attacks.is_empty():
			t.check(int(sp.attacks[0]["attack_bonus"]) == sp.attack_bonus and str(sp.attacks[0]["damage"]) == sp.damage,
				"traits data: %s's first attack is its stat line's" % key)
	undead.sort()
	t.check(undead == ["ghast", "ghoul", "shadow", "skeleton", "specter", "wight", "zombie"], "traits data: the SRD's Undead are typed so (%s)" % str(undead))
	var ghoul := GameData.monster("ghoul")
	t.check(ghoul.multiattack == ["bite", "bite"] and ghoul.damage == "1d6+2" and ghoul.attack("bite")["plus"][0] == {"dice": "1d6", "type": "necrotic"}
		and ghoul.attack("claw")["rider"]["condition"] == "paralyzed" and ghoul.attack("claw")["rider"]["save"] == {"ability": "con", "dc": 10},
		"traits data: the Ghoul's stat block (SRD 5.2.1: Multiattack two Bites, 1d6+2 plus 1d6 necrotic; Claw, DC 10 Con or Paralyzed)")
	t.check(GameData.monster("ghast").multiattack.is_empty() and GameData.monster("ghast").has_trait("stench"), "traits data: the Ghast has no Multiattack, and a Stench")
	t.check(GameData.monster("animated_armor").multiattack == ["slam", "slam"], "traits data: the Animated Armor slams twice")
	t.check(GameData.monster("bugbear_warrior").attack("grab")["rider"]["escape_dc"] == 12, "traits data: the Bugbear's Grab, escape DC 12")
	for key in ["giant_rat", "wolf", "kobold_warrior", "hobgoblin_warrior"]:
		t.check(GameData.monster(key).has_trait("pack_tactics"), "traits data: %s has Pack Tactics (SRD 5.2.1)" % key)
	t.check(GameData.monster("goblin").has_trait("nimble_escape") and GameData.monster("goblin").trait_ids["advantage_damage"]["dice"] == "1d4",
		"traits data: the Goblin's Nimble Escape and 1d4 with Advantage")
	t.check(GameData.monster("zombie").trait_ids["undead_fortitude"] == {"id": "undead_fortitude", "dc": 5, "except": ["radiant"]}, "traits data: Undead Fortitude, DC 5 + damage, not radiant")
	for w in GameData.weapons:
		t.check(GameData.tricks.weapon_mastery.has(w), "traits data: weapon %s has a mastery property" % w)
	t.check(GameData.tricks.weapon_mastery["greatsword"] == "graze" and GameData.tricks.weapon_mastery["shortsword"] == "vex"
		and GameData.tricks.weapon_mastery["longbow"] == "slow" and GameData.tricks.weapon_mastery["mace"] == "sap"
		and GameData.tricks.weapon_mastery["warhammer"] == "push" and GameData.tricks.weapon_mastery["maul"] == "topple"
		and GameData.tricks.weapon_mastery["greataxe"] == "cleave" and GameData.tricks.weapon_mastery["scimitar"] == "nick",
		"traits data: masteries as the SRD 5.2.1 Weapons table gives them")
	t.check(GameData.tricks.mastery_counts["fighter"] == [3, 3, 3, 4, 4] and GameData.tricks.mastery_counts["rogue"] == [2, 2, 2, 2, 2]
		and not GameData.tricks.mastery_counts.has("cleric"), "traits data: Weapon Mastery counts by class and level")
	t.check(GameData.tricks.class_styles["fighter"]["default"] == "defense" and GameData.tricks.class_orders["cleric"]["default"] == "thaumaturge",
		"traits data: a suggested Fighter takes Defense (the SRD's recommendation); a suggested Cleric is a Thaumaturge")
	t.check(Character.feature("turn_undead").played and Character.feature("sear_undead").played and Character.feature("preserve_life").played
		and Character.feature("disciple_of_life").played and not Character.feature("life_domain").played, "traits data: the Cleric's features are played (Life Domain Spells wait for spells)")
	t.check(GameData.tricks.species_size["halfling"] == "small" and GameData.tricks.species_size["dwarf"] == "medium", "traits data: species sizes")


static func _test_bad_data(t: Node) -> void:
	var bad: Array[String] = []
	var sp := GameData.MonsterSpec.new(GameData._Reader.new({"key": "odd", "name": "Odd", "cr": 1, "ac": 10, "hp": "1d6", "speed": 6, "dex": 10, "attack_bonus": 2, "damage": "1d4"}, "m", bad))
	sp.read_traits(GameData._Reader.new({"type": "beast", "size": "colossal", "traits": [{"id": "flies"}, {"id": "advantage_damage", "dice": "x"}],
		"attacks": [{"id": "a", "name": "A", "attack_bonus": 3, "damage": "1d4", "rider": {"condition": "charmed", "until": "never", "sizes": ["vast"]}}],
		"multiattack": ["a", "b"]}, "t", bad))
	var joined := "\n".join(bad)
	t.check("size: 'colossal' is not a size" in joined and "'flies' is not a trait" in joined and "'x' is not a dice expression" in joined, "traits data: a bad size, trait or dice is reported")
	t.check("the first attack must be the stat line's" in joined and "'charmed' is not a condition a rider may give" in joined and "'never' is not one of" in joined
		and "sizes: 'vast' is not known" in joined and "multiattack: 'b' is not one of its attacks" in joined, "traits data: a bad attack, rider or multiattack is reported")
	t.check(sp.size == "medium" and sp.multiattack == ["a"], "traits data: bad entries fall back or are dropped")


# --- creature traits -----------------------------------------------------------------------------

static func _test_pack_tactics(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	var w1 := CombatTests._creature("wolf", Vector2i(3, 12))
	var test := Resolve.attack_test(GameState, GameState.monsters[w1], f, "melee")
	t.check(not "Pack Tactics" in test["advantage"], "Pack Tactics: no ally near the target, no Advantage")
	var w2 := CombatTests._creature("wolf", Vector2i(2, 11))   # diagonal to the hero: within 5 ft
	test = Resolve.attack_test(GameState, GameState.monsters[w1], f, "melee")
	t.check("Pack Tactics" in test["advantage"] and int(test["mode"]) == 1, "Pack Tactics: an ally within 5 ft of the target gives Advantage (SRD 5.2.1)")
	Conditions.apply(GameState, GameState.monsters[w2], "paralyzed", {}, {})
	test = Resolve.attack_test(GameState, GameState.monsters[w1], f, "melee")
	t.check(not "Pack Tactics" in test["advantage"], "Pack Tactics: an Incapacitated ally doesn't count")
	Conditions.remove(GameState, GameState.monsters[w2], "paralyzed")
	var goblin := CombatTests._creature("goblin", Vector2i(3, 11))
	test = Resolve.attack_test(GameState, GameState.monsters[goblin], f, "melee")
	t.check(not "Pack Tactics" in test["advantage"], "Pack Tactics: a creature without it gets none")
	var seq := GameState.event_seq
	CombatTests._fight(f["id"])
	Resolve.monster_melee(GameState, GameState.monsters[w1], f)
	var pts: Array = GameState.recent_events.filter(func(e): return e["type"] == "trait" and e["trait"] == "pack_tactics" and int(e["seq"]) > seq)
	t.check(pts.size() == 1 and pts[0]["first"] and pts[0]["name"] == "Pack Tactics", "Pack Tactics: a trait event, first this delve (%s)" % str(pts))
	seq = GameState.event_seq
	Resolve.monster_melee(GameState, GameState.monsters[w1], f)
	pts = GameState.recent_events.filter(func(e): return e["type"] == "trait" and e["trait"] == "pack_tactics" and int(e["seq"]) > seq)
	t.check(pts.size() == 1 and not pts[0]["first"] and GameState.traits_seen["wolf"].has("pack_tactics"), "Pack Tactics: later events aren't first; the party has seen it")


static func _test_advantage_damage(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	var g := CombatTests._creature("goblin", Vector2i(3, 12))
	var m: Dictionary = GameState.monsters[g]
	var plain := Resolve.extra_damage(GameState, m, f, "melee", {"crit": false, "mode": 0}, "attack")
	var adv := Resolve.extra_damage(GameState, m, f, "melee", {"crit": false, "mode": 1}, "attack")
	t.check(plain["parts"].is_empty() and adv["parts"].size() == 1 and int(adv["total"]) >= 1 and int(adv["total"]) <= 4 and adv["parts"][0]["why"] == "Advantage",
		"Goblin: 1d4 more damage if the attack roll had Advantage, none without (%s)" % str(adv))
	var ranged := Resolve.extra_damage(GameState, m, f, "ranged", {"crit": true, "mode": 1}, "shortbow")
	t.check(ranged["parts"].size() == 1 and int(ranged["total"]) >= 2 and int(ranged["total"]) <= 8, "Goblin: the shortbow too, the die doubled on a crit")
	_force("advantage")
	_force("hit")
	f["ac"] = 10
	CombatTests._fight(f["id"])
	Hooks.add("d20", "test_adv", func(_gs, tt): if tt["test"] == "attack": tt["advantage"].append("test"), 2)
	Resolve.monster_melee(GameState, m, f)
	Hooks.remove("d20", "test_adv")
	_unforce()
	t.check(_log_has("from Advantage"), "Goblin: the log names the extra damage")


static func _test_nimble_escape(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	f["hp"] = 500
	f["max_hp"] = 500
	var g := CombatTests._creature("goblin", Vector2i(3, 12))
	CombatTests._fight(g)
	var seq := GameState.event_seq
	_creature_turn(g)
	var m: Dictionary = GameState.monsters[g]
	var dis := _last("disengage")
	t.check(int(dis.get("seq", 0)) > seq and dis["actor"] == g and Rules.squares_between(m["pos"], f["pos"]) > 1, "Nimble Escape: the Goblin disengages and steps away (%s)" % str(m["pos"] - f["pos"]))
	t.check(_count("opportunity_attack", seq) == 0 and _count("ranged_attack", seq) == 1 and int(_last("ranged_attack")["mode"]) == 0,
		"Nimble Escape: no opportunity attack, then a shot without Disadvantage")
	# a Skeleton (no Nimble Escape) next to a hero fights hand to hand
	var s := CombatTests._creature("skeleton", Vector2i(2, 13))
	seq = GameState.event_seq
	_creature_turn(s)
	t.check(_count("ranged_attack", seq) == 0 and _count("attack", seq) == 1, "Nimble Escape: a creature without it stays and strikes")


static func _test_undead_fortitude(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	var z := CombatTests._creature("zombie", Vector2i(3, 12), true, 5)
	var m: Dictionary = GameState.monsters[z]
	m["saves"] = {"con": 100}
	Resolve.take_damage(GameState, m, 6, "slashing", f)
	t.check(int(m["hp"]) == 1 and _last("save")["with"] == "undead_fortitude" and int(_last("save")["dc"]) == 11, "Undead Fortitude: a Con save (DC 5 + 6 damage) and 1 HP instead")
	m["hp"] = 3
	Resolve.take_damage(GameState, m, 4, "radiant", f)
	t.check(int(m["hp"]) <= 0, "Undead Fortitude: not against Radiant damage")
	m["hp"] = 3
	Resolve.take_damage(GameState, m, 4, "slashing", f, true)
	t.check(int(m["hp"]) <= 0, "Undead Fortitude: not against a Critical Hit")
	m["hp"] = 3
	m["saves"] = {"con": -100}
	Resolve.take_damage(GameState, m, 4, "slashing", f)
	t.check(int(m["hp"]) <= 0 and not _last("save")["success"], "Undead Fortitude: a failed save, it falls")
	var sk := CombatTests._creature("skeleton", Vector2i(5, 12), true, 3)
	Resolve.take_damage(GameState, GameState.monsters[sk], 4, "slashing", f)
	t.check(int(GameState.monsters[sk]["hp"]) <= 0, "Undead Fortitude: a Skeleton has none")


static func _test_multiattack_and_typed_damage(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	f["hp"] = 500
	f["max_hp"] = 500
	f["ac"] = -50
	var a := CombatTests._creature("animated_armor", Vector2i(3, 12))
	CombatTests._fight(a)
	var seq := GameState.event_seq
	_creature_turn(a)
	var attacks: Array = GameState.recent_events.filter(func(e): return e["type"] == "attack" and int(e["seq"]) > seq)
	t.check(attacks.size() == 2 and attacks.all(func(e): return e["with"] == "slam"), "Multiattack: the Animated Armor slams twice in its turn (%d)" % attacks.size())
	var g := CombatTests._creature("ghoul", Vector2i(2, 13))
	GameState._remove_monster(a)
	seq = GameState.event_seq
	_creature_turn(g)
	attacks = GameState.recent_events.filter(func(e): return e["type"] == "attack" and int(e["seq"]) > seq)
	t.check(attacks.size() == 2 and attacks.all(func(e): return e["with"] == "bite"), "Multiattack: a Ghoul alone with its prey bites twice (no ally to exploit a paralysis)")
	t.check(_log_has("from necrotic"), "typed extra damage: the Ghoul's bite adds necrotic damage, named in the log")
	# each part adjusted for its own type: resistance to necrotic halves only that part
	var extra := {"total": 6, "parts": [{"amount": 6, "type": "necrotic", "why": "necrotic"}]}
	f["resistances"] = ["necrotic"]
	var d := Resolve.adjust_parts(GameState, f, GameState.monsters[g], 5, "piercing", extra)
	t.check(int(d["amount"]) == 8 and d["adjust"] == "resisted", "typed extra damage: 5 piercing + 6 necrotic against necrotic resistance is 5 + 3 (%s)" % str(d))
	f.erase("resistances")


static func _test_paralysing_claw(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	f["hp"] = 500
	f["max_hp"] = 500
	f["ac"] = -50
	var g := CombatTests._creature("ghoul", Vector2i(3, 12))
	CombatTests._creature("ghoul", Vector2i(2, 11))   # a pack-mate next to the hero: the Claw pays
	_force("fail_saves")
	CombatTests._fight(g)
	var seq := GameState.event_seq
	_creature_turn(g)
	_unforce()
	var claw := _last("attack")
	t.check(claw["with"] == "claw" and _count("attack", seq) == 1, "Ghoul: with an ally beside the hero it Claws (its own action, no Multiattack)")
	t.check(Conditions.has(f, "paralyzed") and _last("rider_save")["condition"] == "paralyzed" and not _last("rider_save")["success"], "Ghoul's Claw: a failed DC 10 Con save, Paralyzed")
	var test := Resolve.attack_test(GameState, GameState.monsters[g], f, "melee")
	t.check("Paralyzed target" in test["advantage"] and test["auto_crit"] != "", "Paralyzed: attacks have Advantage and a hit within 5 ft is a Critical Hit")
	# its next turn is lost and the condition ends at its end
	GameState.mode = "combat"
	GameState.initiative = [f["id"], _hero(1)["id"]]
	GameState._init_order = {f["id"]: [20, 10], _hero(1)["id"]: [10, 10]}
	GameState.turn_index = 1
	GameState._advance_turn()
	t.check(GameState.current_actor() == _hero(1)["id"] and not Conditions.has(f, "paralyzed"), "Paralyzed: its turn passes, and the condition ends with it")
	# an elf is immune, and so are the Undead
	var elf := _hero(1)
	elf["species"] = "elf"
	elf["ac"] = -50
	elf["hp"] = 500
	_force("fail_saves")
	Resolve.monster_melee(GameState, GameState.monsters[g], elf, false, GameData.monster("ghoul").attack("claw"))
	_unforce()
	t.check(not Conditions.has(elf, "paralyzed"), "Ghoul's Claw: an elf is immune (SRD 5.2.1)")


static func _test_wolf_and_centipede(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	f["hp"] = 500
	f["max_hp"] = 500
	f["ac"] = -50
	var w := CombatTests._creature("wolf", Vector2i(3, 12))
	CombatTests._fight(w)
	for i in 5:
		Resolve.monster_melee(GameState, GameState.monsters[w], f)
		if Conditions.has(f, "prone"):
			break
	t.check(Conditions.has(f, "prone"), "Wolf: a Bite hit knocks a Medium hero Prone")
	t.check("Prone" in Resolve.attack_test(GameState, f, GameState.monsters[w], "melee")["disadvantage"], "Prone: the hero's attacks have Disadvantage")
	CombatTests._fight(f["id"])
	f["moves_left"] = int(f["speed"])
	Resolve.turn_start(GameState, f["id"], f)
	t.check(not Conditions.has(f, "prone") and int(f["moves_left"]) == int(f["speed"]) - int(f["speed"]) / 2, "Prone: standing up at the turn's start costs half the Speed")
	GameState._remove_monster(w)
	var c := CombatTests._creature("giant_centipede", Vector2i(3, 12))
	for i in 5:
		Resolve.monster_melee(GameState, GameState.monsters[c], f)
		if Conditions.has(f, "poisoned"):
			break
	t.check(Conditions.has(f, "poisoned"), "Giant Centipede: a Bite hit Poisons (no save, SRD 5.2.1)")
	t.check("Poisoned" in Resolve.attack_test(GameState, f, GameState.monsters[c], "melee")["disadvantage"], "Poisoned: Disadvantage on attack rolls")
	Resolve.turn_start(GameState, f["id"], f)
	t.check(Conditions.has(f, "poisoned"), "Giant Centipede: the poison outlasts the hero's own turn start")
	Resolve.turn_start(GameState, c, GameState.monsters[c])
	t.check(not Conditions.has(f, "poisoned"), "Giant Centipede: ... and ends at the start of the centipede's next turn")


static func _test_grab_and_escape(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	f["hp"] = 500
	f["max_hp"] = 500
	f["ac"] = -50
	var b := CombatTests._creature("bugbear_warrior", Vector2i(3, 12))
	for i in 5:
		Resolve.monster_melee(GameState, GameState.monsters[b], f)
		if Conditions.has(f, "grappled"):
			break
	t.check(Conditions.has(f, "grappled") and GameState.monsters[b]["grappling"] == f["id"], "Bugbear: a Grab hit grapples (escape DC 12)")
	t.check(Traits.escape_dc(GameState, f) == 12, "Bugbear: the escape DC is the stat block's 12")
	CombatTests._fight(f["id"])
	Resolve.turn_start(GameState, f["id"], f)
	t.check(int(f["moves_left"]) == 0, "Grappled: Speed 0")
	var other := CombatTests._creature("goblin", Vector2i(6, 12))
	t.check("Grappled" in Resolve.attack_test(GameState, f, GameState.monsters[other], "melee")["disadvantage"]
		and not "Grappled" in Resolve.attack_test(GameState, f, GameState.monsters[b], "melee")["disadvantage"], "Grappled: Disadvantage against anyone but the grappler")
	GameState._remove_monster(other)
	# walking away is struggling free: the action, a Strength (Athletics) or Dexterity (Acrobatics) check
	f["abilities"]["str"] = 30
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.UP})
	t.check(_count("escape", seq) == 1 and _last("escape")["success"] and not Conditions.has(f, "grappled") and not f["has_action"]
		and not GameState.monsters[b].has("grappling") and int(f["moves_left"]) > 0, "Grappled: walking tries to escape (the action); free, the Speed is back")
	# the grapple ends when the grappler falls
	for i in 5:
		Resolve.monster_melee(GameState, GameState.monsters[b], f)
		if Conditions.has(f, "grappled"):
			break
	GameState.monsters[b]["hp"] = 0
	GameState._monster_fell_check(GameState.monsters[b])
	Resolve.turn_start(GameState, f["id"], f)
	t.check(not Conditions.has(f, "grappled"), "Grappled: it ends when the grappler is gone")


static func _test_stench(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	var g := CombatTests._creature("ghast", Vector2i(3, 12))
	CombatTests._fight(f["id"])
	_force("fail_saves")
	Resolve.turn_start(GameState, f["id"], f)
	_unforce()
	t.check(Conditions.has(f, "poisoned") and _last("rider_save")["with"] == "stench", "Ghast's Stench: a hero starting its turn within 5 ft fails a DC 10 Con save, Poisoned")
	Conditions.remove(GameState, f, "poisoned")
	_force("pass_saves")
	Resolve.turn_start(GameState, f["id"], f)
	_unforce()
	t.check(not Conditions.has(f, "poisoned") and g in f.get("stench_safe", []), "Ghast's Stench: a success makes the hero safe from it")
	var seq := GameState.event_seq
	Resolve.turn_start(GameState, f["id"], f)
	t.check(_count("rider_save", seq) == 0, "Ghast's Stench: no more saves against that ghast")


# --- Weapon Mastery ------------------------------------------------------------------------------

static func _test_masteries(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue", "cleric"])
	var f := _hero(0)
	var r := _hero(1)
	var c := _hero(2)
	t.check(Character.mastery_of(f, "greatsword") == "graze" and Character.mastery_of(r, "shortsword") == "vex" and Character.mastery_of(r, "shortbow") == "vex",
		"Weapon Mastery: the Fighter's greatsword grazes, the Rogue's shortsword and shortbow vex")
	t.check(Character.mastery_of(c, "mace") == "", "Weapon Mastery: a Cleric has none (SRD 5.2.1: Fighters and Rogues)")
	var m := CombatTests._creature("bandit", Vector2i(3, 12), true, 500)
	# Graze: a miss still deals the Strength modifier
	_force("miss")
	CombatTests._fight(f["id"])
	var before := int(GameState.monsters[m]["hp"])
	Resolve.hero_melee(GameState, f, GameState.monsters[m])
	_unforce()
	var str_mod := Rules.ability_modifier(int(f["abilities"]["str"]))
	t.check(before - int(GameState.monsters[m]["hp"]) == str_mod and _last("mastery")["mastery"] == "graze", "Graze: a greatsword miss deals the Strength modifier (%d)" % str_mod)
	# Vex: a hit gives Advantage on the next attack against that creature, used by it
	r["pos"] = FAR + Vector2i(3, 13)
	_force("hit")
	CombatTests._fight(r["id"])
	Resolve.hero_melee(GameState, r, GameState.monsters[m])
	t.check(typeof(r.get("vex")) == TYPE_DICTIONARY and "Vex" in Resolve.attack_test(GameState, r, GameState.monsters[m], "melee")["advantage"],
		"Vex: the next attack on that creature has Advantage")
	var other := CombatTests._creature("bandit", Vector2i(4, 13), true, 500)
	t.check(not "Vex" in Resolve.attack_test(GameState, r, GameState.monsters[other], "melee")["advantage"], "Vex: not against another creature")
	_unforce()
	_force("miss")
	Resolve.hero_melee(GameState, r, GameState.monsters[m])
	_unforce()
	t.check(not r.has("vex"), "Vex: used by the next attack roll, hit or miss")
	_force("hit")
	Resolve.hero_melee(GameState, r, GameState.monsters[m])
	_unforce()
	Resolve.turn_end(GameState, r["id"], r)
	t.check(r.has("vex"), "Vex: lasts past the end of this turn ...")
	Resolve.turn_end(GameState, r["id"], r)
	t.check(not r.has("vex"), "Vex: ... to the end of the next")
	# Sap and Slow with other weapons (the dev mode's weapon op does this)
	f["weapon"] = "mace"
	f["damage"] = "1d6+3"
	_force("hit")
	Resolve.hero_melee(GameState, f, GameState.monsters[m])
	_unforce()
	t.check(GameState.monsters[m].has("sapped") and "Sapped" in Resolve.attack_test(GameState, GameState.monsters[m], f, "melee")["disadvantage"], "Sap: the creature's next attack roll has Disadvantage")
	Resolve.monster_melee(GameState, GameState.monsters[m], f)
	t.check(not GameState.monsters[m].has("sapped"), "Sap: used by that attack roll")
	f["weapon"] = "club"
	f["damage"] = "1d4+3"
	_force("hit")
	Resolve.hero_melee(GameState, f, GameState.monsters[m])
	_unforce()
	t.check(Traits.creature_speed(GameState, GameState.monsters[m]) == int(GameState.monsters[m]["speed"]) - 2, "Slow: 10 ft off its Speed")
	Resolve.turn_start(GameState, f["id"], f)
	t.check(Traits.creature_speed(GameState, GameState.monsters[m]) == int(GameState.monsters[m]["speed"]), "Slow and Sap: over at the start of the hero's next turn")
	t.check(Character.mastery_of(f, "light_hammer") == "" and Character.mastery_of(f, "dagger") == "", "Nick: not played (no two-weapon fighting yet)")
	f["weapon"] = "greatsword"
	f["damage"] = "2d6+3"


static func _test_cleave_push_topple(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	var a := CombatTests._creature("bandit", Vector2i(3, 12), true, 500)
	var b := CombatTests._creature("bandit", Vector2i(2, 11), true, 500)   # next to the hero and within 5 ft of the first
	f["weapon"] = "greataxe"
	f["damage"] = "1d12+3"
	_force("hit")
	CombatTests._fight(f["id"])
	var seq := GameState.event_seq
	Resolve.hero_melee(GameState, f, GameState.monsters[a])
	var hits: Array = GameState.recent_events.filter(func(e): return e["type"] == "attack" and int(e["seq"]) > seq)
	t.check(hits.size() == 2 and hits[1]["target"] == b and hits[1].get("mastery") == "cleave" and str(f.get("cleave_used", "-")) == Traits.turn_key(GameState), "Cleave: a hit carries on into a second creature")
	t.check(int(hits[1]["damage"]) >= 1 and int(hits[1]["damage"]) <= 12, "Cleave: the weapon's die without the ability modifier (%d)" % int(hits[1]["damage"]))
	seq = GameState.event_seq
	Resolve.hero_melee(GameState, f, GameState.monsters[a])
	t.check(_count("attack", seq) == 1, "Cleave: once a turn")
	_unforce()
	GameState._remove_monster(b)
	# Push: 10 ft straight away
	f["weapon"] = "warhammer"
	f["damage"] = "1d8+3"
	_force("hit")
	var from: Vector2i = GameState.monsters[a]["pos"]
	Resolve.hero_melee(GameState, f, GameState.monsters[a])
	_unforce()
	t.check(GameState.monsters[a]["pos"] == from + Vector2i(2, 0) and _last("mastery")["mastery"] == "push", "Push: the warhammer drives it 10 ft straight back")
	var ogre := CombatTests._creature("ogre", Vector2i(4, 13), true, 500)
	t.check(Traits.size_of(GameState, GameState.monsters[ogre]) == "large", "Push: an Ogre is Large (still pushable)")
	# Topple: a Con save or Prone
	GameState.move_monster(a, f["pos"] + Vector2i(1, 0))
	f["weapon"] = "maul"
	f["damage"] = "2d6+3"
	GameState.monsters[a]["saves"] = {"con": -100}
	_force("hit")
	Resolve.hero_melee(GameState, f, GameState.monsters[a])
	_unforce()
	t.check(Conditions.has(GameState.monsters[a], "prone") and _last("save")["with"] == "topple"
		and int(_last("save")["dc"]) == 8 + Rules.ability_modifier(int(f["abilities"]["str"])) + 2, "Topple: a failed Con save (DC 8 + Str + PB), Prone")
	t.check("Prone target" in Resolve.attack_test(GameState, f, GameState.monsters[a], "melee")["advantage"], "Topple: a Prone creature is easier to hit within 5 ft")
	var speed := int(GameState.monsters[a]["speed"])
	t.check(Traits.creature_speed(GameState, GameState.monsters[a]) == speed - speed / 2 and not Conditions.has(GameState.monsters[a], "prone"),
		"Prone: a creature stands up for half its Speed")
	f["weapon"] = "greatsword"
	f["damage"] = "2d6+3"


static func _test_fighting_styles(t: Node) -> void:
	var defense := Character.build({"class": "fighter"})
	var archer := Character.build({"class": "fighter", "equipment": "b", "style": "archery"})
	var plain_b := Character.build({"class": "fighter", "equipment": "b"})
	t.check(int(plain_b["ac"]) - int(archer["ac"]) == 1, "Fighting Style: Defense gives +1 AC in armor; Archery doesn't (%d, %d)" % [plain_b["ac"], archer["ac"]])
	t.check(Character.choice({"class": "fighter", "style": "archery"})["style"] == "archery" and not Character.choice({"class": "fighter", "style": "defense"}).has("style")
		and not Character.choice({"class": "fighter", "style": "two_weapon_fighting"}).has("style") and not Character.choice({"class": "rogue", "style": "archery"}).has("style"),
		"Fighting Style: a choice is checked (the default and unknown styles are left out; only a Fighter picks one)")
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	f["choice"] = Character.choice({"class": "fighter", "equipment": "b", "style": "archery"})
	var m := CombatTests._creature("bandit", Vector2i(10, 12))
	var test := Resolve.attack_test(GameState, f, GameState.monsters[m], "ranged")
	t.check(int(test["flat"]) == 2 and "Archery" in Resolve.why_with("", test), "Archery: +2 to ranged weapon attack rolls, named in the sum")
	t.check(int(Resolve.attack_test(GameState, f, GameState.monsters[m], "melee")["flat"]) == 0, "Archery: not in melee")
	f["choice"] = Character.choice({"class": "fighter", "style": "great_weapon_fighting"})
	t.check(Character.min_damage_die(f, "greatsword") == 3 and Character.min_damage_die(f, "shortsword") == 1 and Character.min_damage_die(f, "longbow") == 1,
		"Great Weapon Fighting: Two-Handed melee weapons only")
	var low := 999
	for i in 200:
		low = mini(low, Resolve.weapon_damage(GameState, f, "2d6", false, "greatsword"))
	t.check(low >= 6, "Great Weapon Fighting: each die counts at least 3 (lowest of 200: %d)" % low)
	f.erase("choice")
	t.check(Character.min_damage_die(f, "greatsword") == 1 and int(defense["ac"]) == Character.armor_class_for(GameData.classes["fighter"], Character.kit(defense), defense["abilities"]),
		"Defense: the suggested Fighter, AC as before")


static func _test_divine_orders(t: Node) -> void:
	var thaum := Character.build({"class": "cleric"})
	var prot := Character.build({"class": "cleric", "order": "protector"})
	t.check(int(prot["ac"]) == 18 and int(thaum["ac"]) < int(prot["ac"]), "Protector: Chain Mail (AC 16) and the shield: AC 18 (%d; a Thaumaturge %d)" % [prot["ac"], thaum["ac"]])
	t.check(Character.divine_order(thaum)["id"] == "thaumaturge" and Character.divine_order(prot)["id"] == "protector", "Divine Order: the suggested Cleric is a Thaumaturge")
	CombatTests._arena(["cleric"])
	var c := _hero(0)
	var test := Resolve.check_test(GameState, c, "int", "religion", 10)
	var wis := maxi(1, Rules.ability_modifier(int(c["abilities"]["wis"])))
	t.check(int(test["flat"]) == wis and "Thaumaturge" in Resolve.why_with("", test), "Thaumaturge: Intelligence (Religion) checks add the Wisdom modifier (+%d)" % wis)
	t.check(int(Resolve.check_test(GameState, c, "wis", "medicine", 10)["flat"]) == 0, "Thaumaturge: not other checks")
	c["choice"] = Character.choice({"class": "cleric", "order": "protector"})
	t.check(int(Resolve.check_test(GameState, c, "int", "religion", 10)["flat"]) == 0, "Protector: no bonus to checks")
	# levelling keeps a Protector's armor
	var h := prot.duplicate(true)
	h["class_id"] = "cleric"
	h["choice"] = Character.choice({"class": "cleric", "order": "protector"})
	var ac := int(h["ac"])
	Character.level_up(h)
	t.check(int(h["ac"]) == ac, "Protector: AC stays right on a level-up")


# --- Channel Divinity ------------------------------------------------------------------------------

static func _test_turn_undead(t: Node) -> void:
	LevelTests._arena_at(["cleric", "fighter"], 2)
	var c := _hero(0)
	var s1 := CombatTests._creature("skeleton", Vector2i(5, 12))
	var s2 := CombatTests._creature("zombie", Vector2i(6, 11))
	var bandit := CombatTests._creature("bandit", Vector2i(5, 13))
	CombatTests._fight(c["id"])
	var uses := int(c["channel_divinity"])
	t.check(Traits.turn_targets(GameState, c) == [s1, s2], "Turn Undead: the Undead in sight within 30 ft (not the bandit)")
	_force("fail_saves")
	GameState.handle_intent(1, {"type": "turn_undead", "actor": c["id"]})
	_unforce()
	var sk: Dictionary = GameState.monsters[s1]
	_hero(1)["pos"] = FAR + Vector2i(2, 2)   # out of the way: no opportunity attack as it flees
	t.check(Conditions.has(sk, "frightened") and Conditions.has(sk, "incapacitated") and sk["turned_by"] == c["id"] and int(c["channel_divinity"]) == uses - 1
		and not c["has_action"] and _last("turn_undead")["targets"] == [s1, s2], "Turn Undead: a failed Wis save, Frightened and Incapacitated; a Channel Divinity use and the action")
	t.check(int(_last("save")["damage"]) == 0, "Turn Undead: no damage before level 5")
	var before := Rules.squares_between(sk["pos"], c["pos"])
	var seq := GameState.event_seq
	_creature_turn(s1)
	t.check(Rules.squares_between(sk["pos"], c["pos"]) > before and _count("attack", seq) + _count("ranged_attack", seq) == 0, "Turn Undead: the turned flee and don't attack")
	Resolve.take_damage(GameState, sk, 1, "slashing", _hero(1))
	t.check(not sk.has("turned_by") and not Conditions.has(sk, "incapacitated"), "Turn Undead: damage ends it")
	# nothing to turn: nothing spent
	LevelTests._arena_at(["cleric"], 2)
	c = _hero(0)
	CombatTests._fight(c["id"])
	CombatTests._creature("bandit", Vector2i(5, 12))
	GameState.handle_intent(1, {"type": "turn_undead", "actor": c["id"]})
	t.check(int(c["channel_divinity"]) == 2 and c["has_action"], "Turn Undead: with no Undead in reach nothing is spent")
	# Sear Undead at level 5
	LevelTests._arena_at(["cleric"], 5)
	c = _hero(0)
	var z := CombatTests._creature("skeleton", Vector2i(5, 12))
	CombatTests._fight(c["id"])
	_force("fail_saves")
	GameState.handle_intent(1, {"type": "turn_undead", "actor": c["id"]})
	_unforce()
	var dmg := int(_last("save")["damage"])
	var wis := maxi(1, Rules.ability_modifier(int(c["abilities"]["wis"])))
	t.check(dmg >= wis and GameState.monsters[z].has("turned_by") and _log_has("Sear Undead"), "Sear Undead: %dd8 radiant on a failed save, and it is still turned (%d)" % [wis, dmg])
	# a level-1 Cleric can't
	LevelTests._arena_at(["cleric"], 1)
	c = _hero(0)
	CombatTests._creature("skeleton", Vector2i(5, 12))
	CombatTests._fight(c["id"])
	GameState.handle_intent(1, {"type": "turn_undead", "actor": c["id"]})
	t.check(c["has_action"] and _log_has("from level 2"), "Turn Undead: a level-1 Cleric is told it comes at level 2")


static func _test_preserve_life(t: Node) -> void:
	LevelTests._arena_at(["cleric", "fighter", "rogue"], 3)
	var c := _hero(0)
	var f := _hero(1)
	var r := _hero(2)
	f["hp"] = 2
	r["hp"] = 0
	r["death_failures"] = 1
	c["hp"] = int(c["max_hp"])
	CombatTests._fight(c["id"])
	t.check(Traits.preserve_targets(GameState, c) == [r["id"], f["id"]], "Preserve Life: the Bloodied in reach, the dying first")
	GameState.handle_intent(1, {"type": "preserve_life", "actor": c["id"]})
	@warning_ignore("integer_division")
	var r_half := int(r["max_hp"]) / 2
	@warning_ignore("integer_division")
	var f_half := int(f["max_hp"]) / 2
	var pool := 5 * 3
	var r_got := mini(pool, r_half)
	var f_got := mini(pool - r_got, f_half - 2)
	t.check(int(r["hp"]) == r_got and int(f["hp"]) == 2 + f_got and int(c["channel_divinity"]) == 1, "Preserve Life: 15 HP shared, none above half its maximum (%d, %d)" % [r["hp"], f["hp"]])
	t.check(_last("preserve_life")["pool"] == 15 and _last("healed")["item_id"] == "preserve_life", "Preserve Life: its event and the heals")
	# Disciple of Life: a spell with a slot heals 2 + the slot's level more
	f["hp"] = 1
	var got := Resolve.heal(GameState, f, 5, c["id"], "Cure Wounds", "cure_wounds", {"slot_level": 1})
	t.check(got == 5 + 3, "Disciple of Life: 2 + the slot's level more (%d)" % got)
	f["hp"] = 1
	t.check(Resolve.heal(GameState, f, 5, c["id"], "potion", "potion_of_healing") == 5, "Disciple of Life: not without a slot")
	LevelTests._arena_at(["cleric"], 2)
	GameState.handle_intent(1, {"type": "preserve_life", "actor": _hero(0)["id"]})
	t.check(_log_has("from level 3"), "Preserve Life: from level 3 (the Life Domain)")


# --- actions ------------------------------------------------------------------------------------

static func _test_help(t: Node) -> void:
	CombatTests._arena(["wizard", "fighter"])
	var w := _hero(0)
	var f := _hero(1)
	var m := CombatTests._creature("bandit", Vector2i(3, 11), true, 500)   # diagonal to the wizard, beside the fighter
	f["pos"] = FAR + Vector2i(4, 11)
	CombatTests._fight(w["id"])
	t.check(Traits.help_target(GameState, w) == m, "Help: the foe next to the hero that an ally stands by")
	GameState.handle_intent(1, {"type": "help", "actor": w["id"]})
	t.check(GameState.monsters[m]["helped"]["by"] == w["id"] and not w["has_action"] and _last("help")["kind"] == "attack", "Help: the action distracts the foe")
	t.check("Help (H1)" in Resolve.attack_test(GameState, f, GameState.monsters[m], "melee")["advantage"], "Help: an ally's next attack on it has Advantage")
	t.check(not "Help (H1)" in Resolve.attack_test(GameState, w, GameState.monsters[m], "melee")["advantage"], "Help: not the helper's own")
	Resolve.hero_melee(GameState, f, GameState.monsters[m])
	t.check(not GameState.monsters[m].has("helped"), "Help: used by that attack roll")
	CombatTests._fight(w["id"])
	GameState.handle_intent(1, {"type": "help", "actor": w["id"], "target": m})
	Resolve.turn_start(GameState, w["id"], w)
	t.check(not GameState.monsters[m].has("helped"), "Help: it ends at the start of the helper's next turn")
	# a check
	CombatTests._fight(w["id"])
	GameState.handle_intent(1, {"type": "help", "actor": w["id"], "target": f["id"]})
	var skill: String = w["skills"][0]
	t.check(f["help_check"]["by"] == w["id"] and "Help (H1)" in Resolve.check_test(GameState, f, "int", skill, 10)["advantage"], "Help: an ally's next check with a skill the helper knows has Advantage")
	Resolve.ability_check(GameState, f, "int", skill, 0, 10)
	t.check(not f.has("help_check"), "Help: used by that check")
	# far from any foe
	GameState.move_monster(m, FAR + Vector2i(30, 12))
	CombatTests._fight(w["id"])
	GameState.handle_intent(1, {"type": "help", "actor": w["id"]})
	t.check(w["has_action"], "Help: with no foe within 5 ft nothing happens")


static func _test_shove(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	var m := CombatTests._creature("bandit", Vector2i(3, 12), true, 500)
	GameState.monsters[m]["saves"] = {"str": -100, "dex": -100}
	CombatTests._fight(f["id"])
	GameState.handle_intent(1, {"type": "shove", "actor": f["id"], "target": m})
	t.check(Conditions.has(GameState.monsters[m], "prone") and not f["has_action"] and _last("shove")["success"] and _last("save")["with"] == "shove"
		and int(_last("save")["dc"]) == Traits.shove_dc(f), "Shove: a failed save, Prone; one attack of the Attack action")
	Conditions.remove(GameState, GameState.monsters[m], "prone")
	CombatTests._fight(f["id"])
	var from: Vector2i = GameState.monsters[m]["pos"]
	GameState.handle_intent(1, {"type": "shove", "actor": f["id"], "target": m, "how": "push"})
	t.check(GameState.monsters[m]["pos"] == from + Vector2i(1, 0), "Shove: push 5 ft away")
	GameState.monsters[m]["saves"] = {"str": 100}
	GameState.move_monster(m, f["pos"] + Vector2i(1, 0))
	CombatTests._fight(f["id"])
	GameState.handle_intent(1, {"type": "shove", "actor": f["id"], "target": m})
	t.check(not Conditions.has(GameState.monsters[m], "prone") and not _last("shove")["success"], "Shove: a success, it holds its ground")
	t.check(_last("save")["ability"] == "str", "Shove: the creature uses its better of Strength and Dexterity")
	# a Halfling can't shove an Ogre (two sizes larger)
	f["species"] = "halfling"
	var ogre := CombatTests._creature("ogre", Vector2i(2, 13), true, 500)
	CombatTests._fight(f["id"])
	GameState.handle_intent(1, {"type": "shove", "actor": f["id"], "target": ogre})
	t.check(f["has_action"] and _log_has("too big"), "Shove: no more than one size larger")


static var _initiative_seen := {}


static func _note_initiative(_gs: Node, test: Dictionary) -> void:
	if str(test["test"]) == "initiative" and not test.get("preview", false):
		_initiative_seen[str(test["roller"].get("id", ""))] = test["disadvantage"].duplicate()


static func _test_surprise(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	var m := CombatTests._creature("bandit", Vector2i(3, 12), false, 500)
	GameState.monsters[m]["room"] = 7
	var sleeper := CombatTests._creature("bandit", Vector2i(20, 12), false, 500)
	GameState.monsters[sleeper]["room"] = 7
	GameState.mode = "explore"
	var seq := GameState.event_seq
	Resolve.hero_melee(GameState, f, GameState.monsters[m])
	t.check(GameState.monsters[m].get("surprised", false) and GameState.monsters[sleeper].get("surprised", false) and _count("surprised", seq) == 2,
		"Surprise: an opening blow catches it and its room's sleepers unawares")
	var test := Resolve.d20_test(GameState, {"test": "initiative", "roller": GameState.monsters[m], "target": {}, "preview": false})
	t.check("Surprised" in test["disadvantage"], "Surprise: Disadvantage on its Initiative roll (SRD 5.2.1)")
	Resolve.turn_start(GameState, m, GameState.monsters[m])
	t.check(not GameState.monsters[m].has("surprised"), "Surprise: over once its turn comes")
	var awake := CombatTests._creature("bandit", Vector2i(5, 12), true, 500)
	CombatTests._fight(f["id"])
	Resolve.hero_melee(GameState, f, GameState.monsters[awake])
	t.check(not GameState.monsters[awake].has("surprised"), "Surprise: not in a fight")
	# caught asleep: a sleeper that first notices the party walking in starts the fight surprised
	CombatTests._arena(["fighter"])
	f = _hero(0)
	GameState.mode = "explore"
	var napper := CombatTests._creature("bandit", f["pos"] - CombatTests.FAR + Vector2i(3, 0), false, 500)
	var heard := CombatTests._creature("bandit", f["pos"] - CombatTests.FAR + Vector2i(0, 3), false, 500)
	GameState._wake(heard, "hears the door")   # woken by noise: it heard them coming
	GameState.mode = "explore"
	seq = GameState.event_seq
	Hooks.add("d20", "zz_test_initiative", _note_initiative, 999)
	_initiative_seen.clear()
	GameState._update_awareness()
	Hooks.remove("d20", "zz_test_initiative")
	var caught: Array = GameState.recent_events.filter(func(e): return e["type"] == "surprised" and int(e["seq"]) > seq).map(func(e): return e["actor"])
	t.check(caught == [napper] and GameState.mode == "combat",
		"Surprise: a sleeper that notices the party as it walks in is caught asleep, one woken by noise is not (0.8.0 plan) %s" % str(caught))
	t.check(_initiative_seen.get(napper, []) == ["Surprised"] and _initiative_seen.get(heard, ["x"]).is_empty(),
		"Surprise: the napper rolls Initiative with Disadvantage, the other doesn't %s" % str(_initiative_seen))


static func _test_ownership(t: Node) -> void:
	CombatTests._arena(["cleric", "fighter"])
	var c := _hero(0)
	var f := _hero(1)
	c["owner"] = 2
	var m := CombatTests._creature("skeleton", Vector2i(3, 12))
	CombatTests._fight(c["id"])
	var h := GameState.state_hash()
	for it in [{"type": "help", "actor": c["id"], "target": m}, {"type": "shove", "actor": c["id"], "target": m}, {"type": "turn_undead", "actor": c["id"]},
			{"type": "preserve_life", "actor": c["id"]}, {"type": "escape", "actor": c["id"]}]:
		GameState.handle_intent(1, it)   # peer 1 doesn't own the Cleric
	t.check(GameState.state_hash() == h, "ownership: help, shove, turn_undead, preserve_life and escape from a peer who doesn't own the hero change nothing")
	f["pos"] = FAR + Vector2i(3, 13)
	h = GameState.state_hash()
	GameState.handle_intent(1, {"type": "help", "actor": f["id"], "target": m})   # not the fighter's turn
	GameState.handle_intent(1, {"type": "shove", "actor": f["id"], "target": m})
	t.check(GameState.state_hash() == h, "turns: not on another hero's turn")
	for bad in [{"type": "help", "actor": c["id"], "target": 5}, {"type": "shove", "actor": c["id"], "target": "m999"}, {"type": "help", "actor": c["id"], "target": "nobody"}]:
		GameState.handle_intent(2, bad)
	t.check(t._invariant_error().is_empty(), "malformed targets change nothing harmful (%s)" % t._invariant_error())


static func _test_traits_seen_and_saves(t: Node) -> void:
	GameState.new_game(5151, ["A", "B"], 1, [{"class": "fighter"}, {"class": "rogue"}])
	GameState.traits_seen = {"wolf": ["pack_tactics"]}
	var save := GameState.to_save().duplicate(true)
	var h := GameState.state_hash()
	GameState.new_game(1, ["X"], 1)
	t.check(GameState.traits_seen.is_empty(), "traits_seen: a new delve starts with none seen")
	var err := GameState.load_save(save)
	t.check(err == "" and GameState.traits_seen == {"wolf": ["pack_tactics"]} and GameState.state_hash() == h, "traits_seen: saved and loaded (%s)" % err)
	var snap := GameState.to_snapshot(false)
	t.check(snap.get("traits_seen") == {"wolf": ["pack_tactics"]}, "traits_seen: in the snapshot when not empty")
	GameState.traits_seen = {}
	t.check(not GameState.to_snapshot(false).has("traits_seen"), "traits_seen: left out of snapshots when empty")
	# a format-9 save (no traits_seen) migrates
	var old := {"format": 9, "generator_version": GameData.dungeon.generator_version, "data_fingerprint": GameData.fingerprint, "state": save.duplicate(true)}
	old["state"].erase("traits_seen")
	var m := SaveGame.check(old)
	t.check(m["error"] == "" and int(m["data"]["format"]) == SaveGame.FORMAT and m["data"]["state"].get("traits_seen") == {}, "a format-9 save migrates: nothing seen yet (%s)" % m["error"])


static func _test_replays(t: Node) -> void:
	# bot games at levels 1 and 3, recorded and replayed: creature traits, masteries and the new actions
	var seen := 0
	for spec in [[11, ["cleric", "fighter", "rogue"], 3], [12, ["fighter", "rogue"], 1]]:
		var bot := Playtest.new()
		bot.room_goal = 6
		bot.start_level = int(spec[2])
		var was_debug := GameState.debug_enabled
		GameState.debug_enabled = bot.start_level > 1
		var g := bot.play_game(int(spec[0]), spec[1])
		GameState.debug_enabled = was_debug
		var rec := GameState.recording.duplicate(true)
		rec["final_hash"] = GameState.state_hash()
		var r := Replay.run(rec)
		GameState.debug_enabled = was_debug
		t.check(r["error"] == "" and r["matches"], "replays: a level-%d bot game with creature traits and masteries replays exactly (%s)" % [spec[2], r["error"]])
		seen += int(g.get("traits", 0)) + int(g.get("masteries", 0))
	t.check(seen > 0, "replays: the games saw traits or masteries at work (%d)" % seen)
