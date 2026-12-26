class_name DebugOps
extends RefCounted
## The dev mode's operations (docs/DEBUG.md, "Dev mode"). Each one is a recorded
## `{type: "debug", op: ..., actor: <host hero>, ...}` intent: GameState.handle_intent()
## takes it only with `debug_enabled` on and only from the host's own player (peer 1), then
## calls run() here. So a session explored in the dev panel replays exactly, and a bug found
## there comes with its replay. Everything random goes through the game's Dice or
## DungeonGenerator.rng_for(); jumps keep the map rebuildable from the seed, the level and
## the doors opened (saves stay loadable), except the few ops marked "breaks saves".
##
## `target` names the hero a hero op changes (any hero; default: the actor).

## Every op, with what it does (the dev panel and docs/DEBUG.md use these words).
const OPS := {
	# the original debug commands (F2-F4, /doors)
	"spawn": "creatures in your room: key, count (1-6), awake (default true)",
	"heal": "heal the whole party (the dead too)",
	"clear": "remove every awake creature, ending the fight",
	"doors": "dress the doors of your room in every look and add stairs (breaks saves)",
	# Jump
	"new_delve": "a new delve for this party (seed, world; 0 = a seed from this game), same classes and levels",
	"goto_level": "go to level N of the deep (1-20), built from the seed like the stairs",
	"jump_biome": "go to the first level of a world's biome (world, biome; 0.12.0): in this delve when it has it, else a new delve for this party in that world on a seed that reaches it",
	"find_room": "open doors breadth-first until a room of a kind appears (or 'stairs', 'secret', 'lair' on a run's last level), then go there",
	"arena": "the dev arena: the room next to the entrance opened and emptied, the party gathered at the entrance",
	# Spawn
	"item": "an item on the floor of your room",
	"spawn_item": "an item by catalogue key (0.11.0): into a hero's pack (target, n 1-20), or on your room's floor (floor: true)",
	"gold": "coins for a hero, in copper (cp; negative takes, never below 0)",
	"door": "a lock, a trap or a secret on one of your room's doors (index into its doors; secret breaks saves)",
	"stairs": "stairs down in your room if the level has none (breaks saves)",
	# Heroes
	"rebuild": "a hero's class, species or background, at the same level; or its Fighting Style (style) or Divine Order (order)",
	"weapon": "a hero's melee weapon (any in heroes.json: try each Weapon Mastery), its attack and damage worked out again",
	"set_level": "a hero's level 1-5, through the level-up code",
	"set_hp": "a hero's HP (0 = down and dying)",
	"set_xp": "a hero's XP; out of a fight the levels it reaches follow",
	"give": "an item into a hero's pack",
	"take": "an item out of a hero's pack (by index)",
	"down": "a hero drops to 0 HP, dying",
	"kill": "a hero dies",
	"revive": "a hero back on their feet at full HP (also after a wipe)",
	"spells": "a caster's spell slots full again, Arcane Recovery back, a long rest free on this level, prepared spells open to change",
	"inspire": "Heroic Inspiration for a hero, armed (on, the default), or taken away (off)",
	"god": "god mode on or off: heroes take no damage",
	"free": "free actions and moves on or off: a hero's turn keeps its moves, action and bonus action",
	"condition": "a condition on or off (id, on): on a hero (target), or on the nearest awake creature (creature: true); until, rounds, save, dc for its duration",
	# Map
	"reveal": "open every door within N rooms of yours",
	"teleport": "a hero (or the whole party) to a room",
	# Story
	"gm_event": "send the game master an event (room revealed, player words, check result, fight over, short rest, level up)",
	"threat_next": "advance the threat clock to the next portent",
	"reveal_secret": "reveal one of the world's secrets (through apply_gm_response)",
	"remember": "add a line to the world memory (through apply_gm_response)",
}
## The ops that existed before the dev mode: refused after a wipe, as they always were,
## so older replays reproduce. Every newer op also works after the party has fallen.
const LEGACY := ["spawn", "heal", "clear", "doors"]
## Room kinds find_room knows besides the data's room kinds.
const SPECIAL_ROOMS := ["stairs", "secret", "lair"]   # lair (0.10.0): the last level's heart (goto_level there first)
## Sample GM events for the Story tab: kind -> text (as the rules send them).
const GM_SAMPLES := {
	"room_revealed": "",   # filled from the hero's room
	"player_action": "%s says/does: I hold my lamp high and call out: is anyone there?",
	"check_result": "%s tries Wisdom (Perception) against DC 12: 15, a success.",
	"combat_over": "The party won the fight.",
	"short_rest": "The party takes a short rest by the last door.",
	"level_up": "%s reaches level 2.",
}
const MAX_OPENINGS := 80   # find_room and reveal open at most this many doors per op


static func allowed_when_over(intent: Dictionary) -> bool:
	return not str(intent.get("op", "")) in LEGACY


