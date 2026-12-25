class_name IntentPreview
extends RefCounted
## What each creature will do on its next turn, from the creature AI's own choice (ROADMAP
## 0.9.0 T3 "Intent icons", DESIGN_NOTES 9.3; the idea is Slay the Spire's). Read-only: it
## asks the same pure functions the creature's turn plays (GameState.monster_decide(),
## chase_step_blocked(), monster_shot_from(), Traits.escape_plan(), melee_choice(),
## turned_from(), Spellcasting.tears_at_webs()), on a copy of the creature as its turn's start
## would leave it (conditions and spell effects that end then gone, a Prone one stood up). It
## rolls no dice and changes nothing: tests/test_intents.gd plays the same bot fights with and
## without previews and gets the same state hash.
##
## A choice that hangs on a roll still to come (a save against Web at its turn's start, an
## opportunity attack on its way that may fell it) shows the likely intent, with the case in
## `unsure` (the harness logs each).
##
## Public API (T2's HUD, the map's IntentIcons, tests):
##   IntentPreview.of(gs, creature_id) -> intent ({} for none: asleep, gone, not a creature)
##   IntentPreview.all(gs, ids = []) -> {creature id: intent} (every awake creature, or `ids`)
##   IntentPreview.words(gs, intent) -> "Strikes Mara" (sentence case, the world's names)
##   IntentPreview.icon(intent) -> the icon's file name in art/ui/intents/ ("strike")
##   IntentPreview.same(a, b) -> true when two intents name the same deed (kind and target)
## An intent: {id, kind, target (hero id or ""), attack (the blow's name or ""), trait
##   (a trait id or ""), why (skip: the conditions), from (flee: the Cleric's id), end (the
##   square it would stand on), path: Array[Vector2i], unsure: Array[String]}.
## Kinds:
##   strike         walks (or not) next to `target` and attacks it in melee
##   shoot          shoots `target` from where it stands
##   escape         Nimble Escape: slips away (Disengage) and shoots `target` ("" if no shot)
##   advance        closes in on `target` and can't reach it this turn
##   advance_shoot  closes in, can't reach, and shoots `target` from where it stops
##   flee           turned (Turn Undead): flees from `from`
##   skip           can't act (`why`: Incapacitated, Paralyzed, ...)
##   tear_free      caught in webs with no hero in reach: spends its turn tearing free
##   search         no way to a hero: looks for one (loses track after a few turns)

const KINDS: Array[String] = ["strike", "shoot", "escape", "advance", "advance_shoot", "flee", "skip", "tear_free", "search"]


## The intent of creature `id` for its next turn, or {} (in a fight: as all() pictures it).
static func of(gs: Node, id: String) -> Dictionary:
	if gs.mode == "combat" and gs.initiative.has(id):
		return all(gs).get(id, {})
	return _one(gs, id)


## Every awake creature's intent (or those in `ids`): {id: intent}. In a fight they are
## pictured in turn order from whoever acts next: each sees the creatures before it in the
## round on the squares their own intents walk them to (GameState.set_what_if(), monster_at()
## alone reads it), since that is the board it will meet. Heroes in between are taken to stay.
static func all(gs: Node, ids: Array = []) -> Dictionary:
	var out := {}
	var order: Array = []
	if gs.mode == "combat" and not gs.initiative.is_empty():
		var n: int = gs.initiative.size()
		var first: int = gs.turn_index if gs.monsters.has(gs.current_actor()) else gs.turn_index + 1
		for k in n:
			var id := str(gs.initiative[(first + k) % n])
			if gs.monsters.has(id):
				order.append(id)
	for id in gs._sorted_awake_ids():
		if not order.has(id):
			order.append(id)
	var moved := {}
	for id in order:
		var it := _one(gs, str(id), moved)
		if it.is_empty():
			continue
		if ids.is_empty() or ids.has(id):
			out[str(id)] = it
		if it["end"] != gs.monsters[id]["pos"]:
			moved[str(id)] = it["end"]
	return out


## One creature's intent, with the creatures in `moved` pictured on their squares.
static func _one(gs: Node, id: String, moved: Dictionary = {}) -> Dictionary:
	var m: Dictionary = gs.monsters.get(id, {})
	if m.is_empty() or not m.get("awake", false) or int(m.get("hp", 0)) <= 0:
		return {}
	gs.set_what_if(moved)
	var out := _decide(gs, m)
	gs.set_what_if({})
	return out


