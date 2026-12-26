class_name ResolveTests
extends RefCounted
## Tests for the rules' resolution and its extension points (ROADMAP 0.8.0 T0;
## scripts/core/resolve.gd, scripts/core/hooks.gd): every hook point fires where Resolve
## says, with what it says, and what a provider writes changes the roll, the damage, the
## healing or the turn as documented, in the log and the events too; with no provider
## nothing changes (the replay fixtures in tests/replay_fixtures/ check whole games).
## Run from test_main.gd: ResolveTests.run(self). Uses CombatTests' arena.

const FAR := CombatTests.FAR


static func run(t: Node) -> void:
	Hooks.clear()
	_test_registry(t)
	_test_plain_rolls_unchanged(t)
	_test_attack_sources(t)
	_test_attack_bonuses_and_ac(t)
	_test_odds_and_ranged_check_follow(t)
	_test_saves(t)
	_test_checks_and_initiative(t)
	_test_damage_types(t)
	_test_damage_hooks(t)
	_test_attack_hit_and_after(t)
	_test_healing(t)
	_test_turn_hooks(t)
	_test_rest_and_combat_end(t)
	Hooks.clear()
	t.check(Hooks.listing().is_empty(), "hooks: clear leaves no provider")
	Hooks.reset()
	t.check(Hooks.listing() == _modules_only() and _only_modules(Hooks.listing()), "hooks: reset leaves only the rules modules' own providers (Hooks.install())")
	t.check(Hooks.listing().get("d20", []).has("traits") and Hooks.listing().get("d20", []).has("spells") and Hooks.listing().get("d20", []).has("cover"),
		"hooks: reset installs the rules modules' own providers again (0.8.0: Traits, Spellcasting, Cover)")


## What Hooks.install() adds by itself (the rules modules: Conditions in 0.8.0 T1), for tests
## that count providers: a fresh registry's listing.
static func _modules_only() -> Dictionary:
	Hooks.reset()
	return Hooks.listing()


## Provider ids the 0.8.0 rules modules install (Hooks.install()); each track adds its own.
const MODULE_PROVIDERS := ["conditions",   # T1: conditions (scripts/core/conditions.gd)
	"spells",                              # T2: spells, Concentration, long rests (scripts/core/spellcasting.gd)
	"traits", "traits_flee",               # T3: creature traits, class features (scripts/core/traits.gd)
	"cover",                               # T4: cover (scripts/core/cover.gd)
	"inspiration",                         # T5: Heroic Inspiration (scripts/core/inspiration.gd)
	"species",                             # 0.9.0 T5: species traits (scripts/core/species_traits.gd)
	"items"]                               # 0.11.0 T2: magic items and thrown gear (scripts/core/item_effects.gd)


static func _only_modules(listing: Dictionary) -> bool:
	for point in listing:
		for id in listing[point]:
			if not id in MODULE_PROVIDERS:
				return false
	return true


static func _hero(i: int) -> Dictionary:
	return CombatTests._hero(i)


## Loops `fn` (an attack) until the last `type` event satisfies `want`, at most n times.
static func _until(n: int, fn: Callable, type: String, want: Callable) -> Dictionary:
	for i in n:
		fn.call()
		var ev := CombatTests._last(type)
		if want.call(ev):
			return ev
	return {}


static func _log_has(text: String, last_n: int = 6) -> bool:
	var entries: Array = GameState.log_entries.slice(maxi(0, GameState.log_entries.size() - last_n))
	for e in entries:
		if text in str(e["text"]):
			return true
	return false


# --- the registry ---------------------------------------------------------------------------

