class_name Resolve
extends RefCounted
## How the rules resolve (SRD 5.2.1): d20 Tests (attack rolls, saving throws, ability
## checks, Initiative, death saves) through one modifier pipeline, attacks, damage with a
## type, healing, and the start and end of turns, with the extension points of Hooks
## (scripts/core/hooks.gd). docs/ARCHITECTURE.md, "Resolution and hooks", has the API and how
## to add a condition, a creature trait or a damage type.
##
## Only GameState changes game state: every function here that changes it is called by
## GameState (or by a hook provider that GameState's resolution called) and receives it as
## `gs`; the pure ones (attack_test, save_test, check_test, adjust_damage, save_modifier) only
## read and return what the caller applies. All randomness goes through gs.dice, in a fixed
## order: the d20 (and a Halfling Luck reroll), then the bonus dice in list order; damage
## dice, then Sneak Attack, then each extra damage in list order.


# --- d20 Tests: the modifier pipeline ---------------------------------------------------------

## SRD 5.2.1 (Rules Glossary, Advantage and Disadvantage): any number of sources of each give
## one roll; with both, they cancel out. 1 Advantage, -1 Disadvantage, 0 neither or both.
static func mode_of(advantage: Array, disadvantage: Array) -> int:
	if not advantage.is_empty() and not disadvantage.is_empty():
		return 0
	return 1 if not advantage.is_empty() else (-1 if not disadvantage.is_empty() else 0)


## Read-only empty lists for a test's bonuses when no provider added any (most rolls), so
## the common roll builds no extra arrays. A provider never sees them: tests are given fresh
## lists before the "d20" hook runs.
const _NONE: Array = []
const _NO_ONE: Dictionary = {}   # no source, no extra arguments (read-only)
const _OPPORTUNITY := {"opportunity": true}


## The finished test of an attack roll that nothing changes, shared and read-only (it has
## no roller or target: with no "d20" provider nobody reads them).
const _PLAIN_ATTACK := {"test": "attack", "advantage": [], "disadvantage": [], "bonuses": [], "ac_bonus": [], "auto_fail": "",
	"auto_crit": "", "mode": 0, "flat": 0, "bonus_dice": [], "ac_plus": 0}


## Finishes a d20 Test's context: the "d20" hook adds its sources, then the totals.
## In: test (attack | save | check | initiative | death_save), roller, and what the test
## kind uses (target, attack, opportunity, from, ability, skill, dc, preview), plus any
## built-in sources already in advantage / disadvantage. Out, besides: mode (mode_of()),
## flat (the bonuses' fixed amounts), bonus_dice (their dice, rolled after the d20),
## ac_plus (the ac_bonus sum), auto_fail, auto_crit ("" or a reason).
## providers: the "d20" providers for this test when the caller already asked
## (Hooks.d20_providers()); null to ask here.
static func d20_test(gs: Node, test: Dictionary, providers: Variant = null) -> Dictionary:
	if not test.has("advantage"):
		test["advantage"] = []
	if not test.has("disadvantage"):
		test["disadvantage"] = []
	var ps: Array = providers if providers != null else \
		Hooks.d20_providers(str(test["test"]), test.get("roller", _NO_ONE), test.get("target", _NO_ONE), str(test.get("attack", "")), test)
	if ps.is_empty():
		test["bonuses"] = _NONE
		test["ac_bonus"] = _NONE
		test["auto_fail"] = ""
		test["auto_crit"] = ""
		test["mode"] = mode_of(test["advantage"], test["disadvantage"])
		test["flat"] = 0
		test["bonus_dice"] = _NONE
		test["ac_plus"] = 0
		return test
	test["bonuses"] = []
	test["ac_bonus"] = []
	test["auto_fail"] = ""
	test["auto_crit"] = ""
	Hooks.run_these(ps, gs, test)
	test["mode"] = mode_of(test["advantage"], test["disadvantage"])
	var flat := 0
	var bonus_dice: Array = []
	for b in test["bonuses"]:
		flat += int(b.get("amount", 0))
		if str(b.get("dice", "")) != "":
			bonus_dice.append(str(b["dice"]))
	test["flat"] = flat
	test["bonus_dice"] = bonus_dice
	var ac_plus := 0
	for b in test["ac_bonus"]:
		ac_plus += int(b.get("amount", 0))
	test["ac_plus"] = ac_plus
	test["auto_fail"] = str(test["auto_fail"])
	test["auto_crit"] = str(test["auto_crit"])
	return test


## The sources of an attack roll by `attacker` at `target` (pure). attack: "melee", "ranged"
## (a weapon) or "spell" (a spell attack). extra: opportunity, from (where the attacker
## stands), disadvantage / advantage (situational reasons the caller found: beyond normal
## range, a foe within 5 ft), preview, ignore_steady_aim. Built in: Steady Aim (SRD 5.2.1
## Rogue level 3: Advantage on the next attack roll this turn, taken in a fight; not on an
## opportunity attack, which is made on another creature's turn).
static func attack_test(gs: Node, attacker: Dictionary, target: Dictionary, attack: String, extra: Dictionary = _NO_ONE) -> Dictionary:
	var adv: Array = []
	var dis: Array = []
	var opportunity := false
	var from: Vector2i = attacker["pos"]
	var preview := false
	var aim := true
	if not extra.is_empty():
		opportunity = bool(extra.get("opportunity", false))
		from = extra.get("from", from)
		preview = bool(extra.get("preview", false))
		aim = not extra.get("ignore_steady_aim", false)
		if extra.has("advantage"):
			adv.append_array(extra["advantage"])
		if extra.has("disadvantage"):
			dis.append_array(extra["disadvantage"])
	if aim and not opportunity and attacker.get("steady_aim", false) and gs.mode == "combat":
		adv.append("Steady Aim")
	var ps := Hooks.d20_providers("attack", attacker, target, attack, extra)
	if adv.is_empty() and dis.is_empty() and ps.is_empty() and not Hooks.wants("attack_rolled", "attack", attacker, target, attack, extra):
		return _PLAIN_ATTACK   # nothing changes the roll (most creature attacks): no new dictionary
	var test := {"test": "attack", "roller": attacker, "target": target, "attack": attack, "opportunity": opportunity,
		"from": from, "preview": preview, "advantage": adv, "disadvantage": dis}
	if extra.get("ignores_cover", false):
		test["ignores_cover"] = true   # Cover (scripts/core/cover.gd) gives no bonus
	return d20_test(gs, test, ps)


## The sources of a saving throw by `creature` (pure). extra: source (the creature or trap
## that forces it), with (the spell, trap or feature id), against (the condition the save
## avoids or ends, "" for none: Dwarven Resilience and Brave read it), preview, origin
## (Vector2i: the effect's point of origin, so Cover can give its bonus to Dexterity saves;
## none without), ignores_cover (Sacred Flame).
static func save_test(gs: Node, creature: Dictionary, ability: String, dc: int, extra: Dictionary = {}) -> Dictionary:
	var test := {"test": "save", "roller": creature, "target": {}, "ability": ability, "dc": dc,
		"source": extra.get("source", {}), "with": str(extra.get("with", "")), "against": str(extra.get("against", "")),
		"preview": bool(extra.get("preview", false))}
	if extra.has("origin"):
		test["origin"] = extra["origin"]
	if extra.get("ignores_cover", false):
		test["ignores_cover"] = true
	return d20_test(gs, test)


