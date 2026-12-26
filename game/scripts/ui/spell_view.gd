class_name SpellView
extends Node
## Seeing spells and tricks (roadmap 0.8.0 T4) wired to the game, so main.gd only calls a few
## hooks (as FightView does for the readable fight): the spell bar for the acting hero, the
## number keys and the pad's spell wheel, the cast mode (CastMode: aim, preview, confirm), the
## area preview on the map (MapView.casting), and the examine panel (right-click, the examine
## input). View only: the one thing it sends is the cast intent, through `send`.

var hud: Hud
var board: BoardView
var cast := CastMode.new()
## () -> String: the hero this player acts as now (main.gd _acting_id).
var acting: Callable
## (intent: Dictionary) -> void: Net.send_intent in the game; tests catch it.
var send: Callable
## (action: String) -> void: tells the first-run hints an action was done (main.gd _note_action).
var note_action: Callable
## The aim's creature (main.gd aim_target), for the examine input while aiming.
var aim_target: Callable
## 0.11.0 T2: main.gd's Use or throw, for its key pressed while an item is aimed (the next item).
var next_item: Callable
var _axis_down: Dictionary = {}


func setup(the_hud: Hud, the_map: BoardView, acting_id: Callable, sender: Callable) -> void:
	hud = the_hud
	board = the_map
	acting = acting_id
	send = sender
	cast.shows = func(p: Vector2i, awake: bool) -> bool: return board.shows_creature(p, awake)   # whichever board draws (main.set_board)
	hud.examine.shows = cast.shows
	hud.spell_bar.picked.connect(func(i: int): start(i))
	hud.radial.picked.connect(_on_wheel_pick)
	GameState.game_event.connect(hud.examine.note_event)


func casting() -> bool:
	return cast.active()


## Everything put away (leaving a game, a menu opening over it).
func clear() -> void:
	cast.end()
	board.casting = {}
	hud.hold_hint(false)
	hud.radial.visible = false
	hud.examine.close()
	hud.spell_bar.set_selected(-1)


## After any state change: the spell bar for the acting hero, the cast mode's aim and banner
## (it replaces the turn banner while casting), the examine panel.
func refresh() -> void:
	var id: String = acting.call() if acting.is_valid() else ""
	var hero: Dictionary = GameState.players.get(id, {})
	if cast.active() and (cast.hero_id != id or not cast.refresh()):
		_end_cast()
	hud.show_spells(hero, cast.slot if cast.active() else -1)
	hud.hold_hint(cast.active())
	if cast.active():
		board.casting = cast.overlay()
		hud.show_banner(cast.banner(), GameState.mode == "combat")
	elif not board.casting.is_empty():
		board.casting = {}
	if hud.examine.visible:
		hud.examine.refresh()


## Picks spell `i` of the bar (a number key, a click on the bar, the wheel): the cast mode
## opens on it. The same key again while it is open casts.
func start(i: int) -> bool:
	var id: String = acting.call()
	if not GameState.players.has(id) or i < 0 or i >= hud.spell_bar.entries.size():
		return false
	hud.radial.visible = false
	if cast.active() and cast.slot == i:
		_confirm(cast.cast_now())
		return true
	if not cast.begin(id, hud.spell_bar.entries[i], i):
		return false
	if note_action.is_valid():
		note_action.call("spell_%d" % (i + 1))
	refresh()
	return true


## 0.11.0 T2: the cast mode aims an item (ItemEffects.gear_entries(): a throw, a scroll, a wand);
## the cast key casts it as for a spell, SpellUi.cast_intent() sends its intent.
func start_item(e: Dictionary) -> bool:
	var id: String = acting.call()
	if not GameState.players.has(id):
		return false
	hud.radial.visible = false
	if not cast.begin(id, e, -1):
		return false
	refresh()
	return true


## Opens the pad's wheel on the acting hero's spells and the actions a pad has no button
## for (wheel_actions(): Heroic Inspiration); nothing when there is neither.
func open_radial() -> bool:
	var id: String = acting.call() if acting.is_valid() else ""
	var extra := wheel_actions(GameState.players.get(id, {}))
	if hud.spell_bar.entries.is_empty() and extra.is_empty():
		return false
	var states: Array = hud.spell_bar.states.duplicate()
	while states.size() < hud.spell_bar.entries.size():
		states.append({"ok": true, "why": "", "level": -1})
	for a in extra:
		states.append({"ok": true, "why": "", "level": -1})
	hud.radial.open(hud.spell_bar.entries + extra, states, maxi(0, cast.slot))
	return true


## The wheel's actions after the spells, for a hero who has them (docs/INPUT.md, "Casting"):
## [{id, name, action, lines, intent}]. Heroic Inspiration (no pad button of its own: ready it
## for the next failed d20 roll, or keep it).
static func wheel_actions(hero: Dictionary) -> Array:
	var out: Array = []
	if hero.is_empty() or not Inspiration.has(hero):
		return out
	var armed := Inspiration.armed(hero)
	out.append({"id": "inspiration", "name": "Inspiration", "action": "inspiration",
		"lines": PackedStringArray(["Heroic Inspiration: %s" % ("ready" if armed else "kept"),
			"Pick: %s" % ("keep it for later" if armed else "ready it for your next failed d20 roll"), "free, any time"]),
		"intent": {"type": "arm_inspiration", "actor": hero["id"], "on": not armed}})
	return out


## The wheel picked entry `i`: a spell (the cast mode opens) or one of wheel_actions() (its
## intent goes).
func _on_wheel_pick(i: int) -> void:
	if i < hud.spell_bar.entries.size():
		start(i)
		return
	var e: Dictionary = hud.radial.entries[i] if i < hud.radial.entries.size() else {}
	if e.has("intent") and send.is_valid():
		send.call(e["intent"])
		if note_action.is_valid():
			note_action.call(str(e["action"]))


