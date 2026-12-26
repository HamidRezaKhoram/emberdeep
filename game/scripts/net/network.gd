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

const GAME_PORT := 24565             # default; the host's port comes from settings ([net] port)
const DISCOVERY_PORT := 24566
## ENet connection slots. More than the largest party (GameData.balance.max_party, at
## most 8) so a peer beyond it can still connect and be told why it can't join.
const MAX_CONNECTIONS := 10
const PROTOCOL := "emberdeep/9"   # 3: hello carries the hero choice; heroes have class, species, background. 4: short rests (intent rest, heroes carry hit_die and hit_dice); snapshots carry the world (setting, secrets_known). 5: combat choices (intents ranged, second_wind, disengage; heroes carry has_bonus_action, has_reaction, disengaged, sneak_used, second_wind; creatures has_reaction, ranged; events ranged_attack, opportunity_attack, save, second_wind, disengage). 6, three changes: hand-picked heroes (the hello's hero carries a build: method, scores, increase, skills, species_skills, feat, feat_skills, expertise, equipment; Character.choice() clamps each; heroes built from one carry it as "choice"); hero levels (heroes carry xp, action_surge, channel_divinity, attacks_left, steady_aim; intents action_surge, dash, steady_aim, divine_spark; events xp, level_up, action_surge, dash, steady_aim, divine_spark, uncanny_dodge, feature_back); doors and dungeon levels (intents search, descend; tiles 6-9 for locked, trapped, found-secret doors and stairs; the map carries level and stairs and leaves out what the party hasn't found; snapshots carry level; events noise, door_locked, lock_picked, door_forced, trap_triggered, trap_found, trap_disarmed, secret_found, secret_hinted, search, descend, descend_wait). 7 (0.8.0 T1): conditions (heroes and creatures may carry `conditions`, [{id, source: {id, name}, duration}]; heroes carry save_proficiencies, damage_type, resistances; creatures' ranged attacks carry damage_type; events condition_on, condition_off, condition_save, condition_immune; death_save may carry damage); 7 also (0.8.0 T3): creature traits and class features (intents help, shove, turn_undead, preserve_life, escape; the hello's hero may carry a build's style and order; heroes carry vex, help_check, stench_safe, conditions; creatures helped, sapped, slowed, surprised, turned_by, grappling, conditions; snapshots carry traits_seen; events trait, mastery, help, shove, turn_undead, preserve_life, escape, rider_save, surprised); 7 also spells (0.8.0 T2): intents cast, long_rest, prepare, end_concentration, break_free, spell_options; the hello's hero may carry cantrips, spellbook, spells (Spellcasting.clamp_choice()); casters carry cantrips, prepared, spellbook, slots, concentration, arcane_recovery, can_prepare, and any creature spell_effects; events spell_cast, spell_hit, spell_effect, concentration, concentration_save, arcane_recovery, long_rest, teleported, prepared, spirit_weapon. 8 (0.9.0 T5): species and looks (the hello's hero must carry looks {skin, hair, hair_style, beard, mark, cloak, height}, every part a known id of data/rules/looks.json, or the host refuses the hello: GameState.join_problem(); the hero may carry ancestry; heroes carry looks, and Goliaths ancestry_used, Orcs rush_used, relentless_used, temp_hp; event species_trait). 9 (0.10.0), from each track: T1 the delve's shape (snapshots carry `run` {length, state} in a run with a goal and `threat` once the clock moves; the map's rooms may carry `lair`; the hello's hero may carry a lair's `title`, Run.clean_title(); heroes may carry `title`; events lair_woke, lair_felled, delve_won, delve_over, delve_closing, haven; door_open may carry lair); T4 talk instead of fight and difficulty (intent parley {actor, target?, skill?}; snapshots may carry difficulty {id, values} and parley {group: failed|refused}; events parley, mercy; the GM hears hero_down)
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
## Tests only (main.gd --bad-looks=missing|unknown|extra, scripts/net-scenarios.sh "looks"):
## join() spoils its hello's looks so the host must refuse it. "" in play.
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


## Every player input goes through here, wherever the player is sitting.
func send_intent(intent: Dictionary) -> void:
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
	if _dirty and is_hosting():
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
	if _client_active and not _has_joined and Time.get_ticks_msec() > _connect_deadline:
		_end_session("Timed out. " + _unreachable_text())
	if _beacon:
		_beacon_clock += delta
		if _beacon_clock >= 1.0:
			_beacon_clock = 0.0
			var info := {"proto": PROTOCOL, "version": my_version(), "name": _host_name, "port": port,
				"players": GameState.player_order.size(), "max": GameData.balance.max_party}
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
	if multiplayer.is_server() and _accepted.has(id):
		_accepted.erase(id)
		GameState.remove_players_of(id)


func _on_connected_to_server() -> void:
	status.emit("Connected. Joining the party...")
	_set_peer_timeout(1)   # notice a host that vanished (crash, cable) in ~12 s
	my_peer_id = multiplayer.get_unique_id()
	var hello := {"name": _join_name, "proto": PROTOCOL, "version": my_version(), "hero": _join_choice}
	_rpc_hello.rpc_id(1, hello)
	_count(1, "out", _size(hello))


func _on_server_disconnected() -> void:
	var reason := _reject_reason
	if reason == "":
		reason = "The host closed the game (or the connection dropped)." if _has_joined else "The host hung up before we could join."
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
	var problem := hello_problem(info, PROTOCOL, my_version(), GameState.player_order.size(), GameData.balance.max_party)
	if problem != "":
		_reject(sender, problem)
		return
	var player_name := str(info.get("name", "")).strip_edges().left(24)
	_accepted[sender] = player_name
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
	if is_hosting() and _accepted.has(multiplayer.get_remote_sender_id()):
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
