class_name Parley
extends RefCounted
## Talk instead of fight (ROADMAP 0.10.0; data: instincts.json `talks`, docs/DATA.md Talking).
## SRD 5.2.1 Playing the Game > Actions > Influence: a creature that talks has an attitude:
## Willing (it does what you urge, no check), Hesitant (an Influence check: Deception,
## Intimidation, Performance or Persuasion, Animal Handling for a Beast or Monstrosity, DC 15 or
## its Intelligence, whichever is higher) or Unwilling (it refuses).
##
## Emberdeep's own: the attitude belongs to a room's group of one kind and is rolled on the
## dungeon's RNG (`rng_for("attitude:<room>:<kind>")`), not the dice, so it is the same on
## every peer, shown in the tooltip before anyone acts, and the same in a replay; it is not
## stored until something changes it (a talk that fails or is refused: Unwilling for the rest
## of the delve, `GameState.parley`). A group the party has hurt is `hurt_shift` steps less
## willing. Talked round, the group goes its way (it leaves the map) and the party earns its XP.
##
## Two ways in, both recorded and validated here:
##   intent  {type: "parley", actor, target?: monster id, skill?: influence skill id}
##           (the U key, or the bar's Talk button: target "" picks the nearest group that will listen)
##   GM      {type: "parley", monster: <SRD key>, skill} in reply to a player's words (the
##           acting hero's room; GameState._apply_gm_action)
## Either way the hero must stand within range_tiles of a creature of the group and see it, be
## up, and in a fight it is their turn and it takes their action (Influence is an action).

const ATTITUDES: Array[String] = ["willing", "hesitant", "unwilling"]
const NAMES := {"willing": "Willing", "hesitant": "Hesitant", "unwilling": "Unwilling"}

static var dc := 15
static var range_tiles := 6
static var hurt_shift := 1
static var skills: Array[String] = ["persuasion", "deception", "intimidation", "performance"]
static var beast_skill := "animal_handling"
static var weights: Dictionary = {"willing": 1, "hesitant": 3, "unwilling": 2}
static var creatures: Dictionary = {}   # monster key -> {int, weights}


static func load_from(r: GameData._Reader) -> void:
	creatures = {}
	if not r.data.has("talks"):
		return
	var t := r.child("talks")
	dc = t.int_("dc", 15, 1, 30)
	range_tiles = t.int_("range_tiles", 6, 1, 40)
	hurt_shift = t.int_("hurt_shift", 1, 0, 2)
	skills = []
	for s in t.strings("skills", ["persuasion"]):
		if GameData.skills.has(s):
			skills.append(s)
		else:
			t.fail("skills", "'%s' is not a skill" % s)
	beast_skill = t.str_("beast_skill", "animal_handling") if t.data.has("beast_skill") else ""
	if beast_skill != "" and not GameData.skills.has(beast_skill):
		t.fail("beast_skill", "'%s' is not a skill" % beast_skill)
		beast_skill = ""
	weights = _weights(t.child("weights"), {"willing": 1, "hesitant": 3, "unwilling": 2}) if t.data.has("weights") else {"willing": 1, "hesitant": 3, "unwilling": 2}
	var c := t.child("creatures")
	for key in c.keys():
		if not GameData.monsters.has(key):
			c.fail(key, "is not a monster key in monsters.json")
			continue
		var e := c.child(key)
		creatures[key] = {"int": e.int_("int", 10, 1, 30),
			"weights": _weights(e.child("weights"), weights) if e.data.has("weights") else weights.duplicate()}


static func _weights(r: GameData._Reader, fallback: Dictionary) -> Dictionary:
	var out := {}
	for a in ATTITUDES:
		out[a] = r.int_(a, int(fallback.get(a, 0)), 0, 100) if r.data.has(a) else int(fallback.get(a, 0))
	if out.values().all(func(w): return int(w) == 0):
		r.fail("", "at least one weight must be above 0")
		return fallback.duplicate()
	return out


# --- attitude ---------------------------------------------------------------------------

