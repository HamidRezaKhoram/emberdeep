extends Node
## Networking (autoload "Net"). See docs/NETWORKING.md.
##
## Host-authoritative: clients send intents, the host runs GameState (and the AI GM)
## and broadcasts snapshots. Everything goes through Godot's high-level multiplayer
## API, so the transport is swappable: ENet for LAN today; a Steam lobby peer
## (GodotSteam) later means changing only how `multiplayer.multiplayer_peer` is made.
## Local hot-seat play needs no networking and also works over Steam Remote Play Together.

signal status(text: String)
signal joined                       # client: first snapshot received, game can be shown
signal lan_game_found(info: Dictionary)
## Client only: the session ended (host quit, refused us, unreachable, timed out).
## `reason` is a sentence for the player. Net is offline again when this fires.
signal disconnected(reason: String)
## 0.10.0 T2: the lobby's state changed (host: its own lobby_view(); friend: the host's). {} once it closes.
signal lobby_changed(view: Dictionary)
## Friend (0.10.0 T2): the host's lobby took our hello; the delve hasn't started yet.
signal lobby_entered
## Host (0.10.0 T2): hero `hero_id` changed hands: its player dropped (away), came back, or
## took it up again from a save (owner, away as GameState.seat() was given them).
signal seat_changed(hero_id: String, owner: int, away: bool)

const GAME_PORT := 24565             # default; the host's port comes from settings ([net] port)
const DISCOVERY_PORT := 24566
## ENet connection slots. More than the largest party (GameData.balance.max_party, at
## most 8) so a peer beyond it can still connect and be told why it can't join.
const MAX_CONNECTIONS := 10
const PROTOCOL := "emberdeep/11"   # 11 (0.12.0 "The deep changes", one bump for all five tracks, chained by the integrator): T1 biome rules: the map's rooms carry `region` (their biome), event biome_changed {from, to, level} after descend, the dev op jump_biome {world, biome}; T2 words: nothing sent (the GM is the host's); T3 look and T4 sound: view only; T5 creatures: ten new creature keys (violet_fungus, swarm_of_bats, swarm_of_rats, swarm_of_insects, rust_monster, specter, giant_crab, sahuagin, ice_mephit, steam_mephit), heroes may carry `drained`, gear stacks `worn`, traits swarm, rust_metal, life_drain, blood_frenzy, blurred_form, death_burst, breath in `trait` events. A 0.11.0 copy lacks those creatures and the v3 map, so it is refused. 10 (0.11.0 "Treasure", one bump for all five tracks): T2 the items engine: intents equip {actor, key, slot?}, unequip {actor, slot | key}, attune {actor, key, off?}, use_item {actor, key?, item?, target?, targets?, at?, level?} (was item: index | id | name, still read), give {actor, key, n?, to} or {actor, gold_cp, to}, drop {actor, key, n?}, pick_up {actor, at?}, throw {actor, key, at}; heroes carry inventory as stacks [{key, n, ...}], gold_cp, equipped, and may carry attuned, attune_pending, item_abilities, item_fx, item_speed, item_added, item_temp; floor items carry key, n (hazards: hazard, cells, by); monsters may carry burning, oiled; events item_gained, item_lost, item_used, equipped, attuned, gold, item_dropped, item_picked_up, item_effect, item_charges (pickup still sent); T3 gold and the peddler: intents buy {actor, key} and sell {actor, key} (at the peddler, out of a fight), events peddler_met {level, room, name, pos, where}, shop_buy and shop_sell {actor, key, price_cp, level}, gold and item_gained/item_lost with from "peddler"; T4 loot and starting items: floor items may be loot ({key, n} or {key: "gold", gold_cp}), heroes may carry rolled, run.state may carry hoard, the hello's hero may carry kit_roll (1..999999, Loot.clean_kit_roll(); anything else is dropped), delve_over carries hoard; T5 the GM's items: heroes may carry gm_gifts, the GM action give_item, item_gained {from: "gm"}, the GM hears item_found and peddler_met. 3: hello carries the hero choice; heroes have class, species, background. 4: short rests (intent rest, heroes carry hit_die and hit_dice); snapshots carry the world (setting, secrets_known). 5: combat choices (intents ranged, second_wind, disengage; heroes carry has_bonus_action, has_reaction, disengaged, sneak_used, second_wind; creatures has_reaction, ranged; events ranged_attack, opportunity_attack, save, second_wind, disengage). 6, three changes: hand-picked heroes (the hello's hero carries a build: method, scores, increase, skills, species_skills, feat, feat_skills, expertise, equipment; Character.choice() clamps each; heroes built from one carry it as "choice"); hero levels (heroes carry xp, action_surge, channel_divinity, attacks_left, steady_aim; intents action_surge, dash, steady_aim, divine_spark; events xp, level_up, action_surge, dash, steady_aim, divine_spark, uncanny_dodge, feature_back); doors and dungeon levels (intents search, descend; tiles 6-9 for locked, trapped, found-secret doors and stairs; the map carries level and stairs and leaves out what the party hasn't found; snapshots carry level; events noise, door_locked, lock_picked, door_forced, trap_triggered, trap_found, trap_disarmed, secret_found, secret_hinted, search, descend, descend_wait). 7 (0.8.0 T1): conditions (heroes and creatures may carry `conditions`, [{id, source: {id, name}, duration}]; heroes carry save_proficiencies, damage_type, resistances; creatures' ranged attacks carry damage_type; events condition_on, condition_off, condition_save, condition_immune; death_save may carry damage); 7 also (0.8.0 T3): creature traits and class features (intents help, shove, turn_undead, preserve_life, escape; the hello's hero may carry a build's style and order; heroes carry vex, help_check, stench_safe, conditions; creatures helped, sapped, slowed, surprised, turned_by, grappling, conditions; snapshots carry traits_seen; events trait, mastery, help, shove, turn_undead, preserve_life, escape, rider_save, surprised); 7 also spells (0.8.0 T2): intents cast, long_rest, prepare, end_concentration, break_free, spell_options; the hello's hero may carry cantrips, spellbook, spells (Spellcasting.clamp_choice()); casters carry cantrips, prepared, spellbook, slots, concentration, arcane_recovery, can_prepare, and any creature spell_effects; events spell_cast, spell_hit, spell_effect, concentration, concentration_save, arcane_recovery, long_rest, teleported, prepared, spirit_weapon. 8 (0.9.0 T5): species and looks (the hello's hero must carry looks {skin, hair, hair_style, beard, mark, cloak, height}, every part a known id of data/rules/looks.json, or the host refuses the hello: GameState.join_problem(); the hero may carry ancestry; heroes carry looks, and Goliaths ancestry_used, Orcs rush_used, relentless_used, temp_hp; event species_trait). 9 (0.10.0), from each track: T1 the delve's shape (snapshots carry `run` {length, state} in a run with a goal and `threat` once the clock moves; the map's rooms may carry `lair`; the hello's hero may carry a lair's `title`, Run.clean_title(); heroes may carry `title`; events lair_woke, lair_felled, delve_won, delve_over, delve_closing, haven; door_open may carry lair); T2 the lobby and reconnect (the hello carries `client`, this install's id (16-64 hex digits, user://client_id), which the host keeps as a SHA-256 and never sends on; the RPCs _rpc_lobby(view) host -> friend, the lobby's state {seats: [{name, hero, ready, host, peer, claim}], options: {world, run_length, difficulty, gm, away}, resume: {} or the saved delve and its party, host_name}, and _rpc_ready(on: bool) friend -> host; a friend whose hello reaches a lobby gets lobby views and no snapshot until the host starts; heroes may carry `away` (true while their player is gone; then only the host may act for them) and owner 0 (a saved hero no one has claimed); a hello may be refused because a hero of that name is kept for another computer; the recorded `seat` input); T3 chat and pings, the autoload Chatter's own RPCs (_rpc_say(text), _rpc_ping(kind, x, y) to the host; _rpc_chat(msg), _rpc_pinged(ping), _rpc_refused(what, reason) to friends: scripts/net/chatter.gd), nothing new in snapshots, and a hero at 0 HP sends no rules intents (Spectate.client_allows / host_refuses); T4 talk instead of fight and difficulty (intent parley {actor, target?, skill?}; snapshots may carry difficulty {id, values} and parley {group: failed|refused}; events parley, mercy; the GM hears hero_down); S2 the Dragonborn and the Tiefling (the hello's hero may carry an ancestry that names a Draconic Ancestry or a Fiendish Legacy, and the host refuses a hello whose ancestry is not a played choice of its species: SpeciesTraits.choice_problem(); heroes carry breath_used (Dragonborn) and may carry legacy_used (Tiefling); the cast intent's spell may be breath_cone or breath_line, a Dragonborn's Breath Weapon with its aim as point; event species_trait breath_weapon {shape, point, cells, damage_type, from}; new looks skin ids for both species)
const CONNECT_TIMEOUT_MS := 12000    # from join() to the first snapshot
## A peer that stops answering (crash, cable, sleep) is dropped after at most this
## long, on both sides: friends notice a dead host, and the host notices a dead friend
## (whose turn would otherwise stall the fight; ENet's own maximum is 30 s).
const PEER_TIMEOUT_MS := 12000
const PEER_TIMEOUT_MIN_MS := 5000
const REJECT_GRACE_S := 0.5          # lets the refusal message arrive before we hang up

