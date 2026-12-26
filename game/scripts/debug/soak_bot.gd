class_name SoakBot
extends RefCounted
## The long bot soak (`scripts/soak.sh`, docs/TESTING.md). Debug builds only. One headless
## host and several headless friends play in lockstep checkpoints that the script drives
## through files in a shared folder (they all run on one machine):
##
##   go-K        every peer plays its bot for its steps, waits for quiet, writes NAME.played-K
##   restart-K   (with go-K) the host starts a new delve first, as R does after a wipe;
##               friends wait for the new map before they play
##   check-K     every peer waits for quiet and prints a SOAK line (view hash, memory);
##               the host also saves its recording as host-K.replay and prints SOAKREPLAY
##   NAME.leave  that friend says goodbye and quits (a clean leave)
##   stop        everyone stops; the host leaves, which sends the friends back to the menu
##   save-K      (0.10.0 T2, `soak.sh --stay`; once every peer has printed checkpoint K) the host
##               saves to the slot the file names (out of a fight, as main.gd --save-to does),
##               writes host.saved-K and quits; the friends go back to the menu and quit; the
##               script starts a host that continues the save (--resume) and the friends rejoin
##
## The script kills friends with SIGKILL for crashes and starts new ones (`--soak-from=K`)
## between checkpoints for joins, so the game sees joins, leaves and crashes in every mode.
##
##   -- --host --soak=DIR [--bot=STEPS] [--seed=N] ...      the host
##   -- --join=ADDR --soak=DIR [--soak-from=K] --name=X ... a friend

var main: Node
var dir := ""
var label := ""
var steps := 150
var k := 1
var host := false
var base_seed := 0
var seen_map := 0


static func wanted(args: PackedStringArray) -> bool:
	if not OS.is_debug_build():
		return false
	for a in args:
		if a.begins_with("--soak="):
			return true
	return false


func _init(main_node: Node, args: PackedStringArray, bot_steps: int, is_host: bool) -> void:
	main = main_node
	host = is_host
	steps = bot_steps if bot_steps > 0 else 150
	for a in args:
		if a.begins_with("--soak="):
			dir = a.trim_prefix("--soak=")
		elif a.begins_with("--soak-from="):
			k = maxi(1, a.trim_prefix("--soak-from=").to_int())
	label = "host" if host else str(main.name_edit.text)
	base_seed = int(main.seed_edit.text.to_int())


func _path(f: String) -> String:
	return dir.path_join(f)


func _touch(f: String) -> void:
	var file := FileAccess.open(_path(f), FileAccess.WRITE)
	if file:
		file.store_string(str(Time.get_ticks_msec()))
		file.close()


## Waits for one of the files to appear; returns its name, or "" if we left the game.
func _wait_any(names: Array) -> String:
	while true:
		if not main.in_game:
			return ""
		for n in names:
			if FileAccess.file_exists(_path(n)):
				return n
		await main.get_tree().create_timer(0.1).timeout
	return ""


func run() -> void:
	seen_map = GameState.map_version
	print("SOAKREADY name=%s peer=%d k=%d" % [label, Net.local_peer_id(), k])
	while true:
		var got: String = await _wait_any(["go-%d" % k, "stop", "%s.leave" % label, "save-%d" % (k - 1)])
		if got == "save-%d" % (k - 1) and host:   # 0.10.0 T2 (soak.sh --stay): save, then quit
			main._bot_save_to = FileAccess.get_file_as_string(_path(got)).strip_edges()
			main._bot_save()
			_touch("host.saved-%d" % (k - 1))
			break
		if got == "" or got == "stop" or got == "%s.leave" % label or got.begins_with("save-"):
			if got == "%s.leave" % label:
				print("SOAKLEAVE name=%s peer=%d k=%d" % [label, Net.local_peer_id(), k])
			break
		if FileAccess.file_exists(_path("restart-%d" % k)):
			if host:
				main.seed_edit.text = str(base_seed + k)
				main._restart_online()
			else:
				var until := Time.get_ticks_msec() + 30000
				while main.in_game and GameState.map_version == seen_map and Time.get_ticks_msec() < until:
					await main.get_tree().create_timer(0.1).timeout
		await main._bot_play(steps)
		await main._bot_settle()
		_touch("%s.played-%d" % [label, k])
		got = await _wait_any(["check-%d" % k, "stop"])
		if got != "check-%d" % k:
			break
		await main._bot_settle()
		_print_checkpoint()
		seen_map = GameState.map_version
		_touch("%s.checked-%d" % [label, k])
		k += 1
	if host:
		Net.leave()
		main.get_tree().quit(0)
	elif main.in_game:
		Net.leave()
		main.get_tree().quit(0)


func _print_checkpoint() -> void:
	var party: Array = []
	for id in GameState.player_order:
		party.append("%s/%d" % [str(GameState.players[id]["name"]).replace(" ", "_"), int(GameState.players[id]["owner"])])
	var state := GameState.state_hash() if Net.is_authority() and GameState.dice else "-"
	var away: Array = GameState.player_order.filter(func(id): return GameState.players[id].get("away", false))
	print("SOAK k=%d name=%s peer=%d in_game=%s rooms=%d mode=%s game_over=%s map=%d inputs=%d view=%s state=%s mem=%d objects=%d nodes=%d orphans=%d resources=%d away=%d:%s party=[%s]" % [
		k, label, Net.local_peer_id(), main.in_game, GameState.dungeon.rooms.size() if GameState.dungeon else 0,
		GameState.mode, GameState.game_over, GameState.map_version,
		(GameState.recording.get("inputs", []) as Array).size() if Net.is_authority() else -1,
		GameState.view_hash(), state, OS.get_static_memory_usage(),
		int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		away.size(), "|".join(away.map(func(id): return str(GameState.players[id]["name"]).replace(" ", "_"))) if not away.is_empty() else "-",
		"|".join(party)])
	if host:
		var path := Replay.save(_path("host-%d.replay" % k))
		print("SOAKREPLAY k=%d file=%s state=%s" % [k, ProjectSettings.globalize_path(path) if path != "" else "-", state])
