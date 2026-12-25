extends Node
## Canonical game state (autoload "GameState").
##
## Host-authoritative: only the host (or a single-player game) changes state, and
## only through handle_intent() for player input and apply_gm_response() for the
## AI game master. Clients receive snapshots from Net and redraw. The GM never owns
## state: it proposes actions, the engine validates them and rolls the dice.
## See docs/ARCHITECTURE.md.

signal changed                          # any state change: redraw UI, broadcast to peers
signal log_added(entry: Dictionary)     # {seq, kind, text}; kind: system | gm | player | roll | combat
signal gm_event(event: Dictionary)      # host only: {kind, text, actor, chain}
## One atomic thing that happened, in order: {seq, type, ...}. The rules resolve
## instantly; the presentation (animation, sound) plays these back at its own pace.
## Types and fields: docs/EVENTS.md. Clients get them inside snapshots.
signal game_event(ev: Dictionary)

const NO_TILE := Vector2i(-99999, -99999)
# Every rules and balance number lives in game/data/ (GameData), not here.

var world_seed: int = 0
var dice: Dice
var dungeon: DungeonGenerator
var players: Dictionary = {}         # hero id -> hero
var player_order: Array = []
var monsters: Dictionary = {}        # monster id -> monster
var items: Array = []                # [{id, name, pos}]
var mode: String = "explore"         # explore | combat
var initiative: Array = []           # actor ids, highest first
var turn_index: int = 0
var round_num: int = 0
var game_over: bool = false
var map_version: int = 0
var log_entries: Array = []
var log_seq: int = 0
var event_seq: int = 0               # like log_seq: keeps counting across games, so clients can tell new from old
var recent_events: Array = []        # the last MAX_EVENTS events, for snapshots
const MAX_EVENTS := 256
var _next_id: int = 1
var _gm_spawned: Dictionary = {}     # room id -> monsters the GM added there
var _gm_actions: int = 0             # GM actions applied this game; seeds GM placement RNGs
## The setting ("world") this delve is dressed in: a GameData.settings id, or "" for the
## classic dungeon. Words only: names, room lines, the GM's tone (docs/settings/README.md).
var setting_id: String = ""
var secrets_known: Array = []        # indexes into the setting's secrets the GM has revealed, in order
## The GM's world memory: named people, promises, places, revealed secrets and the fallen
## (WorldMemory; docs/AI_GAME_MASTER.md). Host-side: saved and hashed, not in snapshots.
var memory: Array = []
## What the last GM reply did: {applied: [action types], refused: [action types]}. Not
## game state (never saved or hashed); for the eval harness and the debug overlay.
var last_gm_result: Dictionary = {}
## The threat clock (worlds only): 0..balance.threat_max, filled by doors, long fights and
## natural 1s. At every (threat_max / portents) steps the world's next portent becomes
## `portent_pending` (its index) until a GM turn that saw it in STATE has been applied.
var threat: int = 0
var portent_pending: int = -1
var _gm_took := false                # set by _apply_gm_action when an action takes effect
## Doors, searches and levels (docs/MAP_GENERATION.md#doors). Which level of the deep the
## party is on (0 = the first); only that level is loaded. The rest is per level and
## cleared on the way down: who has searched each room (room id -> [hero ids]; a hero
## searches a room once), rooms where the GM hinted at a secret door (room id -> true:
## searches there have Advantage, passive Perception +5), and the door features the GM
## added per room (room id -> count).
var dungeon_level: int = 0
var searched: Dictionary = {}
var hinted: Dictionary = {}
var _gm_doors: Dictionary = {}
# Indexes, so lookups stay O(1) however many creatures the dungeon holds.
# Derived from `monsters`: kept in step by _place_monster/_remove_monster/_wake/_sleep
# and rebuilt by _rebuild_indexes() after a snapshot. Never sent over the network.
var _monster_at_tile: Dictionary = {}  # Vector2i -> monster id
var _awake_ids: Dictionary = {}        # monster id -> true
var _init_order: Dictionary = {}       # actor id -> [initiative total, dex score], combat only
## Everything needed to replay this game exactly: how it started, then every input to
## the rules in order ({start, inputs}). See Replay and docs/SAVES.md.
var recording: Dictionary = {}
var _record_paused := false
## Debug commands (spawn, heal, end fight) are accepted only when this is on, and only
## from the host's own player (sender 1). They go through handle_intent like any input,
## so they are recorded and replays still reproduce. main.gd turns it on in debug builds.
var debug_enabled := false
var _debug_ops := 0
## The creature whose turn is being played right now ("" otherwise). Never saved: it is
## set and cleared inside _advance_turn(), so a creature that falls to an opportunity
## attack on its own turn leaves the initiative without starting a turn inside a turn.
var _acting_monster := ""


func _ready() -> void:
	GameData.ensure_loaded()


# --- setup -----------------------------------------------------------------

## choices: one {class, species, background} per hero (Character.choice()); missing
## or unknown entries get the default class and its suggestions.
## setting: a setting id, "random" (picked from the seed) or "" for the classic dungeon.
func new_game(seed_value: int, hero_names: Array, owner_peer: int = 1, choices: Array = [], setting: String = "") -> void:
	world_seed = seed_value if seed_value != 0 else randi_range(1, 2000000000)
	dice = Dice.new(world_seed)
	dungeon = DungeonGenerator.new(world_seed)
	GameData.ensure_loaded()
	setting_id = resolve_setting(setting, dungeon)
	secrets_known = []
	memory = []
	threat = 0
	portent_pending = -1
	players.clear()
	player_order.clear()
	monsters.clear()
	items.clear()
	initiative.clear()
	log_entries.clear()
	recent_events.clear()
	_emit("reset", {})
	_gm_spawned.clear()
	_gm_actions = 0
	dungeon_level = 0
	searched = {}
	hinted = {}
	_gm_doors = {}
	_monster_at_tile.clear()
	_awake_ids.clear()
	_init_order.clear()
	mode = "explore"
	turn_index = 0
	round_num = 0
	game_over = false
	_next_id = 1
	var names: Array = []
	var picks: Array = []
	for i in hero_names.size():
		names.append(str(hero_names[i]))
		picks.append(Character.choice(choices[i] if i < choices.size() else {}))
	_debug_ops = 0
	_start_recording({"kind": "new", "seed": world_seed, "heroes": names, "choices": picks, "owner": owner_peer, "setting": setting_id})
	var start := dungeon.create_start_room()
	map_version += 1
	_record_paused = true   # these joins are part of "new", not separate inputs
	for i in names.size():
		add_player(names[i], owner_peer, picks[i])
	_record_paused = false
	var where := "" if world() == null else " in %s" % world().name
	add_log("system", "A new delve begins%s (seed %d). Arrow keys or WASD to move, Enter to speak to the GM." % [where, world_seed])
	if not player_order.is_empty():
		gm_event.emit({"kind": "room_revealed", "text": _describe_room(start), "actor": player_order[0], "chain": 0})
	changed.emit()


## A new delve for the same party: the host's own heroes (owner 1) start it, then
## everyone else rejoins as a fresh hero with the same name and owner. Each rejoin is
## a recorded "join" input after the "new" start, so replays reproduce the restart.
## party: [{name, owner, choice}] in order, as party_for_restart() makes it.
func new_game_with_party(seed_value: int, party: Array, setting: String = "") -> void:
	var host_names: Array = []
	var host_choices: Array = []
	for p in party:
		if int(p.get("owner", 1)) == 1:
			host_names.append(str(p.get("name", "")))
			host_choices.append(p.get("choice", {}))
	new_game(seed_value, host_names, 1, host_choices, setting)
	for p in party:
		if int(p.get("owner", 1)) != 1:
			add_player(str(p.get("name", "")), int(p["owner"]), p.get("choice", {}))


## Who comes back for a new delve: every hero of the host (peer 1), and one hero for
## each other peer in `connected` (friends who left are dropped), each with the class,
## species and background they had (and a hand-picked build, all of it). [{name, owner, choice}].
func party_for_restart(connected: Array) -> Array:
	var party: Array = []
	var seen := {}
	for id in player_order:
		var owner := int(players[id]["owner"])
		if owner != 1 and (seen.has(owner) or not connected.has(owner)):
			continue
		if owner != 1:
			seen[owner] = true
		var h: Dictionary = players[id]
		var picked: Dictionary = h["choice"] if typeof(h.get("choice")) == TYPE_DICTIONARY else {}   # a hand-picked hero keeps its build
		party.append({"name": str(h["name"]), "owner": owner, "choice": Character.choice(picked.merged(
			{"class": h.get("class_id", ""), "species": h.get("species", ""), "background": h.get("background", "")}, true))})
	return party


## A new level-1 hero. `choice` ({class, species, background}) is untrusted (a
## friend's hello): Character.choice() keeps only known ids.
func add_player(hero_name: String, owner_peer: int, choice: Variant = {}) -> String:
	var pick := Character.choice(choice)
	_record(["join", hero_name, owner_peer, pick])
	var id := "h%d" % _next_id
	_next_id += 1
	var inventory: Array = []
	for item_name in GameData.balance.starting_items:
		inventory.append(item_name)
	var hero := Character.build(pick)
	hero.merge(Character.level_state(hero))   # xp, level feature uses, Extra Attack / Steady Aim turn keys
	hero.merge({
		"id": id, "name": hero_name.strip_edges().left(24), "owner": owner_peer,
		"pos": Vector2i.ZERO, "moves_left": int(hero["speed"]), "has_action": true,
		"inventory": inventory, "color": player_order.size(),
		"has_bonus_action": true, "has_reaction": true, "disengaged": false, "sneak_used": false,
		# at 0 HP: dying until 3 successes (stable) or 3 failures (dead); see _death_save()
		"death_successes": 0, "death_failures": 0, "stable": false, "dead": false,
	})
	if hero["name"] == "":
		hero["name"] = "Hero %d" % (player_order.size() + 1)
	hero["pos"] = _free_tile_near(dungeon.rooms[0]["center"] if dungeon and not dungeon.rooms.is_empty() else Vector2i.ZERO)
	players[id] = hero
	player_order.append(id)
	_emit("spawned", {"actor": id, "pos": hero["pos"]})
	if mode == "combat":
		_join_initiative(id)
	add_log("system", "%s the %s joins the party." % [hero["name"], Character.title(hero)])
	changed.emit()
	return id


func remove_players_of(owner_peer: int) -> void:
	_record(["leave", owner_peer])
	for id in player_order.duplicate():
		if int(players[id]["owner"]) == owner_peer:
			add_log("system", "%s leaves the party." % players[id]["name"])
			players.erase(id)
			player_order.erase(id)
			_remove_from_initiative(id)
	changed.emit()


# --- player input ------------------------------------------------------------

## The only entry point for player input. `sender` is the network peer that sent
## it (1 = the host / a local game); a peer may only act for heroes it owns.
func handle_intent(sender: int, intent: Dictionary) -> void:
	_record(["intent", sender, intent.duplicate(true)])
	var actor_id := str(intent.get("actor", ""))
	if not players.has(actor_id):
		return
	var hero: Dictionary = players[actor_id]
	if int(hero["owner"]) != sender:
		return
	var kind := str(intent.get("type", ""))
	if game_over and kind != "say":
		return
	match kind:
		"move":
			var d := _parse_dir(intent.get("dir"))
			if d != Vector2i.ZERO:
				_intent_move(hero, d)
		"end_turn":
			if mode == "combat" and current_actor() == actor_id:
				_advance_turn()
		"use_item":
			_intent_use_item(hero, intent)
		"ranged":
			_intent_ranged(hero, intent)
		"second_wind":
			_intent_second_wind(hero)
		"disengage":
			_intent_disengage(hero, intent)
		"action_surge":
			_intent_action_surge(hero)
		"dash":
			_intent_dash(hero, intent)
		"steady_aim":
			_intent_steady_aim(hero)
		"divine_spark":
			_intent_divine_spark(hero, intent)
		"rest":
			_intent_rest(hero)
		"search":
			_intent_search(hero)
		"descend":
			var confirm = intent.get("confirm", false)
			_intent_descend(hero, sender, confirm is bool and confirm)
		"debug":
			if debug_enabled and sender == 1:
				_intent_debug(hero, intent)
		"say":
			var text := str(intent.get("text", "")).strip_edges().left(400)
			if not text.is_empty():
				add_log("player", "%s: %s" % [hero["name"], text])
				gm_event.emit({"kind": "player_action", "text": "%s says/does: %s" % [hero["name"], text], "actor": actor_id, "chain": 0})
	changed.emit()


## The setting this delve uses, or null for the classic dungeon.
func world() -> WorldSetting:
	return GameData.setting(setting_id)


## Which setting a new game uses. "random" picks one of the settings from the seed
## (DungeonGenerator.rng_for, so the same seed picks the same world; the dungeon's own
## RNG is untouched, so the map is the same whatever the world). Unknown ids: classic.
static func resolve_setting(choice: String, gen: DungeonGenerator) -> String:
	if choice == "random":
		var ids: Array = GameData.settings.keys()
		ids.sort()
		if ids.is_empty():
			return ""
		return str(ids[gen.rng_for("setting").randi() % ids.size()])
	return choice if GameData.setting(choice) != null else ""


## A room's name in this delve's setting ("Feasting Hall"), or its kind in the classic dungeon.
func room_name(room: Dictionary) -> String:
	var w := world()
	return w.room_name(str(room["kind"])) if w != null else str(room["kind"])


## How an item is shown: the setting's potion name for a healing potion, else its name.
## Inventories keep the real name, so a re-skinned potion is still a potion.
func item_display_name(item_name: String) -> String:
	var w := world()
	if w != null:
		var spec := GameData.consumable_named(item_name)
		if spec != null and spec.effect == "heal":
			return w.potion_name
	return item_name


## The setting's secrets the GM may reveal now: up to three not yet known, in an order
## shuffled per seed (so each delve tells its world differently). [{id, text}].
func offered_secrets() -> Array:
	var w := world()
	if w == null or dungeon == null:
		return []
	var order: Array = range(w.secrets.size())
	var rng := dungeon.rng_for("secrets")
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = order[i]
		order[i] = order[j]
		order[j] = t
	var out: Array = []
	for i in order:
		if not i in secrets_known:
			out.append({"id": i, "text": w.secrets[i]})
			if out.size() >= 3:
				break
	return out


func current_actor() -> String:
	if mode != "combat" or initiative.is_empty():
		return ""
	return str(initiative[turn_index % initiative.size()])


## The monster standing on p, or "". O(1) through the tile index.
func monster_at(p: Vector2i) -> String:
	return str(_monster_at_tile.get(p, ""))


## A conscious hero standing on p, or "". Heroes are few (at most 6), so a scan is fine.
func player_at(p: Vector2i) -> String:
	for id in players:
		if players[id]["pos"] == p and int(players[id]["hp"]) > 0:
			return id
	return ""


## A dying hero next to p (up, down, left or right), or "". For the UI: give them a potion.
func dying_ally_next_to(p: Vector2i) -> String:
	for d in DungeonGenerator.DIRS:
		var id := _dying_ally_at(p + d)
		if not id.is_empty():
			return id
	return ""


## How many healing consumables (potions) a hero carries. For the HUD.
func potion_count(hero: Dictionary) -> int:
	var n := 0
	for item_name in hero.get("inventory", []):
		var spec := GameData.consumable_named(str(item_name))
		if spec != null and spec.effect == "heal":
			n += 1
	return n


func living_players() -> Array:
	return player_order.filter(func(id): return int(players[id]["hp"]) > 0)


## A hero at 0 HP who is neither stable nor dead.
func is_dying(hero: Dictionary) -> bool:
	return int(hero["hp"]) <= 0 and not hero.get("stable", false) and not hero.get("dead", false)


## Moves a monster and keeps the tile index in step. Tests use it too.
func move_monster(id: String, p: Vector2i) -> void:
	var m: Dictionary = monsters[id]
	var from: Vector2i = m["pos"]
	if _monster_at_tile.get(from) == id:
		_monster_at_tile.erase(from)
	m["pos"] = p
	_monster_at_tile[p] = id
	_emit("moved", {"actor": id, "from": from, "to": p})


# --- AI game master ------------------------------------------------------------

## Applies one structured GM reply ({narration, actions[]}). Everything is validated
## here: unknown monsters, out-of-range DCs and over-budget spawns are dropped.
func apply_gm_response(data: Dictionary, event: Dictionary) -> void:
	_record(["gm", data.duplicate(true), event.duplicate(true)])
	if typeof(data.get("notice")) == TYPE_STRING:   # GameMaster's note when its provider failed
		add_log("system", str(data["notice"]).left(240))
	# The portent this turn's STATE showed has now been told (GameMaster puts its index
	# in the event, so a reply to an older turn doesn't count).
	if portent_pending >= 0 and int(event.get("portent", -1)) == portent_pending:
		portent_pending = -1
	var narration := str(data.get("narration", "")).strip_edges()
	if not narration.is_empty():
		add_log("gm", narration.left(1500))
	var actions = data.get("actions", [])
	last_gm_result = {"applied": [], "refused": []}
	if typeof(actions) == TYPE_ARRAY:
		var applied := 0
		for a in actions:
			var kind := str(a.get("type", "none")) if typeof(a) == TYPE_DICTIONARY else "?"
			if applied >= GameData.balance.gm_max_actions_per_turn or typeof(a) != TYPE_DICTIONARY:
				last_gm_result["refused"].append(kind)
				continue
			_gm_took = false
			_apply_gm_action(a, event)
			applied += 1
			if kind != "none":
				last_gm_result["applied" if _gm_took else "refused"].append(kind)
	changed.emit()


## Compact view of the world for the GM prompt: only what the GM needs this turn.
func summary_for_gm(actor_id: String) -> Dictionary:
	var party: Array = []
	for id in player_order:
		var h: Dictionary = players[id]
		var sp: GameData.SpeciesSpec = GameData.species_of(str(h.get("species", "")))
		var bg: GameData.BackgroundSpec = GameData.background_of(str(h.get("background", "")))
		party.append({"id": id, "name": h["name"], "class": h["class"], "species": sp.name if sp else "", "background": bg.name if bg else "",
			"level": h["level"], "hp": "%d/%d" % [h["hp"], h["max_hp"]], "condition": hero_condition(h), "skills": h.get("skills", []),
			"hit_dice": int(h.get("hit_dice", 0))})
	var room_info := {}
	if players.has(actor_id):
		var rid := dungeon.room_at(players[actor_id]["pos"])
		if rid >= 0:
			room_info = _room_facts(dungeon.rooms[rid], true)
		else:
			room_info = {"location": "a narrow corridor"}
	var recent: Array = []
	for e in log_entries.slice(maxi(0, log_entries.size() - 8)):
		recent.append("[%s] %s" % [e["kind"], e["text"]])
	var out := {
		"mode": mode, "round": round_num, "acting_hero": actor_id, "party": party,
		"location": room_info, "allowed_monsters": GameData.monsters.keys(), "allowed_skills": GameData.skills.keys(), "recent_log": recent,
	}
	if dungeon_level > 0:   # left out on the first level, so STATE reads as before
		out["level"] = dungeon_level + 1
	var w := world()
	if w != null:
		out["world"] = {"name": w.name, "potion_name": w.potion_name}
		var secrets := offered_secrets()
		if not secrets.is_empty():
			out["secrets"] = secrets
	if not memory.is_empty():
		var here := dungeon.room_at(players[actor_id]["pos"]) if players.has(actor_id) else -1
		out["memory"] = WorldMemory.state_lines(memory, here, _room_label)
	if w != null and not w.portents.is_empty():
		out["threat"] = {"clock": threat, "of": GameData.balance.threat_max}
		if portent_pending >= 0:
			out["threat"]["portent"] = w.portents[portent_pending]
	return out


