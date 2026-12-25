class_name Conditions
extends RefCounted
## STUB UNTIL T1 MERGES (0.8.0 track T1 owns this file, data/rules/conditions.json and the
## real engine; the integrator takes T1's version). Only the API the 0.8.0 tracks agreed on,
## with the conditions T3's creature traits and class features give: Prone, Poisoned,
## Paralyzed (and so Incapacitated), Grappled, Frightened, Incapacitated. Their effects are
## the SRD 5.2.1 Rules Glossary's, kept small here; T1's file reads them from data.
##
## API: apply(gs, creature, id, source := {}, duration := {}) -> bool; remove(gs, creature,
## id, source_id := ""); has(creature, id) -> bool; active(creature) -> Array; install().
## creature["conditions"]: [{id, source (an id or ""), until, owner?, rounds?, save?, next?}].
## duration: {until: "turn_end"|"turn_start"|"save_end"|"rounds"|"concentration"|"permanent",
## rounds?, save?: {ability, dc}, owner? (whose turn's start or end ends it; default the creature)}.

const NAMES := {"prone": "Prone", "poisoned": "Poisoned", "paralyzed": "Paralyzed", "grappled": "Grappled",
	"frightened": "Frightened", "incapacitated": "Incapacitated", "restrained": "Restrained", "blinded": "Blinded"}
## Conditions that include Incapacitated (SRD 5.2.1: Paralyzed includes it).
const INCAPACITATING := ["incapacitated", "paralyzed"]
const SPEED_ZERO := ["grappled", "paralyzed", "restrained"]


static func install() -> void:
	Hooks.add("d20", "conditions", _d20, 50)
	Hooks.add("turn_start", "conditions", _turn_start, 50)
	Hooks.add("turn_end", "conditions", _turn_end, 50)
	Hooks.add("combat_end", "conditions", _combat_end, 50)


## Gives `creature` condition `id` (false when it is immune or the id is unknown). source:
## who or what gives it ({id, name}); duration as above.
static func apply(gs: Node, creature: Dictionary, id: String, source: Dictionary = {}, duration: Dictionary = {}) -> bool:
	if not NAMES.has(id):
		return false
	if id in creature.get("condition_immunities", []):
		return false
	var spec = GameData.monster(str(creature.get("key", ""))) if creature.has("key") else null
	if spec != null and "condition_immunities" in spec and id in spec.condition_immunities:
		return false
	var e := {"id": id, "source": str(source.get("id", "")), "until": str(duration.get("until", "permanent"))}
	var owner := str(duration.get("owner", creature.get("id", "")))
	if e["until"] in ["turn_end", "turn_start", "rounds", "save_end"]:
		e["owner"] = owner
	if e["until"] == "rounds":
		e["rounds"] = int(duration.get("rounds", 10))
	if duration.has("save"):
		e["save"] = duration["save"]
	if e["until"] == "turn_end" and gs.mode == "combat" and gs.current_actor() == owner:
		e["next"] = true   # "until the end of its next turn", given on its own turn
	var list: Array = creature.get("conditions", [])
	for i in list.size():
		if list[i]["id"] == id and str(list[i].get("source", "")) == e["source"]:
			list[i] = e   # again from the same source: the new duration
			creature["conditions"] = list
			return true
	list.append(e)
	creature["conditions"] = list
	gs._emit("condition", {"actor": creature["id"], "condition": id, "on": true, "source": e["source"]})
	gs.add_log("combat", "%s is %s." % [_who(creature), NAMES[id]])
	return true


## Ends condition `id` on `creature` (only the one from source_id when given).
static func remove(gs: Node, creature: Dictionary, id: String, source_id: String = "") -> void:
	var list: Array = creature.get("conditions", [])
	var gone := false
	for i in range(list.size() - 1, -1, -1):
		if list[i]["id"] == id and (source_id == "" or str(list[i].get("source", "")) == source_id):
			list.remove_at(i)
			gone = true
	if not gone:
		return
	if list.is_empty():
		creature.erase("conditions")
	if not has(creature, id):
		gs._emit("condition", {"actor": creature["id"], "condition": id, "on": false})
		gs.add_log("combat", "%s is no longer %s." % [_who(creature), NAMES.get(id, id)])


static func has(creature: Dictionary, id: String) -> bool:
	for e in creature.get("conditions", []):
		if e["id"] == id or (id == "incapacitated" and e["id"] in INCAPACITATING):
			return true
	return false


