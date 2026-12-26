class_name ConditionTests
extends RefCounted
## Tests for 0.8.0 T1 (ROADMAP "0.8.0: Spells and tricks"; docs/DATA.md Conditions, Saving
## throws, Damage types; docs/ARCHITECTURE.md "Conditions"): every condition and every effect
## flag, every duration kind, the API the other tracks code against, saving-throw
## proficiencies, damage types with resistance, vulnerability and immunity, dying heroes as
## Unconscious, the odds on screen, replays, saves and the migration. Run from test_main.gd:
## ConditionTests.run(self). Uses CombatTests' arena (heroes at (2,12), (4,12)...; a wall at
## x 20, y 0-9).

const FAR := CombatTests.FAR
const SRC := {"id": "test", "name": "a test"}


static func run(t: Node) -> void:
	Hooks.reset()
	_test_data(t)
	_test_api_contract(t)
	_test_durations_validated(t)
	_test_blinded(t)
	_test_frightened(t)
	_test_grappled(t)
	_test_incapacitated(t)
	_test_invisible(t)
	_test_paralyzed(t)
	_test_poisoned(t)
	_test_prone(t)
	_test_restrained(t)
	_test_unconscious_and_dying(t)
	_test_damage_at_zero(t)
	_test_duration_turn_end(t)
	_test_duration_turn_start(t)
	_test_duration_rounds(t)
	_test_duration_save_end(t)
	_test_duration_concentration_and_permanent(t)
	_test_combat_end_and_source_gone(t)
	_test_watchers(t)
	_test_save_proficiencies(t)
	_test_species_save_advantage(t)
	_test_damage_types(t)
	_test_odds_follow_conditions(t)
	_test_ranged_close_combat(t)
	_test_describe(t)
	_test_view(t)
	_test_snapshot_and_save(t)
	_test_migration(t)
	_test_replay(t)
	Hooks.reset()


static func _hero(i: int) -> Dictionary:
	return CombatTests._hero(i)


static func _m(id: String) -> Dictionary:
	return GameState.monsters[id]


static func _last(type: String) -> Dictionary:
	return CombatTests._last(type)


static func _count(type: String, since: int) -> int:
	return CombatTests._count(type, since)


static func _atk(attacker: Dictionary, target: Dictionary, attack: String = "melee", extra: Dictionary = {}) -> Dictionary:
	var x := {"preview": true}
	x.merge(extra, true)
	return Resolve.attack_test(GameState, attacker, target, attack, x)


static func _has_reason(list: Array, text: String) -> bool:
	for r in list:
		if text in str(r):
			return true
	return false


# --- data -----------------------------------------------------------------------------------

static func _test_data(t: Node) -> void:
	t.check(GameData.errors.is_empty(), "conditions data: everything loads without errors (%s)" % str(GameData.errors))
	var want := ["blinded", "frightened", "grappled", "incapacitated", "invisible", "paralyzed", "poisoned", "prone", "restrained", "unconscious"]
	t.check(GameData.conditions.keys() == want, "conditions data: the ten conditions of the plan, in file order (%s)" % str(GameData.conditions.keys()))
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GameData.CONDITIONS_PATH))
	var bad: Array = []
	for id in want:
		var c: GameData.ConditionSpec = GameData.conditions[id]
		if c.name == "" or c.rule == "" or c.icon == "" or c.effects.is_empty() or str(raw["conditions"][id].get("_srd", "")) == "":
			bad.append(id)
		if not str(raw["conditions"][id]["_srd"]).begins_with("Rules Glossary, " + c.name):
			bad.append(id + " _srd")
	t.check(bad.is_empty(), "conditions data: each has a name, a one-line rule, an icon, effects and its SRD 5.2.1 entry cited %s" % str(bad))
	t.check(GameData.conditions["paralyzed"].includes == ["incapacitated"] and GameData.conditions["unconscious"].includes == ["incapacitated", "prone"]
		and GameData.conditions["unconscious"].leaves == ["prone"], "conditions data: Paralyzed is Incapacitated; Unconscious is Incapacitated and Prone and leaves Prone")
	# the loader refuses an unknown flag, a bad mode and an unknown included condition
	var errs: Array[String] = []
	var bogus := GameData.ConditionSpec.new(GameData._Reader.new({"name": "X", "icon": "x", "rule": "r", "color": "zz",
		"effects": {"attacks_by": "sometimes", "glows": true, "speed_zero": true}}, "c.json: x", errs))
	t.check(errs.size() == 3 and bogus.has("speed_zero") and not bogus.effects.has("glows") and not bogus.effects.has("attacks_by"),
		"conditions data: an unknown flag, a bad Advantage word and a bad colour are reported, the rest kept (%s)" % str(errs))
	# every creature has its saves and defenses; the stat blocks' numbers
	var missing: Array = GameData.monsters.keys().filter(func(k): return GameData.monsters[k].saves.size() != 6 or GameData.monsters[k].damage_type == "")
	t.check(missing.is_empty(), "monster defenses: every creature has six saves and a damage type %s" % str(missing))
	var sk: GameData.MonsterSpec = GameData.monster("skeleton")
	var sh: GameData.MonsterSpec = GameData.monster("shadow")
	t.check(sk.vulnerabilities == ["bludgeoning"] and sk.immunities == ["poison"] and "poisoned" in sk.condition_immunities and sk.ranged["damage_type"] == "piercing",
		"monster defenses: the Skeleton is vulnerable to bludgeoning, immune to poison and Poisoned (SRD 5.2.1)")
	t.check(GameData.monster("zombie").immunities == ["poison"] and int(GameData.monster("zombie").saves["wis"]) == 0 and int(GameData.monster("giant_rat").saves["dex"]) == 5,
		"monster defenses: the Zombie ignores poison, its Wis save +0; the Giant Rat's Dex save +5")
	t.check(sh.resistances.size() == 5 and sh.vulnerabilities == ["radiant"] and "necrotic" in sh.immunities and "unconscious" in sh.condition_immunities,
		"monster defenses: the Shadow resists five types, fears radiant, is immune to necrotic and nine conditions")
	t.check(GameData.monster("gelatinous_cube").immunities == ["acid"] and "prone" in GameData.monster("gelatinous_cube").condition_immunities
		and "paralyzed" in GameData.monster("animated_armor").condition_immunities, "monster defenses: the Cube is immune to acid and Prone; Animated Armor to Paralyzed")
	# save proficiencies by class (SRD 5.2.1 Core Traits) and weapon damage types (Equipment)
	var profs := {}
	for id in GameData.classes:
		profs[id] = GameData.classes[id].save_proficiencies
	t.check(str(profs) == str({"fighter": ["str", "con"], "rogue": ["dex", "int"], "cleric": ["wis", "cha"], "wizard": ["int", "wis"]}),
		"saving throw proficiencies: Fighter Str/Con, Rogue Dex/Int, Cleric Wis/Cha, Wizard Int/Wis (%s)" % str(profs))
	var types := {}
	for w in GameData.weapons:
		if w in ["dagger", "greatsword", "longbow", "mace", "scimitar", "shortsword", "shortbow", "battleaxe", "club", "flail", "greataxe", "handaxe",
				"light_hammer", "longsword", "maul", "quarterstaff", "warhammer"]:   # heroes.json's (0.11.0: the catalogue's join them, test_items.gd)
			types[w] = GameData.weapons[w].damage_type
	t.check(types == {"dagger": "piercing", "greatsword": "slashing", "longbow": "piercing", "mace": "bludgeoning", "scimitar": "slashing",
		"shortsword": "piercing", "shortbow": "piercing", "battleaxe": "slashing", "club": "bludgeoning", "flail": "bludgeoning", "greataxe": "slashing",
		"handaxe": "slashing", "light_hammer": "bludgeoning", "longsword": "slashing", "maul": "bludgeoning", "quarterstaff": "bludgeoning",
		"warhammer": "bludgeoning"}, "weapon damage types follow the SRD 5.2.1 weapons table (%s)" % str(types))
	t.check(GameData.species["dwarf"].resistances == ["poison"] and GameData.species["dwarf"].save_advantage == ["poisoned"]
		and GameData.species["halfling"].save_advantage == ["frightened"], "species: Dwarven Resilience (poison, Poisoned) and Brave (Frightened)")
	t.check(GameData.DAMAGE_TYPES.size() == 13, "the thirteen damage types of the SRD 5.2.1 glossary")


# --- the API the other tracks code against ---------------------------------------------------