## A room's name for memory lines ("Honey Cellar"), "" if there is no such room.
func _room_label(room_id: int) -> String:
	if dungeon == null or room_id < 0 or room_id >= dungeon.rooms.size():
		return ""
	return room_name(dungeon.rooms[room_id])


# --- network snapshots ----------------------------------------------------------

## include_map: send the dungeon too (only when map_version changed).
## events_after: send the events with a higher seq (what clients haven't seen); -1 = none.
func to_snapshot(include_map: bool, events_after: int = -1) -> Dictionary:
	var s := {
		"seed": world_seed, "players": players, "player_order": player_order, "monsters": monsters,
		"items": items, "mode": mode, "initiative": initiative, "turn_index": turn_index,
		"round": round_num, "game_over": game_over, "map_version": map_version,
		"log": log_entries.slice(maxi(0, log_entries.size() - 60)),
	}
	if dungeon_level > 0:   # left out on the first level: older peers and hashes stay as they were
		s["level"] = dungeon_level
	if setting_id != "":   # left out for the classic dungeon: older peers and hashes stay as they were
		s["setting"] = setting_id
		s["secrets_known"] = secrets_known.duplicate()
	if include_map:
		s["map"] = dungeon.to_dict(true)   # without what the party hasn't found
	if events_after >= 0:
		s["events"] = recent_events.filter(func(e): return int(e["seq"]) > events_after)
	return s


## fresh: the first snapshot from a host this session. Log and event numbers restart,
## since this machine may have seen higher ones in an earlier game or from another host.
func apply_snapshot(s: Dictionary, fresh: bool = false) -> void:
	if fresh:
		log_entries.clear()
		log_seq = 0
		event_seq = 0
	world_seed = int(s.get("seed", world_seed))
	dungeon_level = int(s.get("level", 0))
	setting_id = str(s.get("setting", ""))   # the same names on every screen
	secrets_known = s.get("secrets_known", [])
	players = s.get("players", {})
	player_order = s.get("player_order", [])
	monsters = s.get("monsters", {})
	items = s.get("items", [])
	mode = str(s.get("mode", "explore"))
	initiative = s.get("initiative", [])
	turn_index = int(s.get("turn_index", 0))
	round_num = int(s.get("round", 0))
	game_over = bool(s.get("game_over", false))
	if s.has("map"):
		dungeon = DungeonGenerator.new(world_seed, dungeon_level)
		dungeon.from_dict(s["map"])
		map_version = int(s.get("map_version", 0))
	_rebuild_indexes()
	for ev in s.get("events", []):
		if int(ev["seq"]) > event_seq:
			event_seq = int(ev["seq"])
			game_event.emit(ev)
	for e in s.get("log", []):
		if int(e["seq"]) > log_seq:
			log_seq = int(e["seq"])
			log_entries.append(e)
			if log_entries.size() > GameData.balance.max_log:   # same cap as the host's add_log
				log_entries.pop_front()
			log_added.emit(e)
	changed.emit()


# --- debug commands (debug builds only; see docs/DEBUG.md) ---------------------------

## {type: "debug", op: "spawn"|"heal"|"clear", key?, count?}
func _intent_debug(hero: Dictionary, intent: Dictionary) -> void:
	_debug_ops += 1
	match str(intent.get("op", "")):
		"spawn":
			var key := str(intent.get("key", ""))
			var rid := dungeon.room_at(hero["pos"])
			if not GameData.monsters.has(key) or rid < 0:
				add_log("system", "[debug] can't spawn '%s' here (known: %s; must be inside a room)" % [key, ", ".join(GameData.monsters.keys())])
				return
			var rng := dungeon.rng_for("debug:%d" % _debug_ops)
			var n := 0
			for i in clampi(int(intent.get("count", 1)), 1, 6):
				if _spawn_monster(key, dungeon.rooms[rid], rng, true):
					n += 1
			add_log("system", "[debug] spawned %d %s" % [n, key])
			if mode == "explore" and _any_monster_awake():
				_start_combat()
		"heal":
			for id in player_order:
				var h: Dictionary = players[id]
				h["dead"] = false
				_revive(h, int(h["max_hp"]))
			add_log("system", "[debug] party healed")
		"clear":
			var n := 0
			for id in _sorted_awake_ids():
				_remove_monster(id)
				n += 1
			add_log("system", "[debug] removed %d awake monsters" % n)
			_check_combat_over()
		"doors":
			# Every door look at once, for screenshots: the doors of the hero's room become
			# locked, trapped (found) and secret (found), and stairs appear in the room if the
			# level has none. Debug only: such a map no longer rebuilds, so a save made after
			# this won't load.
			var rid := dungeon.room_at(hero["pos"])
			if rid < 0:
				add_log("system", "[debug] stand in a room for /doors")
				return
			var looks := [{"lock": true}, {"trap": "poisoned_darts", "trap_found": true}, {"secret": true, "found": true}]
			var doors := _room_doors(rid, true)
			for i in mini(doors.size(), looks.size()):
				dungeon.set_door(doors[i], looks[i])
			if dungeon.stairs == DungeonGenerator.NO_STAIRS:
				var c: Vector2i = dungeon.rooms[rid]["center"] + Vector2i(1, 1)
				dungeon.tiles[c] = DungeonGenerator.Tile.STAIRS_DOWN
				dungeon._changed[c] = true
				dungeon.stairs = c
			map_version += 1
			add_log("system", "[debug] %d doors dressed; stairs at %s" % [mini(doors.size(), looks.size()), str(dungeon.stairs)])


# --- saves, replays and state hashing ------------------------------------------------

## SHA-256 of everything that defines the game. map_version and log/event sequence
## numbers are left out on purpose: they keep counting across games so network
## clients can tell new data from old, so they differ between two runs of one game.
func state_hash() -> String:
	var snap := to_snapshot(true)
	snap.erase("map_version")
	if not memory.is_empty():   # left out when empty, so hashes from before world memory still match
		snap["memory"] = memory
	if threat > 0 or portent_pending >= 0:   # likewise for the threat clock
		snap["threat"] = [threat, portent_pending]
	snap["map"]["doors"] = dungeon.doors   # the whole truth, hidden doors and traps too
	if not searched.is_empty() or not hinted.is_empty() or not _gm_doors.is_empty():
		snap["doors_state"] = [searched, hinted, _gm_doors]
	var texts: Array = []
	for e in log_entries:
		texts.append([e["kind"], e["text"]])
	snap["log"] = texts
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes([snap, dice.rng.state, _next_id, _gm_actions, _gm_spawned, _init_order]))
	return ctx.finish().hex_encode()


## SHA-256 of what every peer can see: heroes, monsters, items, mode, initiative, turn
## and the map. Clients have no dice, so they can't compute state_hash(); this one
## they can, which lets two machines in one online game check they agree.
func view_hash() -> String:
	var view := [_canonical(players), player_order, _canonical(monsters), _canonical(items), mode, initiative,
		turn_index, round_num, game_over, dungeon.map_hash() if dungeon else "", setting_id]
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(view))
	return ctx.finish().hex_encode()


## Dictionaries with sorted keys, all the way down, so equal content hashes the same
## whatever order the keys were added or arrived in.
static func _canonical(v: Variant) -> Variant:
	if v is Dictionary:
		var keys: Array = v.keys()
		keys.sort_custom(func(a, b): return str(a) < str(b))
		var out: Array = []
		for k in keys:
			out.append([k, _canonical(v[k])])
		return out
	if v is Array:
		return v.map(func(e): return _canonical(e))
	return v


## Everything a save needs. The map is not stored: it is rebuilt from the seed and the
## doors opened, in order, and checked against map_hash.
func to_save() -> Dictionary:
	return {
		"seed": world_seed, "opened_doors": dungeon.opened_doors.duplicate(), "map_hash": dungeon.map_hash(),
		"players": players.duplicate(true), "player_order": player_order.duplicate(),
		"monsters": monsters.duplicate(true), "items": items.duplicate(true),
		"mode": mode, "initiative": initiative.duplicate(), "turn_index": turn_index, "round": round_num,
		"game_over": game_over, "log": log_entries.duplicate(true), "next_id": _next_id,
		"gm_spawned": _gm_spawned.duplicate(), "gm_actions": _gm_actions, "init_order": _init_order.duplicate(true),
		"dice_state": dice.rng.state, "debug_ops": _debug_ops,
		"setting": setting_id, "secrets_known": secrets_known.duplicate(),
		"memory": memory.duplicate(true), "threat": threat, "portent_pending": portent_pending,
		"level": dungeon_level, "legacy_openings": dungeon.legacy_openings, "doors": dungeon.doors.duplicate(true),
		"searched": searched.duplicate(true), "hinted": hinted.duplicate(), "gm_doors": _gm_doors.duplicate(),
	}


const _SAVE_KEYS := ["seed", "opened_doors", "map_hash", "players", "player_order", "monsters", "items", "mode",
	"initiative", "turn_index", "round", "game_over", "log", "next_id", "gm_spawned", "gm_actions", "init_order", "dice_state"]


## Restores a game from to_save() output. Returns "" or what is wrong (then nothing
## is changed). Heroes all become owned by `owner_peer` (saves are loaded locally).
func load_save(d: Dictionary, owner_peer: int = 1) -> String:
	for k in _SAVE_KEYS:
		if not d.has(k):
			return "save is missing '%s'" % k
	# Saves before format 9 (doors): the first dungeon level, v1 rooms for every door opened so far.
	var lvl := int(d.get("level", 0)) if typeof(d.get("level")) in [TYPE_INT, TYPE_FLOAT] else 0
	var gen := DungeonGenerator.new(int(d["seed"]), lvl)
	gen.legacy_openings = int(d.get("legacy_openings", d["opened_doors"].size() if not d.has("level") else -1))
	gen.create_start_room()
	for p in d["opened_doors"]:
		gen.open_door(p)
	var saved_doors = d.get("doors")
	if typeof(saved_doors) == TYPE_DICTIONARY:
		# Locks picked, traps found or disarmed, secret doors found, the GM's additions:
		# the same doors as the rebuilt map, each record as it was saved.
		if saved_doors.size() != gen.doors.size():
			return "the doors rebuilt from this save don't match (the dungeon rules changed since it was made)"
		for p in saved_doors:
			if not gen.doors.has(p) or typeof(saved_doors[p]) != TYPE_DICTIONARY:
				return "the doors rebuilt from this save don't match (the dungeon rules changed since it was made)"
			var rec: Dictionary = {}
			for k in ["lock", "trap", "trap_found", "secret", "found"]:
				if saved_doors[p].has(k):
					rec[k] = saved_doors[p][k]
			if str(rec.get("trap", "")) != "" and GameData.trap(str(rec["trap"])) == null:
				rec["trap"] = ""   # a trap this game doesn't know: gone
			if bool(rec.get("secret", false)) != bool(gen.doors[p].get("secret", false)):
				return "the doors rebuilt from this save don't match (the dungeon rules changed since it was made)"
			gen.set_door(p, rec)
	if gen.map_hash() != str(d["map_hash"]):
		return "the map rebuilt from this save doesn't match (the dungeon rules changed since it was made)"
	world_seed = int(d["seed"])
	dungeon = gen
	dungeon_level = lvl
	searched = _int_keys(d.get("searched"))
	hinted = _int_keys(d.get("hinted"))
	_gm_doors = _int_keys(d.get("gm_doors"))
	map_version += 1
	players = d["players"].duplicate(true)
	for id in players:
		players[id]["owner"] = owner_peer
		# Replays that start from an old save don't pass through SaveGame._migrate().
		Character.upgrade_hero(players[id])
	player_order = d["player_order"].duplicate()
	monsters = d["monsters"].duplicate(true)
	for id in monsters:
		upgrade_monster(monsters[id])
	items = d["items"].duplicate(true)
	mode = str(d["mode"])
	initiative = d["initiative"].duplicate()
	turn_index = int(d["turn_index"])
	round_num = int(d["round"])
	game_over = bool(d["game_over"])
	log_entries = d["log"].duplicate(true)
	for e in log_entries:
		log_seq += 1
		e["seq"] = log_seq   # renumbered: sequence numbers only ever grow
	_next_id = int(d["next_id"])
	_debug_ops = int(d.get("debug_ops", 0))
	_gm_spawned = d["gm_spawned"].duplicate()
	_gm_actions = int(d["gm_actions"])
	_init_order = d["init_order"].duplicate(true)
	# Saves before format 4 have no setting: the classic dungeon. A setting whose file is
	# gone also falls back to classic (creature names were saved with the creatures).
	setting_id = str(d.get("setting", ""))
	var missing_world := ""
	if setting_id != "" and GameData.setting(setting_id) == null:
		missing_world = setting_id
		setting_id = ""
	secrets_known = d.get("secrets_known", []).duplicate() if typeof(d.get("secrets_known")) == TYPE_ARRAY else []
	memory = WorldMemory.sanitize(d.get("memory", []))   # saves before format 6 have none
	threat = clampi(int(d.get("threat", 0)), 0, GameData.balance.threat_max) if typeof(d.get("threat")) in [TYPE_INT, TYPE_FLOAT] else 0
	var pp = d.get("portent_pending", -1)
	portent_pending = int(pp) if typeof(pp) in [TYPE_INT, TYPE_FLOAT] and world() != null and int(pp) >= 0 and int(pp) < world().portents.size() else -1
	dice = Dice.new(world_seed)
	dice.rng.state = int(d["dice_state"])
	_rebuild_indexes()
	recent_events.clear()
	_emit("reset", {})
	_start_recording({"kind": "save", "save": d.duplicate(true)})
	for e in log_entries:
		log_added.emit(e)
	if missing_world != "":
		add_log("system", "This save's world '%s' is not installed; the classic dungeon's names are used." % missing_world)
	changed.emit()
	return ""


## A saved per-room table ({room id: value}) with only whole-number keys kept; {} for
## anything else (saves before format 9 have none).
static func _int_keys(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) == TYPE_DICTIONARY:
		for k in v:
			if typeof(k) == TYPE_INT:
				out[k] = v[k].duplicate() if v[k] is Array else v[k]
	return out


func _start_recording(start: Dictionary) -> void:
	start["generator_version"] = GameData.dungeon.generator_version
	start["debug"] = debug_enabled
	start["data_fingerprint"] = GameData.fingerprint
	recording = {"start": start, "inputs": []}


func _record(op: Array) -> void:
	if not _record_paused and not recording.is_empty():
		recording["inputs"].append(op)


func _rebuild_indexes() -> void:
	_monster_at_tile.clear()
	_awake_ids.clear()
	for id in monsters:
		_monster_at_tile[monsters[id]["pos"]] = id
		if monsters[id].get("awake", false):
			_awake_ids[id] = true


## Fills in what creatures from older saves lack (format 5 and older): a Reaction, and
## the ranged attack its stat block has (monsters.json), so an old game's archers shoot.
static func upgrade_monster(m: Dictionary) -> void:
	if not m.has("has_reaction"):
		m["has_reaction"] = true
		var spec := GameData.monster(str(m.get("key", "")))
		if spec != null and spec.ranged != null and not m.has("ranged"):
			m["ranged"] = spec.ranged.duplicate()


## "ok", "dying (2 successes, 1 failure)", "stable", or "dead": for the HUD and the GM.
func hero_condition(h: Dictionary) -> String:
	if h.get("dead", false):
		return "dead"
	if int(h["hp"]) > 0:
		return "ok"
	if h.get("stable", false):
		return "unconscious, stable"
	return "dying (%d successes, %d failures)" % [int(h.get("death_successes", 0)), int(h.get("death_failures", 0))]


func _emit(type: String, data: Dictionary) -> void:
	event_seq += 1
	data["seq"] = event_seq
	data["type"] = type
	recent_events.append(data)
	if recent_events.size() > MAX_EVENTS:
		recent_events.pop_front()
	game_event.emit(data)
	_remember_event(type, data)


## What the GM's memory and the threat clock take from the engine's own events (trusted
## text): secrets that came to light, heroes who fell; doors, long fights and natural 1s
## fill the clock. Deterministic, so replays rebuild both.
func _remember_event(type: String, data: Dictionary) -> void:
	match type:
		"door_open":
			if dungeon.opened_doors.size() % GameData.balance.threat_doors_per_step == 0:
				_advance_threat("doors")
		"combat_end":
			if round_num >= GameData.balance.threat_long_fight_rounds:
				_advance_threat("a long fight")
		"check_fail":
			if int(data.get("natural", 0)) == 1:
				_advance_threat("a natural 1")
		"secret_revealed":
			WorldMemory.add(memory, "secret", "", str(data.get("text", "")), _actor_room(str(data.get("actor", ""))), "engine")
		"hero_die":
			var id := str(data.get("actor", ""))
			if players.has(id):
				var room := _actor_room(id)
				var where := _room_label(room)
				if where == "":
					where = "a corridor"
				elif not where.to_lower().begins_with("the "):
					where = "the " + where
				WorldMemory.add(memory, "fallen", players[id]["name"], "fell in " + where, room, "engine")


## One step of the threat clock. On a portent step (2, 4, 6 of 6 for three portents) the
## world's next portent waits for the GM, and a `threat` event says so.
func _advance_threat(why: String) -> void:
	var w := world()
	if w == null or w.portents.is_empty() or threat >= GameData.balance.threat_max:
		return
	threat += 1
	@warning_ignore("integer_division")
	var every := maxi(1, GameData.balance.threat_max / w.portents.size())
	var portent := -1
	@warning_ignore("integer_division")
	var step := threat / every
	if threat % every == 0 and step - 1 < w.portents.size():
		portent = step - 1
		portent_pending = portent
	_emit("threat", {"clock": threat, "of": GameData.balance.threat_max, "why": why, "portent": portent,
		"text": w.portents[portent] if portent >= 0 else ""})


func _actor_room(id: String) -> int:
	return dungeon.room_at(players[id]["pos"]) if players.has(id) and dungeon != null else -1


func add_log(kind: String, text: String) -> void:
	log_seq += 1
	var entry := {"seq": log_seq, "kind": kind, "text": text}
	log_entries.append(entry)
	if log_entries.size() > GameData.balance.max_log:
		log_entries.pop_front()
	log_added.emit(entry)


# --- movement and combat ---------------------------------------------------------

