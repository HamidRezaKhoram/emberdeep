class_name DevMode
extends CanvasLayer
## The dev mode (debug builds only; docs/DEBUG.md, "Dev mode"). main.gd adds one in a debug
## build (DevMode.attach); a release build never reaches this file: there `--dev` prints a
## notice and the title starts as usual, and `--dev-probe` prints DEV=off.
##
##   --dev [--dev-level=N] [--world=ID] [--seed=N]   a sandbox: the four classes at level N in
##                                                     the dev arena by the entrance, panel open
##   --dev-shots=DIR                                  a picture of every tab and gallery effect
##   --dev-probe                                      prints DEV=on tabs=... and quits
##   F10                                              the dev panel, in any game
##
## Holds the panel, a badge (what is switched on), the room-label overlay and the autoplay
## bot. Everything that changes the game goes through DevPanel.send() (a debug intent).

const BADGE_PAD := 6.0

var main: Node
var panel: DevPanel
var badge: Label
var overlay: _RoomLabels
var sandbox := false           # started with --dev
var _screen := ""              # a gallery screen is open over the game
var _bot_clock := 0.0
var _bot_pending: Array = []   # keys the bot presses on its next ticks (aim, then fire)
var _was_autoplay := false
var _music: AudioStreamPlayer
var _hold := 0.0               # seconds the gallery's stage creature stays drawn
var _hold_pos := Vector2i.ZERO
var _play_all: Array = []
var _play_all_clock := 0.0
var _fog_was := true


## {dev, level, world, seed, shots, probe} from the command line.
static func parse_args(args: PackedStringArray) -> Dictionary:
	var out := {"dev": false, "level": 1, "world": "random", "seed": 0, "shots": "", "probe": false}
	for a in args:
		if a == "--dev":
			out["dev"] = true
		elif a.begins_with("--dev-level="):
			out["level"] = clampi(a.trim_prefix("--dev-level=").to_int(), 1, GameData.levels.max_level)
		elif a.begins_with("--world="):
			var w := a.trim_prefix("--world=")
			out["world"] = w if w in ["classic", "random"] or GameData.settings.has(w) else "random"
		elif a.begins_with("--seed="):
			out["seed"] = maxi(0, a.trim_prefix("--seed=").to_int())
		elif a.begins_with("--dev-shots="):
			out["shots"] = a.trim_prefix("--dev-shots=")
			out["dev"] = true
		elif a == "--dev-probe":
			out["probe"] = true
	return out


## What `--dev-probe` prints: "DEV=on tabs=Jump,Spawn,..." in a debug build, "DEV=off" in a release.
static func probe_line(debug_build: bool) -> String:
	return "DEV=on tabs=%s ops=%d" % [",".join(DevPanel.TABS), DebugOps.OPS.size()] if debug_build else "DEV=off"


## The dev party: one hero of each class, in the classes' order.
static func party_choices() -> Array:
	return Character.party_choices(Character.suggested(GameData.classes.keys()[0]), GameData.classes.size())


## Adds the dev mode to main.gd (debug builds only).
static func attach(main_node: Node, args: PackedStringArray) -> DevMode:
	var a := parse_args(args)
	if a["probe"]:
		print(probe_line(true))
		main_node.get_tree().quit(0)
		return null
	var dm := DevMode.new()
	dm.main = main_node
	main_node.add_child(dm)
	if a["dev"]:
		dm.start_sandbox.call_deferred(a)
	return dm


func _ready() -> void:
	layer = 40   # over the HUD and menus' dims, under the debug overlay (50)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	overlay = _RoomLabels.new()
	overlay.dev = self
	root.add_child(overlay)
	panel = DevPanel.new()
	panel.main = main
	root.add_child(panel)
	panel.screen_requested.connect(open_screen)
	panel.sample_requested.connect(play_sample)
	panel.sound_requested.connect(play_sound)
	badge = Label.new()
	badge.add_theme_color_override("font_color", UiTheme.CANDLE)
	badge.add_theme_color_override("font_outline_color", Color.BLACK)
	badge.add_theme_constant_override("outline_size", 5)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.set_anchors_preset(Control.PRESET_CENTER_TOP)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(badge)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	apply_ui_scale()


