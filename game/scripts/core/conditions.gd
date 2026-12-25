class_name Conditions
extends RefCounted
## The conditions engine (SRD 5.2.1 Rules Glossary, Conditions): Prone, Poisoned,
## Frightened, Grappled, Restrained, Incapacitated, Paralyzed, Unconscious, Blinded,
## Invisible. Each condition is data (data/rules/conditions.json): a list of effect flags this
## file knows how to play (Advantage or Disadvantage on attacks by and against, Speed 0,
## automatic failure of saves, critical hits within 5 ft, no actions or reactions...). The
## API others code against (docs/ARCHITECTURE.md, "Conditions"):
##
##   Conditions.apply(gs, creature, id, source := {}, duration := {}) -> bool
##   Conditions.remove(gs, creature, id, source_id := "") -> void
##   Conditions.has(creature, id) -> bool        # also through another (Paralyzed is Incapacitated)
##   Conditions.active(creature) -> Array        # its own: [{id, source: {id, name}, duration}]
##   Conditions.install()                        # its Hooks providers (Hooks.install() calls it)
##
## creature["conditions"] holds the entries (absent when none, so older snapshots and hashes
## stay as they were). A duration is {until: "turn_end" | "turn_start" | "save_end" | "rounds" |
## "concentration" | "permanent", rounds?, save?: {ability, dc}, owner?: actor id}:
## - turn_end / turn_start: at the end / start of the owner's next turn (owner: the creature
##   itself unless given; applied during the owner's own turn, "the end of its next turn" is
##   not this one's end unless the duration says this_turn: true);
## - rounds: N rounds, counted down at the start of each of the owner's turns (owner: the
##   source creature, else the creature itself);
## - save_end: until a save succeeds; any duration with `save` also repeats the save at the
##   end of each of the creature's turns (SRD 5.2.1: "repeats the save at the end of each of
##   its turns"), so Hold Person is {until: "concentration", save: {ability: "wis", dc: 13}};
## - concentration: while the owner (the source unless given) concentrates; its spell ends it
##   with remove_from_source();
## - permanent: until removed.
## Turn-based durations (turn_end, turn_start, rounds, save_end, or any with a save) end when
## the fight ends: the next rounds of a fight are the only clock the game has. Applied
## outside a fight, they wait for the next one. Everything here that changes state is called
## from GameState's resolution (or a hook provider it called) with GameState as `gs`.

## The source of the Unconscious condition of a hero at 0 HP (SRD 5.2.1 Playing the Game,
## Dropping to 0 Hit Points: Unconscious until it regains any Hit Points).
const DYING := {"id": "dying", "name": "0 Hit Points"}
const UNTIL: Array[String] = ["turn_end", "turn_start", "save_end", "rounds", "concentration", "permanent"]
const TURN_BASED: Array[String] = ["turn_end", "turn_start", "save_end", "rounds"]
const _NONE: Array = []

## Watchers: told when a creature gains or loses a condition (also one given through another).
## id -> [order, Callable(gs, creature: Dictionary, condition_id: String, on: bool)].
static var _watchers := {}


# --- the API -------------------------------------------------------------------------------