func _intent_move(hero: Dictionary, d: Vector2i) -> void:
	if int(hero["hp"]) <= 0:
		return
	if mode == "combat" and current_actor() != hero["id"]:
		return
	var target: Vector2i = hero["pos"] + d
	var mid := monster_at(target)
	if not mid.is_empty():
		if mode == "combat" and not can_attack(hero):
			add_log("system", "%s has already attacked this turn (Space ends the turn)." % hero["name"])
			return
		_hero_attacks(hero, monsters[mid])
		if monsters.has(mid):
			_wake(mid, "is attacked")   # a sleeping creature you hit wakes up
		if mode == "combat":
			_spend_attack(hero)
		_update_awareness()
		if mode == "combat":
			_maybe_auto_end(hero)
		return
	var ally := _dying_ally_at(target)
	if not ally.is_empty():
		_try_stabilize(hero, players[ally])
		return
	if mode == "combat" and int(hero["moves_left"]) <= 0:
		return
	if dungeon.is_known_door(target):
		# Locks and found traps are worked on by walking into them; a hidden trap goes off
		# as the door opens (_open_door_at). See "Doors" below.
		if not _door_ready(hero, target) or not _open_door_at(hero, target):
			return
	if not dungeon.is_walkable(target) or not player_at(target).is_empty():
		return
	var from: Vector2i = hero["pos"]
	if mode == "combat" and not hero.get("disengaged", false):
		_opportunity_attacks_on_hero(hero, target)
		if int(hero["hp"]) <= 0 or game_over:
			_check_party_fallen()
			if not game_over and mode == "combat" and current_actor() == hero["id"]:
				_advance_turn()   # dropped before leaving: the turn passes on
			return
	hero["pos"] = target
	_emit("moved", {"actor": hero["id"], "from": from, "to": target})
	_pick_up_items(hero)
	_notice_passively(hero)
	if mode == "combat":
		hero["moves_left"] = int(hero["moves_left"]) - 1
	_update_awareness()
	if mode == "combat" and current_actor() == hero["id"]:
		_maybe_auto_end(hero)


## {type: "use_item", actor, item?: inventory index | consumable id | item name, target?: hero id}
## Drink a consumable, or give it to an adjacent hero (a dying one is revived).
## Without `item`, the first consumable in the inventory. In combat it is only on the
## actor's turn and uses their Bonus Action (SRD 5.2.1 Potion of Healing: "As a Bonus
## Action, you can drink it or administer it to another creature within 5 feet");
## outside combat it is free. Invalid requests change nothing but the log.
func _intent_use_item(hero: Dictionary, intent: Dictionary) -> void:
	if int(hero["hp"]) <= 0:
		return   # unconscious heroes can't act
	if mode == "combat" and current_actor() != hero["id"]:
		return
	var inv: Array = hero["inventory"]
	var index := -1
	var want = intent.get("item")
	match typeof(want):
		TYPE_NIL:
			for i in inv.size():
				if GameData.consumable_named(str(inv[i])) != null:
					index = i
					break
		TYPE_INT, TYPE_FLOAT:
			if float(want) == floorf(float(want)) and int(want) >= 0 and int(want) < inv.size():
				index = int(want)
		TYPE_STRING:
			for i in inv.size():
				var c := GameData.consumable_named(str(inv[i]))
				if c != null and (c.id == want or c.name == want):
					index = i
					break
	var spec: GameData.ConsumableSpec = GameData.consumable_named(str(inv[index])) if index >= 0 else null
	if spec == null:
		add_log("system", "%s has nothing usable like that." % hero["name"] if want != null else "%s has no potion to use." % hero["name"])
		return
	var target: Dictionary = hero
	var want_target = intent.get("target")
	if want_target != null and str(want_target) != str(hero["id"]):
		if typeof(want_target) != TYPE_STRING or not players.has(want_target):
			return
		target = players[want_target]
		if _manhattan(target["pos"], hero["pos"]) != 1:
			add_log("system", "%s can't reach %s from here." % [hero["name"], target["name"]])
			return
	if target.get("dead", false):
		add_log("system", "It is too late for %s." % target["name"])
		return
	if int(target["hp"]) >= int(target["max_hp"]):
		add_log("system", "%s is not hurt." % target["name"])
		return
	if mode == "combat":
		if not hero.get("has_bonus_action", true):
			add_log("system", "%s has already used their bonus action this turn." % hero["name"])
			return
		hero["has_bonus_action"] = false
	inv.remove_at(index)
	var r := dice.roll(spec.amount)
	var rolled := maxi(1, int(r["total"]))
	var before := int(target["hp"])
	var was_down := before <= 0
	if was_down:
		_revive(target, rolled)   # back on their feet: death saves reset
	else:
		target["hp"] = mini(int(target["max_hp"]), before + rolled)
	var gained := int(target["hp"]) - maxi(0, before)
	_emit("healed", {"actor": target["id"], "by": hero["id"], "item": spec.name, "item_id": spec.id,
		"amount": gained, "rolled": rolled, "hp": int(target["hp"])})
	var rolled_text := "%d HP (rolled %s = %d)" % [gained, spec.amount, rolled]
	if target["id"] == hero["id"]:
		add_log("roll", "%s drinks %s and regains %s." % [hero["name"], item_display_name(spec.name), rolled_text])
	else:
		add_log("roll", "%s gives %s %s: %s regains %s%s." % [
			hero["name"], target["name"], item_display_name(spec.name), target["name"], rolled_text, " and is back on their feet" if was_down else ""])
	if mode == "combat":
		_maybe_auto_end(hero)


## Why the party can't take a short rest now ("" if it can). For the UI and bots too.
## SRD 5.2.1 (Rules Glossary, Short Rest): an hour of light activity; only a creature
## with at least 1 HP can start one, and rolling Initiative or taking damage ends it.
## Emberdeep adds: not during a fight, not with a creature within rest.safe_tiles of a
## standing hero (asleep or not), and not while an ally is dying (tend to them first).
func rest_problem() -> String:
	if game_over:
		return "The party has fallen."
	if mode == "combat":
		return "You can't rest in the middle of a fight."
	for id in player_order:
		if is_dying(players[id]):
			return "%s is dying; tend to them first." % players[id]["name"]
	var near := GameData.balance.rest_safe_tiles
	for hid in living_players():
		var hp: Vector2i = players[hid]["pos"]
		for x in range(hp.x - near, hp.x + near + 1):
			for y in range(hp.y - near, hp.y + near + 1):
				var mid := str(_monster_at_tile.get(Vector2i(x, y), ""))
				if not mid.is_empty() and _manhattan(hp, Vector2i(x, y)) <= near:
					return "It isn't safe to rest with the %s so close." % monsters[mid]["name"]
	for hid in living_players():
		if _hit_dice_to_spend(players[hid]) > 0 or int(players[hid].get("second_wind", 0)) < Character.second_wind_max(players[hid]) or _feature_uses_spent(players[hid]):
			return ""
	return "No one is hurt enough to spend a Hit Point Die (or none are left)."


## {type: "rest", actor}: the party takes a short rest (SRD 5.2.1). Any standing hero
## can call it; every hero with at least 1 HP then spends Hit Point Dice: each one
## rolled + Constitution modifier (at least 1) back in HP. A hero spends a die only
## while missing at least what one die gives on average, so none is wasted on a
## scratch (an Emberdeep choice: the SRD lets the player decide). Spent dice come back
## only with a new delve (no long rests yet). Not allowed: see rest_problem().
func _intent_rest(hero: Dictionary) -> void:
	if int(hero["hp"]) <= 0:
		return   # an unconscious hero can't call a rest
	var problem := rest_problem()
	if not problem.is_empty():
		add_log("system", problem)
		return
	_emit("short_rest", {"actor": hero["id"]})
	add_log("system", "%s calls a short rest. An hour passes in the dark." % hero["name"])
	var told: Array = []
	for id in living_players():
		var h: Dictionary = players[id]
		# SRD 5.2.1 Fighter, Second Wind: one expended use comes back on a Short Rest.
		if int(h.get("second_wind", 0)) < Character.second_wind_max(h):
			h["second_wind"] = int(h.get("second_wind", 0)) + 1
			add_log("system", "%s gets their breath back: Second Wind %d/%d." % [h["name"], h["second_wind"], Character.second_wind_max(h)])
			_emit("second_wind_back", {"actor": id, "uses": int(h["second_wind"])})
			told.append("%s has a Second Wind again" % h["name"])
		told.append_array(_rest_feature_uses(h))
		var n := _hit_dice_to_spend(h)
		if n == 0:
			continue
		var con := Rules.ability_modifier(int(h["abilities"]["con"]))
		var die := int(h["hit_die"])
		var rolls: Array = []
		var rolled := 0
		var before := int(h["hp"])
		for i in n:
			var r := dice.roll_die(die)
			rolls.append(r)
			rolled += maxi(1, r + con)   # SRD: each die gives at least 1 HP
		h["hit_dice"] = int(h["hit_dice"]) - n
		h["hp"] = mini(int(h["max_hp"]), before + rolled)
		var gained := int(h["hp"]) - before
		_emit("healed", {"actor": id, "by": hero["id"], "item": "Hit Point Dice", "item_id": "hit_dice",
			"amount": gained, "rolled": rolled, "hp": int(h["hp"]), "dice": n, "rolls": rolls, "con": con,
			"hit_dice": int(h["hit_dice"])})
		add_log("roll", "%s spends %d Hit Point %s (d%d: %s, %+d Con each) and regains %d HP (%d/%d; %d left)." % [
			h["name"], n, "Die" if n == 1 else "Dice", die, ", ".join(rolls.map(func(v): return str(v))), con,
			gained, h["hp"], h["max_hp"], h["hit_dice"]])
		told.append("%s regains %d HP" % [h["name"], gained])
	gm_event.emit({"kind": "short_rest", "text": "The party rests for about an hour: %s." % ", ".join(told), "actor": hero["id"], "chain": 0})


## How many Hit Point Dice a hero spends on a short rest: one at a time while it is
## missing at least one die's average (die / 2 + 0.5 + Con, at least 1) and has dice
## left. Uses the average, not rolls, so the count is known before anything is rolled.
func _hit_dice_to_spend(h: Dictionary) -> int:
	if int(h["hp"]) <= 0 or h.get("dead", false):
		return 0
	var avg := maxf(1.0, (int(h.get("hit_die", 8)) + 1) / 2.0 + Rules.ability_modifier(int(h["abilities"]["con"])))
	var missing := float(int(h["max_hp"]) - int(h["hp"]))
	var n := 0
	while n < int(h.get("hit_dice", 0)) and missing >= avg:
		n += 1
		missing -= avg
	return n


## A hero's melee attack (walking into a foe, or an opportunity attack). Origin and
## class features (SRD 5.2.1) that apply: Halfling Luck rerolls a natural 1; Savage
## Attacker rolls the weapon's damage twice and keeps the higher; Sneak Attack adds its
## dice once per turn (anyone's turn) when another conscious hero stands within 5 feet
## (next to, diagonals too) of the target and the roll has no Disadvantage (melee rolls
## never have it here). opportunity: made with the hero's Reaction as the foe leaves.
func _hero_attacks(hero: Dictionary, m: Dictionary, opportunity: bool = false) -> void:
	var roll_mode := 0 if opportunity else _take_steady_aim(hero)
	var r := Rules.attack_roll(dice, int(hero["attack_bonus"]), int(m["ac"]), roll_mode, Character.is_lucky(hero), Character.crit_on(hero))
	var dmg := 0
	var sneak := 0
	var luck_text := " after a lucky reroll" if r["rerolled"] else ""
	if roll_mode > 0:
		luck_text += " with Advantage from Steady Aim (%s)" % str(r["rolls"])
	if r["hit"]:
		dmg = _weapon_damage(hero, str(hero["damage"]), r["crit"])
		sneak = _sneak_attack(hero, m, Character.sneak_attack_dice(hero), r["crit"], roll_mode)
		dmg += sneak
		m["hp"] = int(m["hp"]) - dmg
		add_log("combat", "%s %s the %s with a %s%s: %d damage%s (rolled %d%s, total %d vs AC %d)." % [
			hero["name"], "CRITS" if r["crit"] else "hits", m["name"], hero["weapon"], " as it pulls away" if opportunity else "", dmg,
			" including %d from a Sneak Attack" % sneak if sneak > 0 else "", r["natural"], luck_text, r["total"], m["ac"]])
	else:
		add_log("combat", "%s misses the %s%s (rolled %d%s, total %d vs AC %d)." % [hero["name"], m["name"], " as it pulls away" if opportunity else "", r["natural"], luck_text, r["total"], m["ac"]])
	var ev := {"attacker": hero["id"], "target": m["id"], "hit": r["hit"], "crit": r["crit"], "damage": dmg, "natural": r["natural"], "sneak_attack": sneak, "lucky": r["rerolled"],
		"bonus": int(hero["attack_bonus"]), "total": r["total"], "ac": int(m["ac"]), "why": Odds.bonus_why(hero, false)}   # the dice roller's sum (EVENTS.md)
	if opportunity:
		ev["opportunity"] = true
	if roll_mode > 0:
		ev["mode"] = roll_mode
		ev["rolls"] = r["rolls"]
	_emit("attack", ev)
	_monster_fell_check(m)


## Weapon damage, with Savage Attacker (roll the weapon's dice twice, keep the higher).
func _weapon_damage(hero: Dictionary, expr: String, crit: bool) -> int:
	var dmg := Rules.damage(dice, expr, crit)
	if Character.rerolls_damage(hero):
		dmg = maxi(dmg, Rules.damage(dice, expr, crit))
	return dmg


## Sneak Attack damage for a hit, or 0 (SRD 5.2.1 Rogue): the class has the dice for this
## weapon, it hasn't been used this turn, the roll had no Disadvantage (roll_mode -1), and
## another conscious hero is within 5 feet of the target. Marks it used.
func _sneak_attack(hero: Dictionary, m: Dictionary, sneak_dice: String, crit: bool, roll_mode: int) -> int:
	# SRD 5.2.1: Advantage on the roll, or an ally within 5 feet of the target and no Disadvantage
	if sneak_dice == "" or hero.get("sneak_used", false) or roll_mode < 0 or (roll_mode == 0 and not _ally_next_to(m["pos"], str(hero["id"]))):
		return 0
	hero["sneak_used"] = true
	return Rules.damage(dice, sneak_dice, crit)


## A creature at 0 HP falls: removed, and the fight may be over.
func _monster_fell_check(m: Dictionary) -> void:
	if int(m["hp"]) <= 0 and monsters.has(str(m["id"])):
		add_log("combat", "The %s falls." % m["name"])
		_emit("monster_die", {"actor": m["id"], "key": m["key"], "name": m["name"], "pos": m["pos"]})
		_award_xp(m)
		_remove_monster(str(m["id"]))
		_check_combat_over()
		if mode == "explore":
			_check_level_ups()   # felled outside a fight (an opening blow): level up at once


## A creature's melee attack on a hero. opportunity: made with its Reaction as the hero leaves.
func _monster_attacks(m: Dictionary, hero: Dictionary, opportunity: bool = false) -> void:
	var r := Rules.attack_roll(dice, int(m["attack_bonus"]), int(hero["ac"]))
	var dmg := 0
	if r["hit"]:
		dmg = _uncanny_dodge(hero, m, Rules.damage(dice, str(m["damage"]), r["crit"]))
	var ev := {"attacker": m["id"], "attacker_key": m["key"], "target": hero["id"], "hit": r["hit"], "crit": r["crit"], "damage": dmg, "natural": r["natural"],
		"bonus": int(m["attack_bonus"]), "total": r["total"], "ac": int(hero["ac"])}
	if opportunity:
		ev["opportunity"] = true
	_emit("attack", ev)
	var how := " as %s pulls away" % hero["name"] if opportunity else ""
	if r["hit"]:
		add_log("combat", "The %s hits %s%s for %d damage (rolled %d)." % [m["name"], hero["name"], how, dmg, r["natural"]])
		_hero_takes(hero, dmg)
	else:
		add_log("combat", "The %s misses %s%s (rolled %d)." % [m["name"], hero["name"], how, r["natural"]])


## Damage to a hero; at 0 HP they drop, dying.
func _hero_takes(hero: Dictionary, dmg: int) -> void:
	var was_up := int(hero["hp"]) > 0
	hero["hp"] = maxi(0, int(hero["hp"]) - dmg)
	if was_up and int(hero["hp"]) == 0:
		_emit("hero_down", {"actor": hero["id"]})
		hero["death_successes"] = 0
		hero["death_failures"] = 0
		hero["stable"] = false
		add_log("combat", "%s drops, unconscious and dying!" % hero["name"])


## No hero is conscious: the game is over.
func _check_party_fallen() -> void:
	if not game_over and not player_order.is_empty() and living_players().is_empty():
		game_over = true
		add_log("system", "The party has fallen. Press R to start a new delve.")
		_emit("party_fallen", {})


# --- combat choices: range, opportunity attacks, Second Wind, Disengage (SRD 5.2.1) ---

## A creature at `a` can see `b`: a clear line of sight (SRD 5.2.1 Spells, Targets: no
## Total Cover), and either the same room or within sight_tiles grid steps, as the
## rules' own awareness check and the light on screen use (balance.json sight_tiles).
func can_see(a: Vector2i, b: Vector2i) -> bool:
	if dungeon == null or not dungeon.has_line_of_sight(a, b):
		return false
	var ra := dungeon.room_at(a)
	return (ra >= 0 and ra == dungeon.room_at(b)) or _manhattan(a, b) <= GameData.balance.sight_tiles


## An awake creature within 5 feet of p (any of the 8 squares around it), or "".
## SRD 5.2.1 Ranged Attacks: a ranged attack roll has Disadvantage while an enemy who can
## see you is within 5 feet.
func foe_within_5ft(p: Vector2i) -> String:
	for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
		var mid := monster_at(p + d)
		if mid != "" and _awake_ids.has(mid):
			return mid
	return ""


## Can `hero` shoot or cast at creature `mid` now, and how? {ok, why (when not ok),
## mode (-1: Disadvantage), reasons: [why Disadvantage], squares, option (Character.ranged_option)}.
## SRD 5.2.1 (Playing the Game, Ranged Attacks; Spells, Targets): the target must be seen
## and within the long range; beyond the normal range, or with an awake foe within 5 feet,
## an attack roll has Disadvantage. A saving-throw spell (Sacred Flame) rolls no attack, so
## neither applies to it. Turns and actions are checked by the intent, not here.
## from: where the hero would stand (the bots ask before stepping); its own tile by default.
func ranged_check(hero: Dictionary, mid: String, from: Vector2i = NO_TILE) -> Dictionary:
	var at: Vector2i = hero["pos"] if from == NO_TILE else from
	var out := {"ok": false, "why": "", "mode": 0, "reasons": [], "squares": 0, "option": Character.ranged_option(hero)}
	var opt: Dictionary = out["option"]
	if opt.is_empty():
		out["why"] = "%s has no way to attack from a distance." % hero["name"]
		return out
	if not monsters.has(mid):
		out["why"] = "There is nothing there to aim at."
		return out
	var m: Dictionary = monsters[mid]
	var squares := Rules.squares_between(at, m["pos"])
	out["squares"] = squares
	if not can_see(at, m["pos"]):
		out["why"] = "%s can't see the %s from here." % [hero["name"], m["name"]]
		return out
	if squares > int(opt["long"]):
		out["why"] = "The %s is %d ft away, out of reach of the %s (%d ft)." % [m["name"], squares * GameData.heroes.feet_per_square, opt["name"], opt["long_ft"]]
		return out
	out["ok"] = true
	if str(opt["kind"]) != "save":
		var reasons: Array = []
		if squares > int(opt["normal"]):
			reasons.append("beyond %d ft" % int(opt["normal_ft"]))
		if foe_within_5ft(at) != "":
			reasons.append("a foe within 5 ft")
		out["reasons"] = reasons
		out["mode"] = -1 if not reasons.is_empty() else 0
	return out


