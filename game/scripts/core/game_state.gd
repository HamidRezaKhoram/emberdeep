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
## species and background they had. [{name, owner, choice}].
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
		party.append({"name": str(h["name"]), "owner": owner, "choice": Character.choice(
			{"class": h.get("class_id", ""), "species": h.get("species", ""), "background": h.get("background", "")})})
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
	hero.merge({
		"id": id, "name": hero_name.strip_edges().left(24), "owner": owner_peer,
		"pos": Vector2i.ZERO, "moves_left": int(hero["speed"]), "has_action": true,
		"inventory": inventory, "color": player_order.size(),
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
		"rest":
			_intent_rest(hero)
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
			room_info = _room_facts(dungeon.rooms[rid])
		else:
			room_info = {"location": "a narrow corridor"}
	var recent: Array = []
	for e in log_entries.slice(maxi(0, log_entries.size() - 8)):
		recent.append("[%s] %s" % [e["kind"], e["text"]])
	var out := {
		"mode": mode, "round": round_num, "acting_hero": actor_id, "party": party,
		"location": room_info, "allowed_monsters": GameData.monsters.keys(), "allowed_skills": GameData.skills.keys(), "recent_log": recent,
	}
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
	if setting_id != "":   # left out for the classic dungeon: older peers and hashes stay as they were
		s["setting"] = setting_id
		s["secrets_known"] = secrets_known.duplicate()
	if include_map:
		s["map"] = dungeon.to_dict()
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
		dungeon = DungeonGenerator.new(world_seed)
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
	}


const _SAVE_KEYS := ["seed", "opened_doors", "map_hash", "players", "player_order", "monsters", "items", "mode",
	"initiative", "turn_index", "round", "game_over", "log", "next_id", "gm_spawned", "gm_actions", "init_order", "dice_state"]


## Restores a game from to_save() output. Returns "" or what is wrong (then nothing
## is changed). Heroes all become owned by `owner_peer` (saves are loaded locally).
func load_save(d: Dictionary, owner_peer: int = 1) -> String:
	for k in _SAVE_KEYS:
		if not d.has(k):
			return "save is missing '%s'" % k
	var gen := DungeonGenerator.new(int(d["seed"]))
	gen.create_start_room()
	for p in d["opened_doors"]:
		gen.open_door(p)
	if gen.map_hash() != str(d["map_hash"]):
		return "the map rebuilt from this save doesn't match (the dungeon rules changed since it was made)"
	world_seed = int(d["seed"])
	dungeon = gen
	map_version += 1
	players = d["players"].duplicate(true)
	for id in players:
		players[id]["owner"] = owner_peer
		# Replays that start from an old save don't pass through SaveGame._migrate().
		Character.upgrade_hero(players[id])
	player_order = d["player_order"].duplicate()
	monsters = d["monsters"].duplicate(true)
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
		if mode == "combat" and not hero["has_action"]:
			add_log("system", "%s has already attacked this turn (Space ends the turn)." % hero["name"])
			return
		_hero_attacks(hero, monsters[mid])
		if monsters.has(mid):
			_wake(mid, "is attacked")   # a sleeping creature you hit wakes up
		if mode == "combat":
			hero["has_action"] = false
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
	if dungeon.get_tile(target) == DungeonGenerator.Tile.DOOR_UNEXPLORED:
		var room := dungeon.open_door(target)
		map_version += 1
		if room.is_empty():
			add_log("system", "Rubble blocks this doorway.")
			_emit("door_blocked", {"actor": hero["id"], "pos": target})
			return
		_populate_room(room)
		add_log("system", "%s opens a door: %s." % [hero["name"], room_name(room)])
		_emit("door_open", {"actor": hero["id"], "pos": target, "room": room["id"], "kind": room["kind"], "name": room_name(room)})
		gm_event.emit({"kind": "room_revealed", "text": _describe_room(room), "actor": hero["id"], "chain": 0})
	if not dungeon.is_walkable(target) or not player_at(target).is_empty():
		return
	var from: Vector2i = hero["pos"]
	hero["pos"] = target
	_emit("moved", {"actor": hero["id"], "from": from, "to": target})
	_pick_up_items(hero)
	if mode == "combat":
		hero["moves_left"] = int(hero["moves_left"]) - 1
	_update_awareness()
	if mode == "combat" and current_actor() == hero["id"]:
		_maybe_auto_end(hero)


## {type: "use_item", actor, item?: inventory index | consumable id | item name, target?: hero id}
## Drink a consumable, or give it to an adjacent hero (a dying one is revived).
## Without `item`, the first consumable in the inventory. In combat it is only on the
## actor's turn and uses their action (SRD: a Bonus Action; there are none yet);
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
		if not hero["has_action"]:
			add_log("system", "%s has already used their action this turn." % hero["name"])
			return
		hero["has_action"] = false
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
		if _hit_dice_to_spend(players[hid]) > 0:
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


## A hero's melee attack. Origin and class features (SRD 5.2.1) that apply:
## Halfling Luck rerolls a natural 1; Savage Attacker rolls the weapon's damage twice
## and keeps the higher; Sneak Attack adds its dice when another conscious hero
## stands within 5 feet (next to, diagonals too) of the target. A hero attacks at
## most once per turn, so "once per turn" holds for both.
func _hero_attacks(hero: Dictionary, m: Dictionary) -> void:
	var r := Rules.attack_roll(dice, int(hero["attack_bonus"]), int(m["ac"]), 0, Character.is_lucky(hero))
	var dmg := 0
	var sneak := 0
	var luck_text := " after a lucky reroll" if r["rerolled"] else ""
	if r["hit"]:
		dmg = Rules.damage(dice, str(hero["damage"]), r["crit"])
		if Character.rerolls_damage(hero):
			dmg = maxi(dmg, Rules.damage(dice, str(hero["damage"]), r["crit"]))
		var sneak_dice := Character.sneak_attack_dice(hero)
		if sneak_dice != "" and _ally_next_to(m["pos"], str(hero["id"])):
			sneak = Rules.damage(dice, sneak_dice, r["crit"])
			dmg += sneak
		m["hp"] = int(m["hp"]) - dmg
		add_log("combat", "%s %s the %s with a %s: %d damage%s (rolled %d%s, total %d vs AC %d)." % [
			hero["name"], "CRITS" if r["crit"] else "hits", m["name"], hero["weapon"], dmg,
			" including %d from a Sneak Attack" % sneak if sneak > 0 else "", r["natural"], luck_text, r["total"], m["ac"]])
	else:
		add_log("combat", "%s misses the %s (rolled %d%s, total %d vs AC %d)." % [hero["name"], m["name"], r["natural"], luck_text, r["total"], m["ac"]])
	_emit("attack", {"attacker": hero["id"], "target": m["id"], "hit": r["hit"], "crit": r["crit"], "damage": dmg, "natural": r["natural"], "sneak_attack": sneak, "lucky": r["rerolled"]})
	if int(m["hp"]) <= 0:
		add_log("combat", "The %s falls." % m["name"])
		_emit("monster_die", {"actor": m["id"], "key": m["key"], "name": m["name"], "pos": m["pos"]})
		_remove_monster(str(m["id"]))
		_check_combat_over()


func _monster_attacks(m: Dictionary, hero: Dictionary) -> void:
	var r := Rules.attack_roll(dice, int(m["attack_bonus"]), int(hero["ac"]))
	var dmg := 0
	if r["hit"]:
		dmg = Rules.damage(dice, str(m["damage"]), r["crit"])
	_emit("attack", {"attacker": m["id"], "attacker_key": m["key"], "target": hero["id"], "hit": r["hit"], "crit": r["crit"], "damage": dmg, "natural": r["natural"]})
	if r["hit"]:
		hero["hp"] = maxi(0, int(hero["hp"]) - dmg)
		add_log("combat", "The %s hits %s for %d damage (rolled %d)." % [m["name"], hero["name"], dmg, r["natural"]])
		if int(hero["hp"]) == 0:
			_emit("hero_down", {"actor": hero["id"]})
			hero["death_successes"] = 0
			hero["death_failures"] = 0
			hero["stable"] = false
			add_log("combat", "%s drops, unconscious and dying!" % hero["name"])
	else:
		add_log("combat", "The %s misses %s (rolled %d)." % [m["name"], hero["name"], r["natural"]])


## Initiative: d20 + Dexterity modifier. Ties go to the higher Dexterity score,
## then to whoever was listed first (heroes in party order, then monsters by id).
func _start_combat() -> void:
	mode = "combat"
	round_num = 1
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
		_init_order[id] = [dice.roll_die(20) + Character.initiative_bonus(h), int(h["abilities"]["dex"])]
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
		if _check_combat_over() or game_over:
			return
		turn_index += 1
		if turn_index >= initiative.size():
			turn_index = 0
			round_num += 1
		var id := str(initiative[turn_index])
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
			_emit("turn_start", {"actor": id, "round": round_num})
			add_log("system", "Round %d: %s's turn (move %d, attack by walking into a foe, Space to end)." % [round_num, hero["name"], hero["moves_left"]])
			return
		if monsters.has(id):
			_monster_turn(monsters[id])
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
		_advance_turn()


func _maybe_auto_end(hero: Dictionary) -> void:
	if int(hero["moves_left"]) <= 0 and not hero["has_action"]:
		_advance_turn()


## A creature's turn: find a route to the nearest conscious hero (bounded A*),
## walk up to its speed along it, attack if adjacent. A creature that has had no
## route for LOSE_TRACK_TURNS turns in a row gives up and goes back to sleep.
func _monster_turn(m: Dictionary) -> void:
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
		move_monster(str(m["id"]), next)
		i += 1
		steps -= 1
	if _manhattan(m["pos"], target["pos"]) == 1:
		_monster_attacks(m, target)
	if living_players().is_empty():
		game_over = true
		add_log("system", "The party has fallen. Press R to start a new delve.")
		_emit("party_fallen", {})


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


# --- room contents ---------------------------------------------------------------

## The engine, not the GM, rolls what a new room holds, so balance stays in code.
## The GM gets these facts and narrates them (and may add a little, within budget).
func _populate_room(room: Dictionary) -> void:
	var rng := dungeon.rng_for("contents:%d" % room["id"])
	var b := GameData.balance
	var group := roll_monster_group(rng, int(room["depth"]), party_levels())
	for i in group.get("count", 0):
		_spawn_monster(group["key"], room, rng, false)   # asleep until a hero sees it
	if rng.randf() < b.item_chance:
		var r := rng.randi()   # one draw, as without a setting, so the map and the dice don't change
		_place_item(_room_item(r), room, rng)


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
## at the depth band's difficulty, summed, times the band's share; a breather room
## spends breather_share of that. Data: balance.json encounters (docs/DATA.md).
func encounter_budget(depth: int, levels: Array, breather: bool = false) -> float:
	var b := GameData.balance
	var band := b.band_for(depth)
	var total := 0
	for lv in levels:
		total += b.xp_budget_per_character(int(lv), str(band["difficulty"]))
	var budget := float(total) * float(band["share"])
	return budget * b.breather_share if breather else budget


## What monsters a new room at `depth` holds for a party of `levels`: {key, count, xp,
## budget, difficulty, breather}, or {} for none. One kind per room, picked evenly among
## the creatures within the depth's CR cap that the XP budget can buy; then as many of
## it as the budget buys (SRD: spend as much as you can without going over), at least
## one, at most max_per_character per hero and max_group in all. If the budget buys
## none, one of the cheapest creatures within the cap. Three RNG draws when a group
## comes (chance, breather, kind), one when the room stays empty.
func roll_monster_group(rng: RandomNumberGenerator, depth: int, levels: Array) -> Dictionary:
	var b := GameData.balance
	if rng.randf() >= b.monster_chance:
		return {}
	var breather := rng.randf() < b.breather_chance
	var budget := encounter_budget(depth, levels, breather)
	var max_cr := b.max_cr_base + b.max_cr_per_depth * depth
	var allowed: Array = GameData.monsters.keys().filter(func(k): return GameData.monsters[k].cr <= max_cr + 0.0001)
	if allowed.is_empty() or levels.is_empty():
		return {}
	var options: Array = allowed.filter(func(k): return GameData.monsters[k].xp <= budget + 0.0001)
	if options.is_empty():
		var cheapest: int = allowed.map(func(k): return GameData.monsters[k].xp).min()
		options = allowed.filter(func(k): return GameData.monsters[k].xp == cheapest)
	var key: String = options[rng.randi() % options.size()]
	var xp: int = GameData.monsters[key].xp
	var most := clampi(b.max_per_character * levels.size(), 1, b.max_group)
	var count := most if xp <= 0 else clampi(int(floor(budget / xp + 0.0001)), 1, most)
	return {"key": key, "count": count, "xp": xp * count, "budget": budget,
		"difficulty": str(b.band_for(depth)["difficulty"]), "breather": breather}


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
		"speed": spec.speed, "dex": spec.dex, "awake": false, "room": room["id"], "lost_turns": 0,
	}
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


# --- helpers ---------------------------------------------------------------------

func _room_facts(room: Dictionary) -> Dictionary:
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
	return facts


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
