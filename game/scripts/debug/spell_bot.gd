class_name SpellBot
extends RefCounted
## The sensible playtest bot's spellcasting (scripts/debug/playtest.gd; roadmap 0.8.0 T2). A
## test tool, not game logic: it only picks among the intents Spellcasting.options() offers,
## each one allowed by Spellcasting.plan(), and sends them through GameState.handle_intent()
## like a player. What it does, in order, on a caster's turn:
## - Bonus Action: Healing Word (or Mass Healing Word) for a dying ally, or one below a third
##   of its HP; Spiritual Weapon's next swing; Spiritual Weapon itself when it holds no other
##   Concentration and a foe is in reach.
## - Action: the levelled spell worth the most, when it beats the best cantrip, shot or blow
##   (`attack_value`) by enough for a slot: damage by expected value (to-hit and save odds,
##   capped at each foe's HP, an ally caught in an area counted against it twice), control
##   (Hold Person, Sleep, Web) by the foe's damage it stops, Bless and Shield of Faith early in
##   a fight with no other Concentration, Spirit Guardians with two or more foes near, Cure
##   Wounds for an ally below a third. A slot is kept back for healing when the Cleric has
##   only one left. Out of a fight: Mage Armor once a long rest.
## - Long rests: before taking the stairs down, when a caster has spent slots or anyone is
##   below 70 % HP, and the rules allow one there.

const DIRS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const SMALL_ROUNDS := 2.0   # _small_fight(): a lone foe the party finishes within this many rounds


## A Bonus Action spell worth casting now, or {}.
static func bonus_cast(gs: Node, h: Dictionary) -> Dictionary:
	if not Spellcasting.is_caster(h) or not h.get("has_bonus_action", true):
		return {}
	var conc := str(h.get("concentration", {}).get("spell", ""))
	for id in Spellcasting.known(h):
		var sp := GameData.spell(id)
		if sp.casting != "bonus":
			continue
		if sp.kind == "heal":
			var want := _hurt_ally(gs, h, sp)
			if want != "":
				var i := {"type": "cast", "actor": h["id"], "spell": id, "target": want}
				if Spellcasting.plan(gs, h, i)["ok"]:
					return i
		elif sp.effect.get("kind", "") == "spiritual_weapon":
			if conc != "" and conc != id:
				continue
			if conc == "" and Spellcasting.lowest_slot(h, sp.level) <= 0:
				continue
			var best := {}
			var best_hp := 1 << 30
			for i in Spellcasting.options(gs, h, id):
				var m: Dictionary = gs.monsters.get(str(i.get("target", "")), {})
				if not m.is_empty() and m.get("awake", false) and int(m["hp"]) < best_hp:
					best_hp = int(m["hp"])
					best = i
			if not best.is_empty():
				return best
	return {}


## The ally most in need of `sp`'s healing in reach: a dying one, else one below a third of its HP.
static func _hurt_ally(gs: Node, h: Dictionary, sp: GameData.SpellSpec) -> String:
	var low := ""
	for hid in gs.player_order:
		var a: Dictionary = gs.players[hid]
		if a.get("dead", false):
			continue
		if gs.is_dying(a) and Spellcasting.plan(gs, h, {"spell": sp.id, "target": hid})["ok"]:
			return hid
		if int(a["hp"]) > 0 and int(a["hp"]) * 3 < int(a["max_hp"]) and low == "" and Spellcasting.plan(gs, h, {"spell": sp.id, "target": hid})["ok"]:
			low = hid
	return low


## The levelled spell to cast with the action now, or {} when the cantrip, shot or blow worth
## `attack_value` is the better use of the turn.
static func action_cast(gs: Node, h: Dictionary, attack_value: float) -> Dictionary:
	if not Spellcasting.is_caster(h) or not h.get("has_action", true) or h.get("slot_turn", false):
		return {}
	var left := 0
	for v in h.get("slots", []):
		left += int(v)
	if left <= 0:
		return {}
	var best := {}
	var best_value := 0.0
	var small := _small_fight(gs, attack_value)
	for id in Spellcasting.known(h):
		var sp := GameData.spell(id)
		if sp.level == 0 or sp.casting != "action":
			continue
		if small and sp.kind != "heal":
			continue   # a lone weak foe: the cantrip or the blade will do, the slot waits
		if sp.kind != "heal" and str(h["class_id"]) == "cleric" and left <= 1 and _cleric_heals(h):
			continue   # the last slot is kept for healing
		for i in Spellcasting.options(gs, h, id):
			var v := value(gs, h, i)
			# a slot is worth spending when the spell does clearly more than the turn's attack
			var need := attack_value * 1.5 + 3.0 + 2.0 * float(sp.level - 1)
			if v > need and v > best_value:
				best_value = v
				best = i
	return best