## The creatures `hero` can shoot or cast at now, nearest first (then by spawn order).
## For the targeting mode and the bots.
func ranged_targets(hero: Dictionary, from: Vector2i = NO_TILE) -> Array:
	var out: Array = []
	if Character.ranged_option(hero).is_empty():
		return out
	var hp: Vector2i = hero["pos"] if from == NO_TILE else from
	# Candidates: every awake creature, and any asleep within sight steps (a creature in
	# the same room or in sight is woken by _update_awareness, so none is missed).
	var near := mini(int(Character.ranged_option(hero)["long"]), GameData.balance.sight_tiles)
	var seen := {}
	for mid in _awake_ids:
		seen[mid] = true
	for x in range(hp.x - near, hp.x + near + 1):
		for y in range(hp.y - near, hp.y + near + 1):
			var mid := str(_monster_at_tile.get(Vector2i(x, y), ""))
			if mid != "":
				seen[mid] = true
	for mid in seen:
		if ranged_check(hero, mid, hp)["ok"]:
			out.append(mid)
	out.sort_custom(func(a, b):
		var da := Rules.squares_between(hp, monsters[a]["pos"])
		var db := Rules.squares_between(hp, monsters[b]["pos"])
		return da < db if da != db else _actor_rank(a) < _actor_rank(b))
	return out


## {type: "ranged", actor, target: creature id}: shoot the class's ranged weapon or cast
## its cantrip (heroes.json `ranged`) at a creature it can see and reach (ranged_check).
## In combat: on the hero's turn, with its action. Outside combat it is an opening shot:
## the creature wakes and the fight starts, as with a blow.
func _intent_ranged(hero: Dictionary, intent: Dictionary) -> void:
	if int(hero["hp"]) <= 0:
		return
	if mode == "combat" and current_actor() != hero["id"]:
		return
	var mid = intent.get("target")
	if typeof(mid) != TYPE_STRING:
		return
	var chk := ranged_check(hero, mid)
	if not chk["ok"]:
		add_log("system", chk["why"])
		return
	var opt: Dictionary = chk["option"]
	if mode == "combat":
		# A weapon shot is an attack of the Attack action (Extra Attack); a cantrip is the Magic action.
		if str(opt["kind"]) == "weapon" and can_attack(hero):
			_spend_attack(hero)
		elif str(opt["kind"]) != "weapon" and hero["has_action"]:
			hero["has_action"] = false
			hero["attacks_left"] = 0
		else:
			add_log("system", "%s has already used their action this turn (Space ends the turn)." % hero["name"])
			return
	var m: Dictionary = monsters[mid]
	if str(opt["kind"]) == "save":
		_hero_casts_save(hero, m, opt)
	else:
		_hero_shoots(hero, m, opt, int(chk["mode"]), chk["reasons"])
	if monsters.has(mid):
		_wake(mid, "is attacked")
	_update_awareness()
	if mode == "combat":
		_maybe_auto_end(hero)


## A ranged weapon or spell attack roll. Halfling Luck applies (a d20 Test); Savage Attacker
## and Sneak Attack only with a weapon (SRD 5.2.1: Sneak Attack needs a Finesse or Ranged
## weapon; Savage Attacker, a weapon).
func _hero_shoots(hero: Dictionary, m: Dictionary, opt: Dictionary, roll_mode: int, reasons: Array) -> void:
	var weapon := str(opt["kind"]) == "weapon"
	var aim := _take_steady_aim(hero)
	if aim > 0:
		roll_mode = clampi(roll_mode + aim, -1, 1)   # SRD: Advantage and Disadvantage cancel out
		reasons = reasons.duplicate()
		reasons.append("Steady Aim")
	var r := Rules.attack_roll(dice, int(opt["bonus"]), int(m["ac"]), roll_mode, Character.is_lucky(hero), Character.crit_on(hero) if weapon else 20)
	var dmg := 0
	var sneak := 0
	var potent := false
	if r["hit"]:
		dmg = _weapon_damage(hero, str(opt["damage"]), r["crit"]) if weapon else Rules.damage(dice, str(opt["damage"]), r["crit"])
		if weapon:
			sneak = _sneak_attack(hero, m, Character.sneak_attack_dice(hero, true), r["crit"], roll_mode)
		dmg += sneak
		m["hp"] = int(m["hp"]) - dmg
	elif not weapon and Character.has_feature(hero, "potent_cantrip"):
		# SRD 5.2.1 Evoker, Potent Cantrip: a miss still deals half the cantrip's damage (round down)
		dmg = Rules.damage(dice, str(opt["damage"])) / 2
		potent = true
		m["hp"] = int(m["hp"]) - dmg
	var rolled := "rolled %s, keeping %d" % [str(r["rolls"]), r["natural"]] if roll_mode != 0 else "rolled %d" % r["natural"]
	if r["rerolled"]:
		rolled += " after a lucky reroll"
	var how := (" with Disadvantage (%s)" % ", ".join(reasons)) if roll_mode < 0 else (" with Advantage (Steady Aim)" if roll_mode > 0 else "")
	var verb := ("shoots the %s with a %s" if weapon else "hurls %s at the %s") % ([m["name"], opt["name"]] if weapon else [opt["name"], m["name"]])
	if r["hit"]:
		add_log("combat", "%s %s%s: %s, %d %sdamage%s (%s, total %d vs AC %d)." % [hero["name"], verb, how, "CRIT" if r["crit"] else "a hit", dmg,
			(str(opt["damage_type"]) + " ") if str(opt["damage_type"]) != "" else "", " including %d from a Sneak Attack" % sneak if sneak > 0 else "",
			rolled, r["total"], m["ac"]])
	elif potent:
		add_log("combat", "%s %s%s and misses, but the spell still sears it: %d %sdamage (Potent Cantrip; %s, total %d vs AC %d)." % [hero["name"], verb, how, dmg,
			(str(opt["damage_type"]) + " ") if str(opt["damage_type"]) != "" else "", rolled, r["total"], m["ac"]])
	else:
		add_log("combat", "%s %s%s and misses (%s, total %d vs AC %d)." % [hero["name"], verb, how, rolled, r["total"], m["ac"]])
	_emit("ranged_attack", {"attacker": hero["id"], "target": m["id"], "from": hero["pos"], "to": m["pos"], "hit": r["hit"], "crit": r["crit"],
		"damage": dmg, "natural": r["natural"], "rolls": r["rolls"], "mode": roll_mode, "reasons": reasons.duplicate(), "with": str(opt["id"]),
		"spell": not weapon, "sneak_attack": sneak, "lucky": r["rerolled"], "potent": potent,
		"bonus": int(opt["bonus"]), "total": r["total"], "ac": int(m["ac"]), "why": Odds.bonus_why(hero, true)})
	_monster_fell_check(m)


## A saving-throw cantrip (Sacred Flame): the creature rolls d20 + its ability modifier
## against the hero's spell save DC (8 + spellcasting modifier + Proficiency Bonus); on a
## failure it takes the damage, on a success none. Creatures' save proficiencies are not
## modelled, and only Dexterity is stored, so other abilities count +0.
func _hero_casts_save(hero: Dictionary, m: Dictionary, opt: Dictionary) -> void:
	var ability := str(opt["save"])
	var mod := Rules.ability_modifier(int(m.get("dex", 10))) if ability == "dex" else 0
	var dc := int(opt["dc"])
	var r := Rules.ability_check(dice, mod, dc)
	var dmg := 0
	if not r["success"]:
		dmg = Rules.damage(dice, str(opt["damage"]))
		m["hp"] = int(m["hp"]) - dmg
	elif Character.has_feature(hero, "potent_cantrip"):
		dmg = Rules.damage(dice, str(opt["damage"])) / 2   # Potent Cantrip: half on a successful save
		m["hp"] = int(m["hp"]) - dmg
	var save_name: String = Rules.ABILITY_NAMES.get(ability, ability)
	if r["success"] and dmg > 0:
		add_log("combat", "%s calls down %s on the %s: it half dodges, %d %s damage (Potent Cantrip; %s save %d%+d = %d vs DC %d)." % [hero["name"], opt["name"], m["name"], dmg, opt["damage_type"], save_name, r["natural"], mod, r["total"], dc])
	elif r["success"]:
		add_log("combat", "%s calls down %s on the %s: it dodges (%s save %d%+d = %d vs DC %d)." % [hero["name"], opt["name"], m["name"], save_name, r["natural"], mod, r["total"], dc])
	else:
		add_log("combat", "%s calls down %s on the %s: %d %s damage (%s save %d%+d = %d vs DC %d, failed)." % [hero["name"], opt["name"], m["name"], dmg, opt["damage_type"], save_name, r["natural"], mod, r["total"], dc])
	_emit("save", {"actor": m["id"], "actor_key": m["key"], "by": hero["id"], "from": hero["pos"], "to": m["pos"], "ability": ability, "dc": dc,
		"natural": r["natural"], "modifier": mod, "total": r["total"], "success": r["success"], "damage": dmg, "with": str(opt["id"])})
	_monster_fell_check(m)


## {type: "second_wind", actor}: SRD 5.2.1 Fighter, Second Wind: a Bonus Action to regain
## 1d10 + Fighter level HP; uses per heroes.json (2 at level 1), one back per short rest,
## all with a new delve (no long rests yet). Outside combat it is free, like a potion.
func _intent_second_wind(hero: Dictionary) -> void:
	if int(hero["hp"]) <= 0:
		return
	if mode == "combat" and current_actor() != hero["id"]:
		return
	var most := Character.second_wind_max(hero)
	if most <= 0:
		add_log("system", "%s has no Second Wind (a Fighter's feature)." % hero["name"])
		return
	if int(hero.get("second_wind", 0)) <= 0:
		add_log("system", "%s has no Second Wind left; a short rest gives one back." % hero["name"])
		return
	if int(hero["hp"]) >= int(hero["max_hp"]):
		add_log("system", "%s is not hurt." % hero["name"])
		return
	if mode == "combat":
		if not hero.get("has_bonus_action", true):
			add_log("system", "%s has already used their bonus action this turn." % hero["name"])
			return
		hero["has_bonus_action"] = false
	hero["second_wind"] = int(hero["second_wind"]) - 1
	var expr := Character.second_wind_dice(hero)
	var level := int(hero.get("level", 1))
	var rolled := maxi(1, int(dice.roll(expr)["total"]) + level)
	var before := int(hero["hp"])
	hero["hp"] = mini(int(hero["max_hp"]), before + rolled)
	var gained := int(hero["hp"]) - before
	_emit("second_wind", {"actor": hero["id"], "uses": int(hero["second_wind"]), "of": most})
	_emit("healed", {"actor": hero["id"], "by": hero["id"], "item": "Second Wind", "item_id": "second_wind",
		"amount": gained, "rolled": rolled, "hp": int(hero["hp"])})
	add_log("roll", "%s catches a Second Wind and regains %d HP (rolled %s + %d = %d; %d of %d left)." % [
		hero["name"], gained, expr, level, rolled, hero["second_wind"], most])
	if mode == "combat":
		_maybe_auto_end(hero)


## {type: "disengage", actor}: SRD 5.2.1 Disengage action: "Your movement doesn't provoke
## Opportunity Attacks for the rest of the turn." Takes the hero's action; only in a fight.
## With Cunning Action (Rogue level 2) it is a Bonus Action instead, while one is left
## (intent `with: "action"` uses the action anyway).
func _intent_disengage(hero: Dictionary, intent: Dictionary = {}) -> void:
	if int(hero["hp"]) <= 0:
		return
	if mode != "combat":
		add_log("system", "There is no fight to slip away from.")
		return
	if current_actor() != hero["id"]:
		return
	if hero.get("disengaged", false):
		add_log("system", "%s has already disengaged this turn." % hero["name"])
		return
	var bonus := _cunning(hero, intent)
	if not bonus and not hero["has_action"]:
		add_log("system", "%s has already used their action this turn." % hero["name"])
		return
	if bonus:
		hero["has_bonus_action"] = false
	else:
		hero["has_action"] = false
		hero["attacks_left"] = 0
	hero["disengaged"] = true
	_emit("disengage", {"actor": hero["id"], "bonus": bonus})
	add_log("combat", "%s disengages%s: moving away provokes no opportunity attacks this turn." % [hero["name"], " with a Cunning Action (a bonus action)" if bonus else ""])
	_maybe_auto_end(hero)


## SRD 5.2.1 Opportunity Attacks: a creature you can see that leaves your reach provokes
## one; you take your Reaction to make one melee attack against it, right before it leaves.
## Reach is where a melee attack lands here: the four squares next to you. Every awake
## creature with its Reaction left that `hero` is leaving (next to it now, not after the
## step to `to`) attacks, in spawn order, until the hero drops.
func _opportunity_attacks_on_hero(hero: Dictionary, to: Vector2i) -> void:
	for mid in _sorted_awake_ids():
		if int(hero["hp"]) <= 0:
			return
		var m: Dictionary = monsters[mid]
		if not m.get("has_reaction", true) or _manhattan(m["pos"], hero["pos"]) != 1 or _manhattan(m["pos"], to) <= 1:
			continue
		m["has_reaction"] = false
		_emit("opportunity_attack", {"attacker": mid, "attacker_key": m["key"], "target": hero["id"], "from": m["pos"], "to": hero["pos"]})
		_monster_attacks(m, hero, true)


## The same for a creature stepping from its tile to `to`: each conscious hero it leaves
## (in party order), with a Reaction left, strikes with their melee weapon. The heroes
## always take the opportunity (no prompt mid-turn); returns false if the creature fell.
func _opportunity_attacks_on_monster(m: Dictionary, to: Vector2i) -> bool:
	for hid in player_order:
		if not monsters.has(str(m["id"])):
			return false
		var h: Dictionary = players[hid]
		if int(h["hp"]) <= 0 or not h.get("has_reaction", true) or _manhattan(h["pos"], m["pos"]) != 1 or _manhattan(h["pos"], to) <= 1:
			continue
		h["has_reaction"] = false
		_emit("opportunity_attack", {"attacker": hid, "target": m["id"], "from": h["pos"], "to": m["pos"]})
		_hero_attacks(h, m, true)
	return monsters.has(str(m["id"]))


## The hero a creature would shoot now, or "": it has a ranged attack (monsters.json
## `ranged`, balance combat.monsters_shoot), no conscious hero within 5 feet of it, and a
## conscious hero it can see within its normal range (nearest first; it never shoots at
## Disadvantage).
func _monster_ranged_target(m: Dictionary) -> String:
	var rg = m.get("ranged")
	if not GameData.balance.monsters_shoot or typeof(rg) != TYPE_DICTIONARY:
		return ""
	var best := ""
	var best_d := 0
	var normal := int(rg["normal"]) / GameData.heroes.feet_per_square
	for hid in living_players():
		var d := Rules.squares_between(m["pos"], players[hid]["pos"])
		if d <= 1:
			return ""   # a hero within 5 feet: Disadvantage, so it fights hand to hand
		if d <= normal and (best == "" or d < best_d) and can_see(m["pos"], players[hid]["pos"]):
			best = hid
			best_d = d
	return best


func _monster_shoots(m: Dictionary, hero: Dictionary) -> void:
	var rg: Dictionary = m["ranged"]
	var r := Rules.attack_roll(dice, int(rg["attack_bonus"]), int(hero["ac"]))
	var dmg := 0
	if r["hit"]:
		dmg = _uncanny_dodge(hero, m, Rules.damage(dice, str(rg["damage"]), r["crit"]))
	_emit("ranged_attack", {"attacker": m["id"], "attacker_key": m["key"], "target": hero["id"], "from": m["pos"], "to": hero["pos"],
		"hit": r["hit"], "crit": r["crit"], "damage": dmg, "natural": r["natural"], "rolls": r["rolls"], "mode": 0, "reasons": [],
		"with": str(rg["name"]), "spell": false, "bonus": int(rg["attack_bonus"]), "total": r["total"], "ac": int(hero["ac"])})
	if r["hit"]:
		add_log("combat", "The %s looses its %s at %s: %d damage (rolled %d)." % [m["name"], rg["name"], hero["name"], dmg, r["natural"]])
		_hero_takes(hero, dmg)
	else:
		add_log("combat", "The %s looses its %s at %s and misses (rolled %d)." % [m["name"], rg["name"], hero["name"], r["natural"]])


## Is a bonus action worth keeping the turn open for? (A hurt hero with a potion or a
## Second Wind left, or a potion and a dying ally next to them.)
func bonus_action_useful(hero: Dictionary) -> bool:
	if mode != "combat" or not hero.get("has_bonus_action", true) or int(hero["hp"]) <= 0:
		return false
	var potion := potion_count(hero) > 0
	var hurt := int(hero["hp"]) < int(hero["max_hp"])
	return (hurt and (potion or int(hero.get("second_wind", 0)) > 0)) or (potion and dying_ally_next_to(hero["pos"]) != "")


## Initiative: d20 + Dexterity modifier. Ties go to the higher Dexterity score,
## then to whoever was listed first (heroes in party order, then monsters by id).
func _start_combat() -> void:
	mode = "combat"
	round_num = 1
	for id in players:
		players[id]["has_reaction"] = true
		players[id]["disengaged"] = false
	for id in _awake_ids:   # only the awake: the dungeon may hold thousands asleep
		monsters[id]["has_reaction"] = true
	_emit("combat_start", {})
	_init_order.clear()
	var ids: Array = []
	for id in player_order:
		if not players[id].get("dead", false):
			ids.append(id)
	for id in _sorted_awake_ids():
		ids.append(id)
	for id in ids:
		_roll_initiative(id)
	initiative = ids
	initiative.sort_custom(_goes_before)
	var names: Array = []
	for id in initiative:
		names.append("%s (%d)" % [_actor_name(id), _init_order[id][0]])
	add_log("combat", "Roll for initiative! " + ", ".join(names))
	turn_index = -1
	_advance_turn()


## Heroes add Character.initiative_bonus() (Dexterity, plus proficiency with Alert).
func _roll_initiative(id: String) -> void:
	if players.has(id):
		var h: Dictionary = players[id]
		# Remarkable Athlete (Champion, Fighter level 3): Advantage on Initiative rolls
		var d20 := int(dice.d20(1)["natural"]) if Character.has_feature(h, "remarkable_athlete") else dice.roll_die(20)
		_init_order[id] = [d20 + Character.initiative_bonus(h), int(h["abilities"]["dex"])]
	else:
		var dex := int(monsters[id]["dex"])
		_init_order[id] = [dice.roll_die(20) + Rules.ability_modifier(dex), dex]


func _goes_before(a: String, b: String) -> bool:
	var ka: Array = _init_order[a]
	var kb: Array = _init_order[b]
	if ka[0] != kb[0]:
		return ka[0] > kb[0]
	if ka[1] != kb[1]:
		return ka[1] > kb[1]
	return _actor_rank(a) < _actor_rank(b)


## Stable order for ties: heroes by party order first, then monsters by spawn number.
func _actor_rank(id: String) -> int:
	if players.has(id):
		return player_order.find(id)
	return 1000 + id.trim_prefix("m").to_int()


