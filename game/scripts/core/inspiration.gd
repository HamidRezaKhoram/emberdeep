class_name Inspiration
extends RefCounted
## Heroic Inspiration (SRD 5.2.1, Rules Glossary and Playing the Game, "Heroic Inspiration",
## checked at rules.omnisgm.com): a player character who has it can expend it to reroll any die
## immediately after rolling it, and must use the new roll; a character has it or doesn't (a
## second one is lost unless given to someone who lacks it); with Advantage or Disadvantage only
## one of the d20s is rerolled. The GM gives it for heroic, in-character or entertaining play
## (the validated GM action `inspire`); the Human's Resourceful gives it on a long rest (0.8.0
## T2 calls grant()).
##
## Emberdeep's adaptation for online play: there is no prompt after a roll (it would stall the
## host while it waits for one player). The owner arms "reroll my next failed d20" ahead of time
## (intent arm_inspiration; data/rules/storyteller.json auto_arm arms it as it is gained), and
## the first d20 Test of theirs that fails is rolled again: its lowest d20 (the one worth
## rerolling with Advantage, the one that counts with Disadvantage), once, the new roll used.
##
## A hero holds it as `inspiration: true` and `inspiration_armed: true`; both keys are absent
## when false, so heroes, saves and state hashes from before 0.8.0 read the same. Hooks: a "d20"
## provider marks the test (pure), and Resolve rerolls a failed one and runs "d20_rerolled",
## where this module spends it (docs/ARCHITECTURE.md, "Resolution and hooks").

const WHY := "Heroic Inspiration"


static func install() -> void:
	Hooks.add("d20", "inspiration", _d20, 100, "inspiration_armed")   # only heroes who armed it: other rolls keep the fast path
	Hooks.add("d20_rerolled", "inspiration", _rerolled)
	Hooks.add("long_rest", "inspiration", _long_rest)   # the Human's Resourceful (Spellcasting.long_rest runs the point)


## "long_rest": a hero whose species is Resourceful (SRD 5.2.1 Human) wakes with Heroic Inspiration.
static func _long_rest(gs: Node, ctx: Dictionary) -> void:
	var h: Dictionary = ctx["hero"]
	var sp: GameData.SpeciesSpec = GameData.species.get(str(h.get("species", "")))
	if sp != null and sp.resourceful and grant(gs, h, "rest", "Resourceful"):
		(ctx["told"] as Array).append("%s wakes with Heroic Inspiration (Resourceful)" % h["name"])


static func has(hero: Dictionary) -> bool:
	return hero.get("inspiration", false) == true


static func armed(hero: Dictionary) -> bool:
	return has(hero) and hero.get("inspiration_armed", false) == true


## Gives a hero Heroic Inspiration. by: "gm", "rest" (Resourceful) or another source's word;
## why: a few words for the log. False (and nothing changes) when the hero already has it or
## is dead. Called from GameState's resolution only (the GM's inspire, a long rest).
static func grant(gs: Node, hero: Dictionary, by: String, why: String = "") -> bool:
	if has(hero) or hero.get("dead", false):
		return false
	hero["inspiration"] = true
	if Storyteller.auto_arm:
		hero["inspiration_armed"] = true
	var how := " (%s)" % why if why != "" else ""
	gs.add_log("system", "%s gains Heroic Inspiration%s. %s" % [hero["name"], how,
		"It is ready: the next d20 roll %s fails is rolled again (H keeps it for later)." % hero["name"] if armed(hero)
		else "Press H to ready it for the next failed d20 roll."])
	gs._emit("inspired", {"actor": hero["id"], "by": by, "reason": why, "armed": armed(hero)})
	return true


## The intent arm_inspiration {actor, on: bool}: ready it for the next failed d20 roll, or keep
## it for later. Free, at any time (online play never waits for it).
static func arm(gs: Node, hero: Dictionary, on: bool) -> void:
	if not has(hero):
		gs.add_log("system", "%s has no Heroic Inspiration to ready." % hero["name"])
		return
	if armed(hero) == on:
		return
	if on:
		hero["inspiration_armed"] = true
		gs.add_log("system", "%s readies Heroic Inspiration: the next failed d20 roll is rolled again." % hero["name"])
	else:
		hero.erase("inspiration_armed")
		gs.add_log("system", "%s keeps Heroic Inspiration for later." % hero["name"])
	gs._emit("inspiration_armed", {"actor": hero["id"], "armed": on})