## The sources of an ability check (pure). base_mode: what the situation already gives (a
## GM's roll mode, Thieves' Tools' Advantage, a hinted room), with base_why as its reason.
static func check_test(gs: Node, creature: Dictionary, ability: String, skill: String, dc: int, base_mode: int = 0, base_why: String = "") -> Dictionary:
	var test := {"test": "check", "roller": creature, "target": {}, "ability": ability, "skill": skill, "dc": dc, "preview": false,
		"advantage": [base_why] if base_mode > 0 else [], "disadvantage": [base_why] if base_mode < 0 else []}
	return d20_test(gs, test)


## An attack roll with a finished attack_test: Rules.attack_roll() with the test's mode and
## fixed bonuses against AC + ac_plus, then its bonus dice (added to the total; a natural 20
## still always hits and a natural 1 always misses); auto_crit makes a hit a Critical Hit.
## Returns Rules.attack_roll()'s keys plus ac (the AC rolled against) and mode.
static func roll_attack(gs: Node, bonus: int, armor_class: int, test: Dictionary, lucky: bool = false, crit_on: int = 20) -> Dictionary:
	if is_same(test, _PLAIN_ATTACK):
		var plain := Rules.attack_roll(gs.dice, bonus, armor_class, 0, lucky, crit_on)
		plain["ac"] = armor_class
		plain["mode"] = 0
		return plain
	var ac := armor_class + int(test["ac_plus"])
	var r := Rules.attack_roll(gs.dice, bonus + int(test["flat"]), ac, int(test["mode"]), lucky, crit_on)
	var bonus_dice: Array = test["bonus_dice"]
	var add := 0
	if not bonus_dice.is_empty():
		for expr in bonus_dice:
			add += int(gs.dice.roll(str(expr))["total"])
		r["total"] = int(r["total"]) + add
		r["hit"] = bool(r["crit"]) or (int(r["natural"]) != 1 and int(r["total"]) >= ac)
	if not r["hit"] and _wants_reroll(test):
		var rr := reroll_d20(gs, r["rolls"], int(test["mode"]))
		r["rolls"] = rr[2]
		r["natural"] = rr[1]
		r["total"] = int(rr[1]) + bonus + int(test["flat"]) + add
		r["crit"] = int(rr[1]) >= clampi(crit_on, 2, 20)
		r["hit"] = bool(r["crit"]) or (int(rr[1]) != 1 and int(r["total"]) >= ac)
		r["inspired"] = true
		_rerolled(gs, test, int(rr[0]), int(rr[1]), bool(r["hit"]))
	if r["hit"] and not r["crit"] and Hooks.any("attack_rolled") and not bool(test.get("preview", false)):
		ac = attack_rolled(gs, test, r, ac)
	if test["auto_crit"] != "" and r["hit"]:
		r["crit"] = true
	if r["crit"] and str(test.get("no_crit", "")) != "":
		r["crit"] = false   # 0.11.0 T2: Adamantine Armor (a "d20" provider sets no_crit): a Critical Hit is a normal hit
		r["no_crit"] = str(test["no_crit"])
	r["ac"] = ac
	r["mode"] = int(test["mode"])
	return r


## The "attack_rolled" hook (a Reaction to a hit, like Shield), run only for a hit that is not a
## Critical Hit (nothing else can turn into a miss): providers may raise the AC for
## this attack; the hit is decided again (a Critical Hit or a natural 20 still hits). Returns the AC.
static func attack_rolled(gs: Node, test: Dictionary, r: Dictionary, ac: int) -> int:
	var ctx := {"attacker": test.get("roller", {}), "target": test.get("target", {}), "attack": str(test.get("attack", "")),
		"hit": r["hit"], "crit": r["crit"], "natural": r["natural"], "total": r["total"], "ac": ac, "ac_bonus": []}
	Hooks.run("attack_rolled", gs, ctx)
	var plus := 0
	for b in ctx["ac_bonus"]:
		plus += int(b.get("amount", 0))
	if plus != 0:
		ac += plus
		r["hit"] = bool(r["crit"]) or (int(r["natural"]) != 1 and int(r["total"]) >= ac)
	return ac


## Rolls a d20 Test that isn't an attack (a save or a check) with a finished test:
## Rules.ability_check()'s keys plus mode, advantage, disadvantage and auto_fail. With
## auto_fail nothing is rolled: natural 0, total 0, a failure.
static func roll_test(gs: Node, modifier: int, dc: int, test: Dictionary, lucky: bool = false) -> Dictionary:
	var mod := modifier + int(test["flat"])
	var r: Dictionary
	if str(test["auto_fail"]) != "":
		r = {"natural": 0, "rolls": [], "modifier": mod, "total": 0, "dc": dc, "success": false, "rerolled": false}
	else:
		r = Rules.ability_check(gs.dice, mod, dc, int(test["mode"]), lucky)
		var add := 0
		if not (test["bonus_dice"] as Array).is_empty():
			for expr in test["bonus_dice"]:
				add += int(gs.dice.roll(str(expr))["total"])
			r["total"] = int(r["total"]) + add
			r["success"] = int(r["total"]) >= dc
		if not r["success"] and _wants_reroll(test):
			var rr := reroll_d20(gs, r["rolls"], int(test["mode"]))
			r["rolls"] = rr[2]
			r["natural"] = rr[1]
			r["total"] = int(rr[1]) + mod + add
			r["success"] = int(r["total"]) >= dc
			r["inspired"] = true
			_rerolled(gs, test, int(rr[0]), int(rr[1]), bool(r["success"]))
	r["mode"] = int(test["mode"])
	r["advantage"] = test["advantage"]
	r["disadvantage"] = test["disadvantage"]
	r["auto_fail"] = test["auto_fail"]
	return r


## Whether a finished test asks for a reroll of a failure (a "d20" provider set `reroll`:
## Heroic Inspiration). Never in a preview: previews roll nothing.
static func _wants_reroll(test: Dictionary) -> bool:
	return str(test.get("reroll", "")) != "" and not test.get("preview", false)


## Rolls the lowest of a d20 Test's dice again (with Advantage the one worth rerolling, with
## Disadvantage the one that counts; SRD 5.2.1: only one of the two is rerolled), one gs.dice
## draw after every other die of the roll. Returns [the natural before, the natural now, rolls].
static func reroll_d20(gs: Node, rolls: Array, mode: int) -> Array:
	var after := rolls.duplicate()
	var low := 0
	for i in after.size():
		if int(after[i]) < int(after[low]):
			low = i
	var before := Dice._keep(rolls, mode)
	after[low] = gs.dice.roll_die(20)
	return [before, Dice._keep(after, mode), after]


## The "d20_rerolled" point, after a reroll was used.
static func _rerolled(gs: Node, test: Dictionary, before: int, natural: int, success: bool) -> void:
	if Hooks.any("d20_rerolled"):
		Hooks.run("d20_rerolled", gs, {"test": test, "why": str(test.get("reroll", "")), "before": before, "natural": natural, "success": success})