## Runs one op for `hero` (the actor, a host hero). The caller counts _debug_ops first.
static func run(hero: Dictionary, intent: Dictionary) -> void:
	var gs := GameState
	var op := str(intent.get("op", ""))
	var target: Dictionary = hero
	var tid := str(intent.get("target", ""))
	if tid != "" and gs.players.has(tid):
		target = gs.players[tid]
	match op:
		"spawn":
			_spawn(hero, intent)
		"heal":
			for id in gs.player_order:
				var h: Dictionary = gs.players[id]
				h["dead"] = false
				gs._revive(h, int(h["max_hp"]))
			gs.add_log("system", "[debug] party healed")
		"clear":
			_clear_fight(func(k): gs.add_log("system", "[debug] removed %d awake monsters" % k))
		"doors":
			_dress_doors(hero)
		"new_delve":
			_new_delve(intent)
		"goto_level":
			_goto_level(hero, clampi(int(intent.get("level", 1)), 1, 20))
		"jump_biome":
			_jump_biome(hero, intent)
		"find_room":
			_find_room(hero, str(intent.get("kind", "")))
		"arena":
			_arena(hero)
		"item":
			_item(hero, str(intent.get("item", "")))
		"spawn_item":
			_spawn_item(hero, target, intent)
		"gold":
			_gold(target, intent)
		"door":
			_door(hero, intent)
		"stairs":
			_stairs(hero)
		"rebuild":
			_rebuild(target, intent)
		"weapon":
			_weapon(target, str(intent.get("weapon", "")))
		"set_level":
			_set_level(target, clampi(int(intent.get("level", 1)), 1, GameData.levels.max_level))
		"set_hp":
			_set_hp(target, int(intent.get("hp", 1)))
		"set_xp":
			target["xp"] = clampi(int(intent.get("xp", 0)), 0, 1000000)
			gs.add_log("system", "[debug] %s has %d XP" % [target["name"], int(target["xp"])])
			gs._check_level_ups()
		"give":
			var item_name := str(intent.get("item", "")).strip_edges().left(48)
			if item_name != "":
				var st := Inventory.legacy_stack(item_name, gs.setting_id)   # 0.11.0 T2: a key or an old name, as a stack
				Inventory.add(target, str(st["key"]), 1, {"name": st["name"]} if st.has("name") else {})
				gs.add_log("system", "[debug] %s gets %s" % [target["name"], gs.item_display_name(item_name)])
				gs._emit("pickup", {"actor": target["id"], "item": item_name, "pos": target["pos"]})
		"take":
			var i := int(intent.get("index", -1))
			if i >= 0 and i < target["inventory"].size():
				var gone = Inventory.stacks(target)[i]
				Inventory._take(target, str(gone["key"]), int(gone.get("n", 1)))   # 0.11.0 T2: the whole stack, unequipped
				gs.add_log("system", "[debug] %s loses %s" % [target["name"], Inventory.display_name(gs, gone)])
		"down":
			_set_hp(target, 0)
		"kill":
			_kill(target)
		"revive":
			_revive(target)
		"spells":
			if Spellcasting.dev_refill(gs, target):
				gs.add_log("system", "[debug] %s's spell slots refilled" % target["name"])
		"inspire":
			var on_i = intent.get("on", true)
			if on_i is bool and not on_i:
				target.erase("inspiration")
				target.erase("inspiration_armed")
				gs.add_log("system", "[debug] %s has no Heroic Inspiration" % target["name"])
			elif not Inspiration.grant(gs, target, "dev", "dev mode"):
				gs.add_log("system", "[debug] %s already has Heroic Inspiration" % target["name"])
		"god", "free":
			var on = intent.get("on", not gs.dev.get(op, false))
			if on is bool and on:
				gs.dev[op] = true
			else:
				gs.dev.erase(op)
			gs.add_log("system", "[debug] %s %s" % ["god mode" if op == "god" else "free actions and moves", "on" if gs.dev.has(op) else "off"])
			if op == "free" and gs.dev.has("free"):
				refill(target)
		"condition":
			_condition(hero, target, intent)
		"reveal":
			_reveal(hero, clampi(int(intent.get("rooms", 1)), 1, 10))
		"teleport":
			_teleport(hero, intent)
		"gm_event":
			_gm_event(hero, str(intent.get("kind", "")))
		"threat_next":
			_threat_next()
		"reveal_secret":
			_reveal_secret(hero, intent)
		"remember":
			_remember(hero, intent)
		_:
			gs.add_log("system", "[debug] unknown op '%s'" % op)


## Op "condition": gives or takes condition `id` (data/rules/conditions.json) through
## Conditions, from the source "dev mode", on the target hero or (creature: true) the awake
## creature nearest the actor; on: true / false, default the opposite of now; a duration from
## until (Conditions.UNTIL), rounds, save (an ability) and dc.
static func _condition(hero: Dictionary, target: Dictionary, intent: Dictionary) -> void:
	var gs := GameState
	var id := str(intent.get("id", ""))
	if GameData.condition(id) == null:
		gs.add_log("system", "[debug] unknown condition '%s' (known: %s)" % [id, ", ".join(GameData.conditions.keys())])
		return
	var who: Dictionary = target
	if intent.get("creature", false):
		who = {}
		var best := 1 << 30
		for mid in gs._sorted_awake_ids():
			var d := Rules.squares_between(gs.monsters[mid]["pos"], hero["pos"])
			if d < best:
				best = d
				who = gs.monsters[mid]
		if who.is_empty():
			gs.add_log("system", "[debug] no awake creature to give %s" % id)
			return
	var on = intent.get("on", not Conditions.has(who, id))
	if on is bool and not on:
		Conditions.remove(gs, who, id)
		gs.add_log("system", "[debug] %s: %s off" % [who.get("name", "?"), id])
		return
	var duration := {"until": str(intent.get("until", "permanent")), "rounds": int(intent.get("rounds", 1))}
	if str(intent.get("save", "")) in Rules.ABILITIES:
		duration["save"] = {"ability": str(intent["save"]), "dc": int(intent.get("dc", 10))}
	var ok := Conditions.apply(gs, who, id, {"id": "debug", "name": "dev mode"}, duration)
	gs.add_log("system", "[debug] %s: %s %s" % [who.get("name", "?"), id, "on" if ok else "refused (immune, or fallen)"])


