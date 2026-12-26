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
## A creature's turn begins (begins: true, before its turn-start hooks) or ends (after them):
## not an event and not recorded, for tests and tools that watch turns (the intent check,
## tests/intent_harness.gd). Nothing that changes state may listen.
signal creature_turn(id: String, begins: bool)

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
## Creature traits the party has seen at work this delve (Traits.show_trait): creature key ->
## [trait ids]. The examine panel and the GM read it; saved, and in snapshots when not empty.
var traits_seen: Dictionary = {}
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
## Dev-mode switches set by debug ops (DebugOps): "god" (heroes take no damage), "free"
## (a hero's turn keeps its moves and actions). Saved and hashed only when one is on.
var dev: Dictionary = {}
## The creature whose turn is being played right now ("" otherwise). Never saved: it is
## set and cleared inside _advance_turn(), so a creature that falls to an opportunity
## attack on its own turn leaves the initiative without starting a turn inside a turn.
var _acting_monster := ""
## Heroic Inspiration the GM gave this delve, one "<level>:<room>" per award (Inspiration: the
## per-room and per-delve limits). Saved and hashed only when not empty.
var inspired_rooms: Array = []
## The fight's moments for the GM's combat_over text (Storyteller.on_event): "Ann cast Bless".
## Narration only, never saved: cleared when a fight starts.
var story_notes: Array = []
## Difficulty (0.10.0, scripts/core/difficulty.gd): this delve's {id, values}; standard unless the
## host picked another. Saved, in snapshots and the hash only when not standard.
var difficulty: Dictionary = {}
## The host's pick for the next new_game() (an id or {id: "custom", values}); used once, then
## back to "standard" (so tests and other callers never inherit it). A new delve for the same
## party keeps the delve's own.
var difficulty_choice: Variant = "standard"
## Talk instead of fight (scripts/core/parley.gd): groups urged in vain ("<level>:<room>:<kind>" ->
## "failed" | "refused"), Unwilling for the rest of the delve. Saved; in the hash when not empty.
var parley: Dictionary = {}
## The GM's mercy used this delve (Difficulty.mercy_left). Saved; in the hash when above 0.
var mercy_used: int = 0

## The delve's shape (0.10.0 T1, scripts/core/run.gd): the run length ("" for a game with no
## goal: every save and replay from before 0.10.0, and a new_game() with no run_options), and
## the lair's progress ({} until it is built: {boss, felled, won, spoke, room}).
var run_length := ""
var run_state: Dictionary = {}
## What the next new_game() takes (set by the menu, the lobby, the command line and the bots;
## new_game() uses it once and clears it): {run_length?: "short" | "standard" | "long",
## legend?: the chronicle's line of those who went before}. Not state: recorded in the start.
var run_options: Dictionary = {}
## The run's numbers, counted from the events (scripts/core/run_stats.gd); saved, never hashed.
var run_stats := RunStats.new()


func _ready() -> void:
	GameData.ensure_loaded()


# --- setup -----------------------------------------------------------------

## choices: one {class, species, background} per hero (Character.choice()); missing
## or unknown entries get the default class and its suggestions.
## setting: a setting id, "random" (picked from the seed) or "" for the classic dungeon.
func new_game(seed_value: int, hero_names: Array, owner_peer: int = 1, choices: Array = [], setting: String = "") -> void:
	world_seed = seed_value if seed_value != 0 else randi_range(1, 2000000000)
	dice = Dice.new(world_seed)
	var opts := run_options
	run_options = {}   # once: a later new_game() without options is a game with no goal
	run_length = Run.length_from(opts)
	run_state = {}
	dungeon = Run.generator(run_length, world_seed, 0)
	GameData.ensure_loaded()
	setting_id = resolve_setting(setting, dungeon)
	dungeon.world_id = setting_id   # 0.12.0 T1: the world picks the level's biome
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
	traits_seen = {}
	inspired_rooms = []
	story_notes = []
	_new_game_difficulty()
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
	dev = {}
	var rec_start := {"kind": "new", "seed": world_seed, "heroes": names, "choices": picks, "owner": owner_peer, "setting": setting_id}
	if not Difficulty.saved(difficulty).is_empty():
		rec_start["difficulty"] = Difficulty.saved(difficulty)   # left out at standard: recordings read as before
	_start_recording(rec_start)
	_start_run(opts)
	var start := dungeon.create_start_room()
	map_version += 1
	_record_paused = true   # these joins are part of "new", not separate inputs
	for i in names.size():
		add_player(names[i], owner_peer, picks[i])
	_record_paused = false
	var where := "" if world() == null else " in %s" % world().name
	add_log("system", "A new delve begins%s (seed %d). Arrow keys or WASD to move, Enter to speak to the GM." % [where, world_seed])
	if Difficulty.start_line(difficulty) != "":
		add_log("system", Difficulty.start_line(difficulty))
	Loot.tell_party(self)   # 0.11.0 T4: what was rolled for each hero, after the delve's first line
	if not player_order.is_empty():
		gm_event.emit({"kind": "room_revealed", "text": _describe_room(start), "actor": player_order[0], "chain": 0})
	changed.emit()


## The run's part of a new game (0.10.0 T1): the run length and the chronicle's line go into the
## recording's start (a replay gives them back through Run.options_from_start()), the line into
## the world memory, clamped and validated (Run.add_legend()).
func _start_run(opts: Dictionary) -> void:
	if run_length != "":
		recording["start"]["run_length"] = run_length
	var legend := Run.add_legend(self, opts.get("legend", "")) if opts.has("legend") else ""
	if legend != "":
		recording["start"]["legend"] = legend


## A new delve for the same party: the host's own heroes (owner 1) start it, then
## everyone else rejoins as a fresh hero with the same name and owner. Each rejoin is
## a recorded "join" input after the "new" start, so replays reproduce the restart.
## party: [{name, owner, choice}] in order, as party_for_restart() makes it.
## difficulty_pick: null keeps this delve's difficulty (a new delve for the same party); the
## lobby passes the host's pick (an id or {id: "custom", values}).
func new_game_with_party(seed_value: int, party: Array, setting: String = "", difficulty_pick: Variant = null) -> void:
	var host_names: Array = []
	var host_choices: Array = []
	for p in party:
		if int(p.get("owner", 1)) == 1:
			host_names.append(str(p.get("name", "")))
			host_choices.append(p.get("choice", {}))
	if difficulty_pick != null:
		difficulty_choice = difficulty_pick   # the lobby's
	else:
		difficulty_choice = difficulty.duplicate(true) if not difficulty.is_empty() else "standard"   # the same difficulty again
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
			{"class": h.get("class_id", ""), "species": h.get("species", ""), "background": h.get("background", ""),
			"looks": h.get("looks", {}), "title": Run.title_for_restart(self, h), "kit_roll": h.get("kit_roll", 0)}, true))})   # 0.11.0: the creator's kit roll too
	return party


## A new level-1 hero. `choice` ({class, species, background}) is untrusted (a
## friend's hello): Character.choice() keeps only known ids.
func add_player(hero_name: String, owner_peer: int, choice: Variant = {}) -> String:
	var pick := Character.choice(choice)
	_record(["join", hero_name, owner_peer, pick])
	var id := "h%d" % _next_id
	_next_id += 1
	var inventory: Array = Difficulty.starting_items(self)   # balance.json starting_items (the difficulty's potions)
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
	hero["looks"] = Looks.clamped(pick.get("looks"), hero["name"], str(hero["species"]))   # 0.9.0: cosmetic, the paper doll's
	if str(pick.get("title", "")) != "":
		hero["title"] = str(pick["title"])   # 0.10.0 T1: cosmetic, a hero who lived through a won delve (Run.clean_title())
	hero["pos"] = _free_tile_near(dungeon.rooms[0]["center"] if dungeon and not dungeon.rooms.is_empty() else Vector2i.ZERO)
	_outfit_new_hero(hero)   # 0.11.0 T2: stacks, gold_cp, the kit in hand (Inventory.outfit)
	players[id] = hero
	player_order.append(id)
	_emit("spawned", {"actor": id, "pos": hero["pos"]})
	if mode == "combat":
		_join_initiative(id)
	add_log("system", "%s the %s joins the party." % [hero["name"], Character.title(hero)])
	Loot.on_joined(self, id, pick)   # 0.11.0 T4: a trinket and a piece of gear, rolled for this hero
	changed.emit()
	return id