## A saving throw: d20 + save_modifier() (+ the hook's bonuses) against dc. Heroes roll with
## Halfling Luck. extra: as save_test(). Returns roll_test()'s keys.
static func saving_throw(gs: Node, creature: Dictionary, ability: String, dc: int, extra: Dictionary = {}) -> Dictionary:
	var test := save_test(gs, creature, ability, dc, extra)
	var hero := is_hero(gs, creature)
	return roll_test(gs, save_modifier(gs, creature, ability), dc, test, hero and Character.is_lucky(creature))


## An ability check by a hero: d20 + modifier (the caller's: skill, tools) against dc, the
## mode from base_mode and the hook. Returns roll_test()'s keys.
static func ability_check(gs: Node, hero: Dictionary, ability: String, skill: String, modifier: int, dc: int, base_mode: int = 0, base_why: String = "") -> Dictionary:
	var test := check_test(gs, hero, ability, skill, dc, base_mode, base_why)
	var r := roll_test(gs, modifier, dc, test, Character.is_lucky(hero))
	if Hooks.any("check_after"):
		Hooks.run("check_after", gs, {"roller": hero, "ability": ability, "skill": skill, "test": test, "result": r})
	return r


## What a creature adds to a saving throw (pure). A hero: the ability modifier, plus the
## Proficiency Bonus when proficient (save_proficiency()). A creature: its stat block's save
## (`saves`: {ability: bonus}, its own or its kind's from monsters.json `defenses`) if listed,
## else the modifier of the score it has (only `dex` is stored), else +0.
static func save_modifier(gs: Node, creature: Dictionary, ability: String) -> int:
	if is_hero(gs, creature):
		return Rules.ability_modifier(int(creature["abilities"][ability])) + save_proficiency(gs, creature, ability)
	var saves = defense(creature, "saves")
	if typeof(saves) == TYPE_DICTIONARY and saves.has(ability):
		return int(saves[ability])
	if creature.has(ability):
		return Rules.ability_modifier(int(creature[ability]))
	return 0


## The Proficiency Bonus for a hero's save with this ability, or 0: the hero's
## `save_proficiencies` (ability ids; SRD 5.2.1 class tables, filled from heroes.json).
static func save_proficiency(_gs: Node, hero: Dictionary, ability: String) -> int:
	if ability in hero.get("save_proficiencies", _NONE):
		return Rules.proficiency_bonus(int(hero.get("level", 1)))
	return 0


## Initiative for actor `id`: [d20 + bonus, Dexterity score] (GameState sorts by these).
## Heroes add Character.initiative_bonus(); Remarkable Athlete (Champion, Fighter level 3)
## gives Advantage. The "d20" hook sees test "initiative" (Surprise: Disadvantage).
static func initiative(gs: Node, id: String) -> Array:
	if gs.players.has(id):
		var h: Dictionary = gs.players[id]
		var t := d20_test(gs, {"test": "initiative", "roller": h, "target": {}, "preview": false,
			"advantage": ["Remarkable Athlete"] if Character.has_feature(h, "remarkable_athlete") else []})
		return [int(gs.dice.d20(int(t["mode"]))["natural"]) + Character.initiative_bonus(h) + int(t["flat"]), int(h["abilities"]["dex"])]
	var m: Dictionary = gs.monsters[id]
	var dex := int(m["dex"])
	var mt := d20_test(gs, {"test": "initiative", "roller": m, "target": {}, "preview": false})
	return [int(gs.dice.d20(int(mt["mode"]))["natural"]) + Rules.ability_modifier(dex) + int(mt["flat"]), dex]


## Is `creature` one of the heroes (players) rather than a monster?
static func is_hero(gs: Node, creature: Dictionary) -> bool:
	return gs.players.has(creature.get("id", ""))


## A bonus "why" line with the hook's bonuses added: "+3 Str, +2 prof, +1d4 Bless".
static func why_with(base: String, test: Dictionary) -> String:
	if (test["bonuses"] as Array).is_empty():
		return base
	var parts := PackedStringArray([base] if base != "" else [])
	for b in test["bonuses"]:
		var amount := int(b.get("amount", 0))
		var d := str(b.get("dice", ""))
		var num := ("+" + d) if d != "" else "%+d" % amount
		if d != "" and amount != 0:
			num += "%+d" % amount
		parts.append("%s %s" % [num, str(b.get("why", ""))])
	return ", ".join(parts)


## " with Advantage (Steady Aim)", " with Disadvantage (beyond 80 ft)" or "" for a roll's log line.
static func mode_words(test: Dictionary) -> String:
	if int(test["mode"]) > 0:
		return " with Advantage (%s)" % ", ".join(test["advantage"])
	if int(test["mode"]) < 0:
		return " with Disadvantage (%s)" % ", ".join(test["disadvantage"])
	return ""


# --- damage -----------------------------------------------------------------------------------

## A creature's saves or defenses (pure): `what` is "saves", "damage_type", "resistances",
## "vulnerabilities", "immunities" or "condition_immunities". Its own key if it has one (a
## hero's, from Character.defenses(); a test's), else its kind's stat block (monsters.json
## `defenses`, read through GameData so the dungeon's creatures don't each carry a copy),
## else nothing ([] / "" / {}).
static func defense(creature: Dictionary, what: String) -> Variant:
	if creature.has(what):
		return creature[what]
	if creature.has("key"):
		var spec: GameData.MonsterSpec = GameData.monsters.get(str(creature["key"]))
		if spec != null:
			return spec.defense(what)
	match what:
		"saves":
			return _NO_ONE
		"damage_type":
			return ""
	return _NONE


## Damage about to hit `target` (pure): {amount, raw, type, adjust}. SRD 5.2.1 (Rules
## Glossary, Damage, Resistance, Vulnerability, Immunity): Immunity to the type: none;
## Resistance halves it (round down), Vulnerability doubles it, Resistance first; several
## of one kind count once. From the target's `immunities`, `resistances` and
## `vulnerabilities` (damage type ids, from its stat block), then the "damage_in" hook.
## adjust: "" or "immune", "resisted", "vulnerable" (for the floater and the event).
## source: who or what deals it ({} for a trap), for the hook.
static func adjust_damage(gs: Node, target: Dictionary, amount: int, type: String, source: Dictionary = {}) -> Dictionary:
	var out := {"amount": amount, "raw": amount, "type": type, "adjust": ""}
	if type != "" and amount > 0:
		if type in defense(target, "immunities"):
			out["amount"] = 0
			out["adjust"] = "immune"
		else:
			if type in defense(target, "resistances"):
				@warning_ignore("integer_division")
				out["amount"] = int(out["amount"]) / 2
				out["adjust"] = "resisted"
			if type in defense(target, "vulnerabilities"):
				out["amount"] = int(out["amount"]) * 2
				out["adjust"] = "vulnerable" if out["adjust"] == "" else "resisted, vulnerable"
	if Hooks.any("damage_in"):
		var ctx := {"target": target, "type": type, "raw": amount, "amount": out["amount"], "adjust": out["adjust"], "source": source}
		Hooks.run("damage_in", gs, ctx)
		out["amount"] = maxi(0, int(ctx["amount"]))
		out["adjust"] = str(ctx["adjust"])
	return out