## With free actions on (op "free"): a hero acting in a fight gets its moves, action,
## bonus action and Reaction back before each of its inputs.
static func refill(hero: Dictionary) -> void:
	hero["moves_left"] = maxi(int(hero["moves_left"]), int(hero["speed"]))
	hero["has_action"] = true
	hero["has_bonus_action"] = true
	hero["has_reaction"] = true


# --- the original commands ------------------------------------------------------------

static func _spawn(hero: Dictionary, intent: Dictionary) -> void:
	var gs := GameState
	var key := str(intent.get("key", ""))
	var rid: int = gs.dungeon.room_at(hero["pos"])
	if not GameData.monsters.has(key) or rid < 0:
		gs.add_log("system", "[debug] can't spawn '%s' here (known: %s; must be inside a room)" % [key, ", ".join(GameData.monsters.keys())])
		return
	var awake = intent.get("awake", true)
	var wake: bool = not (awake is bool) or awake
	var rng: RandomNumberGenerator = gs.dungeon.rng_for("debug:%d" % gs._debug_ops)
	var n := 0
	for i in clampi(int(intent.get("count", 1)), 1, 6):
		if gs._spawn_monster(key, gs.dungeon.rooms[rid], rng, wake):
			n += 1
	gs.add_log("system", "[debug] spawned %d %s%s" % [n, key, "" if wake else " (asleep)"])
	if wake and gs.mode == "explore" and gs._any_monster_awake():
		gs._start_combat()


## Removes every awake creature, says so (`told`, given how many), ends the fight.
static func _clear_fight(told: Callable = Callable()) -> int:
	var gs := GameState
	var n := 0
	for id in gs._sorted_awake_ids():
		gs._remove_monster(id)
		n += 1
	if told.is_valid():
		told.call(n)
	gs._check_combat_over()
	return n


static func _dress_doors(hero: Dictionary) -> void:
	# Every door look at once, for screenshots: the doors of the hero's room become
	# locked, trapped (found) and secret (found), and stairs appear in the room if the
	# level has none. Such a map no longer rebuilds, so a save made after this won't load.
	var gs := GameState
	var rid: int = gs.dungeon.room_at(hero["pos"])
	if rid < 0:
		gs.add_log("system", "[debug] stand in a room for /doors")
		return
	var looks := [{"lock": true}, {"trap": "poisoned_darts", "trap_found": true}, {"secret": true, "found": true}]
	var doors: Array = gs._room_doors(rid, true)
	for i in mini(doors.size(), looks.size()):
		gs.dungeon.set_door(doors[i], looks[i])
	_put_stairs(rid)
	gs.map_version += 1
	gs.add_log("system", "[debug] %d doors dressed; stairs at %s" % [mini(doors.size(), looks.size()), str(gs.dungeon.stairs)])


static func _put_stairs(rid: int) -> void:
	var gs := GameState
	if gs.dungeon.stairs == DungeonGenerator.NO_STAIRS:
		var c: Vector2i = gs.dungeon.rooms[rid]["center"] + Vector2i(1, 1)
		gs.dungeon.tiles[c] = DungeonGenerator.Tile.STAIRS_DOWN
		gs.dungeon._changed[c] = true
		gs.dungeon.stairs = c


# --- Jump ------------------------------------------------------------------------------

## A new delve: the same heroes (classes, species, backgrounds, builds and levels) on a new
## seed and world. The recording starts again here ("new"), and the levels, god mode and
## free moves are put back by recorded debug intents after it, so its replay reproduces.
static func _new_delve(intent: Dictionary) -> void:
	var gs := GameState
	var seed_value := int(intent.get("seed", 0))
	if seed_value <= 0:
		seed_value = gs.dungeon.rng_for("dev-seed:%d" % gs._debug_ops).randi_range(1, 2000000000)
	var world := str(intent.get("world", gs.setting_id))
	if world == "classic":
		world = ""
	var owners: Array = []
	var levels: Array = []
	for id in gs.player_order:
		owners.append(int(gs.players[id]["owner"]))
		levels.append(int(gs.players[id].get("level", 1)))
	var party: Array = gs.party_for_restart(owners)
	var flags: Dictionary = gs.dev.duplicate()
	if gs.run_length != "":
		gs.run_options = {"run_length": gs.run_length}   # 0.10.0: the same run length (recorded in the new start)
	gs.new_game_with_party(seed_value, party, world)
	if gs.player_order.is_empty():
		return
	var actor: String = gs.player_order[0]
	for i in mini(levels.size(), gs.player_order.size()):
		if int(levels[i]) > 1:
			gs.handle_intent(1, {"type": "debug", "op": "set_level", "level": int(levels[i]), "target": gs.player_order[i], "actor": actor})
	for f in flags:
		gs.handle_intent(1, {"type": "debug", "op": f, "on": true, "actor": actor})
	# (no log line of its own here: the new recording starts at "new", so it must hold only
	# what its replay rebuilds; new_game() already says "A new delve begins ...")