## One foe awake, and the party's turns at `attack_value` a hero would finish it in a round or
## two: no slot is worth it (a player saves them for a real fight).
static func _small_fight(gs: Node, attack_value: float) -> bool:
	if gs._awake_ids.size() != 1:
		return false
	var m: Dictionary = gs.monsters.get(str(gs._awake_ids.keys()[0]), {})
	if m.is_empty():
		return false
	return float(m["hp"]) <= maxf(attack_value, 3.0) * float(gs.living_players().size()) * SMALL_ROUNDS


static func _cleric_heals(h: Dictionary) -> bool:
	for id in h.get("prepared", []):
		if GameData.spell(id) != null and GameData.spell(id).kind == "heal":
			return true
	return false


## What a cast is worth, in hit points of damage done or stopped (a rough guide for the bot).
static func value(gs: Node, h: Dictionary, i: Dictionary) -> float:
	var p := Spellcasting.plan(gs, h, i)
	if not p["ok"]:
		return 0.0
	var sp: GameData.SpellSpec = p["spell"]
	var level := int(p["slot"]) if int(p["slot"]) > 0 else sp.level
	var dc := Spellcasting.save_dc(h)
	var ek := str(sp.effect.get("kind", ""))
	var conc := str(h.get("concentration", {}).get("spell", ""))
	var foes_awake: int = gs._awake_ids.size()
	if sp.concentration and conc != "" and conc != sp.id:
		return 0.0   # it would end a spell already working
	match sp.kind:
		"attack":
			var avg := _avg(Spellcasting._damage_dice(h, sp, level))
			var total := 0.0
			var left := {}
			for mid in p["targets"]:
				var m: Dictionary = gs.monsters[mid]
				var hp := float(left.get(mid, int(m["hp"])))
				var pr := clampf(float(21 - (int(m["ac"]) - Spellcasting.attack_bonus(h))) / 20.0, 0.05, 0.95)
				var d := pr * minf(avg, hp)
				left[mid] = hp - d
				total += d
			return total + (3.0 if ek == "advantage_against" else 0.0)
		"auto":
			var avg := _avg(sp.damage)
			var total := 0.0
			var left := {}
			for mid in p["targets"]:
				var hp := float(left.get(mid, int(gs.monsters[mid]["hp"])))
				var d := minf(avg, hp)
				left[mid] = hp - d
				total += d
			return total
		"save":
			var who: Array = []
			for c in p["cells"]:
				var mid: String = gs.monster_at(c)
				if mid != "":
					who.append(mid)
				var hid: String = gs.player_at(c)
				if hid != "" and not sp.foes_only and ek != "spirit_guardians":
					who.append(hid)
			if p["cells"].is_empty():
				who = p["targets"]
			var avg := _avg(Spellcasting._damage_dice(h, sp, level)) if sp.damage != "" else 0.0
			var total := 0.0
			for cid in who:
				var cr: Dictionary = gs.monsters.get(cid, gs.players.get(cid, {}))
				if cr.is_empty() or int(cr["hp"]) <= 0:
					continue
				var fail := Rules.fail_chance(Resolve.save_modifier(gs, cr, sp.save), dc)
				var d := fail * avg + ((1.0 - fail) * avg / 2.0 if sp.half else 0.0)
				d = minf(d, float(cr["hp"]))
				if ek in ["condition", "sleep", "web"] and gs.monsters.has(cid):
					d += fail * minf(float(cr["hp"]), 2.0 * _avg(str(cr.get("damage", "1d6"))) + 4.0)
				if ek == "spirit_guardians":
					d *= 2.0   # it goes on hurting them round after round
				total += d * (-2.0 if gs.players.has(cid) else 1.0)
			return total
		"heal":
			var total := 0.0
			for hid in p["targets"]:
				var a: Dictionary = gs.players[hid]
				if gs.is_dying(a):
					total += 20.0
				elif int(a["hp"]) * 3 < int(a["max_hp"]):
					total += minf(_avg(sp.heal) + Spellcasting.modifier(h), float(int(a["max_hp"]) - int(a["hp"])))
			return total
		"effect":
			match ek:
				"d20_bonus":
					if sp.id == "bless" and foes_awake >= 2 and gs.round_num <= 2:
						return 3.5 * float(p["targets"].size())
				"ac_bonus":
					var t: Dictionary = gs.players[p["targets"][0]]
					if gs.foe_within_5ft(t["pos"]) != "" and foes_awake >= 2 and gs.round_num <= 2:
						return 6.0
	return 0.0