var port := GAME_PORT                # the port we host on or joined
## Debug builds: `--fake-version=X` pretends to be another version (scripts/net-test.sh).
var version_override := ""

var _dirty := false
var _last_map_sent := -1
var _last_event_sent := 0
var _beacon: PacketPeerUDP
var _listener: PacketPeerUDP
var _beacon_clock := 0.0
var _host_name := ""
var _join_name := ""
## Tests only (main.gd --bad-looks=missing|unknown|extra, --bad-ancestry: "ancestry";
## scripts/net-scenarios.sh "looks"): join() spoils its hello's looks (or its ancestry) so the
## host must refuse it. "" in play.
var hello_tamper := ""
var _join_choice: Dictionary = {}    # {class, species, background} and any hand-picked build, sent in our hello
var _join_address := ""
var _has_joined := false
var _client_active := false          # a join() is in progress or joined, and not ended yet
var _connect_deadline := 0
var _reject_reason := ""
var _accepted: Dictionary = {}       # host: peer id -> player name, for peers whose hello passed

## Payload counts for PerfCounters, the dev overlay and --perf-log (view only; docs/PERFORMANCE.md).
## A payload is the var_to_bytes() size of an RPC's argument, which is what Godot's RPC
## encodes (without its few header bytes and ENet's own), so the host's "out" to a friend and
## that friend's "in" from the host count the same bytes. Reset when hosting or joining starts.
## peer id -> {in, out, intents_in, intents_out, snapshots} (a friend's only peer is the host, 1).
## Bytes are counted only while `count_payload` is on (encoding a big snapshot once more costs
## about 1 ms at 300 rooms): PerfCounters turns it on for good the first time anyone reads the
## network numbers, and at start for --perf-log and the bots. Intents and snapshots are always counted.
var count_payload := false
var traffic: Dictionary = {}
var snapshot_last_bytes := 0         # the last snapshot counted, sent (host) or received (friend)
var snapshot_bytes_total := 0        # of the snapshots counted this session (a broadcast counts once)
var snapshot_count := 0              # snapshots whose bytes were counted
var my_peer_id := 0                  # this machine's peer id in the session (kept after leaving)