static func _goto_level(hero: Dictionary, level: int) -> void:
	var gs := GameState
	if gs.mode == "combat":
		_clear_fight()
		if gs.mode == "combat":   # nothing awake left, yet still a fight (e.g. only heroes): end it
			gs.mode = "explore"
			gs.initiative.clear()
			gs._init_order.clear()
			gs._emit("combat_end", {})
	gs.dungeon_level = level - 2   # _descend() goes one down from here
	gs._descend(hero)
	gs.add_log("system", "[debug] level %d of the deep" % level)


## 0.12.0 T1: to the first level of `biome` in `world` ("classic" or "" for the classic dungeon).
## This delve's own seed and world when it reaches that biome (a goto_level); else a new delve
## for this party (as new_delve: the recording starts again) in that world, on the first seed
## from this one up that reaches it, and a recorded goto_level after it. Unknown: a log line.
static func _jump_biome(hero: Dictionary, intent: Dictionary) -> void:
	var gs := GameState
	var world := str(intent.get("world", gs.setting_id))
	if world == "classic":
		world = ""
	var biome := str(intent.get("biome", ""))
	if (world != "" and GameData.setting(world) == null) or not biome in Biomes.all_for(world):
		gs.add_log("system", "[debug] no biome '%s' in %s (known: %s)" % [biome, world if world != "" else "the classic dungeon", ", ".join(Biomes.all_for(world))])
		return
	if world == gs.setting_id:
		var lv := Biomes.level_of(world, biome, gs.world_seed)
		if lv > 0:
			_goto_level(hero, lv)
			gs.add_log("system", "[debug] the %s" % Biomes.info(biome, world).get("name", biome))
			return
	var seed_value := gs.world_seed
	for i in 1000:
		seed_value = gs.world_seed + 1 + i
		if Biomes.level_of(world, biome, seed_value) > 0:
			break
	_new_delve({"seed": seed_value, "world": world if world != "" else "classic"})
	if gs.player_order.is_empty():
		return
	var lv2 := Biomes.level_of(world, biome, gs.world_seed)
	if lv2 > 1:
		gs.handle_intent(1, {"type": "debug", "op": "goto_level", "level": lv2, "actor": gs.player_order[0]})


## Opens the door at p as the dev mode does: no lock, trap or noise; the room behind is
## built and filled like any other (its creatures asleep). Returns the room, or {}.
static func _open(p: Vector2i, hero: Dictionary) -> Dictionary:
	var gs := GameState
	var room: Dictionary = gs.dungeon.open_door(p)
	gs.map_version += 1
	if room.is_empty():
		gs._emit("door_blocked", {"actor": hero["id"], "pos": p})
		return {}
	gs._populate_room(room)
	var ev := {"actor": hero["id"], "pos": p, "room": room["id"], "kind": room["kind"], "name": gs.room_name(room)}
	if room.has("stairs"):
		ev["stairs"] = room["stairs"]
	gs._emit("door_open", ev)
	Shop.on_room_opened(gs, room)   # 0.11.0 T3: the peddler by the stairs, as through a real door
	return room


static func _room_is(room: Dictionary, kind: String) -> bool:
	match kind:
		"stairs":
			return room.has("stairs")
		"secret":
			return room.get("secret", false)
		"lair":
			return room.get("lair", false)
	return str(room.get("kind", "")) == kind


## Every room id at most `steps` doorways from room `from` (it included), breadth-first.
static func _rooms_within(from: int, steps: int) -> Dictionary:
	var gs := GameState
	var dist := {from: 0}
	# rooms are linked by their entry: a room's parent is the room whose wall it opens from
	var links := {}
	for r in gs.dungeon.rooms:
		links[int(r["id"])] = []
	for r in gs.dungeon.rooms:
		if int(r["id"]) != 0:   # the start room has no way in
			var parent := _parent_of(r)
			if parent >= 0:
				links[parent].append(int(r["id"]))
				links[int(r["id"])].append(parent)
	var queue: Array = [from]
	while not queue.is_empty():
		var id: int = queue.pop_front()
		if int(dist[id]) >= steps:
			continue
		for other in links.get(id, []):
			if not dist.has(other):
				dist[other] = int(dist[id]) + 1
				queue.append(other)
	return dist


## The room a room was opened from (the room beside its entry's corridor), or -1.
static func _parent_of(room: Dictionary) -> int:
	var gs := GameState
	var entry: Vector2i = room["entry"]
	# walk back along the corridor from the entry, away from the room
	var rect: Rect2i = room["rect"]
	for d in DungeonGenerator.DIRS:
		var p: Vector2i = entry + d
		if rect.has_point(p):
			continue
		for i in 12:
			var rid: int = gs.dungeon.room_at(p)
			if rid >= 0 and rid != int(room["id"]):
				return rid
			var t: int = gs.dungeon.get_tile(p)
			if t != DungeonGenerator.Tile.FLOOR and t != DungeonGenerator.Tile.DOOR_OPEN:
				break
			p += d
	return -1