static func talks(key: String) -> bool:
	return creatures.has(key)


## The key of a creature's group in GameState.parley: "<level>:<room>:<kind>".
static func group_key(gs: Node, m: Dictionary) -> String:
	return "%d:%d:%s" % [int(gs.dungeon_level), int(m.get("room", -1)), str(m["key"])]


## The attitude the dungeon gave a room's group: pure (the dungeon's RNG for that room and kind).
static func rolled(gs: Node, m: Dictionary) -> String:
	var spec: Dictionary = creatures.get(str(m.get("key", "")), {})
	if spec.is_empty() or gs.dungeon == null:
		return ""
	var w: Dictionary = spec["weights"]
	var total := 0
	for a in ATTITUDES:
		total += int(w.get(a, 0))
	var rng: RandomNumberGenerator = gs.dungeon.rng_for("attitude:%d:%s" % [int(m.get("room", -1)), str(m["key"])])
	var roll := rng.randi() % maxi(1, total)
	for a in ATTITUDES:
		roll -= int(w.get(a, 0))
		if roll < 0:
			return a
	return "unwilling"


## The creature's attitude now: "" (it doesn't talk), "willing", "hesitant" or "unwilling".
static func attitude(gs: Node, m: Dictionary) -> String:
	var a := rolled(gs, m)
	if a == "":
		return ""
	if gs.parley.has(group_key(gs, m)):
		return "unwilling"   # it was urged and said no: not again this delve (SRD: 24 hours)
	if hurt_shift > 0 and _group(gs, m).any(func(id): return int(gs.monsters[id]["hp"]) < int(gs.monsters[id]["max_hp"])):
		return ATTITUDES[mini(ATTITUDES.find(a) + hurt_shift, ATTITUDES.size() - 1)]
	return a


## The ids of the creatures in `m`'s group (same kind, same room), m's first.
static func _group(gs: Node, m: Dictionary) -> Array:
	var out: Array = [str(m["id"])]
	for id in gs.monsters:
		var o: Dictionary = gs.monsters[id]
		if id != m["id"] and str(o["key"]) == str(m["key"]) and int(o.get("room", -2)) == int(m.get("room", -1)):
			out.append(id)
	return out


## DC to talk a Hesitant one round: `dc` (15) or its Intelligence, whichever is higher.
static func dc_for(m: Dictionary) -> int:
	return maxi(dc, int(creatures.get(str(m.get("key", "")), {}).get("int", 0)))


## The Influence skills that work on this creature (Animal Handling only for a Beast or Monstrosity).
static func skills_for(m: Dictionary) -> Array:
	var out: Array = skills.duplicate()
	var spec := GameData.monster(str(m.get("key", "")))
	if beast_skill != "" and spec != null and spec.ctype in ["beast", "monstrosity"]:
		out.append(beast_skill)
	return out


## The skill a hero would use: `wanted` if it works here, else their best (highest modifier;
## the first listed on a tie).
static func skill_for(hero: Dictionary, m: Dictionary, wanted: String = "") -> String:
	var ok := skills_for(m)
	if wanted in ok:
		return wanted
	var best := ""
	var best_mod := -100
	for s in ok:
		var mod := Rules.check_modifier(hero, GameData.skill(s).ability, s)
		if mod > best_mod:
			best = s
			best_mod = mod
	return best


# --- what the view shows (the 0.9.0 MapTooltip) -------------------------------------------

## The tooltip's short line: "Hesitant: could be talked round  ·  Persuasion DC 15"; "" for a creature
## that doesn't talk.
static func short_line(gs: Node, mid: String, hero_id: String = "") -> String:
	if not gs.monsters.has(mid):
		return ""
	var m: Dictionary = gs.monsters[mid]
	match attitude(gs, m):
		"willing":
			return "Willing to talk: it may let you pass"
		"hesitant":
			var line := "Hesitant: could be talked round"
			if gs.players.has(hero_id):
				var s := skill_for(gs.players[hero_id], m)
				line += "  ·  %s DC %d" % [GameData.skill(s).name, dc_for(m)]
			return line
		"unwilling":
			return "Unwilling to talk" if not gs.parley.has(group_key(gs, m)) else "Unwilling to talk now"
	return ""


