class_name DebugTools
extends CanvasLayer
## Developer tools, added by main.gd in debug builds only (never in exported release
## builds). Commands that change the game go through GameState.handle_intent as
## "debug" intents, so they are recorded and replays still reproduce. See docs/DEBUG.md.

var map_view: Node            # for the Presenter (queue length, slow motion)
var acting_id: Callable       # -> String, the hero commands apply to
var reload_assets: Callable   # forgets loaded art and sound so edited files show up
var perf: PerfOverlay         # F1: off -> compact -> full -> off (scripts/debug/perf_overlay.gd)
var _spawn_index := 0


func _ready() -> void:
	layer = 50
	if perf != null and "--overlay" in OS.get_cmdline_user_args():
		perf.set_mode(PerfOverlay.FULL)
	GameState.debug_enabled = true


func _unhandled_input(event: InputEvent) -> void:
	if InputBindings.player_action_for(event) != "":
		return   # the player bound this key to a game action: theirs wins
	if event.is_action_pressed("debug_overlay"):
		if perf != null:
			perf.cycle()
	elif event.is_action_pressed("debug_spawn"):
		var keys: Array = GameData.monsters.keys()
		run("/spawn %s" % keys[_spawn_index % keys.size()])
		_spawn_index += 1
	elif event.is_action_pressed("debug_heal"):
		run("/heal")
	elif event.is_action_pressed("debug_clear"):
		run("/clear")
	elif event.is_action_pressed("debug_slowmo"):
		run("/slowmo")
	elif event.is_action_pressed("debug_reload"):
		run("/reload")
	else:
		return
	get_viewport().set_input_as_handled()


## Runs a "/command" typed in the GM box or bound to a key. Returns false if `text`
## isn't a debug command (so it goes to the GM as usual).
func run(text: String) -> bool:
	if not text.begins_with("/"):
		return false
	var words := text.strip_edges().trim_prefix("/").split(" ", false)
	if words.is_empty():
		return true
	var actor: String = acting_id.call()
	match words[0]:
		"spawn":
			var key := words[1] if words.size() > 1 else str(GameData.monsters.keys()[0])
			var n := words[2].to_int() if words.size() > 2 else 1
			Net.send_intent({"type": "debug", "op": "spawn", "key": key, "count": n, "actor": actor})
		"heal":
			Net.send_intent({"type": "debug", "op": "heal", "actor": actor})
		"clear":
			Net.send_intent({"type": "debug", "op": "clear", "actor": actor})
		"doors":
			Net.send_intent({"type": "debug", "op": "doors", "actor": actor})
		"slowmo":
			var pr: Presenter = map_view.presenter
			pr.time_scale = 0.25 if pr.time_scale == 1.0 else 1.0
			GameState.add_log("system", "[debug] animation speed x%.2f" % pr.time_scale)
		"reload":
			var errs := GameData.load_all()
			var input_errs := InputBindings.apply(Settings.load_config())
			if reload_assets.is_valid():
				reload_assets.call()
			GameState.add_log("system", "[debug] data, art and sound reloaded: %d errors%s" % [errs.size() + input_errs.size(), "" if errs.is_empty() else " (" + "; ".join(errs) + ")"])
		"hash":
			# clients have no dice, so only the view hash (same on every peer of one game)
			var full := GameState.state_hash() if GameState.dice != null else "(host only)"
			GameState.add_log("system", "[debug] state hash %s, view hash %s" % [full, GameState.view_hash()])
		_:
			GameState.add_log("system", "[debug] commands: /spawn <monster> [count], /heal, /clear, /doors, /slowmo, /reload, /hash. Keys: F1 performance overlay (off, compact, full), F2 spawn, F3 heal, F4 clear, F7 slow motion, F8 reload, F10 the dev panel (every other dev op; docs/DEBUG.md)")
	return true


