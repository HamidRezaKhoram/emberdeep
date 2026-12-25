class_name Rules
extends RefCounted
## A small slice of the SRD 5.2.1 core mechanics (see docs/LEGAL.md and docs/DESIGN.md).
## Only what the skeleton needs: ability modifiers, d20 tests, attacks and damage.

const ABILITIES := ["str", "dex", "con", "int", "wis", "cha"]
const ABILITY_NAMES := {
	"str": "Strength", "dex": "Dexterity", "con": "Constitution",
	"int": "Intelligence", "wis": "Wisdom", "cha": "Charisma",
}


static func ability_modifier(score: int) -> int:
	return floori((score - 10) / 2.0)


static func proficiency_bonus(level: int) -> int:
	return 2 + floori((maxi(level, 1) - 1) / 4.0)


## Ability modifier plus proficiency when the hero is trained in the requested skill
## (doubled with Expertise).
static func check_modifier(hero: Dictionary, ability: String, skill_id: String = "") -> int:
	return ability_modifier(int(hero["abilities"][ability])) + skill_proficiency(hero, skill_id)


## What proficiency adds to a check with this skill: 0 untrained, the Proficiency
## Bonus when trained, twice that with Expertise (SRD 5.2.1 Rules Glossary).
static func skill_proficiency(hero: Dictionary, skill_id: String) -> int:
	if skill_id == "" or not skill_id in hero.get("skills", []):
		return 0
	var bonus := proficiency_bonus(int(hero.get("level", 1)))
	return bonus * 2 if skill_id in hero.get("expertise", []) else bonus


## Ability check or saving throw. A natural 20 or 1 has no special effect here
## (in the 2024 rules only attack rolls treat them specially).
## lucky: Halfling Luck (see Dice.d20).
static func ability_check(dice: Dice, modifier: int, dc: int, mode: int = 0, lucky: bool = false) -> Dictionary:
	var r := dice.d20(mode, lucky)
	var natural: int = int(r["natural"])
	var total: int = natural + modifier
	return {"natural": natural, "rolls": r["rolls"], "modifier": modifier, "total": total, "dc": dc, "success": total >= dc, "rerolled": r["rerolled"]}


## Attack roll against an Armor Class. A natural 20 always hits and is a
## critical hit; a natural 1 always misses. mode: 1 Advantage, -1 Disadvantage
## (`rolls` then holds both d20s). crit_on: the lowest natural roll that is a Critical
## Hit (19 with the Champion's Improved Critical); a natural 1 still always misses.
static func attack_roll(dice: Dice, attack_bonus: int, armor_class: int, mode: int = 0, lucky: bool = false, crit_on: int = 20) -> Dictionary:
	var r := dice.d20(mode, lucky)
	var natural: int = int(r["natural"])
	var total: int = natural + attack_bonus
	var crit := natural >= clampi(crit_on, 2, 20)
	var hit := crit or (natural != 1 and total >= armor_class)
	return {"natural": natural, "rolls": r["rolls"], "total": total, "hit": hit, "crit": crit, "rerolled": r["rerolled"]}