# --- 0.10.0 T2: the lobby, seats and reconnect (docs/NETWORKING.md "Lobby", "Reconnect") ---
## A dropped friend's hero is kept this long ("away"); rejoining from the same computer
## (client id) with the same name reclaims it. 0: dropped at once, as before 0.10.0.
const AWAY_MINUTES := 10.0
const AWAY_STEP_S := 0.35           # the host passes or plays an away hero's turn one step at a time
const AWAY_STEPS_MAX := 40          # ... and ends it after this many steps
const AWAY_MODES := ["pass", "bot"] # their turns pass, or the host's game plays them (Playtest's sensible bot)
const CLIENT_ID_PATH := "user://client_id"
var away_minutes := AWAY_MINUTES    # host: --away-minutes=M (debug builds) or the lobby
var away_mode := "pass"             # host: the lobby's "If a friend drops" option
var client_id_override := ""        # --client-id=X (debug builds: a second install on one machine)
var lobby_open := false             # host: the table is open and the delve hasn't started
## Host: the delve's options as the lobby shows them: world ("random", "" or a setting id),
## gm (a provider id), away (AWAY_MODES), and every LobbyScreen.OPTIONS key (run_length,
## difficulty...). Read them when the delve starts (main.gd _start_lobby_delve()).
var lobby_options: Dictionary = {}
var lobby_resume: Dictionary = {}   # host: SaveGame.read()["data"] of the save the lobby continues, or {}
var lobby_slot := ""                # host: that save's slot
var lobby: Dictionary = {}          # the last lobby view (host: lobby_view(); friend: the host's)
var host_seats: Array = []          # host: [{name, hero}], the heroes on the host's own screen
var _seats: Dictionary = {}         # host, lobby: peer -> {name, hero, ready, claim}
var _seat_order: Array = []         # host, lobby: peers in the order they sat down
var _in_lobby := false              # friend: sitting in the host's lobby
var _peer_keys: Dictionary = {}     # host: peer -> its seat key (SHA-256 of its client id; "" for none)
var _saved_keys: Dictionary = {}    # host: hero id -> seat key, for saved heroes no one has claimed (owner 0)
var _away_since: Dictionary = {}    # host: hero id -> msec its player dropped
var _away_turn := ""                # host: the away hero's turn being passed or played ("round/id")
var _away_steps := 0
var _away_clock := 0.0
var _away_bot: Playtest = null      # host: plays away heroes when away_mode is "bot"
var away_turns := 0                 # host: away heroes' turns passed or played to their end (tests, NETBOT)
var _client_id := ""


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(func(): _end_session.call_deferred(_unreachable_text()))
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	GameState.changed.connect(func(): _dirty = true)


## However the game quits, hang up properly so friends hear at once (not after a timeout).
func _exit_tree() -> void:
	if is_online():
		multiplayer.multiplayer_peer.close()


func is_online() -> bool:
	return multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)


## True when this machine owns the game state (single-player, hot-seat, or LAN host).
func is_authority() -> bool:
	return not is_online() or multiplayer.is_server()


func is_hosting() -> bool:
	return is_online() and multiplayer.is_server()


func local_peer_id() -> int:
	return multiplayer.get_unique_id() if is_online() else 1


## Host: the peers who passed the handshake and have a hero.
func accepted_peers() -> Array:
	return _accepted.keys()


## The version this copy reports in its hello.
func my_version() -> String:
	if version_override != "":
		return version_override
	return str(ProjectSettings.get_setting("application/config/version", "0"))