## Applies damage (already adjusted) to a hero or a creature, then the "damaged" hook. A
## hero loses HP down to 0 and, at 0, drops, unconscious and dying (dev mode's god mode: no
## damage); a creature loses HP and the caller calls GameState._monster_fell_check(), as
## after any attack. type, source (who or what dealt it; {} for a trap) and crit are for the hook.
static func take_damage(gs: Node, target: Dictionary, amount: int, type: String = "", source: Dictionary = _NO_ONE, crit: bool = false) -> void:
	var hero := is_hero(gs, target)
	if hero and gs.dev.has("god"):
		amount = 0   # dev mode: god mode
	var was_up := int(target["hp"]) > 0
	var before := int(target["hp"])
	if hero:
		target["hp"] = maxi(0, int(target["hp"]) - amount)
	else:
		target["hp"] = int(target["hp"]) - amount
	if Hooks.any("damaged"):
		Hooks.run("damaged", gs, {"target": target, "amount": amount, "type": type, "source": source, "crit": crit, "hero": hero, "was_up": was_up,
			"hp_before": before})
	if hero and was_up and int(target["hp"]) == 0:
		gs._emit("hero_down", {"actor": target["id"]})
		target["death_successes"] = 0
		target["death_failures"] = 0
		target["stable"] = false
		gs.add_log("combat", "%s drops, unconscious and dying!" % target["name"])
		Conditions.apply(gs, target, "unconscious", Conditions.DYING)   # SRD 5.2.1: Unconscious until it regains HP
	elif hero and not was_up and amount > 0 and not target.get("dead", false):
		damage_at_zero(gs, target, crit)


## SRD 5.2.1 Playing the Game, Damage at 0 Hit Points: damage to a hero at 0 HP is a Death
## Saving Throw failure (two from a Critical Hit), and a stable hero stops being stable.
## (Death from damage equal to the Hit Point maximum is left out, as Instant Death is.)
static func damage_at_zero(gs: Node, hero: Dictionary, crit: bool) -> void:
	hero["stable"] = false
	hero["death_failures"] = int(hero.get("death_failures", 0)) + (2 if crit else 1)
	gs.add_log("combat", "%s is hurt while down: %s (failures %d)." % [hero["name"], "two death save failures (a critical hit)" if crit else "a death save failure", mini(int(hero["death_failures"]), 3)])
	gs._emit("death_save", {"actor": hero["id"], "natural": 0, "success": false, "damage": true})
	if int(hero["death_failures"]) >= 3:
		hero["dead"] = true
		gs.add_log("combat", "%s dies." % hero["name"])
		gs._emit("hero_die", {"actor": hero["id"]})


const NO_EXTRA := {"total": 0, "parts": []}   # read-only: no extra damage (no provider)
const NO_ADJUST := {"amount": 0, "raw": 0, "type": "", "adjust": ""}   # read-only: nothing dealt yet


## The "attack_hit" hook's extra damage for a hit, rolled in order (doubled on a crit):
## {total, parts: [{amount, type, why}]}. Nothing (and no dice) without providers.
static func extra_damage(gs: Node, attacker: Dictionary, target: Dictionary, attack: String, r: Dictionary, with: String) -> Dictionary:
	if not Hooks.any("attack_hit"):
		return NO_EXTRA
	var out := {"total": 0, "parts": []}
	var ctx := {"attacker": attacker, "target": target, "attack": attack, "crit": r["crit"], "mode": int(r.get("mode", 0)), "with": with, "extra": []}
	Hooks.run("attack_hit", gs, ctx)
	for e in ctx["extra"]:
		var amount := Rules.damage(gs.dice, str(e.get("dice", "")), r["crit"]) + int(e.get("amount", 0))
		out["total"] = int(out["total"]) + amount
		out["parts"].append({"amount": amount, "type": str(e.get("type", "")), "why": str(e.get("why", ""))})
	return out


## " including 3 from Pack Tactics" for each extra damage part, for a log line.
static func extra_words(extra: Dictionary) -> String:
	var s := ""
	for p in extra["parts"]:
		s += " including %d from %s" % [int(p["amount"]), p["why"]]
	return s


## The "attack_after" hook, once an attack is resolved and its damage applied.
static func after_attack(gs: Node, attacker: Dictionary, target: Dictionary, attack: String, r: Dictionary, dmg: int, with: String) -> void:
	if Hooks.any("attack_after"):
		Hooks.run("attack_after", gs, {"attacker": attacker, "target": target, "attack": attack, "hit": r["hit"], "crit": r["crit"],
			"damage": dmg, "with": with})


## Weapon damage, with Savage Attacker (roll the weapon's dice twice, keep the higher).
## Great Weapon Fighting (Character.min_damage_die): each die of a melee weapon counts at least 3.
static func weapon_damage(gs: Node, hero: Dictionary, expr: String, crit: bool, weapon_id: String = "") -> int:
	var low := Character.min_damage_die(hero, weapon_id) if weapon_id != "" else 1
	var dmg := Rules.damage(gs.dice, expr, crit, low)
	if Character.rerolls_damage(hero):
		dmg = maxi(dmg, Rules.damage(gs.dice, expr, crit, low))
	return dmg


## Sneak Attack damage for a hit, or 0 (SRD 5.2.1 Rogue): the class has the dice for this
## weapon, it hasn't been used this turn, the roll had no Disadvantage (roll_mode -1), and
## another conscious hero is within 5 feet of the target. Marks it used.
static func sneak_attack(gs: Node, hero: Dictionary, m: Dictionary, sneak_dice: String, crit: bool, roll_mode: int) -> int:
	# SRD 5.2.1: Advantage on the roll, or an ally within 5 feet of the target and no Disadvantage
	if sneak_dice == "" or hero.get("sneak_used", false) or roll_mode < 0 or (roll_mode == 0 and not gs._ally_next_to(m["pos"], str(hero["id"]))):
		return 0
	hero["sneak_used"] = true
	return Rules.damage(gs.dice, sneak_dice, crit)


## Uncanny Dodge (Rogue level 5): when an attacker the hero can see hits it with an
## attack roll, the hero's Reaction halves the damage (round down). Taken for the player
## whenever the Reaction is free (as the heroes' opportunity attacks are). Returns the damage.
static func uncanny_dodge(gs: Node, hero: Dictionary, m: Dictionary, dmg: int) -> int:
	if dmg <= 0 or int(hero["hp"]) <= 0 or not hero.get("has_reaction", true) or not Character.has_feature(hero, "uncanny_dodge") \
			or not gs.can_see(hero["pos"], m["pos"]) or not Conditions.can_react(hero) or not Conditions.sees(hero, m):
		return dmg
	hero["has_reaction"] = false
	@warning_ignore("integer_division")
	var halved := dmg / 2
	gs._emit("uncanny_dodge", {"actor": hero["id"], "attacker": m["id"], "before": dmg, "damage": halved})
	gs.add_log("combat", "%s twists aside (Uncanny Dodge, a reaction): %d damage becomes %d." % [hero["name"], dmg, halved])
	return halved


# --- attacks ----------------------------------------------------------------------------------

