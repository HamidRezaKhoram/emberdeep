class_name TableBot
extends Node
## Test-only: the table's side of the online bot scenarios (scripts/net-scenarios.sh chat_ping and
## spectate; docs/DEBUG.md). main.gd attaches one in debug builds when a flag below is given; it
## runs beside the usual bot (--bot) and prints its own lines, again whenever a count changes
## (the script reads the last one):
##
##   --chat-test[=N]     once the party has N heroes (default 3), says CHAT_LINES lines and makes
##                       PINGS pings at once (more than the host's rate limits let through), then
##                       counts what it hears from everyone:
##                       NETCHAT peer=P name=X sent=a/b pinged=c/d heard=Ann:5,Bob:5,Host:5
##                         pings=Ann:3,... refusals=R gm_chat=false recorded_chat=false logged_chat=false
##                       (the host's gm_chat, recorded_chat and logged_chat: whether any chat line
##                       is in the GM's history or story, the rules' recording or the game's log)
##                       NETCHATHOST chat_sent=.. chat_refused=.. ping_sent=.. ping_refused=..
##   --spectate-kill     host: turns on the dev op `god` at once (heroes take no damage), so the
##                       host's heroes stand all scenario: someone to watch, no wipe ending the
##                       delve, and its own `debug` intents never come from a downed hero; once
##                       a friend's hero is in, kills it with the dev op `kill` (both recorded,
##                       so the replay does too): NETKILL hero=hN peer=P dead=true standing=N
##                       and then NETSPECTATE role=host refused=N down_passed=M
##   --spectate-test     friend: once its hero is dead, counts what it sends and gets:
##                       NETSPECTATE role=friend dead=true spectating=true watching=hN focus=hN
##                         intents_out_after=0 snapshots_after=S cheats=C pinged=1
##   --spectate-cheat    friend, with --spectate-test: also sends rules intents for its dead hero
##                       straight through the RPC (as a modified client would): the host must refuse

const CHAT_LINES := 8
const PINGS := 5
const TOKEN := "tablechat-"

var main: Node
var chat_party := 0
var kill := false
var watch := false
var cheat := false
var heard: Dictionary = {}      # name -> chat lines heard
var pinged_from: Dictionary = {}
var refusals := 0
var sent := [0, 0]              # chat lines said / tried
var pings_sent := [0, 0]
var _dirty := true


static func attach(m: Node, args: PackedStringArray) -> TableBot:
	var b := TableBot.new()
	for a in args:
		if a == "--chat-test":
			b.chat_party = 3
		elif a.begins_with("--chat-test="):
			b.chat_party = maxi(1, a.trim_prefix("--chat-test=").to_int())
		elif a == "--spectate-kill":
			b.kill = true
		elif a == "--spectate-test":
			b.watch = true
		elif a == "--spectate-cheat":
			b.cheat = true
	if b.chat_party == 0 and not b.kill and not b.watch:
		b.free()
		return null
	b.main = m
	m.add_child(b)
	return b


func _ready() -> void:
	Chatter.message.connect(_on_message)
	Chatter.pinged.connect(_on_ping)
	_run.call_deferred()


func _on_message(m: Dictionary) -> void:
	if m["kind"] == "system":
		refusals += 1
	elif TOKEN in str(m["text"]):
		heard[str(m["name"])] = int(heard.get(str(m["name"]), 0)) + 1
	_dirty = true


func _on_ping(p: Dictionary) -> void:
	pinged_from[str(p["name"])] = int(pinged_from.get(str(p["name"]), 0)) + 1
	_dirty = true


func _run() -> void:
	var tree := get_tree()
	var until := Time.get_ticks_msec() + 60000
	while not main.in_game and Time.get_ticks_msec() < until:
		await tree.create_timer(0.1).timeout
	_report_loop()
	if chat_party > 0:
		await _chat()
	if kill:
		await _kill()
	if watch:
		await _watch()


func _report_loop() -> void:
	while is_inside_tree():
		if _dirty:
			_dirty = false
			_print()
		await get_tree().create_timer(0.25).timeout


func _me() -> String:
	for id in GameState.player_order:
		if int(GameState.players[id]["owner"]) == Net.local_peer_id():
			return id
	return ""


func _chat() -> void:
	var tree := get_tree()
	var until := Time.get_ticks_msec() + 60000
	while GameState.player_order.size() < chat_party and Time.get_ticks_msec() < until:
		await tree.create_timer(0.1).timeout
	await tree.create_timer(1.5).timeout   # every friend's game is up
	var me := _me()
	var who: String = GameState.players[me]["name"] if GameState.players.has(me) else "?"
	for i in CHAT_LINES:
		sent[1] += 1
		if Chatter.say("%s%s-%d" % [TOKEN, who, i], who) == "":
			sent[0] += 1
	for i in PINGS:
		pings_sent[1] += 1
		if GameState.players.has(me) and Chatter.ping(Chatter.KINDS[i % Chatter.KINDS.size()], GameState.players[me]["pos"], who) == "":
			pings_sent[0] += 1
	_dirty = true