## 0.11.0 T2: a new hero's pack as stacks (the starting items' names: Inventory.legacy_stack) with
## its class kit in hand (Inventory.outfit()): its numbers stay Character.build()'s.
func _outfit_new_hero(hero: Dictionary) -> void:
	var inv: Array = hero["inventory"]
	hero["inventory"] = []
	for item_name in inv:
		var st := Inventory.legacy_stack(str(item_name), setting_id)
		Inventory.add(hero, str(st["key"]), 1, {"name": st["name"]} if st.has("name") else {})
	Inventory.outfit(hero)


## Why the host refuses a friend's hello for its hero, or "" (0.9.0): `raw_choice` is the
## hello's hero ({class, species, background, ...} and looks). Unknown class, species and
## background ids fall back (Character.choice()), but the looks must name a known id for
## every part (Looks.problem()): a client that sends anything else is not this game.
static func join_problem(raw_choice: Variant) -> String:
	if typeof(raw_choice) != TYPE_DICTIONARY:
		return "Your hello carries no hero. Install the same version as the host."
	var why := SpeciesTraits.choice_problem(raw_choice)   # 0.10.0: an ancestry or legacy the hero's species doesn't offer
	return why if why != "" else Looks.problem(raw_choice.get("looks"))


## 0.10.0 T2 (seats, docs/NETWORKING.md "Reconnect"): who holds hero `hero_id` now and whether
## their player is away. owner_peer: the peer whose hero it is (0: nobody's yet, a saved hero
## no friend has claimed); away: its player is gone, its seat kept (their turns pass, or the
## host's bot plays them: while away only peer 1 may act for it). A recorded input, like a join.
func seat(hero_id: String, owner_peer: int, away: bool) -> void:
	_record(["seat", hero_id, owner_peer, away])
	if not players.has(hero_id):
		return
	var h: Dictionary = players[hero_id]
	var was_away: bool = h.get("away", false)
	h["owner"] = owner_peer
	if away:
		h["away"] = true
		if not was_away:
			add_log("system", "%s is away; their seat is kept for them." % h["name"])
	else:
		h.erase("away")
		if was_away:
			add_log("system", "%s is back." % h["name"])
	changed.emit()


func remove_players_of(owner_peer: int) -> void:
	_record(["leave", owner_peer])
	for id in player_order.duplicate():
		if int(players[id]["owner"]) == owner_peer:
			add_log("system", "%s leaves the party." % players[id]["name"])
			players.erase(id)
			player_order.erase(id)
			Conditions.source_gone(self, id)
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
	if (sender != 1) if hero.get("away", false) else (int(hero["owner"]) != sender):
		return   # only the owner; a hero whose player is away (0.10.0 T2: seat()) only the host, to pass or play its turn
	var kind := str(intent.get("type", ""))
	if Spectate.host_refuses(hero, kind):
		return   # 0.10.0 T3: a hero at 0 HP sends no rules intents (scripts/core/spectate.gd)
	if game_over and kind != "say" and not (kind == "debug" and DebugOps.allowed_when_over(intent)):
		return
	if not dev.is_empty() and dev.has("free") and mode == "combat" and current_actor() == actor_id:
		DebugOps.refill(hero)   # dev mode: free actions and moves
	match kind:
		"move":
			var d := _parse_dir(intent.get("dir"))
			if d != Vector2i.ZERO:
				_intent_move(hero, d)
		"end_turn":
			if mode == "combat" and current_actor() == actor_id:
				_advance_turn()
		"use_item", "equip", "unequip", "attune", "give", "drop", "pick_up", "throw":
			Inventory.intent(self, hero, kind, intent)   # the items engine (0.11.0 T2): scripts/core/inventory.gd, item_effects.gd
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
		"help", "shove", "turn_undead", "preserve_life", "escape":
			Traits.intent(self, hero, intent)   # creature traits and class features (0.8.0 T3): scripts/core/traits.gd
		"rest":
			_intent_rest(hero)
		"cast", "long_rest", "prepare", "end_concentration", "break_free", "spell_options":
			Spellcasting.intent(self, hero, kind, intent)   # spells, long rests (scripts/core/spellcasting.gd)
		"parley":
			Parley.intent(self, hero, intent)   # talk instead of fight (0.10.0): scripts/core/parley.gd
		"buy", "sell":
			Shop.intent(self, hero, kind, intent)   # the peddler (0.11.0 T3): scripts/core/shop.gd
		"arm_inspiration":
			var on = intent.get("on", true)
			Inspiration.arm(self, hero, on is bool and on)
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
	var in_biome := BiomeWords.room_name(w, str(room.get("region", "")), str(room["kind"]))   # 0.12.0 T2: the biome's name for it (T1's region)
	if in_biome != "":
		return in_biome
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


## The monster standing on p, or "". O(1) through the tile index. While the intent preview
## pictures the creatures before it in the round on the squares they would walk to
## (IntentPreview.all: `_what_if`, creature id -> square, empty in play), it answers for that
## picture.
func monster_at(p: Vector2i) -> String:
	if _what_if.is_empty():
		return str(_monster_at_tile.get(p, ""))
	if _what_if_tiles.has(p):
		return str(_what_if_tiles[p])
	var id := str(_monster_at_tile.get(p, ""))
	return "" if _what_if.has(id) else id


## The intent preview's picture (IntentPreview.all): set and cleared within one preview,
## never saved, sent or hashed; nothing but monster_at() reads it.
var _what_if: Dictionary = {}
var _what_if_tiles: Dictionary = {}


func set_what_if(moved: Dictionary) -> void:
	_what_if = moved
	_what_if_tiles = {}
	for id in moved:
		_what_if_tiles[moved[id]] = id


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
	for st in Inventory.stacks(hero):
		if str(Inventory.magic(str(st["key"])).get("use", {}).get("kind", "")) == "heal":
			n += int(st.get("n", 1))   # 0.11.0 T2: the potions of healing in all four strengths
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
		_gm_closing(narration.left(1500), event)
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


## 0.10.0 T1: the GM's answer to the delve_over turn is the delve's closing paragraph: the
## `delve_closing` event carries it to the end screen on every peer (recorded with the reply).
func _gm_closing(narration: String, event: Dictionary) -> void:
	if str(event.get("kind", "")) == "delve_over" and game_over:
		_emit("delve_closing", {"text": narration, "won": bool(event.get("won", run_state.get("won", false)))})


## The delve's goal for the GM's STATE (0.10.0: T1's run state for T4's GameMaster.add_run_state()):
## {levels, level, lair, creature, found, here, felled}, {} in a delve with no goal.
func goal_for_gm() -> Dictionary:
	return Run.goal_for_gm(self)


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
		if h.has("looks"):   # 0.9.0: one plain line so narration can mention it
			party[-1]["looks"] = Looks.describe(h["looks"], sp.name if sp else "")
		if world() != null and sp != null and world().folk.has(sp.id):
			party[-1]["folk"] = world().folk[sp.id]   # how this world sees the hero's people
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
	_difficulty_state(out, actor_id)
	return out