static func _test_registry(t: Node) -> void:
	t.check(Hooks.listing().is_empty(), "hooks: cleared, no provider is left (the pipeline's own tests run bare)")
	var base := _modules_only()
	t.check(base.get("d20", []).has("conditions") and base.get("turn_start", []).has("conditions") and base.get("turn_end", []).has("conditions")
		and base.get("combat_end", []).has("conditions"), "hooks: the conditions module is installed by Hooks.install() (%s)" % str(base))
	t.check(base.get("d20", []).has("spells") and base.get("d20", []).has("cover") and base.get("d20", []).has("inspiration") and _only_modules(base),
		"hooks: the rules modules install their providers and only theirs (spells: 0.8.0 T2; cover: T4; inspiration: T5)")
	var seen: Array = []
	Hooks.add("turn_end", "b", func(_gs, _c): seen.append("b"), 10)
	Hooks.add("turn_end", "a", func(_gs, _c): seen.append("a"), 10)
	Hooks.add("turn_end", "z", func(_gs, _c): seen.append("z"), 1)
	Hooks.run("turn_end", GameState, {})
	t.check(seen == ["z", "a", "b"], "hooks: providers run by order, then id (%s)" % str(seen))
	Hooks.add("turn_end", "a", func(_gs, _c): seen.append("A"), 10)   # replaces "a"
	seen.clear()
	Hooks.run("turn_end", GameState, {})
	t.check(seen == ["z", "A", "b"], "hooks: adding an id again replaces it (%s)" % str(seen))
	Hooks.remove("turn_end", "z")
	var mine: Array = Hooks.listing()["turn_end"].filter(func(id): return id in ["a", "b", "z"])
	Hooks.remove("turn_end", "a")
	Hooks.remove("turn_end", "b")
	t.check(mine == ["a", "b"] and Hooks.any("turn_end") == base.has("turn_end") and Hooks.any("short_rest") == base.has("short_rest"), "hooks: remove, listing, any")
	for point in ["d20", "damage_in", "damaged", "attack_hit", "attack_after", "healing", "turn_start", "turn_end", "combat_end", "short_rest",
			"attack_rolled", "long_rest", "check_after"]:
		t.check(Hooks.POINTS.has(point), "hooks: point %s is documented" % point)
	Hooks.clear()


static func _test_plain_rolls_unchanged(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var m: Dictionary = GameState.monsters[CombatTests._creature("goblin", Vector2i(3, 12))]
	var test := Resolve.attack_test(GameState, m, _hero(0), "melee")
	t.check(int(test["mode"]) == 0 and int(test["flat"]) == 0 and int(test["ac_plus"]) == 0 and (test["advantage"] as Array).is_empty(),
		"resolve: with no provider an attack roll has no sources")
	# the same seed gives the same roll as Rules.attack_roll with the same arguments
	var a := Dice.new(99)
	var want := Rules.attack_roll(a, 4, 15)
	GameState.dice = Dice.new(99)
	var got := Resolve.roll_attack(GameState, 4, 15, test)
	t.check(got["natural"] == want["natural"] and got["total"] == want["total"] and got["hit"] == want["hit"] and int(got["ac"]) == 15,
		"resolve: a plain attack roll draws the same dice as Rules.attack_roll")
	t.check(Resolve.mode_of(["x"], []) == 1 and Resolve.mode_of([], ["y"]) == -1 and Resolve.mode_of(["x", "z"], ["y"]) == 0 and Resolve.mode_of([], []) == 0,
		"resolve: Advantage and Disadvantage cancel out, any number of each (SRD 5.2.1)")


# --- d20 Tests ------------------------------------------------------------------------------

static func _test_attack_sources(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	var mid := CombatTests._creature("goblin", Vector2i(3, 12))
	var seen := {}
	Hooks.add("d20", "test_adv", func(_gs, c):
		seen[str(c["test"])] = c.duplicate()
		if c["test"] == "attack" and Resolve.is_hero(_gs, c["roller"]):
			c["advantage"].append("a test blessing"))
	CombatTests._fight(f["id"])
	GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.RIGHT})
	var ev := CombatTests._last("attack")
	var ctx: Dictionary = seen.get("attack", {})
	t.check(ctx.get("roller", {}).get("id") == f["id"] and ctx.get("target", {}).get("id") == mid and ctx.get("attack") == "melee"
		and ctx.get("opportunity") == false and ctx.get("preview") == false, "d20 hook: an attack's context names roller, target, melee (%s)" % str(ctx.keys()))
	t.check(int(ev.get("mode", 0)) == 1 and (ev.get("rolls", []) as Array).size() == 2 and _log_has("with Advantage from a test blessing"),
		"d20 hook: Advantage from a provider rolls two d20s, in the event and the log")
	# a creature's attack: Disadvantage from a provider, with its reason in the event and the log
	Hooks.add("d20", "test_dis", func(_gs, c):
		if c["test"] == "attack" and not Resolve.is_hero(_gs, c["roller"]):
			c["disadvantage"].append("a test fog"))
	GameState.monsters[mid]["has_reaction"] = true
	Resolve.monster_melee(GameState, GameState.monsters[mid], f)
	var mev := CombatTests._last("attack")
	t.check(int(mev.get("mode", 0)) == -1 and "a test fog" in mev.get("reasons", []) and _log_has("with Disadvantage (a test fog)"),
		"d20 hook: a creature's attack with Disadvantage shows its reason")
	# Advantage and Disadvantage from providers cancel out
	Hooks.add("d20", "test_both", func(_gs, c):
		if c["test"] == "attack" and Resolve.is_hero(_gs, c["roller"]):
			c["disadvantage"].append("a test glare"))
	CombatTests._fight(f["id"])
	GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.RIGHT})
	t.check(not CombatTests._last("attack").has("mode"), "d20 hook: Advantage and Disadvantage cancel out: one d20")
	# auto_crit: every hit is a Critical Hit (Paralyzed: hits within 5 ft)
	Hooks.clear()
	Hooks.add("d20", "test_crit", func(_gs, c):
		if c["test"] == "attack":
			c["auto_crit"] = "a test paralysis")
	GameState.monsters[mid]["ac"] = -50
	var hit := _until(40, func():
		CombatTests._fight(f["id"])
		GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.RIGHT}), "attack", func(e): return e.get("hit", false))
	t.check(hit.get("crit", false), "d20 hook: auto_crit makes a hit a Critical Hit")
	Hooks.clear()