static func _test_api_contract(t: Node) -> void:
	CombatTests._arena(["fighter", "wizard"])
	var f := _hero(0)
	var gob := CombatTests._creature("goblin", Vector2i(3, 12))
	var g := _m(gob)
	t.check(Conditions.active(f).is_empty() and not f.has("conditions") and not Conditions.has(f, "prone"), "api: a fresh hero has no conditions and no conditions key")
	var seq := GameState.event_seq
	t.check(Conditions.apply(GameState, f, "prone", g, {"until": "turn_start", "owner": gob}), "api: apply returns true")
	var a := Conditions.active(f)
	t.check(a.size() == 1 and a[0]["id"] == "prone" and a[0]["source"] == {"id": gob, "name": g["name"]} and a[0]["duration"] == {"until": "turn_start", "owner": gob},
		"api: active() lists {id, source: {id, name}, duration} (%s)" % str(a))
	a[0]["id"] = "changed"
	t.check(f["conditions"][0]["id"] == "prone", "api: active() returns copies")
	var on := _last("condition_on")
	t.check(_count("condition_on", seq) == 1 and on["actor"] == f["id"] and on["condition"] == "prone" and on["source"] == gob and on["until"] == "turn_start",
		"api: condition_on {actor, condition, source, until}")
	# the same source again replaces its entry; another source adds one; condition_on only once
	Conditions.apply(GameState, f, "prone", g, {"until": "permanent"})
	t.check(f["conditions"].size() == 1 and f["conditions"][0]["duration"]["until"] == "permanent" and _count("condition_on", seq) == 1,
		"api: the same source again replaces its entry, no second condition_on")
	Conditions.apply(GameState, f, "prone", SRC)
	t.check(f["conditions"].size() == 2 and _count("condition_on", seq) == 1, "api: a second source adds its own entry (it doesn't stack: one condition)")
	Conditions.remove(GameState, f, "prone", gob)
	t.check(Conditions.has(f, "prone") and _count("condition_off", seq) == 0, "api: removing one source keeps the condition from the other")
	Conditions.remove(GameState, f, "prone")
	t.check(not Conditions.has(f, "prone") and not f.has("conditions") and _last("condition_off")["condition"] == "prone" and _count("condition_off", seq) == 1,
		"api: remove() without a source ends every entry; condition_off; the key is gone again")
	Conditions.remove(GameState, f, "prone")
	t.check(_count("condition_off", seq) == 1, "api: removing what isn't there does nothing")
	t.check(not Conditions.apply(GameState, f, "dazzled", SRC) and not f.has("conditions"), "api: an unknown condition is refused")
	# includes: Paralyzed is Incapacitated; has() sees it, active() lists only its own
	Conditions.apply(GameState, f, "paralyzed", SRC)
	t.check(Conditions.has(f, "incapacitated") and Conditions.active(f).size() == 1 and not Conditions.has(f, "prone"), "api: has() sees a condition given through another")
	Conditions.remove(GameState, f, "paralyzed")
	t.check(not Conditions.has(f, "incapacitated"), "api: ...and it goes with it")
	# immunity: the Skeleton can't be Poisoned
	var sk := CombatTests._creature("skeleton", Vector2i(8, 12))
	seq = GameState.event_seq
	t.check(not Conditions.apply(GameState, _m(sk), "poisoned", SRC) and not Conditions.has(_m(sk), "poisoned") and _last("condition_immune").get("condition") == "poisoned"
		and _count("condition_on", seq) == 0, "api: a creature immune to a condition is refused (condition_immune, no condition_on)")
	# a felled creature and a dead hero take nothing
	_m(sk)["hp"] = 0
	t.check(not Conditions.apply(GameState, _m(sk), "prone", SRC), "api: a fallen creature takes no condition")
	var w := _hero(1)
	w["dead"] = true
	t.check(not Conditions.apply(GameState, w, "prone", SRC), "api: a dead hero takes no condition")
	w["dead"] = false
	# install() is idempotent and puts the providers where documented
	Conditions.install()
	var l := Hooks.listing()
	t.check(l["d20"].count("conditions") == 1 and l["turn_start"].count("conditions") == 1 and l["turn_end"].count("conditions") == 1 and l["combat_end"].count("conditions") == 1,
		"api: install() adds one provider each at d20, turn_start, turn_end, combat_end")
	# entry() is the stored shape
	var e := Conditions.entry("grappled", {"id": "m9", "name": "Bugbear", "hp": 3}, {"until": "rounds", "rounds": 400}, f)
	t.check(e == {"id": "grappled", "source": {"id": "m9", "name": "Bugbear"}, "duration": {"until": "rounds", "rounds": 100, "owner": "m9"}},
		"api: entry() keeps the source's id and name only, clamps rounds, owner = the source for rounds (%s)" % str(e))


static func _test_durations_validated(t: Node) -> void:
	var c := {"id": "h1"}
	t.check(Conditions.entry("prone", {}, {"until": "forever"}, c)["duration"] == {"until": "permanent"}, "durations: an unknown until is permanent")
	t.check(Conditions.entry("prone", {}, {}, c)["duration"] == {"until": "permanent"}, "durations: {} is permanent")
	t.check(Conditions.entry("poisoned", {}, {"until": "save_end"}, c)["duration"] == {"until": "save_end", "save": {"ability": "con", "dc": 10}, "owner": "h1"},
		"durations: save_end without a save rolls Con DC 10")
	t.check(Conditions.entry("poisoned", {}, {"until": "turn_end", "save": {"ability": "wis", "dc": 99}}, c)["duration"]["save"] == {"ability": "wis", "dc": 30},
		"durations: a save's DC is clamped to 1-30")
	t.check(Conditions.entry("poisoned", {}, {"until": "turn_end", "save": {"ability": "luck", "dc": 12}}, c)["duration"].has("save") == false,
		"durations: a save with an unknown ability is dropped")
	t.check(Conditions.entry("prone", {"id": "m2"}, {"until": "turn_end"}, c)["duration"]["owner"] == "h1"
		and Conditions.entry("prone", {"id": "m2"}, {"until": "concentration"}, c)["duration"]["owner"] == "m2"
		and Conditions.entry("prone", {"id": "m2"}, {"until": "turn_start", "owner": "m2"}, c)["duration"]["owner"] == "m2",
		"durations: owner is the creature itself for turn boundaries, the source for concentration, or as given")


# --- each condition -------------------------------------------------------------------------

static func _test_blinded(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	var gob := CombatTests._creature("goblin", Vector2i(3, 12))
	Conditions.apply(GameState, f, "blinded", SRC)
	var by := _atk(f, _m(gob))
	var against := _atk(_m(gob), f)
	t.check(int(by["mode"]) == -1 and _has_reason(by["disadvantage"], "Blinded"), "Blinded: its attack rolls have Disadvantage")
	t.check(int(against["mode"]) == 1 and _has_reason(against["advantage"], "Blinded target"), "Blinded: attack rolls against it have Advantage")
	var look := Resolve.check_test(GameState, f, "wis", "perception", 10)
	var lift := Resolve.check_test(GameState, f, "str", "athletics", 10)
	t.check(str(look["auto_fail"]) == "Blinded" and str(lift["auto_fail"]) == "", "Blinded: a check that needs sight fails (Perception), another doesn't (Athletics)")
	var r := Resolve.ability_check(GameState, f, "wis", "investigation", 20, 5)
	t.check(not r["success"] and int(r["natural"]) == 0, "Blinded: such a check fails without a roll, even with +20")
	# a Blinded creature makes no opportunity attack
	Conditions.remove(GameState, f, "blinded")
	Conditions.apply(GameState, _m(gob), "blinded", SRC)
	CombatTests._fight(f["id"])
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.LEFT})
	t.check(_count("opportunity_attack", seq) == 0 and f["pos"] == FAR + Vector2i(1, 12), "Blinded: it can't see the hero leave: no opportunity attack")


