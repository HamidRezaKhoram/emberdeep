class_name Run
extends RefCounted
## The delve's shape (0.10.0 T1, ROADMAP "A goal per world"): a run of Short (2), Standard (3)
## or Long (5) levels (dungeon.json goal.run_lengths); the last level has no stairs down but a
## lair, the delve's heart, holding the world's dread creature (an SRD 5.2.1 stat block of CR
## 3-4, named and voiced by the world's file) and a leader's escort from the High XP budget.
## The delve is won when the dread creature has fallen and the fight is over; it is lost when
## no hero is conscious. Either way the `delve_over` event carries the facts and the run's
## numbers, all counted from the event stream (RunStats), for the end screen and the GM.
##
## Static functions on GameState (`gs`), like Traits and Spellcasting: GameState calls them at a
## few fixed places (new_game, _descend, load_save, _populate_room, _monster_fell_check,
## _check_combat_over, _check_party_fallen, _wake) and they change state only through
## GameState's own helpers, with events and log lines, so replays reproduce.
##
## A game started without a run length (every save and replay from before 0.10.0, and any
## new_game() call that sets no GameState.run_options) has none of this: `gs.run_length` is ""
## and the levels go on until a wipe, exactly as before.
##
## State on GameState: run_length ("" | "short" | "standard" | "long"), run_state ({} until the
## lair is built: {boss: the dread creature's id, felled: bool, won: bool, spoke: bool}).
##
## Havens (DESIGN_NOTES recommendation 11): each world names room kinds that are havens; in a
## run with a goal, a long rest may be taken there too, interrupted at the lower
## goal.haven_interrupt_chance, and the room's first sight warms the story (a world line, the
## GM's facts say `haven`).

const LENGTH_IDS: Array[String] = ["short", "standard", "long"]
const LENGTH_NAMES := {"short": "Short", "standard": "Standard", "long": "Long"}

## The classic dungeon's lair (no world file): the SRD name, plain words.
const CLASSIC_LAIR := {
	"name": "", "title": "Lair-Breaker",
	"words": ["Something huge shifts in the dark at the heart of the dungeon, and turns to face the light."],
	"felled": ["The beast at the heart of the dungeon falls, and the deep goes quiet."],
	"won": ["The heart of the dungeon is still. You climb back up through the levels you fought for, into the daylight, with a tale worth the telling.",
		"Its lair is broken and its keeper dead. The way up is long, but nothing down here will stand in your way again."],
	"lost": ["The dark keeps what it took. Somewhere far above, someone waits at the dungeon's mouth for torches that will not come back.",
		"The heart of the dungeon beats on. Others will come, one day, and find what is left of you on the way down."],
}


# --- the run length (the lobby's option) ------------------------------------------------------

## A run length id from anything (a menu, a command line, a save, a friend): a known id, else
## the default (dungeon.json goal.default_length).
static func clamp_length(v: Variant) -> String:
	var s := str(v).strip_edges().to_lower() if typeof(v) == TYPE_STRING else ""
	return s if s in LENGTH_IDS else GameData.dungeon.default_length


## How many levels a run of `length` has; 0 for "" (no goal: the levels go on).
static func levels_of(length: String) -> int:
	return int(GameData.dungeon.run_lengths.get(length, 0)) if length != "" else 0


## The run length a new game takes from GameState.run_options ({run_length?, legend?}): "" when
## none is given (a test, an old replay), else a known id.
static func length_from(options: Dictionary) -> String:
	return clamp_length(options["run_length"]) if options.has("run_length") else ""


## The options a recording's start gives a replay (GameState.run_options before new_game()).
static func options_from_start(start: Dictionary) -> Dictionary:
	var out := {}
	if start.has("run_length") and str(start["run_length"]) != "":
		out["run_length"] = str(start["run_length"])
	if typeof(start.get("legend")) == TYPE_STRING and str(start["legend"]) != "":
		out["legend"] = str(start["legend"])
	return out


static func active(gs: Node) -> bool:
	return str(gs.run_length) != ""


## The level index (0 is the first) that holds the lair in a run of `length`, or -1.
static func lair_level(length: String) -> int:
	var n := levels_of(length)
	return n - 1 if n > 0 else -1


static func is_lair_level(length: String, level: int) -> bool:
	return lair_level(length) >= 0 and level == lair_level(length)


## A dungeon level's generator for this run: the lair level builds a lair where the stairs
## would be (DungeonGenerator.lair_level).
static func generator(length: String, seed_value: int, level: int) -> DungeonGenerator:
	var gen := DungeonGenerator.new(seed_value, level)
	gen.lair_level = is_lair_level(length, level)
	return gen


# --- the lair ----------------------------------------------------------------------------------

