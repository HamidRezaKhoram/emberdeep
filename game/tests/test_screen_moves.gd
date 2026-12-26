class_name ScreenMovesTests
extends RefCounted
## 0.13.0: movement keys that follow the screen on the turned 2.5D board (scripts/input/
## screen_moves.gd, main.gd's _screen_move_input). Every key and every pair at yaw 45 and at
## yaw 0, the chord window, the walk held and let go, the cursors; then in a real game on the 2.5D
## board through Godot's input: the recorded intents are grid directions (Rules.DIRS_8) and the
## recording replays; the top-down board keeps today's mapping.

const KEYS := ["move_up", "move_down", "move_left", "move_right"]


static func run(t: Node) -> void:
	_test_mapping(t)
	_test_chords(t)
	_test_taps(t)
	await _test_in_game(t)


## Single keys and pairs, at yaw 45 (the game's) and yaw 0.
static func _test_mapping(t: Node) -> void:
	var at45 := {"move_up": Vector2i(-1, -1), "move_down": Vector2i(1, 1), "move_left": Vector2i(-1, 1), "move_right": Vector2i(1, -1)}
	var ok := true
	for k in KEYS:
		ok = ok and ScreenMoves.to_grid(Vector2(InputBindings.MOVES[k]), 45.0) == at45[k] and ScreenMoves.cursor_step(k, 45.0) == at45[k]
	t.check(ok, "screen moves: at yaw 45 one key is the grid diagonal nearest its screen direction (up NW, down SE, left SW, right NE)")
	var pairs45 := {"move_up+move_right": Vector2i(0, -1), "move_up+move_left": Vector2i(-1, 0), "move_down+move_right": Vector2i(1, 0),
		"move_down+move_left": Vector2i(0, 1), "move_up+move_down": Vector2i.ZERO, "move_left+move_right": Vector2i.ZERO}
	var pairs_ok := true
	for pk in pairs45:
		var parts: PackedStringArray = str(pk).split("+")
		var v := Vector2(InputBindings.MOVES[parts[0]]) + Vector2(InputBindings.MOVES[parts[1]])
		pairs_ok = pairs_ok and ScreenMoves.to_grid(v, 45.0) == pairs45[pk]
	t.check(pairs_ok, "screen moves: at yaw 45 two keys held together are the straight grid line between them (up+right N, up+left W, down+right E, down+left S); opposite keys nothing")
	var ok0 := true
	for k in KEYS:
		ok0 = ok0 and ScreenMoves.to_grid(Vector2(InputBindings.MOVES[k]), 0.0) == InputBindings.MOVES[k]
	var pairs0 := {"move_up+move_right": Vector2i(1, -1), "move_down+move_left": Vector2i(-1, 1)}
	for pk in pairs0:
		var parts: PackedStringArray = str(pk).split("+")
		ok0 = ok0 and ScreenMoves.to_grid(Vector2(InputBindings.MOVES[parts[0]]) + Vector2(InputBindings.MOVES[parts[1]]), 0.0) == pairs0[pk]
	t.check(ok0 and not ScreenMoves.turned(0.0) and ScreenMoves.turned(45.0) and not ScreenMoves.turned(360.0),
		"screen moves: at yaw 0 the screen is the grid (each key its own direction), and nothing is turned, so main.gd keeps today's mapping")
	var all_8 := true
	for a in 16:
		var ang := TAU * a / 16.0
		var d := ScreenMoves.to_grid(Vector2(cos(ang), sin(ang)), CameraRig.YAW_DEG)
		all_8 = all_8 and Rules.DIRS_8.has(d)
	t.check(all_8, "screen moves: every screen direction (the stick's 8 ways and between) gives one of the grid's 8 directions")
	var md: Node = load("res://scripts/world/map_view.gd").new()
	var b3 := Board3D.new()
	t.check(not ScreenMoves.applies(md) and ScreenMoves.applies(b3) == ScreenMoves.turned(CameraRig.YAW_DEG),
		"screen moves: only the turned 2.5D board follows the screen; the top-down board never does")
	md.free()
	b3.free()


## A quick tap (a key, or a chord, let go inside the chord window) still takes its one step,
## and keys_for() gives every grid direction the keys a bot presses for it.
static func _test_taps(t: Node) -> void:
	var r := MoveRepeater.new(0.2, 0.1)
	var sm := ScreenMoves.new(r, 45.0)
	var down := sm.press("move_up")
	var up := sm.release("move_up")
	t.check(down == Vector2i.ZERO and up == Vector2i(-1, -1) and r.held() == Vector2i.ZERO and sm.tick(1.0) == Vector2i.ZERO,
		"screen moves: a key tapped faster than the chord window still steps once (up: north-west), and no more")
	var r2 := MoveRepeater.new(0.2, 0.1)
	var sm2 := ScreenMoves.new(r2, 45.0)
	sm2.press("move_up")
	sm2.press("move_right")
	var a := sm2.release("move_up")
	var b := sm2.release("move_right")
	t.check(a == Vector2i(0, -1) and b == Vector2i.ZERO and r2.held() == Vector2i.ZERO and sm2.tick(1.0) == Vector2i.ZERO,
		"screen moves: a chord tapped and let go inside the window steps once along its straight line (up+right: north)")
	var all_ok := true
	for yaw in [45.0, 0.0]:
		for d in Rules.DIRS_8:
			var keys: Array = ScreenMoves.keys_for(d, yaw)
			var v := Vector2.ZERO
			for k in keys:
				v += Vector2(InputBindings.MOVES[k])
			all_ok = all_ok and keys.size() in [1, 2] and ScreenMoves.to_grid(v, yaw) == d
	t.check(all_ok and ScreenMoves.keys_for(Vector2i.ZERO).is_empty() and ScreenMoves.keys_for(Vector2i(0, -1), 45.0).size() == 2,
		"screen moves: keys_for() gives one key or a two-key chord for each of the 8 grid directions, at yaw 45 and 0 (what the bots press)")