## Gives `creature` the condition `id` from `source` (a creature, a trap, a spell: anything
## with an "id" and a "name"; {} for none) for `duration` (shape above; {} is permanent).
## Returns false when nothing changed hands: an unknown condition, a fallen creature, or
## one immune to it (its stat block's condition immunities: it says so, condition_immune).
## A condition doesn't stack with itself: a second source adds an entry of its own (each
## lasts its own time), the same source again replaces its entry; condition_on is emitted
## only when the creature didn't have it already.
static func apply(gs: Node, creature: Dictionary, id: String, source: Dictionary = {}, duration: Dictionary = {}) -> bool:
	var spec: GameData.ConditionSpec = GameData.condition(id)
	if spec == null or creature.is_empty() or creature.get("dead", false) or (not _is_hero(gs, creature) and int(creature.get("hp", 1)) <= 0):
		return false
	var name := _who(gs, creature)
	if id in immunities(creature):
		gs._emit("condition_immune", {"actor": creature.get("id", ""), "condition": id, "source": str(source.get("id", ""))})
		gs.add_log("combat", "%s can't be %s." % [name, spec.name.to_lower()])
		return false
	var before := effective(creature)
	var e := entry(id, source, duration, creature)
	var d: Dictionary = e["duration"]
	if str(d["until"]) == "rounds" and not duration.has("owner") and _find(gs, str(d["owner"])).is_empty():
		d["owner"] = str(creature.get("id", ""))   # no creature as the source: its own turns count the rounds
	if str(d["until"]) == "turn_end" and gs.mode == "combat" and gs.current_actor() == str(d.get("owner", "")) and not d.get("this_turn", false):
		d["wait"] = 1   # "until the end of its next turn", given on its own turn: not this turn's end
	var list: Array = creature.get("conditions", [])
	for i in range(list.size() - 1, -1, -1):
		if list[i]["id"] == id and str(list[i]["source"]["id"]) == str(e["source"]["id"]):
			list.remove_at(i)
	list.append(e)
	creature["conditions"] = list
	if not before.has(id):
		var ev := {"actor": creature.get("id", ""), "condition": id, "source": str(e["source"]["id"]), "until": str(d["until"])}
		gs._emit("condition_on", ev)
		if not is_same(source, DYING) and str(e["source"]["id"]) != DYING["id"]:
			var from := str(e["source"].get("name", ""))
			var how := duration_text(gs, creature, d)
			gs.add_log("combat", "%s is %s%s%s." % [name, spec.name, (" (%s)" % from) if from != "" else "", (", " + how) if how != "" else ""])
	_side_effects(gs, creature, before)
	return true


## Ends condition `id` on `creature`: every entry of it, or only the one from `source_id`.
## condition_off is emitted when the creature no longer has it. What the condition leaves
## behind stays (Unconscious leaves the creature Prone).
static func remove(gs: Node, creature: Dictionary, id: String, source_id: String = "") -> void:
	var list = creature.get("conditions")
	if typeof(list) != TYPE_ARRAY or list.is_empty():
		return
	var before := effective(creature)
	var gone: Array = []
	for i in range(list.size() - 1, -1, -1):
		if list[i]["id"] == id and (source_id == "" or str(list[i]["source"]["id"]) == source_id):
			gone.append(list[i])
			list.remove_at(i)
	if gone.is_empty():
		return
	var spec: GameData.ConditionSpec = GameData.condition(id)
	if spec != null and not _owns(list, id):
		for left in spec.leaves:   # SRD 5.2.1 Unconscious: "When this condition ends, you remain Prone"
			if not _owns(list, left) and not (left in immunities(creature)):
				list.append(entry(left, gone[0]["source"], {}, creature))
	if list.is_empty():
		creature.erase("conditions")
	if not has(creature, id):
		var src := str(gone[0]["source"]["id"])
		gs._emit("condition_off", {"actor": creature.get("id", ""), "condition": id, "source": src})
		if src != DYING["id"] and spec != null:
			gs.add_log("combat", "%s is no longer %s." % [_who(gs, creature), spec.name])
	_side_effects(gs, creature, before)


## Whether `creature` has condition `id`, its own or given by another it has (a Paralyzed
## or Unconscious creature is Incapacitated; an Unconscious one is Prone). Pure.
static func has(creature: Dictionary, id: String) -> bool:
	var list = creature.get("conditions")
	if list == null or list.is_empty():
		return false
	for e in list:
		if e["id"] == id:
			return true
	for e in list:
		var spec: GameData.ConditionSpec = GameData.conditions.get(e["id"])
		if spec != null and id in spec.includes and not (id in immunities(creature)):
			return true
	return false


## The creature's own entries, oldest first: [{id, source: {id, name}, duration}] (copies).
static func active(creature: Dictionary) -> Array:
	var list = creature.get("conditions")
	if list == null:
		return []
	return (list as Array).duplicate(true)


## Adds this module's providers (docs/ARCHITECTURE.md, Hook points): the d20 sources, turn
## start (durations, Incapacitated skips the turn, Speed 0, standing up), turn end
## (durations, saves to end), and the end of a fight.
static func install() -> void:
	Hooks.add("d20", "conditions", _on_d20, 50, _wants_d20)
	Hooks.add("turn_start", "conditions", _on_turn_start, 50)
	Hooks.add("turn_end", "conditions", _on_turn_end, 50)
	Hooks.add("combat_end", "conditions", _on_combat_end, 50)