## A hero's melee attack (walking into a foe, or an opportunity attack). Origin and
## class features (SRD 5.2.1) that apply: Halfling Luck rerolls a natural 1; Savage
## Attacker rolls the weapon's damage twice and keeps the higher; Sneak Attack adds its
## dice once per turn (anyone's turn) when another conscious hero stands within 5 feet
## (next to, diagonals too) of the target and the roll has no Disadvantage.
## opportunity: made with the hero's Reaction as the foe leaves.
static func hero_melee(gs: Node, hero: Dictionary, m: Dictionary, opportunity: bool = false) -> void:
	var test := attack_test(gs, hero, m, "melee", _OPPORTUNITY if opportunity else _NO_ONE)
	if not opportunity:
		gs._take_steady_aim(hero)   # used up by this roll (attack_test counted it)
	var roll_mode := int(test["mode"])
	var r := roll_attack(gs, int(hero["attack_bonus"]), int(m["ac"]), test, Character.is_lucky(hero), Character.crit_on(hero))
	var ac := int(r["ac"])
	var dmg := 0
	var sneak := 0
	var extra := NO_EXTRA
	var d := NO_ADJUST
	var luck_text := " after a lucky reroll" if r["rerolled"] else ""
	if roll_mode > 0:
		luck_text += " with Advantage from %s (%s)" % [", ".join(test["advantage"]), str(r["rolls"])]
	elif roll_mode < 0:
		luck_text += " with Disadvantage from %s (%s)" % [", ".join(test["disadvantage"]), str(r["rolls"])]
	if r["hit"]:
		dmg = weapon_damage(gs, hero, str(hero["damage"]), r["crit"], Character.weapon_id_named(str(hero["weapon"])))
		sneak = sneak_attack(gs, hero, m, Character.sneak_attack_dice(hero), r["crit"], roll_mode)
		dmg += sneak
		extra = extra_damage(gs, hero, m, "melee", r, str(hero["weapon"]))
		dmg += int(extra["total"])
		d = adjust_damage(gs, m, dmg, str(hero.get("damage_type", "")), hero)
		dmg = int(d["amount"])
		gs.add_log("combat", "%s %s the %s with a %s%s: %d damage%s%s%s (rolled %d%s, total %d vs AC %d)." % [
			hero["name"], "CRITS" if r["crit"] else "hits", m["name"], hero["weapon"], " as it pulls away" if opportunity else "", dmg,
			" including %d from a Sneak Attack" % sneak if sneak > 0 else "", extra_words(extra), (" (%s)" % d["adjust"]) if d["adjust"] != "" else "",
			r["natural"], luck_text, r["total"], ac])
	else:
		gs.add_log("combat", "%s misses the %s%s (rolled %d%s, total %d vs AC %d)." % [hero["name"], m["name"], " as it pulls away" if opportunity else "", r["natural"], luck_text, r["total"], ac])
	var ev := {"attacker": hero["id"], "target": m["id"], "hit": r["hit"], "crit": r["crit"], "damage": dmg, "natural": r["natural"], "sneak_attack": sneak, "lucky": r["rerolled"],
		"bonus": int(hero["attack_bonus"]) + int(test["flat"]), "total": r["total"], "ac": ac, "why": why_with(Odds.bonus_why(hero, false), test)}   # the dice roller's sum (EVENTS.md)
	if opportunity:
		ev["opportunity"] = true
	if roll_mode != 0:
		ev["mode"] = roll_mode
		ev["rolls"] = r["rolls"]
	if d["adjust"] != "":
		ev["adjust"] = d["adjust"]
	if str(hero.get("damage_type", "")) != "":
		ev["damage_type"] = str(hero["damage_type"])   # the floater's colour (EVENTS.md)
	gs._emit("attack", ev)
	if r["hit"]:
		take_damage(gs, m, dmg, str(hero.get("damage_type", "")), hero, r["crit"])
	gs._monster_fell_check(m)
	after_attack(gs, hero, m, "melee", r, dmg, str(hero["weapon"]))


## A ranged weapon or spell attack roll at creature `m` with the hero's ranged option `opt`
## (Character.ranged_option). Halfling Luck applies (a d20 Test); Savage Attacker and Sneak
## Attack only with a weapon (SRD 5.2.1: Sneak Attack needs a Finesse or Ranged weapon;
## Savage Attacker, a weapon). Disadvantage beyond the normal range or with an awake foe
## within 5 ft (range_reasons()); Evoker's Potent Cantrip: a miss still deals half.
static func hero_ranged(gs: Node, hero: Dictionary, m: Dictionary, opt: Dictionary) -> void:
	var weapon := str(opt["kind"]) == "weapon"
	var attack := "ranged" if weapon else "spell"
	var test := attack_test(gs, hero, m, attack, {"disadvantage": range_reasons(gs, hero, m, opt, hero["pos"])})
	gs._take_steady_aim(hero)   # used up by this roll (attack_test counted it)
	var roll_mode := int(test["mode"])
	var reasons: Array = test["disadvantage"] + test["advantage"]
	var r := roll_attack(gs, int(opt["bonus"]), int(m["ac"]), test, Character.is_lucky(hero), Character.crit_on(hero) if weapon else 20)
	var ac := int(r["ac"])
	var type := str(opt["damage_type"])
	var dmg := 0
	var sneak := 0
	var potent := false
	var extra := NO_EXTRA
	var d := NO_ADJUST
	if r["hit"]:
		dmg = weapon_damage(gs, hero, str(opt["damage"]), r["crit"]) if weapon else Rules.damage(gs.dice, str(opt["damage"]), r["crit"])
		if weapon:
			sneak = sneak_attack(gs, hero, m, Character.sneak_attack_dice(hero, true), r["crit"], roll_mode)
		dmg += sneak
		extra = extra_damage(gs, hero, m, attack, r, str(opt["id"]))
		dmg += int(extra["total"])
	elif not weapon and Character.has_feature(hero, "potent_cantrip"):
		# SRD 5.2.1 Evoker, Potent Cantrip: a miss still deals half the cantrip's damage (round down)
		@warning_ignore("integer_division")
		dmg = Rules.damage(gs.dice, str(opt["damage"])) / 2
		potent = true
	if r["hit"] or potent:
		d = adjust_damage(gs, m, dmg, type, hero)
		dmg = int(d["amount"])
	var rolled := "rolled %s, keeping %d" % [str(r["rolls"]), r["natural"]] if roll_mode != 0 else "rolled %d" % r["natural"]
	if r["rerolled"]:
		rolled += " after a lucky reroll"
	var how := mode_words(test)
	var verb := ("shoots the %s with a %s" if weapon else "hurls %s at the %s") % ([m["name"], opt["name"]] if weapon else [opt["name"], m["name"]])
	var adjusted := (" (%s)" % d["adjust"]) if d["adjust"] != "" else ""
	if r["hit"]:
		gs.add_log("combat", "%s %s%s: %s, %d %sdamage%s%s%s (%s, total %d vs AC %d)." % [hero["name"], verb, how, "CRIT" if r["crit"] else "a hit", dmg,
			(type + " ") if type != "" else "", " including %d from a Sneak Attack" % sneak if sneak > 0 else "", extra_words(extra), adjusted,
			rolled, r["total"], ac])
	elif potent:
		gs.add_log("combat", "%s %s%s and misses, but the spell still sears it: %d %sdamage%s (Potent Cantrip; %s, total %d vs AC %d)." % [hero["name"], verb, how, dmg,
			(type + " ") if type != "" else "", adjusted, rolled, r["total"], ac])
	else:
		gs.add_log("combat", "%s %s%s and misses (%s, total %d vs AC %d)." % [hero["name"], verb, how, rolled, r["total"], ac])
	var ev := {"attacker": hero["id"], "target": m["id"], "from": hero["pos"], "to": m["pos"], "hit": r["hit"], "crit": r["crit"],
		"damage": dmg, "natural": r["natural"], "rolls": r["rolls"], "mode": roll_mode, "reasons": reasons.duplicate(), "with": str(opt["id"]),
		"spell": not weapon, "sneak_attack": sneak, "lucky": r["rerolled"], "potent": potent,
		"bonus": int(opt["bonus"]) + int(test["flat"]), "total": r["total"], "ac": ac, "why": why_with(Odds.bonus_why(hero, true), test)}
	if d["adjust"] != "":
		ev["adjust"] = d["adjust"]
	if type != "":
		ev["damage_type"] = type
	gs._emit("ranged_attack", ev)
	if r["hit"] or potent:
		take_damage(gs, m, dmg, type, hero, r["crit"])
	gs._monster_fell_check(m)
	after_attack(gs, hero, m, attack, r, dmg, str(opt["id"]))