## Squares between two tiles for range and "within 5 feet": a diagonal step counts as
## one square, like a straight one (each square is 5 feet). Movement stays four-way.
static func squares_between(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## Damage from a dice expression. A critical hit doubles the dice, not the modifier.
## min_die: each die counts at least this much (Great Weapon Fighting: 3); the same dice are rolled.
static func damage(dice: Dice, expr: String, crit: bool = false, min_die: int = 1) -> int:
	var spec := Dice.parse(expr)
	if spec.is_empty():
		return 0
	var count: int = int(spec["count"]) * (2 if crit else 1)
	var total: int = int(spec["modifier"])
	for i in count:
		total += maxi(dice.roll_die(int(spec["sides"])), min_die)
	return maxi(total, 0)


## The chance of each natural d20 result (index 1..20; index 0 unused) for a roll made as
## Dice.d20() makes it: mode 1 Advantage, -1 Disadvantage (they cancel out before this),
## lucky: Halfling Luck rerolls a 1 on the die that counts, once (with two dice, the first
## die showing 1 is rolled again and the higher or lower kept again). Exact, not sampled.
static func d20_distribution(mode: int = 0, lucky: bool = false) -> PackedFloat64Array:
	var p := PackedFloat64Array()
	p.resize(21)
	p.fill(0.0)
	if mode == 0:
		for n in range(1, 21):
			if lucky and n == 1:
				for r in range(1, 21):
					p[r] += 1.0 / 400.0
			else:
				p[n] += 1.0 / 20.0
		return p
	for a in range(1, 21):
		for b in range(1, 21):
			var pick := maxi(a, b) if mode > 0 else mini(a, b)
			if lucky and pick == 1:
				# Dice.d20: rolls[rolls.find(1)] is rolled again; the other die stays
				var other := b if a == 1 else a
				for r in range(1, 21):
					p[maxi(r, other) if mode > 0 else mini(r, other)] += 1.0 / 8000.0
			else:
				p[pick] += 1.0 / 400.0
	return p


## The odds of an attack roll (Rules.attack_roll with the same arguments), worked out
## exactly: {hit: 0..1, crit: 0..1 (a part of hit), mode, need: the lowest natural d20 that
## hits}. A natural 20 always hits and a natural 1 always misses (SRD 5.2.1 Playing the
## Game, Attack Rolls); crit_on 19: the Champion's Improved Critical. mode is clamped to
## -1..1: sources of Advantage and Disadvantage cancel out before the roll. Every number on
## screen about a hit comes from here (hover, targeting, the sheet), so they agree.
static func hit_chance(attack_bonus: int, armor_class: int, mode: int = 0, lucky: bool = false, crit_on: int = 20) -> Dictionary:
	var m := clampi(mode, -1, 1)
	var p := d20_distribution(m, lucky)
	var c := clampi(crit_on, 2, 20)
	var hit := 0.0
	var crit := 0.0
	var need := 21
	for n in range(1, 21):
		var is_crit := n >= c
		if is_crit or (n != 1 and n + attack_bonus >= armor_class):
			hit += p[n]
			need = mini(need, n)
		if is_crit:
			crit += p[n]
	return {"hit": hit, "crit": crit, "mode": m, "need": need}


## The chance a d20 Test with this modifier fails against a DC (Rules.ability_check): a
## saving throw has no automatic success or failure on a 20 or a 1 (SRD 5.2.1). For a
## spell that forces a save, this is the chance the target takes the full effect.
static func fail_chance(modifier: int, dc: int, mode: int = 0, lucky: bool = false) -> float:
	var p := d20_distribution(clampi(mode, -1, 1), lucky)
	var fail := 0.0
	for n in range(1, 21):
		if n + modifier < dc:
			fail += p[n]
	return fail


## A chance as the screen shows it: "65%", with "<1%" and ">99%" at the ends so a sure
## thing is never promised unless it is one ("0%" and "100%" only when exact).
static func percent(chance: float) -> String:
	if chance <= 0.0:
		return "0%"
	if chance >= 1.0:
		return "100%"
	var v := roundi(chance * 100.0)
	if v < 1:
		return "<1%"
	if v > 99:
		return ">99%"
	return "%d%%" % v


## Bloodied (SRD 5.2.1 Rules Glossary): a creature with half its Hit Points or fewer left.
## Shown on creatures' tokens, the turn bar and the tooltip; it changes no rule here.
static func is_bloodied(hp: int, max_hp: int) -> bool:
	return hp > 0 and hp * 2 <= maxi(1, max_hp)


## How a creature looks, in words, for the tooltip and the turn bar: "unhurt", "wounded",
## "Bloodied" (half its Hit Points or fewer), "down" at 0.
static func health_word(hp: int, max_hp: int) -> String:
	if hp <= 0:
		return "down"
	if hp >= max_hp:
		return "unhurt"
	return "Bloodied" if is_bloodied(hp, max_hp) else "wounded"