# --- more for other modules ----------------------------------------------------------------

## The d20 provider's gate (Hooks.add needs): a roll it could change has a roller or target
## with conditions, or is a save against a condition (Dwarven Resilience, Brave).
static func _wants_d20(kind: String, roller: Dictionary, target: Dictionary, _attack: String, more: Dictionary) -> bool:
	return roller.has("conditions") or target.has("conditions") or (kind == "save" and str(more.get("against", "")) != "")


## A stored entry, the shape creature["conditions"] holds: the source cut down to {id, name},
## the duration checked (an unknown `until` is permanent; rounds 1-100; a save needs an
## ability and a DC 1-30; owner defaults as the header says).
static func entry(id: String, source: Dictionary, duration: Dictionary, creature: Dictionary = {}) -> Dictionary:
	var src := {"id": str(source.get("id", "")), "name": str(source.get("name", ""))}
	var until := str(duration.get("until", "permanent"))
	if not until in UNTIL:
		until = "permanent"
	var d := {"until": until}
	if until == "rounds":
		d["rounds"] = clampi(int(duration.get("rounds", 1)), 1, 100)
	var sv = duration.get("save")
	if typeof(sv) == TYPE_DICTIONARY and str(sv.get("ability", "")) in Rules.ABILITIES:
		d["save"] = {"ability": str(sv["ability"]), "dc": clampi(int(sv.get("dc", 10)), 1, 30)}
	elif until == "save_end":
		d["save"] = {"ability": "con", "dc": 10}
	var owner := str(duration.get("owner", ""))
	if owner == "" and until in ["rounds", "concentration"] and src["id"] != "" and src["id"] != DYING["id"]:
		owner = src["id"]
	if owner == "":
		owner = str(creature.get("id", ""))
	if until != "permanent":
		d["owner"] = owner
	if duration.get("this_turn", false):
		d["this_turn"] = true
	return {"id": id, "source": src, "duration": d}


## Tells `fn(gs, creature, condition_id, on)` whenever a creature gains (on true) or loses a
## condition, also one given through another (Paralyzed brings Incapacitated). Spellcasting
## watches Incapacitated to end Concentration. Watchers run in (order, id) order.
static func watch(id: String, fn: Callable, order: int = 100) -> void:
	_watchers[id] = [order, fn]


static func unwatch(id: String) -> void:
	_watchers.erase(id)


## Ends every condition `source_id` gave (on every creature), or only those lasting `until`
## ("concentration": the caster's spell ended).
static func remove_from_source(gs: Node, source_id: String, until: String = "") -> void:
	for c in _creatures(gs, true):   # asleep ones too (a Sleep spell's)
		for e in active(c):
			if str(e["source"]["id"]) == source_id and (until == "" or str(e["duration"]["until"]) == until):
				remove(gs, c, str(e["id"]), source_id)


## A creature left the game (fell, or its player left): conditions that need it end (a
## grapple whose grappler is gone; durations it owned: "until the start of its next turn"
## never comes, so it ends now, as does what lasts while it concentrates). Rounds it counted
## go on, counted on the turns of the creature that has the condition.
static func source_gone(gs: Node, id: String) -> void:
	for c in _creatures(gs):
		if str(c.get("id", "")) == id:
			continue
		for e in active(c):
			var spec: GameData.ConditionSpec = GameData.conditions.get(e["id"])
			var d: Dictionary = e["duration"]
			var owned := str(d.get("owner", "")) == id
			if owned and str(d["until"]) == "rounds":
				for x in c["conditions"]:
					if x["id"] == e["id"] and str(x["source"]["id"]) == str(e["source"]["id"]):
						x["duration"]["owner"] = str(c.get("id", ""))
				continue
			var by_source := str(e["source"]["id"]) == id and spec != null and spec.has("ends_if_source_incapacitated")
			if by_source or (owned and str(d["until"]) in ["turn_start", "turn_end", "concentration"]):
				remove(gs, c, str(e["id"]), str(e["source"]["id"]))


## Conditions creature `c` is immune to: its own `condition_immunities`, else its stat block's.
static func immunities(c: Dictionary) -> Array:
	var v = Resolve.defense(c, "condition_immunities")
	return v if v is Array else _NONE