static func _test_frightened(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	f["pos"] = FAR + Vector2i(10, 12)
	var gob := CombatTests._creature("goblin", Vector2i(14, 12))
	var other := CombatTests._creature("goblin", Vector2i(11, 12))
	Conditions.apply(GameState, f, "frightened", _m(gob))
	var t1 := _atk(f, _m(other))
	t.check(int(t1["mode"]) == -1 and _has_reason(t1["disadvantage"], "Frightened"), "Frightened: Disadvantage on attacks while the source is in sight")
	t.check(_has_reason(Resolve.check_test(GameState, f, "str", "athletics", 10)["disadvantage"], "Frightened"), "Frightened: ...and on ability checks")
	t.check(int(Resolve.save_test(GameState, f, "wis", 10, {"preview": true})["mode"]) == 0, "Frightened: saves are not affected")
	# out of sight (behind the wall): no Disadvantage
	GameState.move_monster(gob, FAR + Vector2i(25, 2))
	f["pos"] = FAR + Vector2i(15, 2)
	_m(other)["pos"] = FAR + Vector2i(16, 2)
	GameState._rebuild_indexes()
	t.check(not GameState.can_see(f["pos"], _m(gob)["pos"]) and int(_atk(f, _m(other))["mode"]) == 0, "Frightened: no Disadvantage while the source is out of sight")
	# can't move closer to the source
	GameState.move_monster(gob, FAR + Vector2i(14, 12))
	f["pos"] = FAR + Vector2i(10, 12)
	GameState.move_monster(other, FAR + Vector2i(30, 3))
	GameState._rebuild_indexes()
	CombatTests._fight(f["id"])
	GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.RIGHT})
	t.check(f["pos"] == FAR + Vector2i(10, 12), "Frightened: a step towards the source is refused")
	GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.LEFT})
	t.check(f["pos"] == FAR + Vector2i(9, 12), "Frightened: a step away is fine")
	t.check(not Conditions.may_step(GameState, f, FAR + Vector2i(10, 12)) and Conditions.may_step(GameState, f, FAR + Vector2i(9, 11)),
		"Frightened: may_step() says the same for any square (creatures ask it too)")
	# a frightened creature stops short of its fear
	var wolf := CombatTests._creature("wolf", Vector2i(2, 4))
	Conditions.apply(GameState, _m(wolf), "frightened", f)
	var from: Vector2i = _m(wolf)["pos"]
	GameState._monster_turn(_m(wolf))
	t.check(Rules.squares_between(_m(wolf)["pos"], f["pos"]) >= Rules.squares_between(from, f["pos"]), "Frightened: a creature doesn't walk closer to the hero it fears")


static func _test_grappled(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	var bug := CombatTests._creature("bugbear_warrior", Vector2i(3, 12))
	var other := CombatTests._creature("goblin", Vector2i(2, 11))
	Conditions.apply(GameState, f, "grappled", _m(bug), {"until": "permanent"})
	t.check(Conditions.speed_zero(f) and Conditions.speed(f) == 0, "Grappled: Speed 0")
	t.check(int(_atk(f, _m(bug))["mode"]) == 0, "Grappled: no Disadvantage against the grappler")
	t.check(int(_atk(f, _m(other))["mode"]) == -1 and _has_reason(_atk(f, _m(other))["disadvantage"], "Grappled"), "Grappled: Disadvantage against anyone else")
	CombatTests._fight(f["id"])
	t.check(int(f["moves_left"]) == int(f["speed"]), "(the fight helper gives the hero its moves)")
	GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.LEFT})
	t.check(f["pos"] == FAR + Vector2i(2, 12), "Grappled: the hero can't step away")
	var before := int(f["moves_left"])
	GameState.handle_intent(1, {"type": "dash", "actor": f["id"]})
	t.check(int(f["moves_left"]) == before and not _last("dash").is_empty(), "Grappled: Dash adds nothing (Speed 0 can't increase)")
	# at the start of its turn the hero's movement is 0
	f["has_action"] = true
	Resolve.start_hero_turn(GameState, f)
	t.check(int(f["moves_left"]) == 0, "Grappled: a turn starts with no movement")
	# ends when the grappler is Incapacitated (checked at the turn boundaries)
	Conditions.apply(GameState, _m(bug), "incapacitated", SRC)
	Resolve.turn_end(GameState, f["id"], f)
	t.check(not Conditions.has(f, "grappled"), "Grappled: ends when the grappler is Incapacitated")
	Conditions.remove(GameState, _m(bug), "incapacitated")
	# ends when the grappler is out of reach
	Conditions.apply(GameState, f, "grappled", _m(bug))
	GameState.move_monster(bug, FAR + Vector2i(6, 12))
	Resolve.turn_start(GameState, bug, _m(bug))
	t.check(not Conditions.has(f, "grappled"), "Grappled: ends when the grappler is farther than its reach")
	# ends when the grappler falls
	GameState.move_monster(bug, FAR + Vector2i(3, 12))
	Conditions.apply(GameState, f, "grappled", _m(bug))
	_m(bug)["hp"] = 0
	GameState._monster_fell_check(_m(bug))
	t.check(not GameState.monsters.has(bug) and not Conditions.has(f, "grappled"), "Grappled: ends when the grappler falls")
	# a grappled creature walks nowhere on its turn
	var gob := CombatTests._creature("goblin", Vector2i(12, 12))
	Conditions.apply(GameState, _m(gob), "grappled", f)
	var at: Vector2i = _m(gob)["pos"]
	t.check(Conditions.steps_for_turn(_m(gob)) == 0, "Grappled: a creature's steps this turn: 0")
	_m(gob).erase("ranged")
	GameState._monster_turn(_m(gob))
	t.check(_m(gob)["pos"] == at, "Grappled: the creature stays where it is")


static func _test_incapacitated(t: Node) -> void:
	CombatTests._arena(["rogue", "fighter"])
	var r := _hero(0)
	var gob := CombatTests._creature("goblin", Vector2i(3, 12))
	var g := _m(gob)
	# a hero's turn passes
	Conditions.apply(GameState, r, "incapacitated", SRC)
	var reason := Resolve.turn_start(GameState, r["id"], r)
	t.check(reason == "Incapacitated", "Incapacitated: the hero's turn is skipped (%s)" % reason)
	CombatTests._fight(GameState.player_order[1])
	GameState.initiative = [GameState.player_order[1], r["id"], gob]
	GameState._init_order = {GameState.player_order[1]: [30, 10], r["id"]: [20, 10], gob: [10, 10]}
	GameState.turn_index = 0
	var seq := GameState.event_seq
	g["ac"] = 50
	GameState._advance_turn()
	var started := GameState.recent_events.filter(func(e): return e["type"] == "turn_start" and int(e["seq"]) > seq and e["actor"] == r["id"])
	t.check(started.is_empty() and GameState.current_actor() == GameState.player_order[1], "Incapacitated: the turn order passes over the hero (now %s)" % GameState.current_actor())
	t.check(int(Resolve.d20_test(GameState, {"test": "initiative", "roller": r, "target": {}, "preview": true})["mode"]) == -1, "Incapacitated: Disadvantage on Initiative")
	# no Reactions: no opportunity attack by an Incapacitated hero, no Uncanny Dodge
	GameState.players[r["id"]]["has_reaction"] = true
	g["pos"] = FAR + Vector2i(3, 12)
	GameState._rebuild_indexes()
	seq = GameState.event_seq
	GameState._opportunity_attacks_on_monster(g, FAR + Vector2i(5, 12))
	t.check(_count("opportunity_attack", seq) == 0 and r["has_reaction"], "Incapacitated: no opportunity attack (no Reaction)")
	DebugOps._set_level(r, 5)
	t.check(Resolve.uncanny_dodge(GameState, r, g, 10) == 10, "Incapacitated: no Uncanny Dodge")
	Conditions.remove(GameState, r, "incapacitated")
	r["has_reaction"] = true
	t.check(Resolve.uncanny_dodge(GameState, r, g, 10) == 5, "(and without it, Uncanny Dodge halves the hit)")
	# a creature's turn passes: no attack
	Conditions.apply(GameState, g, "incapacitated", SRC)
	seq = GameState.event_seq
	GameState.initiative = [r["id"], gob]
	GameState._init_order = {r["id"]: [30, 10], gob: [10, 10]}
	GameState.turn_index = 0
	GameState._advance_turn()
	t.check(_count("attack", seq) == 0 and _count("ranged_attack", seq) == 0, "Incapacitated: the creature doesn't act on its turn")
	# a hero incapacitated on its own turn has no action left
	CombatTests._fight(r["id"])
	Conditions.apply(GameState, r, "paralyzed", SRC)
	t.check(not r["has_action"] and not r["has_bonus_action"] and int(r["moves_left"]) == 0, "Incapacitated on its own turn: no action, no bonus action (Paralyzed: no movement)")


static func _test_invisible(t: Node) -> void:
	CombatTests._arena(["rogue", "fighter"])
	var r := _hero(0)
	var gob := CombatTests._creature("goblin", Vector2i(3, 12))
	Conditions.apply(GameState, r, "invisible", SRC)
	t.check(int(_atk(r, _m(gob))["mode"]) == 1 and _has_reason(_atk(r, _m(gob))["advantage"], "Invisible"), "Invisible: its attack rolls have Advantage")
	t.check(int(_atk(_m(gob), r)["mode"]) == -1 and _has_reason(_atk(_m(gob), r)["disadvantage"], "Invisible target"), "Invisible: attack rolls against it have Disadvantage")
	t.check(int(Resolve.d20_test(GameState, {"test": "initiative", "roller": r, "target": {}, "preview": true})["mode"]) == 1, "Invisible: Advantage on Initiative")
	t.check(not Conditions.sees(_m(gob), r), "Invisible: the creature can't see it")
	CombatTests._fight(r["id"])
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "move", "actor": r["id"], "dir": Vector2i.LEFT})
	t.check(_count("opportunity_attack", seq) == 0, "Invisible: leaving the creature's reach provokes nothing (it can't see the hero)")
	# Sneak Attack with Advantage needs no ally next to the target
	t.check(Odds._sneak_applies(r, _m(gob), "1d6", int(_atk(r, _m(gob))["mode"])), "Invisible: Advantage gives Sneak Attack without an ally")