## The chord window, the held walk, a key let go, a key added while walking.
static func _test_chords(t: Node) -> void:
	var r := MoveRepeater.new(0.2, 0.1)
	var sm := ScreenMoves.new(r, 45.0)
	var first := sm.press("move_up")
	var early := sm.tick(0.03)
	var second := sm.press("move_right")
	var fired := sm.tick(0.04)
	t.check(first == Vector2i.ZERO and early == Vector2i.ZERO and second == Vector2i.ZERO and fired == Vector2i(0, -1),
		"screen moves: two keys pressed together within the chord window send one straight step (north), never the diagonal first")
	var wait := sm.tick(0.15)
	var rep := sm.tick(0.06)
	t.check(wait == Vector2i.ZERO and rep == Vector2i(0, -1), "screen moves: held, the chord repeats after the repeater's delay")
	sm.release("move_right")
	var no_step := r.held() == Vector2i(-1, -1)
	var next := sm.tick(0.1)
	t.check(no_step and next == Vector2i(-1, -1), "screen moves: letting one key go turns the walk to the other's diagonal, with no extra step")
	sm.release("move_up")
	t.check(sm.tick(1.0) == Vector2i.ZERO and r.held() == Vector2i.ZERO and not sm.is_held(), "screen moves: letting the last key go stops")
	var r2 := MoveRepeater.new(0.2, 0.1)
	var sm2 := ScreenMoves.new(r2, 45.0)
	sm2.press("move_left")
	var single := sm2.tick(ScreenMoves.CHORD + 0.001)
	var added := sm2.press("move_down")
	t.check(single == Vector2i(-1, 1) and added == Vector2i(0, 1), "screen moves: one key alone sends its diagonal after the chord window; a key added while walking turns at once (down+left: south)")
	var held := {"move_down": true}
	var gone := sm2.tick(0.01, func(a: String) -> bool: return held.has(a))
	t.check(gone == Vector2i.ZERO and r2.held() == Vector2i(1, 1), "screen moves: a release the game missed is caught from the real input (down stays: south-east)")
	sm2.reset(MoveRepeater.new(0.2, 0.1))
	t.check(not sm2.is_held() and sm2.tick(1.0) == Vector2i.ZERO, "screen moves: reset() forgets every key")
	var sm0 := ScreenMoves.new(MoveRepeater.new(0.2, 0.1), 0.0)
	sm0.press("move_up")
	t.check(sm0.tick(ScreenMoves.CHORD + 0.001) == Vector2i.UP, "screen moves: at yaw 0 a key is its grid direction")


## In a game on the 2.5D board, through Godot's input: the keys move the hero the screen's way,
## the recorded intents are grid directions, and the recording replays. Then top-down: today's.
static func _test_in_game(t: Node) -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	await t._settle()
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 1
	main._start_local()
	await t._settle()
	main._apply_view_args(PackedStringArray(["--view=2.5d"]))
	await t._settle()
	var on_3d := ScreenMoves.applies(main.board)
	var id: String = GameState.player_order[0]
	var n0: int = GameState.recording.get("inputs", []).size()
	var sent: Array = []
	# up and right together (a straight line north at yaw 45), then up alone (north-west), then down alone
	for chord in [["move_up", "move_right"], ["move_up"], ["move_down"]]:
		for a in chord:
			_action(a, true)
		for i in 8:
			await t.get_tree().process_frame
		await t.get_tree().create_timer(ScreenMoves.CHORD + 0.05).timeout
		for a in chord:
			_action(a, false)
		await t._settle()
	var inputs: Array = GameState.recording.get("inputs", [])
	var dirs_ok := true
	for i in range(n0, inputs.size()):
		var e = inputs[i]
		if e is Array and e.size() >= 3 and e[0] == "intent" and str(e[2].get("type", "")) == "move":
			var d = e[2]["dir"]
			sent.append(d)
			dirs_ok = dirs_ok and d is Vector2i and Rules.DIRS_8.has(d) and str(e[2].get("actor", "")) == id
	var want := [ScreenMoves.to_grid(Vector2(0, -1) + Vector2(1, 0)), ScreenMoves.to_grid(Vector2(0, -1)), ScreenMoves.to_grid(Vector2(0, 1))]
	t.check(on_3d and sent == want and dirs_ok,
		"screen moves in play: on the 2.5D board W+D, W and S send grid moves %s (got %s), recorded as grid directions" % [want, sent])
	var rec: Dictionary = GameState.recording.duplicate(true)
	var r := Replay.run(rec)
	t.check(r["matches"], "screen moves in play: the recording replays to the same state")
	main._apply_view_args(PackedStringArray(["--view=top_down"]))
	await t._settle()
	var n1: int = GameState.recording.get("inputs", []).size()
	_action("move_up", true)
	await t.get_tree().process_frame
	_action("move_up", false)
	await t._settle()
	var after: Array = GameState.recording.get("inputs", [])
	var td: Variant = null
	for i in range(n1, after.size()):
		var e = after[i]
		if e is Array and e.size() >= 3 and e[0] == "intent" and str(e[2].get("type", "")) == "move":
			td = e[2]["dir"]
	t.check(not ScreenMoves.applies(main.board) and td == Vector2i.UP, "screen moves in play: top-down, W is still the grid's up, at once (got %s)" % [td])
	main._leave_game()
	main.queue_free()
	ViewSetting.active = ""
	await t._settle()


static func _action(a: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = pressed
	Input.parse_input_event(ev)