## 0.11.0 T5: the GM hears of the peddler met and of a notable find (GMItems: peddler_event,
## found_event; a mundane pickup, a purchase or the GM's own gift raises nothing).
func _gm_item_event(type: String, data: Dictionary) -> void:
	if type == "item_gained" and str(data.get("from", "")) == "floor":
		return   # a pickup: T2 sends item_picked_up with it, which is the one the GM hears (once)
	var ev := GMItems.peddler_event(self, data) if type == "peddler_met" else GMItems.found_event(self, data)
	if not ev.is_empty():
		gm_event.emit(ev)


## The peddler for the GM's STATE (0.11.0 integration, T3's Shop for T5's GameMaster.add_item_state):
## {name, line?, level, here: true, where ("landing" | "stairs")} while a hero of the party stands
## in the peddler's room; {} otherwise (so STATE never gives away an unfound stairs room).
func peddler_for_gm() -> Dictionary:
	if dungeon == null:
		return {}
	var rooms: Array = Shop.peddler_rooms(self)
	if rooms.is_empty():
		return {}
	var p := Shop.peddler(self)
	for id in living_players():
		var r := Shop.room_of(self, players[id])
		if r >= 0:
			var out := {"name": str(p.get("name", "a peddler")), "level": int(dungeon_level) + 1, "here": true,
				"where": "landing" if r == 0 and int(dungeon_level) > 0 else "stairs"}
			if str(p.get("line", "")) != "":
				out["line"] = str(p["line"]).left(160)
			return out
	return {}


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
	if not traits_seen.is_empty():   # left out until a trait is seen: older hashes stay as they were
		s["traits_seen"] = traits_seen
	_snapshot_run(s)
	_snapshot_difficulty(s)   # 0.10.0: difficulty and parley, left out at standard / until used
	if include_map:
		s["map"] = dungeon.to_dict(true)   # without what the party hasn't found
	if events_after >= 0:
		s["events"] = recent_events.filter(func(e): return int(e["seq"]) > events_after)
	return s


## The run's part of a snapshot (0.10.0 T1), left out of a game with no goal so older hashes stay
## as they were: the run length and the lair's progress; and the threat clock for the omens line
## when it has moved (state_hash() writes its own [threat, portent_pending] over it, as before).
func _snapshot_run(s: Dictionary) -> void:
	if run_length != "":
		s["run"] = {"length": run_length, "state": run_state}
	if threat > 0:
		s["threat"] = threat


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
	traits_seen = s.get("traits_seen", {})
	var run = s.get("run", {})
	run_length = str(run.get("length", "")) if typeof(run) == TYPE_DICTIONARY else ""
	run_state = run.get("state", {}) if typeof(run) == TYPE_DICTIONARY and typeof(run.get("state")) == TYPE_DICTIONARY else {}
	threat = int(s.get("threat", 0)) if typeof(s.get("threat")) in [TYPE_INT, TYPE_FLOAT] else 0
	_apply_snapshot_difficulty(s)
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
		dungeon.world_id = setting_id   # 0.12.0 T1 (the rooms carry their region already)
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

## {type: "debug", op, ...}: the ops and what each does are in DebugOps (scripts/core/debug_ops.gd).
func _intent_debug(hero: Dictionary, intent: Dictionary) -> void:
	_debug_ops += 1
	DebugOps.run(hero, intent)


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
	if not dev.is_empty():   # likewise for the dev mode's switches
		snap["dev"] = dev
	if not inspired_rooms.is_empty():   # likewise for the GM's Heroic Inspiration
		snap["inspired_rooms"] = inspired_rooms
	if mercy_used > 0:   # likewise for the GM's mercy (difficulty and parley are in the snapshot)
		snap["mercy_used"] = mercy_used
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
	var out := {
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
		"traits_seen": traits_seen.duplicate(true),
	}
	if not dev.is_empty():
		out["dev"] = dev.duplicate()   # the dev mode's switches (debug builds), only when one is on
	if not inspired_rooms.is_empty():
		out["inspired_rooms"] = inspired_rooms.duplicate()   # the GM's Heroic Inspiration (0.8.0), only when given
	out["run_length"] = run_length   # 0.10.0 T1 (format 14): "" for a delve with no goal
	out["run_state"] = run_state.duplicate(true)
	out["run_stats"] = run_stats.to_dict()
	_save_difficulty(out)   # 0.10.0: difficulty, parley, mercy (only when not standard / used)
	return out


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
	var saved_length := str(d.get("run_length", "")) if typeof(d.get("run_length")) == TYPE_STRING else ""
	if saved_length != "" and not saved_length in Run.LENGTH_IDS:
		saved_length = Run.clamp_length(saved_length)
	var gen := Run.generator(saved_length, int(d["seed"]), lvl)
	gen.legacy_openings = int(d.get("legacy_openings", d["opened_doors"].size() if not d.has("level") else -1))
	gen.world_id = str(d.get("setting", "")) if GameData.setting(str(d.get("setting", ""))) != null else ""   # 0.12.0 T1: the level's biome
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
				elif k != "secret" and gen.doors[p].has(k):
					rec[k] = "" if k == "trap" else false   # 0.12.0: the saved record wins in full (a v2 save's doors under v3's odds)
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
	traits_seen = d["traits_seen"].duplicate(true) if typeof(d.get("traits_seen")) == TYPE_DICTIONARY else {}   # saves before format 10 have none
	inspired_rooms = d["inspired_rooms"].map(func(k): return str(k)) if typeof(d.get("inspired_rooms")) == TYPE_ARRAY else []
	story_notes = []
	_load_difficulty(d)
	map_version += 1
	players = d["players"].duplicate(true)
	for id in players:
		players[id]["owner"] = owner_peer
		players[id].erase("away")   # 0.10.0 T2: seats are given out again after a load (Net.start_resumed())
		# Replays that start from an old save don't pass through SaveGame._migrate().
		Character.upgrade_hero(players[id])
		Inventory.upgrade_hero(players[id], str(d.get("setting", "")))   # 0.11.0 T2: format 14 and older: names as stacks, gold, the kit in hand
	player_order = d["player_order"].duplicate()
	monsters = d["monsters"].duplicate(true)
	for id in monsters:
		upgrade_monster(monsters[id])
	items = d["items"].duplicate(true)
	Inventory.upgrade_floor(items, str(d.get("setting", "")))   # 0.11.0 T2: old floor items get their key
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
	dev = d["dev"].duplicate() if typeof(d.get("dev")) == TYPE_DICTIONARY else {}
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
	run_length = saved_length   # saves before format 14 have none: no goal
	run_state = d["run_state"].duplicate(true) if typeof(d.get("run_state")) == TYPE_DICTIONARY else {}
	run_stats.from_dict(d.get("run_stats"))   # after the reset: what this delve had counted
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
	run_stats.feed(data)   # 0.10.0 T1: the end screen's numbers, from the events alone
	game_event.emit(data)
	_remember_event(type, data)
	Storyteller.on_event(self, type, data)   # the world's line for a condition, a spell, a trait (data/rules/storyteller.json)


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
		"hero_down":
			_offer_mercy(str(data.get("actor", "")))
		"delve_over":   # 0.10.0: the run track's end of a delve; the GM tells its closing paragraph
			gm_event.emit(GameMaster.delve_over_event(self, data))
		"peddler_met", "item_gained", "item_picked_up":   # 0.11.0 T5: the peddler (T3) and treasure found (T2)
			_gm_item_event(type, data)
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
		Resolve.hero_melee(self, hero, monsters[mid])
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
	if Conditions.has(hero, "grappled") and dungeon.is_walkable(target) and player_at(target).is_empty():
		Traits.escape(self, hero)   # Speed 0: walking away means struggling free (the action)
		if mode == "combat":
			_maybe_auto_end(hero)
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
	if not Conditions.before_move(self, hero, target):
		return   # Speed 0, Prone without the movement to stand, or a step towards its fear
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