## Adds an actor to a fight in progress, at its place in the initiative order.
## Inserting before the current actor shifts the pointer, so the turn doesn't jump.
func _join_initiative(id: String) -> void:
	if initiative.has(id):
		return
	_roll_initiative(id)
	var idx := initiative.size()
	for i in initiative.size():
		if _goes_before(id, str(initiative[i])):
			idx = i
			break
	initiative.insert(idx, id)
	if idx <= turn_index:
		turn_index += 1
	# a creature's name has no article ("eyeless reveller"), like the other combat lines
	add_log("combat", "%s%s joins the fight (initiative %d)." % ["The " if monsters.has(id) else "", _actor_name(id), _init_order[id][0]])


func _advance_turn() -> void:
	# Each actor gets at most a few passes; the cap only guards against bugs.
	var guard := initiative.size() * 3 + 3
	while guard > 0:
		guard -= 1
		if mode != "combat" or _check_combat_over() or game_over:
			return
		turn_index += 1
		if turn_index >= initiative.size():
			turn_index = 0
			round_num += 1
		var id := str(initiative[turn_index])
		for hid in players:   # Sneak Attack is once per turn: a new turn, a new chance
			players[hid]["sneak_used"] = false
		if players.has(id):
			var hero: Dictionary = players[id]
			if hero.get("dead", false) or (int(hero["hp"]) <= 0 and hero.get("stable", false)):
				continue
			if int(hero["hp"]) <= 0:
				_death_save(hero)
				if int(hero["hp"]) <= 0:
					continue   # still down: the turn passes on
			hero["moves_left"] = int(hero.get("speed", GameData.balance.speed_tiles))
			hero["has_action"] = true
			hero["has_bonus_action"] = true
			hero["has_reaction"] = true   # SRD: a Reaction comes back at the start of your turn
			hero["disengaged"] = false
			hero["attacks_left"] = 0     # Extra Attack: a new turn, a new Attack action
			hero["steady_aim"] = false
			_emit("turn_start", {"actor": id, "round": round_num})
			add_log("system", "Round %d: %s's turn (move %d, attack by walking into a foe, Space to end)." % [round_num, hero["name"], hero["moves_left"]])
			return
		if monsters.has(id):
			monsters[id]["has_reaction"] = true
			_acting_monster = id
			_monster_turn(monsters[id])
			_acting_monster = ""
			if game_over:
				return
			if monsters.has(id) and not monsters[id]["awake"]:
				# it lost track of the party during its turn: drop it from the fight here,
				# without _remove_from_initiative(), which would re-enter this loop
				initiative.remove_at(turn_index)
				_init_order.erase(id)
				turn_index -= 1


## Removing an actor must not shift whose turn it is: entries before the current
## one move the pointer back by one; removing the current actor passes the turn on.
func _remove_from_initiative(id: String) -> void:
	_init_order.erase(id)
	var idx := initiative.find(id)
	if idx < 0:
		return
	var was_current := mode == "combat" and idx == turn_index
	initiative.remove_at(idx)
	if idx < turn_index:
		turn_index -= 1
	if initiative.is_empty():
		turn_index = 0
	elif was_current:
		turn_index -= 1
		if id != _acting_monster:   # a creature falling on its own turn: _advance_turn() goes on from here
			_advance_turn()


## Ends the hero's turn by itself once nothing is left to do: no moves, no action, and no
## bonus action worth taking (bonus_action_useful()).
func _maybe_auto_end(hero: Dictionary) -> void:
	if int(hero["moves_left"]) <= 0 and not hero["has_action"] and not bonus_action_useful(hero) and not _more_attacks_useful(hero) and current_actor() == hero["id"]:
		_advance_turn()


## A creature's turn: find a route to the nearest conscious hero (bounded A*),
## walk up to its speed along it, attack if adjacent. A creature that has had no
## route for LOSE_TRACK_TURNS turns in a row gives up and goes back to sleep.
func _monster_turn(m: Dictionary) -> void:
	var shot := _monster_ranged_target(m)
	if shot != "":
		m["lost_turns"] = 0
		_monster_shoots(m, players[shot])
		_check_party_fallen()
		return
	var chase := _find_chase(m)
	if chase.is_empty():
		m["lost_turns"] = int(m.get("lost_turns", 0)) + 1
		if int(m["lost_turns"]) >= GameData.balance.lose_track_turns:
			add_log("combat", "The %s loses track of you." % m["name"])
			_emit("lost_track", {"actor": m["id"]})
			_sleep(str(m["id"]))
		return
	m["lost_turns"] = 0
	var target: Dictionary = players[chase["target"]]
	var path: Array = chase["path"]
	var steps := int(m["speed"])
	var i := 0
	while steps > 0 and _manhattan(m["pos"], target["pos"]) > 1 and i < path.size() - 1:
		var next: Vector2i = path[i]
		if not monster_at(next).is_empty() or not player_at(next).is_empty():
			break   # someone stepped into the way since the path was planned
		if not _opportunity_attacks_on_monster(m, next) or mode != "combat":
			return   # it fell to an opportunity attack (perhaps ending the fight)
		move_monster(str(m["id"]), next)
		i += 1
		steps -= 1
	if _manhattan(m["pos"], target["pos"]) == 1 and int(target["hp"]) > 0:
		_monster_attacks(m, target)
	elif _manhattan(m["pos"], target["pos"]) > 1:
		var late := _monster_ranged_target(m)   # it couldn't close in: a shot from where it stands
		if late != "":
			_monster_shoots(m, players[late])
	_check_party_fallen()


## {target: hero id, path: Array[Vector2i]} for the nearest hero this creature can
## reach, or {} if none is reachable within PATH_BUDGET. Heroes are tried nearest
## first (by grid distance), so usually only one search runs.
func _find_chase(m: Dictionary) -> Dictionary:
	var from: Vector2i = m["pos"]
	var heroes := living_players()
	heroes.sort_custom(func(a, b):
		var da := _manhattan(from, players[a]["pos"])
		var db := _manhattan(from, players[b]["pos"])
		return da < db if da != db else player_order.find(a) < player_order.find(b))
	for hid in heroes:
		var goal: Vector2i = players[hid]["pos"]
		if _manhattan(from, goal) == 1:
			return {"target": hid, "path": [goal]}
		if _manhattan(from, goal) > GameData.balance.chase_range:
			break   # sorted nearest first: everyone else is farther still
		var path := Pathfinder.find_path(from, goal, _monster_can_enter, GameData.balance.path_budget)
		if not path.is_empty():
			return {"target": hid, "path": path}
	return {}


func _monster_can_enter(p: Vector2i) -> bool:
	return dungeon.is_open_floor(p) and monster_at(p).is_empty() and player_at(p).is_empty()


func _check_combat_over() -> bool:
	if mode != "combat":
		return false
	if not _any_monster_awake():
		mode = "explore"
		initiative.clear()
		_init_order.clear()
		add_log("combat", "The fight is over.")
		_emit("combat_end", {})
		_recover_stable_heroes()
		gm_event.emit({"kind": "combat_over", "text": "The party won the fight.", "actor": living_players()[0] if not living_players().is_empty() else "", "chain": 0})
		_check_level_ups()   # levels come out of a fight: right after it ends
		return true
	return false


func _any_monster_awake() -> bool:
	return not _awake_ids.is_empty()


func _sorted_awake_ids() -> Array:
	var ids: Array = _awake_ids.keys()
	ids.sort_custom(func(a, b): return _actor_rank(a) < _actor_rank(b))
	return ids


# --- awareness: who notices whom ---------------------------------------------------

## Wakes sleeping creatures that a conscious hero can now see: in the same room, or
## within SIGHT_TILES with line of sight. Only tiles near heroes are checked, so the
## cost does not grow with the number of creatures in the dungeon.
## Starts a fight if anything is awake while exploring.
func _update_awareness() -> void:
	var sight := GameData.balance.sight_tiles
	for hid in living_players():
		var hp: Vector2i = players[hid]["pos"]
		var hroom := dungeon.room_at(hp)
		for x in range(hp.x - sight, hp.x + sight + 1):
			for y in range(hp.y - sight, hp.y + sight + 1):
				var p := Vector2i(x, y)
				var mid := str(_monster_at_tile.get(p, ""))
				if mid.is_empty() or _awake_ids.has(mid):
					continue
				var same_room := hroom >= 0 and int(monsters[mid]["room"]) == hroom
				if same_room or (_manhattan(hp, p) <= sight and dungeon.has_line_of_sight(hp, p)):
					_wake(mid, "notices %s" % players[hid]["name"])
	if mode == "explore" and _any_monster_awake() and not game_over:
		_start_combat()


func _wake(id: String, why: String) -> void:
	if _awake_ids.has(id):
		return
	var m: Dictionary = monsters[id]
	m["awake"] = true
	m["lost_turns"] = 0
	m["has_reaction"] = true
	_awake_ids[id] = true
	add_log("combat", "The %s %s!" % [m["name"], why])
	_emit("woke", {"actor": id})
	if mode == "combat":
		_join_initiative(id)


func _sleep(id: String) -> void:
	monsters[id]["awake"] = false
	_awake_ids.erase(id)


# --- dying, death saves and stabilizing (SRD 5.2.1) ---------------------------------

## At the start of a dying hero's turn: d20, no modifiers. 10+ is a success, 9 or
## lower a failure, a natural 1 counts as two failures, a natural 20 brings the hero
## back with 1 HP. Three successes: stable. Three failures: dead.
func _death_save(hero: Dictionary) -> void:
	var n := int(dice.d20(0, Character.is_lucky(hero))["natural"])
	_emit("death_save", {"actor": hero["id"], "natural": n, "success": n >= 10})
	if n == 20:
		_revive(hero, 1)
		add_log("roll", "%s rolls a death saving throw: natural 20! They regain consciousness with 1 HP." % hero["name"])
		return
	if n == 1:
		hero["death_failures"] = int(hero["death_failures"]) + 2
	elif n >= 10:
		hero["death_successes"] = int(hero["death_successes"]) + 1
	else:
		hero["death_failures"] = int(hero["death_failures"]) + 1
	add_log("roll", "%s rolls a death saving throw: %d (%s). Successes %d, failures %d." % [
		hero["name"], n, "success" if n >= 10 else "failure", mini(hero["death_successes"], 3), mini(hero["death_failures"], 3)])
	if int(hero["death_failures"]) >= 3:
		hero["dead"] = true
		add_log("combat", "%s dies." % hero["name"])
		_emit("hero_die", {"actor": hero["id"]})
	elif int(hero["death_successes"]) >= 3:
		hero["stable"] = true
		add_log("combat", "%s is stable, but unconscious." % hero["name"])
		_emit("stabilized", {"actor": hero["id"]})


## Another conscious hero within 5 feet (one square, diagonals too) of `p`.
func _ally_next_to(p: Vector2i, except_id: String) -> bool:
	for id in player_order:
		var h: Dictionary = players[id]
		var d: Vector2i = h["pos"] - p
		if id != except_id and int(h["hp"]) > 0 and maxi(absi(d.x), absi(d.y)) == 1:
			return true
	return false


func _dying_ally_at(p: Vector2i) -> String:
	for id in player_order:
		if players[id]["pos"] == p and is_dying(players[id]):
			return id
	return ""


## Walking into a dying ally: a DC 10 Wisdom (Medicine) check to stabilize them.
## Uses the hero's action in combat; outside combat it can be retried.
func _try_stabilize(hero: Dictionary, ally: Dictionary) -> void:
	if mode == "combat":
		if not hero["has_action"]:
			add_log("system", "%s has already used their action this turn." % hero["name"])
			return
		hero["has_action"] = false
	var mod := Rules.check_modifier(hero, "wis", "medicine")
	var proficiency := Rules.skill_proficiency(hero, "medicine")
	var proficient := proficiency > 0
	var dc := GameData.balance.stabilize_dc
	var r := Rules.ability_check(dice, mod, dc, 0, Character.is_lucky(hero))
	_emit("check_success" if r["success"] else "check_fail", {
		"actor": hero["id"], "ability": "wis", "skill": "medicine", "modifier": mod, "target": ally["id"],
		"mode": "normal", "proficient": proficient, "proficiency": proficiency,
		"natural": r["natural"], "rolls": r["rolls"], "dc": dc, "total": r["total"],
	})
	add_log("roll", "%s tends to %s: Wisdom (Medicine)%s check, rolled %d%+d = %d vs DC %d, %s." % [
		hero["name"], ally["name"], " (proficient)" if proficient else "", r["natural"], mod, r["total"], dc, "SUCCESS" if r["success"] else "FAILURE"])
	if r["success"]:
		ally["stable"] = true
		add_log("combat", "%s is stable." % ally["name"])
		_emit("stabilized", {"actor": ally["id"]})
		if mode == "explore":
			_recover_stable_heroes()
	if mode == "combat":
		_maybe_auto_end(hero)


## Simplification until rests exist: a stable hero wakes with 1 HP once no fight is
## going on (the rules say after 1d4 hours; there is no clock to wait on yet).
func _recover_stable_heroes() -> void:
	for id in player_order:
		var h: Dictionary = players[id]
		if int(h["hp"]) <= 0 and h.get("stable", false) and not h.get("dead", false):
			_revive(h, 1)
			add_log("system", "%s comes to with 1 HP." % h["name"])


func _revive(hero: Dictionary, hp: int) -> void:
	hero["hp"] = clampi(hp, 1, int(hero["max_hp"]))
	_emit("revived", {"actor": hero["id"]})
	hero["death_successes"] = 0
	hero["death_failures"] = 0
	hero["stable"] = false


# --- levels 1-5: XP, level-ups and the class features of levels 2-5 (SRD 5.2.1) ---------

## The hero can make an attack of the Attack action now: its action is unused, or Extra
## Attack has attacks left in this turn's Attack action.
func can_attack(hero: Dictionary) -> bool:
	return bool(hero["has_action"]) or int(hero.get("attacks_left", 0)) > 0


## One attack of the Attack action: the first takes the action and leaves the rest of
## Extra Attack's attacks (SRD 5.2.1 Fighter level 5: twice instead of once, moving between).
func _spend_attack(hero: Dictionary) -> void:
	if hero["has_action"]:
		hero["has_action"] = false
		hero["attacks_left"] = Character.attacks_per_action(hero) - 1
	else:
		hero["attacks_left"] = maxi(0, int(hero.get("attacks_left", 0)) - 1)


## Steady Aim's Advantage, used up by this attack roll: 1, or 0 when it isn't up (it is
## only ever taken in a fight; one left over when a fight ends is dropped).
func _take_steady_aim(hero: Dictionary) -> int:
	if hero.get("steady_aim", false) and mode != "combat":
		hero["steady_aim"] = false
	if hero.get("steady_aim", false):
		hero["steady_aim"] = false
		return 1
	return 0


## Is it worth keeping the hero's turn open for another attack? Extra Attack left with a
## foe in reach, or Action Surge ready (its action spent) with a foe it could attack.
func _more_attacks_useful(hero: Dictionary) -> bool:
	if mode != "combat" or int(hero["hp"]) <= 0:
		return false
	if int(hero.get("attacks_left", 0)) > 0 and _foe_in_reach(hero, true):
		return true
	return not hero["has_action"] and int(hero.get("action_surge", 0)) > 0 and Character.action_surge_max(hero) > 0 and _foe_in_reach(hero, false)


## An awake creature next to the hero (four squares), or one its ranged option can hit
## from here (weapons_only: only a ranged weapon, an attack of the Attack action).
func _foe_in_reach(hero: Dictionary, weapons_only: bool) -> bool:
	for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var mid := monster_at(hero["pos"] + d)
		if mid != "" and _awake_ids.has(mid):
			return true
	var opt := Character.ranged_option(hero)
	if opt.is_empty() or (weapons_only and str(opt["kind"]) != "weapon"):
		return false
	for mid in ranged_targets(hero):
		if _awake_ids.has(mid):
			return true
	return false


## Cunning Action (Rogue level 2): Dash and Disengage are a Bonus Action while one is
## left, unless the intent asks for the action (`with: "action"`).
func _cunning(hero: Dictionary, intent: Dictionary) -> bool:
	return Character.has_feature(hero, "cunning_action") and hero.get("has_bonus_action", true) and str(intent.get("with", "")) != "action"


## Uncanny Dodge (Rogue level 5): when an attacker the hero can see hits it with an
## attack roll, the hero's Reaction halves the damage (round down). Taken for the player
## whenever the Reaction is free (as the heroes' opportunity attacks are). Returns the damage.
func _uncanny_dodge(hero: Dictionary, m: Dictionary, dmg: int) -> int:
	if dmg <= 0 or int(hero["hp"]) <= 0 or not hero.get("has_reaction", true) or not Character.has_feature(hero, "uncanny_dodge") \
			or not can_see(hero["pos"], m["pos"]):
		return dmg
	hero["has_reaction"] = false
	@warning_ignore("integer_division")
	var halved := dmg / 2
	_emit("uncanny_dodge", {"actor": hero["id"], "attacker": m["id"], "before": dmg, "damage": halved})
	add_log("combat", "%s twists aside (Uncanny Dodge, a reaction): %d damage becomes %d." % [hero["name"], dmg, halved])
	return halved


## {type: "action_surge", actor}: SRD 5.2.1 Fighter level 2, Action Surge: on your turn,
## one additional action (Emberdeep: once the action is spent; a Fighter has no Magic
## action to take with it). One use (levels 2-5), back on a short rest.
func _intent_action_surge(hero: Dictionary) -> void:
	if int(hero["hp"]) <= 0:
		return
	if mode != "combat":
		add_log("system", "Action Surge is for the heat of a fight.")
		return
	if current_actor() != hero["id"]:
		return
	if Character.action_surge_max(hero) <= 0:
		add_log("system", "%s has no Action Surge (a Fighter's feature from level 2)." % hero["name"])
		return
	if int(hero.get("action_surge", 0)) <= 0:
		add_log("system", "%s has no Action Surge left; a short rest brings it back." % hero["name"])
		return
	if hero["has_action"]:
		add_log("system", "%s still has their action this turn; Action Surge gives another once it is spent." % hero["name"])
		return
	hero["action_surge"] = int(hero["action_surge"]) - 1
	hero["has_action"] = true
	_emit("action_surge", {"actor": hero["id"], "uses": int(hero["action_surge"]), "of": Character.action_surge_max(hero)})
	add_log("combat", "%s surges with fresh strength: one more action this turn (Action Surge, %d of %d left)." % [
		hero["name"], hero["action_surge"], Character.action_surge_max(hero)])


## {type: "dash", actor, with?: "action"}: SRD 5.2.1 Dash: extra movement equal to your
## Speed for the rest of the turn. The action, or a Bonus Action with Cunning Action.
func _intent_dash(hero: Dictionary, intent: Dictionary) -> void:
	if int(hero["hp"]) <= 0:
		return
	if mode != "combat":
		add_log("system", "There is no need to dash outside a fight.")
		return
	if current_actor() != hero["id"]:
		return
	var bonus := _cunning(hero, intent)
	if not bonus and not hero["has_action"]:
		add_log("system", "%s has already used their action this turn." % hero["name"])
		return
	if bonus:
		hero["has_bonus_action"] = false
	else:
		hero["has_action"] = false
		hero["attacks_left"] = 0
	hero["moves_left"] = int(hero["moves_left"]) + int(hero.get("speed", GameData.balance.speed_tiles))
	_emit("dash", {"actor": hero["id"], "bonus": bonus, "moves": int(hero["moves_left"])})
	add_log("combat", "%s dashes%s: %d moves left." % [hero["name"], " with a Cunning Action (a bonus action)" if bonus else "", hero["moves_left"]])
	_maybe_auto_end(hero)