static func _test_paralyzed(t: Node) -> void:
	CombatTests._arena(["fighter", "wizard"])
	var f := _hero(0)
	var w := _hero(1)
	var gob := CombatTests._creature("goblin", Vector2i(3, 12))
	var g := _m(gob)
	Conditions.apply(GameState, g, "paralyzed", f)
	t.check(Conditions.has(g, "incapacitated") and Conditions.speed_zero(g) and not Conditions.can_react(g), "Paralyzed: Incapacitated, Speed 0, no Reactions")
	var dex := Resolve.saving_throw(GameState, g, "dex", 1)
	var stren := Resolve.saving_throw(GameState, g, "str", 1)
	var wis := Resolve.save_test(GameState, g, "wis", 10, {"preview": true})
	t.check(not dex["success"] and not stren["success"] and str(dex["auto_fail"]) == "Paralyzed" and str(wis["auto_fail"]) == "",
		"Paralyzed: fails Strength and Dexterity saves (even DC 1), not Wisdom")
	var melee := _atk(f, g)
	t.check(int(melee["mode"]) == 1 and str(melee["auto_crit"]) != "", "Paralyzed: attacks against it have Advantage; a hit within 5 ft is a Critical Hit")
	var far := _atk(w, g, "spell", {"from": FAR + Vector2i(12, 12)})
	t.check(int(far["mode"]) == 1 and str(far["auto_crit"]) == "", "Paralyzed: from farther than 5 ft, Advantage but no automatic critical")
	g["ac"] = -50
	var hit := {}
	for i in 30:
		CombatTests._fight(f["id"])
		GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.RIGHT})
		hit = _last("attack")
		if hit.get("hit", false):
			break
	t.check(hit.get("hit", false) and hit.get("crit", false), "Paralyzed: the Fighter's hit from next to it is a critical")
	# Sacred Flame's Dex save fails automatically: the event and the log say why
	var opt := Character.ranged_option(w)
	var seq := GameState.event_seq
	Resolve.hero_save_spell(GameState, w, g, {"id": "sacred_flame", "name": "Sacred Flame", "save": "dex", "dc": 13, "damage": "1d8", "damage_type": "radiant"})
	var ev := _last("save")
	t.check(_count("save", seq) == 1 and not ev["success"] and str(ev.get("auto_fail", "")) == "Paralyzed" and not opt.is_empty(), "Paralyzed: a Dex save spell's event carries auto_fail")


static func _test_poisoned(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	var gob := CombatTests._creature("goblin", Vector2i(3, 12))
	Conditions.apply(GameState, f, "poisoned", SRC)
	t.check(int(_atk(f, _m(gob))["mode"]) == -1 and _has_reason(_atk(f, _m(gob))["disadvantage"], "Poisoned"), "Poisoned: Disadvantage on attack rolls")
	t.check(_has_reason(Resolve.check_test(GameState, f, "wis", "medicine", 10)["disadvantage"], "Poisoned"), "Poisoned: Disadvantage on ability checks")
	t.check(int(_atk(_m(gob), f)["mode"]) == 0 and int(Resolve.save_test(GameState, f, "con", 10, {"preview": true})["mode"]) == 0,
		"Poisoned: attacks against it and its saves are not affected")
	CombatTests._fight(f["id"])
	GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.RIGHT})
	var ev := _last("attack")
	t.check(int(ev.get("mode", 0)) == -1 and (ev.get("rolls", []) as Array).size() == 2, "Poisoned: the attack event shows two d20s, the lower kept")


static func _test_prone(t: Node) -> void:
	CombatTests._arena(["fighter", "wizard"])
	var f := _hero(0)
	var w := _hero(1)
	var gob := CombatTests._creature("goblin", Vector2i(3, 12))
	var g := _m(gob)
	Conditions.apply(GameState, g, "prone", f)
	t.check(int(_atk(f, g)["mode"]) == 1 and _has_reason(_atk(f, g)["advantage"], "Prone target"), "Prone: a melee attack from within 5 ft has Advantage")
	var shot := _atk(w, g, "spell", {"from": FAR + Vector2i(12, 12)})
	t.check(int(shot["mode"]) == -1 and _has_reason(shot["disadvantage"], "Prone target"), "Prone: an attack from farther away has Disadvantage")
	t.check(int(_atk(g, f)["mode"]) == -1 and _has_reason(_atk(g, f)["disadvantage"], "Prone"), "Prone: its own attack rolls have Disadvantage")
	# standing up: a creature at the start of its turn, half its Speed
	Resolve.turn_start(GameState, gob, g)
	t.check(not Conditions.has(g, "prone") and int(g.get("stood_up", 0)) == 3 and Conditions.steps_for_turn(g) == int(g["speed"]) - 3,
		"Prone: a creature stands up at the start of its turn, for half its Speed (6 squares: 3)")
	Resolve.turn_end(GameState, gob, g)
	t.check(not g.has("stood_up"), "Prone: what standing cost is forgotten at the end of the turn")
	# a hero: at the start of its turn, half its movement
	Conditions.apply(GameState, f, "prone", g)
	CombatTests._fight(f["id"])
	f["moves_left"] = int(f["speed"])
	Resolve.turn_start(GameState, f["id"], f)
	t.check(not Conditions.has(f, "prone") and int(f["moves_left"]) == int(f["speed"]) - 3, "Prone: a hero stands at the start of its turn for half its Speed")
	# knocked Prone on its own turn: the next step costs half its Speed first
	Conditions.apply(GameState, f, "prone", g)
	f["moves_left"] = 6
	GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.LEFT})
	t.check(not Conditions.has(f, "prone") and f["pos"] == FAR + Vector2i(1, 12) and int(f["moves_left"]) == 2, "Prone: mid-turn, standing costs 3 squares, then the step (%d left)" % int(f["moves_left"]))
	Conditions.apply(GameState, f, "prone", g)
	f["moves_left"] = 3
	GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.RIGHT})
	t.check(Conditions.has(f, "prone") and f["pos"] == FAR + Vector2i(1, 12), "Prone: without the movement to stand and step, the hero stays down")
	# outside a fight standing is free
	GameState.mode = "explore"
	GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.UP})
	t.check(not Conditions.has(f, "prone") and f["pos"] == FAR + Vector2i(1, 11), "Prone: outside a fight the hero gets up and steps")
	# with Speed 0 a Prone creature can't stand
	Conditions.apply(GameState, g, "prone", f)
	Conditions.apply(GameState, g, "restrained", f)
	GameState.mode = "combat"
	Resolve.turn_start(GameState, gob, g)
	t.check(Conditions.has(g, "prone"), "Prone: with Speed 0 it can't right itself")
	# a creature immune to Prone
	var cube := CombatTests._creature("gelatinous_cube", Vector2i(10, 4))
	t.check(not Conditions.apply(GameState, _m(cube), "prone", f), "Prone: the Gelatinous Cube is immune")


static func _test_restrained(t: Node) -> void:
	CombatTests._arena(["fighter", "wizard"])
	var f := _hero(0)
	var gob := CombatTests._creature("goblin", Vector2i(3, 12))
	Conditions.apply(GameState, f, "restrained", _m(gob))
	t.check(Conditions.speed_zero(f), "Restrained: Speed 0")
	t.check(int(_atk(_m(gob), f)["mode"]) == 1 and int(_atk(f, _m(gob))["mode"]) == -1, "Restrained: attacks against it Advantage, its own Disadvantage")
	var dex := Resolve.save_test(GameState, f, "dex", 10, {"preview": true})
	t.check(int(dex["mode"]) == -1 and _has_reason(dex["disadvantage"], "Restrained") and int(Resolve.save_test(GameState, f, "con", 10, {"preview": true})["mode"]) == 0,
		"Restrained: Disadvantage on Dexterity saves only")
	# a trap's Dexterity save: two dice in the event
	var r := Resolve.saving_throw(GameState, f, "dex", 13, {"with": "test"})
	t.check(int(r["mode"]) == -1 and (r["rolls"] as Array).size() == 2, "Restrained: a Dex save rolls two d20s, keeps the lower")
	CombatTests._fight(f["id"])
	GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.LEFT})
	t.check(f["pos"] == FAR + Vector2i(2, 12), "Restrained: the hero can't move")


