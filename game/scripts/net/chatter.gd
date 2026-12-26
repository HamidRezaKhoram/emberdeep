extends Node
## Chat and pings between players (autoload "Chatter"; ROADMAP 0.10.0 T3; docs/NETWORKING.md
## "Chat and pings").
##
## Talk at the table, not to the game master: nothing here is a game intent. Chat lines and
## pings never go through GameState.handle_intent(), are never recorded (so replays are the
## same with or without them), never reach the GM (no gm_event, nothing in the game's log, so
## the GM's prompt, world memory and the storyteller never see a word) and are not saved.
##
## Online, a friend sends its line or ping to the host (`_rpc_say`, `_rpc_ping`); the host
## checks it (an accepted peer, the length, the kind, the square, the rate limit) and sends it
## to every accepted peer and shows it itself (`_rpc_chat`, `_rpc_pinged`); a refusal goes back
## to the sender alone (`_rpc_refused`). Friends never talk to each other directly (the host
## does not relay RPCs, NETWORKING.md). The host's own lines go through the same checks.
## Offline (solo, hot-seat) a line is a note on this screen and a ping is drawn here.
##
## Its own node and RPCs, so network.gd (the handshake and the game's traffic) stays as it is.
## T2's lobby hosts the same chat before the game starts (main._build_lobby_chat():
## ChatPanel.build_into(lobby.chat_slot)); its seated friends may chat and hear it
## (Net.lobby_peers()) under their seats' names (Net.lobby_name_of()), and the lines carry into
## the game (the same session, the same history).

## A chat line arrived (or a hot-seat note was written): {peer, name, color, text, kind, seq}.
## `kind` is "chat" (online), "note" (hot-seat, this screen only) or "system" (a refusal).
## `color` is a hero colour index (Palette.hero()), or -1 for none.
signal message(msg: Dictionary)
## A ping to draw: {peer, name, color, kind, pos: Vector2i, level, seq}.
signal pinged(ping: Dictionary)

const MAX_LEN := 200              # characters a chat line keeps (the host trims; the box stops there too)
const CHAT_BURST := 5             # chat lines per peer ...
const CHAT_WINDOW_MS := 10000     # ... in this sliding window
const PING_BURST := 3             # pings per peer ...
const PING_WINDOW_MS := 5000      # ... in this sliding window (ROADMAP: "3 per 5 s per player")
const HISTORY := 100              # lines kept (the chat tab, and the lobby's panel carried into the game)
## The kinds of ping, in the order the ping mode offers them (scripts/view/pings.gd draws them).
const KINDS := ["foe", "open", "go", "help", "careful"]
const KIND_WORDS := {"foe": "This foe", "open": "Open here", "go": "Go here", "help": "Help me", "careful": "Careful"}

var history: Array = []           # the last HISTORY messages, oldest first
var seq := 0                      # messages and pings shown on this machine
## Host: peer id -> Array of the ticks (ms) of its recent lines / pings (the rate limit's window).
var _said: Dictionary = {}
var _pings: Dictionary = {}
var _session := 0                 # the multiplayer peer's instance id: a new session starts a new chat

## Hooks (tests, and T2's lobby). Each is a Callable; an empty one means the default.
## peer_allowed(id) -> bool: may this peer chat and ping (default: it passed the hello).
var peer_allowed := Callable()
## recipients() -> Array of peer ids that get every line and ping (default: the accepted peers).
var recipients := Callable()
## name_of(id) -> String and color_of(id) -> int (default: the first hero that peer owns).
var name_of := Callable()
var color_of := Callable()
## now_ms() -> int: the clock of the rate limit (tests make time pass; default Time.get_ticks_msec).
var now_ms := Callable()
## Counts for tests and the net scenarios (host side): lines and pings let through and refused.
var stats := {"chat_sent": 0, "chat_refused": 0, "ping_sent": 0, "ping_refused": 0, "chat_in": 0, "ping_in": 0}


func _ready() -> void:
	multiplayer.peer_disconnected.connect(func(id: int):
		_said.erase(id)
		_pings.erase(id))


# --- what the UI calls ------------------------------------------------------------------

## Says `text` to the table. Online: to the host, who passes it on; offline: a note on this
## screen in the name `as_name` (hot-seat: the acting hero). Returns "" or why it was not sent
## (empty, too fast: the host also checks).
func say(text: String, as_name: String = "") -> String:
	_check_session()
	var t := clean(text)
	if t.is_empty():
		return "empty"
	if not _online():
		var c := _local_color(as_name)
		_show({"peer": 1, "name": as_name if as_name != "" else "Note", "color": c, "text": t, "kind": "note"})
		return ""
	if _hosting():
		return _host_say(1, t)
	_rpc_say.rpc_id(1, t)
	return ""