static func _decide(gs: Node, m: Dictionary) -> Dictionary:
	var id := str(m["id"])
	var v := at_turn_start(gs, m)
	var out := {"id": id, "kind": "", "target": "", "attack": "", "trait": "", "why": "", "from": "", "end": m["pos"], "path": [], "unsure": []}
	# the turn's start, in the hooks' order (Hooks: spells 40, traits_flee 40, conditions 50)
	var web := _web_state(gs, m)
	if web == "inside":
		out["unsure"].append("web save at its turn's start")
	elif web == "caught" and Spellcasting.tears_at_webs(gs, m):
		out["kind"] = "tear_free"
		return out
	var cleric := Traits.turned_from(gs, m)
	if not cleric.is_empty():
		out["kind"] = "flee"
		out["from"] = str(cleric["id"])
		return out
	if not Conditions.can_act(v):
		out["kind"] = "skip"
		out["why"] = Conditions.why(v, "no_actions")
		return out
	var plan: Dictionary = gs.monster_decide(v, true)
	match str(plan["kind"]):
		"escape":
			out["kind"] = "escape"
			out["trait"] = str(plan.get("trait", "nimble_escape"))
			out["target"] = str(plan.get("target", ""))
			out["path"] = plan["path"]
			if not (plan["path"] as Array).is_empty():
				out["end"] = plan["path"][-1]
			return out
		"shoot":
			out["kind"] = "shoot"
			out["target"] = str(plan["target"])
			return out
		"lost":
			out["kind"] = "search"
			return out
	_walk(gs, v, plan, out)
	return out


## A copy of creature `m` as the start of its own turn would leave it (Conditions'
## turn_start and Spellcasting's): its conditions and spell effects that end then are gone,
## and a Prone creature that can act and move has stood up (half its Speed, `stood_up`).
## The real creature is untouched.
static func at_turn_start(gs: Node, m: Dictionary) -> Dictionary:
	var v: Dictionary = m.duplicate(true)
	var id := str(m["id"])
	if v.has("conditions"):
		var keep: Array = []
		for e in v["conditions"]:
			var d: Dictionary = e.get("duration", {})
			var mine := str(d.get("owner", "")) == id
			var until := str(d.get("until", ""))
			if mine and until == "turn_start" and int(d.get("wait", 0)) <= 0:
				continue
			if mine and until == "rounds" and int(d.get("rounds", 0)) <= 1:
				continue
			keep.append(e)
		if keep.is_empty():
			v.erase("conditions")
		else:
			v["conditions"] = keep
	if v.has("spell_effects"):
		var still: Array = []
		for e in v["spell_effects"]:
			if str(e.get("until", "")) == "own_turn_start":
				continue
			if int(e.get("rounds", -1)) == 1 and not bool(e.get("conc", false)):
				continue
			still.append(e)
		v["spell_effects"] = still
	if Traits.turned_from(gs, m).is_empty() and m.has("turned_by"):
		# the turning fails at its turn's start (Traits._end_turning): its fear goes with it
		var by := str(m["turned_by"])
		v.erase("turned_by")
		if v.has("conditions"):
			v["conditions"] = (v["conditions"] as Array).filter(func(e): return not (str(e["id"]) in ["frightened", "incapacitated"] and str(e["source"]["id"]) == by))
			if (v["conditions"] as Array).is_empty():
				v.erase("conditions")
	if v.has("conditions") and Conditions.can_act(v) and not Conditions.speed_zero(v) and Conditions.has(v, "prone"):
		@warning_ignore("integer_division")
		v["stood_up"] = maxi(1, int(v.get("speed", GameData.balance.speed_tiles)) / 2)
		v["conditions"] = (v["conditions"] as Array).filter(func(e): return str(e["id"]) != "prone")
		if (v["conditions"] as Array).is_empty():
			v.erase("conditions")
	v.erase("surprised")
	return v


