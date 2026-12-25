class_name Conditions
extends RefCounted
## STUB UNTIL T1 MERGES (0.8.0 track T1 owns this file and data/rules/conditions.json).
## The integrator takes T1's file; this one implements only T1's agreed API and the few
## effects the spells of track T2 (scripts/core/spellcasting.gd) need, so T2's tests and bot
## playtests run before T1 lands:
##   apply(gs, creature, id, source := {}, duration := {}) -> bool
##   remove(gs, creature, id, source_id := "")
##   has(creature, id) -> bool
##   active(creature) -> Array
##   install()
## duration: {until: "turn_end" | "turn_start" | "save_end" | "rounds" | "concentration" |
## "permanent", rounds?, save?: {ability, dc}, owner?}; a creature's conditions are its
## "conditions" list of {id, source, duration}.
## The effects here (SRD 5.2.1 Rules Glossary, the conditions' entries), a subset of T1's:
## Incapacitated, Paralyzed, Unconscious: the turn passes (no action, Bonus Action, Reaction
## or move); attacks against Paralyzed, Unconscious or Restrained creatures have Advantage
## and a Paralyzed or Unconscious creature's Strength and Dexterity saves fail; a hit from
## within 5 feet on a Paralyzed or Unconscious creature is a Critical Hit; Restrained:
## Disadvantage on its attacks and Dexterity saves, Speed 0; Poisoned: Disadvantage on attack
## rolls and ability checks.

const SKIPS_TURN := ["incapacitated", "paralyzed", "unconscious"]
const ATTACKED_WITH_ADVANTAGE := ["paralyzed", "unconscious", "restrained"]
const AUTO_FAIL_STR_DEX := ["paralyzed", "unconscious"]
const CRIT_WITHIN_5FT := ["paralyzed", "unconscious"]
const ATTACKS_WITH_DISADVANTAGE := ["restrained", "poisoned"]
const SPEED_ZERO := ["restrained", "paralyzed", "unconscious", "grappled"]


static func apply(gs: Node, creature: Dictionary, id: String, source: Dictionary = {}, duration: Dictionary = {}) -> bool:
	if creature.is_empty() or creature.get("dead", false):
		return false
	var who := ("The %s" % creature.get("name", "?")) if gs.monsters.has(creature.get("id", "")) else str(creature.get("name", "?"))
	if id in creature.get("condition_immunities", []):
		gs._emit("condition_immune", {"actor": creature.get("id", ""), "condition": id, "source": str(source.get("id", ""))})
		gs.add_log("combat", "%s can't be %s." % [who, id])
		return false
	if not creature.has("conditions"):
		creature["conditions"] = []
	for c in creature["conditions"]:
		if str(c["id"]) == id and str(c.get("source", {}).get("id", "")) == str(source.get("id", "")):
			c["duration"] = duration.duplicate(true)
			return true
	var had := has(creature, id)
	creature["conditions"].append({"id": id, "source": source.duplicate(true), "duration": duration.duplicate(true)})
	if not had:
		gs._emit("condition_on", {"actor": creature.get("id", ""), "condition": id, "source": str(source.get("id", "")), "until": str(duration.get("until", "permanent"))})
		gs.add_log("combat", "%s is %s%s." % [who, id.capitalize(), (" (%s)" % source["name"]) if str(source.get("name", "")) != "" else ""])
	return true


static func remove(gs: Node, creature: Dictionary, id: String, source_id: String = "") -> void:
	var list: Array = creature.get("conditions", [])
	for i in range(list.size() - 1, -1, -1):
		var c: Dictionary = list[i]
		if str(c["id"]) == id and (source_id == "" or str(c.get("source", {}).get("id", "")) == source_id):
			list.remove_at(i)
			if not has(creature, id):
				gs._emit("condition_off", {"actor": creature.get("id", ""), "condition": id, "source": source_id})
	if list.is_empty():
		creature.erase("conditions")


## Paralyzed and Unconscious include Incapacitated (SRD 5.2.1), as T1's engine says.
static func has(creature: Dictionary, id: String) -> bool:
	for c in creature.get("conditions", []):
		if str(c["id"]) == id or (id == "incapacitated" and str(c["id"]) in ["paralyzed", "unconscious"]):
			return true
	return false