## This delve's lair: the world's (its file's lair) or the classic one (dungeon.json
## goal.classic_lair with CLASSIC_LAIR's words). {creature, name, title, words, felled, escort,
## won, lost}; creature "" when none can be placed.
static func lair_of(gs: Node) -> Dictionary:
	var w: WorldSetting = gs.world()
	var out := CLASSIC_LAIR.duplicate(true)
	out["creature"] = str(GameData.dungeon.classic_lair.get("creature", ""))
	out["escort"] = GameData.dungeon.classic_lair.get("escort", []).duplicate()
	if w != null and not w.lair.is_empty() and str(w.lair.get("creature", "")) != "":
		for k in w.lair:
			out[k] = w.lair[k].duplicate() if w.lair[k] is Array else w.lair[k]
	if str(out["creature"]) != "" and str(out["name"]) == "":
		out["name"] = gs.monster_display_name(str(out["creature"]))
	return out


## The lair room is filled when its door opens (GameState._populate_room): the dread creature
## (asleep, like every creature a room holds, until a hero sees it; it is named by the world)
## and its escort. Budget: each living hero's XP Budget per Character at goal.escort_difficulty,
## summed, times goal.escort_share, less the creature's XP; one kind (the lair's escort kinds
## within the depth's CR cap, else any weaker kind) bought as GameState's rooms are, at most
## goal.escort_max, among the kinds whose group spends at least goal.escort_min_spend of it
## when any can (as rooms do). Draws from the room's own RNG only.
static func fill_lair(gs: Node, room: Dictionary, rng: RandomNumberGenerator) -> void:
	var lair := lair_of(gs)
	var key := str(lair["creature"])
	if key == "" or GameData.monster(key) == null:
		return
	var boss := "m%d" % int(gs._next_id)   # the id _spawn_monster gives it
	if not gs._spawn_monster(key, room, rng, false):
		return
	var m: Dictionary = gs.monsters[boss]
	m["name"] = str(lair["name"])
	m["lair"] = true
	gs.run_state = {"boss": boss, "felled": false, "won": false, "spoke": false, "room": int(room["id"])}
	var group := escort(gs, int(room["depth"]), key, lair.get("escort", []), rng)
	for i in int(group.get("count", 0)):
		gs._spawn_monster(str(group["key"]), room, rng, false)
	gs.add_log("system", "This is the heart of the delve: %s. Somewhere in the dark here waits the %s." % [gs.room_name(room), lair["name"]])


## The escort a lair at `depth` gets for the dread creature `key` (one draw for the kind):
## {key, count, budget} or {} for none. Pure but for the RNG.
static func escort(gs: Node, depth: int, key: String, kinds: Array, rng: RandomNumberGenerator) -> Dictionary:
	var b := GameData.balance
	var g := GameData.dungeon
	var levels: Array = gs.party_levels()
	if levels.is_empty() or g.escort_max <= 0:
		return {}
	var total := 0
	for lv in levels:
		total += b.xp_budget_per_character(int(lv), g.escort_difficulty)
	var share := g.escort_share
	if Difficulty.differs(gs, "encounter_share"):
		share *= Difficulty.encounter_share(gs)   # 0.10.0 integration: the difficulty's foes per room, the lair's escort too (1 at standard)
	var budget := float(total) * share - float(GameData.monster(key).xp)
	var max_cr := b.max_cr_for(depth, int(levels.min()))
	var boss_cr := GameData.monster(key).cr
	var fits := func(k: String) -> bool:
		var sp: GameData.MonsterSpec = GameData.monster(k)
		return sp != null and not sp.lair and sp.cr <= max_cr + 0.0001 and sp.cr < boss_cr and sp.xp <= budget + 0.0001
	var options: Array = kinds.filter(func(k): return fits.call(str(k)))
	if options.is_empty():
		options = GameData.monsters.keys().filter(func(k): return GameData.in_common_pool(str(k)) and fits.call(str(k)))   # 0.12.0: not a creature met only in its biomes
	if options.is_empty() or budget <= 0.0:
		return {}
	var most := g.escort_max   # the lair's own cap (not balance.json max_group: the delve's heart is no ordinary room)
	var pick := str(gs._pick_kind(rng, options, budget, most, g.escort_min_spend))
	var xp: int = GameData.monster(pick).xp
	return {"key": pick, "count": clampi(int(floor(budget / xp + 0.0001)), 1, most), "budget": budget}


## The dread creature saw the party (GameState._wake): its words, once.
static func on_wake(gs: Node, id: String) -> void:
	if gs.run_state.is_empty() or str(gs.run_state.get("boss", "")) != id or gs.run_state.get("spoke", false):
		return
	gs.run_state["spoke"] = true
	var lair := lair_of(gs)
	var line := _pick(lair.get("words", []), gs, "lair-words")
	if line != "":
		gs.add_log("gm", "The %s: %s" % [lair["name"], line] if line.begins_with("\u201c") else line)
	gs._emit("lair_woke", {"actor": id, "name": str(lair["name"]), "key": str(lair["creature"])})