## A key, button or stick while the wheel or the cast mode is open, or the spell and examine
## inputs. Returns true when it used the event (main.gd then marks it handled and stops).
func on_input(event: InputEvent) -> bool:
	if hud.radial.visible:
		return hud.radial.handle(event)
	if cast.active():
		_cast_input(event)
		return event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion
	if hud.examine.visible:
		if _just(event, "cancel") or _just(event, "examine"):
			hud.examine.close()
			return true
		for action in InputBindings.MOVES:
			if _just(event, action):
				_step_examine(1 if InputBindings.MOVES[action].x + InputBindings.MOVES[action].y > 0 else -1)
				return true
	if _just(event, "spell_menu"):
		return open_radial() or true
	if _just(event, "examine"):
		examine_near()
		if note_action.is_valid():
			note_action.call("examine")
		return true
	for k in 9:
		if _just(event, "spell_%d" % (k + 1)):
			start(k)
			return true
	return false


func _cast_input(event: InputEvent) -> void:
	if _just(event, "cancel") or _just(event, "pause"):
		_end_cast()
	elif _just(event, "fire") or _just(event, "end_turn") or _just(event, "talk"):
		_confirm(cast.confirm())
	elif _just(event, "use_gear") and next_item.is_valid():
		next_item.call()   # 0.11.0 T2: the next item to use or throw (main.gd _use_gear)
	elif _just(event, "switch_hero"):
		cast.step(1)
		refresh()
	elif _just(event, "spell_level_down"):
		cast.change_level(-1)
		refresh()
	elif _just(event, "spell_level_up"):
		cast.change_level(1)
		refresh()
	elif _just(event, "examine"):
		var sel := cast.selected()
		if sel == "":
			sel = GameState.monster_at(cast.point)
		if sel != "":
			hud.show_examine(sel)
	else:
		for action in InputBindings.MOVES:
			if _just(event, action):
				# 0.13.0: on the turned 2.5D board the aim follows the screen (ScreenMoves)
				cast.move(ScreenMoves.cursor_step(action) if ScreenMoves.applies(board) else InputBindings.MOVES[action])
				refresh()
				return
		for k in 9:
			if _just(event, "spell_%d" % (k + 1)):
				start(k)
				return


## The mouse over the map at `tile` while casting: motion aims, a left click aims and casts, a
## right click puts the cast away. Outside the cast mode a right click on a creature or a hero
## examines it. Returns true when it used the event.
func on_mouse(event: InputEventMouse, tile: Vector2i) -> bool:
	if hud.radial.visible:
		return false
	if cast.active():
		if event is InputEventMouseMotion:
			var before := cast.point
			var sel := cast.selected()
			cast.aim_at(tile)
			if cast.point != before or cast.selected() != sel:
				refresh()
			return true
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				cast.aim_at(tile)
				_confirm(cast.confirm())
				return true
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				_end_cast()
				return true
		return false
	var b := event as InputEventMouseButton
	if b != null and b.pressed and b.button_index == MOUSE_BUTTON_RIGHT:
		var mid := GameState.monster_at(tile)
		if mid != "" and board.shows_creature(tile, GameState.monsters[mid].get("awake", true)):
			hud.show_examine(mid)
			if note_action.is_valid():
				note_action.call("examine")
			return true
		for hid in GameState.player_order:
			if GameState.players[hid]["pos"] == tile:
				hud.show_examine(hid)
				return true
		if hud.examine.visible:
			hud.examine.close()
	return false


## The examine input with nothing open: the aim's creature, else the nearest the party sees.
func examine_near() -> void:
	var id: String = acting.call()
	var target: String = aim_target.call() if aim_target.is_valid() else ""
	if target != "":
		hud.show_examine(target)
		return
	var from: Vector2i = GameState.players[id]["pos"] if GameState.players.has(id) else Vector2i.ZERO
	var list := hud.examine.subjects(from)
	if not list.is_empty():
		hud.show_examine(str(list[0]))


func _step_examine(by: int) -> void:
	var id: String = acting.call()
	var from: Vector2i = GameState.players[id]["pos"] if GameState.players.has(id) else Vector2i.ZERO
	hud.examine.step(by, from)
	hud._place_examine()


func _confirm(r: Dictionary) -> void:
	if r.has("send"):
		var intent: Dictionary = r["send"]
		_end_cast()
		if note_action.is_valid():
			note_action.call("cast")
		send.call(intent)
		return
	refresh()   # an ally inside: the banner now asks for the second press (CastMode.banner)
	if r.has("why") or (r.has("ask") and str(cast.armed) == ""):
		# why it can't be cast, or how many are picked: over the banner's keys until the next change
		var text := str(r.get("why", r.get("ask", "")))
		if text != "":
			text = text.left(1).to_upper() + text.substr(1)
		hud.show_banner("%s\n%s" % [cast.banner().get_slice("\n", 0), text], GameState.mode == "combat")


func _end_cast() -> void:
	cast.end()
	board.casting = {}
	hud.spell_bar.set_selected(-1)
	hud.hold_hint(false)


## The event presses `action` now: a key or button press (no echo), or a stick or trigger
## crossing into it (once per push).
func _just(event: InputEvent, action: String) -> bool:
	if not InputMap.has_action(action):
		return false
	if event is InputEventJoypadMotion:
		if not InputMap.event_is_action(event, action):
			return false
		var down := event.is_action_pressed(action)
		var was: bool = _axis_down.get(action, false)
		_axis_down[action] = down
		return down and not was
	return event.is_action_pressed(action) and not event.is_echo()