## The walk of a chase, as _monster_turn walks it (the same steps, the same stops), on the
## copy `v`; then the blow, the late shot or the closing in.
static func _walk(gs: Node, v: Dictionary, plan: Dictionary, out: Dictionary) -> void:
	var target: Dictionary = gs.players[str(plan["target"])]
	var path: Array = plan["path"]
	var steps := Spellcasting.monster_steps(gs, v, Traits.creature_speed_preview(gs, v))
	var walked: Array = []
	var i := 0
	while steps > 0 and gs._manhattan(v["pos"], target["pos"]) > 1 and i < path.size() - 1:
		var next: Vector2i = path[i]
		if gs.chase_step_blocked(v, next):
			break
		if _provokes(gs, v, next) and not out["unsure"].has("an opportunity attack on its way"):
			out["unsure"].append("an opportunity attack on its way")
		v["pos"] = next
		walked.append(next)
		i += 1
		steps -= 1
	out["path"] = walked
	out["end"] = v["pos"]
	if gs._manhattan(v["pos"], target["pos"]) == 1 and int(target["hp"]) > 0:
		out["kind"] = "strike"
		out["target"] = str(target["id"])
		var choice := Traits.melee_choice(gs, v, target)
		out["attack"] = str(choice.get("name", ""))
		if str(choice["kind"]) == "rider":
			out["trait"] = "rider"
		elif bool(choice.get("multi", false)):
			out["trait"] = "multiattack"
		return
	if gs._manhattan(v["pos"], target["pos"]) > 1:
		var late: String = gs.monster_shot_from(v, v["pos"])
		if late != "":
			out["kind"] = "advance_shoot"
			out["target"] = late
			return
	out["kind"] = "advance"
	out["target"] = str(target["id"])


## Whether stepping from v's square to `to` leaves a hero's reach while that hero could take
## an opportunity attack (GameState._opportunity_attacks_on_monster's test, without the blow).
static func _provokes(gs: Node, v: Dictionary, to: Vector2i) -> bool:
	for hid in gs.living_players():
		var h: Dictionary = gs.players[hid]
		if gs._manhattan(h["pos"], v["pos"]) == 1 and gs._manhattan(h["pos"], to) > 1 \
				and h.get("has_reaction", true) and Conditions.can_react(h) and Conditions.sees(h, v):
			return true
	return false


## "caught" (held by a web it is still in), "inside" (in a web's squares, not yet caught: a
## save at its turn's start decides), or "".
static func _web_state(gs: Node, m: Dictionary) -> String:
	var caught := Spellcasting.effect_of(m, "web")
	for hid in gs.player_order:
		var conc: Dictionary = gs.players[hid].get("concentration", {})
		if conc == null or str(conc.get("spell", "")) != "web":
			continue
		var inside: bool = m["pos"] in conc.get("cells", [])
		if caught.is_empty() and inside:
			return "inside"
		if not caught.is_empty() and str(caught["by"]) == hid:
			return "caught" if inside else ""
	return "caught" if not caught.is_empty() else ""


## The intent in a few words: "Strikes Mara", "Shoots Ann", "Closes in on Mara".
static func words(gs: Node, it: Dictionary) -> String:
	var who := _name(gs, str(it.get("target", "")))
	match str(it.get("kind", "")):
		"strike":
			var how := ""
			if str(it.get("trait", "")) == "multiattack":
				how = " (Multiattack)"
			elif str(it.get("trait", "")) == "rider" and str(it.get("attack", "")) != "":
				how = " (%s)" % it["attack"]
			return "Strikes %s%s" % [who, how]
		"shoot":
			return "Shoots %s" % who
		"escape":
			return "Slips away and shoots %s" % who if who != "" else "Slips away"
		"advance":
			return "Closes in on %s" % who
		"advance_shoot":
			return "Closes in, then shoots %s" % who
		"flee":
			return "Flees from %s" % _name(gs, str(it.get("from", "")))
		"skip":
			return "Can't act (%s)" % it.get("why", "") if str(it.get("why", "")) != "" else "Can't act"
		"tear_free":
			return "Tears at the webs"
		"search":
			return "Looks for a way to you"
	return ""


## The icon's file name (art/ui/intents/<name>.png; IntentIcons draws a shape without it).
static func icon(it: Dictionary) -> String:
	match str(it.get("kind", "")):
		"strike":
			return "strike_multi" if str(it.get("trait", "")) == "multiattack" else ("strike_rider" if str(it.get("trait", "")) == "rider" else "strike")
		"shoot", "advance_shoot":
			return "shoot"
		"escape":
			return "escape"
		"advance":
			return "advance"
		"flee":
			return "flee"
		"skip":
			return "skip"
		"tear_free":
			return "tear_free"
		"search":
			return "search"
	return ""


## Two intents name the same deed: the same kind and the same target (the icon's meaning).
static func same(a: Dictionary, b: Dictionary) -> bool:
	return str(a.get("kind", "")) == str(b.get("kind", "")) and str(a.get("target", "")) == str(b.get("target", ""))


static func _name(gs: Node, id: String) -> String:
	if gs.players.has(id):
		return str(gs.players[id]["name"])
	if gs.monsters.has(id):
		return "the " + str(gs.monsters[id]["name"])
	return ""