## A creature fell (GameState._monster_fell_check, after it is gone): the dread creature's fall
## is the `lair_felled` event, and the delve may be won at once.
static func after_fall(gs: Node, m: Dictionary) -> void:
	if gs.run_state.is_empty() or str(gs.run_state.get("boss", "")) != str(m["id"]) or gs.run_state.get("felled", false):
		return
	gs.run_state["felled"] = true
	var lair := lair_of(gs)
	var line := _pick(lair.get("felled", []), gs, "lair-felled")
	if line != "":
		gs.add_log("gm", line)
	gs._emit("lair_felled", {"actor": m["id"], "key": m["key"], "name": m["name"], "pos": m["pos"]})
	check_won(gs)


## The delve is won once the dread creature has fallen and no fight goes on
## (GameState._check_combat_over, after_fall).
static func check_won(gs: Node) -> void:
	if gs.game_over or gs.run_state.is_empty() or not gs.run_state.get("felled", false) or gs.mode != "explore":
		return
	gs.run_state["won"] = true
	gs.game_over = true
	var lair := lair_of(gs)
	gs.add_log("system", "The %s has fallen: the delve is won!" % lair["name"])
	gs._emit("delve_won", {"name": str(lair["name"]), "key": str(lair["creature"])})
	delve_over(gs, true)


## The end of a run with a goal, won or lost: the `delve_over` event with the facts (world,
## seed, run length, levels, the heroes) and RunStats' numbers, and the GM's `delve_over`
## turn for its closing paragraph. Nothing for a run without a goal (it ends as before).
static func delve_over(gs: Node, won: bool) -> void:
	if not active(gs):
		return
	var w: WorldSetting = gs.world()
	var lair := lair_of(gs)
	var heroes: Array = []
	for id in gs.player_order:
		var h: Dictionary = gs.players[id]
		heroes.append({"id": id, "name": str(h["name"]), "class": str(h.get("class", "")), "species": str(h.get("species", "")),
			"level": int(h.get("level", 1)), "alive": not h.get("dead", false), "standing": int(h["hp"]) > 0,
			"title": str(h.get("title", "")), "earned": str(lair["title"]) if won and not h.get("dead", false) else ""})
	var stats: Dictionary = gs.run_stats.to_dict()
	var ev := {
		"won": won, "world": gs.setting_id, "world_name": w.name if w != null else "the classic dungeon",
		"seed": int(gs.world_seed), "run_length": str(gs.run_length), "levels_total": levels_of(gs.run_length),
		"level": int(gs.dungeon_level) + 1, "lair": str(lair["name"]), "heroes": heroes, "stats": stats,
		"closing": _pick(lair.get("won" if won else "lost", []), gs, "closing"),
		"difficulty": Difficulty.describe(gs.difficulty if not gs.difficulty.is_empty() else Difficulty.resolve(Difficulty.STANDARD)),   # 0.10.0 T4's words: "Story", "Custom (...)"
	}
	ev["hoard"] = Loot.hoard_facts(gs)   # 0.11.0 T4: the lair's hoard, for the end screen
	gs._emit("delve_over", ev)   # GameState._remember_event hands it to the GM (GameMaster.delve_over_event) for the closing paragraph


## The goal as the GM's STATE sees it (GameState.goal_for_gm(), read by GameMaster.add_run_state()
## for the 0.10.0 T4 prompt): {levels, level, lair, creature, found, here}; {} in a delve with no
## goal. `lair` is the lair room's name once its door is open, `found` whether it is, `here`
## whether a standing hero is in it; `creature` the world's name for its dread creature.
static func goal_for_gm(gs: Node) -> Dictionary:
	if not active(gs):
		return {}
	var lair := lair_of(gs)
	var found: bool = not gs.run_state.is_empty() and gs.run_state.has("room")
	var room_name := "the heart of the delve"
	var here := false
	if found:
		var rid: int = int(gs.run_state["room"])
		if rid >= 0 and rid < gs.dungeon.rooms.size():
			room_name = gs.room_name(gs.dungeon.rooms[rid])
			for id in gs.living_players():
				if gs.dungeon.room_at(gs.players[id]["pos"]) == rid:
					here = true
	return {"levels": levels_of(gs.run_length), "level": int(gs.dungeon_level) + 1, "lair": room_name,
		"creature": str(lair.get("name", "")), "found": found, "here": here,
		"felled": bool(gs.run_state.get("felled", false))}


## A line of `lines` picked by the dungeon's own RNG for `what` (the dice are untouched).
static func _pick(lines: Array, gs: Node, what: String) -> String:
	if lines.is_empty():
		return ""
	var rng: RandomNumberGenerator = gs.dungeon.rng_for("%s:%d:%d" % [what, int(gs.world_seed), int(gs.dungeon_level)])
	return str(lines[rng.randi() % lines.size()])