## Pings square `pos` with `kind` (one of KINDS). Online it goes through the host (rate limited);
## offline it is drawn here at once. Returns "" or why not.
func ping(kind: String, pos: Vector2i, as_name: String = "") -> String:
	_check_session()
	if not kind in KINDS:
		return "kind"
	if GameState.dungeon == null or not GameState.dungeon.revealed.has(pos):
		return "unseen"
	if not _online():
		_show_ping({"peer": 1, "name": as_name, "color": _local_color(as_name), "kind": kind, "pos": pos, "level": GameState.dungeon_level})
		return ""
	if _hosting():
		return _host_ping(1, kind, pos.x, pos.y)
	_rpc_ping.rpc_id(1, kind, pos.x, pos.y)
	return ""


## Forgets the chat and the rate limits (a new session; tests).
func reset() -> void:
	history.clear()
	_said.clear()
	_pings.clear()
	for k in stats:
		stats[k] = 0


## A line as it may be shown: one line, no control characters, at most MAX_LEN characters.
static func clean(text: Variant) -> String:
	var s := (str(text) if typeof(text) == TYPE_STRING else "").left(MAX_LEN * 2)
	var out := ""
	for i in s.length():
		var c := s.unicode_at(i)
		out += " " if c < 32 or c == 127 else s[i]
	return out.strip_edges().left(MAX_LEN)


## Whether a peer that has used `stamps` (ticks in ms, oldest first) may send one more now,
## at most `burst` in `window_ms`. Drops the ticks that left the window. Pure, for tests.
static func allow(stamps: Array, now: int, burst: int, window_ms: int) -> bool:
	while not stamps.is_empty() and now - int(stamps[0]) >= window_ms:
		stamps.pop_front()
	if stamps.size() >= burst:
		return false
	stamps.append(now)
	return true


# --- the host's checks -------------------------------------------------------------------

func _host_say(sender: int, text: String) -> String:
	stats["chat_in"] += 1
	if not _may(sender):
		stats["chat_refused"] += 1
		return "not in the game"
	var t := clean(text)
	if t.is_empty():
		stats["chat_refused"] += 1
		return "empty"
	if not allow(_said.get_or_add(sender, []), _now(), CHAT_BURST, CHAT_WINDOW_MS):
		stats["chat_refused"] += 1
		_refuse(sender, "chat", "Slow down: at most %d lines in %d seconds." % [CHAT_BURST, CHAT_WINDOW_MS / 1000])
		return "rate"
	stats["chat_sent"] += 1
	var msg := {"peer": sender, "name": _name(sender), "color": _color(sender), "text": t, "kind": "chat"}
	for id in _recipients():
		if id != 1:
			_rpc_chat.rpc_id(id, msg)
	_show(msg)
	return ""


func _host_ping(sender: int, kind: Variant, x: Variant, y: Variant) -> String:
	stats["ping_in"] += 1
	if not _may(sender) or typeof(kind) != TYPE_STRING or not kind in KINDS or typeof(x) != TYPE_INT or typeof(y) != TYPE_INT:
		stats["ping_refused"] += 1
		return "bad"
	var d := GameState.dungeon
	if d == null or not d.revealed.has(Vector2i(x, y)):
		stats["ping_refused"] += 1
		return "not a square the party has seen"
	if not allow(_pings.get_or_add(sender, []), _now(), PING_BURST, PING_WINDOW_MS):
		stats["ping_refused"] += 1
		_refuse(sender, "ping", "Slow down: at most %d pings in %d seconds." % [PING_BURST, PING_WINDOW_MS / 1000])
		return "rate"
	stats["ping_sent"] += 1
	var p := {"peer": sender, "name": _name(sender), "color": _color(sender), "kind": kind, "x": x, "y": y, "level": GameState.dungeon_level}
	for id in _recipients():
		if id != 1:
			_rpc_pinged.rpc_id(id, p)
	_show_ping(_ping_of(p))
	return ""


func _refuse(sender: int, what: String, reason: String) -> void:
	if sender == 1:
		_show({"peer": 0, "name": "", "color": -1, "text": reason, "kind": "system", "about": what})
	elif multiplayer.get_peers().has(sender):
		_rpc_refused.rpc_id(sender, what, reason)


# --- RPCs (Chatter's own; PROTOCOL emberdeep/9) --------------------------------------------