static func active(creature: Dictionary) -> Array:
	var out: Array = []
	for c in creature.get("conditions", []):
		if not (str(c["id"]) in out):
			out.append(str(c["id"]))
	return out


static func _any(creature: Dictionary, ids: Array) -> String:
	for c in creature.get("conditions", []):
		if str(c["id"]) in ids:
			return str(c["id"])
	return ""


## Speed 0 from a condition (Restrained, Paralyzed, Unconscious, Grappled).
static func speed_zero(creature: Dictionary) -> bool:
	return _any(creature, SPEED_ZERO) != ""


static func install() -> void:
	Hooks.add("d20", "conditions", _d20, 50)
	Hooks.add("turn_start", "conditions", _turn_start, 50)
	Hooks.add("turn_end", "conditions", _turn_end, 150)


static func _d20(_gs: Node, t: Dictionary) -> void:
	var roller: Dictionary = t.get("roller", {})
	match str(t["test"]):
		"attack":
			var target: Dictionary = t.get("target", {})
			var c := _any(target, ATTACKED_WITH_ADVANTAGE)
			if c != "":
				t["advantage"].append("the target is %s" % c)
			var own := _any(roller, ATTACKS_WITH_DISADVANTAGE)
			if own != "":
				t["disadvantage"].append(own)
			if _any(target, CRIT_WITHIN_5FT) != "" and target.has("pos") and Rules.squares_between(t.get("from", roller.get("pos", Vector2i.ZERO)), target["pos"]) <= 1:
				t["auto_crit"] = "a hit within 5 ft on a %s creature" % _any(target, CRIT_WITHIN_5FT)
		"save":
			if str(t.get("ability", "")) in ["str", "dex"]:
				var c := _any(roller, AUTO_FAIL_STR_DEX)
				if c != "":
					t["auto_fail"] = c
				elif str(t["ability"]) == "dex" and has(roller, "restrained"):
					t["disadvantage"].append("restrained")
		"check":
			if has(roller, "poisoned"):
				t["disadvantage"].append("poisoned")


static func _turn_start(gs: Node, ctx: Dictionary) -> void:
	var cr: Dictionary = ctx["creature"]
	var id := str(ctx["actor"])
	_expire(gs, id, "turn_start")
	var c := _any(cr, SKIPS_TURN)
	if c != "" and ctx.get("acting", true):
		ctx["skip"] = "%s is %s" % [cr.get("name", id), c]
		gs.add_log("combat", "%s%s is %s and can't act." % ["The " if gs.monsters.has(id) else "", cr.get("name", id), c])


static func _turn_end(gs: Node, ctx: Dictionary) -> void:
	var cr: Dictionary = ctx["creature"]
	var id := str(ctx["actor"])
	_expire(gs, id, "turn_end")
	var list: Array = cr.get("conditions", [])
	for i in range(list.size() - 1, -1, -1):
		if i >= list.size():
			continue
		var c: Dictionary = list[i]
		var d: Dictionary = c.get("duration", {})
		match str(d.get("until", "")):
			"save_end":
				var sv: Dictionary = d.get("save", {})
				var r := Resolve.saving_throw(gs, cr, str(sv.get("ability", "con")), int(sv.get("dc", 10)), {"with": str(c["id"])})
				if r["success"]:
					remove(gs, cr, str(c["id"]), str(c.get("source", {}).get("id", "")))
			"rounds":
				d["rounds"] = int(d.get("rounds", 1)) - 1
				if int(d["rounds"]) <= 0:
					remove(gs, cr, str(c["id"]), str(c.get("source", {}).get("id", "")))


## Ends conditions whose duration runs "until" this point of `owner_id`'s turn (the owner is
## the creature that caused it, or the creature itself when none is named).
static func _expire(gs: Node, owner_id: String, point: String) -> void:
	for pool in [gs.players, gs.monsters]:
		for cid in pool.keys():
			var cr: Dictionary = pool[cid]
			var list: Array = cr.get("conditions", [])
			for i in range(list.size() - 1, -1, -1):
				if i >= list.size():
					continue
				var d: Dictionary = list[i].get("duration", {})
				if str(d.get("until", "")) == point and str(d.get("owner", cid)) == owner_id:
					remove(gs, cr, str(list[i]["id"]), str(list[i].get("source", {}).get("id", "")))