## id -> the entry giving it, for every condition the creature has (its own first, then those
## its conditions include). Pure.
static func effective(c: Dictionary) -> Dictionary:
	var out := {}
	var list = c.get("conditions")
	if list == null or list.is_empty():
		return out
	for e in list:
		if not out.has(e["id"]):
			out[e["id"]] = e
	for e in list:
		var spec: GameData.ConditionSpec = GameData.conditions.get(e["id"])
		if spec == null:
			continue
		for inc in spec.includes:
			if not out.has(inc) and not (inc in immunities(c)):
				out[inc] = e
	return out


## Whether any condition the creature has sets effect `flag`. Pure.
static func flag(c: Dictionary, flag_name: String) -> bool:
	if not c.has("conditions"):
		return false
	for id in effective(c):
		var spec: GameData.ConditionSpec = GameData.conditions.get(id)
		if spec != null and spec.has(flag_name):
			return true
	return false


## The names of the conditions that set `flag_name`, joined ("Paralyzed"), or "".
static func why(c: Dictionary, flag_name: String) -> String:
	var names := PackedStringArray()
	if c.has("conditions"):
		for e in c["conditions"]:
			var spec: GameData.ConditionSpec = GameData.conditions.get(e["id"])
			if spec == null or spec.name in names:
				continue
			if spec.has(flag_name):
				names.append(spec.name)
			else:
				for inc in spec.includes:
					var s2: GameData.ConditionSpec = GameData.conditions.get(inc)
					if s2 != null and s2.has(flag_name) and not spec.name in names:
						names.append(spec.name)
	return ", ".join(names)


## SRD 5.2.1: Speed 0 (Grappled, Restrained, Paralyzed, Unconscious), and it can't increase.
static func speed_zero(c: Dictionary) -> bool:
	return flag(c, "speed_zero")


## The creature's Speed in squares now: 0 with Speed 0, else its own.
static func speed(c: Dictionary) -> int:
	return 0 if speed_zero(c) else int(c.get("speed", GameData.balance.speed_tiles))


## Incapacitated (also through Paralyzed and Unconscious): no actions, no Bonus Actions.
static func can_act(c: Dictionary) -> bool:
	return not flag(c, "no_actions")


## No Reactions while Incapacitated: no Opportunity Attacks, no Uncanny Dodge.
static func can_react(c: Dictionary) -> bool:
	return not flag(c, "no_reactions")


## Whether `watcher` can see `target` for rules that ask (Opportunity Attacks, Uncanny Dodge,
## Disadvantage on ranged attacks next to a foe): not Blinded, the target not Invisible.
## Line of sight is the caller's (GameState.can_see). Pure.
static func sees(watcher: Dictionary, target: Dictionary) -> bool:
	return not flag(watcher, "cant_see") and not flag(target, "unseen")


## Before `c` takes one step (a hero's move intent): false when it can't (Speed 0; Prone in a
## fight without half its Speed left to stand; a step closer to the source of its fear).
## Prone: standing up spends half its Speed (round down) in a fight (moves_left), nothing
## outside one, and ends the condition. A refusal is logged.
static func before_move(gs: Node, c: Dictionary, to: Vector2i) -> bool:
	if not c.has("conditions"):
		return true
	if speed_zero(c):
		gs.add_log("system", "%s can't move (%s)." % [_who(gs, c), why(c, "speed_zero")])
		return false
	if has(c, "prone"):
		if gs.mode == "combat":
			var half := _stand_cost(c)
			if int(c.get("moves_left", 0)) < half + 1:
				gs.add_log("system", "%s is Prone and hasn't the movement left to stand and step." % _who(gs, c))
				return false
			c["moves_left"] = int(c["moves_left"]) - half
		stand_up(gs, c)
	return may_step(gs, c, to)


## Whether `c` may step to `to` (Frightened: it can't willingly move closer to the source of
## its fear, while that source is there). A creature's step loop asks this too.
static func may_step(gs: Node, c: Dictionary, to: Vector2i) -> bool:
	if not c.has("conditions"):
		return true
	for id in effective(c):
		var spec: GameData.ConditionSpec = GameData.conditions.get(id)
		if spec == null or not spec.has("cant_approach_source"):
			continue
		var src := _find(gs, str(effective(c)[id]["source"]["id"]))
		if src.is_empty():
			continue
		var p: Vector2i = src["pos"]
		if Rules.squares_between(to, p) < Rules.squares_between(c["pos"], p):
			if _is_hero(gs, c):
				gs.add_log("system", "%s can't move closer to %s (%s)." % [_who(gs, c), _who(gs, src), spec.name])
			return false
	return true