## Why a ranged attack roll from `at` at creature `m` has Disadvantage (SRD 5.2.1 Playing the
## Game, Ranged Attacks): beyond the option's normal range; an awake foe within 5 feet.
static func range_reasons(gs: Node, _hero: Dictionary, m: Dictionary, opt: Dictionary, at: Vector2i) -> Array:
	var reasons: Array = []
	if Rules.squares_between(at, m["pos"]) > int(opt["normal"]):
		reasons.append("beyond %d ft" % int(opt["normal_ft"]))
	if gs.foe_within_5ft(at) != "":
		reasons.append("a foe within 5 ft")
	return reasons


## A saving-throw cantrip (Sacred Flame): the creature saves (saving_throw()) against the
## hero's spell save DC (8 + spellcasting modifier + Proficiency Bonus); on a failure it
## takes the damage, on a success none (Potent Cantrip: half).
static func hero_save_spell(gs: Node, hero: Dictionary, m: Dictionary, opt: Dictionary) -> void:
	var ability := str(opt["save"])
	var dc := int(opt["dc"])
	var r := saving_throw(gs, m, ability, dc, {"source": hero, "with": str(opt["id"])})
	var mod := int(r["modifier"])
	var type := str(opt["damage_type"])
	var dmg := 0
	var dealt := false
	if not r["success"]:
		dmg = Rules.damage(gs.dice, str(opt["damage"]))
		dealt = true
	elif Character.has_feature(hero, "potent_cantrip"):
		@warning_ignore("integer_division")
		dmg = Rules.damage(gs.dice, str(opt["damage"])) / 2   # Potent Cantrip: half on a successful save
		dealt = true
	var d := {"amount": dmg, "adjust": ""}
	if dealt:
		d = adjust_damage(gs, m, dmg, type, hero)
		dmg = int(d["amount"])
	var save_name: String = Rules.ABILITY_NAMES.get(ability, ability)
	var adjusted := (" (%s)" % d["adjust"]) if d["adjust"] != "" else ""
	var how := save_words(r)
	if r["success"] and dmg > 0:
		gs.add_log("combat", "%s calls down %s on the %s: it half dodges, %d %s damage%s (Potent Cantrip; %s save%s %d%+d = %d vs DC %d)." % [hero["name"], opt["name"], m["name"], dmg, type, adjusted, save_name, how, r["natural"], mod, r["total"], dc])
	elif r["success"]:
		gs.add_log("combat", "%s calls down %s on the %s: it dodges (%s save%s %d%+d = %d vs DC %d)." % [hero["name"], opt["name"], m["name"], save_name, how, r["natural"], mod, r["total"], dc])
	else:
		gs.add_log("combat", "%s calls down %s on the %s: %d %s damage%s (%s save%s %d%+d = %d vs DC %d, failed)." % [hero["name"], opt["name"], m["name"], dmg, type, adjusted, save_name, how, r["natural"], mod, r["total"], dc])
	var ev := {"actor": m["id"], "actor_key": m["key"], "by": hero["id"], "from": hero["pos"], "to": m["pos"], "ability": ability, "dc": dc,
		"natural": r["natural"], "modifier": mod, "total": r["total"], "success": r["success"], "damage": dmg, "with": str(opt["id"])}
	add_save_keys(ev, r, d)
	if type != "":
		ev["damage_type"] = type
	gs._emit("save", ev)
	if dealt:
		take_damage(gs, m, dmg, type, hero)
	gs._monster_fell_check(m)


## " with Advantage (…)" / " with Disadvantage (…)" / " (automatic failure: …)" for a save's log line.
static func save_words(r: Dictionary) -> String:
	if str(r.get("auto_fail", "")) != "":
		return " (automatic failure: %s)" % r["auto_fail"]
	if int(r.get("mode", 0)) > 0:
		return " with Advantage (%s)" % ", ".join(r["advantage"])
	if int(r.get("mode", 0)) < 0:
		return " with Disadvantage (%s)" % ", ".join(r["disadvantage"])
	return ""


## The keys a save event gets only when they say something (so streams stay as they were):
## mode and rolls with Advantage or Disadvantage, auto_fail, adjust.
static func add_save_keys(ev: Dictionary, r: Dictionary, d: Dictionary) -> void:
	if int(r.get("mode", 0)) != 0:
		ev["mode"] = int(r["mode"])
		ev["rolls"] = r["rolls"]
	if str(r.get("auto_fail", "")) != "":
		ev["auto_fail"] = r["auto_fail"]
	if str(d.get("adjust", "")) != "":
		ev["adjust"] = d["adjust"]


## A creature's melee attack on a hero. opportunity: made with its Reaction as the hero leaves.
## Uncanny Dodge may halve a hit. attack: one of its stat block's attacks (monsters.json
## traits: {id, name, attack_bonus, damage, damage_type}; Traits picks it for a Multiattack
## or a rider), else its stat line's. The hooks see the attack's id as `with` ("attack" for the stat line).
static func monster_melee(gs: Node, m: Dictionary, hero: Dictionary, opportunity: bool = false, attack: Dictionary = _NO_ONE) -> void:
	var with := str(attack.get("id", "attack"))
	var bonus := int(attack.get("attack_bonus", m["attack_bonus"]))
	var test := attack_test(gs, m, hero, "melee", _OPPORTUNITY if opportunity else _NO_ONE)
	var r := roll_attack(gs, bonus, int(hero["ac"]), test)
	# the attack's own type (monsters.json traits), else the stat block's (monsters.json defenses)
	var type := str(attack.get("damage_type", ""))
	if type == "":
		type = str(defense(m, "damage_type"))
	var dmg := 0
	var d := NO_ADJUST
	var extra := NO_EXTRA
	if r["hit"]:
		extra = extra_damage(gs, m, hero, "melee", r, with)
		var raw := Rules.damage(gs.dice, str(attack.get("damage", m["damage"])), r["crit"])
		if not typed_extra(extra, type):
			dmg = uncanny_dodge(gs, hero, m, raw + int(extra["total"]))
			d = adjust_damage(gs, hero, dmg, type, m)
		else:
			d = adjust_parts(gs, hero, m, raw, type, extra)
		dmg = int(d["amount"])
	var ev := {"attacker": m["id"], "attacker_key": m["key"], "target": hero["id"], "hit": r["hit"], "crit": r["crit"], "damage": dmg, "natural": r["natural"],
		"bonus": bonus + int(test["flat"]), "total": r["total"], "ac": int(r["ac"])}
	if with != "attack":
		ev["with"] = with
	if opportunity:
		ev["opportunity"] = true
	if int(test["mode"]) != 0:
		ev["mode"] = int(test["mode"])
		ev["rolls"] = r["rolls"]
		ev["reasons"] = test["disadvantage"] + test["advantage"]
	if d["adjust"] != "":
		ev["adjust"] = d["adjust"]
	if type != "":
		ev["damage_type"] = type
	gs._emit("attack", ev)
	var how := " as %s pulls away" % hero["name"] if opportunity else ""
	how += mode_words(test)
	var what := ("'s %s" % str(attack["name"]).to_lower()) if attack.has("name") else ""
	if r["hit"]:
		gs.add_log("combat", "The %s%s hits %s%s for %d damage%s%s (rolled %d)." % [m["name"], what, hero["name"], how, dmg, extra_words(extra),
			(" (%s)" % d["adjust"]) if d["adjust"] != "" else "", r["natural"]])
		take_damage(gs, hero, dmg, type, m, r["crit"])
	else:
		gs.add_log("combat", "The %s%s misses %s%s (rolled %d)." % [m["name"], what, hero["name"], how, r["natural"]])
	after_attack(gs, m, hero, "melee", r, dmg, with)