## Breadth-first from the hero's room: opens doors (nearest rooms first) until a room of
## `kind` exists on this level, then gathers the party there.
static func _find_room(hero: Dictionary, kind: String) -> void:
	var gs := GameState
	if not (kind in GameData.dungeon.room_kinds or kind in SPECIAL_ROOMS or kind == GameData.dungeon.start_kind or kind == GameData.dungeon.landing_kind):
		gs.add_log("system", "[debug] no room kind '%s' (known: %s)" % [kind, ", ".join(GameData.dungeon.room_kinds + SPECIAL_ROOMS)])
		return
	var found := -1
	for r in gs.dungeon.rooms:
		if _room_is(r, kind):
			found = int(r["id"])
			break
	var opened := 0
	var start: int = gs.dungeon.room_at(hero["pos"])
	if start < 0:
		start = 0
	while found < 0 and opened < MAX_OPENINGS and not gs.dungeon.doors.is_empty():
		var p := _nearest_door(start)
		if p == GameState.NO_TILE:
			break
		var room := _open(p, hero)
		opened += 1
		if not room.is_empty() and _room_is(room, kind):
			found = int(room["id"])
	if found < 0:
		gs.add_log("system", "[debug] no %s found after opening %d doors" % [kind, opened])
		return
	_gather(gs.dungeon.rooms[found], "")
	gs.add_log("system", "[debug] %s found (room %d) after opening %d doors" % [kind, found, opened])
	gs.gm_event.emit({"kind": "room_revealed", "text": gs._describe_room(gs.dungeon.rooms[found]), "actor": hero["id"], "chain": 0})


## The unexplored door of the room fewest doorways from `from` (then the lowest room id,
## then the position): breadth-first order, the same on every run.
static func _nearest_door(from: int) -> Vector2i:
	var gs := GameState
	var dist := _rooms_within(from, 1000)
	var best := GameState.NO_TILE
	var best_key := []
	for p in gs.dungeon.doors:
		var rid := int(gs.dungeon.doors[p]["room"])
		var key := [int(dist.get(rid, 100000)), rid, p.x, p.y]
		if best == GameState.NO_TILE or key < best_key:
			best = p
			best_key = key
	return best


static func _arena(hero: Dictionary) -> void:
	var gs := GameState
	var start: Dictionary = gs.dungeon.rooms[0]
	var room := {}
	for r in gs.dungeon.rooms:
		if int(r["id"]) != 0 and _parent_of(r) == 0:
			room = r
			break
	if room.is_empty():
		var doors: Array = gs._room_doors(0, false)
		for p in doors:
			room = _open(p, hero)
			if not room.is_empty():
				break
	if room.is_empty():
		gs.add_log("system", "[debug] no room next to the entrance")
		return
	for id in gs.monsters.keys():
		if int(gs.monsters[id]["room"]) == int(room["id"]):
			gs._remove_monster(id)
	gs._check_combat_over()
	_gather(start, "")
	gs.add_log("system", "[debug] the dev arena: %s next to the entrance, empty" % gs.room_name(room))


## Puts heroes on free floor in `room` (one hero: `only`; else the whole party).
static func _gather(room: Dictionary, only: String) -> void:
	var gs := GameState
	for id in gs.player_order:
		if only != "" and id != only:
			continue
		var h: Dictionary = gs.players[id]
		var p := _free_floor(room, id)
		if p == GameState.NO_TILE:
			continue
		h["pos"] = p
		gs._emit("spawned", {"actor": id, "pos": p})
	gs._update_awareness()


static func _free_floor(room: Dictionary, hero_id: String) -> Vector2i:
	var gs := GameState
	var c: Vector2i = room["center"]
	for r in range(0, 8):
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				var p := c + Vector2i(x, y)
				if gs.dungeon.room_at(p) != int(room["id"]) or gs.dungeon.get_tile(p) != DungeonGenerator.Tile.FLOOR:
					continue
				var who: String = gs.player_at(p)
				if (who == "" or who == hero_id) and gs.monster_at(p) == "" and p != gs.dungeon.stairs:
					return p
	return GameState.NO_TILE


# --- Spawn -------------------------------------------------------------------------------

## Every item name the dev panel offers: the rules' items, then this world's.
static func item_names() -> Array:
	var out: Array = []
	for id in GameData.consumables:
		out.append(GameData.consumables[id].name)
	for n in GameData.flavor_items:
		if not n in out:
			out.append(n)
	var w := GameState.world()
	if w != null:
		for n in w.items:
			if not n in out:
				out.append(n)
	return out


static func _item(hero: Dictionary, item_name: String) -> void:
	var gs := GameState
	item_name = item_name.strip_edges().left(48)
	var rid: int = gs.dungeon.room_at(hero["pos"])
	if item_name == "" or rid < 0:
		gs.add_log("system", "[debug] stand in a room to drop an item")
		return
	var before: int = gs.items.size()
	gs._place_item(item_name, gs.dungeon.rooms[rid], gs.dungeon.rng_for("debug-item:%d" % gs._debug_ops))
	gs.add_log("system", "[debug] %s %s" % [gs.item_display_name(item_name), "lies on the floor" if gs.items.size() > before else "found no free floor"])