func apply_ui_scale() -> void:
	var s: float = main.ui_scale if main else 1.0
	panel.theme = UiTheme.theme(s)
	panel.set_ui_scale(s)
	badge.add_theme_font_size_override("font_size", UiTheme.size("secondary", s))


func _input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo and InputBindings.debug_pressed(event, "debug_dev_panel"):
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if _screen != "":
		close_screen()
		panel.open()
	elif panel.visible:
		panel.close()
	else:
		apply_ui_scale()
		panel.open()


## `--dev`: the sandbox. A local game with the four classes (seed and world from the flags),
## raised to the level asked for and gathered in the dev arena, all by recorded debug intents.
func start_sandbox(a: Dictionary) -> void:
	sandbox = true
	main.save_choices = false
	main.seed_edit.text = str(int(a.get("seed", 0)))
	main.heroes_spin.value = GameData.classes.size()
	main._select_world(str(a.get("world", "random")))
	main._select_choice(Character.suggested(GameData.classes.keys()[0]))
	main.provider_option.select(0)
	main._start_local()
	var actor: String = GameState.player_order[0]
	if int(a.get("level", 1)) > 1:
		for id in GameState.player_order:
			Net.send_intent({"type": "debug", "op": "set_level", "level": int(a["level"]), "target": id, "actor": actor})
	Net.send_intent({"type": "debug", "op": "arena", "actor": actor})
	GameState.add_log("system", "[debug] dev mode: seed %d, %s, the four classes at level %d. F10 opens the dev panel." % [GameState.world_seed,
		GameState.world().name if GameState.world() else "the classic dungeon", int(a.get("level", 1))])
	# the set-up's own flourishes (a "Level N!" per hero and level) would crowd the first
	# look: the view starts clean (view only; the events are in the log and the recording)
	main.map_view.presenter.clear()
	main.map_view.refresh()
	if main.dice_roller:
		main.dice_roller.clear()
	apply_ui_scale()
	panel.open()
	if str(a.get("shots", "")) != "":
		UiShots.run_dev(self, str(a["shots"]))


func _process(delta: float) -> void:
	var parts: Array = []
	if sandbox or panel.visible:
		parts.append("DEV")
	if GameState.dev.has("god"):
		parts.append("GOD")
	if GameState.dev.has("free"):
		parts.append("FREE MOVES")
	if panel.autoplay:
		parts.append("AUTOPLAY x%d" % panel.speed)
	if _screen != "":
		parts.append("gallery: %s · F10 back to the dev panel" % _screen)
	elif not parts.is_empty() and not panel.visible:
		parts.append("F10 panel")
	badge.text = "  ·  ".join(parts)
	badge.visible = not parts.is_empty()
	# centred on the screen (clear of the turn banner, which centres on the map area), and
	# just right of the panel while it is open
	var x := (get_viewport().get_visible_rect().size.x - badge.size.x) / 2.0
	if panel.visible:
		x = maxf(x, panel.window_rect().end.x + BADGE_PAD)
	badge.position = Vector2(x, BADGE_PAD)
	if main == null:
		return
	# a gallery screen closed by its own Back / Esc: the panel comes back
	if _screen != "" and not _screen_showing():
		_screen = ""
		panel.open()
	# the map's centre moves right of the open panel (view only), as it sits left of the HUD
	var want: float = main.hud.side_width - (panel.window_rect().end.x if panel.visible else 0.0)
	if absf(main.map_view.hud_width - want) > 0.5:
		main.map_view.hud_width = roundi(want)
	# fog off (view only)
	var fog_off: bool = panel.fog_off
	if main.map_view.light.visible == fog_off:
		main.map_view.light.visible = not fog_off
	overlay.visible = panel.room_labels and main.in_game
	if overlay.visible:
		overlay.queue_redraw()
	_hold_stage(delta)
	_tick_play_all(delta)
	_autoplay(delta)