func host(host_name: String, host_port: int = GAME_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(host_port, MAX_CONNECTIONS)
	if err != OK:
		status.emit("Could not host on port %d (error %d). Is another copy of Emberdeep already hosting? Close it, or set another port under [net] in settings." % [host_port, err])
		return err
	# Friends only talk to the host: they needn't learn of each other or relay through it.
	(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.multiplayer_peer = peer
	port = host_port
	_reset_traffic(1)
	_host_name = host_name
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_beacon.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	status.emit("Hosting on port %d. Friends on your network will see this game in their list." % port)
	return OK


## `address` is what the player typed: "192.168.1.20", "host:port", "[ipv6]:port" or a
## host name. Fails (and says why, through `status`) if it can't be read.
## `choice` is the hero we want: {class, species, background} and any hand-picked
## parts (Character.choice()).
func join(address: String, player_name: String, default_port: int = GAME_PORT, choice: Dictionary = {}) -> Error:
	var a := parse_address(address, default_port)
	if a["error"] != "":
		status.emit(a["error"])
		return ERR_INVALID_PARAMETER
	leave()
	_join_address = format_address(a["host"], a["port"])
	port = a["port"]
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(a["host"], a["port"])
	if err != OK:
		status.emit("Could not start connecting to %s (error %d). If it is a computer name, try its IP address instead." % [_join_address, err])
		return err
	multiplayer.multiplayer_peer = peer
	_reset_traffic(0)
	_join_name = player_name
	_join_choice = Character.choice(choice)
	if not _join_choice.has("looks"):   # 0.9.0: a hello always carries looks (the host refuses one without)
		_join_choice["looks"] = Looks.default_for(player_name.strip_edges().left(24), str(_join_choice["species"]))
	match hello_tamper:   # tests only (main.gd --bad-looks): a cheating client's hello
		"missing":
			_join_choice.erase("looks")
		"unknown":
			_join_choice["looks"]["skin"] = "neon_glitter"
		"extra":
			_join_choice["looks"]["wings"] = "bat"
		"ancestry":   # 0.10.0 S2 (main.gd --bad-ancestry): an ancestry no species of this game has
			_join_choice["ancestry"] = "plaid"
	_has_joined = false
	_client_active = true
	_reject_reason = ""
	_connect_deadline = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS
	status.emit("Connecting to %s..." % _join_address)
	return OK


## Closes any connection (hosting or joined) and goes back to offline play. Closing
## an ENet host tells every connected peer at once, so friends see "host closed".
func leave() -> void:
	if is_online():
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_beacon = null
	_accepted.clear()
	_has_joined = false
	_client_active = false
	_dirty = false
	_last_map_sent = -1
	_reset_seats()


## Every player input goes through here, wherever the player is sitting.
func send_intent(intent: Dictionary) -> void:
	if not Spectate.client_allows(GameState, intent): return   # 0.10.0 T3: down or dead, watching: no rules intents
	if is_authority():
		GameState.handle_intent(local_peer_id(), intent)
	elif _has_joined:
		_rpc_intent.rpc_id(1, intent)
		_count(1, "out", _size(intent))
		_count(1, "intents_out", 1)


# --- payload counts (PerfCounters) ------------------------------------------------------

func _reset_traffic(self_id: int) -> void:
	traffic = {}
	snapshot_last_bytes = 0
	snapshot_bytes_total = 0
	snapshot_count = 0
	my_peer_id = self_id


func _count(peer_id: int, key: String, n: int) -> void:
	if not traffic.has(peer_id):
		traffic[peer_id] = {"in": 0, "out": 0, "intents_in": 0, "intents_out": 0, "snapshots": 0}
	traffic[peer_id][key] += n


## The payload size of an RPC argument, or 0 while bytes aren't counted.
func _size(v: Variant) -> int:
	return var_to_bytes(v).size() if count_payload else 0


func _count_snapshot(bytes: int) -> void:
	if not count_payload:
		return
	snapshot_last_bytes = bytes
	snapshot_bytes_total += bytes
	snapshot_count += 1


func start_discovery() -> void:
	_listener = PacketPeerUDP.new()
	if _listener.bind(DISCOVERY_PORT) != OK:
		_listener = null  # another copy on this machine already listens; fine


# --- addresses ------------------------------------------------------------------------

## Reads a typed address: {host, port, error}. `error` is "" or a sentence for the player.
##   "192.168.1.20" / "pc.local" / "fe80::1"   -> default port
##   "192.168.1.20:25000" / "pc.local:25000"   -> that port
##   "[fe80::1]:25000" / "[::1]"               -> IPv6 with or without a port
static func parse_address(text: String, default_port: int = GAME_PORT) -> Dictionary:
	var t := text.strip_edges()
	var host_part := t
	var port_text := ""
	var has_port := false
	if t.is_empty():
		return _addr("", 0, "Type the host's address, like 192.168.1.20.")
	if t.begins_with("["):
		var close := t.find("]")
		if close < 0:
			return _addr("", 0, "'%s' is missing its closing ']'. IPv6 addresses with a port look like [fe80::1]:%d." % [t, default_port])
		host_part = t.substr(1, close - 1)
		var rest := t.substr(close + 1)
		if rest.begins_with(":"):
			port_text = rest.substr(1)
			has_port = true
		elif rest != "":
			return _addr("", 0, "Could not read '%s'. Write IPv6 addresses with a port as [address]:port." % t)
		if not host_part.is_valid_ip_address() or not ":" in host_part:
			return _addr("", 0, "'%s' is not an IPv6 address." % host_part)
	elif t.count(":") == 1:
		host_part = t.get_slice(":", 0)
		port_text = t.get_slice(":", 1)
		has_port = true
	elif t.count(":") > 1 and not t.is_valid_ip_address():
		return _addr("", 0, "'%s' is not an IPv6 address. With a port, write it as [address]:port." % t)
	var p := default_port
	if has_port:
		if not port_text.is_valid_int() or port_text.to_int() < 1 or port_text.to_int() > 65535:
			return _addr("", 0, "'%s' is not a port number (1 to 65535)." % port_text)
		p = port_text.to_int()
	if host_part.is_empty():
		return _addr("", 0, "Type the host's address before the port, like 192.168.1.20:%d." % p)
	if not host_part.is_valid_ip_address() and not _is_host_name(host_part):
		return _addr("", 0, "'%s' is not an IP address or computer name." % host_part)
	return _addr(host_part, p, "")


static func _addr(host_part: String, p: int, error: String) -> Dictionary:
	return {"host": host_part, "port": p, "error": error}


static func _is_host_name(h: String) -> bool:
	if h.length() > 253:
		return false
	var re := RegEx.create_from_string("^[A-Za-z0-9]([A-Za-z0-9-]{0,62})(\\.[A-Za-z0-9]([A-Za-z0-9-]{0,62}))*\\.?$")
	return re.search(h) != null


## "host:port", with brackets around IPv6 addresses, so parse_address() reads it back.
static func format_address(host_part: String, p: int) -> String:
	return ("[%s]:%d" if ":" in host_part else "%s:%d") % [host_part, p]


## This machine's addresses that friends could type: no loopback or link-local ones,
## IPv4 first.
static func lan_addresses() -> Array:
	var v4: Array = []
	var v6: Array = []
	for a in IP.get_local_addresses():
		var s := str(a)
		var low := s.to_lower()
		if s.begins_with("127.") or s.begins_with("169.254.") or s == "0.0.0.0" or low == "::1" or low == "::" or low.begins_with("fe80"):
			continue
		var bucket: Array = v6 if ":" in s else v4
		if not bucket.has(s):
			bucket.append(s)
	return v4 + v6


# --- handshake -------------------------------------------------------------------------

## Why the host turns a hello away, or "" to let it in. `info` is whatever the peer
## sent: {name, proto, version, hero} from this protocol on; anything else is an old copy.
static func hello_problem(info: Variant, proto: String, version: String, party_size: int, max_party: int) -> String:
	if typeof(info) != TYPE_DICTIONARY:
		return "Your copy of Emberdeep is older than the host's (network %s). Update the game to join." % proto
	var their_proto := str(info.get("proto", "?"))
	if their_proto != proto:
		return "The host's game speaks network %s, yours speaks %s. Install the same version of Emberdeep to play together." % [proto, their_proto]
	var their_version := str(info.get("version", "?"))
	if their_version != version:
		return "Version mismatch: the host has Emberdeep %s, you have %s. Install the same version to play together." % [version, their_version]
	if party_size >= max_party:
		return "The party is full (%d of %d heroes)." % [party_size, max_party]
	return GameState.join_problem(info.get("hero"))   # 0.9.0: the hero's looks must be known ids


## The hero a hello asks for. Untrusted: unknown or malformed ids fall back to the
## default class and its suggestions, and each hand-picked part that breaks a rule
## falls back to the suggested build for that part (Character.choice()).
static func hello_choice(info: Variant) -> Dictionary:
	return Character.choice(info.get("hero", {}) if typeof(info) == TYPE_DICTIONARY else {})


func _reject(peer_id: int, reason: String) -> void:
	status.emit("Turned away peer %d: %s" % [peer_id, reason])
	_rpc_rejected.rpc_id(peer_id, reason)
	_count(peer_id, "out", _size(reason))
	get_tree().create_timer(REJECT_GRACE_S).timeout.connect(func():
		if is_hosting() and multiplayer.get_peers().has(peer_id) and not _accepted.has(peer_id):
			multiplayer.multiplayer_peer.disconnect_peer(peer_id))


func _unreachable_text() -> String:
	return "Could not reach %s. Check the address, that the host's game is open and hosting, and that the host's firewall lets in UDP port %d." % [_join_address, port]


## Client: drop the connection and tell the UI, once per session.
func _end_session(reason: String) -> void:
	if not _client_active:
		return
	leave()
	status.emit(reason)
	disconnected.emit(reason)


# --- per frame -------------------------------------------------------------------------

func _process(delta: float) -> void:
	if is_hosting() and not lobby_open:
		_host_seats_tick(delta)   # 0.10.0 T2: away heroes' turns, seats that time out
	if _dirty and is_hosting() and not lobby_open:   # no game to send while the lobby is open
		var include_map := GameState.map_version != _last_map_sent
		var snap := GameState.to_snapshot(include_map, _last_event_sent)
		var bytes := _size(snap) if not _accepted.is_empty() else 0
		for peer_id in _accepted:   # only peers whose hello passed see the game
			_rpc_snapshot.rpc_id(peer_id, snap)
			_count(peer_id, "out", bytes)
			_count(peer_id, "snapshots", 1)
		if not _accepted.is_empty():
			_count_snapshot(bytes)
		_last_map_sent = GameState.map_version
		_last_event_sent = GameState.event_seq
	_dirty = false
	if _client_active and not _has_joined and not _in_lobby and Time.get_ticks_msec() > _connect_deadline:
		_end_session("Timed out. " + _unreachable_text())
	if _beacon:
		_beacon_clock += delta
		if _beacon_clock >= 1.0:
			_beacon_clock = 0.0
			var info := {"proto": PROTOCOL, "version": my_version(), "name": _host_name, "port": port,
				"players": party_size(), "max": GameData.balance.max_party, "open": "lobby" if lobby_open else "delve"}
			_beacon.put_packet(JSON.stringify(info).to_utf8_buffer())
	if _listener:
		while _listener.get_available_packet_count() > 0:
			var pkt := _listener.get_packet()
			var ip := _listener.get_packet_ip()
			var info = JSON.parse_string(pkt.get_string_from_utf8())
			if typeof(info) == TYPE_DICTIONARY and info.get("proto") == PROTOCOL:
				var raw = info.get("port")
				var p := int(raw) if typeof(raw) == TYPE_FLOAT or typeof(raw) == TYPE_INT else GAME_PORT
				info["ip"] = ip
				info["port"] = p if p >= 1 and p <= 65535 else GAME_PORT
				info["address"] = format_address(ip, info["port"])
				lan_game_found.emit(info)


# --- connection events -----------------------------------------------------------------

func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		status.emit("Peer %d connected." % id)
		_set_peer_timeout(id)


## ENet drops a silent peer after PEER_TIMEOUT_MS (instead of its default 30 s).
func _set_peer_timeout(id: int) -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet and enet.get_peer(id):
		enet.get_peer(id).set_timeout(32, PEER_TIMEOUT_MIN_MS, PEER_TIMEOUT_MS)


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server() or not _accepted.has(id):
		return
	_accepted.erase(id)
	if lobby_open:
		_seats.erase(id)
		_seat_order.erase(id)
		_lobby_changed()
	else:
		_drop_seat(id)


func _on_connected_to_server() -> void:
	status.emit("Connected. Joining the party...")
	_set_peer_timeout(1)   # notice a host that vanished (crash, cable) in ~12 s
	my_peer_id = multiplayer.get_unique_id()
	var hello := {"name": _join_name, "proto": PROTOCOL, "version": my_version(), "hero": _join_choice, "client": client_id()}
	_rpc_hello.rpc_id(1, hello)
	_count(1, "out", _size(hello))


func _on_server_disconnected() -> void:
	var reason := _reject_reason
	if reason == "":
		reason = "The host closed the game (or the connection dropped)." if _has_joined or _in_lobby else "The host hung up before we could join."
	_end_session.call_deferred(reason)


# --- RPCs ------------------------------------------------------------------------------

## Untyped on purpose: an older copy sends just a name, and gets a readable refusal.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello(info: Variant) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	_count(sender, "in", _size(info))
	if _accepted.has(sender):
		return
	var player_name := str(info.get("name", "")).strip_edges().left(24) if typeof(info) == TYPE_DICTIONARY else ""
	var key := seat_key(info)
	var claim := _claim_for(key, player_name) if typeof(info) == TYPE_DICTIONARY else ""
	# a returning friend takes back a seat that is already counted: never "full"
	var problem := hello_problem(info, PROTOCOL, my_version(), party_size() if claim == "" or claim == HELD else 0, GameData.balance.max_party)
	if problem == "" and claim == HELD:
		problem = "A hero named %s is kept for the friend who played them on another computer. Join under another name." % player_name
	if problem != "":
		_reject(sender, problem)
		return
	_accepted[sender] = player_name
	_peer_keys[sender] = key
	if lobby_open:   # 0.10.0 T2: a seat at the table; the hero comes when the host starts
		for p in _seat_order.duplicate():   # the same install back for the same saved hero: its old seat goes
			if claim != "" and str(_seats[p]["claim"]) == claim:
				_seats.erase(p)
				_seat_order.erase(p)
				_accepted.erase(p)
				if multiplayer.get_peers().has(p):
					multiplayer.multiplayer_peer.disconnect_peer(p)
		_seats[sender] = {"name": player_name, "hero": hello_choice(info), "ready": false, "claim": claim}
		_seat_order.append(sender)
		_lobby_changed()
		return
	if claim != "":
		_reclaim(claim, sender)
	else:
		GameState.add_player(player_name, sender, hello_choice(info))
	var snap := GameState.to_snapshot(true)
	_rpc_snapshot.rpc_id(sender, snap)
	var bytes := _size(snap)
	_count(sender, "out", bytes)
	_count(sender, "snapshots", 1)
	_count_snapshot(bytes)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_intent(intent: Dictionary) -> void:
	if is_hosting():
		_count(multiplayer.get_remote_sender_id(), "in", _size(intent))
		_count(multiplayer.get_remote_sender_id(), "intents_in", 1)
	if is_hosting() and not lobby_open and _accepted.has(multiplayer.get_remote_sender_id()):
		GameState.handle_intent(multiplayer.get_remote_sender_id(), intent)


@rpc("authority", "call_remote", "reliable")
func _rpc_rejected(reason: String) -> void:
	_count(1, "in", _size(reason))
	_reject_reason = str(reason).left(300)
	_end_session.call_deferred(_reject_reason)


@rpc("authority", "call_remote", "reliable")
func _rpc_snapshot(snapshot: Dictionary) -> void:
	var bytes := _size(snapshot)   # before apply_snapshot() can touch it
	_count(1, "in", bytes)
	_count(1, "snapshots", 1)
	_count_snapshot(bytes)
	GameState.apply_snapshot(snapshot, not _has_joined)
	if not _has_joined and snapshot.has("map"):
		_has_joined = true
		joined.emit()


# --- 0.10.0 T2: client id, seats, reconnect --------------------------------------------

## What _claim_for() says when a hero of that name is kept for someone else.
const HELD := "!"


## This install's id (16 random bytes as hex, kept in user://client_id; --client-id=X overrides it
## in debug builds). The hello carries it; the host keeps only its SHA-256 (seat_key()).
func client_id() -> String:
	if client_id_override != "":
		return client_id_override
	if _client_id == "":
		_client_id = load_client_id()
	return _client_id


static func load_client_id(path: String = CLIENT_ID_PATH) -> String:
	var have := _read_client_id(path)
	if have != "":
		return have
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return Crypto.new().generate_random_bytes(16).hex_encode()   # can't keep one: a new id each run
	f.store_string(Crypto.new().generate_random_bytes(16).hex_encode())
	f.close()
	return _read_client_id(path)   # read back: two copies started at once end up with the same id


static func _read_client_id(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var s := f.get_as_text().strip_edges()
	f.close()
	return s if valid_client_id(s) else ""


static func valid_client_id(v: Variant) -> bool:
	if typeof(v) != TYPE_STRING or v.length() < 16 or v.length() > 64:
		return false
	return RegEx.create_from_string("^[0-9a-fA-F]+$").search(v) != null


## The key a hello's client id gives its seat: its SHA-256, or "" (no id: no seat to come back to).
static func seat_key(info: Variant) -> String:
	if typeof(info) != TYPE_DICTIONARY or not valid_client_id(info.get("client")):
		return ""
	return str(info["client"]).to_lower().sha256_text()


## Host: the seat key that may reclaim hero `id`: its friend's (owner a friend's peer), a saved
## hero's (owner 0, from the save's seats), never one of the host's own heroes (owner 1).
func hero_key(id: String) -> String:
	if not GameState.players.has(id):
		return ""
	var owner := int(GameState.players[id]["owner"])
	if owner == 1:
		return ""
	if owner == 0:
		return str(_saved_keys.get(id, ""))
	return str(_peer_keys.get(owner, ""))


## Host: the hero a hello with seat key `key` and name `player_name` takes back, "" (none: a new
## hero) or HELD (a hero of that name is kept for another computer: refused). In a game: a hero
## of that name whose key matches (away, or its old connection still open); HELD if one of that
## name is away under another key. In a lobby that continues a save: the saved heroes.
func _claim_for(key: String, player_name: String) -> String:
	var held := false
	for e in _claimables():
		if str(e["name"]) != player_name or str(e["key"]) == "":
			continue
		if key != "" and str(e["key"]) == key:
			return str(e["id"])
		if e["held"]:
			held = true
	return HELD if held else ""


## [{id, name, key, held}]: the heroes that may be claimed now (held: kept for its own friend).
func _claimables() -> Array:
	var out: Array = []
	if lobby_open:
		if lobby_resume.is_empty():
			return out
		var seats := saved_seats(lobby_resume)
		var heroes: Dictionary = lobby_resume["state"]["players"]
		for id in seats:
			if heroes.has(id):
				out.append({"id": id, "name": str(heroes[id].get("name", "")), "key": str(seats[id]["key"]), "held": true})
		return out
	for id in GameState.player_order:
		var h: Dictionary = GameState.players[id]
		out.append({"id": id, "name": str(h["name"]), "key": hero_key(id), "held": h.get("away", false)})
	return out


## Host, in a game: friend `sender` takes back hero `id` (the same XP, items, HP and conditions).
## If that friend's old connection is still open (their game died a moment ago and the host
## hasn't noticed yet), it is closed now: the same install, the same name.
func _reclaim(id: String, sender: int) -> void:
	var old := int(GameState.players[id]["owner"])
	if old != sender and old > 1 and _accepted.has(old):
		_accepted.erase(old)
		if multiplayer.get_peers().has(old):
			multiplayer.multiplayer_peer.disconnect_peer(old)
	_away_since.erase(id)
	GameState.seat(id, sender, false)
	seat_changed.emit(id, sender, false)


## Host: friend `peer` is gone. Their heroes stay "away" for away_minutes (a seat key to come
## back with), or leave the party at once (away_minutes 0, or a friend with no client id).
func _drop_seat(peer: int) -> void:
	var mine: Array = GameState.player_order.filter(func(id): return int(GameState.players[id]["owner"]) == peer)
	if away_minutes <= 0.0 or mine.is_empty() or str(_peer_keys.get(peer, "")) == "":
		GameState.remove_players_of(peer)
		return
	for id in mine:
		_away_since[id] = Time.get_ticks_msec()
		GameState.seat(id, peer, true)
		seat_changed.emit(id, peer, true)


## Host, every frame of a game: seats whose time is up leave the party; an away hero whose turn
## it is in a fight gets it passed (away_mode "pass") or played by the host's bot ("bot").
func _host_seats_tick(delta: float) -> void:
	expire_away(Time.get_ticks_msec())
	_away_clock += delta
	if _away_clock < AWAY_STEP_S:
		return
	_away_clock = 0.0
	drive_away()


## Host: drops every away seat older than away_minutes at time `now` (msec). Returns how many.
func expire_away(now: int) -> int:
	var n := 0
	for id in _away_since.keys():
		if now - int(_away_since[id]) < int(away_minutes * 60000.0):
			continue
		_away_since.erase(id)
		if GameState.players.has(id) and GameState.players[id].get("away", false):
			var owner := int(GameState.players[id]["owner"])
			if owner > 1:
				status.emit("%s did not come back in time; their hero leaves the party." % GameState.players[id]["name"])
				GameState.remove_players_of(owner)
				n += 1
	return n


## Host: one step of an away hero's turn in a fight, if it is one's: an end_turn ("pass"), or
## the sensible bot's next intent ("bot"; an intent that changes nothing ends the turn, and so
## does the AWAY_STEPS_MAX-th). Sent as peer 1, which may act for away heroes. True if it acted.
func drive_away() -> bool:
	if GameState.mode != "combat" or GameState.game_over:
		return false
	var cur := GameState.current_actor()
	if not GameState.players.has(cur) or not GameState.players[cur].get("away", false):
		return false
	var turn := "%d/%s" % [GameState.round_num, cur]
	if turn != _away_turn:
		_away_turn = turn
		_away_steps = 0
	_away_steps += 1
	var end := {"type": "end_turn", "actor": cur}
	if away_mode != "bot" or _away_steps > AWAY_STEPS_MAX:
		GameState.handle_intent(1, end)
		away_turns += 1 if GameState.current_actor() != cur or GameState.mode != "combat" else 0
		return true
	if _away_bot == null:
		_away_bot = Playtest.new()
	var intent: Dictionary = _away_bot._combat_intent(GameState.players[cur])
	var before := [GameState.event_seq, GameState.log_seq]
	GameState.handle_intent(1, intent)
	if [GameState.event_seq, GameState.log_seq] == before and GameState.current_actor() == cur:
		GameState.handle_intent(1, end)
	away_turns += 1 if GameState.current_actor() != cur or GameState.mode != "combat" else 0
	return true


## Host: {hero id: {key, name}} for every hero a friend may come back for (SaveGame extra.seats).
func save_seats() -> Dictionary:
	var out := {}
	for id in GameState.player_order:
		var k := hero_key(id)
		if k != "":
			out[id] = {"key": k, "name": str(GameState.players[id]["name"])}
	return out


## The seats of a save (SaveGame.read()["data"]): {hero id: {key, name}}, only well-formed ones
## (a save without any, from before 0.10.0, is a party of the host's own heroes).
static func saved_seats(data: Dictionary) -> Dictionary:
	var out := {}
	var extra = data.get("extra", {})
	var seats = extra.get("seats", {}) if typeof(extra) == TYPE_DICTIONARY else {}
	if typeof(seats) != TYPE_DICTIONARY:
		return out
	for id in seats:
		var e = seats[id]
		if typeof(id) == TYPE_STRING and typeof(e) == TYPE_DICTIONARY and typeof(e.get("key")) == TYPE_STRING and str(e["key"]).length() == 64:
			out[id] = {"key": str(e["key"]), "name": str(e.get("name", "")).left(24)}
	return out


func _reset_seats() -> void:
	lobby_open = false
	lobby_resume = {}
	lobby_slot = ""
	lobby = {}
	host_seats = []
	_seats.clear()
	_seat_order.clear()
	_in_lobby = false
	_peer_keys.clear()
	_saved_keys.clear()
	_away_since.clear()
	_away_turn = ""


# --- 0.10.0 T2: the lobby ---------------------------------------------------------------

## Heroes the party would have: in a lobby, the host's, the friends' seats (and a continued
## save's heroes no seat claims); in a game, the party.
func party_size() -> int:
	if not lobby_open:
		return GameState.player_order.size()
	var n := host_seats.size() + _seats.size()
	if not lobby_resume.is_empty():   # the save's whole party, and a new hero for each seat that claims none
		n = (lobby_resume["state"]["player_order"] as Array).size()
		for p in _seats:
			if str(_seats[p]["claim"]) == "":
				n += 1
	return n


## Host: opens the lobby (after host()): `heroes` are the host's own [{name, hero}], `options`
## the delve's (lobby_options), `resume` a save to continue (SaveGame.read()["data"]) or {}.
func open_lobby(heroes: Array, options: Dictionary, resume: Dictionary = {}, slot: String = "") -> void:
	lobby_open = true
	host_seats = heroes.duplicate(true)
	if not resume.is_empty():   # continuing a save: the host's heroes are the saved heroes no friend sat in
		host_seats = []
		var keyed := saved_seats(resume)
		for id in resume["state"]["player_order"]:
			if not keyed.has(id):
				var h: Dictionary = resume["state"]["players"][id]
				host_seats.append({"name": str(h["name"]), "hero": choice_of(h)})
	lobby_options = options.duplicate()
	away_mode = str(lobby_options.get("away", away_mode)) if str(lobby_options.get("away", "")) in AWAY_MODES else away_mode
	lobby_options["away"] = away_mode
	lobby_resume = resume
	lobby_slot = slot
	_seats.clear()
	_seat_order.clear()
	_lobby_changed()


## Host: changes one of the delve's options; everyone's lobby shows it. False if not allowed.
func set_lobby_option(key: String, value: String) -> bool:
	if not lobby_open:
		return false
	if key == "away":
		if not value in AWAY_MODES:
			return false
		away_mode = value
	elif LobbyScreen.OPTIONS.has(key):
		if not LobbyScreen.option_ids(key).has(value):
			return false
	elif key == "difficulty_note":   # 0.10.0: the difficulty in words (main._difficulty_note), shown to everyone
		value = value.strip_edges().left(120)
	elif not key in ["world", "gm"]:
		return false
	lobby_options[key] = value
	_lobby_changed()
	return true


## Host, 0.10.0 (chat in the lobby, T3's Chatter): the friends sitting at the open table.
func lobby_peers() -> Array:
	return _seat_order.duplicate() if lobby_open else []


## Host: the name a peer has at the open table (its seat's hero, the host's first hero), or "".
func lobby_name_of(peer: int) -> String:
	if not lobby_open:
		return ""
	if peer == 1:
		return str(host_seats[0]["name"]) if not host_seats.is_empty() else _host_name
	return str(_seats[peer]["name"]) if _seats.has(peer) else ""


## Friend: ready or not; the host's lobby shows it to everyone.
func set_ready(on: bool) -> void:
	if _in_lobby and not _has_joined and is_online():
		_rpc_ready.rpc_id(1, on)
		_count(1, "out", _size(on))


## Host: the names of the seats that aren't ready (the host's own heroes always are).
func lobby_missing() -> Array:
	var out: Array = []
	for p in _seat_order:
		if not _seats[p]["ready"]:
			out.append(str(_seats[p]["name"]))
	return out


func can_start() -> bool:
	return lobby_open and lobby_missing().is_empty()


## Host: the party for GameState.new_game_with_party(): the host's heroes, then each seat in order.
func lobby_party() -> Array:
	var out: Array = []
	for h in host_seats:
		out.append({"name": str(h["name"]), "owner": 1, "choice": h["hero"]})
	for p in _seat_order:
		out.append({"name": str(_seats[p]["name"]), "owner": p, "choice": _seats[p]["hero"]})
	return out


## Host: the lobby is over (the delve starts now); the next snapshot carries the map to everyone.
func close_lobby() -> void:
	lobby_open = false
	_last_map_sent = -1
	_dirty = true
	lobby = {}
	lobby_changed.emit({})


## Host: starts the continued save of the lobby: loads it, gives each claimed hero back to its
## friend, keeps the others away (owner 0: their turns pass or the host's bot plays them, until
## their friend comes back), and adds a new hero for each seat that claims none. "" or an error.
func start_resumed() -> String:
	var data := lobby_resume
	var claims := {}   # hero id -> peer
	var newcomers: Array = []
	for p in _seat_order:
		if str(_seats[p]["claim"]) != "":
			claims[str(_seats[p]["claim"])] = p
		else:
			newcomers.append(p)
	var seats_now := _seats.duplicate(true)
	close_lobby()
	var err := GameState.load_save(data["state"], 1)
	if err != "":
		return err
	var seats := saved_seats(data)
	_saved_keys = {}
	for id in GameState.player_order.duplicate():
		if not seats.has(id):
			continue   # the host's own hero
		_saved_keys[id] = seats[id]["key"]
		if claims.has(id):
			GameState.seat(id, int(claims[id]), false)
			seat_changed.emit(id, int(claims[id]), false)
		else:
			GameState.seat(id, 0, true)
			seat_changed.emit(id, 0, true)
	for p in newcomers:
		GameState.add_player(str(seats_now[p]["name"]), p, seats_now[p]["hero"])
	lobby_resume = {}
	return ""


## The lobby as everyone sees it: {seats: [{name, hero, ready, host, peer, claim: {id, name,
## title, level} or {}}], options, resume: {slot, level, world, saved_at, party: [{id, name,
## title, level, claimed ("host", a seat's name, or "" while awaited), hero}]} or {}, host_name}. The host's heroes come first.
func lobby_view() -> Dictionary:
	var seats: Array = []
	for h in host_seats:
		seats.append({"name": str(h["name"]), "hero": h["hero"], "ready": true, "host": true, "peer": 1, "claim": {}})
	var saved: Dictionary = lobby_resume["state"]["players"] if not lobby_resume.is_empty() else {}
	var claimed := {}
	for p in _seat_order:
		var s: Dictionary = _seats[p]
		var claim := {}
		var cid := str(s["claim"])
		if cid != "" and saved.has(cid):
			claim = {"id": cid, "name": str(saved[cid]["name"]), "title": Character.title(saved[cid]), "level": int(saved[cid].get("level", 1))}
			claimed[cid] = str(s["name"])
		seats.append({"name": str(s["name"]), "hero": _seat_hero(s, saved), "ready": bool(s["ready"]), "host": false, "peer": p, "claim": claim})
	var resume := {}
	if not lobby_resume.is_empty():
		var party: Array = []
		var keyed := saved_seats(lobby_resume)
		for id in lobby_resume["state"]["player_order"]:
			var h: Dictionary = saved[id]
			party.append({"id": id, "name": str(h["name"]), "title": Character.title(h), "level": int(h.get("level", 1)),
				"claimed": str(claimed.get(id, "")) if keyed.has(id) else "host", "hero": choice_of(h)})
		var st: Dictionary = lobby_resume["state"]
		resume = {"slot": lobby_slot, "level": int(st.get("level", 0)) + 1, "world": str(st.get("setting", "")),
			"saved_at": str(lobby_resume.get("saved_at", "")), "party": party,
			# 0.10.0: a saved delve keeps its run length (T1) and difficulty (T4); the lobby shows them
			"run_length": str(st.get("run_length", "")), "difficulty": str(st.get("difficulty", {}).get("id", Difficulty.STANDARD)) if typeof(st.get("difficulty")) == TYPE_DICTIONARY else Difficulty.STANDARD,
			"difficulty_note": Difficulty.describe(Difficulty.resolve(st.get("difficulty", Difficulty.STANDARD)))}
	return {"seats": seats, "options": lobby_options.duplicate(), "resume": resume, "host_name": _host_name}


## A seat's hero as the lobby shows it: the saved hero it claims (class, species, background,
## build and looks), else the hero its hello asked for.
static func _seat_hero(seat: Dictionary, saved: Dictionary) -> Dictionary:
	var cid := str(seat["claim"])
	if cid == "" or not saved.has(cid):
		return seat["hero"]
	return choice_of(saved[cid])


## The choice a hero was built from (class, species, background, any hand-picked build, looks),
## for a card that shows it (the lobby's, for a saved hero).
static func choice_of(h: Dictionary) -> Dictionary:
	var picked: Dictionary = h["choice"] if typeof(h.get("choice")) == TYPE_DICTIONARY else {}
	return Character.choice(picked.merged({"class": h.get("class_id", ""), "species": h.get("species", ""),
		"background": h.get("background", ""), "looks": h.get("looks", {})}, true))


## SHA-256 of a lobby view's seats, options and resume (every peer's cards agree when equal).
static func lobby_hash(view: Dictionary) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(GameState._canonical([view.get("seats", []), view.get("options", {}), view.get("resume", {})])))
	return ctx.finish().hex_encode()


func _lobby_changed() -> void:
	lobby = lobby_view()
	for p in _seat_order:
		_rpc_lobby.rpc_id(p, lobby)
		_count(p, "out", _size(lobby))
	lobby_changed.emit(lobby)


@rpc("authority", "call_remote", "reliable")
func _rpc_lobby(view: Dictionary) -> void:
	_count(1, "in", _size(view))
	if _has_joined:
		return   # the delve has started: snapshots from now on
	lobby = view
	if not _in_lobby:
		_in_lobby = true
		status.emit("At the table. Waiting for the host to start the delve.")
		lobby_entered.emit()
	lobby_changed.emit(view)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_ready(on: bool) -> void:
	var sender := multiplayer.get_remote_sender_id()
	_count(sender, "in", _size(on))
	if lobby_open and _seats.has(sender) and _seats[sender]["ready"] != on:
		_seats[sender]["ready"] = on
		_lobby_changed()