func _kill() -> void:
	var tree := get_tree()
	# The host's bot fights on alone after the kill (a party of two level 1 heroes): without god
	# mode they could fall, the party would be wiped, the delve's end screen would open and
	# nobody would be left to watch (Spectate.spectating() is false at game over), which made
	# the scenario fail now and then (more often under load: the kill comes earlier in the bot's
	# steps, so more of its fights come after it).
	Net.send_intent({"type": "debug", "op": "god", "on": true, "actor": _me()})
	var until := Time.get_ticks_msec() + 60000
	var target := ""
	while target == "" and Time.get_ticks_msec() < until:
		for id in GameState.player_order:
			if int(GameState.players[id]["owner"]) != 1:
				target = id
		await tree.create_timer(0.1).timeout
	if target == "":
		print("NETKILL none")
		return
	await tree.create_timer(3.0).timeout   # the friend plays a little first
	var host_hero := _me()
	Net.send_intent({"type": "debug", "op": "kill", "target": target, "actor": host_hero})
	print("NETKILL hero=%s peer=%d dead=%s standing=%d god=%s" % [target, int(GameState.players[target]["owner"]) if GameState.players.has(target) else 0,
		GameState.players.has(target) and GameState.players[target].get("dead", false), Spectate.watchable(GameState).size(), GameState.dev.has("god")])
	_dirty = true


func _watch() -> void:
	var tree := get_tree()
	var until := Time.get_ticks_msec() + 90000
	var me := _me()
	while Time.get_ticks_msec() < until and not (GameState.players.has(me) and GameState.players[me].get("dead", false)):
		await tree.create_timer(0.1).timeout
		me = _me()
	if not GameState.players.has(me):
		print("NETSPECTATE role=friend dead=false")
		return
	var t0: Dictionary = Net.traffic.get(1, {}).duplicate()
	set_meta("t0", t0)
	set_meta("dead_at", Time.get_ticks_msec())
	if cheat:
		var n := 0
		for i in 10:
			for intent in [{"type": "move", "actor": me, "dir": [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT][i % 4]},
					{"type": "end_turn", "actor": me}, {"type": "search", "actor": me}, {"type": "use_item", "actor": me},
					{"type": "rest", "actor": me}, {"type": "arm_inspiration", "actor": me, "on": true}]:
				Net._rpc_intent.rpc_id(1, intent)   # past Net.send_intent's check, as a modified client would
				n += 1
		set_meta("cheats", n)
	await tree.create_timer(1.0).timeout
	# a ping while watching: still works
	var pos: Vector2i = GameState.players[main.table.watch_id]["pos"] if GameState.players.has(main.table.watch_id) else GameState.players[me]["pos"]
	set_meta("pinged", Chatter.ping("careful", pos, str(GameState.players[me]["name"])) == "")
	_dirty = true
	while is_inside_tree():
		await tree.create_timer(0.5).timeout
		_dirty = true


func _print() -> void:
	if not main.in_game:
		return   # back in the menu (the game ended): the last lines stand
	if chat_party > 0:
		var gm_chat := false
		var recorded := false
		var logged := false
		if Net.is_authority():
			if main.gm:
				gm_chat = TOKEN in JSON.stringify(main.gm.history) or TOKEN in JSON.stringify(main.gm.story) or TOKEN in JSON.stringify(main.gm.queue)
			recorded = TOKEN in var_to_str(GameState.recording)
			logged = TOKEN in JSON.stringify(GameState.log_entries)
		print("NETCHAT peer=%d name=%s sent=%d/%d pinged=%d/%d heard=%s pings=%s refusals=%d gm_chat=%s recorded_chat=%s logged_chat=%s" % [
			Net.local_peer_id(), str(GameState.players[_me()]["name"]).replace(" ", "_") if GameState.players.has(_me()) else "?",
			sent[0], sent[1], pings_sent[0], pings_sent[1], _counts(heard), _counts(pinged_from), refusals, gm_chat, recorded, logged])
		if Net.is_hosting():
			print("NETCHATHOST chat_sent=%d chat_refused=%d ping_sent=%d ping_refused=%d" % [
				Chatter.stats["chat_sent"], Chatter.stats["chat_refused"], Chatter.stats["ping_sent"], Chatter.stats["ping_refused"]])
	if kill:
		print("NETSPECTATE role=host refused=%d down_passed=%d" % [Spectate.refused_count, Spectate.down_passed])
	if watch and has_meta("t0") and is_instance_valid(main) and main.table != null:
		var t0: Dictionary = get_meta("t0")
		var t1: Dictionary = Net.traffic.get(1, {})
		var me := _me()
		print("NETSPECTATE role=friend dead=%s spectating=%s watching=%s focus=%s intents_out_after=%d snapshots_after=%d cheats=%d pinged=%s" % [
			GameState.players.has(me) and GameState.players[me].get("dead", false), main.table.spectating, main.table.watch_id if main.table.watch_id != "" else "-",
			main.map_view.focus_id if main.map_view.focus_id != "" else "-",
			int(t1.get("intents_out", 0)) - int(t0.get("intents_out", 0)), int(t1.get("snapshots", 0)) - int(t0.get("snapshots", 0)),
			int(get_meta("cheats", 0)), get_meta("pinged", false)])


static func _counts(d: Dictionary) -> String:
	var keys := d.keys()
	keys.sort()
	return ",".join(keys.map(func(k): return "%s:%d" % [str(k).replace(" ", "_"), int(d[k])])) if not keys.is_empty() else "-"