static func _test_attack_bonuses_and_ac(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	var mid := CombatTests._creature("goblin", Vector2i(3, 12))
	Hooks.add("d20", "test_bonus", func(_gs, c):
		if c["test"] == "attack":
			c["bonuses"].append({"amount": 5, "why": "a test charm"})
			c["bonuses"].append({"dice": "1d4", "why": "a test hymn"})
			c["ac_bonus"].append({"amount": 3, "why": "a test shield"}))
	CombatTests._fight(f["id"])
	GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.RIGHT})
	var ev := CombatTests._last("attack")
	var extra := int(ev["total"]) - int(ev["natural"]) - int(ev["bonus"])
	t.check(int(ev["bonus"]) == int(f["attack_bonus"]) + 5 and extra >= 1 and extra <= 4, "d20 hook: a fixed bonus adds to the bonus, a die to the total (%d)" % extra)
	t.check(int(ev["ac"]) == int(GameState.monsters[mid]["ac"]) + 3, "d20 hook: an AC bonus raises the AC rolled against")
	t.check("+5 a test charm" in str(ev["why"]) and "+1d4 a test hymn" in str(ev["why"]), "d20 hook: the dice roller's why line names each bonus (%s)" % ev["why"])
	var o := Odds.melee(f, mid)
	t.check(int(o["bonus"]) == int(f["attack_bonus"]) + 5 and int(o["ac"]) == int(GameState.monsters[mid]["ac"]) + 3,
		"odds: the hover's bonus and AC come from the same pipeline")
	Hooks.clear()


static func _test_odds_and_ranged_check_follow(t: Node) -> void:
	CombatTests._arena(["rogue"])
	var r := _hero(0)
	var mid := CombatTests._creature("goblin", Vector2i(10, 12))
	CombatTests._fight(r["id"])
	var before := GameState.ranged_check(r, mid)
	t.check(int(before["mode"]) == 0 and (before["reasons"] as Array).is_empty(), "ranged_check: a clear shot has no sources")
	var previews: Array = []
	Hooks.add("d20", "test_dim", func(_gs, c):
		if c["test"] == "attack":
			previews.append(c["preview"])
			c["disadvantage"].append("a test haze"))
	var chk := GameState.ranged_check(r, mid)
	t.check(int(chk["mode"]) == -1 and chk["reasons"] == ["a test haze"] and previews == [true], "ranged_check: the d20 hook's Disadvantage, asked as a preview")
	var o := Odds.ranged(r, mid)
	t.check(int(o["mode"]) == -1 and "a test haze" in o["disadvantage"] and "Disadvantage: a test haze" in Odds.line(o), "odds: the hover shows the hook's Disadvantage")
	Hooks.clear()