## The GM's `inspire` for the event's acting hero (GameState._apply_gm_action). Every limit is
## the engine's (data/rules/storyteller.json inspiration.gm): only in reply to a hero's own deed
## (player_action, check_result), never when the player's words ask for it, a reason that is a
## plain line and no instruction, one held per hero, at most per_room in a room (each level's
## rooms apart) and per_delve in the delve. Returns whether it took.
static func gm_inspire(gs: Node, a: Dictionary, event: Dictionary) -> bool:
	var actor := str(event.get("actor", ""))
	if not gs.players.has(actor) or not str(event.get("kind", "")) in Storyteller.gm_events:
		return false
	var hero: Dictionary = gs.players[actor]
	if has(hero) or hero.get("dead", false):
		return false
	if str(event.get("kind", "")) == "player_action":
		var words := str(event.get("text", "")).to_lower()
		for w in Storyteller.gm_refuse_words:
			if w in words:
				return false   # asking for it is not earning it
	var reason := WorldMemory.clean(a.get("reason", ""), Storyteller.reason_chars)
	if reason == "" or WorldMemory.problem(reason, "") != "":
		return false
	var key := room_key(gs, hero)
	if gs.inspired_rooms.size() >= Storyteller.gm_per_delve or gs.inspired_rooms.count(key) >= Storyteller.gm_per_room:
		return false
	if not grant(gs, hero, "gm", reason):
		return false
	gs.inspired_rooms.append(key)
	return true


## "<level>:<room>" for the per-room limit (-1: a corridor counts as one room per level).
static func room_key(gs: Node, hero: Dictionary) -> String:
	return "%d:%d" % [int(gs.dungeon_level), gs.dungeon.room_at(hero["pos"])]


## What the GM's STATE says about inspire this turn (GameMaster.build_message, only for the
## events where it may be given): {allowed, why_not?}.
static func gm_state(gs: Node, event: Dictionary) -> Dictionary:
	var actor := str(event.get("actor", ""))
	if not gs.players.has(actor):
		return {"allowed": false, "why_not": "no acting hero"}
	var hero: Dictionary = gs.players[actor]
	var why := ""
	if has(hero):
		why = "%s already has it" % hero["name"]
	elif hero.get("dead", false):
		why = "%s is dead" % hero["name"]
	elif gs.inspired_rooms.size() >= Storyteller.gm_per_delve:
		why = "none left this delve"
	elif gs.inspired_rooms.count(room_key(gs, hero)) >= Storyteller.gm_per_room:
		why = "already given in this room"
	return {"allowed": true} if why == "" else {"allowed": false, "why_not": why}


# --- hook providers ---------------------------------------------------------------------

## "d20" (pure): a hero with Heroic Inspiration armed asks Resolve to reroll the test if it fails.
static func _d20(gs: Node, test: Dictionary) -> void:
	if test.get("preview", false) or not str(test.get("test", "")) in Storyteller.rerolls:
		return
	var roller = test.get("roller")
	if typeof(roller) != TYPE_DICTIONARY or not armed(roller) or not gs.players.has(str(roller.get("id", ""))):
		return
	if str(test.get("reroll", "")) == "":
		test["reroll"] = WHY


## "d20_rerolled": the test failed and its d20 was rolled again: Heroic Inspiration is spent.
static func _rerolled(gs: Node, ctx: Dictionary) -> void:
	if str(ctx.get("why", "")) != WHY:
		return
	var hero: Dictionary = ctx["test"]["roller"]
	hero.erase("inspiration")
	hero.erase("inspiration_armed")
	var what := {"attack": "attack roll", "save": "saving throw", "check": "check", "death_save": "death saving throw"}
	gs.add_log("roll", "%s spends Heroic Inspiration: the %s showed %d, rolled again: %d." % [hero["name"],
		what.get(str(ctx["test"].get("test", "")), "d20"), int(ctx["before"]), int(ctx["natural"])])
	gs._emit("inspiration_used", {"actor": hero["id"], "test": str(ctx["test"].get("test", "")),
		"before": int(ctx["before"]), "natural": int(ctx["natural"]), "success": bool(ctx["success"])})
