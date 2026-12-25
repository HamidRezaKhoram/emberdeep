class_name Odds
extends RefCounted
## The odds on screen (DESIGN_NOTES B4: show the numbers really compared). Read-only
## questions about GameState: what a hero's next blow, shot or spell would need, its chance
## and its damage, and a creature's chance to hit a hero. Every percentage comes from
## Rules.hit_chance() or Rules.fail_chance(), with the same Advantage, Disadvantage,
## Halfling Luck and critical range the rules roll with (GameState._hero_attacks,
## _hero_shoots, _hero_casts_save, _monster_attacks), so the screen never promises odds
## the dice don't give. Nothing here changes the state.


## The odds of `hero` striking creature `mid` in melee now:
## {ok, kind: "melee", chance, crit, need, bonus, ac, mode, advantage: [why], disadvantage:
## [why], damage: "1d8+3", min, max, sneak: "2d6" or "", why: "+3 Str, +2 prof"}.
static func melee(hero: Dictionary, mid: String) -> Dictionary:
	if not GameState.monsters.has(mid):
		return {"ok": false}
	var m: Dictionary = GameState.monsters[mid]
	var adv: Array = []
	if hero.get("steady_aim", false) and GameState.mode == "combat":
		adv.append("Steady Aim")
	var mode := _mode(adv, [])
	var c := Rules.hit_chance(int(hero["attack_bonus"]), int(m["ac"]), mode, Character.is_lucky(hero), Character.crit_on(hero))
	var sneak := Character.sneak_attack_dice(hero)
	if not _sneak_applies(hero, m, sneak, mode):
		sneak = ""
	var out := {"ok": true, "kind": "melee", "chance": c["hit"], "crit": c["crit"], "need": c["need"], "bonus": int(hero["attack_bonus"]), "ac": int(m["ac"]),
		"mode": mode, "advantage": adv, "disadvantage": [], "damage": str(hero["damage"]), "sneak": sneak, "why": bonus_why(hero, false), "with": str(hero["weapon"])}
	_add_range(out)
	return out


## The odds of `hero`'s ranged weapon or cantrip at creature `mid` from where it stands:
## the same keys as melee() (kind "weapon" or "attack"), or for a saving-throw spell
## {ok, kind: "save", chance: the chance the target fails, dc, save, modifier, damage, ...};
## {ok: false, why} when it can't be done (out of sight or reach).
static func ranged(hero: Dictionary, mid: String) -> Dictionary:
	var chk := GameState.ranged_check(hero, mid)
	if not chk["ok"]:
		return {"ok": false, "why": str(chk["why"])}
	var opt: Dictionary = chk["option"]
	var m: Dictionary = GameState.monsters[mid]
	if str(opt["kind"]) == "save":
		var ability := str(opt["save"])
		var mod := Rules.ability_modifier(int(m.get("dex", 10))) if ability == "dex" else 0   # as _hero_casts_save
		var save_out := {"ok": true, "kind": "save", "chance": Rules.fail_chance(mod, int(opt["dc"])), "crit": 0.0, "dc": int(opt["dc"]), "save": ability,
			"modifier": mod, "mode": 0, "advantage": [], "disadvantage": [], "damage": str(opt["damage"]), "sneak": "", "with": str(opt["name"]),
			"damage_type": str(opt["damage_type"]), "why": "%s save %+d vs DC %d" % [Rules.ABILITY_NAMES.get(ability, ability), mod, int(opt["dc"])]}
		_add_range(save_out)
		return save_out
	var weapon := str(opt["kind"]) == "weapon"
	var dis: Array = chk["reasons"].duplicate()
	var adv: Array = []
	if hero.get("steady_aim", false) and GameState.mode == "combat":
		adv.append("Steady Aim")
	var mode := _mode(adv, dis)
	var c := Rules.hit_chance(int(opt["bonus"]), int(m["ac"]), mode, Character.is_lucky(hero), Character.crit_on(hero) if weapon else 20)
	var sneak := Character.sneak_attack_dice(hero, true) if weapon else ""
	if not _sneak_applies(hero, m, sneak, mode):
		sneak = ""
	var out := {"ok": true, "kind": str(opt["kind"]), "chance": c["hit"], "crit": c["crit"], "need": c["need"], "bonus": int(opt["bonus"]), "ac": int(m["ac"]),
		"mode": mode, "advantage": adv, "disadvantage": dis, "damage": str(opt["damage"]), "sneak": sneak, "with": str(opt["name"]),
		"damage_type": str(opt["damage_type"]), "why": bonus_why(hero, true)}
	_add_range(out)
	return out