## {type: "steady_aim", actor}: SRD 5.2.1 Rogue level 3, Steady Aim: a Bonus Action for
## Advantage on the next attack roll this turn, only if the hero hasn't moved this turn;
## its Speed is then 0 until the turn ends.
func _intent_steady_aim(hero: Dictionary) -> void:
	if int(hero["hp"]) <= 0:
		return
	if mode != "combat":
		add_log("system", "Steady Aim is for a fight.")
		return
	if current_actor() != hero["id"]:
		return
	if not Character.has_feature(hero, "steady_aim"):
		add_log("system", "%s has no Steady Aim (a Rogue's feature from level 3)." % hero["name"])
		return
	if not hero.get("has_bonus_action", true):
		add_log("system", "%s has already used their bonus action this turn." % hero["name"])
		return
	if int(hero["moves_left"]) < int(hero.get("speed", GameData.balance.speed_tiles)) or hero.get("steady_aim", false):
		add_log("system", "%s has already moved this turn; Steady Aim needs a still start." % hero["name"])
		return
	hero["has_bonus_action"] = false
	hero["steady_aim"] = true
	hero["moves_left"] = 0
	_emit("steady_aim", {"actor": hero["id"]})
	add_log("combat", "%s goes still and takes careful aim: Advantage on the next attack this turn." % hero["name"])


## Who Divine Spark would heal for the class key: the hero itself or an ally in range and
## sight who is not dead and is hurt, the dying first, then the most hurt (by share of HP
## missing), then party order. "" when no one is.
func divine_spark_target(hero: Dictionary) -> String:
	var best := ""
	var best_need := 0.0
	for id in player_order:
		var h: Dictionary = players[id]
		if h.get("dead", false) or int(h["hp"]) >= int(h["max_hp"]) or not _divine_spark_reaches(hero, h["pos"]):
			continue
		var need := 2.0 if int(h["hp"]) <= 0 else 1.0 - float(h["hp"]) / float(maxi(1, int(h["max_hp"])))
		if need > best_need:
			best = id
			best_need = need
	return best


func _divine_spark_reaches(hero: Dictionary, p: Vector2i) -> bool:
	if p == hero["pos"]:
		return true
	var squares := Character.feature("divine_spark").range / GameData.heroes.feet_per_square
	return Rules.squares_between(hero["pos"], p) <= squares and can_see(hero["pos"], p)


## {type: "divine_spark", actor, target?: hero or creature id}: SRD 5.2.1 Cleric level 2,
## Channel Divinity: Divine Spark, a Magic action at a creature within 30 feet the Cleric
## can see: 1d8 + Wisdom modifier Hit Points back (a dying hero is back on their feet), or
## a Constitution save against the spell save DC for that much Radiant damage, half on a
## success. Two uses (levels 2-5), one back on a short rest. Without a target, the one
## divine_spark_target() picks. In combat: the hero's action, on their turn.
func _intent_divine_spark(hero: Dictionary, intent: Dictionary) -> void:
	if int(hero["hp"]) <= 0:
		return
	if mode == "combat" and current_actor() != hero["id"]:
		return
	var max_uses := Character.channel_divinity_max(hero)
	if max_uses <= 0:
		add_log("system", "%s has no Channel Divinity (a Cleric's feature from level 2)." % hero["name"])
		return
	if int(hero.get("channel_divinity", 0)) <= 0:
		add_log("system", "%s has no Channel Divinity left; a short rest gives one back." % hero["name"])
		return
	if intent.has("target") and (typeof(intent["target"]) != TYPE_STRING or (not players.has(intent["target"]) and not monsters.has(intent["target"]))):
		return   # a malformed or unknown target: nothing happens (as for a ranged attack)
	var tid := str(intent.get("target", divine_spark_target(hero)))
	if tid == "":
		add_log("system", "No one within %d feet needs %s's Divine Spark." % [Character.feature("divine_spark").range, hero["name"]])
		return
	var heal := players.has(tid)
	var target: Dictionary = players[tid] if heal else monsters[tid]
	if not _divine_spark_reaches(hero, target["pos"]):
		add_log("system", "%s can't reach %s with Divine Spark from here (%d feet, in sight)." % [hero["name"], _actor_name(tid), Character.feature("divine_spark").range])
		return
	if heal and target.get("dead", false):
		add_log("system", "It is too late for %s." % target["name"])
		return
	if heal and int(target["hp"]) >= int(target["max_hp"]):
		add_log("system", "%s is not hurt." % target["name"])
		return
	if mode == "combat":
		if not hero["has_action"]:
			add_log("system", "%s has already used their action this turn." % hero["name"])
			return
		hero["has_action"] = false
		hero["attacks_left"] = 0
	hero["channel_divinity"] = int(hero["channel_divinity"]) - 1
	var f := Character.feature("divine_spark")
	var wis := Rules.ability_modifier(int(hero["abilities"]["wis"]))
	var rolled := maxi(0, int(dice.roll(f.dice)["total"]) + wis)
	_emit("divine_spark", {"actor": hero["id"], "target": tid, "heal": heal, "from": hero["pos"], "to": target["pos"],
		"uses": int(hero["channel_divinity"]), "of": max_uses})
	if heal:
		var before := int(target["hp"])
		if before <= 0:
			_revive(target, rolled)
		else:
			target["hp"] = mini(int(target["max_hp"]), before + rolled)
		var gained := int(target["hp"]) - maxi(0, before)
		_emit("healed", {"actor": tid, "by": hero["id"], "item": "Divine Spark", "item_id": "divine_spark", "amount": gained, "rolled": rolled, "hp": int(target["hp"])})
		add_log("roll", "%s calls on the divine: a spark of light gives %s %d HP (rolled %s %+d = %d)%s." % [
			hero["name"], "themself" if tid == hero["id"] else target["name"], gained, f.dice, wis, rolled, " and they are back on their feet" if before <= 0 else ""])
	else:
		var dc := 8 + Rules.proficiency_bonus(int(hero.get("level", 1))) + wis
		var r := Rules.ability_check(dice, 0, dc)   # creatures' Constitution isn't stored: +0, as for Sacred Flame's other saves
		@warning_ignore("integer_division")
		var dmg := rolled / 2 if r["success"] else rolled
		target["hp"] = int(target["hp"]) - dmg
		_emit("save", {"actor": tid, "actor_key": target["key"], "by": hero["id"], "from": hero["pos"], "to": target["pos"], "ability": "con", "dc": dc,
			"natural": r["natural"], "modifier": 0, "total": r["total"], "success": r["success"], "damage": dmg, "with": "divine_spark"})
		add_log("combat", "%s hurls a divine spark at the %s: %d radiant damage (Constitution save %d vs DC %d, %s)." % [
			hero["name"], target["name"], dmg, r["total"], dc, "half on a success" if r["success"] else "failed"])
		_monster_fell_check(target)
		if monsters.has(tid):
			_wake(tid, "is attacked")
		_update_awareness()
	if mode == "combat":
		_maybe_auto_end(hero)


## What the class keys ask for (main.gd sends it as the intent): slot 1 (class_action, C):
## a Fighter's Second Wind, a Rogue's Steady Aim (level 3), a Cleric's Divine Spark (level 2,
## at divine_spark_target()); slot 2 (class_action_2, V): a Fighter's Action Surge (level 2),
## anyone else's Dash (a Rogue's with Cunning Action, a bonus action; a level-1 Fighter's too).
## On C, a class without its feature yet gets the intent anyway, and the rules say why it can't.
func class_action_intent(hero: Dictionary, slot: int) -> Dictionary:
	var id := str(hero["id"])
	var cls := str(hero.get("class_id", ""))
	if slot == 2:
		if Character.action_surge_max(hero) > 0:
			return {"type": "action_surge", "actor": id}
		return {"type": "dash", "actor": id}
	if Character.second_wind_max(hero) > 0:
		return {"type": "second_wind", "actor": id}
	if Character.has_feature(hero, "steady_aim") or cls == "rogue":
		return {"type": "steady_aim", "actor": id}
	if Character.channel_divinity_max(hero) > 0 or cls == "cleric":
		var t := divine_spark_target(hero)
		return {"type": "divine_spark", "actor": id, "target": t} if t != "" else {"type": "divine_spark", "actor": id}
	return {"type": "second_wind", "actor": id}


## Short rest: Action Surge comes back (SRD: after a Short or Long Rest), and one use of
## Channel Divinity (SRD: one expended use on a Short Rest). Returns lines for the GM.
func _rest_feature_uses(h: Dictionary) -> Array:
	var told: Array = []
	var surge := Character.action_surge_max(h)
	if int(h.get("action_surge", 0)) < surge:
		h["action_surge"] = surge
		_emit("feature_back", {"actor": h["id"], "feature": "action_surge", "uses": surge})
		add_log("system", "%s is ready to surge again: Action Surge %d/%d." % [h["name"], surge, surge])
		told.append("%s can Action Surge again" % h["name"])
	var cd := Character.channel_divinity_max(h)
	if int(h.get("channel_divinity", 0)) < cd:
		h["channel_divinity"] = int(h.get("channel_divinity", 0)) + 1
		_emit("feature_back", {"actor": h["id"], "feature": "channel_divinity", "uses": int(h["channel_divinity"])})
		add_log("system", "%s prays and is answered: Channel Divinity %d/%d." % [h["name"], h["channel_divinity"], cd])
		told.append("%s's Channel Divinity returns" % h["name"])
	return told


func _feature_uses_spent(h: Dictionary) -> bool:
	return int(h.get("action_surge", 0)) < Character.action_surge_max(h) or int(h.get("channel_divinity", 0)) < Character.channel_divinity_max(h)


## A creature fell: its XP (balance.json encounters.xp_by_cr, by CR) x advancement.xp_multiplier
## is shared evenly by every hero who is not dead, whoever struck the blow; a remainder goes
## one point each to the first heroes in party order. SRD 5.2.1 (Monsters, Challenge Rating):
## "XP is awarded for defeating the monster in combat or otherwise neutralizing it."
func _award_xp(m: Dictionary) -> void:
	var spec := GameData.monster(str(m.get("key", "")))
	if spec == null:
		return
	var total := int(round(float(spec.xp) * GameData.balance.xp_multiplier))
	var sharers: Array = player_order.filter(func(id): return not players[id].get("dead", false))
	if total <= 0 or sharers.is_empty():
		return
	@warning_ignore("integer_division")
	var each := total / sharers.size()
	var rest := total % sharers.size()
	var shares := {}
	for i in sharers.size():
		var n := each + (1 if i < rest else 0)
		players[sharers[i]]["xp"] = int(players[sharers[i]].get("xp", 0)) + n
		shares[sharers[i]] = n
	_emit("xp", {"actor": m["id"], "key": m["key"], "xp": total, "shares": shares})
	add_log("system", "+%d XP for the %s (%s)." % [total, m["name"], "%d each" % each if rest == 0 else "%d-%d each" % [each, each + 1]] if sharers.size() > 1 else "+%d XP for the %s." % [total, m["name"]])


## Out of a fight, every hero who is not dead and has the XP for the next level gains it,
## one level at a time (Character.level_up(); an event, a log line and one GM event for all).
func _check_level_ups() -> void:
	if game_over or mode != "explore":
		return
	var told: Array = []
	var actor := ""
	for id in player_order:
		var h: Dictionary = players[id]
		while not h.get("dead", false) and Character.can_level_up(h):
			var r := Character.level_up(h)
			var ev := r.duplicate(true)
			ev["actor"] = id
			ev["xp"] = int(h["xp"])
			ev["next"] = Character.next_level_xp(h)
			_emit("level_up", ev)
			var parts: Array = ["+%d HP (max %d)" % [int(r["hp_gain"]), int(r["max_hp"])], "a Hit Point Die (%d)" % int(r["hit_dice"])]
			for a in r["asi"]:
				parts.append("%s +%d" % [Rules.ABILITY_NAMES[a], int(r["asi"][a])])
			if int(r["proficiency"]) > Rules.proficiency_bonus(int(r["level"]) - 1):
				parts.append("Proficiency Bonus +%d" % int(r["proficiency"]))
			for sk in r["expertise"]:
				parts.append("Expertise in %s" % GameData.skill(sk).name)
			if not r["features"].is_empty():
				parts.append("new: " + ", ".join(r["features"]))
			add_log("system", "%s reaches level %d! %s." % [h["name"], int(r["level"]), "; ".join(parts)])
			told.append("%s the %s reaches level %d%s" % [h["name"], Character.title(h), int(r["level"]),
				(" and learns " + ", ".join(r["features"])) if not r["features"].is_empty() else ""])
			if actor == "":
				actor = id
	if not told.is_empty():
		gm_event.emit({"kind": "level_up", "text": "; ".join(told) + ".", "actor": actor, "chain": 0})


# --- room contents ---------------------------------------------------------------

## The engine, not the GM, rolls what a new room holds, so balance stays in code.
## The GM gets these facts and narrates them (and may add a little, within budget).
func _populate_room(room: Dictionary) -> void:
	var rng := dungeon.rng_for("contents:%d" % room["id"])
	var b := GameData.balance
	var group := roll_monster_group(rng, int(room["depth"]), party_levels())
	if group.has("leader"):
		_spawn_monster(group["leader"], room, rng, false)   # a mixed group: its leader first
	for i in group.get("count", 0):
		_spawn_monster(group["key"], room, rng, false)   # asleep until a hero sees it
	if rng.randf() < b.item_chance:
		var r := rng.randi()   # one draw, as without a setting, so the map and the dice don't change
		_place_item(_room_item(r), room, rng)
	if room.get("secret", false) and GameData.dungeon.secret_item:
		_place_item(_room_item(rng.randi()), room, rng)   # what was hidden is worth the finding


## The item a room roll `r` gives: the rules' item, re-skinned by the setting unless it
## is a consumable (a potion stays a real potion; only its display name changes).
func _room_item(r: int) -> String:
	var item_name: String = GameData.flavor_items[r % GameData.flavor_items.size()]
	var w := world()
	if w == null or w.items.is_empty() or GameData.consumable_named(item_name) != null:
		return item_name
	return w.items[r % w.items.size()]


## The levels of the heroes a new room is built for: everyone in the party who isn't
## dead (a dying or stable hero still counts), in party order. Derived from the state
## (joins, leaves and deaths are all recorded inputs), so replays build the same rooms.
func party_levels() -> Array[int]:
	var out: Array[int] = []
	for id in player_order:
		var h: Dictionary = players[id]
		if not h.get("dead", false):
			out.append(int(h.get("level", 1)))
	return out


## The XP a room at `depth` may spend on creatures for heroes of `levels` (SRD 5.2.1
## Gameplay Toolbox, Combat Encounter Difficulty): each hero's XP Budget per Character
## at the depth band's difficulty, summed, times the band's share, the share for the
## party's level (its lowest hero's: `share_by_level`) and the share for its size
## (`share_by_party_size`); a breather room spends
## breather_share of that. Data: balance.json encounters (docs/DATA.md).
func encounter_budget(depth: int, levels: Array, breather: bool = false) -> float:
	var b := GameData.balance
	var band := b.band_for(depth)
	var total := 0
	for lv in levels:
		total += b.xp_budget_per_character(int(lv), str(band["difficulty"]))
	var budget := float(total) * float(band["share"]) * (b.share_for(levels.min()) * b.share_for_size(levels.size()) if not levels.is_empty() else 1.0)
	return budget * b.breather_share if breather else budget


## What monsters a new room at `depth` holds for a party of `levels`: {key, count, xp,
## budget, difficulty, breather, max_cr} and, for a mixed group, {leader, leader_xp} (one
## leader of kind `leader` besides the `count` of `key`; xp counts all of them), or {} for
## none. SRD 5.2.1 Gameplay Toolbox, Combat Encounter Difficulty (docs/DATA.md, Monsters):
## the creatures allowed are those within the CR cap, the depth's or the party level's if
## higher (`max_cr_for()`: Troubleshooting, Powerful Creatures); one kind is picked evenly
## among those whose group spends at least the party level's `min_spend_by_level` share of
## the budget (Step 3: "spend as
## much of your XP budget as you can without going over"; if none can, the kinds that
## spend the most), then as many of it as the budget buys, at least one, at most
## max_per_character per hero (Troubleshooting, Many Creatures) and max_group in all. If
## the budget buys none, one of the cheapest creatures within the cap. From a party level
## of `leaders.from_level`, a room that isn't a breather may instead hold a leader, the
## strongest kind costing at most `leaders.share` of the budget, and minions of a weaker
## kind for the rest (Combat Encounters: Mixed Monster Groups; two stat blocks at most,
## Troubleshooting: Number of Stat Blocks). Draws: chance, breather, kind (three) for a
## group, one for an empty room. A party at the leaders' level draws once more before the
## kind (led or not); a led room then draws its leader and its minions' kind in place of
## the kind (and the kind too if no minion fits: the room falls back to one kind).
func roll_monster_group(rng: RandomNumberGenerator, depth: int, levels: Array) -> Dictionary:
	var b := GameData.balance
	if rng.randf() >= b.monster_chance:
		return {}
	var breather := rng.randf() < b.breather_chance
	var budget := encounter_budget(depth, levels, breather)
	if levels.is_empty():
		return {}
	var party_level: int = levels.min()
	var max_cr := b.max_cr_for(depth, party_level)
	var allowed: Array = GameData.monsters.keys().filter(func(k): return GameData.monsters[k].cr <= max_cr + 0.0001)
	if allowed.is_empty():
		return {}
	var most := clampi(b.max_per_character * levels.size(), 1, b.max_group)
	var base := {"budget": budget, "difficulty": str(b.band_for(depth)["difficulty"]), "breather": breather, "max_cr": max_cr}
	if b.leader_from_level > 0 and party_level >= b.leader_from_level and most >= 2:
		var led := rng.randf() < b.leader_chance and not breather
		if led:
			var g := _led_group(rng, allowed, budget, most, b.min_spend_for(party_level))
			if not g.is_empty():
				g.merge(base)
				return g
	var key: String = _pick_kind(rng, allowed, budget, most, b.min_spend_for(party_level))
	var xp: int = GameData.monsters[key].xp
	var count := _count_for(xp, budget, most)
	var out := {"key": key, "count": count, "xp": xp * count}
	out.merge(base)
	return out


## How many of a creature worth `xp` a budget buys: at least one, at most `most`.
static func _count_for(xp: int, budget: float, most: int) -> int:
	return most if xp <= 0 else clampi(int(floor(budget / xp + 0.0001)), 1, most)