## Whether an attack's extra damage has a type of its own (a Ghoul's necrotic bite): then
## each part is adjusted for its own type (adjust_parts()).
static func typed_extra(extra: Dictionary, type: String) -> bool:
	for p in extra["parts"]:
		if str(p["type"]) != "" and str(p["type"]) != type:
			return true
	return false


## A creature's hit on a hero made of parts of different types: Uncanny Dodge halves the
## whole (each part, round down), then each part is adjusted for its own type (resistance,
## vulnerability, immunity), the main part first. {amount, raw, type, adjust}.
static func adjust_parts(gs: Node, hero: Dictionary, m: Dictionary, raw: int, type: String, extra: Dictionary) -> Dictionary:
	var parts: Array = [[raw, type]]
	var sum := raw
	for p in extra["parts"]:
		parts.append([int(p["amount"]), str(p["type"]) if str(p["type"]) != "" else type])
		sum += int(p["amount"])
	var halved := uncanny_dodge(gs, hero, m, sum) < sum
	var out := {"amount": 0, "raw": sum, "type": type, "adjust": ""}
	for part in parts:
		@warning_ignore("integer_division")
		var amount: int = int(part[0]) / 2 if halved else int(part[0])
		var d := adjust_damage(gs, hero, amount, str(part[1]), m)
		out["amount"] = int(out["amount"]) + int(d["amount"])
		if out["adjust"] == "" and d["adjust"] != "":
			out["adjust"] = d["adjust"]
	return out


## A creature's ranged attack (monsters.json `ranged`) on a hero. Uncanny Dodge may halve a hit.
static func monster_ranged(gs: Node, m: Dictionary, hero: Dictionary) -> void:
	var rg: Dictionary = m["ranged"]
	var test := attack_test(gs, m, hero, "ranged")
	var r := roll_attack(gs, int(rg["attack_bonus"]), int(hero["ac"]), test)
	var type := ranged_damage_type(m)
	var dmg := 0
	var d := NO_ADJUST
	var extra := NO_EXTRA
	if r["hit"]:
		extra = extra_damage(gs, m, hero, "ranged", r, str(rg["name"]))
		var raw := Rules.damage(gs.dice, str(rg["damage"]), r["crit"])
		if not typed_extra(extra, type):
			dmg = uncanny_dodge(gs, hero, m, raw + int(extra["total"]))
			d = adjust_damage(gs, hero, dmg, type, m)
		else:
			d = adjust_parts(gs, hero, m, raw, type, extra)
		dmg = int(d["amount"])
	var ev := {"attacker": m["id"], "attacker_key": m["key"], "target": hero["id"], "from": m["pos"], "to": hero["pos"],
		"hit": r["hit"], "crit": r["crit"], "damage": dmg, "natural": r["natural"], "rolls": r["rolls"], "mode": int(test["mode"]),
		"reasons": test["disadvantage"] + test["advantage"],
		"with": str(rg["name"]), "spell": false, "bonus": int(rg["attack_bonus"]) + int(test["flat"]), "total": r["total"], "ac": int(r["ac"])}
	if d["adjust"] != "":
		ev["adjust"] = d["adjust"]
	if type != "":
		ev["damage_type"] = type
	gs._emit("ranged_attack", ev)
	var how := mode_words(test)
	if r["hit"]:
		gs.add_log("combat", "The %s looses its %s at %s%s: %d damage%s%s (rolled %d)." % [m["name"], rg["name"], hero["name"], how, dmg, extra_words(extra),
			(" (%s)" % d["adjust"]) if d["adjust"] != "" else "", r["natural"]])
		take_damage(gs, hero, dmg, type, m, r["crit"])
	else:
		gs.add_log("combat", "The %s looses its %s at %s%s and misses (rolled %d)." % [m["name"], rg["name"], hero["name"], how, r["natural"]])
	after_attack(gs, m, hero, "ranged", r, dmg, str(rg["name"]))


## A creature's ranged attack's damage type: its own `ranged` dictionary's, else its kind's
## (creatures from saves before damage types carry none).
static func ranged_damage_type(m: Dictionary) -> String:
	var rg = m.get("ranged")
	if typeof(rg) == TYPE_DICTIONARY and rg.has("damage_type"):
		return str(rg["damage_type"])
	var spec: GameData.MonsterSpec = GameData.monsters.get(str(m.get("key", "")))
	return str(spec.ranged.get("damage_type", "")) if spec != null and spec.ranged != null else ""


## A trap goes off on `hero` (SRD 5.2.1 Gameplay Toolbox, Traps): a saving throw where the
## trap has one (saving_throw(): the ability modifier, plus proficiency once heroes have
## save proficiencies), damage at the party's level tier, half on a success where the trap
## says so. Emits trap_triggered and logs it (with door_line at the end); the damage lands last.
static func spring_trap(gs: Node, hero: Dictionary, p: Vector2i, trap_id: String, t: GameData.TrapSpec, tier: Dictionary, door_line: String) -> void:
	var ev := {"actor": hero["id"], "pos": p, "trap": trap_id, "name": t.name, "save": t.save, "damage": 0, "success": false}
	var saved := false
	var text := "A %s! " % t.name
	var r := {}
	if t.save != "":
		r = saving_throw(gs, hero, t.save, int(tier["dc"]), {"with": trap_id})
		var mod := int(r["modifier"])
		saved = bool(r["success"])
		ev.merge({"natural": r["natural"], "rolls": r["rolls"], "modifier": mod, "total": r["total"], "dc": tier["dc"], "success": saved}, true)
		text += "%s makes a %s saving throw%s (DC %d): rolled %d%+d = %d, %s. " % [hero["name"], Rules.ABILITY_NAMES[t.save], save_words(r),
			int(tier["dc"]), r["natural"], mod, r["total"], "SUCCESS" if saved else "FAILURE"]
	var dmg := 0
	if not saved or t.half_on_save:
		var times := 1 if t.count == "" else maxi(1, int(gs.dice.roll(t.count)["total"]))
		for i in times:
			dmg += Rules.damage(gs.dice, str(tier["damage"]))
		if str(tier["extra_damage"]) != "":
			dmg += Rules.damage(gs.dice, str(tier["extra_damage"]))
		if saved:
			dmg = floori(dmg / 2.0)
	var d := adjust_damage(gs, hero, dmg, t.damage_type, {})
	dmg = int(d["amount"])
	ev["damage"] = dmg
	if not r.is_empty():
		add_save_keys(ev, r, d)
	elif d["adjust"] != "":
		ev["adjust"] = d["adjust"]
	ev["damage_type"] = t.damage_type
	gs._emit("trap_triggered", ev)
	text += "%s takes %d %s damage%s." % [hero["name"], dmg, t.damage_type, (" (%s)" % d["adjust"]) if d["adjust"] != "" else ""] if dmg > 0 else "%s escapes unhurt." % hero["name"]
	gs.add_log("combat", text + door_line)
	if dmg > 0:
		take_damage(gs, hero, dmg, t.damage_type)