## {type: "use_item", ...}: the items engine's (ItemEffects.use(): 0.11.0 T2). Kept for callers of 0.10.0.
func _intent_use_item(hero: Dictionary, intent: Dictionary) -> void:
	Inventory.intent(self, hero, "use_item", intent)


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
		if _hit_dice_to_spend(players[hid]) > 0 or int(players[hid].get("second_wind", 0)) < Character.second_wind_max(players[hid]) or _feature_uses_spent(players[hid]) \
				or Spellcasting.short_rest_useful(players[hid]) or Inventory.rest_useful(players[hid]):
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
		if Hooks.any("short_rest"):
			Hooks.run("short_rest", self, {"hero": h, "told": told})
		var n := _hit_dice_to_spend(h)
		if n == 0:
			continue
		var con := Rules.ability_modifier(int(h["abilities"]["con"]))
		var die := int(h["hit_die"])
		var rolls: Array = []
		var rolled := 0
		for i in n:
			var r := dice.roll_die(die)
			rolls.append(r)
			rolled += maxi(1, r + con)   # SRD: each die gives at least 1 HP
		h["hit_dice"] = int(h["hit_dice"]) - n
		var gained := Resolve.heal(self, h, rolled, str(hero["id"]), "Hit Point Dice", "hit_dice",
			{"dice": n, "rolls": rolls, "con": con, "hit_dice": int(h["hit_dice"])})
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


## A hero's melee attack (walking into a foe, or an opportunity attack): Resolve.hero_melee().
func _hero_attacks(hero: Dictionary, m: Dictionary, opportunity: bool = false) -> void:
	Resolve.hero_melee(self, hero, m, opportunity)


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
		Run.after_fall(self, m)   # 0.10.0 T1: the dread creature's fall may win the delve


## A creature's melee attack on a hero: Resolve.monster_melee().
func _monster_attacks(m: Dictionary, hero: Dictionary, opportunity: bool = false) -> void:
	Resolve.monster_melee(self, m, hero, opportunity)


## Damage to a hero (already adjusted for its type); at 0 HP they drop, dying: Resolve.take_damage().
func _hero_takes(hero: Dictionary, dmg: int) -> void:
	Resolve.take_damage(self, hero, dmg)


## No hero is conscious: the game is over.
func _check_party_fallen() -> void:
	if not game_over and not player_order.is_empty() and living_players().is_empty():
		game_over = true
		add_log("system", "The party has fallen. Press R to start a new delve.")
		_emit("party_fallen", {})
		Run.delve_over(self, false)   # 0.10.0 T1: a run with a goal ends with its numbers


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
		if mid != "" and _awake_ids.has(mid) and not Conditions.has(monsters[mid], "incapacitated") and not Conditions.flag(monsters[mid], "cant_see"):
			return mid
	return ""


## Can `hero` shoot or cast at creature `mid` now, and how? {ok, why (when not ok),
## mode (-1: Disadvantage, 1: Advantage), reasons: [why Disadvantage], advantage: [why
## Advantage] (from the "d20" hook; Steady Aim is left out), squares, option (Character.ranged_option)}.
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
		# the situation's sources and the "d20" hook's, without Steady Aim (Odds adds it)
		var test := Resolve.attack_test(self, hero, m, "ranged" if str(opt["kind"]) == "weapon" else "spell",
			{"from": at, "disadvantage": Resolve.range_reasons(self, hero, m, opt, at), "preview": true, "ignore_steady_aim": true})
		out["reasons"] = test["disadvantage"]
		out["advantage"] = test["advantage"]
		out["mode"] = int(test["mode"])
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
		Resolve.hero_save_spell(self, hero, m, opt)
	else:
		Resolve.hero_ranged(self, hero, m, opt)
	if monsters.has(mid):
		_wake(mid, "is attacked")
	_update_awareness()
	if mode == "combat":
		_maybe_auto_end(hero)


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
	_emit("second_wind", {"actor": hero["id"], "uses": int(hero["second_wind"]), "of": most})
	var gained := Resolve.heal(self, hero, rolled, str(hero["id"]), "Second Wind", "second_wind")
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
	var rush := not bonus and SpeciesTraits.can_rush(hero, intent)   # an Orc's Adrenaline Rush (0.9.0)
	bonus = bonus or rush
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
		if not m.get("has_reaction", true) or _manhattan(m["pos"], hero["pos"]) != 1 or _manhattan(m["pos"], to) <= 1 \
				or not Conditions.can_react(m) or not Conditions.sees(m, hero):
			continue
		m["has_reaction"] = false
		_emit("opportunity_attack", {"attacker": mid, "attacker_key": m["key"], "target": hero["id"], "from": m["pos"], "to": hero["pos"]})
		Resolve.monster_melee(self, m, hero, true)


## The same for a creature stepping from its tile to `to`: each conscious hero it leaves
## (in party order), with a Reaction left, strikes with their melee weapon. The heroes
## always take the opportunity (no prompt mid-turn); returns false if the creature fell.
func _opportunity_attacks_on_monster(m: Dictionary, to: Vector2i) -> bool:
	for hid in player_order:
		if not monsters.has(str(m["id"])):
			return false
		var h: Dictionary = players[hid]
		if int(h["hp"]) <= 0 or not h.get("has_reaction", true) or _manhattan(h["pos"], m["pos"]) != 1 or _manhattan(h["pos"], to) <= 1 \
				or not Conditions.can_react(h) or not Conditions.sees(h, m):
			continue
		h["has_reaction"] = false
		_emit("opportunity_attack", {"attacker": hid, "target": m["id"], "from": h["pos"], "to": m["pos"]})
		Resolve.hero_melee(self, h, m, true)
	return monsters.has(str(m["id"]))


## The hero a creature would shoot now, or "": it has a ranged attack (monsters.json
## `ranged`, balance combat.monsters_shoot), no conscious hero within 5 feet of it, and a
## conscious hero it can see within its normal range (nearest first; it never shoots at
## Disadvantage).
func _monster_ranged_target(m: Dictionary) -> String:
	return monster_shot_from(m, m["pos"])


## The hero creature `m` would shoot from square `at` (as _monster_ranged_target(), which asks
## for where it stands), or "". Pure: the intent preview asks it for where a walk would end.
func monster_shot_from(m: Dictionary, at: Vector2i) -> String:
	var rg = m.get("ranged")
	if not GameData.balance.monsters_shoot or typeof(rg) != TYPE_DICTIONARY:
		return ""
	var best := ""
	var best_d := 0
	var normal := int(rg["normal"]) / GameData.heroes.feet_per_square
	for hid in living_players():
		var d := Rules.squares_between(at, players[hid]["pos"])
		if d <= 1:
			return ""   # a hero within 5 feet: Disadvantage, so it fights hand to hand
		if d <= normal and (best == "" or d < best_d) and can_see(at, players[hid]["pos"]):
			best = hid
			best_d = d
	return best


## Is a bonus action worth keeping the turn open for? (A hurt hero with a potion or a
## Second Wind left, or a potion and a dying ally next to them.)
func bonus_action_useful(hero: Dictionary) -> bool:
	if mode != "combat" or not hero.get("has_bonus_action", true) or int(hero["hp"]) <= 0:
		return false
	var potion := potion_count(hero) > 0
	var hurt := int(hero["hp"]) < int(hero["max_hp"])
	return (hurt and (potion or int(hero.get("second_wind", 0)) > 0)) or (potion and dying_ally_next_to(hero["pos"]) != "") \
		or Spellcasting.bonus_spell_useful(self, hero)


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
	story_notes.clear()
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
	_advance_turn(false)


## Initiative: Resolve.initiative() (heroes add Character.initiative_bonus(): Dexterity,
## plus proficiency with Alert).
func _roll_initiative(id: String) -> void:
	_init_order[id] = Resolve.initiative(self, id)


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