static func _avg(expr: String) -> float:
	var s := Dice.parse(expr)
	return 0.0 if s.is_empty() else int(s["count"]) * (int(s["sides"]) + 1) / 2.0 + int(s["modifier"])


## A Dragonborn's Breath Weapon (0.10.0) in place of the next attack, or {}: the aim (toward each
## awake foe in reach of a shape) that catches the most foes and no ally, worth more than the
## attack it replaces (`attack_value`), or two foes or more. Out of a fight: never.
static func breath_intent(gs: Node, h: Dictionary, attack_value: float) -> Dictionary:
	if gs.mode != "combat" or SpeciesTraits.breath_left(h) <= 0 or not gs.can_attack(h):
		return {}
	var dmg := _avg(SpeciesTraits.breath_dice(h))
	var best := {}
	var best_value := 0.0
	var best_foes := 0
	for id in SpeciesTraits.BREATHS:
		for mid in gs._awake_ids:
			var m: Dictionary = gs.monsters.get(mid, {})
			if m.is_empty() or Rules.squares_between(h["pos"], m["pos"]) > 6:
				continue
			var i := {"type": "cast", "actor": h["id"], "spell": id, "point": m["pos"]}
			var p := SpeciesTraits.breath_plan(gs, h, i)
			if not p["ok"]:
				continue
			var foes := 0
			var v := 0.0
			var allies := false
			for c in p["cells"]:
				var hid: String = gs.player_at(c)
				if hid != "" and hid != h["id"] and int(gs.players[hid]["hp"]) > 0:
					allies = true
				var fid: String = gs.monster_at(c)
				if fid != "" and gs._awake_ids.has(fid):
					foes += 1
					v += minf(dmg * 0.75, float(gs.monsters[fid]["hp"]))   # a save for half: about three quarters on average
			if allies:
				continue
			if v > best_value:
				best_value = v
				best_foes = foes
				best = i
	if best.is_empty() or (best_foes < 2 and best_value <= attack_value * 1.2):
		return {}
	return best


## Out of a fight: Mage Armor once a long rest; {} otherwise.
static func explore_cast(gs: Node, h: Dictionary) -> Dictionary:
	if not Spellcasting.is_caster(h) or int(h["hp"]) <= 0:
		return {}
	if Spellcasting.knows(h, "mage_armor") and Spellcasting.effect_of(h, "mage_armor").is_empty() and Spellcasting.lowest_slot(h, 1) > 0 \
			and Spellcasting.slots_max(h).reduce(func(a, x): return a + x, 0) >= 3:
		var i := {"type": "cast", "actor": h["id"], "spell": "mage_armor", "target": h["id"]}
		if Spellcasting.plan(gs, h, i)["ok"]:
			return i
	return {}


## A long rest before the stairs down, when it would help and the rules allow it; {} otherwise.
static func long_rest_intent(gs: Node, alive: Array) -> Dictionary:
	if Spellcasting.long_rest_problem(gs) != "":
		return {}
	for id in alive:
		var h: Dictionary = gs.players[id]
		var spent := false
		if Spellcasting.is_caster(h):
			var most := Spellcasting.slots_max(h)
			for k in most.size():
				spent = spent or int(h["slots"][k]) < most[k]
		if spent or int(h["hp"]) < int(h["max_hp"]) * 0.7 or int(h.get("hit_dice", 0)) < int(h.get("level", 1)):
			return {"type": "long_rest", "actor": alive[0]}
	return {}