static func _test_unconscious_and_dying(t: Node) -> void:
	CombatTests._arena(["fighter", "cleric"])
	var f := _hero(0)
	var c := _hero(1)
	var gob := CombatTests._creature("goblin", Vector2i(3, 12))
	var seq := GameState.event_seq
	Resolve.take_damage(GameState, f, 999, "slashing", _m(gob))
	t.check(int(f["hp"]) == 0 and Conditions.has(f, "unconscious") and Conditions.has(f, "prone") and Conditions.has(f, "incapacitated"),
		"Unconscious: a hero at 0 HP is Unconscious (Incapacitated and Prone)")
	var down := GameState.recent_events.filter(func(e): return int(e["seq"]) > seq and e["type"] in ["hero_down", "condition_on"]).map(func(e): return e["type"])
	t.check(down == ["hero_down", "condition_on"] and _last("condition_on")["source"] == "dying", "Unconscious: hero_down, then condition_on from 'dying'")
	t.check(str(Resolve.saving_throw(GameState, f, "str", 1)["auto_fail"]) == "Unconscious", "Unconscious: fails Strength saves")
	var blow := _atk(_m(gob), f)
	t.check(int(blow["mode"]) == 1 and str(blow["auto_crit"]) != "", "Unconscious: attacks against it have Advantage, critical within 5 ft")
	# the death save still rolls; healing ends Unconscious and leaves the hero Prone
	var heal := Resolve.heal(GameState, f, 5, c["id"], "a potion", "potion")
	t.check(heal > 0 and int(f["hp"]) > 0 and not Conditions.has(f, "unconscious") and Conditions.has(f, "prone") and Conditions.active(f).size() == 1,
		"Unconscious: regaining HP ends it; the hero stays Prone (SRD 5.2.1)")
	t.check(_last("condition_off")["condition"] == "unconscious", "Unconscious: condition_off when the hero is back up")
	# a stable hero who comes to after the fight
	Resolve.take_damage(GameState, f, 999, "slashing", _m(gob))
	f["stable"] = true
	GameState._recover_stable_heroes()
	t.check(int(f["hp"]) == 1 and not Conditions.has(f, "unconscious"), "Unconscious: a stable hero who comes to is no longer Unconscious")
	# a natural 20 on a death save
	Resolve.take_damage(GameState, f, 999, "slashing", _m(gob))
	GameState._revive(f, 1)
	t.check(not Conditions.has(f, "unconscious"), "Unconscious: any revival (a natural 20's too, through _revive) ends it")
	# the dying hero's turn: still a death save, nothing skipped twice
	Resolve.take_damage(GameState, f, 999, "slashing", _m(gob))
	seq = GameState.event_seq
	Resolve.start_hero_turn(GameState, f)
	t.check(_count("death_save", seq) == 1, "Unconscious: a dying hero's turn still rolls its death save")


static func _test_damage_at_zero(t: Node) -> void:
	CombatTests._arena(["fighter", "cleric"])
	var f := _hero(0)
	var gob := CombatTests._creature("goblin", Vector2i(3, 12))
	Resolve.take_damage(GameState, f, 999, "slashing", _m(gob))
	f["stable"] = true
	Resolve.take_damage(GameState, f, 2, "slashing", _m(gob))
	t.check(int(f["death_failures"]) == 1 and not f["stable"], "dying: damage at 0 HP is a death save failure and ends stability (SRD 5.2.1)")
	Resolve.take_damage(GameState, f, 2, "slashing", _m(gob), true)
	t.check(int(f["death_failures"]) == 3 and f["dead"] and not _last("hero_die").is_empty(), "dying: a critical hit is two failures; three, and the hero dies")


# --- durations ------------------------------------------------------------------------------