## The long tooltip's lines: the short one, then what Influence does with it.
static func long_lines(gs: Node, mid: String, hero_id: String = "", key: String = "U") -> Array:
	var head := short_line(gs, mid, hero_id)
	if head == "":
		return []
	var out: Array = [head]
	var m: Dictionary = gs.monsters[mid]
	match attitude(gs, m):
		"willing":
			out.append("Talk (%s, your action in a fight): it goes its way, and you earn its XP." % key)
		"hesitant":
			out.append("Talk (%s, your action in a fight): an Influence check; on a success it goes its way and you earn its XP, on a failure it won't listen again." % key)
		"unwilling":
			out.append("It will fight." if not gs.parley.has(group_key(gs, m)) else "You tried; it won't listen again this delve.")
	return out


## STATE for the GM: "Goblin Warrior: hesitant (talk round: DC 15)" for each kind here that
## talks (the acting hero's room); [] when none does.
static func gm_lines(gs: Node, room_id: int) -> Array:
	var out: Array = []
	var seen := {}
	for id in gs.monsters:
		var m: Dictionary = gs.monsters[id]
		if int(m.get("room", -2)) != room_id or room_id < 0 or seen.has(m["key"]):
			continue
		var a := attitude(gs, m)
		if a == "":
			continue
		seen[m["key"]] = true
		out.append("%s: %s%s" % [m["name"], a, " (may be talked round with a check: DC %d)" % dc_for(m) if a == "hesitant" else ""])
	return out


# --- the attempt --------------------------------------------------------------------------

## The group a hero would talk to: `target` if given, else the nearest creature that talks and
## isn't Unwilling, within range and in sight. "" if none.
static func target_for(gs: Node, hero: Dictionary, target: String = "") -> String:
	if target != "":
		return target if gs.monsters.has(target) and _in_reach(gs, hero, gs.monsters[target]) else ""
	var best := ""
	var best_d := 1 << 30
	for id in gs.monsters:
		var m: Dictionary = gs.monsters[id]
		if not talks(str(m["key"])) or not _in_reach(gs, hero, m) or attitude(gs, m) == "unwilling":   # cheap tests first
			continue
		var d: int = gs._manhattan(hero["pos"], m["pos"])
		if d < best_d or (d == best_d and str(id) < best):
			best = id
			best_d = d
	return best


## The creatures that talk within range of `hero` and in sight (any attitude): the action bar shows
## its Talk button only while there are some.
static func near_talkers(gs: Node, hero: Dictionary) -> Array:
	var out: Array = []
	for id in gs.monsters:
		var m: Dictionary = gs.monsters[id]
		if talks(str(m["key"])) and _in_reach(gs, hero, m):
			out.append(id)
	return out


static func _in_reach(gs: Node, hero: Dictionary, m: Dictionary) -> bool:
	return gs._manhattan(hero["pos"], m["pos"]) <= range_tiles and gs.can_see(hero["pos"], m["pos"])


## Why `hero` can't urge the creature `mid` now, or "".
static func problem(gs: Node, hero: Dictionary, mid: String) -> String:
	if int(hero["hp"]) <= 0 or hero.get("dead", false):
		return "%s can't speak now." % hero["name"]
	if not gs.monsters.has(mid):
		return "No one near enough to talk to (within %d squares, in sight)." % range_tiles
	var m: Dictionary = gs.monsters[mid]
	if not talks(str(m["key"])):
		return "The %s doesn't talk." % m["name"]
	if not _in_reach(gs, hero, m):
		return "The %s is too far to talk to." % m["name"]
	if gs.mode == "combat" and (gs.current_actor() != hero["id"] or not hero["has_action"]):
		return "Talking takes %s's action in a fight." % hero["name"]
	return ""