## One kind of `allowed` for a group of at most `most` on `budget` (one draw): evenly among
## those whose group spends at least `min_spend` of the budget, else those spending the most;
## if none is affordable, the cheapest.
func _pick_kind(rng: RandomNumberGenerator, allowed: Array, budget: float, most: int, min_spend: float) -> String:
	var options: Array = allowed.filter(func(k): return GameData.monsters[k].xp <= budget + 0.0001)
	if options.is_empty():
		var cheapest: int = allowed.map(func(k): return GameData.monsters[k].xp).min()
		options = allowed.filter(func(k): return GameData.monsters[k].xp == cheapest)
	elif min_spend > 0.0:
		var spend := func(k: String) -> int:
			var x: int = GameData.monsters[k].xp
			return x * _count_for(x, budget, most)
		var enough: Array = options.filter(func(k): return float(spend.call(k)) >= min_spend * budget - 0.0001)
		if enough.is_empty():
			var best: int = options.map(func(k): return spend.call(k)).max()
			enough = options.filter(func(k): return spend.call(k) == best)
		options = enough
	return options[rng.randi() % options.size()]


## A leader and its minions on `budget` (two draws): the leader is one of the strongest
## kinds (highest CR) costing at most leaders.share of the budget; the minions, of a kind
## with a lower CR (picked as _pick_kind does, on what is left), fill the rest, the group
## staying within `most`. {} when no leader or no minion fits.
func _led_group(rng: RandomNumberGenerator, allowed: Array, budget: float, most: int, min_spend: float) -> Dictionary:
	var b := GameData.balance
	var leaders: Array = allowed.filter(func(k): return GameData.monsters[k].xp <= budget * b.leader_share + 0.0001)
	if leaders.is_empty():
		return {}
	var top: float = leaders.map(func(k): return GameData.monsters[k].cr).max()
	leaders = leaders.filter(func(k): return absf(GameData.monsters[k].cr - top) < 0.0001)
	var leader: String = leaders[rng.randi() % leaders.size()]
	var lxp: int = GameData.monsters[leader].xp
	var rest := budget - lxp
	var minions: Array = allowed.filter(func(k): return GameData.monsters[k].cr < top - 0.0001 and GameData.monsters[k].xp <= rest + 0.0001)
	if minions.is_empty():
		return {}
	var key := _pick_kind(rng, minions, rest, most - 1, min_spend)
	var xp: int = GameData.monsters[key].xp
	var count := _count_for(xp, rest, most - 1)
	return {"key": key, "count": count, "leader": leader, "leader_xp": lxp, "xp": xp * count + lxp}


## Places a creature in a room. `awake` creatures join (or start) the fight at once;
## sleeping ones wait until a hero sees them (_update_awareness).
func _spawn_monster(key: String, room: Dictionary, rng: RandomNumberGenerator, awake: bool) -> bool:
	var spec := GameData.monster(key)
	var p := _random_free_tile(room, rng)
	if p == NO_TILE:
		return false
	var id := "m%d" % _next_id
	_next_id += 1
	var hp := maxi(1, int(dice.roll(spec.hp)["total"]))
	monsters[id] = {
		"id": id, "key": key, "name": monster_display_name(key), "pos": p, "hp": hp, "max_hp": hp,
		"ac": spec.ac, "attack_bonus": spec.attack_bonus, "damage": spec.damage,
		"speed": spec.speed, "dex": spec.dex, "awake": false, "room": room["id"], "lost_turns": 0, "has_reaction": true,
	}
	if spec.ranged != null:
		monsters[id]["ranged"] = spec.ranged.duplicate()
	_monster_at_tile[p] = id
	_emit("spawned", {"actor": id, "key": key, "pos": p})
	if awake:
		monsters[id]["awake"] = true
		_awake_ids[id] = true
		if mode == "combat":
			_join_initiative(id)
	return true


## A creature's name in this delve: the setting's flavor name ("hill-hound" for a
## wolf), else the SRD name. Stats always come from the SRD key.
func monster_display_name(key: String) -> String:
	var w := world()
	if w != null and w.monster_name(key) != "":
		return w.monster_name(key)
	return GameData.monster(key).name


func _remove_monster(id: String) -> void:
	var m: Dictionary = monsters[id]
	if _monster_at_tile.get(m["pos"]) == id:
		_monster_at_tile.erase(m["pos"])
	_awake_ids.erase(id)
	monsters.erase(id)
	_remove_from_initiative(id)


func _place_item(item_name: String, room: Dictionary, rng: RandomNumberGenerator) -> void:
	var p := _random_free_tile(room, rng)
	if p != NO_TILE:
		items.append({"id": "i%d" % _next_id, "name": item_name, "pos": p})
		_next_id += 1


func _pick_up_items(hero: Dictionary) -> void:
	for it in items.duplicate():
		if it["pos"] == hero["pos"]:
			hero["inventory"].append(it["name"])
			items.erase(it)
			add_log("system", "%s picks up %s." % [hero["name"], item_display_name(it["name"])])
			_emit("pickup", {"actor": hero["id"], "item": it["name"], "pos": it["pos"]})


func _apply_gm_action(a: Dictionary, event: Dictionary) -> void:
	var actor_id := str(event.get("actor", ""))
	if not players.has(actor_id):
		var alive := living_players()
		if alive.is_empty():
			return
		actor_id = alive[0]
	var hero: Dictionary = players[actor_id]
	var chain := int(event.get("chain", 0))
	# Per-game counter, not log_seq: log_seq keeps counting across games (clients
	# rely on that), so seeding from it would make GM placements differ on replay.
	_gm_actions += 1
	match str(a.get("type", "none")):
		"ability_check":
			var ab := str(a.get("ability", ""))
			var skill_id := str(a.get("skill", ""))
			if skill_id != "":
				if not GameData.skills.has(skill_id):
					return
				ab = GameData.skill(skill_id).ability
			elif not (ab in Rules.ABILITIES):
				return
			var roll_mode := str(a.get("mode", "normal"))
			var d20_mode := 0
			match roll_mode:
				"", "normal":
					roll_mode = "normal"
				"advantage":
					d20_mode = 1
				"disadvantage":
					d20_mode = -1
				_:
					return
			var dc := clampi(int(a.get("dc", 10)), GameData.balance.gm_dc_min, GameData.balance.gm_dc_max)
			var mod := Rules.check_modifier(hero, ab, skill_id)
			var proficiency := Rules.skill_proficiency(hero, skill_id)
			var proficient := proficiency > 0
			var r := Rules.ability_check(dice, mod, dc, d20_mode, Character.is_lucky(hero))
			var check_name: String = Rules.ABILITY_NAMES[ab]
			if skill_id != "":
				check_name += " (%s)" % GameData.skill(skill_id).name
			var dice_text := str(r["natural"])
			var mode_text := ""
			if d20_mode != 0:
				dice_text = "%s, keeping %d" % [str(r["rolls"]), r["natural"]]
				mode_text = " with " + roll_mode
			var proficiency_text := (" (expertise)" if proficiency > Rules.proficiency_bonus(int(hero["level"])) else " (proficient)") if proficient else ""
			if r["rerolled"]:
				dice_text += " after a lucky reroll"
			var text := "%s makes a %s check%s%s (DC %d) for \"%s\": rolled %s%+d = %d, %s." % [
				hero["name"], check_name, proficiency_text, mode_text, dc, str(a.get("reason", "")).left(80),
				dice_text, mod, r["total"], "SUCCESS" if r["success"] else "FAILURE"]
			add_log("roll", text)
			_gm_took = true
			_emit("check_success" if r["success"] else "check_fail", {
				"actor": actor_id, "ability": ab, "skill": skill_id, "modifier": mod, "mode": roll_mode,
				"proficient": proficient, "proficiency": proficiency,
				"natural": r["natural"], "rolls": r["rolls"], "dc": dc, "total": r["total"],
			})
			if chain < GameData.balance.gm_max_chain:
				gm_event.emit({"kind": "check_result", "text": text, "actor": actor_id, "chain": chain + 1})
		"spawn_monster":
			var key := str(a.get("monster", ""))
			var rid := dungeon.room_at(hero["pos"])
			if not GameData.monsters.has(key) or rid < 0:
				return
			var count := clampi(int(a.get("count", 1)), 1, GameData.balance.gm_max_spawn_count)
			count = mini(count, GameData.balance.gm_max_spawns_per_room - int(_gm_spawned.get(rid, 0)))
			var rng := dungeon.rng_for("gm-spawn:%d:%d" % [rid, _gm_actions])
			var spawned := 0
			for i in count:
				if _spawn_monster(key, dungeon.rooms[rid], rng, true):   # an alarm: they come ready
					spawned += 1
			_gm_spawned[rid] = int(_gm_spawned.get(rid, 0)) + spawned
			_gm_took = spawned > 0
			if spawned > 0 and mode == "explore":
				_start_combat()
		"place_item":
			var item_name := str(a.get("item", "")).strip_edges().left(48)
			var rid := dungeon.room_at(hero["pos"])
			if item_name.is_empty() or rid < 0:
				return
			var before := items.size()
			_place_item(item_name, dungeon.rooms[rid], dungeon.rng_for("gm-item:%d:%d" % [rid, _gm_actions]))
			_gm_took = items.size() > before
		"reveal_secret":
			# Only one of the secrets STATE offered this turn, each once.
			var w := world()
			var v = a.get("secret")
			if w == null or typeof(v) not in [TYPE_INT, TYPE_FLOAT] or float(v) != floorf(float(v)):
				return
			var index := int(v)
			if not offered_secrets().any(func(e): return int(e["id"]) == index):
				return
			secrets_known.append(index)
			_gm_took = true
			add_log("system", "A secret of %s comes to light (%d of %d known)." % [w.name, secrets_known.size(), w.secrets.size()])
			_emit("secret_revealed", {"actor": actor_id, "index": index, "text": w.secrets[index],
				"known": secrets_known.size(), "of": w.secrets.size()})
		"remember":
			# The GM notes a person, promise or place it established. Only the GM's kinds
			# (secrets and the fallen are the engine's); names and notes cleaned and clipped.
			var kind := str(a.get("kind", ""))
			if not kind in WorldMemory.GM_KINDS:
				return
			if WorldMemory.add(memory, kind, a.get("name", ""), a.get("note", ""), dungeon.room_at(hero["pos"]), "gm"):
				_gm_took = true
				_emit("remembered", {"actor": actor_id, "kind": kind, "name": WorldMemory.clean(a.get("name", ""), WorldMemory.MAX_NAME)})
		"secure_door":
			# The GM locks, or sets a trap on, one of the doors STATE listed for the acting
			# hero's room (by its number there). Only plain parts of a door change: a door
			# keeps any lock or trap it has; at most gm_max_per_room per room. A trap must be
			# one the room's depth allows (traps.json min_depth), or "" for the engine's pick.
			var rid := dungeon.room_at(hero["pos"])
			var v = a.get("door")
			if rid < 0 or typeof(v) not in [TYPE_INT, TYPE_FLOAT] or float(v) != floorf(float(v)):
				return
			var doors := _room_doors(rid, true)
			if int(v) < 0 or int(v) >= doors.size() or int(_gm_doors.get(rid, 0)) >= GameData.dungeon.gm_max_per_room:
				return
			var p: Vector2i = doors[int(v)]
			var rec: Dictionary = dungeon.doors[p]
			match str(a.get("feature", "")):
				"lock":
					if rec.get("lock", false):
						return
					dungeon.set_door(p, {"lock": true})
					add_log("system", "Somewhere in the walls a bolt slides home: the %s door is locked." % _wall_name(rec["dir"]))
					_emit("door_locked", {"actor": "", "pos": p, "by": "gm"})
				"trap":
					if str(rec.get("trap", "")) != "":
						return
					var allowed := GameData.traps_at(int(dungeon.rooms[rid]["depth"]))
					var id := str(a.get("trap", ""))
					if id == "" and not allowed.is_empty():
						id = allowed[dungeon.rng_for("gm-trap:%d" % _gm_actions).randi() % allowed.size()]
					if not id in allowed:
						return
					var changes := {"trap": id, "trap_found": false}
					if GameData.trap(id).on_lock:
						changes["lock"] = true
					dungeon.set_door(p, changes)   # hidden: no event, the narration gives the sign
				_:
					return
			map_version += 1
			_gm_doors[rid] = int(_gm_doors.get(rid, 0)) + 1
			_gm_took = true
		"hint_secret":
			# Only where a secret door really waits unfound (STATE gm_only), once a room:
			# searches here get Advantage, passive Perception +5 (SRD 5.2.1).
			var rid := dungeon.room_at(hero["pos"])
			if rid < 0 or hinted.has(rid):
				return
			var waiting := _room_doors(rid, false).any(func(p): return dungeon.doors[p].get("secret", false) and not dungeon.doors[p].get("found", false))
			if not waiting:
				return
			hinted[rid] = true
			_gm_took = true
			_emit("secret_hinted", {"actor": actor_id, "room": rid})
			_notice_passively(hero)


# --- doors: locks, traps, secret doors and stairs (docs/MAP_GENERATION.md#doors) ----------

## Whether a hero is proficient with Thieves' Tools (SRD 5.2.1: the Rogue, and the
## Criminal background; data/srd/traps.json). Heroes carry no equipment yet, so a
## proficient hero is taken to have the kit.
static func has_thieves_tools(hero: Dictionary) -> bool:
	var tools: GameData.ToolSpec = GameData.thieves_tools
	return tools != null and (str(hero.get("class_id", "")) in tools.classes or str(hero.get("background", "")) in tools.backgrounds)


## A check with Thieves' Tools: {modifier, mode}. Dexterity plus the Proficiency Bonus,
## with Advantage when the hero is also proficient in the skill used with it (SRD 5.2.1
## Equipment, Tool Proficiency: Sleight of Hand for the fine work).
static func tool_check(hero: Dictionary) -> Dictionary:
	var tools: GameData.ToolSpec = GameData.thieves_tools
	var mod := Rules.ability_modifier(int(hero["abilities"][tools.ability])) + Rules.proficiency_bonus(int(hero.get("level", 1)))
	return {"modifier": mod, "mode": 1 if tools.skill != "" and tools.skill in hero.get("skills", []) else 0}


## How a hero would get through a locked door: {method: "pick" | "force", ability, skill,
## modifier, mode, dc}. Picking takes Thieves' Tools (a Dexterity check, DC 15); anyone
## can force it with Strength (Athletics). A hero with the tools picks unless forcing is
## clearly better (Advantage counts as about +4); forcing is loud.
static func lock_option(hero: Dictionary) -> Dictionary:
	var rules := GameData.dungeon
	var force := {"method": "force", "ability": "str", "skill": "athletics",
		"modifier": Rules.check_modifier(hero, "str", "athletics"), "mode": 0, "dc": rules.force_dc}
	if not has_thieves_tools(hero):
		return force
	var t := tool_check(hero)
	var pick := {"method": "pick", "ability": GameData.thieves_tools.ability, "skill": "", "modifier": int(t["modifier"]),
		"mode": int(t["mode"]), "dc": GameData.thieves_tools.pick_lock_dc}
	return force if int(force["modifier"]) > int(pick["modifier"]) + 4 * int(pick["mode"]) else pick


## 10 + the hero's Wisdom (Perception) check bonus, +5 where the GM hinted (SRD 5.2.1
## Rules Glossary, Passive Perception: +5 with Advantage).
static func passive_perception(hero: Dictionary, advantage: bool = false) -> int:
	return 10 + Rules.check_modifier(hero, "wis", "perception") + (5 if advantage else 0)


## The highest level among the living heroes: a trap's SRD level tier.
func _party_tier_level() -> int:
	var best := 1
	for id in player_order:
		if not players[id].get("dead", false):
			best = maxi(best, int(players[id].get("level", 1)))
	return best


## Walking into a known unexplored door: true when it may open now. A found trap is
## worked on (disarmed) and a lock tried; each of those is the whole step.
func _door_ready(hero: Dictionary, p: Vector2i) -> bool:
	var rec: Dictionary = dungeon.doors[p]
	if str(rec.get("trap", "")) != "" and rec.get("trap_found", false):
		_disarm_trap(hero, p)
		return false
	if rec.get("lock", false):
		return _try_lock(hero, p)
	return true


## Opens the door at p for `hero`: an undisarmed trap on it goes off first (and is spent);
## a hero it drops doesn't get through. Then the room behind is built and filled.
## Returns false when the hero doesn't step in (rubble, or dropped by the trap).
func _open_door_at(hero: Dictionary, p: Vector2i) -> bool:
	var rec: Dictionary = dungeon.doors[p]
	if str(rec.get("trap", "")) != "":
		_trigger_trap(hero, p, str(rec["trap"]))
		if int(hero["hp"]) <= 0:
			_check_party_fallen()
			if not game_over and mode == "combat" and current_actor() == hero["id"]:
				_advance_turn()
			return false
	var secret := bool(rec.get("secret", false))
	var room := dungeon.open_door(p)
	map_version += 1
	if room.is_empty():
		add_log("system", "Rubble blocks this doorway.")
		_emit("door_blocked", {"actor": hero["id"], "pos": p})
		return false
	_populate_room(room)
	add_log("system", "%s opens a %sdoor: %s." % [hero["name"], "hidden " if secret else "", room_name(room)])
	var ev := {"actor": hero["id"], "pos": p, "room": room["id"], "kind": room["kind"], "name": room_name(room)}
	if room.has("stairs"):
		ev["stairs"] = room["stairs"]
	_emit("door_open", ev)
	if room.has("stairs"):
		add_log("system", "Stairs lead down from the middle of %s.%s" % [room_name(room), _door_line("stairs", room["stairs"])])
	gm_event.emit({"kind": "room_revealed", "text": _describe_room(room), "actor": hero["id"], "chain": 0})
	return true


## Picking or forcing the lock at p (SRD 5.2.1: Thieves' Tools, Pick a lock DC 15;
## forcing a stuck door is a Strength (Athletics) check). In a fight it takes the hero's
## action (Utilize). Forcing is loud whatever the roll, and so is a failed pick: sleeping
## creatures near the door wake. Returns true when the door is unlocked (it opens at once).
func _try_lock(hero: Dictionary, p: Vector2i) -> bool:
	if mode == "combat":
		if not hero["has_action"]:
			add_log("system", "%s has already acted this turn; the lock will wait (Space ends the turn)." % hero["name"])
			return false
		hero["has_action"] = false
	var opt := lock_option(hero)
	var r := Rules.ability_check(dice, int(opt["modifier"]), int(opt["dc"]), int(opt["mode"]), Character.is_lucky(hero))
	var picking: bool = opt["method"] == "pick"
	var what := "%s check with %s" % [Rules.ABILITY_NAMES[opt["ability"]], GameData.thieves_tools.name] if picking \
		else "Strength (Athletics) check"
	var dice_text := str(r["natural"]) if int(opt["mode"]) == 0 else "%s with advantage, keeping %d" % [str(r["rolls"]), r["natural"]]
	add_log("roll", "%s %s the lock: %s (DC %d), rolled %s%+d = %d, %s." % [hero["name"], "picks at" if picking else "throws a shoulder at",
		what, int(opt["dc"]), dice_text, int(opt["modifier"]), r["total"], "SUCCESS" if r["success"] else "FAILURE"])
	_emit("check_success" if r["success"] else "check_fail", {
		"actor": hero["id"], "ability": opt["ability"], "skill": opt["skill"], "modifier": opt["modifier"],
		"mode": "advantage" if int(opt["mode"]) > 0 else "normal", "natural": r["natural"], "rolls": r["rolls"],
		"dc": opt["dc"], "total": r["total"], "door": p, "method": opt["method"]})
	if r["success"]:
		dungeon.set_door(p, {"lock": false})
		map_version += 1
		_emit("lock_picked" if picking else "door_forced", {"actor": hero["id"], "pos": p})
		add_log("system", ("The lock clicks open." if picking else "The door bursts open with a crash.") + _door_line("locked", p))
	else:
		_emit("door_locked", {"actor": hero["id"], "pos": p, "method": opt["method"]})
		add_log("system", "The lock holds.")
	if not picking or not r["success"]:
		_make_noise(p, hero)
	if mode == "combat" and r["success"] == false:
		_maybe_auto_end(hero)
	return bool(r["success"])