static func _test_saves(t: Node) -> void:
	CombatTests._arena(["cleric", "fighter"])
	var c := _hero(0)
	var f := _hero(1)
	var mid := CombatTests._creature("zombie", Vector2i(6, 12))
	var m: Dictionary = GameState.monsters[mid]
	# save modifiers: a hero's ability, plus proficiency; a creature's stat block save, or its score
	var dex := Rules.ability_modifier(int(f["abilities"]["dex"]))
	t.check(Resolve.save_modifier(GameState, f, "dex") == dex, "saves: a hero adds the ability modifier")
	f["save_proficiencies"] = ["dex"]
	t.check(Resolve.save_modifier(GameState, f, "dex") == dex + Rules.proficiency_bonus(int(f["level"])), "saves: plus the Proficiency Bonus when proficient")
	f.erase("save_proficiencies")
	# a creature: the Save column of its stat block (monsters.json defenses): the Zombie's Wis save is +0 though its Wis is 6 (-2)
	t.check(Resolve.save_modifier(GameState, m, "dex") == -2 and Resolve.save_modifier(GameState, m, "con") == 3 and Resolve.save_modifier(GameState, m, "wis") == 0,
		"saves: a creature adds its stat block's save (Zombie: Dex -2, Con +3, Wis +0)")
	var bare := {"id": "x", "dex": 14}
	t.check(Resolve.save_modifier(GameState, bare, "dex") == 2 and Resolve.save_modifier(GameState, bare, "con") == 0,
		"saves: a creature of no known kind adds its Dexterity, +0 where no score is stored")
	m["saves"] = {"con": 5}
	t.check(Resolve.save_modifier(GameState, m, "con") == 5, "saves: a creature's stat block save wins")
	m.erase("saves")
	# the d20 hook sees saves; auto_fail rolls nothing and fails
	var seen: Array = []
	Hooks.add("d20", "test_save", func(_gs, ctx):
		if ctx["test"] == "save":
			seen.append([ctx["roller"]["id"], ctx["ability"], ctx["dc"], ctx["with"]])
			ctx["auto_fail"] = "a test stillness")
	var rng_before: int = GameState.dice.rng.state
	var r := Resolve.saving_throw(GameState, m, "dex", 13, {"source": c, "with": "sacred_flame"})
	t.check(not r["success"] and int(r["natural"]) == 0 and GameState.dice.rng.state == rng_before and seen == [[mid, "dex", 13, "sacred_flame"]],
		"saves: auto_fail fails without a roll; the hook sees roller, ability, DC and what forces it")
	CombatTests._fight(c["id"])
	GameState.handle_intent(1, {"type": "ranged", "actor": c["id"], "target": mid})
	var ev := CombatTests._last("save")
	t.check(not ev["success"] and ev.get("auto_fail", "") == "a test stillness" and _log_has("(automatic failure: a test stillness)"),
		"saves: Sacred Flame against an automatic failure, in the event and the log")
	Hooks.clear()
	# Advantage on a save rolls two d20s
	Hooks.add("d20", "test_save_adv", func(_gs, ctx):
		if ctx["test"] == "save":
			ctx["advantage"].append("a test ward"))
	var ra := Resolve.saving_throw(GameState, f, "con", 10)
	t.check(int(ra["mode"]) == 1 and (ra["rolls"] as Array).size() == 2 and Resolve.save_words(ra) == " with Advantage (a test ward)", "saves: Advantage from a provider")
	Hooks.clear()


static func _test_checks_and_initiative(t: Node) -> void:
	CombatTests._arena(["rogue", "fighter"])
	var r := _hero(0)
	var seen: Array = []
	Hooks.add("d20", "test_check", func(_gs, ctx):
		seen.append(str(ctx["test"]))
		if ctx["test"] in ["check", "initiative"]:
			ctx["disadvantage"].append("a test poison"))
	var res := Resolve.ability_check(GameState, r, "dex", "sleight_of_hand", 5, 15, 1, "Thieves' Tools")
	t.check(int(res["mode"]) == 0 and res["advantage"] == ["Thieves' Tools"] and res["disadvantage"] == ["a test poison"],
		"checks: the situation's Advantage and a provider's Disadvantage cancel out")
	var res2 := Resolve.ability_check(GameState, r, "wis", "perception", 2, 10)
	t.check(int(res2["mode"]) == -1 and (res2["rolls"] as Array).size() == 2, "checks: a provider's Disadvantage alone: two d20s")
	var init := Resolve.initiative(GameState, str(r["id"]))
	t.check(init.size() == 2 and int(init[1]) == int(r["abilities"]["dex"]) and "initiative" in seen, "initiative: through the d20 hook (Surprise can give Disadvantage)")
	Hooks.clear()
	# a death save with a bonus: the hook sees test death_save
	var f := _hero(1)
	f["hp"] = 0
	f["death_successes"] = 0
	f["death_failures"] = 0
	Hooks.add("d20", "test_death", func(_gs, ctx):
		if ctx["test"] == "death_save":
			ctx["bonuses"].append({"amount": 30, "why": "a test prayer"}))
	var ok := true
	for i in 30:
		f["hp"] = 0
		f["death_successes"] = 0
		f["death_failures"] = 0
		f["stable"] = false
		Resolve.death_save(GameState, f)
		var ev := CombatTests._last("death_save")
		if int(ev["natural"]) != 1 and int(ev["natural"]) != 20 and not ev["success"]:
			ok = false
	t.check(ok, "death saves: a provider's +30 makes every roll but a natural 1 a success")
	Hooks.clear()