## The player's `parley` intent.
static func intent(gs: Node, hero: Dictionary, data: Dictionary) -> void:
	var mid := target_for(gs, hero, str(data.get("target", "")))
	var why := problem(gs, hero, mid)
	if why != "":
		gs.add_log("system", why)
		return
	attempt(gs, hero, mid, str(data.get("skill", "")), "player")


## The GM's `parley` action ({monster: key, skill}) for the event's acting hero: only in reply
## to the player's own words, at a creature of that kind in the hero's room. true if it ran.
static func gm_parley(gs: Node, hero: Dictionary, a: Dictionary, event: Dictionary) -> bool:
	if str(event.get("kind", "")) != "player_action":
		return false
	var key := str(a.get("monster", ""))
	var rid: int = gs.dungeon.room_at(hero["pos"])
	if not talks(key) or rid < 0:
		return false
	var mid := ""
	for id in gs.monsters:
		var m: Dictionary = gs.monsters[id]
		if str(m["key"]) == key and int(m.get("room", -2)) == rid and _in_reach(gs, hero, m):
			mid = id
			break
	if mid == "" or problem(gs, hero, mid) != "":
		return false
	attempt(gs, hero, mid, str(a.get("skill", "")), "gm")
	return true


## Urges `mid`'s group: Willing goes, Hesitant rolls the Influence check (Resolve.ability_check:
## the dice, any hooks, Heroic Inspiration), Unwilling refuses. Logs it, emits `parley`
## {actor, target, key, attitude, result: talked|failed|refused, skill, dc, natural, total, by,
## gone: [ids]} and gives the GM a `parley` event to narrate.
static func attempt(gs: Node, hero: Dictionary, mid: String, wanted_skill: String, by: String) -> void:
	var m: Dictionary = gs.monsters[mid]
	var att := attitude(gs, m)
	var name := str(m["name"])
	var key := group_key(gs, m)
	var group := _group(gs, m)
	if gs.mode == "combat":
		hero["has_action"] = false
	var ev := {"actor": hero["id"], "target": mid, "key": str(m["key"]), "attitude": att, "by": by, "skill": "", "dc": 0}
	var result := "refused"
	var text := ""
	match att:
		"willing":
			result = "talked"
			text = "%s talks with the %s. It is willing, and goes its way." % [hero["name"], name]
		"hesitant":
			var s := skill_for(hero, m, wanted_skill)
			var ability: String = GameData.skill(s).ability
			var d := dc_for(m)
			var mod := Rules.check_modifier(hero, ability, s)
			var r := Resolve.ability_check(gs, hero, ability, s, mod, d, 0, "talking")
			ev.merge({"skill": s, "dc": d, "natural": r["natural"], "total": r["total"]}, true)
			result = "talked" if r["success"] else "failed"
			gs.add_log("roll", "%s tries to talk the %s round: %s (%s) check (DC %d): rolled %s%+d = %d, %s." % [
				hero["name"], name, Rules.ABILITY_NAMES[ability], GameData.skill(s).name, d, str(r["natural"]), mod, int(r["total"]),
				"SUCCESS" if r["success"] else "FAILURE"])
			text = ("The %s hears %s out, and goes its way." if r["success"] else "The %s won't hear %s; it will fight.") % [name, hero["name"]]
		_:
			text = "The %s won't talk with %s; it will fight." % [name, hero["name"]]
	ev["result"] = result
	if result == "talked":
		ev["gone"] = group.duplicate()
		for id in group:
			gs._award_xp(gs.monsters[id])
		for id in group:
			gs._remove_monster(id)
	else:
		gs.parley[key] = result   # Unwilling for the rest of the delve
		for id in group:
			gs._wake(id, "will not be talked round")
	gs.add_log("system", text)
	gs._emit("parley", ev)
	gs.gm_event.emit({"kind": "parley", "text": text, "actor": hero["id"], "chain": 0, "result": result})
	if result == "talked":
		if not gs._check_combat_over() and gs.mode == "explore":
			gs._check_level_ups()
	elif gs.mode == "explore" and not gs.game_over:
		gs._start_combat()
