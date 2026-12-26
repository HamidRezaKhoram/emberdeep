class_name FightView
extends Node
## The readable fight's glue (roadmap 0.7.0, T3), so main.gd only calls a few hooks: keeps
## the turn bar in step with the rules and with the creature the Presenter shows acting,
## lights a creature on the map while the pointer is on its chip and centres the view on a
## clicked one, skips creatures' animation on any key or click, applies the fight settings
## (follow turns, enemy turn speed, the risky-move question), and holds the RiskGuard that
## asks once before a risky move. View only: nothing here changes the game state.

var hud: Hud
var board: BoardView
var dice: DiceRoller   # kept below the turn bar and banner (main.gd sets it)
var guard := RiskGuard.new()
## () -> String: the hero this player acts as now (main.gd _acting_id).
var acting: Callable
var _shown := ""          # the Presenter's shown actor at the last refresh
var _busy := false
var _seen := {}           # creature ids the party has seen in this fight
var _question := ""
var _go: Callable          # what "Go anyway" does: the held action again (it then goes)


func setup(the_hud: Hud, the_map: BoardView, cfg: ConfigFile, acting_id: Callable) -> void:
	hud = the_hud
	board = the_map
	acting = acting_id
	hud.turn_bar.texture_for = _texture_for
	hud.turn_bar.hovered.connect(func(id: String): board.highlight_id = id)
	hud.turn_bar.picked.connect(func(id: String): board.peek(id))
	hud.confirm_answered.connect(_on_answer)
	board.seen_changed.connect(_on_seen_changed)
	hud.confirm_never_toggled.connect(func(on: bool):
		cfg.set_value("controls", "confirm_risky", not on)
		guard.enabled = not on
		if on:
			guard.clear()   # the question goes with it
		never_changed.emit())
	apply_settings(cfg)


func _on_seen_changed() -> void:
	if GameState.mode == "combat":
		refresh()


## 0.13.0 T0: another board took over (main.gd set_board()): listen to it instead.
func set_board(b: BoardView) -> void:
	if board and board.seen_changed.is_connected(_on_seen_changed):
		board.seen_changed.disconnect(_on_seen_changed)
	board = b
	board.seen_changed.connect(_on_seen_changed)


## "Don't ask again" was ticked or unticked on the question (main.gd saves settings.cfg).
signal never_changed


func apply_settings(cfg: ConfigFile) -> void:
	board.follow_turns = Settings.follow_turns(cfg)
	board.presenter.enemy_speed = Settings.enemy_speed(cfg)
	guard.enabled = Settings.confirm_risky(cfg)


## Rebuilds the turn bar from the rules state and what is playing back now.
func refresh() -> void:
	if GameState.mode != "combat" or GameState.game_over:
		_seen.clear()
		if hud.turn_bar.visible:
			hud.turn_bar.show_entries([], 0)
		if board.highlight_id != "":
			board.highlight_id = ""
		return
	var p: Presenter = board.presenter
	var shown := p.shown_actor if p.busy() and GameState.initiative.has(p.shown_actor) else GameState.current_actor()
	for id in GameState.initiative:
		if GameState.monsters.has(id) and not _seen.has(id):
			var m: Dictionary = GameState.monsters[id]
			if board.shows_creature(m["pos"], m.get("awake", true)):
				_seen[id] = true
	var list := TurnBar.entries_from_state(shown, func(id): return _seen.has(id), Net.local_peer_id(),
		func(i: int): return Palette.hero(i))
	for e in list:
		if e["hero"]:
			e["tint"] = board.hero_token(GameState.players.get(e["id"], {})) == null and board.hero_texture(str(e["cls"]))[1]
	hud.turn_bar.show_entries(list, GameState.round_num)


func _texture_for(e: Dictionary) -> Texture2D:
	if e["hero"]:
		var doll: Texture2D = board.hero_token(GameState.players.get(e["id"], {}))   # 0.9.0: the paper doll
		return doll if doll != null else board.hero_texture(str(e["cls"]))[0]
	return board.monster_texture(str(e["key"]), str(e["id"])) if str(e["key"]) != "" else null


func _process(_delta: float) -> void:
	if hud == null or not hud.visible:
		return
	board.top_reserve = hud.top_reserve() - hud.bottom_band()   # the camera centres the hero between the top band and the bar
	if dice:
		dice.set_top_limit(hud.dice_top_limit())   # 0.9.0: under the story page too
		hud.yield_hint(dice.showing() and not dice.fits_with(hud.hint_height()))
		dice.yielding = not dice.fits_with(hud.dice_lift(false))   # 0.9.0: no room under the story page (a big UI scale): it steps aside
	var p: Presenter = board.presenter
	if p.shown_actor != _shown or p.busy() != _busy:
		_shown = p.shown_actor
		_busy = p.busy()
		if GameState.mode == "combat":
			refresh()
	var q := guard.question()
	if q != _question:
		_question = q
		hud.show_confirm(q)


## Any key, button or click while a creature's turn plays back lands it at once (the press
## still does its job: this never marks the event handled).
func on_input(event: InputEvent) -> void:
	var click := event is InputEventMouseButton and (event as InputEventMouseButton).button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]
	if (event is InputEventKey or click or event is InputEventJoypadButton) and event.is_pressed() and not event.is_echo():
		if board.presenter.creatures_playing():
			board.presenter.hurry()


## Should a one-square move of `hero` in `dir` wait for a second press? (A step into a
## creature is an attack, not a move: never asked.)
func hold_step(hero: Dictionary, dir: Vector2i, go: Callable = Callable()) -> bool:
	var to: Vector2i = Vector2i(hero["pos"]) + dir
	if GameState.monster_at(to) != "":
		return false
	_go = go
	return guard.ask("move:%d,%d@%s" % [dir.x, dir.y, str(hero["pos"])], RiskGuard.path_risk(hero, [to], board.shows_creature))


## Should a click-to-move walk (MouseController.plan() `p`) wait for a second click?
func hold_walk(hero: Dictionary, p: Dictionary, go: Callable = Callable()) -> bool:
	if not str(p.get("kind", "")) in ["move", "door", "lock", "trap", "stairs", "approach"]:
		return false
	_go = go
	var steps: Array = (p["path"] as Array).slice(0, int(p["reach"]))
	return guard.ask("walk:%s@%s" % [str(p["goal"]), str(hero["pos"])], RiskGuard.path_risk(hero, steps, board.shows_creature))


func hold_end_turn(hero: Dictionary, go: Callable = Callable()) -> bool:
	_go = go
	return guard.ask("end_turn@%s" % str(hero["id"]), RiskGuard.end_turn_risk(hero))


## Esc or a right click with a question up: the question goes, true (the key is used).
func cancel() -> bool:
	if guard.question() == "":
		return false
	guard.clear()
	return true


## A button on the question: "Go anyway" does the held action (asked again with the same
## key, it goes), "Stay" forgets it.
func _on_answer(go: bool) -> void:
	if go and _go.is_valid() and guard.question() != "":
		_go.call()
	guard.clear()
