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
static func damage(dice: Dice, expr: String, crit: bool = false) -> int:
	var spec := Dice.parse(expr)
	if spec.is_empty():
		return 0
	var count: int = int(spec["count"]) * (2 if crit else 1)
	var total: int = int(spec["modifier"])
	for i in count:
		total += dice.roll_die(int(spec["sides"]))
	return maxi(total, 0)