# --- healing ----------------------------------------------------------------------------------

## A hero regains HP: `rolled` (the dice's result, after any floor the caller applies), then
## the "healing" hook. A hero at 0 HP is back on their feet (death saves reset; at least 1 HP),
## else up to their HP maximum. Emits `healed` {actor, by, item, item_id, amount (HP gained),
## rolled, hp} plus `extra`'s keys. Returns the HP gained.
static func heal(gs: Node, target: Dictionary, rolled: int, by: String, item: String, item_id: String, extra: Dictionary = {}) -> int:
	var amount := rolled
	if Hooks.any("healing"):
		var ctx := {"target": target, "by": by, "item_id": item_id, "rolled": rolled, "amount": amount, "slot_level": int(extra.get("slot_level", 0))}
		Hooks.run("healing", gs, ctx)
		amount = maxi(0, int(ctx["amount"]))
	var before := int(target["hp"])
	if before <= 0:
		gs._revive(target, amount)
	else:
		target["hp"] = mini(int(target["max_hp"]), before + amount)
	var gained := int(target["hp"]) - maxi(0, before)
	var ev := {"actor": target["id"], "by": by, "item": item, "item_id": item_id, "amount": gained, "rolled": rolled, "hp": int(target["hp"])}
	ev.merge(extra)
	gs._emit("healed", ev)
	return gained


# --- turns ------------------------------------------------------------------------------------

## A hero's turn comes up (GameState._advance_turn): a dying hero rolls its death saving
## throw first and, still down, passes; otherwise the turn's resources are reset (movement,
## action, Bonus Action, Reaction: SRD 5.2.1, a Reaction comes back at the start of your
## turn), the "turn_start" hook runs, and turn_start is emitted. Returns true when the hero
## now has the turn, false when it passes on (dying, or a hook skipped it).
static func start_hero_turn(gs: Node, hero: Dictionary) -> bool:
	if int(hero["hp"]) <= 0:
		death_save(gs, hero)
		if int(hero["hp"]) <= 0:
			return false   # still down: the turn passes on
	var id := str(hero["id"])
	hero["moves_left"] = int(hero.get("speed", GameData.balance.speed_tiles))
	hero["has_action"] = true
	hero["has_bonus_action"] = true
	hero["has_reaction"] = true   # SRD: a Reaction comes back at the start of your turn
	hero["disengaged"] = false
	hero["attacks_left"] = 0     # Extra Attack: a new turn, a new Attack action
	hero["steady_aim"] = false
	if turn_start(gs, id, hero) != "":
		turn_end(gs, id, hero)
		return false
	gs._emit("turn_start", {"actor": id, "round": gs.round_num})
	gs.add_log("system", "Round %d: %s's turn (move %d, attack by walking into a foe, Space to end)." % [gs.round_num, hero["name"], hero["moves_left"]])
	return true


## The "turn_start" hook for actor `id` (hero or creature). Returns "" or a reason the turn
## is skipped (the creature can't act).
static func turn_start(gs: Node, id: String, creature: Dictionary, acting: bool = true) -> String:
	if not Hooks.any("turn_start"):
		return ""
	var ctx := {"actor": id, "creature": creature, "hero": gs.players.has(id), "acting": acting, "skip": ""}
	Hooks.run("turn_start", gs, ctx)
	return str(ctx["skip"])


## The "turn_end" hook for actor `id`.
static func turn_end(gs: Node, id: String, creature: Dictionary) -> void:
	if Hooks.any("turn_end"):
		Hooks.run("turn_end", gs, {"actor": id, "creature": creature, "hero": gs.players.has(id)})


## The "combat_end" hook (GameState._check_combat_over).
static func combat_end(gs: Node) -> void:
	if Hooks.any("combat_end"):
		Hooks.run("combat_end", gs, {"round": gs.round_num})


## At the start of a dying hero's turn: a death saving throw, d20 with no modifiers (the
## "d20" hook's test "death_save" may add some). 10+ is a success, 9 or lower a failure, a
## natural 1 counts as two failures, a natural 20 brings the hero back with 1 HP. Three
## successes: stable. Three failures: dead.
static func death_save(gs: Node, hero: Dictionary) -> void:
	if hero.has("item_fx") and ItemEffects.wound_closure(gs, hero):
		return   # 0.11.0 T2: the Periapt of Wound Closure stabilizes a dying wearer at the start of its turn
	var test := d20_test(gs, {"test": "death_save", "roller": hero, "target": {}, "preview": false})
	var roll: Dictionary = gs.dice.d20(int(test["mode"]), Character.is_lucky(hero))
	var n := int(roll["natural"])
	var add := int(test["flat"])
	for expr in test["bonus_dice"]:
		add += int(gs.dice.roll(str(expr))["total"])
	var total := n + add
	if total < 10 and n != 20 and _wants_reroll(test):
		var rr := reroll_d20(gs, roll["rolls"], int(test["mode"]))
		n = int(rr[1])
		total = n + add
		_rerolled(gs, test, int(rr[0]), n, total >= 10)
	gs._emit("death_save", {"actor": hero["id"], "natural": n, "success": total >= 10})
	if n == 20:
		gs._revive(hero, 1)
		gs.add_log("roll", "%s rolls a death saving throw: natural 20! They regain consciousness with 1 HP." % hero["name"])
		return
	if n == 1:
		hero["death_failures"] = int(hero["death_failures"]) + 2
	elif total >= 10:
		hero["death_successes"] = int(hero["death_successes"]) + 1
	else:
		hero["death_failures"] = int(hero["death_failures"]) + 1
	gs.add_log("roll", "%s rolls a death saving throw: %d (%s). Successes %d, failures %d." % [
		hero["name"], total, "success" if total >= 10 else "failure", mini(hero["death_successes"], 3), mini(hero["death_failures"], 3)])
	if int(hero["death_failures"]) >= 3:
		hero["dead"] = true
		gs.add_log("combat", "%s dies." % hero["name"])
		gs._emit("hero_die", {"actor": hero["id"]})
	elif int(hero["death_successes"]) >= 3:
		hero["stable"] = true
		gs.add_log("combat", "%s is stable, but unconscious." % hero["name"])
		gs._emit("stabilized", {"actor": hero["id"]})
