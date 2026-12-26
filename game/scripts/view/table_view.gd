class_name TableView
extends Node
## The table's side of play (ROADMAP 0.10.0 T3), wired into main.gd with a few calls so its
## own file stays small to merge: the talk box's channel (the GM or the table: Chatter), the
## ping mode and the markers (Pings), and spectating (Spectate) with its camera.
##
##   setup(main)              once, after the HUD and the map exist
##   on_say(text) -> bool     the talk box was sent: true when it went to the table (chat)
##   on_input(event) -> bool  a key or button main.gd hasn't used: true when it was ours
##   on_mouse(event, tile) -> bool  the mouse over the map: true when the ping mode took it
##   refresh(acting)          after main.gd's own refresh: the camera and banner while
##                            spectating or pinging, the ping cursor
##   open_ping()              the ping key or the action bar's button
##
## Spectating: when every hero of this machine is at 0 HP and someone else's still stands,
## the camera follows `watch_id` (a living hero; switch_hero, Tab / pad X, picks the next), the
## banner says so, the turn bar, chat and pings go on; no rules intent is sent (Net.send_intent
## asks Spectate.client_allows()). View only: nothing here changes the game.

var main: Node
var pings: Pings
var spectating := false
var watch_id := ""
var pings_sent := 0            # this session (tests, the bots)


func setup(m: Node) -> void:
	main = m
	pings = Pings.new()
	pings.tile = BoardView.TILE
	pings.is_seen = func(p: Vector2i) -> bool: return GameState.dungeon != null and GameState.dungeon.revealed.has(p)
	main.board.attach_overlay(pings)
	Chatter.pinged.connect(_on_pinged)


func set_ui_scale(s: float) -> void:
	pings.ui_scale = s


func set_reduce_motion(on: bool) -> void:
	pings.reduce_motion = on


# --- chat --------------------------------------------------------------------------------

func on_say(text: String) -> bool:
	if main.hud.story_page.channel != "table":
		return false
	var who := ""
	var id: String = main._acting_id()
	if GameState.players.has(id):
		who = str(GameState.players[id]["name"])
	Chatter.say(text, who)
	return true


# --- pings -------------------------------------------------------------------------------

func _on_pinged(p: Dictionary) -> void:
	pings.add(p)
	if main.audio:
		main.audio.play_sfx(sound_for(str(p.get("kind", ""))))


## The sound of a ping of `kind`: its own, else the ping's, else the menus' ping.
static func sound_for(kind: String) -> Array[String]:
	return ["ping_" + kind, "ping", "ui_ping"]


func open_ping() -> void:
	if not main.in_game or GameState.dungeon == null:
		return
	var id: String = main._acting_id()
	var at := Vector2i.ZERO
	if GameState.players.has(id):
		at = GameState.players[id]["pos"]
	if main.mouse.hover != MouseController.NO_TILE and Glyphs.device == "keyboard":
		at = main.mouse.hover
	if not main._aim.is_empty():
		main._end_aim()   # one mode at a time: the aim or the cast goes
	main.spells.clear()
	pings.open(at, context_kind(at))
	main.mouse.stop("ping")
	refresh(id)


func close_ping() -> void:
	pings.close()
	main._on_state_changed()


func context_kind(at: Vector2i) -> String:
	return Pings.context_kind(GameState, at, main._acting_id(), func(p: Vector2i) -> String: return main.mouse.visible_monster_at(p))


## Sends the ping the mode points at (refused squares say so in the banner and stay open).
func send_ping() -> void:
	var at: Vector2i = pings.mode["cursor"]
	var kind := str(pings.mode["kind"])
	if not GameState.dungeon.revealed.has(at):
		return
	var who := ""
	var id: String = main._acting_id()
	if GameState.players.has(id):
		who = str(GameState.players[id]["name"])
	if Chatter.ping(kind, at, who) == "":
		pings_sent += 1
	pings.close()
	main._on_state_changed()


func on_input(event: InputEvent) -> bool:
	if pings.is_open():
		return _ping_input(event)
	if event.is_action_pressed("ping"):
		open_ping()
		return true
	if spectating and main._just(event, "switch_hero"):
		watch_next()
		return true
	return false