# --- havens ------------------------------------------------------------------------------------

## The room is a haven in this delve: a run with a goal, in a world whose havens name its kind.
static func is_haven(gs: Node, room: Dictionary) -> bool:
	var w: WorldSetting = gs.world()
	return active(gs) and w != null and str(room.get("kind", "")) in w.haven_kinds


## The haven rooms of this level (ids), where a long rest may be taken too (Spellcasting).
static func haven_rooms(gs: Node) -> Array:
	var out: Array = []
	if not active(gs) or gs.dungeon == null:
		return out
	for room in gs.dungeon.rooms:
		if is_haven(gs, room):
			out.append(int(room["id"]))
	return out


## The chance a long rest is broken: goal.haven_interrupt_chance when every standing hero is in
## a haven, else balance.json long_rest.interrupt_chance (or the difficulty's, 0.10.0 T4), whichever is lower.
static func rest_interrupt_chance(gs: Node) -> float:
	var base: float = Difficulty.long_rest_interrupt(gs)   # balance.json's, or the difficulty's (0.10.0 T4)
	var havens := haven_rooms(gs)
	if havens.is_empty():
		return base
	for id in gs.living_players():
		if not gs.dungeon.room_at(gs.players[id]["pos"]) in havens:
			return base
	return minf(base, GameData.dungeon.haven_interrupt_chance)   # a haven is never less safe than the open dungeon


## A haven's door opened (GameState._open_door_at): the world's warm line and a `haven` event.
static func on_room_opened(gs: Node, hero: Dictionary, room: Dictionary) -> void:
	if not is_haven(gs, room):
		return
	var w: WorldSetting = gs.world()
	if not w.haven_lines.is_empty():
		var rng: RandomNumberGenerator = gs.dungeon.rng_for("haven:%d" % int(room["id"]))
		gs.add_log("gm", str(w.haven_lines[rng.randi() % w.haven_lines.size()]))
	gs._emit("haven", {"actor": hero["id"], "room": int(room["id"]), "name": gs.room_name(room)})


# --- the omens line ------------------------------------------------------------------------------

## What the omens line under the banner shows (view only; every peer can work it out): {clock,
## of, portents: [the portents the clock has reached, in order], next: steps to the next one}.
## {} in the classic dungeon (no threat clock).
static func omens(gs: Node) -> Dictionary:
	var w: WorldSetting = gs.world()
	if w == null or w.portents.is_empty():
		return {}
	var of := GameData.balance.threat_max
	@warning_ignore("integer_division")
	var every := maxi(1, of / w.portents.size())
	var clock := clampi(int(gs.threat), 0, of)
	var told: Array = []
	@warning_ignore("integer_division")
	for i in mini(clock / every, w.portents.size()):
		told.append(str(w.portents[i]))
	var nxt := -1
	if told.size() < w.portents.size():
		nxt = every * (told.size() + 1) - clock
	return {"clock": clock, "of": of, "portents": told, "next": nxt, "portents_total": w.portents.size()}


# --- the chronicle and titles -----------------------------------------------------------------

## A title a hero may carry (cosmetic): one of the lairs' titles (each world's, the classic
## one), else "". A friend's hello is untrusted: anything else is dropped.
static func clean_title(v: Variant) -> String:
	if typeof(v) != TYPE_STRING:
		return ""
	var t := str(v).strip_edges()
	return t if t != "" and t in known_titles() else ""


static func known_titles() -> Array:
	var out: Array = [str(CLASSIC_LAIR["title"])]
	for id in GameData.settings:
		var t := str(GameData.settings[id].lair.get("title", ""))
		if t != "" and not t in out:
			out.append(t)
	return out


## The title a hero brings to the next delve of the same party: the one it had, or this
## delve's lair title if it lived through the win (GameState.party_for_restart()).
static func title_for_restart(gs: Node, h: Dictionary) -> String:
	if not gs.run_state.is_empty() and gs.run_state.get("won", false) and not h.get("dead", false):
		return str(lair_of(gs)["title"])
	return str(h.get("title", ""))


## The world memory's line of those who went before (GameState.new_game, from run_options
## `legend`, recorded in the start): clamped and validated as the GM's `remember` is (one line,
## WorldMemory.MAX_NOTE characters, refused when it reads as an instruction or names the
## trademark). Returns the line kept, or "".
static func add_legend(gs: Node, line: Variant) -> String:
	var note := WorldMemory.clean(line, WorldMemory.MAX_NOTE)
	if note.is_empty() or WorldMemory.problem("", note) != "":
		return ""
	WorldMemory.add(gs.memory, "legend", "those who went before", note, -1, "gm")
	return note