# --- damage -----------------------------------------------------------------------------------

static func _test_damage_types(t: Node) -> void:
	CombatTests._arena(["wizard"])
	var w := _hero(0)
	var mid := CombatTests._creature("skeleton", Vector2i(8, 12))
	var m: Dictionary = GameState.monsters[mid]
	t.check(Resolve.adjust_damage(GameState, m, 9, "fire")["amount"] == 9, "damage types: no resistance, the full damage")
	m["resistances"] = ["fire"]
	var d := Resolve.adjust_damage(GameState, m, 9, "fire")
	t.check(int(d["amount"]) == 4 and d["adjust"] == "resisted" and int(d["raw"]) == 9, "damage types: Resistance halves, rounding down")
	t.check(int(Resolve.adjust_damage(GameState, m, 9, "cold")["amount"]) == 9, "damage types: only the resisted type")
	m["vulnerabilities"] = ["fire"]
	t.check(int(Resolve.adjust_damage(GameState, m, 9, "fire")["amount"]) == 8, "damage types: Resistance first, then Vulnerability doubles (SRD 5.2.1)")
	m.erase("resistances")
	t.check(int(Resolve.adjust_damage(GameState, m, 9, "fire")["amount"]) == 18 and Resolve.adjust_damage(GameState, m, 9, "fire")["adjust"] == "vulnerable",
		"damage types: Vulnerability doubles")
	m["immunities"] = ["fire"]
	t.check(int(Resolve.adjust_damage(GameState, m, 9, "fire")["amount"]) == 0 and Resolve.adjust_damage(GameState, m, 9, "fire")["adjust"] == "immune",
		"damage types: Immunity, none")
	m.erase("immunities")
	m.erase("vulnerabilities")
	# a Fire Bolt at a creature that resists fire: halved, in the event and the log
	m["resistances"] = ["fire"]
	m["ac"] = -50
	var hp_before := int(m["hp"])
	var ev := _until(40, func():
		CombatTests._fight(w["id"])
		GameState.handle_intent(1, {"type": "ranged", "actor": w["id"], "target": mid}), "ranged_attack", func(e): return e.get("hit", false))
	t.check(ev.get("adjust", "") == "resisted" and _log_has("(resisted)") and hp_before - int(GameState.monsters[mid]["hp"]) >= int(ev["damage"]),
		"damage types: a Fire Bolt is resisted, in the event and the log")
	# a hero resists a trap's poison
	var trap := GameData.trap("poisoned_darts")   # no save-for-half: the darts always roll damage
	w["resistances"] = ["poison"]
	w["hp"] = 1000
	w["max_hp"] = 1000
	var resisted := false
	for i in 20:
		Resolve.spring_trap(GameState, w, FAR + Vector2i(5, 5), "poisoned_darts", trap, trap.at_level(1), "")
		var tev := CombatTests._last("trap_triggered")
		if int(tev["damage"]) > 0 and tev.get("adjust", "") == "resisted" and _log_has("poison damage (resisted)"):
			resisted = true
	t.check(resisted, "damage types: a trap's poison meets a hero's Resistance, in the event and the log")
	w.erase("resistances")