static func _test_duration_turn_end(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	var r := _hero(1)
	var ghoul := CombatTests._creature("ghoul", Vector2i(3, 12))
	CombatTests._fight(ghoul)
	# the Ghoul's Claw: Paralyzed until the end of the target's next turn (given on the Ghoul's turn)
	Conditions.apply(GameState, f, "paralyzed", _m(ghoul), {"until": "turn_end"})
	Resolve.turn_end(GameState, r["id"], r)
	t.check(Conditions.has(f, "paralyzed"), "turn_end: another's turn end changes nothing")
	Resolve.turn_end(GameState, f["id"], f)
	t.check(not Conditions.has(f, "paralyzed"), "turn_end: it ends at the end of the owner's (here its own) next turn")
	# given during the owner's own turn: not this turn's end, the next one's
	CombatTests._fight(f["id"])
	Conditions.apply(GameState, f, "poisoned", SRC, {"until": "turn_end"})
	Resolve.turn_end(GameState, f["id"], f)
	t.check(Conditions.has(f, "poisoned"), "turn_end: given on its own turn, this turn's end doesn't count ('its next turn')")
	Resolve.turn_end(GameState, f["id"], f)
	t.check(not Conditions.has(f, "poisoned"), "turn_end: ...the next one does")
	Conditions.apply(GameState, f, "poisoned", SRC, {"until": "turn_end", "this_turn": true})
	Resolve.turn_end(GameState, f["id"], f)
	t.check(not Conditions.has(f, "poisoned"), "turn_end: this_turn ends it at the end of the current turn")
	# a real turn order: given by the creature on its turn, ends when the hero ends its turn
	CombatTests._fight(f["id"])
	GameState.initiative = [f["id"], r["id"], ghoul]
	GameState._init_order = {f["id"]: [30, 10], r["id"]: [20, 10], ghoul: [10, 10]}
	GameState.turn_index = 2
	Conditions.apply(GameState, f, "poisoned", _m(ghoul), {"until": "turn_end"})
	GameState.turn_index = 0
	f["has_action"] = true
	GameState.handle_intent(1, {"type": "end_turn", "actor": f["id"]})
	t.check(not Conditions.has(f, "poisoned") and GameState.current_actor() == r["id"], "turn_end: ends as the hero ends its turn (end_turn)")


static func _test_duration_turn_start(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	var cent := CombatTests._creature("giant_centipede", Vector2i(3, 12))
	# the Giant Centipede's Bite: Poisoned until the start of the centipede's next turn
	Conditions.apply(GameState, f, "poisoned", _m(cent), {"until": "turn_start", "owner": cent})
	Resolve.turn_start(GameState, f["id"], f)
	t.check(Conditions.has(f, "poisoned"), "turn_start: the hero's own turn start doesn't end it")
	Resolve.turn_start(GameState, cent, _m(cent))
	t.check(not Conditions.has(f, "poisoned"), "turn_start: it ends at the start of the owner's (the centipede's) next turn")
	# through the turn order
	Conditions.apply(GameState, f, "poisoned", _m(cent), {"until": "turn_start", "owner": cent})
	CombatTests._fight(f["id"])
	GameState.initiative = [f["id"], cent]
	GameState._init_order = {f["id"]: [30, 10], cent: [10, 10]}
	GameState.turn_index = 0
	_m(cent)["ac"] = 50
	GameState.handle_intent(1, {"type": "end_turn", "actor": f["id"]})
	t.check(not Conditions.has(f, "poisoned"), "turn_start: the centipede's turn came round and it ended")


static func _test_duration_rounds(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	Conditions.apply(GameState, f, "frightened", SRC, {"until": "rounds", "rounds": 2})
	t.check(f["conditions"][0]["duration"]["owner"] == f["id"], "rounds: with no creature as the source, owned by the creature itself")
	Resolve.turn_start(GameState, f["id"], f)
	t.check(Conditions.has(f, "frightened") and int(f["conditions"][0]["duration"]["rounds"]) == 1, "rounds: counts down at the start of the owner's turn")
	Resolve.turn_end(GameState, f["id"], f)
	t.check(Conditions.has(f, "frightened"), "rounds: a turn's end doesn't count")
	Resolve.turn_start(GameState, f["id"], f)
	t.check(not Conditions.has(f, "frightened"), "rounds: ends when the rounds run out")


static func _test_duration_save_end(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	var gob := CombatTests._creature("goblin", Vector2i(3, 12))
	CombatTests._fight(f["id"])
	Conditions.apply(GameState, f, "poisoned", _m(gob), {"until": "save_end", "save": {"ability": "con", "dc": 30}})
	var seq := GameState.event_seq
	Resolve.turn_end(GameState, f["id"], f)
	var ev := _last("condition_save")
	t.check(_count("condition_save", seq) == 1 and Conditions.has(f, "poisoned") and ev["condition"] == "poisoned" and ev["ability"] == "con" and int(ev["dc"]) == 30
		and not ev["success"] and int(ev["modifier"]) == Resolve.save_modifier(GameState, f, "con"), "save_end: a failed save at the end of its turn keeps it (condition_save with the Fighter's Con save)")
	Conditions.apply(GameState, f, "poisoned", _m(gob), {"until": "save_end", "save": {"ability": "con", "dc": 1}})
	Resolve.turn_end(GameState, f["id"], f)
	t.check(not Conditions.has(f, "poisoned") and _last("condition_save")["success"], "save_end: a success ends it")
	# Hold Person's shape: while concentrating, a Wisdom save at the end of each turn (a Cultist: Wis save +2)
	var cult := CombatTests._creature("cultist", Vector2i(6, 12))
	Conditions.apply(GameState, _m(cult), "paralyzed", f, {"until": "concentration", "save": {"ability": "wis", "dc": 1}})
	Resolve.turn_end(GameState, cult, _m(cult))
	t.check(not Conditions.has(_m(cult), "paralyzed"), "save: any duration with a save repeats it at the end of the creature's turns")
	# an automatic failure: Paralyzed fails its Dex save to end Restrained
	Conditions.apply(GameState, _m(gob), "paralyzed", f)
	Conditions.apply(GameState, _m(gob), "restrained", f, {"until": "save_end", "save": {"ability": "dex", "dc": 1}})
	Resolve.turn_end(GameState, gob, _m(gob))
	t.check(Conditions.has(_m(gob), "restrained") and str(_last("condition_save").get("auto_fail", "")) == "Paralyzed", "save_end: a Paralyzed creature fails a Dex save to end it")


static func _test_duration_concentration_and_permanent(t: Node) -> void:
	CombatTests._arena(["wizard", "fighter"])
	var w := _hero(0)
	var a := CombatTests._creature("goblin", Vector2i(3, 12))
	var b := CombatTests._creature("goblin", Vector2i(4, 11))
	Conditions.apply(GameState, _m(a), "restrained", w, {"until": "concentration"})
	Conditions.apply(GameState, _m(b), "restrained", w, {"until": "concentration"})
	Conditions.apply(GameState, _m(b), "prone", w)
	for i in 3:
		Resolve.turn_start(GameState, a, _m(a))
		Resolve.turn_end(GameState, a, _m(a))
	t.check(Conditions.has(_m(a), "restrained") and Conditions.has(_m(b), "prone"), "concentration and permanent: turns don't end them")
	Conditions.remove_from_source(GameState, w["id"], "concentration")
	t.check(not Conditions.has(_m(a), "restrained") and not Conditions.has(_m(b), "restrained") and Conditions.has(_m(b), "prone"),
		"concentration: remove_from_source(caster, 'concentration') ends those on every creature, not the rest")
	GameState.mode = "combat"
	GameState._check_combat_over()   # creatures are still awake: nothing ends
	t.check(Conditions.has(_m(b), "prone"), "permanent: stays")


static func _test_combat_end_and_source_gone(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	var r := _hero(1)
	var gob := CombatTests._creature("goblin", Vector2i(3, 12))
	var keeper := CombatTests._creature("goblin", Vector2i(30, 3))   # keeps the fight going when the goblin falls
	CombatTests._fight(f["id"])
	Conditions.apply(GameState, f, "poisoned", _m(gob), {"until": "rounds", "rounds": 10})
	Conditions.apply(GameState, f, "frightened", _m(gob), {"until": "save_end"})
	Conditions.apply(GameState, r, "prone", _m(gob))
	Conditions.apply(GameState, r, "restrained", _m(gob), {"until": "turn_start", "owner": gob})
	Conditions.apply(GameState, r, "blinded", SRC, {"until": "concentration", "owner": "h99"})
	# the goblin falls: what it owned ends (its turn never comes), a grapple would too
	_m(gob)["hp"] = 0
	GameState._monster_fell_check(_m(gob))
	t.check(not Conditions.has(r, "restrained") and Conditions.has(r, "prone") and Conditions.has(f, "poisoned") and f["conditions"][0]["duration"]["owner"] == f["id"],
		"source gone: a turn-boundary duration the fallen creature owned ends; its rounds go on, counted on the hero's turns; permanent ones stay")
	# the fight ends: turn-based durations end with it
	GameState._remove_monster(keeper)
	GameState._check_combat_over()
	t.check(GameState.mode == "explore" and not Conditions.has(f, "poisoned") and not Conditions.has(f, "frightened") and Conditions.has(r, "prone") and Conditions.has(r, "blinded"),
		"combat end: rounds and save-ends conditions end with the fight; permanent and concentration stay")


static func _test_watchers(t: Node) -> void:
	CombatTests._arena(["wizard"])
	var w := _hero(0)
	var heard: Array = []
	Conditions.watch("test", func(_gs, c, id, on): heard.append([c["id"], id, on]))
	Conditions.apply(GameState, w, "paralyzed", SRC)
	Conditions.remove(GameState, w, "paralyzed")
	Conditions.unwatch("test")
	Conditions.apply(GameState, w, "prone", SRC)
	t.check(heard == [[w["id"], "paralyzed", true], [w["id"], "incapacitated", true], [w["id"], "paralyzed", false], [w["id"], "incapacitated", false]],
		"watchers: told of every condition gained and lost, also one given through another; unwatch stops it (%s)" % str(heard))


# --- saving throws and damage types ---------------------------------------------------------

static func _test_save_proficiencies(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue", "cleric", "wizard"])
	var bad: Array = []
	for i in 4:
		var h := _hero(i)
		var cls: GameData.HeroClass = GameData.classes[h["class_id"]]
		if str(h.get("save_proficiencies")) != str(cls.save_proficiencies):
			bad.append("%s carries %s" % [h["class_id"], str(h.get("save_proficiencies"))])
		for a in Rules.ABILITIES:
			var want := Rules.ability_modifier(int(h["abilities"][a])) + (Rules.proficiency_bonus(int(h["level"])) if a in cls.save_proficiencies else 0)
			if Resolve.save_modifier(GameState, h, a) != want:
				bad.append("%s %s" % [h["class_id"], a])
	t.check(bad.is_empty(), "saves: each hero adds its class's save proficiencies, the ability modifier for the rest %s" % str(bad))
	var f := _hero(0)
	DebugOps._set_level(f, 5)
	t.check(Resolve.save_modifier(GameState, f, "con") == Rules.ability_modifier(int(f["abilities"]["con"])) + 3, "saves: at level 5 the bonus is +3")
	# a trap's save uses it (the dice roller's modifier is the same number)
	var trap: GameData.TrapSpec = GameData.trap(GameData.traps.keys().filter(func(k): return GameData.traps[k].save == "con")[0])
	var seq := GameState.event_seq
	Resolve.spring_trap(GameState, f, f["pos"], trap.id, trap, {"dc": 11, "damage": "1d4", "extra_damage": ""}, "")
	var ev := _last("trap_triggered")
	t.check(_count("trap_triggered", seq) == 1 and int(ev["modifier"]) == Resolve.save_modifier(GameState, f, "con"), "saves: a trap's Con save adds the Fighter's proficiency")


static func _test_species_save_advantage(t: Node) -> void:
	GameState.new_game(77, ["D", "H"], 1, [{"class": "fighter", "species": "dwarf"}, {"class": "rogue", "species": "halfling"}], "")
	var d := _hero(0)
	var h := _hero(1)
	var vs_poison := Resolve.save_test(GameState, d, "con", 12, {"against": "poisoned", "preview": true})
	var plain := Resolve.save_test(GameState, d, "con", 12, {"preview": true})
	t.check(int(vs_poison["mode"]) == 1 and _has_reason(vs_poison["advantage"], "Dwarf") and int(plain["mode"]) == 0,
		"Dwarven Resilience: Advantage on saves to avoid or end Poisoned, not on others")
	t.check(int(Resolve.save_test(GameState, h, "wis", 12, {"against": "frightened", "preview": true})["mode"]) == 1
		and int(Resolve.save_test(GameState, h, "wis", 12, {"against": "poisoned", "preview": true})["mode"]) == 0, "Brave: a Halfling's Advantage against Frightened")
	# the save to end a condition passes `against`: a Dwarf rolls it with Advantage
	GameState.mode = "combat"
	Conditions.apply(GameState, d, "poisoned", SRC, {"until": "save_end", "save": {"ability": "con", "dc": 15}})
	Resolve.turn_end(GameState, d["id"], d)
	var ev := _last("condition_save")
	t.check(int(ev.get("mode", 0)) == 1 and (ev.get("rolls", []) as Array).size() == 2, "Dwarven Resilience: the save to end Poisoned rolls two d20s")
	t.check(d.get("resistances") == ["poison"] and not h.has("resistances"), "species: a Dwarf carries Resistance to poison, a Halfling nothing")


static func _test_damage_types(t: Node) -> void:
	CombatTests._arena(["cleric", "wizard", "fighter"])
	var c := _hero(0)
	var w := _hero(1)
	var f := _hero(2)
	t.check(c["damage_type"] == "bludgeoning" and w["damage_type"] == "piercing" and f["damage_type"] == "slashing", "damage types: heroes carry their melee weapon's (mace, dagger, greatsword)")
	var sk := CombatTests._creature("skeleton", Vector2i(3, 12))
	# the maths: halve (round down), double, both in that order, immunity none
	var sh := CombatTests._creature("shadow", Vector2i(30, 12))
	t.check(Resolve.adjust_damage(GameState, _m(sk), 7, "bludgeoning")["amount"] == 14 and Resolve.adjust_damage(GameState, _m(sk), 7, "bludgeoning")["adjust"] == "vulnerable",
		"damage types: Vulnerability doubles (7 -> 14)")
	t.check(Resolve.adjust_damage(GameState, _m(sh), 7, "fire")["amount"] == 3 and Resolve.adjust_damage(GameState, _m(sh), 7, "fire")["adjust"] == "resisted",
		"damage types: Resistance halves, round down (7 -> 3)")
	t.check(Resolve.adjust_damage(GameState, _m(sh), 9, "radiant")["amount"] == 18 and Resolve.adjust_damage(GameState, _m(sh), 9, "necrotic")["amount"] == 0
		and Resolve.adjust_damage(GameState, _m(sh), 9, "necrotic")["adjust"] == "immune", "damage types: the Shadow takes double radiant, no necrotic")
	var both := {"id": "x", "resistances": ["fire"], "vulnerabilities": ["fire"]}
	t.check(Resolve.adjust_damage(GameState, both, 7, "fire")["amount"] == 6, "damage types: Resistance first, then Vulnerability (7 -> 3 -> 6, SRD 5.2.1 order)")
	t.check(Resolve.adjust_damage(GameState, _m(sk), 7, "slashing")["amount"] == 7 and Resolve.adjust_damage(GameState, _m(sk), 7, "")["amount"] == 7,
		"damage types: other types, and untyped damage, land whole")
	# in play: the Cleric's mace on a Skeleton shows "vulnerable" and lands double
	_m(sk)["ac"] = -50
	var ev := {}
	for i in 30:
		CombatTests._fight(c["id"])
		GameState.handle_intent(1, {"type": "move", "actor": c["id"], "dir": Vector2i.RIGHT})
		ev = _last("attack")
		if ev.get("hit", false):
			break
	t.check(ev.get("hit", false) and ev.get("adjust", "") == "vulnerable" and _log_has("(vulnerable)"),
		"damage types: a mace hit on a Skeleton is marked vulnerable in the event and the log")
	# a creature's attack on a Dwarf: poison resisted (a poison trap)
	GameState.new_game(78, ["D"], 1, [{"class": "fighter", "species": "dwarf"}], "")
	var d := _hero(0)
	t.check(Resolve.adjust_damage(GameState, d, 9, "poison")["amount"] == 4, "damage types: a Dwarf halves poison (9 -> 4)")
	# a creature's damage type comes from its stat block
	t.check(Resolve.defense({"key": "ogre"}, "damage_type") == "bludgeoning" and Resolve.ranged_damage_type({"key": "ogre"}) == "piercing"
		and Resolve.ranged_damage_type({"key": "zombie"}) == "", "damage types: a creature's melee and ranged types from monsters.json")


static func _log_has(text: String) -> bool:
	for e in GameState.log_entries.slice(maxi(0, GameState.log_entries.size() - 8)):
		if text in str(e["text"]):
			return true
	return false


# --- what the screen says -------------------------------------------------------------------

static func _test_odds_follow_conditions(t: Node) -> void:
	CombatTests._arena(["fighter", "wizard"])
	var f := _hero(0)
	var gob := CombatTests._creature("goblin", Vector2i(3, 12))
	var plain := Odds.melee(f, gob)
	Conditions.apply(GameState, _m(gob), "prone", f)
	var prone := Odds.melee(f, gob)
	t.check(int(prone["mode"]) == 1 and float(prone["chance"]) > float(plain["chance"]) and _has_reason(prone["advantage"], "Prone target"),
		"odds: a Prone foe next to you: Advantage in the hit chance, with its reason")
	Conditions.remove(GameState, _m(gob), "prone")
	Conditions.apply(GameState, _m(gob), "paralyzed", f)
	var para := Odds.melee(f, gob)
	t.check(absf(float(para["crit"]) - float(para["chance"])) < 0.0001, "odds: against a Paralyzed foe within 5 ft every hit is a critical (crit = hit chance)")
	Conditions.remove(GameState, _m(gob), "paralyzed")
	Conditions.apply(GameState, f, "poisoned", SRC)
	var mine := Odds.melee(f, gob)
	t.check(int(mine["mode"]) == -1 and float(mine["chance"]) < float(plain["chance"]), "odds: a Poisoned hero's own odds drop")
	Conditions.apply(GameState, f, "restrained", SRC)
	var foe := Odds.foe_hits(_m(gob), f)
	var foe_plain := Odds.foe_hits(_m(gob), _hero(1))
	t.check(float(foe["chance"]) > float(Rules.hit_chance(int(_m(gob)["attack_bonus"]), int(f["ac"]), 0)["hit"]) and foe_plain.has("chance")
		and int(Resolve.attack_test(GameState, _m(gob), f, "melee", {"preview": true})["mode"]) == 1,
		"odds: a creature's chance against a Restrained hero has Advantage")
	Conditions.remove(GameState, f, "restrained")
	# the odds agree with many rolls (a Prone target: Advantage)
	Conditions.remove(GameState, f, "poisoned")
	Conditions.apply(GameState, _m(gob), "prone", f)
	var odds := Odds.melee(f, gob)
	var hits := 0
	var n := 4000
	var test := Resolve.attack_test(GameState, f, _m(gob), "melee")
	GameState.dice = Dice.new(1234)
	for i in n:
		if Resolve.roll_attack(GameState, int(f["attack_bonus"]), int(_m(gob)["ac"]), test, Character.is_lucky(f), Character.crit_on(f))["hit"]:
			hits += 1
	t.check(absf(float(hits) / n - float(odds["chance"])) < 0.03, "odds: Rules.hit_chance with the conditions' Advantage matches %d rolls (%.3f vs %.3f)" % [n, float(hits) / n, float(odds["chance"])])


static func _test_ranged_close_combat(t: Node) -> void:
	CombatTests._arena(["wizard", "fighter"])
	var w := _hero(0)
	var near := CombatTests._creature("goblin", Vector2i(3, 12))
	var far := CombatTests._creature("goblin", Vector2i(7, 12))
	t.check(GameState.foe_within_5ft(w["pos"]) == near, "close combat: an awake foe next to the caster")
	Conditions.apply(GameState, _m(near), "incapacitated", SRC)
	t.check(GameState.foe_within_5ft(w["pos"]) == "", "close combat: an Incapacitated foe doesn't hinder a ranged attack (SRD 5.2.1)")
	Conditions.remove(GameState, _m(near), "incapacitated")
	Conditions.apply(GameState, _m(near), "blinded", SRC)
	t.check(GameState.foe_within_5ft(w["pos"]) == "", "close combat: nor does one that can't see")
	var chk := GameState.ranged_check(w, far)
	t.check(chk["ok"] and not _has_reason(chk.get("reasons", []), "a foe within 5 ft"), "close combat: the shot at the far goblin has no Disadvantage from the blinded one")


static func _test_describe(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	var cent := CombatTests._creature("giant_centipede", Vector2i(3, 12))
	Conditions.apply(GameState, f, "poisoned", _m(cent), {"until": "turn_start", "owner": cent})
	Conditions.apply(GameState, f, "prone", _m(cent))
	Conditions.apply(GameState, f, "restrained", SRC, {"until": "rounds", "rounds": 3, "save": {"ability": "str", "dc": 12}})
	var lines := Conditions.describe(GameState, f)
	t.check(lines.size() == 3 and lines[0]["name"] == "Poisoned" and "start of the Giant Centipede's next turn" in str(lines[0]["until"]) and str(lines[0]["rule"]) != ""
		and lines[0]["source"] == "Giant Centipede", "describe: name, rule, source and 'until the start of the Giant Centipede's next turn' (%s)" % str(lines[0]))
	t.check(lines[1]["until"] == "" and "3 rounds" in str(lines[2]["until"]) and "Str save DC 12" in str(lines[2]["until"]), "describe: permanent says nothing; rounds and a save in words (%s)" % str(lines[2]["until"]))
	t.check(_log_has("is Poisoned (Giant Centipede), until the start of the Giant Centipede's next turn"), "describe: the log says who and how long")


static func _test_view(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	var gob := CombatTests._creature("goblin", Vector2i(3, 12))
	Conditions.apply(GameState, f, "prone", _m(gob))
	Conditions.apply(GameState, f, "poisoned", _m(gob))
	Conditions.apply(GameState, f, "poisoned", SRC)
	Conditions.apply(GameState, _m(gob), "paralyzed", f)
	t.check(StatusIcons.ids_of(f) == ["prone", "poisoned"] and StatusIcons.ids_of(_m(gob)) == ["paralyzed"], "view: each condition's icon once, its own only (Paralyzed, not also Incapacitated)")
	var missing: Array = GameData.conditions.keys().filter(func(id): return StatusIcons.texture(id) == null)
	t.check(missing.is_empty(), "view: every condition has a picture in art/ui/status/ (the stand-ins) %s" % str(missing))
	var ln := StatusIcons.lines(GameState, f)
	t.check(ln.size() == 2 and ln[0].begins_with("Prone: ") and "Disadvantage" in ln[1], "view: tooltip lines, a one-line rule each (%s)" % str(ln))
	CombatTests._fight(f["id"])
	var entries := TurnBar.entries_from_state(f["id"], Callable(), 1, func(_i): return Color.WHITE)
	var fe: Dictionary = entries.filter(func(e): return e["id"] == f["id"])[0]
	var ge: Dictionary = entries.filter(func(e): return e["id"] == gob)[0]
	t.check(fe["conditions"] == ["prone", "poisoned"] and ge["conditions"] == ["paralyzed"] and "Paralyzed" in TurnBar.chip_words(ge),
		"view: the turn bar's chips carry their conditions, the chip's words name them")
	var mc := MouseController.new()
	var tip := mc.describe(f["id"], _m(gob)["pos"])
	t.check("Paralyzed" in tip, "view: the map tooltip over a creature lists its conditions (%s)" % tip.replace("\n", " / "))
	var sheet := CharSheet.new()
	var m := sheet.model(f)
	t.check(int(m["saves"]["str"]["bonus"]) == Resolve.save_modifier(GameState, f, "str") and m["saves"]["con"]["proficient"] and not m["saves"]["dex"]["proficient"],
		"view: the sheet shows each save, the Fighter's Str and Con marked proficient")
	t.check(m["defence"].any(func(r): return r[0] == "Prone") and (m["conditions"] as Array).size() == 2, "view: the sheet lists the hero's conditions with their rules")
	sheet.free()
	# sounds by file name, with fallbacks; none for a hero dropping (hero_down has its own)
	t.check(AudioDirector.sound_for({"type": "condition_on", "condition": "prone", "source": gob}, false) == ["condition_on_prone", "condition_on"]
		and AudioDirector.sound_for({"type": "condition_on", "condition": "unconscious", "source": "dying"}, true).is_empty()
		and AudioDirector.sound_for({"type": "condition_off", "condition": "prone", "source": ""}, true) == ["condition_off_prone", "condition_off"]
		and AudioDirector.sound_for({"type": "condition_immune", "condition": "poisoned"}, true)[-1] == "attack_miss",
		"view: condition sounds (the storyteller's table): condition_on_<id> then condition_on; off; immune falls back to a miss")
	# the Presenter: a floater with the condition's name, "resisted" beside a number
	var pr := Presenter.new()
	pr.visual[f["id"]] = Vector2(2, 2)
	pr.visual[gob] = Vector2(3, 2)
	pr._finish({"type": "condition_on", "actor": f["id"], "condition": "prone", "source": gob})
	pr._finish({"type": "attack", "attacker": f["id"], "target": gob, "hit": true, "crit": false, "damage": 3, "adjust": "resisted", "damage_type": "fire"})
	var texts: Array = pr.floaters.map(func(x): return str(x["text"]))
	var fire: Array = pr.floaters.filter(func(x): return str(x["text"]) == "3")
	t.check("Prone" in texts and "resisted" in texts and not fire.is_empty() and fire[0]["color"] == Presenter.DAMAGE_COLORS["fire"],
		"view: the condition's name floats up; a fire hit's number in fire's colour with 'resisted' beside it (%s)" % str(texts))



# --- snapshots, saves, replays --------------------------------------------------------------

static func _test_snapshot_and_save(t: Node) -> void:
	GameState.new_game(5151, ["A", "B"], 1, [{"class": "fighter"}, {"class": "rogue"}])
	var a := _hero(0)
	var h0 := GameState.state_hash()
	Conditions.apply(GameState, a, "poisoned", SRC, {"until": "rounds", "rounds": 3})
	t.check(GameState.state_hash() != h0, "snapshot: a condition changes the state hash")
	var snap := GameState.to_snapshot(false)
	t.check(snap["players"][a["id"]]["conditions"][0]["id"] == "poisoned", "snapshot: friends receive the hero's conditions")
	var saved := GameState.to_save().duplicate(true)
	var h := GameState.state_hash()
	GameState.new_game(1, ["X"], 1)
	var err := GameState.load_save(saved)
	t.check(err == "" and GameState.state_hash() == h and Conditions.has(_hero(0), "poisoned") and int(_hero(0)["conditions"][0]["duration"]["rounds"]) == 3,
		"saves: conditions and their durations survive a save (%s)" % err)
	Conditions.remove(GameState, _hero(0), "poisoned")
	t.check(not _hero(0).has("conditions"), "snapshot: with the condition gone, no empty key is left (older hashes stay as they were)")


static func _test_migration(t: Node) -> void:
	GameState.new_game(5152, ["A", "B"], 1, [{"class": "wizard", "species": "dwarf"}, {"class": "fighter"}])
	var a := _hero(0)
	var b := _hero(1)
	b["hp"] = 0
	var old := {"format": 9, "generator_version": GameData.dungeon.generator_version, "data_fingerprint": GameData.fingerprint, "state": GameState.to_save().duplicate(true)}
	for hid in old["state"]["players"]:
		for k in ["save_proficiencies", "damage_type", "resistances", "conditions"]:
			old["state"]["players"][hid].erase(k)
	var m := SaveGame.check(old)
	t.check(m["error"] == "" and int(m["data"]["format"]) == SaveGame.FORMAT and SaveGame.FORMAT >= 10, "migration: a format-9 save migrates to the current format (%s)" % m["error"])
	var ma: Dictionary = m["data"]["state"]["players"][a["id"]]
	var mb: Dictionary = m["data"]["state"]["players"][b["id"]]
	t.check(ma["save_proficiencies"] == ["int", "wis"] and ma["damage_type"] == "piercing" and ma["resistances"] == ["poison"] and not ma.has("conditions"),
		"migration: heroes get their class's save proficiencies, their weapon's damage type, their species' resistances")
	t.check(Conditions.has(mb, "unconscious") and mb["conditions"][0]["source"]["id"] == "dying", "migration: a hero at 0 HP becomes Unconscious")
	var err := GameState.load_save(m["data"]["state"])
	t.check(err == "" and Conditions.has(_hero(1), "unconscious"), "migration: the migrated save loads (%s)" % err)


static func _test_replay(t: Node) -> void:
	# a recorded game where conditions come and go through dev ops replays exactly
	GameState.debug_enabled = true
	GameState.new_game(5153, ["A", "B"], 1, [{"class": "fighter"}, {"class": "rogue"}])
	var a: String = GameState.player_order[0]
	var b: String = GameState.player_order[1]
	GameState.handle_intent(1, {"type": "debug", "op": "spawn", "actor": a, "key": "goblin", "count": 2})
	GameState.handle_intent(1, {"type": "debug", "op": "condition", "actor": a, "creature": true, "id": "prone", "until": "rounds", "rounds": 2})
	GameState.handle_intent(1, {"type": "debug", "op": "condition", "actor": a, "target": b, "id": "poisoned", "until": "save_end", "save": "con", "dc": 12})
	GameState.handle_intent(1, {"type": "debug", "op": "condition", "actor": a, "target": a, "id": "restrained", "until": "turn_end"})
	var played := 0
	for i in 12:
		var cur := GameState.current_actor()
		if not GameState.players.has(cur) or GameState.mode != "combat":
			break
		GameState.handle_intent(1, {"type": "end_turn", "actor": cur})
		played += 1
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	var saves := GameState.recent_events.filter(func(e): return e["type"] == "condition_save").size()
	GameState.debug_enabled = false
	var r := Replay.run(rec)
	t.check(r["error"] == "" and r["matches"], "replay: a game with conditions, durations and saves replays exactly (%s; %d turns, %d saves)" % [r["error"], played, saves])