## The squares a creature may walk this turn (GameState._monster_turn): 0 with Speed 0, its
## Speed less what standing up cost it this turn (turn_start stood it up).
static func steps_for_turn(c: Dictionary) -> int:
	if not c.has("conditions") and not c.has("stood_up"):
		return int(c["speed"])
	return maxi(0, speed(c) - int(c.get("stood_up", 0)))


## Ends Prone (the creature rights itself): emits condition_off and logs "gets up".
static func stand_up(gs: Node, c: Dictionary) -> void:
	var list = c.get("conditions")
	if list == null:
		return
	var had := false
	for i in range(list.size() - 1, -1, -1):
		if list[i]["id"] == "prone":
			list.remove_at(i)
			had = true
	if not had:
		return
	if list.is_empty():
		c.erase("conditions")
	gs._emit("condition_off", {"actor": c.get("id", ""), "condition": "prone", "source": "", "stood": true})
	gs.add_log("combat", "%s gets up%s." % [_who(gs, c), " (half its movement)" if gs.mode == "combat" else ""])


## For tooltips and the sheet: one line per condition the creature has of its own,
## [{id, name, rule, icon, color, source, until: "until the end of its next turn" or ""}].
static func describe(gs: Node, c: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	for e in c.get("conditions", _NONE):
		if seen.has(e["id"]):
			continue
		seen[e["id"]] = true
		var spec: GameData.ConditionSpec = GameData.conditions.get(e["id"])
		if spec == null:
			continue
		out.append({"id": spec.id, "name": spec.name, "rule": spec.rule, "icon": spec.icon, "color": spec.color,
			"source": str(e["source"].get("name", "")), "until": duration_text(gs, c, e["duration"])})
	return out


## A duration in words: "until the end of its next turn", "3 rounds, Con save DC 10 at the
## end of each of its turns", "while Mira concentrates", "until it regains HP", "".
static func duration_text(gs: Node, c: Dictionary, d: Dictionary) -> String:
	var owner := str(d.get("owner", ""))
	var other := {} if owner == "" or owner == str(c.get("id", "")) else _find(gs, owner)
	var whose := "its" if other.is_empty() else _possessive(_who(gs, other, false))
	var text := ""
	match str(d.get("until", "permanent")):
		"turn_end":
			text = "until the end of %s %sturn" % [whose, "" if d.get("this_turn", false) else "next "]
		"turn_start":
			text = "until the start of %s next turn" % whose
		"rounds":
			var n := int(d.get("rounds", 1))
			text = "%d round%s" % [n, "" if n == 1 else "s"]
		"concentration":
			text = "while %s concentrates" % ("its caster" if other.is_empty() else _who(gs, other, false))
		"save_end":
			text = "until it saves"
	var sv = d.get("save")
	if typeof(sv) == TYPE_DICTIONARY:
		var save := "%s save DC %d at the end of each of its turns" % [str(sv["ability"]).capitalize(), int(sv["dc"])]
		text = save if text == "until it saves" else ((text + ", " + save) if text != "" else save)
	return text


# --- the hook providers --------------------------------------------------------------------

## "d20" (pure): Advantage and Disadvantage, automatic failures and critical hits from the
## conditions of the roller and, for an attack, of its target (SRD 5.2.1 Rules Glossary, each
## condition's entry); species Advantage on saves against a condition (`against`).
static func _on_d20(gs: Node, t: Dictionary) -> void:
	var roller: Dictionary = t["roller"]
	match str(t["test"]):
		"attack":
			var target: Dictionary = t["target"]
			if not roller.has("conditions") and not target.has("conditions"):
				return
			_attack_sources(gs, t, roller, target)
		"save":
			var against := str(t.get("against", ""))
			if against != "" and _is_hero(gs, roller) and Character.save_advantage_against(roller, against):
				var sp: GameData.SpeciesSpec = GameData.species.get(str(roller.get("species", "")))
				t["advantage"].append("%s, against %s" % [sp.name, GameData.conditions[against].name])
			if not roller.has("conditions"):
				return
			var ability := str(t["ability"])
			for id in effective(roller):
				var spec: GameData.ConditionSpec = GameData.conditions.get(id)
				if spec == null:
					continue
				if ability in spec.effects.get("auto_fail_saves", _NONE) and str(t["auto_fail"]) == "":
					t["auto_fail"] = spec.name
				if ability in spec.effects.get("save_disadvantage", _NONE):
					t["disadvantage"].append(spec.name)
		"check":
			if not roller.has("conditions"):
				return
			var e := effective(roller)
			for id in e:
				var spec: GameData.ConditionSpec = GameData.conditions.get(id)
				if spec == null:
					continue
				var mode := str(spec.effects.get("checks", ""))
				if mode != "" and (not spec.has("while_source_seen") or _source_seen(gs, roller, e[id])):
					t["advantage" if mode == "advantage" else "disadvantage"].append(spec.name)
				if spec.has("auto_fail_sight_checks") and str(t.get("skill", "")) in GameData.sight_checks and str(t["auto_fail"]) == "":
					t["auto_fail"] = spec.name
		"initiative":
			if not roller.has("conditions"):
				return
			for id in effective(roller):
				var spec: GameData.ConditionSpec = GameData.conditions.get(id)
				var mode := str(spec.effects.get("initiative", "")) if spec != null else ""
				if mode != "":
					t["advantage" if mode == "advantage" else "disadvantage"].append(spec.name)


static func _attack_sources(gs: Node, t: Dictionary, roller: Dictionary, target: Dictionary) -> void:
	var from: Vector2i = t.get("from", roller.get("pos", Vector2i.ZERO))
	var near := target.has("pos") and Rules.squares_between(from, target["pos"]) <= 1
	if roller.has("conditions"):
		var e := effective(roller)
		for id in e:
			var spec: GameData.ConditionSpec = GameData.conditions.get(id)
			var mode := str(spec.effects.get("attacks_by", "")) if spec != null else ""
			if mode == "":
				continue
			if spec.has("while_source_seen") and not _source_seen(gs, roller, e[id]):
				continue
			if spec.has("except_against_source") and str(e[id]["source"]["id"]) == str(target.get("id", "")):
				continue
			t["advantage" if mode == "advantage" else "disadvantage"].append(spec.name)
	if target.has("conditions"):
		for id in effective(target):
			var spec: GameData.ConditionSpec = GameData.conditions.get(id)
			if spec == null:
				continue
			var reason := "%s target" % spec.name
			for key in ["attacks_against", "against_within_5ft" if near else "against_beyond_5ft"]:
				var mode := str(spec.effects.get(key, ""))
				if mode != "":
					t["advantage" if mode == "advantage" else "disadvantage"].append(reason)
			if near and spec.has("crit_within_5ft") and str(t["auto_crit"]) == "":
				t["auto_crit"] = "%s within 5 ft" % reason


## "turn_start": durations that end at the start of this actor's turn, rounds it owns count
## down, grapples that no longer hold end; then, if the creature acts: Incapacitated skips
## the turn, Speed 0 leaves a hero no movement, a Prone creature stands up (half its Speed).
static func _on_turn_start(gs: Node, ctx: Dictionary) -> void:
	if not ctx.has("creature"):
		return
	var actor := str(ctx["actor"])
	_tick(gs, actor, "turn_start")
	var c: Dictionary = ctx["creature"]
	if not c.has("conditions") or not ctx.get("acting", true):
		return
	if not can_act(c):
		ctx["skip"] = why(c, "no_actions")
		gs.add_log("combat", "%s can't act this turn (%s)." % [_who(gs, c), ctx["skip"]])
		return
	var hero := bool(ctx.get("hero", false))
	if speed_zero(c):
		if hero:
			c["moves_left"] = 0
	elif has(c, "prone"):
		var half := _stand_cost(c)
		if hero:
			c["moves_left"] = maxi(0, int(c.get("moves_left", 0)) - half)
		else:
			c["stood_up"] = half
		stand_up(gs, c)


## "turn_end": durations that end at the end of this actor's turn; the creature's saves to
## end its conditions (one roll per entry with a save, oldest first: condition_save).
static func _on_turn_end(gs: Node, ctx: Dictionary) -> void:
	if not ctx.has("creature"):
		return
	var actor := str(ctx["actor"])
	var c: Dictionary = ctx["creature"]
	c.erase("stood_up")
	_tick(gs, actor, "turn_end")
	if not c.has("conditions"):
		return
	for e in active(c):
		var sv = e["duration"].get("save")
		if typeof(sv) != TYPE_DICTIONARY or not _has_entry(c, e):
			continue
		var spec: GameData.ConditionSpec = GameData.conditions[e["id"]]
		var ability := str(sv["ability"])
		var dc := int(sv["dc"])
		var r := Resolve.saving_throw(gs, c, ability, dc, {"against": str(e["id"]), "with": "condition", "source": _find(gs, str(e["source"]["id"]))})
		var ev := {"actor": c.get("id", ""), "condition": e["id"], "ability": ability, "dc": dc, "natural": r["natural"],
			"modifier": r["modifier"], "total": r["total"], "success": r["success"]}
		Resolve.add_save_keys(ev, r, {})
		gs._emit("condition_save", ev)
		gs.add_log("roll", "%s tries to shake off %s: %s save%s %d%+d = %d vs DC %d, %s." % [_who(gs, c), spec.name,
			Rules.ABILITY_NAMES.get(ability, ability), Resolve.save_words(r), r["natural"], r["modifier"], r["total"], dc,
			"SUCCESS" if r["success"] else "failure"])
		if r["success"]:
			remove(gs, c, str(e["id"]), str(e["source"]["id"]))


## "combat_end": turn-based durations end with the fight (the header says why).
static func _on_combat_end(gs: Node, _ctx: Dictionary) -> void:
	for c in _creatures(gs, true):
		for e in active(c):
			var d: Dictionary = e["duration"]
			if str(d["until"]) in TURN_BASED or d.has("save"):
				remove(gs, c, str(e["id"]), str(e["source"]["id"]))


# --- inside ----------------------------------------------------------------------------------

## Durations reaching `boundary` ("turn_start" or "turn_end") of `actor`'s turn, on every
## creature (heroes in party order, then creatures in spawn order): turn_start / turn_end
## entries it owns end (one with wait skips one end), rounds it owns count down at its turn
## start; grapples that no longer hold end.
static func _tick(gs: Node, actor: String, boundary: String) -> void:
	for c in _creatures(gs):
		for e in active(c):
			var d: Dictionary = e["duration"]
			if str(d.get("owner", "")) == actor:
				var until := str(d["until"])
				if until == boundary:
					if int(d.get("wait", 0)) > 0:
						_set_duration(c, e, "wait", int(d["wait"]) - 1)
						continue
					remove(gs, c, str(e["id"]), str(e["source"]["id"]))
					continue
				if until == "rounds" and boundary == "turn_start":
					if int(d["rounds"]) <= 1:
						remove(gs, c, str(e["id"]), str(e["source"]["id"]))
					else:
						_set_duration(c, e, "rounds", int(d["rounds"]) - 1)
					continue
			var spec: GameData.ConditionSpec = GameData.conditions.get(e["id"])
			if spec != null and spec.has("ends_if_source_incapacitated") and not _grapple_holds(gs, c, e, spec):
				remove(gs, c, str(e["id"]), str(e["source"]["id"]))


## Grappled holds while its grappler is there, not Incapacitated, and within reach.
static func _grapple_holds(gs: Node, c: Dictionary, e: Dictionary, spec: GameData.ConditionSpec) -> bool:
	var src := _find(gs, str(e["source"]["id"]))
	if src.is_empty() or (not _is_hero(gs, src) and int(src.get("hp", 0)) <= 0):
		return false
	if has(src, "incapacitated"):
		return false
	var reach := int(spec.effects.get("ends_beyond_squares", 1))
	return not (src.has("pos") and c.has("pos")) or Rules.squares_between(src["pos"], c["pos"]) <= reach


## What gaining or losing conditions does at once: a hero whose Speed became 0 on its own turn
## has no movement left, and one Incapacitated on its own turn no action left; the watchers
## hear of every condition gained or lost (also through another).
static func _side_effects(gs: Node, c: Dictionary, before: Dictionary) -> void:
	var after := effective(c)
	if gs.mode == "combat" and gs.current_actor() == str(c.get("id", "")) and _is_hero(gs, c):
		if speed_zero(c):
			c["moves_left"] = 0
		if not can_act(c):
			c["has_action"] = false
			c["has_bonus_action"] = false
			c["attacks_left"] = 0
	if _watchers.is_empty():
		return
	var changes: Array = []
	for id in after:
		if not before.has(id):
			changes.append([id, true])
	for id in before:
		if not after.has(id):
			changes.append([id, false])
	if changes.is_empty():
		return
	var order: Array = _watchers.keys()
	order.sort_custom(func(a, b): return _watchers[a][0] < _watchers[b][0] if _watchers[a][0] != _watchers[b][0] else str(a) < str(b))
	for ch in changes:
		for w in order:
			(_watchers[w][1] as Callable).call(gs, c, ch[0], ch[1])


## Prone: half the creature's Speed (round down), at least 1 square.
static func _stand_cost(c: Dictionary) -> int:
	@warning_ignore("integer_division")
	return maxi(1, int(c.get("speed", GameData.balance.speed_tiles)) / 2)


## Whether the source of a while_source_seen condition is in the creature's sight.
static func _source_seen(gs: Node, c: Dictionary, e: Dictionary) -> bool:
	var src := _find(gs, str(e["source"]["id"]))
	if src.is_empty() or not src.has("pos") or not c.has("pos") or flag(c, "cant_see"):
		return false
	return gs.can_see(c["pos"], src["pos"])


static func _owns(list: Array, id: String) -> bool:
	for e in list:
		if e["id"] == id:
			return true
	return false


## The entry still there (by id and source), as a later remove may have taken it.
static func _has_entry(c: Dictionary, e: Dictionary) -> bool:
	for x in c.get("conditions", _NONE):
		if x["id"] == e["id"] and str(x["source"]["id"]) == str(e["source"]["id"]):
			return true
	return false


static func _set_duration(c: Dictionary, e: Dictionary, key: String, value: int) -> void:
	for x in c.get("conditions", _NONE):
		if x["id"] == e["id"] and str(x["source"]["id"]) == str(e["source"]["id"]):
			x["duration"][key] = value


## The creatures that may hold conditions, in a fixed order: heroes in party order, then the
## awake creatures in spawn order (all creatures with `all`, as when a fight is over).
static func _creatures(gs: Node, all: bool = false) -> Array:
	var out: Array = []
	if not all and not _any(gs):
		return out
	for id in gs.player_order:
		if gs.players[id].has("conditions"):
			out.append(gs.players[id])
	var ids: Array = gs._sorted_awake_ids()
	if all:
		ids = gs.monsters.keys().filter(func(id): return gs.monsters[id].has("conditions"))
		ids.sort_custom(func(a, b): return gs._actor_rank(a) < gs._actor_rank(b))
	for id in ids:
		if gs.monsters.has(id) and gs.monsters[id].has("conditions"):
			out.append(gs.monsters[id])
	return out


## Whether any hero or awake creature has a condition (the common case is none: the turn
## hooks then cost almost nothing).
static func _any(gs: Node) -> bool:
	var players: Dictionary = gs.players
	for id in players:
		if (players[id] as Dictionary).has("conditions"):
			return true
	var monsters: Dictionary = gs.monsters
	for id in gs._awake_ids:
		var m = monsters.get(id)
		if m != null and (m as Dictionary).has("conditions"):
			return true
	return false


static func _find(gs: Node, id: String) -> Dictionary:
	if gs.players.has(id):
		return gs.players[id]
	if gs.monsters.has(id):
		return gs.monsters[id]
	return {}


static func _is_hero(gs: Node, c: Dictionary) -> bool:
	return gs.players.has(str(c.get("id", "")))


## "Mira" or "The Skeleton" (a creature's display name with its article, as the log has them).
static func _who(gs: Node, c: Dictionary, starts: bool = true) -> String:
	if c.is_empty():
		return "someone"
	if _is_hero(gs, c):
		return str(c.get("name", "someone"))
	return "%s %s" % ["The" if starts else "the", str(c.get("name", "creature"))]


static func _possessive(name: String) -> String:
	return name + ("'" if name.ends_with("s") else "'s")