static func _test_damage_hooks(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	var mid := CombatTests._creature("goblin", Vector2i(3, 12))
	var m: Dictionary = GameState.monsters[mid]
	Hooks.add("damage_in", "test_ward", func(_gs, c):
		if c["target"] == f:
			c["amount"] = int(c["amount"]) - 100
			c["adjust"] = "warded")
	var d := Resolve.adjust_damage(GameState, f, 7, "slashing", m)
	t.check(int(d["amount"]) == 0 and d["adjust"] == "warded", "damage_in hook: a provider lowers damage (never below 0)")
	Hooks.clear()
	# damaged: runs after the HP loss and before a hero drops; it can keep them up
	var seen: Array = []
	Hooks.add("damaged", "test_endure", func(_gs, c):
		seen.append([c["target"]["id"], c["amount"], c["type"], c["hero"], c["was_up"], int(c["target"]["hp"])])
		if c["hero"] and int(c["target"]["hp"]) == 0:
			c["target"]["hp"] = 1)
	f["hp"] = 5
	var seq0: int = GameState.event_seq
	Resolve.take_damage(GameState, f, 9, "slashing", m)
	t.check(int(f["hp"]) == 1 and CombatTests._count("hero_down", seq0) == 0 and seen == [[f["id"], 9, "slashing", true, true, 0]],
		"damaged hook: sees the hero at 0 HP before the drop and can keep them up")
	Hooks.clear()
	Resolve.take_damage(GameState, f, 9, "slashing", m)
	t.check(int(f["hp"]) == 0 and CombatTests._count("hero_down", seq0) == 1, "take_damage: without a provider the hero drops")
	# a creature at 0 HP: the hook runs before it falls (Undead Fortitude)
	Hooks.add("damaged", "test_fortitude", func(_gs, c):
		if not c["hero"] and int(c["target"]["hp"]) <= 0:
			c["target"]["hp"] = 1)
	CombatTests._arena(["fighter"])
	f = _hero(0)
	mid = CombatTests._creature("zombie", Vector2i(3, 12), true, 1)
	GameState.monsters[mid]["ac"] = -50
	var ev := _until(40, func():
		CombatTests._fight(f["id"])
		GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.RIGHT}), "attack", func(e): return e.get("hit", false))
	t.check(not ev.is_empty() and GameState.monsters.has(mid) and int(GameState.monsters[mid]["hp"]) == 1, "damaged hook: a creature can refuse to fall")
	Hooks.clear()