## The current turn ends and the next actor's begins; creatures play theirs right away,
## until a hero's turn starts (or the fight ends). end_current: the actor whose turn it is
## ends it (the "turn_end" hook); false when the fight has just begun or that actor has just
## left the initiative.
func _advance_turn(end_current: bool = true) -> void:
	if end_current and mode == "combat" and not game_over:
		var ending := current_actor()
		if players.has(ending):
			Resolve.turn_end(self, ending, players[ending])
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
			if Resolve.start_hero_turn(self, hero):
				return
			continue   # dying (the death save rolled), or a hook skipped the turn: it passes on
		if monsters.has(id):
			var m: Dictionary = monsters[id]
			m["has_reaction"] = true
			_acting_monster = id
			creature_turn.emit(id, true)
			if Resolve.turn_start(self, id, m) == "":
				_monster_turn(m)
			if monsters.has(id):
				Resolve.turn_end(self, id, m)
			_acting_monster = ""
			creature_turn.emit(id, false)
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
			_advance_turn(false)


## Ends the hero's turn by itself once nothing is left to do: no moves, no action, and no
## bonus action worth taking (bonus_action_useful()).
func _maybe_auto_end(hero: Dictionary) -> void:
	if dev.has("free"):
		return   # dev mode: free actions and moves; the player ends the turn
	if int(hero["moves_left"]) <= 0 and not hero["has_action"] and not bonus_action_useful(hero) and not _more_attacks_useful(hero) and current_actor() == hero["id"]:
		_advance_turn()


## A creature's turn: find a route to the nearest conscious hero (bounded A*),
## walk up to its speed along it, attack if adjacent. A creature that has had no
## route for LOSE_TRACK_TURNS turns in a row gives up and goes back to sleep.
## What it chooses is monster_decide() (pure), which the intent preview asks too
## (scripts/core/intent_preview.gd), so the icon over a foe can't drift from its turn.
func _monster_turn(m: Dictionary) -> void:
	var plan := monster_decide(m)
	match str(plan["kind"]):
		"escape":
			Traits.play_escape(self, m, plan)   # a trait played the turn (Nimble Escape)
			return
		"shoot":
			m["lost_turns"] = 0
			Resolve.monster_ranged(self, m, players[str(plan["target"])])
			_check_party_fallen()
			return
		"lost":
			m["lost_turns"] = int(m.get("lost_turns", 0)) + 1
			if int(m["lost_turns"]) >= GameData.balance.lose_track_turns:
				add_log("combat", "The %s loses track of you." % m["name"])
				_emit("lost_track", {"actor": m["id"]})
				_sleep(str(m["id"]))
			return
	m["lost_turns"] = 0
	var target: Dictionary = players[str(plan["target"])]
	var path: Array = plan["path"]
	# its Speed: Conditions.steps_for_turn (Speed 0, standing up) less Slow (Traits), less what spells take (Ray of Frost, Spirit Guardians)
	var steps := Spellcasting.monster_steps(self, m, Traits.creature_speed(self, m))
	var i := 0
	while steps > 0 and _manhattan(m["pos"], target["pos"]) > 1 and i < path.size() - 1:
		var next: Vector2i = path[i]
		if chase_step_blocked(m, next):
			break   # someone stepped into the way since the path was planned, or it fears what lies ahead
		if not _opportunity_attacks_on_monster(m, next) or mode != "combat":
			return   # it fell to an opportunity attack (perhaps ending the fight)
		move_monster(str(m["id"]), next)
		if ItemEffects.stepped_on(self, m, next):   # 0.11.0 T2: caltrops, ball bearings
			if not monsters.has(str(m["id"])) or mode != "combat":
				_check_party_fallen()
				return
			break
		i += 1
		steps -= 1
	if _manhattan(m["pos"], target["pos"]) == 1 and int(target["hp"]) > 0:
		Traits.creature_melee(self, m, target)   # Multiattack, a rider attack, or its stat line's
	elif _manhattan(m["pos"], target["pos"]) > 1:
		var late := _monster_ranged_target(m)   # it couldn't close in: a shot from where it stands
		if late != "":
			Resolve.monster_ranged(self, m, players[late])
	_check_party_fallen()


## What creature `m` chooses to do with its turn, from the board as it is: {kind: "escape"
## (Traits.escape_plan: Nimble Escape's path and shot) | "shoot" | "chase" | "lost", target:
## hero id, path: Array[Vector2i] (chase: the planned route to the target)}. Pure, with
## `preview` true (no dice, no state change: Traits.creature_speed_preview for its Speed);
## _monster_turn plays it with preview false, which asks Traits.creature_speed as the turn
## always did (it stands up a creature still Prone, which the turn's start already did).
func monster_decide(m: Dictionary, preview: bool = false) -> Dictionary:
	var esc := Traits.escape_plan(self, m, preview)
	if not esc.is_empty():
		return esc
	var shot := _monster_ranged_target(m)
	if shot != "":
		return {"kind": "shoot", "target": shot}
	var chase := _find_chase(m)
	if chase.is_empty():
		return {"kind": "lost"}
	return {"kind": "chase", "target": chase["target"], "path": chase["path"]}


## Whether a chasing creature stops before stepping on `next`: someone stands there now, or
## it may not step closer to what it fears (Conditions.may_step). Pure; the walk in
## _monster_turn and the intent preview's walk both ask it.
func chase_step_blocked(m: Dictionary, next: Vector2i) -> bool:
	return not monster_at(next).is_empty() or not player_at(next).is_empty() or not Conditions.may_step(self, m, next)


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
		Resolve.combat_end(self)
		_recover_stable_heroes()
		gm_event.emit({"kind": "combat_over", "text": "The party won the fight." + Storyteller.notes_text(story_notes), "actor": living_players()[0] if not living_players().is_empty() else "", "chain": 0})
		_check_level_ups()   # levels come out of a fight: right after it ends
		Run.check_won(self)   # 0.10.0 T1: the dread creature fell earlier in this fight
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
					if mode == "explore":
						Traits.caught_asleep(self, monsters[mid])   # Surprise: woken by the party walking in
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
	Run.on_wake(self, id)   # 0.10.0 T1: the dread creature's words
	if mode == "combat":
		_join_initiative(id)


func _sleep(id: String) -> void:
	monsters[id]["awake"] = false
	_awake_ids.erase(id)


# --- dying, death saves and stabilizing (SRD 5.2.1) ---------------------------------