## A creature's chance to hit `hero` with its melee attack, or its shot when it has one
## and no hero stands within 5 ft of it (as GameState._monster_turn chooses):
## {chance, crit, bonus, ac, damage, min, max, with}.
static func foe_hits(m: Dictionary, hero: Dictionary) -> Dictionary:
	var bonus := int(m["attack_bonus"])
	var dmg := str(m["damage"])
	var with := "attack"
	var rg = m.get("ranged")
	if typeof(rg) == TYPE_DICTIONARY and GameData.balance.monsters_shoot and Rules.squares_between(m["pos"], hero["pos"]) > 1:
		bonus = int(rg["attack_bonus"])
		dmg = str(rg["damage"])
		with = str(rg["name"])
	var c := Rules.hit_chance(bonus, int(hero["ac"]))
	var out := {"chance": c["hit"], "crit": c["crit"], "bonus": bonus, "ac": int(hero["ac"]), "damage": dmg, "sneak": "", "with": with}
	_add_range(out)
	return out


## Advantage and Disadvantage cancel out (SRD 5.2.1: any number of each gives a plain roll).
static func _mode(adv: Array, dis: Array) -> int:
	if not adv.is_empty() and not dis.is_empty():
		return 0
	return 1 if not adv.is_empty() else (-1 if not dis.is_empty() else 0)


## As GameState._sneak_attack(), without using it: the class has the dice, not used this
## turn, no Disadvantage, and Advantage or another conscious hero within 5 ft of the target.
static func _sneak_applies(hero: Dictionary, m: Dictionary, dice: String, mode: int) -> bool:
	if dice == "" or hero.get("sneak_used", false) or mode < 0:
		return false
	if mode > 0:
		return true
	for id in GameState.player_order:
		var h: Dictionary = GameState.players[id]
		var d: Vector2i = h["pos"] - m["pos"]
		if id != str(hero["id"]) and int(h["hp"]) > 0 and maxi(absi(d.x), absi(d.y)) == 1:
			return true
	return false


## min and max of the damage (with Sneak Attack's dice when it applies), from the dice.
static func _add_range(out: Dictionary) -> void:
	var lo := 0
	var hi := 0
	for expr in [str(out.get("damage", "")), str(out.get("sneak", ""))]:
		var spec := Dice.parse(expr)
		if spec.is_empty():
			continue
		lo += int(spec["count"]) + int(spec["modifier"])
		hi += int(spec["count"]) * int(spec["sides"]) + int(spec["modifier"])
	out["min"] = maxi(lo, 0)
	out["max"] = maxi(hi, 0)


## Where an attack bonus comes from, as the "why" line shows it: "+3 Str, +2 prof".
## ranged: the class's ranged weapon (Dexterity) or spell (its spellcasting ability).
static func bonus_why(hero: Dictionary, ranged: bool) -> String:
	var prof := Rules.proficiency_bonus(int(hero.get("level", 1)))
	var total := int(hero["attack_bonus"])
	var ability := "str"
	if ranged:
		var opt := Character.ranged_option(hero)
		total = int(opt.get("bonus", total))
		var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
		ability = "dex" if str(opt.get("kind", "")) == "weapon" or cls == null or cls.spellcasting == "" else cls.spellcasting
	else:
		var str_mod := Rules.ability_modifier(int(hero["abilities"]["str"]))
		var dex_mod := Rules.ability_modifier(int(hero["abilities"]["dex"]))
		if total - prof != str_mod and total - prof == dex_mod:
			ability = "dex"
	var parts := PackedStringArray()
	var mod := Rules.ability_modifier(int(hero["abilities"][ability]))
	parts.append("%+d %s" % [mod, ability.capitalize()])
	parts.append("%+d prof" % prof)
	if total - prof - mod != 0:
		parts.append("%+d other" % (total - prof - mod))
	return ", ".join(parts)


## One line for the tooltip or the banner: "65% to hit (needs 9+)  ·  1d8+3 (4-11)",
## "Disadvantage: a foe within 5 ft", "70% it fails its Dexterity save". `o` is melee(),
## ranged() or foe_hits().
static func line(o: Dictionary) -> String:
	if not o.has("chance"):
		return str(o.get("why", ""))
	var parts := PackedStringArray()
	if str(o.get("kind", "")) == "save":
		parts.append("%s it fails its %s save" % [Rules.percent(float(o["chance"])), Rules.ABILITY_NAMES.get(str(o["save"]), "Dexterity")])
	else:
		parts.append("%s to hit" % Rules.percent(float(o["chance"])))
	var dmg := str(o.get("damage", ""))
	if str(o.get("sneak", "")) != "":
		dmg += " + %s Sneak Attack" % o["sneak"]
	if dmg != "":
		parts.append("%s (%d-%d)" % [dmg, int(o.get("min", 0)), int(o.get("max", 0))])
	var text := "  ·  ".join(parts)
	if not (o.get("advantage", []) as Array).is_empty() and int(o.get("mode", 0)) > 0:
		text += "\nAdvantage: " + ", ".join(o["advantage"])
	if not (o.get("disadvantage", []) as Array).is_empty() and int(o.get("mode", 0)) < 0:
		text += "\nDisadvantage: " + ", ".join(o["disadvantage"])
	if int(o.get("mode", 0)) == 0 and not (o.get("advantage", []) as Array).is_empty() and not (o.get("disadvantage", []) as Array).is_empty():
		text += "\nAdvantage (%s) and Disadvantage (%s) cancel out" % [", ".join(o["advantage"]), ", ".join(o["disadvantage"])]
	return text