static func _test_attack_hit_and_after(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	var mid := CombatTests._creature("goblin", Vector2i(3, 12))
	GameState.monsters[mid]["ac"] = -50
	var after: Array = []
	Hooks.add("attack_hit", "test_fury", func(_gs, c):
		if Resolve.is_hero(_gs, c["attacker"]):
			c["extra"].append({"dice": "1d4", "amount": 2, "type": "fire", "why": "a test flame"}))
	Hooks.add("attack_after", "test_after", func(_gs, c):
		after.append([c["attacker"]["id"], c["target"]["id"], c["attack"], c["hit"], c["damage"], int(_gs.monsters[mid]["hp"]) if _gs.monsters.has(mid) else -1]))
	var hp := int(GameState.monsters[mid]["hp"])
	var ev := _until(40, func():
		CombatTests._fight(f["id"])
		GameState.handle_intent(1, {"type": "move", "actor": f["id"], "dir": Vector2i.RIGHT}), "attack", func(e): return e.get("hit", false))
	var last: Array = after[-1] if not after.is_empty() else []
	var re := RegEx.create_from_string("including (\\d+) from a test flame")
	var found := re.search(str(GameState.log_entries[-1]["text"]) if not GameState.log_entries.is_empty() else "")
	var extra_dmg := found.get_string(1).to_int() if found != null else -1
	t.check(not ev.is_empty() and extra_dmg >= 3 and extra_dmg <= (10 if ev["crit"] else 6),
		"attack_hit hook: extra damage (1d4 + 2) is rolled, its dice doubled on a crit, and named in the log (%d)" % extra_dmg)
	t.check(last.size() == 6 and last[0] == f["id"] and last[1] == mid and last[2] == "melee" and last[3] == true and int(last[4]) == int(ev["damage"])
		and int(last[5]) == hp - int(ev["damage"]), "attack_after hook: runs once the damage is applied (%s)" % str(last))
	Hooks.clear()


# --- healing ----------------------------------------------------------------------------------

static func _test_healing(t: Node) -> void:
	CombatTests._arena(["fighter", "cleric"])
	var f := _hero(0)
	f["hp"] = 1
	var seen: Array = []
	Hooks.add("healing", "test_life", func(_gs, c):
		seen.append([c["target"]["id"], c["by"], c["item_id"], c["rolled"]])
		c["amount"] = int(c["amount"]) + 2)
	var gained := Resolve.heal(GameState, f, 5, str(f["id"]), "Test", "test")
	var ev := CombatTests._last("healed")
	t.check(gained == 7 and int(f["hp"]) == 8 and int(ev["amount"]) == 7 and int(ev["rolled"]) == 5 and seen == [[f["id"], f["id"], "test", 5]],
		"healing hook: a provider adds to HP regained; the event keeps the dice's roll")
	f["hp"] = 0
	f["death_failures"] = 2
	Resolve.heal(GameState, f, 0, str(f["id"]), "Test", "test")
	t.check(int(f["hp"]) == 2 and int(f["death_failures"]) == 0, "healing: a hero at 0 HP is back on their feet, death saves reset")
	Hooks.clear()
	f["hp"] = int(f["max_hp"]) - 1
	t.check(Resolve.heal(GameState, f, 10, str(f["id"]), "Test", "test", {"dice": 2}) == 1 and CombatTests._last("healed")["dice"] == 2,
		"healing: up to the HP maximum; extra keys go into the event")


# --- turns ------------------------------------------------------------------------------------

static func _test_turn_hooks(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var a := _hero(0)
	var b := _hero(1)
	var mid := CombatTests._creature("goblin", Vector2i(30, 3))   # far: it can't reach anyone this round
	var order: Array = []
	Hooks.add("turn_start", "test_log", func(_gs, c): order.append(["start", c["actor"], c["hero"]]))
	Hooks.add("turn_end", "test_log", func(_gs, c): order.append(["end", c["actor"], c["hero"]]))
	CombatTests._fight(a["id"])
	GameState.handle_intent(1, {"type": "end_turn", "actor": a["id"]})
	t.check(order == [["end", a["id"], true], ["start", b["id"], true]], "turn hooks: a hero's turn ends, the next hero's starts (%s)" % str(order))
	order.clear()
	GameState.handle_intent(1, {"type": "end_turn", "actor": b["id"]})
	t.check(order == [["end", b["id"], true], ["start", mid, false], ["end", mid, false], ["start", a["id"], true]],
		"turn hooks: a creature's turn starts and ends around its move (%s)" % str(order))
	# skip: a creature that can't act passes; a hero that can't act passes too
	Hooks.add("turn_start", "test_hold", func(_gs, c):
		if c["actor"] == mid or c["actor"] == b["id"]:
			c["skip"] = "held")
	order.clear()
	var seq0: int = GameState.event_seq
	var at: Vector2i = GameState.monsters[mid]["pos"]
	GameState.handle_intent(1, {"type": "end_turn", "actor": a["id"]})
	t.check(GameState.current_actor() == a["id"] and order.has(["end", b["id"], true]) and order.has(["end", mid, false])
		and GameState.monsters[mid]["pos"] == at and CombatTests._count("turn_start", seq0) == 1,
		"turn hooks: skip passes a hero's and a creature's turn, which still end (%s)" % str(order))
	# a hero's turn start comes after the reset of its resources: a provider can take its movement
	Hooks.clear()
	Hooks.add("turn_start", "test_slow", func(_gs, c):
		if c["hero"]:
			c["creature"]["moves_left"] = 0)
	GameState.handle_intent(1, {"type": "end_turn", "actor": a["id"]})
	t.check(GameState.current_actor() == b["id"] and int(b["moves_left"]) == 0 and _log_has("(move 0,"), "turn hooks: Speed 0 at the start of a turn holds (and the log says so)")
	Hooks.clear()


static func _test_rest_and_combat_end(t: Node) -> void:
	CombatTests._arena(["fighter", "wizard"])
	var mid := CombatTests._creature("goblin", Vector2i(30, 3), true, 1)
	var ends: Array = []
	Hooks.add("combat_end", "test_end", func(_gs, c): ends.append(c["round"]))
	CombatTests._fight(_hero(0)["id"])
	GameState._remove_monster(mid)
	GameState._check_combat_over()
	t.check(ends.size() == 1 and GameState.mode == "explore", "combat_end hook: once when the fight is over")
	Hooks.clear()
	var rested: Array = []
	Hooks.add("short_rest", "test_recover", func(_gs, c):
		rested.append(c["hero"]["id"])
		c["told"].append("%s studies" % c["hero"]["name"]))
	_hero(1)["hp"] = 1
	GameState.handle_intent(1, {"type": "rest", "actor": _hero(0)["id"]})
	t.check(rested == [_hero(0)["id"], _hero(1)["id"]], "short_rest hook: each standing hero, in party order (%s)" % str(rested))
	Hooks.clear()