## The condition ids on `creature`, in the order given.
static func active(creature: Dictionary) -> Array:
	var out: Array = []
	for e in creature.get("conditions", []):
		if not e["id"] in out:
			out.append(e["id"])
	return out


static func _who(c: Dictionary) -> String:
	return ("The " + str(c["name"])) if c.has("key") else str(c["name"])


static func _source_of(c: Dictionary, id: String) -> String:
	for e in c.get("conditions", []):
		if e["id"] == id:
			return str(e.get("source", ""))
	return ""


static func _d20(gs: Node, t: Dictionary) -> void:
	var roller: Dictionary = t["roller"]
	var target: Dictionary = t.get("target", {})
	if not roller.has("conditions") and not target.has("conditions"):
		return
	match str(t["test"]):
		"attack":
			for id in ["poisoned", "prone", "frightened", "restrained", "blinded"]:
				if has(roller, id):
					t["disadvantage"].append(NAMES[id])
			if has(roller, "grappled") and _source_of(roller, "grappled") != str(target.get("id", "")):
				t["disadvantage"].append("Grappled")
			if not target.is_empty():
				var near := Rules.squares_between(t.get("from", roller.get("pos", Vector2i.ZERO)), target["pos"]) <= 1
				if has(target, "paralyzed") or has(target, "restrained"):
					t["advantage"].append("target %s" % ("Paralyzed" if has(target, "paralyzed") else "Restrained"))
				if has(target, "prone"):
					(t["advantage"] if near else t["disadvantage"]).append("target Prone")
				if has(target, "paralyzed") and near:
					t["auto_crit"] = "Paralyzed, within 5 ft"
		"save":
			if has(roller, "paralyzed") and str(t["ability"]) in ["str", "dex"]:
				t["auto_fail"] = "Paralyzed"
		"check":
			for id in ["poisoned", "frightened"]:
				if has(roller, id):
					t["disadvantage"].append(NAMES[id])
		"initiative":
			if has(roller, "incapacitated"):
				t["disadvantage"].append("Incapacitated")


static func _turn_start(gs: Node, ctx: Dictionary) -> void:
	var c: Dictionary = ctx["creature"]
	var id := str(ctx["actor"])
	_expire(gs, id, "turn_start")
	if not c.has("conditions"):
		return
	if has(c, "incapacitated"):
		ctx["skip"] = "%s (%s)" % ["Paralyzed" if has(c, "paralyzed") else "Incapacitated", _who(c)]
		gs.add_log("combat", "%s can't act." % _who(c))
	if ctx["hero"]:
		for sid in SPEED_ZERO:
			if has(c, sid):
				c["moves_left"] = 0


static func _turn_end(gs: Node, ctx: Dictionary) -> void:
	var id := str(ctx["actor"])
	_expire(gs, id, "turn_end")
	var c: Dictionary = ctx["creature"]
	for e in c.get("conditions", []).duplicate():
		if str(e.get("until", "")) == "save_end" and e.has("save"):
			var r := Resolve.saving_throw(gs, c, str(e["save"]["ability"]), int(e["save"]["dc"]))
			if r["success"]:
				remove(gs, c, str(e["id"]), str(e.get("source", "")))


## Ends every condition whose owner is `actor` and that lasts until `when` ("rounds": one
## round less at the end of the owner's turn).
static func _expire(gs: Node, actor: String, when: String) -> void:
	var list: Array = gs.players.values()
	for mid in gs._awake_ids:   # the awake: a sleeping creature's conditions wait
		list.append(gs.monsters[mid])
	for c in list:
		if not c.has("conditions"):
			continue
		for e in c["conditions"].duplicate():
			if str(e.get("owner", "")) != actor:
				continue
			var until := str(e["until"])
			if until == when:
				if e.get("next", false):
					e["next"] = false
					continue
				remove(gs, c, str(e["id"]), str(e.get("source", "")))
			elif until == "rounds" and when == "turn_end":
				e["rounds"] = int(e.get("rounds", 1)) - 1
				if int(e["rounds"]) <= 0:
					remove(gs, c, str(e["id"]), str(e.get("source", "")))


static func _combat_end(gs: Node, _ctx: Dictionary) -> void:
	for group in [gs.players, gs.monsters]:
		for cid in group.keys():
			var c: Dictionary = group[cid]
			for e in c.get("conditions", []).duplicate():
				if str(e["until"]) != "permanent" or str(e["id"]) in ["prone", "grappled"]:
					remove(gs, c, str(e["id"]), str(e.get("source", "")))