## A loud noise at p: sleeping creatures within noise_tiles steps wake (no line of sight
## needed; walls don't stop the sound). Local: only tiles around p are looked at.
func _make_noise(p: Vector2i, hero: Dictionary) -> void:
	var reach := GameData.dungeon.noise_tiles
	var woke := 0
	_emit("noise", {"actor": hero["id"], "pos": p})
	for x in range(p.x - reach, p.x + reach + 1):
		for y in range(p.y - reach, p.y + reach + 1):
			var q := Vector2i(x, y)
			var mid := str(_monster_at_tile.get(q, ""))
			if mid.is_empty() or _awake_ids.has(mid) or _manhattan(p, q) > reach:
				continue
			_wake(mid, "hears the racket at the door")
			woke += 1
	if woke > 0 and mode == "explore" and not game_over:
		_start_combat()


## A trap goes off on the hero opening its door (SRD 5.2.1 Gameplay Toolbox, Traps): a
## saving throw where the trap has one (d20 + the ability's modifier; saving-throw
## proficiencies aren't in the engine yet), damage at the party's level tier, half on a
## success where the trap says so. The trap is spent.
func _trigger_trap(hero: Dictionary, p: Vector2i, trap_id: String) -> void:
	var t := GameData.trap(trap_id)
	dungeon.set_door(p, {"trap": "", "trap_found": false})
	map_version += 1
	if t == null:
		return
	var tier := t.at_level(_party_tier_level())
	var ev := {"actor": hero["id"], "pos": p, "trap": trap_id, "name": t.name, "save": t.save, "damage": 0, "success": false}
	var saved := false
	var text := "A %s! " % t.name
	if t.save != "":
		var mod := Rules.ability_modifier(int(hero["abilities"][t.save]))
		var r := Rules.ability_check(dice, mod, int(tier["dc"]), 0, Character.is_lucky(hero))
		saved = bool(r["success"])
		ev.merge({"natural": r["natural"], "rolls": r["rolls"], "modifier": mod, "total": r["total"], "dc": tier["dc"], "success": saved}, true)
		text += "%s makes a %s saving throw (DC %d): rolled %d%+d = %d, %s. " % [hero["name"], Rules.ABILITY_NAMES[t.save],
			int(tier["dc"]), r["natural"], mod, r["total"], "SUCCESS" if saved else "FAILURE"]
	var dmg := 0
	if not saved or t.half_on_save:
		var times := 1 if t.count == "" else maxi(1, int(dice.roll(t.count)["total"]))
		for i in times:
			dmg += Rules.damage(dice, str(tier["damage"]))
		if str(tier["extra_damage"]) != "":
			dmg += Rules.damage(dice, str(tier["extra_damage"]))
		if saved:
			dmg = floori(dmg / 2.0)
	ev["damage"] = dmg
	_emit("trap_triggered", ev)
	text += "%s takes %d %s damage." % [hero["name"], dmg, t.damage_type] if dmg > 0 else "%s escapes unhurt." % hero["name"]
	add_log("combat", text + _door_line("trapped", p))
	if dmg > 0:
		_hero_takes(hero, dmg)


## Working on a found trap: the traps the SRD lets you wedge or cut need no check; the
## needle takes Dexterity (Sleight of Hand) DC 15, or Thieves' Tools (Dexterity, DC 15),
## whichever is better, and a failure that the trap says triggers it does. In a fight it
## takes the hero's action.
func _disarm_trap(hero: Dictionary, p: Vector2i) -> void:
	var rec: Dictionary = dungeon.doors[p]
	var t := GameData.trap(str(rec.get("trap", "")))
	if t == null:
		dungeon.set_door(p, {"trap": "", "trap_found": false})
		return
	if mode == "combat":
		if not hero["has_action"]:
			add_log("system", "%s has already acted this turn (Space ends the turn)." % hero["name"])
			return
		hero["has_action"] = false
	if t.disarm_dc <= 0:
		dungeon.set_door(p, {"trap": "", "trap_found": false})
		map_version += 1
		add_log("system", "%s makes the %s safe." % [hero["name"], t.name])
		_emit("trap_disarmed", {"actor": hero["id"], "pos": p, "trap": t.id, "name": t.name})
		return
	var mod := Rules.check_modifier(hero, "dex", t.disarm_skill)
	var roll_mode := 0
	var with := Rules.ABILITY_NAMES["dex"] + (" (%s)" % GameData.skill(t.disarm_skill).name if t.disarm_skill != "" else "")
	var dc := t.disarm_dc
	if has_thieves_tools(hero):
		var tc := tool_check(hero)
		if int(tc["modifier"]) + 4 * int(tc["mode"]) >= mod:
			mod = int(tc["modifier"])
			roll_mode = int(tc["mode"])
			with = "%s with %s" % [Rules.ABILITY_NAMES[GameData.thieves_tools.ability], GameData.thieves_tools.name]
			dc = GameData.thieves_tools.disarm_dc
	var r := Rules.ability_check(dice, mod, dc, roll_mode, Character.is_lucky(hero))
	add_log("roll", "%s works at the %s: %s check (DC %d), rolled %d%+d = %d, %s." % [hero["name"], t.name, with, dc,
		r["natural"], mod, r["total"], "SUCCESS" if r["success"] else "FAILURE"])
	_emit("check_success" if r["success"] else "check_fail", {"actor": hero["id"], "ability": "dex", "skill": t.disarm_skill,
		"modifier": mod, "mode": "advantage" if roll_mode > 0 else "normal", "natural": r["natural"], "rolls": r["rolls"],
		"dc": dc, "total": r["total"], "door": p})
	if r["success"]:
		dungeon.set_door(p, {"trap": "", "trap_found": false})
		map_version += 1
		_emit("trap_disarmed", {"actor": hero["id"], "pos": p, "trap": t.id, "name": t.name})
		add_log("system", "The %s is disarmed." % t.name)
	elif t.disarm_fail_triggers:
		_trigger_trap(hero, p, t.id)
		_check_party_fallen()
	if mode == "combat" and int(hero["hp"]) > 0:
		_maybe_auto_end(hero)


## The unexplored doors of a room as the GM and the search see them, in a fixed order
## (by position): every door, or only those the party can see.
func _room_doors(rid: int, visible_only: bool) -> Array:
	var out: Array = []
	for p in dungeon.doors:
		if int(dungeon.doors[p]["room"]) == rid and (not visible_only or dungeon.is_known_door(p)):
			out.append(p)
	out.sort()
	return out


## A hero who steps next to a hidden secret door or an unfound trap its Perception can
## find notices it when its passive Perception reaches the DC (SRD 5.2.1). No dice.
func _notice_passively(hero: Dictionary) -> void:
	var at: Vector2i = hero["pos"]
	for x in range(-1, 2):
		for y in range(-1, 2):
			var p := at + Vector2i(x, y)
			if not dungeon.doors.has(p):
				continue
			var rec: Dictionary = dungeon.doors[p]
			var passive := passive_perception(hero, hinted.has(int(rec["room"])))
			if rec.get("secret", false) and not rec.get("found", false) and passive >= GameData.dungeon.secret_dc:
				_find_secret(hero, p, "notices")
			var t := GameData.trap(str(rec.get("trap", "")))
			if t != null and not rec.get("trap_found", false) and t.detect_skill == "perception" and passive >= t.detect_dc:
				_find_trap(hero, p, "notices")


func _find_secret(hero: Dictionary, p: Vector2i, how: String) -> void:
	dungeon.set_door(p, {"found": true})
	map_version += 1
	add_log("system", "%s %s a hidden door in the wall!%s" % [hero["name"], how, _door_line("secret", p)])
	_emit("secret_found", {"actor": hero["id"], "pos": p})


func _find_trap(hero: Dictionary, p: Vector2i, how: String) -> void:
	var t := GameData.trap(str(dungeon.doors[p]["trap"]))
	dungeon.set_door(p, {"trap_found": true})
	map_version += 1
	add_log("system", "%s %s a %s at the door. Walk into it to make it safe." % [hero["name"], how, t.name])
	_emit("trap_found", {"actor": hero["id"], "pos": p, "trap": t.id, "name": t.name})


## {type: "search", actor}: the hero searches the room it stands in, once (SRD 5.2.1 Search
## and Study actions, folded into one d20: each hidden thing is checked against its own
## skill, Wisdom (Perception) for secret doors and most traps, Intelligence
## (Investigation) for pits). Advantage where the GM hinted. In a fight it takes the
## hero's action on its turn.
func _intent_search(hero: Dictionary) -> void:
	if int(hero["hp"]) <= 0:
		return
	if mode == "combat" and (current_actor() != hero["id"] or not hero["has_action"]):
		return
	var rid := dungeon.room_at(hero["pos"])
	if rid < 0:
		add_log("system", "There is little to search in a passage; step into a room.")
		return
	var done: Array = searched.get(rid, [])
	if hero["id"] in done:
		add_log("system", "%s has already searched %s." % [hero["name"], room_name(dungeon.rooms[rid])])
		return
	done.append(hero["id"])
	searched[rid] = done
	if mode == "combat":
		hero["has_action"] = false
	var adv := 1 if hinted.has(rid) else 0
	var d := dice.d20(adv, Character.is_lucky(hero))
	var natural := int(d["natural"])
	var per := natural + Rules.check_modifier(hero, "wis", "perception")
	var inv := natural + Rules.check_modifier(hero, "int", "investigation")
	var found := 0
	for p in _room_doors(rid, false):
		var rec: Dictionary = dungeon.doors[p]
		if rec.get("secret", false) and not rec.get("found", false) and per >= GameData.dungeon.secret_dc:
			_find_secret(hero, p, "finds")
			found += 1
		var t := GameData.trap(str(rec.get("trap", "")))
		if t != null and not rec.get("trap_found", false) and (per if t.detect_skill == "perception" else inv) >= t.detect_dc:
			_find_trap(hero, p, "finds")
			found += 1
	var dice_text := str(natural) if adv == 0 else "%s with advantage, keeping %d" % [str(d["rolls"]), natural]
	add_log("roll", "%s searches %s: rolled %s, Perception %d, Investigation %d.%s" % [hero["name"], room_name(dungeon.rooms[rid]),
		dice_text, per, inv, "" if found > 0 else " Nothing turns up."])
	_emit("search", {"actor": hero["id"], "room": rid, "natural": natural, "rolls": d["rolls"], "mode": "advantage" if adv > 0 else "normal",
		"perception": per, "investigation": inv, "found": found})
	if mode == "combat":
		_maybe_auto_end(hero)


## Where the party stands with the stairs: {on: bool (the hero is on them), missing:
## [names of living heroes not in the stairs' room]}.
func stairs_status(hero: Dictionary) -> Dictionary:
	var out := {"on": dungeon != null and dungeon.stairs != DungeonGenerator.NO_STAIRS and hero.get("pos") == dungeon.stairs, "missing": []}
	if not out["on"]:
		return out
	var rid := dungeon.room_at(dungeon.stairs)
	for id in living_players():
		if dungeon.room_at(players[id]["pos"]) != rid:
			out["missing"].append(str(players[id]["name"]))
	return out


## {type: "descend", actor, confirm?}: a hero on the stairs takes the party down, out of a
## fight, when every living hero is in the stairs' room; the host (peer 1) may lead the
## whole party down without waiting (confirm: true), the party vote being theirs.
func _intent_descend(hero: Dictionary, sender: int, confirm: bool) -> void:
	if int(hero["hp"]) <= 0 or mode != "explore":
		return
	var st := stairs_status(hero)
	if not st["on"]:
		return
	if not st["missing"].is_empty() and not (confirm and sender == 1):
		add_log("system", "Gather the party first: %s %s not here.%s" % [", ".join(st["missing"]), "is" if st["missing"].size() == 1 else "are",
			" (Press it again to lead everyone down.)" if sender == 1 else ""])
		_emit("descend_wait", {"actor": hero["id"], "missing": st["missing"].size()})
		return
	_descend(hero)


## The next level: a new map from the seed and the level index (only one level is ever
## loaded); heroes keep everything they have, creatures and items left above are gone.
func _descend(hero: Dictionary) -> void:
	dungeon_level += 1
	dungeon = DungeonGenerator.new(world_seed, dungeon_level)
	var start := dungeon.create_start_room()
	map_version += 1
	monsters.clear()
	items.clear()
	_monster_at_tile.clear()
	_awake_ids.clear()
	initiative.clear()
	_init_order.clear()
	turn_index = 0
	round_num = 0
	_gm_spawned.clear()
	searched = {}
	hinted = {}
	_gm_doors = {}
	for e in memory:
		e["room"] = -1   # room ids start again on every level
	_emit("descend", {"actor": hero["id"], "level": dungeon_level + 1, "depth": int(start["depth"]), "pos": start["center"]})
	for id in player_order:
		var h: Dictionary = players[id]
		h["pos"] = _free_tile_near(start["center"])
		h["moves_left"] = int(h["speed"])
		h["has_action"] = true
		h["has_bonus_action"] = true
		h["has_reaction"] = true
		h["disengaged"] = false
		_emit("spawned", {"actor": id, "pos": h["pos"]})
	add_log("system", "%s leads the party down the stairs to level %d of the deep." % [hero["name"], dungeon_level + 1])
	var facts := _room_facts(start)
	facts["level"] = dungeon_level + 1
	facts["arrived_by"] = "the stairs down"
	gm_event.emit({"kind": "room_revealed", "text": "A new area is revealed: " + JSON.stringify(facts), "actor": hero["id"], "chain": 0})


## A line from the world for a door kind ("locked", "trapped", "secret", "stairs"), picked
## by the door's position (its own RNG: the dice are untouched): " <line>" or "" (the
## classic dungeon, or a world without lines for it).
func _door_line(kind: String, p: Vector2i) -> String:
	var w := world()
	if w == null:
		return ""
	var lines: Array = w.door_lines.get(kind, [])
	if lines.is_empty():
		return ""
	return " " + str(lines[dungeon.rng_for("door-line:%s:%d,%d" % [kind, p.x, p.y]).randi() % lines.size()])


# --- helpers ---------------------------------------------------------------------

## with_doors: the GM's view of the room's unexplored doors too (STATE location): each one
## the party can see, numbered for secure_door, with what the party knows of it, and what
## only the GM knows (hidden doors and unfound traps), so it can hint fairly.
func _room_facts(room: Dictionary, with_doors: bool = false) -> Dictionary:
	var rect: Rect2i = room["rect"]
	var here: Array = []
	var wants := {}
	var w := world()
	for id in monsters:
		var m: Dictionary = monsters[id]
		if int(m["room"]) == int(room["id"]):
			here.append("%s (%s, %s)" % [m["name"], _hp_state(m), "awake" if m.get("awake", false) else "asleep"])
			var want := GameData.instinct(str(m.get("key", "")), w)
			if want != "":
				wants[str(m["name"])] = want
	var stuff: Array = []
	for it in items:
		if rect.has_point(it["pos"]):
			stuff.append(it["name"])
	var exits := 0
	for p in dungeon.doors:
		if int(dungeon.doors[p]["room"]) == int(room["id"]):
			exits += 1
	var facts := {
		"room_id": room["id"], "kind": room["kind"], "depth": room["depth"],
		"size_ft": "%dx%d" % [rect.size.x * 5, rect.size.y * 5],
		"creatures": here, "items": stuff, "unexplored_exits": exits,
	}
	if w != null:
		facts["name"] = room_name(room)
	if not wants.is_empty():
		facts["creature_wants"] = wants
	if room.has("stairs"):
		facts["stairs_down"] = true
	if with_doors:
		var shown: Array = []
		var doors := _room_doors(int(room["id"]), true)
		for i in doors.size():
			var rec: Dictionary = dungeon.doors[doors[i]]
			var known: Array = []
			if rec.get("lock", false):
				known.append("locked")
			if str(rec.get("trap", "")) != "" and rec.get("trap_found", false):
				known.append("trapped (%s, found)" % GameData.trap(str(rec["trap"])).name)
			if rec.get("secret", false):
				known.append("secret (found)")
			shown.append({"door": i, "wall": _wall_name(rec["dir"]), "known": known})
		if not shown.is_empty():
			facts["doors"] = shown
		var secrets := 0
		var traps: Array = []
		for p in _room_doors(int(room["id"]), false):
			var rec: Dictionary = dungeon.doors[p]
			if rec.get("secret", false) and not rec.get("found", false):
				secrets += 1
			elif str(rec.get("trap", "")) != "" and not rec.get("trap_found", false):
				traps.append("%s on the %s door" % [GameData.trap(str(rec["trap"])).name, _wall_name(rec["dir"])])
		if secrets > 0 or not traps.is_empty():
			facts["gm_only"] = {"secret_doors": secrets, "hidden_traps": traps, "hinted": hinted.has(int(room["id"]))}
	return facts


static func _wall_name(d: Vector2i) -> String:
	match d:
		Vector2i.UP:
			return "north"
		Vector2i.DOWN:
			return "south"
		Vector2i.LEFT:
			return "west"
	return "east"


func _describe_room(room: Dictionary) -> String:
	return "A new area is revealed: " + JSON.stringify(_room_facts(room))


func _hp_state(m: Dictionary) -> String:
	var frac := float(m["hp"]) / float(maxi(1, int(m["max_hp"])))
	return "unhurt" if frac >= 1.0 else ("wounded" if frac > 0.5 else "badly wounded")


func _actor_name(id: String) -> String:
	if players.has(id):
		return players[id]["name"]
	if monsters.has(id):
		return monsters[id]["name"]
	return id


func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func _parse_dir(v) -> Vector2i:
	if typeof(v) != TYPE_VECTOR2I:
		return Vector2i.ZERO
	var d: Vector2i = v
	return d if absi(d.x) + absi(d.y) == 1 else Vector2i.ZERO


func _random_free_tile(room: Dictionary, rng: RandomNumberGenerator) -> Vector2i:
	var cells := dungeon.room_floor_tiles(room)
	var entry: Vector2i = room["entry"]
	for _try in 30:
		var p: Vector2i = cells[rng.randi() % cells.size()]
		if _manhattan(p, entry) > 1 and monster_at(p).is_empty() and player_at(p).is_empty():
			return p
	return NO_TILE


func _free_tile_near(center: Vector2i) -> Vector2i:
	for r in range(0, 6):
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				var p := center + Vector2i(x, y)
				if dungeon and dungeon.get_tile(p) == DungeonGenerator.Tile.FLOOR and player_at(p).is_empty():
					return p
	return center