## Friend -> host: a chat line.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_say(text: Variant) -> void:
	if _hosting():
		_host_say(multiplayer.get_remote_sender_id(), str(text) if typeof(text) == TYPE_STRING else "")


## Friend -> host: a ping of `kind` on square (x, y).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_ping(kind: Variant, x: Variant, y: Variant) -> void:
	if _hosting():
		_host_ping(multiplayer.get_remote_sender_id(), kind, x, y)


## Host -> friends: a line someone said (checked by the host).
@rpc("authority", "call_remote", "reliable")
func _rpc_chat(msg: Dictionary) -> void:
	_check_session()
	_show({"peer": int(msg.get("peer", 0)), "name": str(msg.get("name", "")).left(24), "color": int(msg.get("color", -1)),
		"text": clean(msg.get("text", "")), "kind": "chat"})


## Host -> friends: a ping to draw.
@rpc("authority", "call_remote", "reliable")
func _rpc_pinged(p: Dictionary) -> void:
	_check_session()
	if not str(p.get("kind", "")) in KINDS:
		return
	_show_ping(_ping_of(p))


## Host -> one friend: its line or ping was refused (the rate limit), in words.
@rpc("authority", "call_remote", "reliable")
func _rpc_refused(what: String, reason: String) -> void:
	_show({"peer": 0, "name": "", "color": -1, "text": clean(reason), "kind": "system", "about": str(what)})


# --- helpers --------------------------------------------------------------------------------

func _show(msg: Dictionary) -> void:
	seq += 1
	msg["seq"] = seq
	if msg["kind"] != "system":
		history.append(msg)
		while history.size() > HISTORY:
			history.pop_front()
	message.emit(msg)


func _show_ping(p: Dictionary) -> void:
	seq += 1
	p["seq"] = seq
	pinged.emit(p)


static func _ping_of(p: Dictionary) -> Dictionary:
	return {"peer": int(p.get("peer", 0)), "name": str(p.get("name", "")).left(24), "color": int(p.get("color", -1)),
		"kind": str(p.get("kind", "")), "pos": Vector2i(int(p.get("x", 0)), int(p.get("y", 0))), "level": int(p.get("level", 0))}


func _online() -> bool:
	return Net.is_online()


func _hosting() -> bool:
	return Net.is_hosting()


func _now() -> int:
	return int(now_ms.call()) if now_ms.is_valid() else Time.get_ticks_msec()


func _may(id: int) -> bool:
	if peer_allowed.is_valid():
		return bool(peer_allowed.call(id))
	return id == 1 or Net.accepted_peers().has(id) or Net.lobby_peers().has(id)   # 0.10.0: friends in T2's lobby too


func _recipients() -> Array:
	if recipients.is_valid():
		return recipients.call()
	var out: Array = Net.accepted_peers()
	for p in Net.lobby_peers():   # 0.10.0: the lobby's table hears its chat
		if not out.has(p):
			out.append(p)
	return out


## The name a peer chats under: the first hero it owns, else "Friend N".
func _name(id: int) -> String:
	if name_of.is_valid():
		return str(name_of.call(id)).left(24)
	var seat := Net.lobby_name_of(id)   # 0.10.0: while the lobby is open, the seat's name (not an older game's hero)
	if seat != "":
		return seat.left(24)
	for hid in GameState.player_order:
		if int(GameState.players[hid]["owner"]) == id:
			return str(GameState.players[hid]["name"])
	return "Host" if id == 1 else "Friend %d" % id


## The colour a peer chats in: its first hero's colour index (Palette.hero()), else -1.
func _color(id: int) -> int:
	if color_of.is_valid():
		return int(color_of.call(id))
	if Net.lobby_name_of(id) != "":
		return -1   # in the lobby nobody has a hero colour yet
	for hid in GameState.player_order:
		if int(GameState.players[hid]["owner"]) == id:
			return int(GameState.players[hid].get("color", -1))
	return -1


## Hot-seat: the colour of the hero who writes (by name), else the first hero's.
func _local_color(as_name: String) -> int:
	for hid in GameState.player_order:
		if str(GameState.players[hid]["name"]) == as_name:
			return int(GameState.players[hid].get("color", -1))
	return -1


## A new connection (hosting or joining again) starts a new chat.
func _check_session() -> void:
	var peer := multiplayer.multiplayer_peer
	var id := peer.get_instance_id() if peer != null and not (peer is OfflineMultiplayerPeer) else 0
	if id != _session:
		_session = id
		if id != 0:
			reset()