# --- gallery: screens -------------------------------------------------------------------------

func open_screen(id: String) -> void:
	if main == null:
		return
	panel.close()
	_screen = id
	match id:
		"title", "play", "host", "join", "creator":
			main.title.visible = true
			main.title.show_main()
			if id in ["play", "host", "join"]:
				main.title.show_sub(id)
				if id == "join":
					main.title.add_lan_game({"address": "192.168.1.20", "name": "Ann", "players": 2, "max": 6})
					main.title.add_lan_game({"address": "192.168.1.31:24600", "name": "Bartholomew the Unready", "players": 5, "max": 6})
			elif id == "creator":
				main.title.show_sub("play")
				main.title.open_creator()
		"settings":
			main._open_settings(true)
		"credits":
			main._open_credits(true)
		"sheet":
			main._open_sheet(main._acting_id())
		"pause":
			main._open_pause()
		"pause-leave":
			main._open_pause()
			main.pause_menu._on_leave()


func _screen_showing() -> bool:
	match _screen:
		"title", "play", "host", "join", "creator":
			return main.title.visible
		"settings":
			return main.settings_screen.visible
		"credits":
			return main.credits_screen.visible
		"sheet":
			return main.sheet.visible
		"pause", "pause-leave":
			return main.pause_menu.visible
	return false


func close_screen() -> void:
	if _screen == "" or main == null:
		return
	var id := _screen
	_screen = ""
	match id:
		"title", "play", "host", "join", "creator":
			if main.title.creator.visible:
				main.title.creator.visible = false
				main.title._on_creator_closed()
			main.title.clear_lan_games()
			main.title.show_main()
			main.title.visible = false
		"settings":
			main.settings_screen.close()
		"credits":
			main.credits_screen.close()
		"sheet":
			main.sheet.close()
	if main.pause_menu.visible:
		main.pause_menu._cancel_confirm()
		main._close_pause()
	get_viewport().gui_release_focus()


# --- gallery: effects and sounds ----------------------------------------------------------------

## Plays a sample event on a stage next to the acting hero, through the map's Presenter
## (so the dice roller and the sounds follow it). View only.
func play_sample(s: Dictionary) -> void:
	if main == null or not main.in_game:
		panel.status_label.text = "Effects play on the map: start a game first."
		return
	if s.get("name") == "*all*":
		_play_all = DevGallery.event_samples().filter(func(e): return e["event"]["type"] not in ["reset", "descend"])
		_play_all_clock = 0.0
		panel.close()
		return
	var id: String = main._acting_id()
	if not GameState.players.has(id):
		return
	var at: Vector2i = GameState.players[id]["pos"]
	var ally := ""
	for other in GameState.player_order:
		if other != id:
			ally = other
			break
	var pr: Presenter = main.map_view.presenter
	pr.floaters.clear()   # the last sample's words and rings go, so this one reads alone
	pr.rings.clear()
	for ev in DevGallery.stage_events(s, id, at, ally):
		pr.push(ev)
	_hold_pos = at + DevGallery.FOE_OFFSET
	_hold = 0.0 if s["event"]["type"] in ["monster_die", "reset", "descend", "party_fallen"] else 2.0
	panel.status_label.text = "Playing: %s" % s["name"]


func _hold_stage(delta: float) -> void:
	if _hold <= 0.0:
		return
	_hold -= delta
	var pr: Presenter = main.map_view.presenter
	if _hold > 0.0:
		if not pr.ghosts.has(DevGallery.FOE):
			pr.ghosts[DevGallery.FOE] = {"pos": _hold_pos, "name": "stage goblin", "key": DevGallery.FOE_KEY, "alpha": 1.0}
			main.map_view._tokens.queue_redraw()
	else:
		pr.ghosts.erase(DevGallery.FOE)
		pr.visual.erase(DevGallery.FOE)
		main.map_view._tokens.queue_redraw()