## Watch the next living hero (switch_hero while spectating: Tab, pad X, the bar's button).
func watch_next() -> void:
	watch_id = Spectate.next_watch(GameState, watch_id, 1)
	main._on_state_changed()


## A game is shown (main.gd _show_game): a new local game starts a new chat; online, the
## session's chat goes on (the lobby's talk carries into the game). Old pings go.
func on_game_shown() -> void:
	pings.clear_markers()
	pings.close()
	spectating = false
	watch_id = ""
	if not Net.is_online():
		Chatter.reset()
		main.hud.story_page.chat.clear_lines()


func _ping_input(event: InputEvent) -> bool:
	var handled := true
	if main._just(event, "cancel") or main._just(event, "pause"):
		close_ping()
	elif main._just(event, "ping") or main._just(event, "end_turn") or main._just(event, "talk"):
		send_ping()
	elif main._just(event, "switch_hero"):
		pings.cycle_kind(1)
		refresh(main._acting_id())
	else:
		var moved := false
		for a in InputBindings.MOVES:
			if main._just(event, a):
				var step: Vector2i = ScreenMoves.cursor_step(a) if ScreenMoves.applies(main.board) else InputBindings.MOVES[a]   # 0.13.0: the screen's way on the 2.5D board
				var to: Vector2i = pings.mode["cursor"] + step
				pings.move_cursor(to, context_kind(to))
				moved = true
		if not moved:
			var picked := -1
			for i in Chatter.KINDS.size():
				if main._just(event, "spell_%d" % (i + 1)):
					picked = i
			if picked >= 0:
				pings.pick_kind(picked)
			else:
				handled = event is InputEventKey or event is InputEventJoypadButton   # other game keys wait
		refresh(main._acting_id())
	return handled


func on_mouse(event: InputEventMouse, tile: Vector2i) -> bool:
	if not pings.is_open():
		return false
	if event is InputEventMouseMotion:
		if tile != pings.mode["cursor"]:
			pings.move_cursor(tile, context_kind(tile))
			refresh(main._acting_id())
		return true
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return true
	match mb.button_index:
		MOUSE_BUTTON_LEFT:
			pings.move_cursor(tile, str(pings.mode["kind"]) if tile == pings.mode["cursor"] else context_kind(tile))
			send_ping()
		MOUSE_BUTTON_RIGHT:
			close_ping()
		_:
			return false   # the wheel still zooms
	return true


# --- spectating and the refresh ----------------------------------------------------------

func refresh(_acting: String) -> void:
	pings.hud_right = float(main.board.hud_width)
	pings.reserve_top = main.hud.top_reserve() + 8.0
	pings.reserve_bottom = main.hud.bottom_band() + 8.0
	var was := spectating
	spectating = Spectate.spectating(GameState, Net.local_peer_id())
	if spectating:
		if not was or not GameState.players.has(watch_id) or int(GameState.players[watch_id]["hp"]) <= 0:
			watch_id = Spectate.next_watch(GameState, watch_id, 0)
		main.board.focus_id = watch_id
		if main.audio:
			main.audio.focus_id = watch_id
	else:
		watch_id = ""
	if pings.is_open():
		main.hud.show_banner(Pings.banner_text(str(pings.mode["kind"])), GameState.mode == "combat")
	elif spectating:
		main.hud.show_banner(spectate_text(), GameState.mode == "combat")


## The banner while watching: whose view, and how to watch another; in a fight, whose turn.
func spectate_text() -> String:
	var who: String = GameState.players[watch_id]["name"] if GameState.players.has(watch_id) else "the party"
	var turn := ""
	var cur := GameState.current_actor()
	if GameState.mode == "combat" and GameState.players.has(cur):
		turn = "  ·  %s's turn" % GameState.players[cur]["name"]
	elif GameState.mode == "combat" and GameState.monsters.has(cur):
		turn = "  ·  the foes move"
	var many := Spectate.watchable(GameState).size() > 1
	return "Your heroes are down. Watching %s%s\n%s%s: ping  ·  %s: talk" % [who, turn,
		"%s: the next hero  ·  " % Glyphs.tag("switch_hero") if many else "", Glyphs.tag("ping"), Glyphs.tag("talk")]