## Op "spawn_item" (0.11.0 T5): {key, n?, floor?, target?}: any catalogue item (ItemLookup:
## GameData.item() once T1 is merged), into the target hero's pack through the inventory
## (item_gained from "dev"), or with floor: true on a free tile of the actor's room, as a floor
## item carrying its key and count.
static func _spawn_item(hero: Dictionary, target: Dictionary, intent: Dictionary) -> void:
	var gs := GameState
	var key := str(intent.get("key", "")).strip_edges().left(64)
	var it := ItemLookup.item(key)
	if it.is_empty():
		gs.add_log("system", "[debug] no item '%s' in the catalogue" % key)
		return
	var v = intent.get("n", 1)
	var n := clampi(int(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else 1, 1, 20)
	var label := "%s%s" % [str(it["name"]), " x%d" % n if n > 1 else ""]
	if intent.get("floor", false) == true:
		var rid: int = gs.dungeon.room_at(hero["pos"])
		if rid < 0:
			gs.add_log("system", "[debug] stand in a room to drop an item")
			return
		var before: int = gs.items.size()
		var p: Vector2i = gs._random_free_tile(gs.dungeon.rooms[rid], gs.dungeon.rng_for("debug-item:%d" % gs._debug_ops))
		if p != GameState.NO_TILE:
			gs.items.append(Inventory.floor_item(gs, key, n, p))   # T2's floor item: key, n, its name
		gs.add_log("system", "[debug] %s %s" % [label, "lies on the floor" if gs.items.size() > before else "found no free floor"])
		return
	ItemLookup.add(target, key, n)
	gs.add_log("system", "[debug] %s gets %s" % [target["name"], label])
	gs._emit("item_gained", {"actor": target["id"], "key": key, "n": n, "from": "dev"})


## Op "gold" (0.11.0 T5): {cp, target?}: coins in copper (negative takes; never below 0).
static func _gold(target: Dictionary, intent: Dictionary) -> void:
	var gs := GameState
	var v = intent.get("cp", 0)
	var cp := clampi(int(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else 0, -100000000, 100000000)
	var before := ItemLookup.gold(target)
	ItemLookup.add_gold(target, cp)
	var after := ItemLookup.gold(target)
	gs.add_log("system", "[debug] %s has %s" % [target["name"], ItemLookup.gold_text(after)])
	gs._emit("gold", {"actor": target["id"], "cp": after - before, "from": "dev"})


## {door: index into the room's doors (hidden ones too), feature: lock | trap | secret |
## plain, trap?: trap id}. Locks and traps keep saves loadable; a secret doesn't.
static func _door(hero: Dictionary, intent: Dictionary) -> void:
	var gs := GameState
	var rid: int = gs.dungeon.room_at(hero["pos"])
	var doors: Array = gs._room_doors(rid, false) if rid >= 0 else []
	var i := int(intent.get("door", 0))
	if i < 0 or i >= doors.size():
		gs.add_log("system", "[debug] this room has %d unexplored doors" % doors.size())
		return
	var p: Vector2i = doors[i]
	var rec: Dictionary = gs.dungeon.doors[p]
	match str(intent.get("feature", "")):
		"lock":
			gs.dungeon.set_door(p, {"lock": true})
		"trap":
			var id := str(intent.get("trap", ""))
			if GameData.trap(id) == null:
				id = str(GameData.traps.keys()[0])
			var changes := {"trap": id, "trap_found": intent.get("found", true) == true}
			if GameData.trap(id).on_lock:
				changes["lock"] = true
			gs.dungeon.set_door(p, changes)
		"secret":
			gs.dungeon.set_door(p, {"secret": true, "found": intent.get("found", false) == true})
		"plain":
			gs.dungeon.set_door(p, {"lock": false, "trap": "", "trap_found": false})
		_:
			return
	gs.map_version += 1
	gs.add_log("system", "[debug] the %s door: %s" % [gs._wall_name(rec["dir"]), describe_door(rec)])


## A door record in a few words: "locked, trap (poisoned darts, found), secret (hidden)".
static func describe_door(rec: Dictionary) -> String:
	var parts: Array = []
	if rec.get("lock", false):
		parts.append("locked")
	var t := GameData.trap(str(rec.get("trap", "")))
	if t != null:
		parts.append("trap (%s, %s)" % [t.name, "found" if rec.get("trap_found", false) else "hidden"])
	if rec.get("secret", false):
		parts.append("secret (%s)" % ("found" if rec.get("found", false) else "hidden"))
	return "plain" if parts.is_empty() else ", ".join(parts)


static func _stairs(hero: Dictionary) -> void:
	var gs := GameState
	var rid: int = gs.dungeon.room_at(hero["pos"])
	if rid < 0:
		gs.add_log("system", "[debug] stand in a room for stairs")
		return
	if gs.dungeon.stairs != DungeonGenerator.NO_STAIRS:
		gs.add_log("system", "[debug] this level has its stairs at %s" % str(gs.dungeon.stairs))
		return
	_put_stairs(rid)
	gs.map_version += 1
	gs.add_log("system", "[debug] stairs at %s" % str(gs.dungeon.stairs))


# --- Heroes ------------------------------------------------------------------------------

## A hero made again from a choice ({class, species, background} and any hand-picked parts)
## at level 1, keeping who and where it is and what it carries, then levelled up to `level`
## through Character.level_up() (each level a `level_up` event, as in play).
static func _remake(hero: Dictionary, pick: Dictionary, level: int) -> void:
	var gs := GameState
	var keep := {}
	for k in ["id", "name", "owner", "pos", "color", "inventory"]:
		keep[k] = hero[k]
	if hero.has("conditions"):
		keep["conditions"] = hero["conditions"]   # what ails the hero stays (Unconscious while down)
	var made := Character.build(pick)
	made.merge(Character.level_state(made))
	made.merge({
		"moves_left": int(made["speed"]), "has_action": true, "has_bonus_action": true, "has_reaction": true,
		"disengaged": false, "sneak_used": false, "death_successes": 0, "death_failures": 0, "stable": false, "dead": false,
	})
	var was_down := int(hero.get("hp", 1)) <= 0
	var was_dead: bool = hero.get("dead", false)
	hero.clear()
	hero.merge(made)
	hero.merge(keep, true)
	if not hero.has("choice") and Character.is_custom(pick):
		hero["choice"] = pick
	while int(hero["level"]) < level:
		hero["xp"] = maxi(int(hero["xp"]), Character.xp_for_level(int(hero["level"]) + 1))
		var r := Character.level_up(hero)
		var ev := r.duplicate(true)
		ev["actor"] = hero["id"]
		ev["xp"] = int(hero["xp"])
		ev["next"] = Character.next_level_xp(hero)
		gs._emit("level_up", ev)
	if was_dead:
		hero["hp"] = 0
		hero["dead"] = true
	elif was_down:
		hero["hp"] = 0
	if gs.mode == "combat" and gs.current_actor() == hero["id"]:
		refill(hero)


static func _choice_of(hero: Dictionary) -> Dictionary:
	var raw: Dictionary = hero["choice"].duplicate(true) if typeof(hero.get("choice")) == TYPE_DICTIONARY else {}
	raw.merge({"class": hero.get("class_id", ""), "species": hero.get("species", ""), "background": hero.get("background", "")}, true)
	return raw


static func _rebuild(hero: Dictionary, intent: Dictionary) -> void:
	var gs := GameState
	var raw := _choice_of(hero)
	var changed := false
	for k in ["class", "species", "background"]:
		var v := str(intent.get(k, ""))
		if v != "" and v != str(raw[k]):
			raw[k] = v
			changed = true
	if changed:
		# a new class or background: the hand-picked parts were made for the old one
		raw = {"class": raw["class"], "species": raw["species"], "background": raw["background"]}
	for k in ["style", "order"]:   # a Fighting Style or a Divine Order (0.8.0 T3)
		if typeof(intent.get(k)) == TYPE_STRING and str(intent[k]) != "":
			raw[k] = str(intent[k])
	var pick := Character.choice(raw)
	_remake(hero, pick, int(hero.get("level", 1)))
	gs.add_log("system", "[debug] %s is now the %s (level %d)" % [hero["name"], Character.title(hero), int(hero["level"])])


## The dev mode's weapon swap (0.8.0 T3): any melee weapon of heroes.json, with the attack
## and damage of the ability it uses (Strength, or the better of Strength and Dexterity for a
## Finesse weapon) and its damage type; Weapon Mastery follows the weapon (Character.mastery_of).
static func _weapon(hero: Dictionary, id: String) -> void:
	var gs := GameState
	var w: GameData.WeaponSpec = GameData.weapons.get(id)
	if w == null or w.is_ranged():
		gs.add_log("system", "[debug] '%s' is not a melee weapon in heroes.json" % id)
		return
	var old_mod := Traits.attack_mod(hero, Character.weapon_id_named(str(hero["weapon"])))
	var mod := Traits.attack_mod(hero, id)
	hero["weapon"] = w.name
	hero["damage"] = w.damage + ("%+d" % mod if mod != 0 else "")
	hero["attack_bonus"] = int(hero["attack_bonus"]) - old_mod + mod
	if "damage_type" in w:
		hero["damage_type"] = w.get("damage_type")
	var m := Character.mastery_of(hero, id)
	gs.add_log("system", "[debug] %s now fights with a %s (%s, %+d to hit)%s" % [hero["name"], w.name, hero["damage"], int(hero["attack_bonus"]),
		(", Weapon Mastery: %s" % GameData.tricks.masteries[m]["name"]) if m != "" else ""])


static func _set_level(hero: Dictionary, level: int) -> void:
	var gs := GameState
	_remake(hero, Character.choice(_choice_of(hero)), level)
	gs.add_log("system", "[debug] %s is level %d (%d HP, AC %d)" % [hero["name"], level, int(hero["max_hp"]), int(hero["ac"])])


static func _set_hp(hero: Dictionary, hp: int) -> void:
	var gs := GameState
	hp = clampi(hp, 0, int(hero["max_hp"]))
	if hp == 0:
		if int(hero["hp"]) > 0:   # as Resolve.take_damage() drops a hero (god mode or not)
			hero["hp"] = 0
			gs._emit("hero_down", {"actor": hero["id"]})
			hero["death_successes"] = 0
			hero["death_failures"] = 0
			hero["stable"] = false
			gs.add_log("combat", "%s drops, unconscious and dying!" % hero["name"])
			Conditions.apply(gs, hero, "unconscious", Conditions.DYING)
		gs._check_party_fallen()
		if not gs.game_over and gs.mode == "combat" and gs.current_actor() == hero["id"]:
			gs._advance_turn()
	elif int(hero["hp"]) <= 0:
		hero["dead"] = false
		gs._revive(hero, hp)
		gs.game_over = false
	else:
		hero["hp"] = hp
	gs.add_log("system", "[debug] %s has %d/%d HP" % [hero["name"], int(hero["hp"]), int(hero["max_hp"])])


static func _kill(hero: Dictionary) -> void:
	var gs := GameState
	if not hero.get("dead", false):
		if int(hero["hp"]) > 0:
			_set_hp(hero, 0)
		hero["dead"] = true
		hero["hp"] = 0
		gs._emit("hero_die", {"actor": hero["id"]})
		gs.add_log("combat", "[debug] %s dies." % hero["name"])
		gs._remove_from_initiative(hero["id"])
		gs._check_party_fallen()


static func _revive(hero: Dictionary) -> void:
	var gs := GameState
	hero["dead"] = false
	if int(hero["hp"]) <= 0:
		gs._revive(hero, int(hero["max_hp"]))
	else:
		hero["hp"] = int(hero["max_hp"])
	if gs.game_over:
		gs.game_over = false
	if gs.mode == "combat" and not hero["id"] in gs.initiative:
		gs._join_initiative(hero["id"])
	gs.add_log("system", "[debug] %s is back on their feet" % hero["name"])


# --- Map ---------------------------------------------------------------------------------

## Opens every door of the rooms within `steps - 1` doorways of the hero's room, so every
## room within `steps` doorways is built (breadth-first; at most MAX_OPENINGS doors).
static func _reveal(hero: Dictionary, steps: int) -> void:
	var gs := GameState
	var start: int = gs.dungeon.room_at(hero["pos"])
	if start < 0:
		start = 0
	var opened := 0
	for ring in steps:
		var near := _rooms_within(start, ring)
		var doors: Array = []
		for p in gs.dungeon.doors:
			if near.has(int(gs.dungeon.doors[p]["room"])):
				doors.append(p)
		doors.sort()
		for p in doors:
			if opened >= MAX_OPENINGS or not gs.dungeon.doors.has(p):
				continue
			_open(p, hero)
			opened += 1
	gs._update_awareness()
	gs.add_log("system", "[debug] opened %d doors within %d rooms" % [opened, steps])


## {room: id, target?: hero id or "" for the whole party}
static func _teleport(hero: Dictionary, intent: Dictionary) -> void:
	var gs := GameState
	var rid := int(intent.get("room", -1))
	if rid < 0 or rid >= gs.dungeon.rooms.size():
		gs.add_log("system", "[debug] no room %d (this level has %d)" % [rid, gs.dungeon.rooms.size()])
		return
	var only := str(intent.get("target", ""))
	if only != "" and not gs.players.has(only):
		return
	_gather(gs.dungeon.rooms[rid], only)
	gs.add_log("system", "[debug] %s to room %d (%s)" % [gs.players[only]["name"] if only != "" else "the party", rid, gs.room_name(gs.dungeon.rooms[rid])])


# --- Story -------------------------------------------------------------------------------

## Sends the game master a sample event (its reply goes through apply_gm_response(),
## recorded like any reply).
static func _gm_event(hero: Dictionary, kind: String) -> void:
	var gs := GameState
	if not GM_SAMPLES.has(kind):
		gs.add_log("system", "[debug] GM events: %s" % ", ".join(GM_SAMPLES.keys()))
		return
	var text: String = GM_SAMPLES[kind]
	if kind == "room_revealed":
		var rid: int = gs.dungeon.room_at(hero["pos"])
		text = gs._describe_room(gs.dungeon.rooms[maxi(rid, 0)])
	elif "%s" in text:
		text = text % hero["name"]
	gs.add_log("system", "[debug] GM event: %s" % kind)
	gs.gm_event.emit({"kind": kind, "text": text, "actor": hero["id"], "chain": 0})


static func _threat_next() -> void:
	var gs := GameState
	var w := gs.world()
	if w == null or w.portents.is_empty():
		gs.add_log("system", "[debug] the classic dungeon has no threat clock")
		return
	@warning_ignore("integer_division")
	var every := maxi(1, GameData.balance.threat_max / w.portents.size())
	while gs.threat < GameData.balance.threat_max:
		gs._advance_threat("the dev panel")
		if gs.threat % every == 0:
			break   # a portent step: its portent now waits for the GM
	gs.add_log("system", "[debug] threat %d of %d%s" % [gs.threat, GameData.balance.threat_max, ", a portent waits" if gs.portent_pending >= 0 else ""])


## A GM reply the dev panel makes, applied as the GM's own would be, but inside this
## recorded debug intent (so the reply itself is not recorded a second time).
static func _as_gm(hero: Dictionary, actions: Array, narration: String) -> void:
	var gs := GameState
	var was: bool = gs._record_paused
	gs._record_paused = true
	gs.apply_gm_response({"narration": narration, "actions": actions}, {"kind": "debug", "actor": hero["id"], "chain": 0})
	gs._record_paused = was


static func _reveal_secret(hero: Dictionary, intent: Dictionary) -> void:
	var gs := GameState
	var offered: Array = gs.offered_secrets()
	if offered.is_empty():
		gs.add_log("system", "[debug] no secret left to reveal%s" % (" (the classic dungeon has none)" if gs.world() == null else ""))
		return
	var index := int(intent.get("secret", int(offered[0]["id"])))
	if not offered.any(func(e): return int(e["id"]) == index):
		index = int(offered[0]["id"])
	_as_gm(hero, [{"type": "reveal_secret", "secret": index}], "")


static func _remember(hero: Dictionary, intent: Dictionary) -> void:
	var kind := str(intent.get("kind", "npc"))
	_as_gm(hero, [{"type": "remember", "kind": kind, "name": str(intent.get("name", "Old Wenna")), "note": str(intent.get("note", "keeps the lamp at the stair head"))}], "")