func _tick_play_all(delta: float) -> void:
	if _play_all.is_empty():
		return
	_play_all_clock -= delta
	if _play_all_clock <= 0.0 and not main.map_view.presenter.busy():
		play_sample(_play_all.pop_front())
		_play_all_clock = 0.9


## Plays a sound by its list name ("sfx/door_open", "music/combat", "ambience/crypt"); "" stops.
func play_sound(n: String) -> void:
	if main == null:
		return
	if n == "":
		_music.stop()
		return
	if n.begins_with("sfx/"):
		var played: String = main.audio.play_sfx([n.trim_prefix("sfx/")] as Array[String])
		panel.status_label.text = "Sound: %s" % (played if played != "" else "(no file: silence)")
		return
	var streams: Array = main.audio.assets.sounds(n)
	if streams.is_empty():
		panel.status_label.text = "No file for %s" % n
		return
	_music.bus = "Ambience" if n.begins_with("ambience") else "Music"
	_music.stream = streams[0]
	_music.play()
	panel.status_label.text = "Playing %s (Stop at the bottom of the list)" % n


# --- bots ---------------------------------------------------------------------------------------

## The smoke bot plays this game (Bots tab): one decision per tick, through real key
## presses (main.gd's smoke helpers), 4 ticks a second times the speed. It waits while any
## control has the focus or a menu is open, so its keys never press a button.
func _autoplay(delta: float) -> void:
	var on: bool = panel.autoplay and main.in_game
	if on != _was_autoplay:
		_was_autoplay = on
		main.map_view.presenter.time_scale = float(panel.speed) if on else 1.0
	if not on:
		return
	main.map_view.presenter.time_scale = float(panel.speed)
	if GameState.game_over:
		panel.autoplay_check.button_pressed = false
		GameState.add_log("system", "[debug] autoplay stopped: the party has fallen")
		return
	if get_viewport().gui_get_focus_owner() != null or main.pause_menu.visible or main.settings_screen.visible or main.sheet.visible or _screen != "":
		return
	_bot_clock -= delta
	if _bot_clock > 0.0:
		return
	_bot_clock = 0.25 / float(panel.speed)
	if not _bot_pending.is_empty():
		main._smoke_press(_bot_pending.pop_front())
		return
	if main._smoke_wants_second_wind():
		main._smoke_press(KEY_C)
	elif main._smoke_wants_shot():
		main._smoke_press(KEY_F)
		_bot_pending.append(KEY_F)
	elif main._smoke_wants_potion():
		main._smoke_press(KEY_Q)
	elif main._smoke_wants_door_key():
		main._smoke_press(KEY_E)
		if main._smoke_on_stairs():
			_bot_pending.append(KEY_E)
	else:
		var d: Vector2i = main._smoke_next_step()
		var keys := {Vector2i.UP: KEY_W, Vector2i.DOWN: KEY_S, Vector2i.LEFT: KEY_A, Vector2i.RIGHT: KEY_D}
		main._smoke_press(keys[d] if d != Vector2i.ZERO else KEY_SPACE)


## Room ids and kinds drawn over the map (Map tab, view only).
class _RoomLabels:
	extends Control
	var dev: DevMode

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if dev.main == null or GameState.dungeon == null:
			return
		var font := ThemeDB.fallback_font
		var size := UiTheme.size("secondary", dev.main.ui_scale)
		for r in GameState.dungeon.rooms:
			var rect: Rect2i = r["rect"]
			var at: Vector2 = dev.main.map_view.tile_to_screen(Vector2i(r["center"].x, rect.position.y))   # the room's top row
			var text := "%d  %s" % [int(r["id"]), str(r["kind"]) if GameState.world() == null else "%s (%s)" % [GameState.room_name(r), r["kind"]]]
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			draw_rect(Rect2(at - Vector2(w / 2 + 4, size), Vector2(w + 8, size + 6)), Color(0, 0, 0, 0.65))
			draw_string(font, at - Vector2(w / 2, 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, UiTheme.CANDLE)