## At the start of a dying hero's turn: a death saving throw (Resolve.death_save()).
func _death_save(hero: Dictionary) -> void:
	Resolve.death_save(self, hero)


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
	var r := Resolve.ability_check(self, hero, "wis", "medicine", mod, dc)
	_emit("check_success" if r["success"] else "check_fail", {
		"actor": hero["id"], "ability": "wis", "skill": "medicine", "modifier": mod, "target": ally["id"],
		"mode": _mode_name(int(r["mode"])), "proficient": proficient, "proficiency": proficiency,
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


## A hero who gets back up on a tile another hero stood on while they were down (a living hero
## may stand over a fallen ally) steps to the nearest free floor tile, so two standing heroes
## never share one. Deterministic: the first free tile in _free_tile_near's order.
func _make_room_for(hero: Dictionary) -> void:
	var at: Vector2i = hero["pos"]
	var shared := monster_at(at) != ""
	for id in player_order:
		if id != hero["id"] and players[id]["pos"] == at and int(players[id]["hp"]) > 0:
			shared = true
	if not shared or dungeon == null:
		return
	for r in range(1, 6):
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				var p := at + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == r and dungeon.get_tile(p) == DungeonGenerator.Tile.FLOOR and player_at(p).is_empty() and monster_at(p).is_empty():
					hero["pos"] = p
					_emit("moved", {"actor": hero["id"], "from": at, "to": p})
					return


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
	_make_room_for(hero)
	Conditions.remove(self, hero, "unconscious", Conditions.DYING["id"])   # back up, but still Prone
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


## Uncanny Dodge (Rogue level 5) on a hit for dmg: Resolve.uncanny_dodge(). Returns the damage.
func _uncanny_dodge(hero: Dictionary, m: Dictionary, dmg: int) -> int:
	return Resolve.uncanny_dodge(self, hero, m, dmg)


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
	var rush := not bonus and SpeciesTraits.can_rush(hero, intent)   # an Orc's Adrenaline Rush (0.9.0)
	bonus = bonus or rush
	if not bonus and not hero["has_action"]:
		add_log("system", "%s has already used their action this turn." % hero["name"])
		return
	if bonus:
		hero["has_bonus_action"] = false
	else:
		hero["has_action"] = false
		hero["attacks_left"] = 0
	hero["moves_left"] = int(hero["moves_left"]) + Conditions.speed(hero)   # Speed 0 can't increase
	if rush:
		SpeciesTraits.rush(self, hero)
	_emit("dash", {"actor": hero["id"], "bonus": bonus, "moves": int(hero["moves_left"])})
	add_log("combat", "%s dashes%s: %d moves left." % [hero["name"], " with a Cunning Action (a bonus action)" if bonus and not rush else "", hero["moves_left"]])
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
		var gained := Resolve.heal(self, target, rolled, str(hero["id"]), "Divine Spark", "divine_spark")
		add_log("roll", "%s calls on the divine: a spark of light gives %s %d HP (rolled %s %+d = %d)%s." % [
			hero["name"], "themself" if tid == hero["id"] else target["name"], gained, f.dice, wis, rolled, " and they are back on their feet" if before <= 0 else ""])
	else:
		var dc := 8 + Rules.proficiency_bonus(int(hero.get("level", 1))) + wis
		# creatures' Constitution isn't stored: +0 (Resolve.save_modifier), as for Sacred Flame's other saves
		var r := Resolve.saving_throw(self, target, "con", dc, {"source": hero, "with": "divine_spark"})
		@warning_ignore("integer_division")
		var d := Resolve.adjust_damage(self, target, rolled / 2 if r["success"] else rolled, "radiant", hero)
		var dmg := int(d["amount"])
		var ev := {"actor": tid, "actor_key": target["key"], "by": hero["id"], "from": hero["pos"], "to": target["pos"], "ability": "con", "dc": dc,
			"natural": r["natural"], "modifier": int(r["modifier"]), "total": r["total"], "success": r["success"], "damage": dmg, "with": "divine_spark"}
		Resolve.add_save_keys(ev, r, d)
		_emit("save", ev)
		add_log("combat", "%s hurls a divine spark at the %s: %d radiant damage%s (Constitution save%s %d vs DC %d, %s)." % [
			hero["name"], target["name"], dmg, (" (%s)" % d["adjust"]) if d["adjust"] != "" else "", Resolve.save_words(r), r["total"], dc,
			"half on a success" if r["success"] else "failed"])
		Resolve.take_damage(self, target, dmg, "radiant", hero)
		_monster_fell_check(target)
		if monsters.has(tid):
			_wake(tid, "is attacked")
		_update_awareness()
	if mode == "combat":
		_maybe_auto_end(hero)


## What the class keys ask for (main.gd sends it as the intent): slot 1 (class_action, C):
## a Fighter's Second Wind, a Rogue's Steady Aim (level 3), a Cleric's Divine Spark (level 2,
## at divine_spark_target()); slot 2 (class_action_2, V): a Fighter's Action Surge (level 2),
## a Cleric's Turn Undead (level 2), anyone else's Dash (a Rogue's with Cunning Action, a bonus
## action; a level-1 Fighter's too); slot 3 (class_action_3, T): a Life Cleric's Preserve Life.
## On C, a class without its feature yet gets the intent anyway, and the rules say why it can't.
func class_action_intent(hero: Dictionary, slot: int) -> Dictionary:
	var id := str(hero["id"])
	var cls := str(hero.get("class_id", ""))
	if slot == 3:   # class_action_3 (T): Preserve Life (Life Domain Cleric 3)
		return {"type": "preserve_life", "actor": id}
	if slot == 2:
		if Character.action_surge_max(hero) > 0:
			return {"type": "action_surge", "actor": id}
		if Character.has_feature(hero, "turn_undead"):
			# Turn Undead (Cleric 2); a Life Cleric with no Undead near and someone badly hurt: Preserve Life (the pad's way to it)
			if Character.has_feature(hero, "preserve_life") and Traits.turn_targets(self, hero).is_empty() and not Traits.preserve_targets(self, hero).is_empty():
				return {"type": "preserve_life", "actor": id}
			return {"type": "turn_undead", "actor": id}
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
	var total := int(round(float(spec.xp) * GameData.balance.xp_multiplier * Difficulty.xp_share(self)))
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
			Inventory.refresh(h)   # 0.11.0 T2: an item's ability score over the new one (Gauntlets of Ogre Power)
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
	if room.get("lair", false) and run_length != "":
		Run.fill_lair(self, room, rng)   # 0.10.0 T1: the delve's heart
		Loot.populate(self, room)   # 0.11.0 T4: the lair's hoard
		return
	var group := roll_monster_group(rng, int(room["depth"]), party_levels(), str(room.get("region", "")))
	if group.has("leader"):
		_spawn_monster(group["leader"], room, rng, false)   # a mixed group: its leader first
	for i in group.get("count", 0):
		_spawn_monster(group["key"], room, rng, false)   # asleep until a hero sees it
	var first_item := items.size()
	Loot.populate(self, room)   # 0.11.0 T4: the depth band's loot, and a secret door's (data/rules/loot.json)
	Difficulty.adjust_room_potions(self, room, first_item)   # 0.10.0: potions_found (nothing at standard)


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
	if Difficulty.differs(self, "encounter_share"):
		budget *= Difficulty.encounter_share(self)   # 0.10.0: the difficulty's share (1 at standard)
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
##
## 0.12.0 T1: `biome` (the room's region) weighs the kinds (Biomes monster_weights): a weight only
## changes which kind among those that fit comes up (the same one draw), never the budget.
func roll_monster_group(rng: RandomNumberGenerator, depth: int, levels: Array, biome: String = "") -> Dictionary:
	var b := GameData.balance
	if rng.randf() >= Difficulty.monster_chance(self):   # encounters.monster_chance, or the difficulty's
		return {}
	var breather := rng.randf() < b.breather_chance
	var budget := encounter_budget(depth, levels, breather)
	if levels.is_empty():
		return {}
	var party_level: int = levels.min()
	var max_cr := b.max_cr_for(depth, party_level)
	var named: Dictionary = Biomes.weights_of(biome, "monsters", setting_id)[0] if biome != "" else {}
	var allowed: Array = GameData.monsters.keys().filter(func(k): return GameData.monsters[k].cr <= max_cr + 0.0001 and _in_biome_pool(k, named))
	if allowed.is_empty():
		return {}
	var most := clampi(b.max_per_character * levels.size(), 1, b.max_group)
	var base := {"budget": budget, "difficulty": str(b.band_for(depth)["difficulty"]), "breather": breather, "max_cr": max_cr}
	if b.leader_from_level > 0 and party_level >= b.leader_from_level and most >= 2:
		var led := rng.randf() < b.leader_chance and not breather
		if led:
			var g := _led_group(rng, allowed, budget, most, b.min_spend_for(party_level), biome)
			if not g.is_empty():
				g.merge(base)
				return g
	var key: String = _pick_kind(rng, allowed, budget, most, b.min_spend_for(party_level), biome)
	var xp: int = GameData.monsters[key].xp
	var count := _count_for(xp, budget, most)
	var out := {"key": key, "count": count, "xp": xp * count}
	out.merge(base)
	return out


## 0.12.0: a creature this room may roll: one of the common pool (GameData.in_common_pool: no
## lair's dread creature, no biome_only one), or a biome_only one its biome's monster_weights name
## with a weight above 0 (`named`), never a lair's.
static func _in_biome_pool(key: String, named: Dictionary) -> bool:
	if GameData.in_common_pool(key):
		return true
	var sp: GameData.MonsterSpec = GameData.monsters.get(key)
	return sp != null and not sp.lair and float(named.get(key, 0.0)) > 0.0


## How many of a creature worth `xp` a budget buys: at least one, at most `most`.
static func _count_for(xp: int, budget: float, most: int) -> int:
	return most if xp <= 0 else clampi(int(floor(budget / xp + 0.0001)), 1, most)


## One kind of `allowed` for a group of at most `most` on `budget` (one draw): evenly among
## those whose group spends at least `min_spend` of the budget, else those spending the most;
## if none is affordable, the cheapest.
func _pick_kind(rng: RandomNumberGenerator, allowed: Array, budget: float, most: int, min_spend: float, biome: String = "") -> String:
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
	return str(_biome_pick(rng, options, biome))


## A leader and its minions on `budget` (two draws): the leader is one of the strongest
## kinds (highest CR) costing at most leaders.share of the budget; the minions, of a kind
## with a lower CR (picked as _pick_kind does, on what is left), fill the rest, the group
## staying within `most`. {} when no leader or no minion fits.
func _led_group(rng: RandomNumberGenerator, allowed: Array, budget: float, most: int, min_spend: float, biome: String = "") -> Dictionary:
	var b := GameData.balance
	var leaders: Array = allowed.filter(func(k): return GameData.monsters[k].xp <= budget * b.leader_share + 0.0001)
	if leaders.is_empty():
		return {}
	var top: float = leaders.map(func(k): return GameData.monsters[k].cr).max()
	leaders = leaders.filter(func(k): return absf(GameData.monsters[k].cr - top) < 0.0001)
	var leader: String = str(_biome_pick(rng, leaders, biome))
	var lxp: int = GameData.monsters[leader].xp
	var rest := budget - lxp
	var minions: Array = allowed.filter(func(k): return GameData.monsters[k].cr < top - 0.0001 and GameData.monsters[k].xp <= rest + 0.0001)
	if minions.is_empty():
		return {}
	var key := _pick_kind(rng, minions, rest, most - 1, min_spend, biome)
	var xp: int = GameData.monsters[key].xp
	var count := _count_for(xp, rest, most - 1)
	return {"key": key, "count": count, "leader": leader, "leader_xp": lxp, "xp": xp * count + lxp}


## One monster key of `options` by the biome's weights (0.12.0 T1; one draw; "" biome: even).
func _biome_pick(rng: RandomNumberGenerator, options: Array, biome: String) -> Variant:
	var w: Array = Biomes.weights_of(biome, "monsters", setting_id) if biome != "" else [{}, 1.0]
	return Biomes.pick(rng, options, w[0], w[1])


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
	Conditions.source_gone(self, id)   # a grapple it held, durations it owned
	_remove_from_initiative(id)


func _place_item(item_name: String, room: Dictionary, rng: RandomNumberGenerator) -> void:
	var p := _random_free_tile(room, rng)
	if p != NO_TILE:
		var st := Inventory.legacy_stack(item_name, setting_id)   # 0.11.0 T2: a floor item has its key and count; name stays for the view
		items.append({"id": "i%d" % _next_id, "name": item_name, "pos": p, "key": st["key"], "n": 1})
		_next_id += 1


func _pick_up_items(hero: Dictionary) -> void:
	Inventory.walk_over(self, hero)   # 0.11.0 T2: stacks, coins, not the caltrops a hero spread; T4's loot lies as T2's floor items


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
			var r := Resolve.ability_check(self, hero, ab, skill_id, mod, dc, d20_mode, "the game master")
			roll_mode = _mode_name(int(r["mode"]))   # the GM's mode, with any the "d20" hook adds
			var check_name: String = Rules.ABILITY_NAMES[ab]
			if skill_id != "":
				check_name += " (%s)" % GameData.skill(skill_id).name
			var dice_text := str(r["natural"])
			var mode_text := ""
			if int(r["mode"]) != 0:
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
			if not GameData.monsters.has(key) or GameData.monsters[key].lair or rid < 0:   # 0.10.0: a dread creature only in its lair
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
		"inspire":
			# Heroic Inspiration for the event's acting hero: every limit in Inspiration.gm_inspire().
			_gm_took = Inspiration.gm_inspire(self, a, event)
		"parley":
			# 0.10.0: the GM lets the acting hero talk a group round (the engine rolls): Parley.gm_parley().
			_gm_took = Parley.gm_parley(self, hero, a, event)
		"mercy":
			# 0.10.0: the GM softens the blow that just dropped the event's hero (the difficulty's mercy).
			_gm_took = _gm_mercy(event)
		"give_item":
			# 0.11.0 T5: a Common or mundane thing, or this world's curio, for the acting hero (GMItems.gm_give()).
			_gm_took = GMItems.gm_give(self, a, event)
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
	advantage = advantage or ItemEffects.passive_advantage(hero, "perception")   # 0.11.0 T2: Eyes of the Eagle, a Sentinel Shield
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
	if room.get("lair", false):
		ev["lair"] = true
	_emit("door_open", ev)
	Run.on_room_opened(self, hero, room)   # 0.10.0 T1: a haven warms the story
	if room.has("stairs"):
		add_log("system", "Stairs lead down from the middle of %s.%s" % [room_name(room), _door_line("stairs", room["stairs"])])
		Shop.on_room_opened(self, room)   # 0.11.0 T3: and the peddler by them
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
	var r := Resolve.ability_check(self, hero, str(opt["ability"]), str(opt["skill"]), int(opt["modifier"]), int(opt["dc"]), int(opt["mode"]), GameData.thieves_tools.name)
	var picking: bool = opt["method"] == "pick"
	var what := "%s check with %s" % [Rules.ABILITY_NAMES[opt["ability"]], GameData.thieves_tools.name] if picking \
		else "Strength (Athletics) check"
	var dice_text := str(r["natural"]) if int(r["mode"]) == 0 else "%s with %s, keeping %d" % [str(r["rolls"]), _mode_name(int(r["mode"])), r["natural"]]
	add_log("roll", "%s %s the lock: %s (DC %d), rolled %s%+d = %d, %s." % [hero["name"], "picks at" if picking else "throws a shoulder at",
		what, int(opt["dc"]), dice_text, int(opt["modifier"]), r["total"], "SUCCESS" if r["success"] else "FAILURE"])
	_emit("check_success" if r["success"] else "check_fail", {
		"actor": hero["id"], "ability": opt["ability"], "skill": opt["skill"], "modifier": opt["modifier"],
		"mode": _mode_name(int(r["mode"])), "natural": r["natural"], "rolls": r["rolls"],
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


## A trap goes off on the hero opening its door (SRD 5.2.1 Gameplay Toolbox, Traps): its
## saving throw and damage at the party's level tier (Resolve.spring_trap()). The trap is spent.
func _trigger_trap(hero: Dictionary, p: Vector2i, trap_id: String) -> void:
	var t := GameData.trap(trap_id)
	dungeon.set_door(p, {"trap": "", "trap_found": false})
	map_version += 1
	if t == null:
		return
	Resolve.spring_trap(self, hero, p, trap_id, t, t.at_level(_party_tier_level()), _door_line("trapped", p))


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
	var r := Resolve.ability_check(self, hero, "dex", t.disarm_skill, mod, dc, roll_mode, GameData.thieves_tools.name)
	add_log("roll", "%s works at the %s: %s check (DC %d), rolled %d%+d = %d, %s." % [hero["name"], t.name, with, dc,
		r["natural"], mod, r["total"], "SUCCESS" if r["success"] else "FAILURE"])
	_emit("check_success" if r["success"] else "check_fail", {"actor": hero["id"], "ability": "dex", "skill": t.disarm_skill,
		"modifier": mod, "mode": _mode_name(int(r["mode"])), "natural": r["natural"], "rolls": r["rolls"],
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
	# one d20 for both skills; a room the GM hinted at gives Advantage (as passive_perception's +5)
	var test := Resolve.check_test(self, hero, "wis", "perception", 0, 1 if hinted.has(rid) else 0, "a hint")
	var adv := int(test["mode"])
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
	var dice_text := str(natural) if adv == 0 else "%s with %s, keeping %d" % [str(d["rolls"]), _mode_name(adv), natural]
	add_log("roll", "%s searches %s: rolled %s, Perception %d, Investigation %d.%s" % [hero["name"], room_name(dungeon.rooms[rid]),
		dice_text, per, inv, "" if found > 0 else " Nothing turns up."])
	_emit("search", {"actor": hero["id"], "room": rid, "natural": natural, "rolls": d["rolls"], "mode": _mode_name(adv),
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
		if dungeon.room_at(players[id]["pos"]) != rid and not players[id].get("away", false):   # an away hero is carried along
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
	var from_biome := dungeon.biome()
	dungeon_level += 1
	dungeon = Run.generator(run_length, world_seed, dungeon_level)
	dungeon.world_id = setting_id   # 0.12.0 T1: the world picks the level's biome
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
	_biome_changed(from_biome)
	for id in player_order:
		var h: Dictionary = players[id]
		h["pos"] = _free_tile_near(start["center"])
		h["moves_left"] = int(h["speed"])
		h["has_action"] = true
		h["has_bonus_action"] = true
		h["has_reaction"] = true
		h["disengaged"] = false
		if h.has("revivable"):
			h["revivable"] = false   # Revivify's minute is long past
		_emit("spawned", {"actor": id, "pos": h["pos"]})
	add_log("system", "%s leads the party down the stairs to level %d of the deep." % [hero["name"], dungeon_level + 1])
	var facts := _room_facts(start)
	facts["level"] = dungeon_level + 1
	facts["arrived_by"] = "the stairs down"
	# 0.12.0: the arrival first (the GM tells the new biome), then the peddler's greeting.
	gm_event.emit({"kind": "room_revealed", "text": "A new area is revealed: " + JSON.stringify(facts), "actor": hero["id"], "chain": 0})
	Shop.on_landing(self)   # 0.11.0 T3: the peddler waits at the landing


## 0.12.0 T1: `biome_changed {from, to, level}` when the party arrives on a level whose biome
## (DungeonGenerator.biome(), the rooms' region) differs from the one above; T2 narrates it, T4
## crossfades. Recorded with the descend, so replays and peers see it too.
func _biome_changed(from_biome: String) -> void:
	var to := dungeon.biome()
	if to != from_biome:
		_emit("biome_changed", {"from": from_biome, "to": to, "level": dungeon_level + 1})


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
	if room.get("lair", false) and not run_state.is_empty():   # 0.10.0 T1: the delve's heart, for the GM
		var lair := Run.lair_of(self)
		facts["lair"] = {"dread_creature": lair["name"], "wants": GameData.instinct(str(lair["creature"]), w)}
	if Run.is_haven(self, room):
		facts["haven"] = true   # a long rest is safest here; the story warms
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


## A d20 roll mode as events and log lines name it: "advantage", "disadvantage", "normal".
static func _mode_name(roll_mode: int) -> String:
	return "advantage" if roll_mode > 0 else ("disadvantage" if roll_mode < 0 else "normal")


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


# --- difficulty, talking and the GM's mercy (0.10.0 T4) ----------------------------------------

## new_game(): this delve's difficulty from the host's pick (used once), talks and mercy fresh.
func _new_game_difficulty() -> void:
	difficulty = Difficulty.resolve(difficulty_choice)
	difficulty_choice = "standard"
	parley = {}
	mercy_used = 0


func _snapshot_difficulty(s: Dictionary) -> void:
	if not Difficulty.saved(difficulty).is_empty():
		s["difficulty"] = Difficulty.saved(difficulty)   # peers show it (lobby, end screen)
	if not parley.is_empty():
		s["parley"] = parley   # peers' tooltips show who won't talk any more


func _apply_snapshot_difficulty(s: Dictionary) -> void:
	difficulty = Difficulty.resolve(s.get("difficulty", "standard"))
	parley = s["parley"] if typeof(s.get("parley")) == TYPE_DICTIONARY else {}


func _save_difficulty(out: Dictionary) -> void:
	if not Difficulty.saved(difficulty).is_empty():
		out["difficulty"] = Difficulty.saved(difficulty)
	if not parley.is_empty():
		out["parley"] = parley.duplicate()
	if mercy_used > 0:
		out["mercy_used"] = mercy_used


## Saves before format 14 have none of these: a standard delve, nobody talked to, no mercy.
## Untrusted like any save: the difficulty is resolved (clamped), parley keeps only its own values.
func _load_difficulty(d: Dictionary) -> void:
	difficulty = Difficulty.resolve(d.get("difficulty", "standard"))
	parley = {}
	if typeof(d.get("parley")) == TYPE_DICTIONARY:
		for k in d["parley"]:
			if str(d["parley"][k]) in ["failed", "refused"]:
				parley[str(k)] = str(d["parley"][k])
	var mu = d.get("mercy_used", 0)
	mercy_used = clampi(int(mu), 0, 100) if typeof(mu) in [TYPE_INT, TYPE_FLOAT] else 0


## A hero just dropped (hero_down): while the difficulty allows mercy this delve, the GM gets a
## `hero_down` event and may answer it with `mercy`. Nothing at standard (mercy 0).
func _offer_mercy(id: String) -> void:
	if not players.has(id) or Difficulty.mercy_left(self) <= 0:
		return
	gm_event.emit({"kind": "hero_down", "text": "%s drops, unconscious and dying." % players[id]["name"], "actor": id, "chain": 0})


## The GM's `mercy`: only in reply to a `hero_down` event, for that event's hero, while they are
## still at 0 HP and not dead, and while the difficulty's mercy lasts. They get back up with 1 HP.
func _gm_mercy(event: Dictionary) -> bool:
	var id := str(event.get("actor", ""))
	if str(event.get("kind", "")) != "hero_down" or not players.has(id) or Difficulty.mercy_left(self) <= 0:
		return false
	var h: Dictionary = players[id]
	if h.get("dead", false) or int(h["hp"]) > 0:
		return false
	mercy_used += 1
	_revive(h, 1)
	add_log("system", "The game master shows mercy: %s gets back up with 1 HP (%d of %d this delve)." % [
		h["name"], mercy_used, int(round(Difficulty.value(self, "mercy")))])
	_emit("mercy", {"actor": id, "used": mercy_used, "of": int(round(Difficulty.value(self, "mercy")))})
	return true


## STATE for the GM: what each kind in the acting hero's room thinks of talking
## (location.creature_attitudes) and the mercy left (mercy), only when they apply.
func _difficulty_state(out: Dictionary, actor_id: String) -> void:
	if players.has(actor_id) and typeof(out.get("location")) == TYPE_DICTIONARY:
		var lines := Parley.gm_lines(self, dungeon.room_at(players[actor_id]["pos"]))
		if not lines.is_empty():
			out["location"]["creature_attitudes"] = lines
	if Difficulty.value(self, "mercy") > 0.0:
		out["mercy"] = {"left": Difficulty.mercy_left(self)}
