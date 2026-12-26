extends Node
## Entry scene and the coordinator of the UI. The screens are built in code, one file
## each under scripts/ui/ (docs/ARCHITECTURE.md, "UI"):
##   TitleScreen (title_screen.gd)    name, tagline, Play / Host / Join / Continue / Settings / Credits / Quit
##   LobbyScreen (lobby_screen.gd)    0.10.0: the table before the delve: hero cards, ready marks, the host's options
##   SettingsScreen (settings_screen.gd)  GM provider and privacy, volumes, UI scale, hints, controls, port
##   PauseMenu (pause_menu.gd)        Esc in a game: Resume, Settings, Credits, Leave game
##   CreditsScreen (credits_screen.gd)  attributions and licenses (from the title and the pause menu)
##   Hud (hud.gd)                     the HUD at the edges (0.9.0 T2): party frames, action bar and pips,
##                                    story page and talk box, turn bar, banner, where you are, hint callouts
##   Hints (hints.gd)                 which first-run hint to show, remembered in settings
##   CharSheet (char_sheet.gd)        I / pad right stick up / a click on your hero: sheet and inventory
##   MapTooltip (map_tooltip.gd)      the note beside the mouse over the map
## Mouse play is MouseController (scripts/input/mouse_controller.gd): hover, click, walk.
##   UiTheme (ui_theme.gd)            the one Theme, rebuilt when the UI scale changes
## This file wires them to the game: menu choices -> new game / host / join, input
## actions -> intents, game state -> HUD. The menu's fields keep their old names here
## (name_edit, heroes_spin, seed_edit, provider_option, ip_edit, lan_list, menu_status):
## they point into the TitleScreen (the hero: title.select_choice(); the world: title.select_world()).
## New options for a new game go in `title.game_options` (e.g. `_labeled(title.game_options, "World", OptionButton.new())`).

const MapViewScript := preload("res://scripts/world/map_view.gd")
const PROVIDERS := ["offline", "local", "claude"]

var cfg: ConfigFile
var gm: GameMaster
## The board (BoardView, 0.13.0 T0): the top-down MapView today; every call goes through
## BoardView's interface so the 2.5D board can stand in.
var board: BoardView
var in_game := false
var controlled_id := ""
var repeater: MoveRepeater
## 0.13.0: the move keys follow the screen on the turned 2.5D board (ScreenMoves.applies(board)).
var screen_moves: ScreenMoves
var audio: AudioDirector
var debug: DebugTools   # debug builds only
var perf: PerfOverlay   # F1 (debug builds) and Settings > Display > Show FPS (every build)
var dev_mode: Node      # DevMode, debug builds only
var ui_scale := 1.0
var save_choices := true   # off for command-line sessions, so test runs don't overwrite settings
var port_override := 0     # `--port=N` (command line) instead of [net] port
var host_addresses: Array = []   # while hosting: what friends can type (read once, when hosting starts)

# screens (scripts/ui/)
var title: TitleScreen
var end_screen: EndScreen         # 0.10.0 T1: the delve's end, won or lost (scripts/ui/end_screen.gd)
## 0.10.0 T1: the run length the next delve takes ([game] run_length, --run-length=); T2's lobby
## sets it with set_run_length(). "" is the setting's.
var run_length_choice := ""
var chronicle_enabled := true     # off for the bots' and the pictures' games
var _chronicle_page := ""         # the chronicle page of the delve on the end screen
var _closing_wait := false        # the chronicle page waits for the GM's closing paragraph (then it is written again with it)
var lobby_screen: LobbyScreen   # 0.10.0 T2: the table before the delve (host and friends)
var lobby_chat: ChatPanel       # 0.10.0 T3's chat in the lobby's chat_slot
var settings_screen: SettingsScreen
var credits_screen: CreditsScreen
var pause_menu: PauseMenu
var hints: Hints
var _settings_over_game := false
var _credits_over_game := false
var _hint_steps := 0       # moves made this session, for the hints that wait a little
## The targeting mode (fire, F): {actor, targets: [creature ids], index}, or {} when not
## aiming. View state only: nothing changes in the game until the shot is sent.
var _aim: Dictionary = {}
var _axis_down: Dictionary = {}   # action -> true while a trigger or stick holds it (edges for _just())
## Mouse play: path preview, clicks and click-to-move walks (docs/INPUT.md, "Mouse").
var mouse: MouseController
var tooltip: MapTooltip
## The difficulty the next delve starts with (0.10.0 T4: an id or {id: "custom", values}; Difficulty).
## The lobby (T2) and --difficulty= set it.
var difficulty_pick: Variant = "standard"
var _tooltip_more := false   # tooltip_more held: the long tooltip (MapTooltip.long_text)
var sheet: CharSheet
var inventory_panel: InventoryPanel   # 0.11.0 T3: the pack (J, the sheet's Inventory, the bar)
var shop_screen: ShopScreen           # 0.11.0 T3: the peddler (U, the bar's Trade where they stand)
var _mouse_screen := Vector2(-1, -1)   # where the pointer was last seen over the map
var _refreshed_frame := -1     # the process frame of the last refresh GameState.changed asked for
var _refresh_queued := false   # more changes came in that frame: one more refresh at its end
var state_refreshes := 0       # times the screen has followed the state (tests/test_hud.gd)

# menu widgets (inside the TitleScreen)
var menu: Control
var name_edit: LineEdit
var build_label: Label
var heroes_spin: SpinBox
var seed_edit: LineEdit
var provider_option: OptionButton
var ip_edit: LineEdit
var lan_list: ItemList
var menu_status: Label
var continue_button: Button

# HUD widgets (inside the Hud)
var hud: Hud
var fight: FightView   # turn bar, odds, camera follow, enemy speed, risky-move question (T3)
var spells: SpellView  # 0.8.0 T4: spell bar, pad spell wheel, cast mode and area previews, examine
var table: TableView   # 0.10.0 T3: chat (the talk box's channel), pings, spectating (scripts/view/table_view.gd)
var status_label: Label    # the HUD's text form (hidden); NETHUD prints its first line
var log_label: NarrationLog
var dice_roller: DiceRoller
var input_line: LineEdit
## The room the story page last opened a chapter for ([level, room id]).
var _chapter_room := []


func _ready() -> void:
	get_window().title = "Emberdeep %s" % ProjectSettings.get_setting("application/config/version", "?")
	cfg = Settings.load_config()
	InputBindings.apply(cfg)
	Palette.apply(cfg)
	UiTheme.apply(cfg)   # the UI font, before any screen is built
	Glyphs.apply(cfg)
	Glyphs.notifier.changed.connect(_refresh_glyphs)
	_new_repeater()
	ui_scale = Settings.ui_scale(cfg)
	hints = Hints.new(cfg)
	board = MapViewScript.new()
	board.visible = false
	add_child(board)
	mouse = MouseController.new(func(intent: Dictionary): Net.send_intent(intent), func(p: Vector2i, awake: bool) -> bool: return board.shows_creature(p, awake))   # whichever board draws
	mouse.click_to_move = bool(cfg.get_value("controls", "click_to_move", true))
	mouse.interval = repeater.interval
	audio = AudioDirector.new()
	add_child(audio)
	audio.apply_volumes(cfg)
	board.presenter.played.connect(audio.on_played)
	board.presenter.began.connect(audio.on_began)
	board.reduce_motion = Settings.reduce_motion(cfg)
	GameState.log_added.connect(audio.on_log)
	GameState.game_event.connect(audio.on_game_event)   # 0.12.0 T4: a new or loaded game's biome and music
	var ui := CanvasLayer.new()
	add_child(ui)
	_build_menu(ui)
	_build_hud(ui)
	dice_roller = DiceRoller.create(ui, board.presenter, cfg)   # over the map, under the menus
	dice_roller.visible = false   # in a game only (_show_game)
	hud.attach_dice(dice_roller)   # bottom-right, above the action bar (and the hint, when it shares the corner)
	_build_overlays(ui)
	fight = FightView.new()
	add_child(fight)
	fight.setup(hud, board, cfg, _acting_id)
	fight.dice = dice_roller
	fight.never_changed.connect(_save_cfg)
	spells = SpellView.new()
	add_child(spells)
	spells.setup(hud, board, _acting_id, func(intent: Dictionary): Net.send_intent(intent))
	spells.note_action = _note_action
	spells.aim_target = aim_target
	spells.next_item = _use_gear   # 0.11.0 T2: M while an item is aimed
	table = TableView.new()   # 0.10.0 T3: chat, pings, spectate
	add_child(table)
	table.setup(self)
	perf = PerfOverlay.new()   # the compact readout keeps clear of the HUD and the dice
	perf.hud = hud
	perf.dice = dice_roller
	add_child(perf)
	perf.apply_settings(cfg)
	_apply_ui_scale()
	GameState.log_added.connect(_on_log)
	GameState.changed.connect(_on_game_changed)
	GameState.game_event.connect(_on_event_for_hints)
	Net.status.connect(func(t): menu_status.text = t)
	Net.lan_game_found.connect(_on_lan_found)
	Net.joined.connect(_show_game)
	Net.disconnected.connect(_return_to_menu)
	Net.lobby_entered.connect(_on_lobby_entered)
	Net.lobby_changed.connect(_on_lobby_changed)
	GameState.game_event.connect(_autosave_on_level)
	Net.start_discovery()
	if OS.is_debug_build():
		debug = DebugTools.new()
		debug.board = board
		debug.acting_id = _acting_id
		debug.perf = perf
		debug.reload_assets = func():
			board.reload_art()
			audio.reload_sounds()
		add_child(debug)
	var args := _apply_view_args(OS.get_cmdline_user_args())   # 0.13.0 T6: Settings > Display > View, --view=
	PerfCounters.apply_args(args)   # --perf-log=FILE: a CSV row a second (docs/DEBUG.md)
	if OS.is_debug_build():
		dev_mode = DevMode.attach(self, args)   # F10 panel, --dev, --dev-shots, --dev-probe (docs/DEBUG.md)
	elif "--dev" in args or "--dev-probe" in args:
		print("dev mode needs a debug build")   # a release build: the title starts as usual
		if "--dev-probe" in args:
			print("DEV=off")
			get_tree().quit.call_deferred(0)
	for a in args:
		if a.begins_with("--fake-version=") and OS.is_debug_build():
			Net.version_override = a.trim_prefix("--fake-version=")
	_apply_choice_args(args)
	_apply_run_args(args)
	if get_tree().current_scene != self:
		chronicle_enabled = false   # a test scene's main: the player's own chronicle stays out of it
	for a in args:   # the bots play through keys and clicks: they never get the risky-move question
		if a in ["--smoke", "--bot", "--bot-mouse"] or a.begins_with("--bot=") or a.begins_with("--replay="):
			fight.guard.enabled = false
	if "--play" in args:
		_quick_play.call_deferred(args)
	if "--smoke" in args:
		_run_smoke.call_deferred()
	_quick_net.call_deferred(args)
	for a in args:
		if a.begins_with("--replay="):
			_run_replay.call_deferred(a.trim_prefix("--replay="), "--watch" in args)
	if OS.is_debug_build():
		_ui_shots.call_deferred(args)


func _new_repeater() -> void:
	repeater = MoveRepeater.new(float(cfg.get_value("controls", "move_repeat_delay")), float(cfg.get_value("controls", "move_repeat_interval")))
	if screen_moves == null:
		screen_moves = ScreenMoves.new(repeater)
	else:
		screen_moves.reset(repeater)
	if mouse:
		mouse.interval = repeater.interval


# --- menu ------------------------------------------------------------------------

func _build_menu(ui: CanvasLayer) -> void:
	title = TitleScreen.new(cfg)
	ui.add_child(title)
	menu = title
	name_edit = title.name_edit
	build_label = title.build_label
	heroes_spin = title.heroes_spin
	seed_edit = title.seed_edit
	provider_option = title.provider_option
	ip_edit = title.ip_edit
	lan_list = title.lan_list
	menu_status = title.menu_status
	continue_button = title.continue_button
	title.play_requested.connect(_start_local)
	title.host_requested.connect(_open_table)   # 0.10.0 T2: the lobby first (`--host` on the command line still starts at once)
	title.host_continue_requested.connect(func(slot: String): _open_table(slot))
	title.join_requested.connect(_join)
	title.continue_requested.connect(_continue)
	title.settings_requested.connect(_open_settings.bind(false))
	title.credits_requested.connect(_open_credits.bind(false))
	title.quit_requested.connect(_quit)
	provider_option.item_selected.connect(func(i: int): cfg.set_value("gm", "provider", PROVIDERS[i]))
	title.show_main()


## The pause menu and the settings screen, above the HUD (settings on top: it opens
## from both the title and the pause menu).
func _build_overlays(ui: CanvasLayer) -> void:
	sheet = CharSheet.new()   # under the pause menu: Esc in the sheet closes it first
	ui.add_child(sheet)
	sheet.is_mine = func(id: String) -> bool: return GameState.players.has(id) and int(GameState.players[id]["owner"]) == Net.local_peer_id()
	sheet.use_requested.connect(_on_sheet_use)
	sheet.long_rest_requested.connect(func(id: String): Net.send_intent({"type": "long_rest", "actor": id}))
	sheet.closed.connect(_refresh_mouse)
	# the sheet took the stick's events while open: whether it is still pushed decides
	# whether the next push opens it again (_just)
	sheet.closed.connect(func(): _axis_down["sheet"] = InputBindings.axis_held("sheet"))
	_build_treasure(ui)
	pause_menu = PauseMenu.new()
	ui.add_child(pause_menu)
	pause_menu.resume_requested.connect(_close_pause)
	pause_menu.settings_requested.connect(_open_settings.bind(true))
	pause_menu.credits_requested.connect(_open_credits.bind(true))
	pause_menu.leave_requested.connect(_leave_game)
	settings_screen = SettingsScreen.new(cfg)
	ui.add_child(settings_screen)
	settings_screen.changed.connect(_on_setting_changed)
	settings_screen.closed.connect(_on_settings_closed)
	lobby_screen = LobbyScreen.new()   # 0.10.0 T2: over the title, under settings
	ui.add_child(lobby_screen)
	ui.move_child(lobby_screen, title.get_index() + 1)
	lobby_screen.start_requested.connect(_start_lobby_delve)
	lobby_screen.leave_requested.connect(_leave_lobby)
	lobby_screen.ready_changed.connect(func(on: bool): Net.set_ready(on))
	lobby_screen.option_changed.connect(_on_lobby_option)
	_build_lobby_chat()
	credits_screen = CreditsScreen.new()
	ui.add_child(credits_screen)
	credits_screen.closed.connect(_on_credits_closed)
	_build_end_screen(ui)


## The setting ("world") the host's delve uses: Random (picked from the seed), the
## classic dungeon, or one of game/data/settings/: the title's world cards (0.9.0 T4),
## remembered as [world] setting.
func _select_world(want: String) -> void:
	title.select_world(want)


func _world_choice() -> String:
	return title.world_choice()


func _column(row: HBoxContainer) -> VBoxContainer:
	return title.column(row)


func _select_choice(choice: Dictionary) -> void:
	title.select_choice(choice)


## The hero this player picked in the menu: {class, species, background}.
func _my_choice() -> Dictionary:
	return title.my_hero()   # the build and the looks (0.9.0)


func _update_build_label() -> void:
	title.update_build_label()


## `--class=X --species=Y --background=Z` on the command line pick the menu's hero;
## `--build=JSON` adds hand-picked parts (Character.CUSTOM_KEYS, e.g.
## `--build={"method":"pointbuy","scores":{...},"equipment":"b"}`), clamped like a hello;
## `--looks=JSON` the hero's looks (Looks.PARTS, every id known, else the defaults);
## `--world=ID|random|classic` picks the world; `--difficulty=story|standard|grim|custom:knob=v,...`
## the next delve's difficulty (0.10.0; Difficulty, the lobby sets `difficulty_pick` too).
func _apply_choice_args(args: PackedStringArray) -> void:
	var raw := {}
	for a in args:
		if a.begins_with("--world="):
			_select_world(a.trim_prefix("--world="))
		if a.begins_with("--difficulty="):
			difficulty_pick = Difficulty.parse(a.trim_prefix("--difficulty="))
		for key in ["class", "species", "background"]:
			if a.begins_with("--%s=" % key):
				raw[key] = a.trim_prefix("--%s=" % key)
		if a.begins_with("--build="):
			var parsed = JSON.parse_string(a.trim_prefix("--build="))
			if typeof(parsed) == TYPE_DICTIONARY:
				for k in Character.CUSTOM_KEYS:
					if parsed.has(k):
						raw[k] = parsed[k]
		if a.begins_with("--looks="):   # 0.9.0: {skin, hair, hair_style, beard, mark, cloak, height} (Looks)
			var parsed_looks = JSON.parse_string(a.trim_prefix("--looks="))
			if typeof(parsed_looks) == TYPE_DICTIONARY:
				raw["looks"] = parsed_looks
	if raw.is_empty():
		return
	var ch := Character.choice(raw.merged({"class": _my_choice()["class"]}))
	_select_choice(ch)


func _labeled(parent: Control, text: String, control: Control) -> Control:
	return title.labeled(parent, text, control)


func _button(parent: Control, text: String, cb: Callable) -> void:
	title.button(parent, text, cb)


func _save_cfg() -> void:
	if save_choices:
		Settings.save_config(cfg)


func _quit() -> void:
	Net.leave()
	get_tree().quit()


# --- settings and the pause menu ----------------------------------------------------

func _open_settings(over_game: bool) -> void:
	_settings_over_game = over_game
	pause_menu.close()
	title.visible = false
	settings_screen.open(over_game)


func _open_credits(over_game: bool) -> void:
	_credits_over_game = over_game
	pause_menu.close()
	title.visible = false
	credits_screen.open(over_game)


func _on_credits_closed() -> void:
	if _credits_over_game and in_game:
		_open_pause()
		return
	title.reopen()
	title.focus_first([title.credits_button])


func _on_settings_closed() -> void:
	_save_cfg()
	if _settings_over_game and in_game:
		_open_pause()
		return
	provider_option.select(maxi(0, PROVIDERS.find(str(cfg.get_value("gm", "provider")))))
	title._update_provider_note()
	title.reopen()


## Settings apply as they change (the screen writes `cfg`; saved when it closes).
func _on_setting_changed(section: String, key: String) -> void:
	match section:
		"audio":
			audio.apply_volumes(cfg)
		"ui":
			if key == "follow_turns":
				fight.apply_settings(cfg)
			elif key == "reduce_motion":
				_apply_reduce_motion()
			elif key == "show_fps":
				perf.apply_settings(cfg)
			elif key == "view":
				apply_view(ViewSetting.from_cfg(cfg))
			elif key == "colours":
				Palette.apply(cfg)
				board.redraw()
				if in_game:
					_on_state_changed()
			else:
				ui_scale = Settings.ui_scale(cfg)
				_apply_ui_scale()
		"input":
			_refresh_glyphs()
		"controls":
			if key == "glyphs":
				Glyphs.apply(cfg)
			fight.apply_settings(cfg)
			_new_repeater()
			mouse.click_to_move = bool(cfg.get_value("controls", "click_to_move", true))
			mouse.invalidate()
		"hints":
			_update_hint()


func _open_pause() -> void:
	_new_repeater()   # forget a held move
	mouse.stop("menu")
	_set_hover(MouseController.NO_TILE)
	input_line.release_focus()
	var status := ""
	var warning := ""
	if Net.is_hosting():
		var n := Net.accepted_peers().size()
		status = "You are hosting; %s. The game goes on while this menu is open." % ("no friends have joined yet" if n == 0 else "%d friend%s at the table" % [n, "" if n == 1 else "s"])
		warning = "Leave and close the table? %s" % ("Nobody else is here yet." if n == 0 else "Your friends go back to their title screens.")
	elif Net.is_online():
		status = "The game goes on at the host's table while this menu is open."
	else:
		status = "Nothing moves while this menu is open."
		if not GameState.game_over:
			warning = "Leave this delve? Anything since your last quick save (%s) is lost." % Hints.keys_for("quick_save")
	pause_menu.open(status, warning)


func _close_pause() -> void:
	pause_menu.close()


func _leave_game() -> void:
	pause_menu.close()
	if Net.is_hosting():
		Net.leave()
		_return_to_menu("You closed the table. Your friends went back to their title screens.")
	elif Net.is_online():
		Net.leave()
		_return_to_menu("You left the table.")
	else:
		_return_to_menu("")


func _save_menu_choices() -> void:
	if not save_choices:
		return
	cfg.set_value("player", "name", name_edit.text.strip_edges())
	var ch := _my_choice()
	for key in ["class", "species", "background"]:
		cfg.set_value("player", key, ch[key])
	cfg.set_value("player", "build", title.custom.duplicate(true))   # {} for the quick build
	cfg.set_value("player", "looks", title.looks.duplicate())   # 0.9.0: {} for the hero's defaults
	cfg.set_value("gm", "provider", PROVIDERS[provider_option.selected])
	cfg.set_value("world", "setting", _world_choice())
	Settings.save_config(cfg)


func _start_local() -> void:
	_save_menu_choices()
	_start_gm()
	var names := _local_hero_names()
	_apply_run_options()
	GameState.difficulty_choice = difficulty_pick   # 0.10.0: the host's difficulty for this delve
	GameState.new_game(seed_edit.text.to_int(), names, 1, Character.party_choices(_titled(_my_choice()), names.size()), _world_choice())
	_show_game()


## The heroes played on this screen: you, plus companions for hot-seat players
## (each companion the next class, so a hot-seat party is varied; Character.party_choices()).
func _local_hero_names() -> Array:
	var names: Array = [name_edit.text]
	for i in range(1, int(heroes_spin.value)):
		names.append("Companion %d" % (i + 1))
	return names


func _net_port() -> int:
	return port_override if port_override > 0 else Settings.net_port(cfg)


func _continue() -> void:
	_save_menu_choices()
	_start_gm()
	if _load_quicksave():
		_show_game()


## Loads the quick save into a local game. Returns false (and says why) on failure.
func _load_quicksave() -> bool:
	var r := SaveGame.load_slot(SaveGame.QUICK)
	if r["error"] != "":
		if in_game:
			GameState.add_log("system", "Could not load: " + str(r["error"]))
		else:
			menu_status.text = "Could not load the quick save: " + str(r["error"])
		return false
	if gm:
		gm.history = r["extra"].get("gm_history", [])
		gm.story = r["extra"].get("gm_story", [])
	_show_game()
	GameState.add_log("system", "Loaded.")
	return true


func _host_lan() -> void:
	_save_menu_choices()
	if Net.host(name_edit.text, _net_port()) != OK:
		return
	host_addresses = Net.lan_addresses().slice(0, 2)
	_start_gm()
	var names := _local_hero_names()
	_apply_run_options()
	GameState.difficulty_choice = difficulty_pick   # 0.10.0: the host's difficulty for this delve
	GameState.new_game(seed_edit.text.to_int(), names, 1, Character.party_choices(_titled(_my_choice()), names.size()), _world_choice())
	_show_game()


# --- the lobby, reconnect and saves with friends (0.10.0 T2; docs/NETWORKING.md "Lobby") ---

## Host for friends > Open the table, or Continue with friends (`slot`: a saved delve): hosting
## starts and the lobby opens; the delve starts from it (_start_lobby_delve()).
func _open_table(slot: String = "") -> void:
	_save_menu_choices()
	var resume := {}
	if slot != "":
		var r := SaveGame.read_path(title.saves_dir.path_join(slot + SaveGame.EXT), slot)   # the folder the title lists
		if r["error"] != "":
			menu_status.text = "Could not continue that delve: " + str(r["error"])
			return
		resume = r["data"]
	if Net.host(name_edit.text, _net_port()) != OK:
		return
	host_addresses = Net.lan_addresses().slice(0, 2)
	var names := _local_hero_names()
	var choices := Character.party_choices(_my_choice(), names.size())
	var heroes: Array = []
	for i in names.size():
		heroes.append({"name": names[i], "hero": choices[i]})
	title.visible = false
	_fresh_table_talk()
	Net.open_lobby(heroes, _lobby_options(), resume, slot)


## 0.10.0: T3's chat panel in T2's lobby (its chat_slot), a card of its own with a talk box. The
## lines are Chatter's, so what the table said in the lobby is on the story page's Chat tab in
## the game.
func _build_lobby_chat() -> void:
	var box := lobby_screen.card(lobby_screen.chat_slot, "Table talk", 0)
	var chat := ChatPanel.build_into(box)
	lobby_screen.sized(chat, Vector2(0, 130))
	lobby_screen.ui_scale_changed.connect(chat.set_ui_scale)
	lobby_chat = chat


## The lobby's first options: the title's world and game master, [net] away, and every
## LobbyScreen.OPTIONS slot from [delve] <key> (LobbyScreen.default_options()).
func _lobby_options() -> Dictionary:
	var o := LobbyScreen.default_options(cfg)
	o["world"] = _world_choice()
	o["gm"] = PROVIDERS[maxi(0, provider_option.selected)]
	var away := str(cfg.get_value("net", "away", Net.away_mode))
	o["away"] = away if away in Net.AWAY_MODES else "pass"
	# 0.10.0: the run length is T1's choice ([game] run_length, --run-length=); the difficulty
	# --difficulty='s when one was given, else [delve] difficulty (LobbyScreen.default_options).
	var length := run_length_choice if run_length_choice != "" else str(cfg.get_value("game", "run_length", ""))
	o["run_length"] = Run.clamp_length(length)
	var pick_id := str(difficulty_pick.get("id", "")) if typeof(difficulty_pick) == TYPE_DICTIONARY else str(difficulty_pick)
	if pick_id != Difficulty.STANDARD and LobbyScreen.option_ids("difficulty").has(pick_id):
		o["difficulty"] = pick_id
	o["difficulty_note"] = _difficulty_note(str(o.get("difficulty", Difficulty.STANDARD)))
	return o


## The lobby's difficulty id as a Difficulty choice (T4): a preset's id, or Custom with the host's
## values: --difficulty=custom:... when given, else [delve] custom_difficulty ("custom:knob=v,..."
## as --difficulty= takes it), else custom at the standard values.
func lobby_difficulty(id: String) -> Variant:
	if id != Difficulty.CUSTOM:
		return id if LobbyScreen.option_ids("difficulty").has(id) else Difficulty.STANDARD
	if typeof(difficulty_pick) == TYPE_DICTIONARY and str(difficulty_pick.get("id", "")) == Difficulty.CUSTOM:
		return difficulty_pick
	var saved := str(cfg.get_value("delve", "custom_difficulty", ""))
	if saved.begins_with(Difficulty.CUSTOM):
		return Difficulty.parse(saved)
	return {"id": Difficulty.CUSTOM, "values": {}}


## What everyone at the table reads for the difficulty: "Story", "Custom (Foes per room x0.9, ...)".
func _difficulty_note(id: String) -> String:
	return Difficulty.describe(Difficulty.resolve(lobby_difficulty(id)))


func _on_lobby_entered() -> void:
	title.visible = false
	menu_status.text = ""
	_fresh_table_talk()


## A new table (hosting one, or sitting down at a friend's): a new chat, in the lobby's panel and
## the game's Chat tab alike (what is said from here on carries into the game).
func _fresh_table_talk() -> void:
	Chatter.reset()
	if lobby_chat:
		lobby_chat.clear_lines()
	if hud and hud.story_page and hud.story_page.chat:
		hud.story_page.chat.clear_lines()


func _on_lobby_changed(view: Dictionary) -> void:
	if view.is_empty() or in_game:
		return
	if Net.is_hosting():
		lobby_screen.set_address(_hosting_line())
		lobby_screen.show_lobby(view, true, 1)
	elif Net.is_online():
		lobby_screen.set_address("")
		lobby_screen.show_lobby(view, false, Net.local_peer_id())
	_bot_lobby_line(view)


## The host changed one of the delve's options in the lobby: everyone sees it; it is kept in
## settings for next time ([world] setting, [gm] provider, [net] away, [delve] <key>).
func _on_lobby_option(key: String, value: String) -> void:
	if not Net.set_lobby_option(key, value):
		return
	match key:
		"run_length":
			set_run_length(value)   # T1's [game] run_length
		"difficulty":
			Net.set_lobby_option("difficulty_note", _difficulty_note(value))
			cfg.set_value("delve", key, value)
		"world":
			title.select_world(value if value != "" else "classic")
			cfg.set_value("world", "setting", value)
		"gm":
			provider_option.select(maxi(0, PROVIDERS.find(value)))
			cfg.set_value("gm", "provider", value)
		"away":
			cfg.set_value("net", "away", value)
		_:
			cfg.set_value("delve", key, value)
	if save_choices:
		Settings.save_config(cfg)


func _leave_lobby() -> void:
	var hosting := Net.is_hosting()
	Net.leave()
	_return_to_menu("You closed the table." if hosting else "You left the table.")


## Host: Start the delve (only when every friend is ready): a new delve for the lobby's party,
## or the saved delve continued with each friend in their own hero. False if not yet.
func _start_lobby_delve() -> bool:
	if not Net.is_hosting() or not Net.can_start():
		return false
	_start_gm()
	if not Net.lobby_resume.is_empty():
		var extra: Dictionary = Net.lobby_resume.get("extra", {}) if typeof(Net.lobby_resume.get("extra")) == TYPE_DICTIONARY else {}
		var err := Net.start_resumed()
		if err != "":
			Net.leave()
			_return_to_menu("Could not continue the delve: " + err)
			return false
		if gm:
			gm.history = extra.get("gm_history", [])
			gm.story = extra.get("gm_story", [])
		_show_game()
		return true
	var world := str(Net.lobby_options.get("world", _world_choice()))
	var party := Net.lobby_party()
	# 0.10.0: the host's run length (T1: set_run_length, then the run options) and difficulty
	# (T4: Difficulty's choice, custom with the host's values) from the lobby's options.
	set_run_length(str(Net.lobby_options.get("run_length", "")))
	_apply_run_options()
	difficulty_pick = lobby_difficulty(str(Net.lobby_options.get("difficulty", Difficulty.STANDARD)))
	Net.close_lobby()
	GameState.new_game_with_party(seed_edit.text.to_int(), party, world, difficulty_pick)
	_show_game()
	return true


## What a save holds besides the rules: the GM's conversation and, when hosting, the seats
## friends may come back to (Net.save_seats()).
func _save_extra() -> Dictionary:
	var extra := {"gm_history": gm.history if gm else [], "gm_story": gm.story if gm else []}
	if Net.is_hosting():
		extra["seats"] = Net.save_seats()
	return extra


## F5: a quick save (the host's or a local game's). With friends, only out of a fight.
func _quick_save() -> void:
	if Net.is_hosting() and GameState.mode == "combat":
		GameState.add_log("system", "With friends, saves are made out of a fight: finish it first.")
		return
	var err := SaveGame.write(SaveGame.QUICK, _save_extra())
	GameState.add_log("system", "Saved." if err.is_empty() else "Could not save: " + err)


## The host autosaves on each new level of a delve with friends (SaveGame.AUTO; Host > Continue
## with friends lists it). No log line: the log is part of the game, and this is not an input.
func _autosave_on_level(ev: Dictionary) -> void:
	if ev.get("type") == "descend" and Net.is_hosting():
		(func():
			var err := SaveGame.write(SaveGame.AUTO, _save_extra())
			print("AUTOSAVE level=%d %s" % [GameState.dungeon_level + 1, "ok" if err == "" else err])).call_deferred()


## Host, after a party wipe: a new delve with everyone still here. Our heroes come
## back, and each connected friend gets a fresh hero with the same name.
func _restart_online() -> void:
	_start_gm()
	_apply_run_options()
	GameState.new_game_with_party(seed_edit.text.to_int(), GameState.party_for_restart(Net.accepted_peers()), _world_choice())


func _join(address: String) -> void:
	if address.is_empty():
		return
	_save_menu_choices()
	Net.join(address, name_edit.text, _net_port(), _my_choice())


func _on_lan_found(info: Dictionary) -> void:
	title.add_lan_game(info)


## The game ended (we left, or the host quit, refused us, was unreachable): back to
## the title, saying why. From inside a game it opens the title's main page; a join
## that failed before the game started stays on the Join page to try again.
func _return_to_menu(reason: String) -> void:
	var was_in_game := in_game
	in_game = false
	_new_repeater()
	input_line.release_focus()
	hud.visible = false
	hud.show_hint("", "")
	board.visible = false
	dice_roller.clear()   # the last game's roll must not show over the title
	dice_roller.visible = false
	pause_menu.close()
	settings_screen.visible = false
	credits_screen.visible = false
	lobby_screen.close()
	log_label.clear_entries()
	_chapter_room = []
	title.clear_lan_games()   # stale entries; live hosts re-announce within a second
	controlled_id = ""
	spells.clear()
	_aim = {}
	board.targeting = {}
	mouse.stop("left")
	sheet.close()
	_set_hover(MouseController.NO_TILE)
	if was_in_game:
		title.mode = ""
	title.reopen(reason)
	menu_status.text = reason


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Net.leave()   # tells friends at once that the host (or this friend) left


## The GM lives on the host. Clients never create one.
func _start_gm() -> void:
	if gm:
		GameState.gm_event.disconnect(gm._on_gm_event)
		gm.queue_free()
	gm = GameMaster.new()
	add_child(gm)
	gm.setup(_make_provider())


func _make_provider() -> GMProvider:
	match PROVIDERS[provider_option.selected]:
		"local":
			var p := LocalLLMProvider.new()
			p.url = str(cfg.get_value("gm", "local_url"))
			p.model = str(cfg.get_value("gm", "local_model"))
			return p
		"claude":
			var key := Settings.claude_api_key(cfg)
			if key.is_empty():
				GameState.add_log("system", "No ANTHROPIC_API_KEY found; using the offline storyteller.")
				return OfflineProvider.new()
			var p := AnthropicProvider.new()
			p.api_key = key
			p.model = str(cfg.get_value("gm", "claude_model"))
			p.effort = str(cfg.get_value("gm", "claude_effort"))
			return p
	return OfflineProvider.new()


# --- HUD -------------------------------------------------------------------------

func _build_hud(ui: CanvasLayer) -> void:
	hud = Hud.new()
	hud.visible = false
	ui.add_child(hud)
	status_label = hud.status_label
	log_label = hud.log_label
	log_label.reduce_motion = Settings.reduce_motion(cfg)
	input_line = hud.input_line
	input_line.text_submitted.connect(_on_say)
	# Godot 4.4+: Esc stops editing but keeps the focus, which would swallow every game
	# key after it; leaving the box gives the keys back to the game
	input_line.editing_toggled.connect(func(on: bool):
		if not on:
			input_line.release_focus())
	hud.action_pressed.connect(_on_bar_action)
	hud.party_picked.connect(func(id: String):
		if in_game:
			_open_sheet(id))
	tooltip = MapTooltip.new()
	ui.add_child(tooltip)
	hud.side_width_changed.connect(func(w: float): board.hud_width = roundi(w))
	hud.hint_dismissed.connect(func():
		hints.mark_done(hud.hint_id())
		_save_cfg()
		_update_hint())


## One theme for every screen (UiTheme): text size, spacing and the HUD's width follow
## the player's UI scale, live. The map is not scaled (it has its own camera).
func _apply_ui_scale() -> void:
	UiTheme.apply(cfg)   # the UI font (settings [ui] font), also the fallback font draw code uses
	UiTheme.scale = ui_scale
	var theme := UiTheme.theme(ui_scale)
	for screen in [title, lobby_screen, hud, sheet, pause_menu, settings_screen, credits_screen]:
		screen.theme = theme
		screen.set_ui_scale(ui_scale)
	tooltip.theme = theme
	if end_screen:   # 0.10.0 T1
		end_screen.theme = theme
		end_screen.set_ui_scale(ui_scale)
	for screen in [inventory_panel, shop_screen]:   # 0.11.0 T3
		if screen:
			screen.theme = theme
			screen.set_ui_scale(ui_scale)
	board.hud_width = roundi(hud.side_width)
	if dice_roller:
		dice_roller.set_ui_scale(ui_scale)
	if perf:
		perf.set_ui_scale(ui_scale)
	if table:
		table.set_ui_scale(ui_scale)
	board.redraw()


## Reduce motion (settings: ui.reduce_motion), live: the map (shake, nudges, torch
## flicker), the dice (land at once) and the narration (appears whole).
func _apply_reduce_motion() -> void:
	var on := Settings.reduce_motion(cfg)
	board.reduce_motion = on
	hud.reduce_motion = on
	log_label.reduce_motion = on
	if on:
		log_label.finish()
	if dice_roller:
		dice_roller.reduce_motion = on
	if table:
		table.set_reduce_motion(on)


## 0.13.0 T0: puts board `b` in place of the current one, live (Settings > Display > View: T6
## calls it with a new MapView or 2.5D board): `b` adopts the old board's Presenter, art and
## settings, takes its place in the tree and its overlays (the pings), and every caller is
## pointed at it. View only.
## 0.13.0 T4: the point the map tooltip keeps clear of: the acting hero's figure where the
## board draws it (its middle: on the 2.5D board a standing figure reaches well above its
## square), else its square's centre.
func _tooltip_avoid(id: String) -> Vector2:
	var at = board.token_anchor(id, "center")
	return at if at != null else board.tile_to_screen(GameState.players[id]["pos"])


func set_board(b: BoardView) -> void:
	var old := board
	b.adopt(old)
	b.visible = old.visible
	add_child(b)
	move_child(b, old.get_index())
	board = b
	fight.set_board(b)
	spells.board = b
	if debug:
		debug.board = b
	if table and table.pings and old.is_ancestor_of(table.pings):   # 0.13.0 T6: a board may keep its overlays in a child (Board3D's overlay)
		table.pings.get_parent().remove_child(table.pings)
		b.attach_overlay(table.pings)
	remove_child(old)
	old.queue_free()
	b.refresh()


## 0.13.0 T6: shows the game through view `v` ("2.5d" or "top_down", ViewSetting): a new board
## of that kind in place of the current one (set_board), unless it is that kind already. A view
## this build lacks (no 2.5D board yet) falls back to the top-down one. Local only: nothing is
## recorded or sent. Returns the view now on screen.
func apply_view(v: String) -> String:
	var want := ViewSetting.usable(v)
	if want != v:
		print("VIEW %s is not in this build: %s" % [v, want])
	if ViewSetting.view_of(board) != want:
		set_board(ViewSetting.new_board(want))
	ViewSetting.active = want
	return want


## At start: the view from `--view=` (this run only, never saved) or settings.cfg's [ui] view
## (a test scene's main starts top-down whatever the player's file says, so tests don't depend
## on it; `--view=` still picks).
## A `--view=2.5d` picture run (--ui-shots, --dev-shots) in a build without the 2.5D board takes
## no pictures (they would only repeat the top-down ones): it says so and quits 0. Returns the
## arguments the rest of _ready() reads (none when it quits).
func _apply_view_args(args: PackedStringArray) -> PackedStringArray:
	for a in args:   # debug builds: another 2.5D board, e.g. the harness's STUB (res://tests/stub_board_3d_t6.gd)
		if a.begins_with("--board3d=") and OS.is_debug_build():
			ViewSetting.board_3d_path = a.trim_prefix("--board3d=")
	var asked := ViewSetting.from_args(args)
	var v := asked
	if v == "":
		v = ViewSetting.from_cfg(cfg) if get_tree().current_scene == self else ViewSetting.TOP_DOWN
	if asked == ViewSetting.VIEW_25D and not ViewSetting.available(asked):
		for a in args:
			if a.begins_with("--ui-shots=") or a.begins_with("--dev-shots="):
				print("VIEWSHOTS skipped view=2.5d: this build has no 2.5D board (%s)" % ViewSetting.board_3d_path)
				get_tree().quit.call_deferred(0)
				return PackedStringArray()
	var on := apply_view(v)
	if asked != "":
		print("VIEW %s" % on)
	return args


func _show_game() -> void:
	in_game = true
	title.visible = false
	lobby_screen.close()
	settings_screen.visible = false
	credits_screen.visible = false
	pause_menu.close()
	hud.visible = true
	board.visible = true
	dice_roller.clear()
	dice_roller.visible = true
	board.reset_zoom()
	get_viewport().gui_release_focus()   # no menu button may keep focus: game keys must reach the game
	controlled_id = ""
	_hint_steps = 0
	table.on_game_shown()   # 0.10.0 T3: a new local game, a new chat; no old pings
	_on_state_changed()


## Hero ids change when a new delve starts or a friend leaves: whenever the hero we
## control is gone or isn't ours, take our first hero (a standing one if we can).
func _ensure_controlled() -> void:
	if GameState.players.has(controlled_id) and int(GameState.players[controlled_id]["owner"]) == Net.local_peer_id():
		return
	controlled_id = ""
	for id in GameState.player_order:
		if int(GameState.players[id]["owner"]) == Net.local_peer_id():
			if controlled_id == "":
				controlled_id = id
			if int(GameState.players[id]["hp"]) > 0:
				controlled_id = id
				break


## Notes the device of every input, so button pictures follow the one used last (Glyphs).
func _input(event: InputEvent) -> void:
	Glyphs.note_event(event)


## The action bar, hint and banner again, in the pictures of the device now in use.
func _refresh_glyphs() -> void:
	if hud == null:
		return
	hud.refresh_glyphs()
	if in_game:
		if hud.hint_id() != "":
			hud.show_hint(hud.hint_id(), Hints.template(hud.hint_id()))   # the words change with the device too


func _unhandled_input(event: InputEvent) -> void:
	if not in_game or pause_menu.visible or settings_screen.visible or credits_screen.visible or sheet.visible or _treasure_open():
		return   # menus over the game take their own keys (Esc / B closes them)
	fight.on_input(event)   # a press skips creatures' animation (and still does its job)
	if (event.is_action_pressed("cancel") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)) and fight.cancel():
		get_viewport().set_input_as_handled()
		return   # Esc or a right click answers "stay" to the risky-move question
	if event is InputEventMouse:
		_mouse_input(event)
		return
	if mouse.walking() and ((event is InputEventKey and event.pressed and not event.echo) or (event is InputEventJoypadButton and event.pressed)):
		mouse.stop("key")   # any key takes over from a click-to-move walk; Esc only stops it
		if event.is_action_pressed("cancel") or event.is_action_pressed("pause"):
			get_viewport().set_input_as_handled()
			return
	if input_line.has_focus():
		if event.is_action_pressed("cancel"):
			input_line.release_focus()
			get_viewport().set_input_as_handled()
		return
	if table.on_input(event):   # 0.10.0 T3: the ping mode, P, and Tab while spectating
		get_viewport().set_input_as_handled()
		return
	if not _aim.is_empty():
		_aim_input(event)
		return
	if not spells.casting() and not hud.radial.visible and _bar_input(event):   # 0.9.0: LB/RB walk the action bar
		get_viewport().set_input_as_handled()
		return
	if spells.on_input(event):   # the spell keys and wheel, the cast mode, examine (SpellView)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadMotion:
		# triggers (fire, class feature) and right-stick pushes (sheet up, search down) act
		# once per pull, not on every motion event
		var pulled := ""
		for action in ["fire", "class_action", "sheet", "search"]:
			if _just(event, action):
				pulled = action
		if pulled != "" and pulled != "fire":
			_note_action(pulled)   # fire's hint is done when the shot goes (_aim_fire)
		if pulled == "fire":
			_start_aim()
		elif pulled == "class_action":
			Net.send_intent(_class_intent(1))
		elif pulled == "sheet":
			_open_sheet(_acting_id())
		elif pulled == "search":
			_search_or_descend()
		if pulled != "":
			get_viewport().set_input_as_handled()
			return
	if _screen_move_input(event):
		return
	for action in InputBindings.MOVES:
		if event.is_action_released(action):
			repeater.release(InputBindings.MOVES[action])
		elif event.is_action_pressed(action):
			# moves fire on the press itself (no waiting for the next frame); holding
			# repeats on the game's clock in _process
			_send_move(repeater.press(InputBindings.MOVES[action]))
			_hint_steps += 1
			_note_action(action)
			get_viewport().set_input_as_handled()
			return
	for action in ["end_turn", "switch_hero", "use_item", "talk", "class_action", "class_action_2", "class_action_3", "disengage", "help_action", "shove", "parley", "sheet", "search"]:
		if event.is_action_pressed(action):
			_note_action(action)
	for action in KEY_ACTIONS:
		if event.is_action_pressed(action) and _key_applies(action, event):
			_do_action(action)
			get_viewport().set_input_as_handled()
			return


## The keys' actions in the order a press is read (the first that applies wins: a shared pad
## button, like Start for Shove and a new delve, goes to the one whose moment it is).
const KEY_ACTIONS := ["fire", "sheet", "inventory", "trade", "class_action", "class_action_2", "disengage", "class_action_3", "help_action", "shove", "parley",
	"pause", "end_turn", "switch_hero", "use_item", "use_gear", "rest", "inspiration", "search", "talk", "restart", "quick_save", "quick_load", "save_replay"]


## The parley intent (0.10.0): the creature under the mouse when it talks, else "" (the host
## picks the nearest that will listen: Parley.target_for).
func _parley_intent() -> Dictionary:
	var mid := mouse.visible_monster_at(mouse.hover) if mouse != null else ""
	if mid != "" and not Parley.talks(str(GameState.monsters.get(mid, {}).get("key", ""))):
		mid = ""
	return {"type": "parley", "actor": _acting_id(), "target": mid}


## Whether a pressed key's action is this moment's (KEY_ACTIONS).
func _key_applies(action: String, event: InputEvent) -> bool:
	match action:
		"help_action":
			return GameState.mode == "combat"
		"shove":
			return GameState.mode == "combat" and not GameState.game_over   # its pad button starts a new delve after a wipe
		"talk":
			return not (event is InputEventJoypadButton and tooltip.visible)   # pad Y over a tooltip: its long size (tooltip_more)
		"restart":
			return GameState.game_over and Net.is_authority()
		"quick_save", "save_replay":
			return Net.is_authority()
		"quick_load":
			return not Net.is_online()
	return true


## Does what action's key does: the keys (KEY_ACTIONS) and the action bar's buttons
## (_on_bar_action) both come here, so a click and a key can never differ.
func _do_action(action: String) -> void:
	match action:
		"fire":
			_start_aim()
		"sheet":
			_open_sheet(_acting_id())
		"inventory":
			_open_inventory(_acting_id())   # 0.11.0 T3
		"trade":
			_open_shop(_acting_id())   # 0.11.0 T3
		"class_action":
			Net.send_intent(_class_intent(1))
		"class_action_2":
			Net.send_intent(_class_intent(2))
		"class_action_3":
			Net.send_intent(_class_intent(3))
		"disengage":
			Net.send_intent({"type": "disengage", "actor": _acting_id()})
		"help_action":
			Net.send_intent({"type": "help", "actor": _acting_id()})   # the host picks the foe (Traits.help_target)
		"shove":
			Net.send_intent({"type": "shove", "actor": _acting_id()})  # the foe in reach, knocked Prone
		"parley":
			Net.send_intent(_parley_intent())   # 0.10.0: talk a creature round (Parley)
		"pause":
			_open_pause()
		"end_turn":
			_end_turn()
		"switch_hero":
			if table.spectating:
				table.watch_next()   # 0.10.0 T3: down or dead: watch the next hero
			else:
				_cycle_hero()
		"use_item":
			_use_potion()
		"use_gear":
			_use_gear()   # 0.11.0 T2: aim a scroll, a wand, a flask (the cast mode); the key again: the next one
		"rest":
			Net.send_intent({"type": "rest", "actor": _acting_id()})
		"inspiration":
			_toggle_inspiration()
		"search":
			_search_or_descend()
		"talk":
			hud.story_page.set_folded(false)
			input_line.grab_focus.call_deferred()   # deferred: the same key must not also submit the box
		"restart":
			if Net.is_online():
				_restart_online()
			else:
				_start_local()
		"quick_save":
			_quick_save()
		"quick_load":
			_load_quicksave()
		"save_replay":
			var path := Replay.save()
			GameState.add_log("system", "Replay saved to %s" % ProjectSettings.globalize_path(path) if path != "" else "Nothing to save as a replay.")
		"examine":
			if hud.examine.visible:
				hud.examine.close()
			else:
				spells.examine_near()
				_note_action("examine")
		"spell_menu":
			spells.open_radial()
		"ping":
			table.open_ping()
		_:
			if action.begins_with("spell_"):
				spells.start(action.trim_prefix("spell_").to_int() - 1)


## A button of the action bar (a click, or the pad's focus and A): what its key does.
func _on_bar_action(action: String) -> void:
	if not in_game or pause_menu.visible or sheet.visible or _treasure_open():
		return
	if not _aim.is_empty():
		_end_aim()
	if spells.casting() and not action.begins_with("spell_"):
		spells.clear()
	mouse.stop("bar")
	_note_action(action)
	_do_action(action)


## The pad walks the action bar (LB/RB: bar_prev / bar_next); A presses the focused button, B
## or a move leaves it. True when the event was the bar's.
func _bar_input(event: InputEvent) -> bool:
	var bar: ActionBar = hud.action_bar
	if not bar.visible:
		return false
	if _just(event, "bar_next") or _just(event, "bar_prev"):
		bar.walk(1 if event.is_action_pressed("bar_next") else -1)
		return true
	if bar.focus_index < 0:
		return false
	if event is InputEventJoypadButton and event.is_action_pressed("end_turn"):   # pad A: press the focused button
		var action := bar.focused_action()
		bar.unfocus()
		if action != "":
			_on_bar_action(action)
		return true
	if _just(event, "cancel"):
		bar.unfocus()
		return true
	for a in InputBindings.MOVES:
		if event.is_action_pressed(a):
			bar.unfocus()   # a move leaves the bar (and still moves)
			return false
	return false


func _process(delta: float) -> void:
	if in_game:
		_mouse_process(delta)
		var more := InputMap.has_action("tooltip_more") and Input.is_action_pressed("tooltip_more") and not input_line.has_focus()
		if more != _tooltip_more:
			_tooltip_more = more   # held: the long tooltip (0.9.0 T3)
			_refresh_mouse()
	if not in_game or input_line.has_focus() or pause_menu.visible or settings_screen.visible or credits_screen.visible:
		return
	if screen_moves != null and ScreenMoves.applies(board):
		_send_move(screen_moves.tick(delta, func(a: String) -> bool: return Input.is_action_pressed(a)))
		return
	var held := repeater.held()
	if held == Vector2i.ZERO:
		return
	var action := ""
	for a in InputBindings.MOVES:
		if InputBindings.MOVES[a] == held:
			action = a
	_send_move(repeater.tick(delta, Input.is_action_pressed(action)))


## 0.13.0: the move keys on the turned 2.5D board (ScreenMoves): a key's press waits a chord's
## moment for a second key, then the grid direction nearest the screen direction goes as the
## usual move intent. False (and nothing done) on the top-down board or at yaw 0, where the keys
## keep the grid's own directions.
func _screen_move_input(event: InputEvent) -> bool:
	if screen_moves == null or not ScreenMoves.applies(board):
		return false
	for action in InputBindings.MOVES:
		if event.is_action_released(action):
			_send_move(screen_moves.release(action))
		elif event.is_action_pressed(action):
			_send_move(screen_moves.press(action))
			_hint_steps += 1
			_note_action(action)
			get_viewport().set_input_as_handled()
			return true
	return false


func _send_move(dir: Vector2i) -> void:
	if dir == Vector2i.ZERO:
		return
	var id := _acting_id()
	if GameState.players.has(id) and fight.hold_step(GameState.players[id], dir, _send_move.bind(dir)):
		_new_repeater()   # asked first (RiskGuard): a held key must not repeat into it
		return
	Net.send_intent({"type": "move", "dir": dir, "actor": id})


## End the turn, after asking once if it throws away the moves and the action (RiskGuard).
func _end_turn() -> void:
	var id := _acting_id()
	if GameState.players.has(id) and fight.hold_end_turn(GameState.players[id], _end_turn):
		return
	Net.send_intent({"type": "end_turn", "actor": id})


## In combat, hot-seat players automatically control whoever's turn it is.
func _acting_id() -> String:
	_ensure_controlled()
	var cur := GameState.current_actor()
	if GameState.players.has(cur) and int(GameState.players[cur]["owner"]) == Net.local_peer_id():
		return cur
	# a downed hero can't act: hand control to one of ours who is still standing
	if GameState.players.has(controlled_id) and int(GameState.players[controlled_id]["hp"]) <= 0:
		for id in GameState.player_order:
			if int(GameState.players[id]["owner"]) == Net.local_peer_id() and int(GameState.players[id]["hp"]) > 0:
				controlled_id = id
				break
	return controlled_id


# --- targeting mode (fire) ------------------------------------------------------------

## F: aim the acting hero's ranged weapon or cantrip. The map shows the squares in reach
## and sight; the move keys or Tab pick a foe; F, Enter or Space lets fly; Esc puts it away.
## With no foe in reach the mode still opens, so the player sees the range and why.
func _start_aim() -> void:
	var id := _acting_id()
	if not GameState.players.has(id) or int(GameState.players[id]["hp"]) <= 0:
		return
	_new_repeater()   # a held move must not carry into the aim
	spells.clear()    # one aim at a time: the cast mode goes
	_aim = {"actor": id, "targets": GameState.ranged_targets(GameState.players[id]), "index": 0}
	_update_aim()


func _aim_input(event: InputEvent) -> void:
	var handled := true
	if _just(event, "cancel") or _just(event, "pause"):
		_end_aim()
	elif _just(event, "examine"):
		spells.examine_near()   # free: the aim stays
	elif _just(event, "fire") or _just(event, "end_turn") or _just(event, "talk"):
		_aim_fire()
	elif _just(event, "switch_hero") or _just(event, "move_right") or _just(event, "move_down"):
		_aim_step(1)
	elif _just(event, "move_left") or _just(event, "move_up"):
		_aim_step(-1)
	else:
		handled = event is InputEventKey or event is InputEventJoypadButton   # other game keys wait until the aim is put away
	if handled:
		get_viewport().set_input_as_handled()


## The event presses `action` now: a key or button press (no echo), or a trigger or stick
## crossing into the action (once per pull: Godot sends a motion event every frame).
func _just(event: InputEvent, action: String) -> bool:
	if event is InputEventJoypadMotion:
		if not InputMap.event_is_action(event, action):
			return false   # another axis: says nothing about this action
		var down := event.is_action_pressed(action)
		var was: bool = _axis_down.get(action, false)
		_axis_down[action] = down
		return down and not was
	return event.is_action_pressed(action)


func _aim_step(by: int) -> void:
	var targets: Array = _aim.get("targets", [])
	if targets.is_empty():
		return
	_aim["index"] = posmod(int(_aim["index"]) + by, targets.size())
	_update_aim()


func _aim_fire() -> void:
	var target := aim_target()
	var actor := str(_aim.get("actor", ""))
	_end_aim()
	if target != "":
		_note_action("fire")
		Net.send_intent({"type": "ranged", "actor": actor, "target": target})


func _end_aim() -> void:
	_aim = {}
	board.targeting = {}
	_on_state_changed()


## The creature being aimed at, or "".
func aim_target() -> String:
	var targets: Array = _aim.get("targets", [])
	if targets.is_empty():
		return ""
	return str(targets[clampi(int(_aim.get("index", 0)), 0, targets.size() - 1)])


## Opens the targeting mode with foe `mid` chosen (a click on a foe in reach).
func _start_aim_at(mid: String) -> void:
	_start_aim()
	var targets: Array = _aim.get("targets", [])
	if targets.has(mid):
		_aim["index"] = targets.find(mid)
		_update_aim()


## Re-reads the targets after any change (a foe fell, a snapshot came in) and redraws the
## overlay and the banner. The aim closes when its hero can no longer act.
func _update_aim() -> void:
	var id := str(_aim.get("actor", ""))
	if not GameState.players.has(id) or int(GameState.players[id]["hp"]) <= 0 or id != _acting_id() or GameState.game_over:
		_aim = {}
		board.targeting = {}
		return
	var hero: Dictionary = GameState.players[id]
	var keep := aim_target()
	var targets := GameState.ranged_targets(hero)
	_aim["targets"] = targets
	_aim["index"] = maxi(0, targets.find(keep)) if keep != "" else 0
	var opt := Character.ranged_option(hero)
	var t := {"actor": id, "origin": hero["pos"], "normal": int(opt.get("normal", 0)), "long": int(opt.get("long", 0)), "kind": str(opt.get("kind", "")),
		"targets": targets.map(func(mid): return GameState.monsters[mid]["pos"])}
	var sel := aim_target()
	if sel != "":
		t["selected"] = GameState.monsters[sel]["pos"]
		t["mode"] = int(GameState.ranged_check(hero, sel)["mode"])
		if str(opt.get("kind", "")) != "save":   # Sacred Flame ignores cover
			t["cover"] = int(Cover.between(GameState, hero["pos"], GameState.monsters[sel]["pos"])["bonus"])
	board.targeting = t
	hud.show_banner(aim_text(hero, sel), GameState.mode == "combat")


## The banner while aiming: what, at whom, how far, the odds and any Disadvantage, and the keys.
func aim_text(hero: Dictionary, target: String) -> String:
	var opt := Character.ranged_option(hero)
	if opt.is_empty():
		return "%s has no way to attack from a distance.  ·  %s: back" % [hero["name"], Glyphs.tag("cancel")]
	var keys := "%s: let fly  ·  %s / move keys: next  ·  %s: back" % [Glyphs.tag("fire"), Glyphs.tag("switch_hero"), Glyphs.tag("cancel")]
	if target == "":
		var reach := "%d ft" % int(opt["normal_ft"]) if int(opt["normal_ft"]) == int(opt["long_ft"]) else "%d/%d ft" % [opt["normal_ft"], opt["long_ft"]]
		return "%s (%s): no foe in sight and reach.  ·  %s: back" % [opt["name"], reach, Glyphs.tag("cancel")]
	var chk := GameState.ranged_check(hero, target)
	var m: Dictionary = GameState.monsters[target]
	var ft := int(chk["squares"]) * GameData.heroes.feet_per_square
	var odds := ""
	var o := Odds.ranged(hero, target)   # the same numbers as the tooltip (Rules.hit_chance)
	if str(opt["kind"]) == "save":
		odds = "DC %d %s save: %s" % [opt["dc"], Rules.ABILITY_NAMES.get(str(opt["save"]), "Dexterity"), Odds.line(o).replace("\n", "  ·  ")]
	else:
		odds = "%+d vs AC %d: %s" % [opt["bonus"], m["ac"], Odds.line(o).replace("\n", "  ·  ")]
	var busy := ""
	if GameState.mode == "combat" and GameState.current_actor() != hero["id"]:
		busy = "  ·  not your turn"
	elif GameState.mode == "combat" and not hero["has_action"]:
		busy = "  ·  action already used"
	return "%s at the %s, %d ft  ·  %s%s\n%s" % [opt["name"], m["name"], ft, odds, busy, keys]


## 0.11.0 T2, Use or throw (M, the bar): the hero's usable gear (ItemEffects.gear_entries) one at a
## time: an aimed one opens the cast mode (its own key again picks the next item), one used on
## yourself goes at once. Nothing usable: the rules' reason in the log.
func _use_gear() -> void:
	var id := _acting_id()
	if not GameState.players.has(id):
		return
	var gear: Array = ItemEffects.gear_entries(GameState, GameState.players[id])
	if gear.is_empty():
		GameState.add_log("system", "%s has nothing to use or throw." % GameState.players[id]["name"])
		return
	var at := 0
	if spells.casting():
		var cur := str(spells.cast.entry.get("id", ""))
		for i in gear.size():
			if str(gear[i]["id"]) == cur:
				at = (i + 1) % gear.size()
	var e: Dictionary = gear[at]
	_note_action("use_gear")
	if str(e.get("why", "")) != "":
		GameState.add_log("system", "%s: %s." % [e["name"], e["why"]])
		return
	if e.get("self_use", false):
		spells.clear()
		Net.send_intent(e["intent"])
		return
	spells.start_item(e)


## Drink the first potion, or give it to a dying ally standing next to the hero.
func _use_potion() -> void:
	var id := _acting_id()
	if not GameState.players.has(id):
		return
	var intent := {"type": "use_item", "actor": id}
	var ally := GameState.dying_ally_next_to(GameState.players[id]["pos"])
	if not ally.is_empty():
		intent["target"] = ally
	Net.send_intent(intent)


func _cycle_hero() -> void:
	var mine: Array = GameState.player_order.filter(func(id): return int(GameState.players[id]["owner"]) == Net.local_peer_id())
	if mine.is_empty():
		return
	controlled_id = mine[(mine.find(controlled_id) + 1) % mine.size()]
	_on_state_changed()


func _on_say(text: String) -> void:
	input_line.clear()
	input_line.release_focus()
	if debug and debug.run(text.strip_edges()):
		return
	if table.on_say(text):
		return   # 0.10.0 T3: to the table (Chatter), never to the GM
	if not text.strip_edges().is_empty():
		Net.send_intent({"type": "say", "text": text, "actor": _acting_id()})


## GameState.changed: the first change in a frame refreshes the screen at once (a key press
## shows straight away); any more in the same frame are folded into one refresh at the end of
## it. A refresh rebuilds the HUD (about 3 ms with 0.9.0's party frames and action bar), and
## a host can take many intents in one frame: a burst after a lag spike, or a client that
## floods it. One refresh per intent let a flood of ~14,000 (scripts/net-scenarios.sh spam)
## cost the host ~13 s of a 23 s round, so it polled ENet too seldom, its UDP receive buffer
## overflowed and dropped the other friend's packets, and friends' views stalled for seconds.
func _on_game_changed() -> void:
	var frame := Engine.get_process_frames()
	if frame != _refreshed_frame:
		_refreshed_frame = frame
		_on_state_changed()
	elif not _refresh_queued:
		_refresh_queued = true
		_refresh_end_of_frame.call_deferred()


func _refresh_end_of_frame() -> void:
	_refresh_queued = false
	_on_state_changed()


func _on_state_changed() -> void:
	if not in_game:
		return
	state_refreshes += 1
	mouse.invalidate()
	if sheet.visible:
		sheet.refresh()
	_refresh_treasure()
	var acting := _acting_id()
	board.focus_id = acting
	audio.focus_id = board.focus_id
	board.refresh()
	var lines: Array = []
	var party: Array = []
	var potion_name := _potion_display_name()
	for id in GameState.player_order:
		var h: Dictionary = GameState.players[id]
		var marker := ">" if id == acting else " "
		var cond := GameState.hero_condition(h)
		lines.append("%s %s (%s)  HP %d/%d  AC %d  Potions %d%s" % [marker, h["name"], Character.title(h), h["hp"], h["max_hp"], h["ac"], GameState.potion_count(h), "" if cond == "ok" else "  (" + cond + ")"])
		party.append({"name": str(h["name"]) + ("  · away" if h.get("away", false) else ""), "title": Character.title(h), "hp": h["hp"], "max_hp": h["max_hp"], "ac": h["ac"],
			"potions": GameState.potion_count(h), "potion_name": potion_name, "hit_dice": int(h.get("hit_dice", -1)),
			"second_wind": int(h.get("second_wind", 0)) if Character.second_wind_max(h) > 0 else -1, "second_wind_max": Character.second_wind_max(h),
			"level": int(h.get("level", 1)), "xp": int(h.get("xp", 0)), "xp_next": Character.next_level_xp(h), "uses": _feature_uses(h),
			"cond": cond, "acting": id == acting, "color": int(h.get("color", 0)), "statuses": StatusIcons.of(h),
			"mine": int(h["owner"]) == Net.local_peer_id(), "token": board.hero_token(h),   # 0.9.0: the paper doll
			"id": id, "temp_hp": int(h.get("temp_hp", 0)), "inspiration": Inspiration.has(h), "inspiration_armed": Inspiration.armed(h),
			"gold_cp": Inventory.gold(h),   # 0.11.0 T3: the purse on the party frames
			"concentrating": StatusIcons.concentrating(h.get("concentration", null)), "dead": h.get("dead", false),
			"dying": {"successes": int(h.get("death_successes", 0)), "failures": int(h.get("death_failures", 0))} if GameState.is_dying(h) else {}})
	var header := "Exploring" if GameState.mode == "explore" else "COMBAT, round %d" % GameState.round_num
	var cur := GameState.current_actor()
	if GameState.players.has(cur):
		var h: Dictionary = GameState.players[cur]
		header += ": %s's turn (%d moves%s)" % [h["name"], h["moves_left"], ", attack ready" if GameState.can_attack(h) else ""]
	if GameState.game_over:
		header = "The party has fallen. " + ("Press R to start a new delve." if Net.is_authority() else "The host can start a new delve.")
	hud.show_banner(_banner_text(acting), GameState.mode == "combat" and not GameState.game_over)
	hud.show_omens(Run.omens(GameState))   # 0.10.0 T1: the threat clock, under the banner
	hud.show_where(_where_text())
	_note_chapter(acting)
	var me: Dictionary = GameState.players.get(acting, {})
	hud.show_actions(me if int(me.get("owner", -1)) == Net.local_peer_id() else {}, {"own_heroes": _own_heroes().size(), "spectating": Spectate.spectating(GameState, Net.local_peer_id()), "online": Net.is_online()},
		spells.cast.slot if spells.casting() else -1)
	if not _aim.is_empty():
		_update_aim()   # after the banner: the aim's own line replaces it
	spells.refresh()   # the spell bar; while casting, the cast's own banner replaces the turn's
	hud.show_host(_hosting_line() if Net.is_hosting() else "")
	hud.show_party(party)
	fight.refresh()
	if Net.is_hosting():
		header = _hosting_line() + "\n" + header
	status_label.text = header + "\n" + "\n".join(lines)
	_update_hint()
	table.refresh(acting)   # 0.10.0 T3: spectating's camera and banner, the ping mode's banner
	_refresh_mouse()


# --- mouse play and the sheet ----------------------------------------------------------

## Mouse on the map (MouseController): hovering previews, clicks act, the wheel zooms.
## Clicks on the HUD, the sheet or a menu don't get here: those controls stop them
## (MOUSE_FILTER_STOP). Whatever a control only passes on (a wheel over the log, a click
## on a hint's edge) is dropped here, because a control is under the pointer.
func _mouse_input(event: InputEventMouse) -> void:
	get_viewport().set_input_as_handled()
	if get_viewport().gui_get_hovered_control() != null:
		_set_hover(MouseController.NO_TILE)
		return
	_mouse_screen = event.position
	var tile: Vector2i = board.screen_to_tile(event.position)
	if table.on_mouse(event, tile):   # 0.10.0 T3: the ping mode points with the mouse
		return
	if _aim.is_empty() and spells.on_mouse(event, tile):   # casting: aim and cast; a right-click examines
		mouse.hover = tile
		_refresh_mouse()
		return
	if event is InputEventMouseMotion:
		if tile != mouse.hover:
			_set_hover(tile)
		elif tooltip.visible:
			tooltip.show_at(_mouse_screen, tooltip.text_label.text)
		return
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	match mb.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			board.zoom_by(1.0)
		MOUSE_BUTTON_WHEEL_DOWN:
			board.zoom_by(-1.0)
		MOUSE_BUTTON_RIGHT:
			mouse.stop("cancel")
			if not _aim.is_empty():
				_end_aim()
		MOUSE_BUTTON_LEFT:
			if input_line.has_focus():
				input_line.release_focus()
			mouse.hover = tile
			_map_click(tile)


## A left click on a map square, for the hero this player acts as now (hot-seat: whoever's
## turn it is; online: only ever one of this player's own heroes, as for keys).
func _map_click(tile: Vector2i) -> void:
	var id := _acting_id()
	if not GameState.players.has(id):
		return
	_note_action("mouse_click")
	if not _aim.is_empty():
		# aiming: a click on a foe in reach lets fly at it; anywhere else puts the aim away
		var mid := mouse.visible_monster_at(tile)
		var targets: Array = _aim.get("targets", [])
		if mid != "" and targets.has(mid):
			_aim["index"] = targets.find(mid)
			_aim_fire()
		else:
			_end_aim()
		return
	if fight.hold_walk(GameState.players[id], mouse.plan(id, tile), _map_click.bind(tile)):
		return   # a risky walk: the same click again goes (RiskGuard)
	var p := mouse.click(id, tile)
	match str(p["kind"]):
		"aim":
			_start_aim_at(str(p["target"]))
		"self":
			_open_sheet(id)
		"move", "door", "lock", "trap", "stairs", "approach":
			_note_action("move_up")   # walking by mouse does the move hint too
			_hint_steps += int(p["reach"])
	_refresh_mouse()


func _set_hover(tile: Vector2i) -> void:
	mouse.hover = tile
	_refresh_mouse()


## Redraws the path preview and the tooltip for the hovered square (on hover changes and
## state changes; the plan is cached, so a quiet frame costs nothing).
func _refresh_mouse() -> void:
	if mouse == null:
		return
	var menus := pause_menu.visible or settings_screen.visible or credits_screen.visible or sheet.visible or _treasure_open()
	if not in_game or mouse.hover == MouseController.NO_TILE or menus or GameState.dungeon == null or mouse.walking():
		board.path_preview = {}
		tooltip.visible = false
		_set_cursor("")
		return
	var id := _acting_id()
	if not GameState.players.has(id):
		board.path_preview = {}
		tooltip.visible = false
		return
	var p := mouse.plan(id, mouse.hover)
	var text := ""
	if spells.casting():   # the cast mode: what is there, and what a click does
		board.path_preview = {}
		var first := mouse.describe(id, mouse.hover).get_slice("\n", 0) if mouse.visible_monster_at(mouse.hover) != "" else ""
		text = (first + "\n" if first != "" else "") + "Click: %s here  ·  right-click: put it away" % ((("use " if spells.cast.entry.has("item_key") else "") if spells.cast.entry.has("item_key") or spells.cast.entry.has("throw_key") else "cast ") + str(spells.cast.entry.get("name", "")))
		tooltip.area_right = get_viewport().get_visible_rect().size.x - hud.side_width
		tooltip.avoid = _tooltip_avoid(id)
		tooltip.show_at(_mouse_screen, text)
		_set_cursor("aim")
		return
	if _aim.is_empty():
		board.path_preview = p if not str(p["kind"]) in ["none", "self"] and not mouse.walking() else {}
		# two sizes (0.9.0 T3): short on hover, long while tooltip_more is held
		text = MapTooltip.long_text(mouse, id, mouse.hover) if _tooltip_more else MapTooltip.short_text(mouse, id, mouse.hover)
	else:
		board.path_preview = {}
		var mid := mouse.visible_monster_at(mouse.hover)
		var lines: PackedStringArray = []
		if mid != "":
			lines.append(mouse.describe(id, mouse.hover).get_slice("\n", 0))
		if _aim.get("targets", []).has(mid):
			lines.append("Click: let fly  ·  " + Odds.line(Odds.ranged(GameState.players[id], mid)).replace("\n", "  ·  "))
		else:
			lines.append("Click or right-click: put the aim away")
		text = "\n".join(lines)
	tooltip.area_right = get_viewport().get_visible_rect().size.x - hud.side_width
	tooltip.avoid = _tooltip_avoid(id)
	tooltip.show_at(_mouse_screen, text)
	if hud.examine.visible:
		tooltip.visible = false   # the examine panel says it all (and more), never under a note
	_set_cursor(str(p["kind"]))


## The pointer's shape over the map says what a click does: a hand to walk, a cross to
## strike or aim, the arrow for nothing. Controls (the HUD, menus) keep their own arrow.
func _set_cursor(kind: String) -> void:
	var shape := Input.CURSOR_ARROW
	match kind:
		"move", "door", "lock", "trap", "stairs", "approach", "help", "self":
			shape = Input.CURSOR_POINTING_HAND
		"attack", "aim":
			shape = Input.CURSOR_CROSS
		"blocked", "busy":
			shape = Input.CURSOR_FORBIDDEN
	if Input.get_current_cursor_shape() != shape:
		Input.set_default_cursor_shape(shape)


## Every frame in a game: the walk's next step on the game's clock, and the hover is
## dropped once the pointer is over the HUD or a menu (they keep its motion to themselves).
func _mouse_process(delta: float) -> void:
	var menus := pause_menu.visible or settings_screen.visible or credits_screen.visible
	if not menus:
		mouse.local = Net.is_authority()
		mouse.tick(delta)
	var vp := get_viewport()
	var outside := not vp.get_visible_rect().has_point(vp.get_mouse_position()) and DisplayServer.get_name() != "headless"
	if mouse.hover != MouseController.NO_TILE and (vp.gui_get_hovered_control() != null or menus or sheet.visible or _treasure_open() or outside):
		_set_hover(MouseController.NO_TILE)


func _open_sheet(id: String) -> void:
	if not GameState.players.has(id):
		return
	mouse.stop("sheet")
	_new_repeater()
	if not _aim.is_empty():
		_end_aim()
	spells.clear()
	_set_hover(MouseController.NO_TILE)
	sheet.open(id)


## The sheet's Use button: the same intent as the potion key, for that hero and item.
func _on_sheet_use(hero_id: String, index: int, target: String) -> void:
	var intent := {"type": "use_item", "actor": hero_id, "item": index}
	var key := _stack_key(hero_id, index)   # 0.11.0 T3: by key (the item contract), which 0.10.0's use_item takes too
	if key != "":
		intent = {"type": "use_item", "actor": hero_id, "key": key, "item": key}
	if target != "":
		intent["target"] = target
	_note_action("use_item")
	Net.send_intent(intent)


# --- 0.11.0 T3: the inventory panel and the peddler ----------------------------------------------

## The inventory panel and the shop screen, above the sheet (the panel opens from it).
func _build_treasure(ui: CanvasLayer) -> void:
	var mine := func(id: String) -> bool: return GameState.players.has(id) and int(GameState.players[id]["owner"]) == Net.local_peer_id()
	inventory_panel = InventoryPanel.new()
	ui.add_child(inventory_panel)
	ui.move_child(inventory_panel, sheet.get_index() + 1)
	inventory_panel.is_mine = mine
	inventory_panel.intent_requested.connect(_send_item_intent)
	inventory_panel.trade_requested.connect(func(id: String): inventory_panel.close(); _open_shop(id))
	inventory_panel.closed.connect(_refresh_mouse)
	shop_screen = ShopScreen.new()
	ui.add_child(shop_screen)
	ui.move_child(shop_screen, inventory_panel.get_index() + 1)
	shop_screen.intent_requested.connect(_send_item_intent)
	shop_screen.closed.connect(_refresh_mouse)
	sheet.inventory_requested.connect(_open_inventory)


func _treasure_open() -> bool:
	return (inventory_panel != null and inventory_panel.visible) or (shop_screen != null and shop_screen.visible)


func _refresh_treasure() -> void:
	if inventory_panel != null and inventory_panel.visible:
		inventory_panel.refresh()
	if shop_screen != null and shop_screen.visible:
		shop_screen.refresh()


## A button of the inventory or the shop: its intent, for a hero of this player only (the host
## refuses any other anyway).
func _send_item_intent(intent: Dictionary) -> void:
	var id := str(intent.get("actor", ""))
	if not GameState.players.has(id) or int(GameState.players[id]["owner"]) != Net.local_peer_id():
		return
	if str(intent.get("type", "")) == "use_item":
		_note_action("use_item")
	Net.send_intent(intent)


func _open_inventory(id: String) -> void:
	if not GameState.players.has(id):
		return
	mouse.stop("sheet")
	_new_repeater()
	if not _aim.is_empty():
		_end_aim()
	spells.clear()
	_set_hover(MouseController.NO_TILE)
	inventory_panel.open(id)


func _open_shop(id: String) -> void:
	if not GameState.players.has(id):
		return
	if sheet.visible:
		sheet.close()
	mouse.stop("sheet")
	_new_repeater()
	if not _aim.is_empty():
		_end_aim()
	spells.clear()
	_set_hover(MouseController.NO_TILE)
	shop_screen.open(id)


## The key of the stack whose first entry is at `index` in a hero's inventory, or "".
func _stack_key(hero_id: String, index: int) -> String:
	if not GameState.players.has(hero_id):
		return ""
	for st in Shop.stacks(GameState.players[hero_id]):
		if int(st["index"]) == index:
			return str(st["key"])
	return ""


## "Action Surge 1/1", "Channel Divinity 2/2": a hero's level-feature uses for the party row.
static func _feature_uses(h: Dictionary) -> Array:
	var out: Array = []
	if Character.action_surge_max(h) > 0:
		out.append("Action Surge %d/%d" % [int(h.get("action_surge", 0)), Character.action_surge_max(h)])
	if Character.channel_divinity_max(h) > 0:
		out.append("Channel Divinity %d/%d" % [int(h.get("channel_divinity", 0)), Character.channel_divinity_max(h)])
	if Inspiration.has(h):   # Heroic Inspiration (0.8.0 T5): armed or kept for later (H)
		out.append("Inspiration (armed)" if Inspiration.armed(h) else "Inspiration (kept)")
	return out


## H: ready Heroic Inspiration for the next failed d20 roll, or keep it for later (a free toggle,
## any time: online play never waits on a prompt after a roll).
func _toggle_inspiration() -> void:
	var id := _acting_id()
	if GameState.players.has(id):
		Net.send_intent({"type": "arm_inspiration", "actor": id, "on": not Inspiration.armed(GameState.players[id])})


## The class keys' intent for the acting hero (GameState.class_action_intent(): slot 1 is
## Second Wind, Steady Aim or Divine Spark; slot 2 Action Surge or Dash).
func _class_intent(slot: int) -> Dictionary:
	var id := _acting_id()
	if not GameState.players.has(id):
		return {"type": "second_wind" if slot == 1 else "dash", "actor": id}
	return GameState.class_action_intent(GameState.players[id], slot)


## What this delve calls a healing potion (the world re-skins it; GameState.item_display_name()).
func _potion_display_name() -> String:
	for spec in GameData.consumables.values():
		if spec.effect == "heal":
			return GameState.item_display_name(spec.name)
	return ""


## The current-turn banner: short, whose move it is ("Your turn · Mara", "Tobin's turn",
## "Goblin A acts", "Exploring"); the turn's resources are the action bar's pips (0.9.0 T2).
func _banner_text(acting: String) -> String:
	if GameState.game_over:
		return ("The delve is won" if GameState.run_state.get("won", false) else "The party has fallen") + "  ·  " + ("%s: a new delve" % Glyphs.tag("restart") if Net.is_authority() else "the host can start a new delve")
	var cur := GameState.current_actor()
	if GameState.mode != "combat":
		var lead: String = GameState.players[acting]["name"] if GameState.players.has(acting) else ""
		return "Exploring" + ("  ·  %s" % lead if lead != "" and _own_heroes().size() > 1 else "")
	if GameState.players.has(cur):
		var h: Dictionary = GameState.players[cur]
		return ("Your turn  ·  %s" if int(h["owner"]) == Net.local_peer_id() else "%s's turn") % h["name"]
	if GameState.monsters.has(cur):
		var m: Dictionary = GameState.monsters[cur]
		var letter := TurnBar.letter_of(cur)
		return "%s%s acts" % [str(m["name"]).capitalize(), " " + letter if letter != "" else ""]
	return "The foes move"


## This player's heroes, in party order.
func _own_heroes() -> Array:
	return GameState.player_order.filter(func(id): return int(GameState.players[id]["owner"]) == Net.local_peer_id())


## Where the party is, top-left: the world, the level and its biome ("The Hollow Hill  ·  Level 2
## ·  The Barrows"; 0.12.0 T2: BiomeWords).
func _where_text() -> String:
	if GameState.dungeon == null:
		return ""
	var w := GameState.world()
	var of := Run.levels_of(GameState.run_length)   # 0.10.0 T1: "Level 2 of 3" in a run with a goal
	var biome := BiomeWords.biome_name(w, BiomeWords.level_biome(w.id if w != null else "", GameState.dungeon_level + 1, GameState.world_seed))
	return "%s  ·  Level %d%s%s" % [w.name if w != null else "The deep", GameState.dungeon_level + 1, (" of %d" % of) if of > 0 else "",
		("  ·  " + biome) if biome != "" else ""]


## A chapter heading on the story page when the acting hero walks into a room it hadn't stood
## in last (the room's name in this world's words); the first on a level names the level and its
## biome ("Level 2 · The Root Hollows", 0.12.0: BiomeWords.heading()).
func _note_chapter(acting: String) -> void:
	if not GameState.players.has(acting) or GameState.dungeon == null:
		return
	var rid := GameState.dungeon.room_at(GameState.players[acting]["pos"])
	if rid < 0:
		return
	var key := [GameState.dungeon_level, rid]
	if key == _chapter_room:
		return
	var first_of_level := _chapter_room.is_empty() or int(_chapter_room[0]) != GameState.dungeon_level
	_chapter_room = key
	log_label.chapter(BiomeWords.heading(GameState, rid, first_of_level))


## E (pad left stick): on the stairs, take the party down; anywhere else, search the room.
## When not everyone is in the stairs' room, a second press within DESCEND_CONFIRM_MS
## asks to lead everyone down anyway (only the host's is honoured: the party vote is theirs).
const DESCEND_CONFIRM_MS := 4000
var _descend_armed := -1   # Time.get_ticks_msec() of the first press, -1 when not armed


func _search_or_descend() -> void:
	var id := _acting_id()
	if not GameState.players.has(id):
		return
	var st := GameState.stairs_status(GameState.players[id])
	if not st["on"]:
		Net.send_intent({"type": "search", "actor": id})
		return
	var now := Time.get_ticks_msec()
	var confirm := _descend_armed >= 0 and now - _descend_armed <= DESCEND_CONFIRM_MS
	Net.send_intent({"type": "descend", "actor": id, "confirm": confirm})
	_descend_armed = -1 if confirm or st["missing"].is_empty() else now


# --- first-run hints ---------------------------------------------------------------

## The moment the hints look at (Hints.pick()).
func _hint_context() -> Dictionary:
	var id := _acting_id()
	var cur := GameState.current_actor()
	var combat := GameState.mode == "combat"
	var mine: Array = GameState.player_order.filter(func(p): return int(GameState.players[p]["owner"]) == Net.local_peer_id())
	var hurt := false
	var can_shoot := false
	var second_wind := false
	var caster_in_melee := false
	var tricks := {"grappled": false, "can_turn": false, "can_help": false}   # 0.8.0 T3
	if GameState.players.has(id):
		var h: Dictionary = GameState.players[id]
		hurt = int(h["hp"]) > 0 and int(h["hp"]) * 2 < int(h["max_hp"]) and GameState.potion_count(h) > 0
		var ranged := not Character.ranged_option(h).is_empty()
		if combat and int(h["hp"]) > 0 and h["has_action"] and ranged:
			can_shoot = not GameState.ranged_targets(h).is_empty()
			caster_in_melee = GameState.foe_within_5ft(h["pos"]) != ""
		second_wind = combat and int(h["hp"]) > 0 and int(h["hp"]) * 2 < int(h["max_hp"]) and int(h.get("second_wind", 0)) > 0 and h.get("has_bonus_action", true)
		if combat and int(h["hp"]) > 0 and h["has_action"]:
			tricks["grappled"] = Conditions.has(h, "grappled")
			tricks["can_turn"] = int(h.get("channel_divinity", 0)) > 0 and Character.has_feature(h, "turn_undead") and not Traits.turn_targets(GameState, h).is_empty()
			var ht := Traits.help_target(GameState, h)
			tricks["can_help"] = ht != "" and GameState.living_players().any(func(o): return o != id and Rules.squares_between(GameState.players[o]["pos"], GameState.monsters[ht]["pos"]) <= 1)
	var next_to_lock := false
	var next_to_trap := false
	var on_stairs := false
	var in_room := false
	if GameState.players.has(id) and GameState.dungeon != null:
		var at: Vector2i = GameState.players[id]["pos"]
		for d in DungeonGenerator.DIRS:
			var t := GameState.dungeon.get_tile(at + d)
			next_to_lock = next_to_lock or t == DungeonGenerator.Tile.DOOR_LOCKED
			next_to_trap = next_to_trap or t == DungeonGenerator.Tile.DOOR_TRAPPED
		on_stairs = GameState.dungeon.get_tile(at) == DungeonGenerator.Tile.STAIRS_DOWN
		in_room = GameState.dungeon.room_at(at) >= 0
	return {"combat": combat, "my_turn": combat and GameState.players.has(cur) and int(GameState.players[cur]["owner"]) == Net.local_peer_id(),
		"own_heroes": mine.size(), "steps": _hint_steps, "hurt_with_potion": hurt, "game_over": GameState.game_over,
		"can_shoot": can_shoot, "second_wind": second_wind, "caster_in_melee": caster_in_melee,
		"next_to_lock": next_to_lock, "next_to_trap": next_to_trap, "on_stairs": on_stairs, "in_room": in_room,
		"has_spells": not hud.spell_bar.entries.is_empty() and hud.spell_bar.visible}.merged(tricks)


func _update_hint() -> void:
	if not in_game:
		hud.show_hint("", "")
		return
	var id := hints.pick(_hint_context())
	if id != hud.hint_id():
		hud.show_hint(id, Hints.template(id) if id != "" else "")


## A player did `action`: the hint about it is done (saved, never shown again).
func _note_action(action: String) -> void:
	var id := Hints.hint_for_action(action)
	if id != "" and not hints.is_done(id):
		hints.mark_done(id)
		_save_cfg()
		_update_hint.call_deferred()


func _on_event_for_hints(ev: Dictionary) -> void:
	var by_door := {"door_locked": "door_lock", "lock_picked": "door_lock", "door_forced": "door_lock",
		"trap_disarmed": "trap", "trap_triggered": "trap", "descend": "stairs"}
	var hint := str(by_door.get(ev.get("type"), ""))
	if hint != "" and in_game and not hints.is_done(hint) and GameState.players.has(str(ev.get("actor", ""))) \
			and int(GameState.players[str(ev["actor"])]["owner"]) == Net.local_peer_id():
		hints.mark_done(hint)
		_save_cfg()
		_update_hint.call_deferred()
	if ev.get("type") == "attack" and in_game and not hints.is_done("attack"):
		var attacker := str(ev.get("attacker", ""))
		if GameState.players.has(attacker) and int(GameState.players[attacker]["owner"]) == Net.local_peer_id():
			hints.mark_done("attack")
			_save_cfg()
			_update_hint.call_deferred()


## What the host tells friends to type.
func _hosting_line() -> String:
	var addrs: Array = []
	for a in host_addresses:
		# friends' copies try port 24565 unless told otherwise, so name any other port
		addrs.append(Net.format_address(a, Net.port) if Net.port != Net.GAME_PORT else a)
	var where := "friends join at %s" % " or ".join(addrs) if not addrs.is_empty() else "no network address found"
	var n := Net.accepted_peers().size()
	return "Hosting on port %d · %s (%d friend%s connected)" % [Net.port, where, n, "" if n == 1 else "s"]


func _on_log(entry: Dictionary) -> void:
	log_label.add_entry(entry)


# --- the run and its end (0.10.0 T1) ----------------------------------------------------------

## The end screen over the game, and what it listens to: the delve_over event (every peer gets
## it), then the GM's closing paragraph (the first GM line after it).
func _build_end_screen(ui: CanvasLayer) -> void:
	end_screen = EndScreen.new()
	ui.add_child(end_screen)
	end_screen.new_delve_requested.connect(_new_delve_same_party)
	end_screen.change_heroes_requested.connect(func():
		title.mode = "host" if Net.is_hosting() else "play"
		_leave_game() if Net.is_online() else _return_to_menu(""))
	end_screen.title_requested.connect(func():
		title.mode = ""
		_leave_game())
	GameState.game_event.connect(_on_run_event)


func _on_run_event(ev: Dictionary) -> void:
	match str(ev.get("type", "")):
		"reset":
			end_screen.visible = false
			_closing_wait = false
		"delve_over":
			if not in_game:
				return
			end_screen.set_ui_scale(ui_scale)
			end_screen.show_delve(ev, Net.is_authority())
			_closing_wait = chronicle_enabled
			if chronicle_enabled:
				_chronicle_page = Chronicle.record(ev, end_screen.closing)
				end_screen.set_saved(_chronicle_page)
		"delve_closing":   # the GM's closing paragraph (GameState: its answer to the delve_over turn)
			end_screen.set_closing(str(ev.get("text", "")))
			if _closing_wait and end_screen.gm_closing:
				_closing_wait = false
				end_screen.set_saved(Chronicle.record(end_screen.event, end_screen.closing, _chronicle_page.get_file()))


## The end screen's New delve: the same heroes (a title for those who lived through a win),
## the same world choice and run length; online, everyone still at the table comes back.
func _new_delve_same_party() -> void:
	if not Net.is_authority():
		return
	end_screen.visible = false
	_start_gm()
	_apply_run_options()
	GameState.new_game_with_party(seed_edit.text.to_int(), GameState.party_for_restart(Net.accepted_peers() if Net.is_online() else []), _world_choice())


## What the next new_game() takes (GameState.run_options): the run length (the lobby's
## set_run_length(), --run-length=, [game] run_length, else dungeon.json's default) and the
## chronicle's line of those who went before.
func _apply_run_options() -> void:
	var length := run_length_choice if run_length_choice != "" else str(cfg.get_value("game", "run_length", ""))
	var opts := {"run_length": Run.clamp_length(length)}
	var legend := Chronicle.legend_line() if chronicle_enabled else ""
	if legend != "":
		opts["legend"] = legend
	GameState.run_options = opts


## The lobby's (T2) and the menus' way to set the next delve's run length: "short", "standard"
## or "long" (anything else: the default). Remembered as [game] run_length.
func set_run_length(length: String) -> void:
	run_length_choice = Run.clamp_length(length)
	cfg.set_value("game", "run_length", run_length_choice)


## `--run-length=short|standard|long` for the next delve; the bots and pictures keep no chronicle.
func _apply_run_args(args: PackedStringArray) -> void:
	for a in args:
		if a.begins_with("--run-length="):
			run_length_choice = Run.clamp_length(a.trim_prefix("--run-length="))
		elif a in ["--smoke", "--bot", "--bot-mouse", "--ui-shots", "--dev-shots"] or a.begins_with("--bot=") or a.begins_with("--replay="):
			chronicle_enabled = false


## The player's own hero takes the title the chronicle gives its name (a win it lived through).
func _titled(choice: Dictionary) -> Dictionary:
	var t := Chronicle.title_for(name_edit.text) if chronicle_enabled else ""
	if t == "":
		return choice
	var out := choice.duplicate(true)
	out["title"] = t
	return out


## `-- --play [--seed=N] [--heroes=N]`: skip the menu, straight into a local game.
func _quick_play(args: PackedStringArray) -> void:
	for a in args:
		if a.begins_with("--seed="):
			seed_edit.text = a.trim_prefix("--seed=")
		elif a.begins_with("--heroes="):
			heroes_spin.value = clampi(a.trim_prefix("--heroes=").to_int(), 1, 4)
	_start_local()


## Command-line online sessions (docs/DEBUG.md; scripts/net-test.sh drives them):
##   `-- --host [--seed=N] [--heroes=N] [--name=X] [--port=N]` hosts a game at once,
##   `-- --join=ADDRESS [--name=X]` joins one.
## `--bot[=steps]` then lets the smoke bot play this machine's heroes, waits until the
## game goes quiet and prints a NETBOT line that every peer can compare. With it:
##   `--wait-friends=N` (host): wait for N friends before playing;
##   `--restart`: a second round; the host starts a new delve as R does after a wipe;
##   `--hold=S` (host): stay S seconds after the last NETBOT, then leave and quit;
##   `--shot=file.png`: save file-<round>.png at each NETBOT (in a window only).
## Test scenarios (debug builds; scripts/net-scenarios.sh): `--rounds=N`, `--gate=PATH`,
## `--record=PATH`, `--drop-on-turn[=crash]`, `--await-drop`, `--hold-combat-for=N`, `--spam`;
## `--soak=DIR [--soak-from=K]` for the long soak (SoakBot, scripts/soak.sh).
## A bot that lands back in the menu (host left, refused, unreachable) prints NETMENU
## and quits.
func _quick_net(args: PackedStringArray) -> void:
	var host := "--host" in args
	var join := ""
	var bot := -1
	var wait_friends := 0
	var hold := 3.0
	var rounds := 2 if "--restart" in args else 1
	var restart := "--restart" in args
	if OS.is_debug_build():
		TableBot.attach(self, args)   # 0.10.0 T3: --chat-test, --spectate-kill, --spectate-test (net-scenarios.sh)
		for a in args:
			if a.begins_with("--rounds="):
				rounds = maxi(1, a.trim_prefix("--rounds=").to_int())
			elif a.begins_with("--gate="):
				_bot_gate = a.trim_prefix("--gate=")
			elif a.begins_with("--record="):
				_bot_record = a.trim_prefix("--record=")
			elif a == "--drop-on-turn" or a.begins_with("--drop-on-turn="):
				_bot_drop = "crash" if a == "--drop-on-turn=crash" else "leave"
			elif a.begins_with("--hold-combat-for="):
				_bot_hold_for = a.trim_prefix("--hold-combat-for=").to_int()
			elif a == "--spam":
				_bot_spam = true
			elif a == "--await-drop":
				_bot_await_drop = true
			elif a == "--bot-mouse":
				_bot_mouse = true
			elif a.begins_with("--bad-looks="):   # 0.9.0: a cheating client's hello (scripts/net-scenarios.sh looks)
				Net.hello_tamper = a.trim_prefix("--bad-looks=")
			elif a == "--bad-ancestry":   # 0.10.0 S2: a cheating client's hello names an ancestry its species hasn't (net-scenarios.sh looks)
				Net.hello_tamper = "ancestry"
			elif a.begins_with("--client-id="):   # 0.10.0 T2: another install on this machine (net-scenarios.sh)
				Net.client_id_override = a.trim_prefix("--client-id=")
			elif a.begins_with("--away-minutes="):
				Net.away_minutes = maxf(0.0, a.trim_prefix("--away-minutes=").to_float())
			elif a == "--away-bot":
				cfg.set_value("net", "away", "bot")   # in memory: command-line sessions never save settings
				Net.away_mode = "bot"
			elif a.begins_with("--ready-after="):
				_bot_ready_after = a.trim_prefix("--ready-after=").to_float()
			elif a.begins_with("--gift="):
				_bot_gift = a.trim_prefix("--gift=")
			elif a.begins_with("--save-to="):
				_bot_save_to = a.trim_prefix("--save-to=")
	for a in args:
		if a.begins_with("--name="):
			name_edit.text = a.trim_prefix("--name=")
		elif a.begins_with("--seed="):
			seed_edit.text = a.trim_prefix("--seed=")
		elif a.begins_with("--heroes="):
			heroes_spin.value = clampi(a.trim_prefix("--heroes=").to_int(), 1, 4)
		elif a.begins_with("--join="):
			join = a.trim_prefix("--join=")
		elif a.begins_with("--port="):
			port_override = clampi(a.trim_prefix("--port=").to_int(), 1024, 65535)
		elif a.begins_with("--wait-friends="):
			wait_friends = a.trim_prefix("--wait-friends=").to_int()
		elif a.begins_with("--hold="):
			hold = a.trim_prefix("--hold=").to_float()
		elif a.begins_with("--shot="):
			_bot_shot = a.trim_prefix("--shot=")
		elif a == "--bot":
			bot = 300
		elif a.begins_with("--bot="):
			bot = a.trim_prefix("--bot=").to_int()
	var lobby := "--lobby" in args
	var resume := ""
	for a in args:
		if a.begins_with("--resume="):
			resume = a.trim_prefix("--resume=")
			lobby = true
	if not host and join.is_empty():
		return
	save_choices = false
	provider_option.select(0)
	GameState.changed.connect(func(): _bot_last_change = Time.get_ticks_msec())
	GameState.game_event.connect(_bot_count_delves)
	if bot >= 0:
		Net.disconnected.connect(_bot_back_in_menu)
	if host:
		if bot >= 0:
			Net.seat_changed.connect(_bot_print_seat)
			if _bot_gift != "":
				GameState.game_event.connect(_bot_gift_on_join)
		if lobby:
			_open_table(resume)
		else:
			_host_lan()
		if not Net.is_hosting():
			print("NETBOT error=could not host: %s" % menu_status.text)
			get_tree().quit(1)
			return
		if bot >= 0:
			GameState.game_event.connect(func(ev: Dictionary):
				if ev["type"] == "spawned":
					_bot_print_peer.call_deferred("joined", str(ev.get("actor", "")), 0))
			multiplayer.peer_disconnected.connect(func(id: int):
				_bot_seen_drop = true
				_bot_print_peer.call_deferred("left", "", id))
	else:
		if _bot_ready_after >= 0.0:
			Net.lobby_entered.connect(func():
				await get_tree().create_timer(_bot_ready_after).timeout
				if Net.is_online() and not in_game:
					print("NETLOBBY ready peer=%d" % Net.local_peer_id())
					Net.set_ready(true))
		_join(join)
		if not Net.is_online():
			print("NETMENU in_game=false reason=%s" % menu_status.text)
			get_tree().quit(1)
			return
		await Net.joined
		if bot >= 0 and _bot_spam:
			NetBot.rogue_rpcs()
	if bot < 0:
		return
	if host and lobby:
		await _bot_lobby_start(wait_friends)
	if host and wait_friends > 0:
		var until := Time.get_ticks_msec() + 30000
		while Net.accepted_peers().size() < wait_friends and Time.get_ticks_msec() < until:
			await get_tree().create_timer(0.1).timeout
	if SoakBot.wanted(args):   # the long soak (scripts/soak.sh) drives its own checkpoints
		await SoakBot.new(self, args, bot, host).run()
		return
	var seen_map := GameState.map_version
	for r in rounds:
		if r > 0:
			if host:
				await get_tree().create_timer(3.0).timeout   # every peer has printed round r
				await _bot_wait_gate(r + 1)
				if restart:
					_restart_online()
			elif restart:
				var until := Time.get_ticks_msec() + 30000
				while in_game and GameState.map_version == seen_map and Time.get_ticks_msec() < until:
					await get_tree().create_timer(0.1).timeout
		await _bot_play(bot)
		if _bot_dropped:
			return
		await _bot_settle()
		_print_netbot(r + 1)
		seen_map = GameState.map_version
	if host and _bot_save_to != "":
		await get_tree().create_timer(hold).timeout   # every friend has printed its NETBOT before the save changes anything
		_bot_save()
	if host:
		await get_tree().create_timer(hold).timeout
		for l in PerfCounters.netbytes_lines():   # payload bytes per friend (scripts/net-test.sh)
			print(l)
		Net.leave()
		get_tree().quit(0)


var _bot_last_change := 0
# 0.10.0 T2 test flags (debug builds; scripts/net-scenarios.sh lobby, save_resume, reconnect):
var _bot_ready_after := -1.0   # `--ready-after=S` (friend): mark ready S s after sitting down in the lobby
var _bot_gift := ""            # `--gift=NAME` (host): when NAME's hero joins, 900 XP and a potion (dev ops)
var _bot_save_to := ""         # `--save-to=SLOT` (host): after the last round, out of a fight, save to SLOT
var _bot_lobby_refused := false
var _bot_shot := ""    # `--shot=file.png`: a screenshot per round (needs a window, not --headless)
var _bot_delves := 0   # "reset" events seen: new delves started (a client misses the one before it joined)
# Test scenarios (debug builds only; docs/DEBUG.md, scripts/net-scenarios.sh):
var _bot_gate := ""      # `--gate=PATH`: host waits for the file PATH-<round> before rounds 2+
var _bot_record := ""    # `--record=PATH`: host saves PATH-<round>.replay at each NETBOT
var _bot_drop := ""      # `--drop-on-turn[=crash]`: friend leaves (or dies) on its first turn in a fight
var _bot_dropped := false
var _bot_hold_for := 0   # `--hold-combat-for=N`: host stops acting in its first fight until N friends are in
var _bot_held := false
var _bot_spam := false   # `--spam`: friend also sends bursts of intents it must not get away with
var _bot_steps_left := 0 # steps the bot still has this round (printed when a friend leaves)
var _bot_await_drop := false  # `--await-drop` (host): wait out a friend's turn until a friend has left
var _bot_seen_drop := false
var _bot_mouse := false       # `--bot-mouse`: the bot walks to doors and strikes foes by clicking (click-to-move over the network)
var _bot_mouse_clicks := 0
var _bot_mouse_steps := 0     # steps its click-to-move walks took that landed


## `--lobby` / `--resume=SLOT` (host bot): waits (at most 60 s) for `want` friends to sit down,
## then tries to start every 0.2 s; the first try while someone isn't ready is refused and
## printed (NETLOBBY refused missing=...), the start too (NETLOBBY start ...).
func _bot_lobby_start(want: int) -> void:
	var until := Time.get_ticks_msec() + 60000
	while Net.lobby_open and Time.get_ticks_msec() < until:
		if Net._seat_order.size() >= want:
			var view := Net.lobby_view()
			var ready := _bot_ready_count(view)
			if Net.can_start():
				print("NETLOBBY start seats=%d ready=%d/%d hash=%s" % [view["seats"].size(), ready, view["seats"].size(), Net.lobby_hash(view)])
				_start_lobby_delve()
				return
			if not _bot_lobby_refused:
				_bot_lobby_refused = true
				var started := _start_lobby_delve()
				print("NETLOBBY refused=%s missing=%s ready=%d/%d" % [not started, ",".join(Net.lobby_missing()), ready, view["seats"].size()])
		await get_tree().create_timer(0.2).timeout
	if Net.lobby_open:
		print("NETLOBBY timeout seats=%d missing=%s" % [Net._seat_order.size(), ",".join(Net.lobby_missing())])
		_start_lobby_delve()   # still refused while someone isn't ready: the scenario fails on it


static func _bot_ready_count(view: Dictionary) -> int:
	return view.get("seats", []).filter(func(s): return s.get("host", false) or s.get("ready", false)).size()


## Every peer of a bot session: a line per lobby view (seats, ready marks, the cards' hash).
func _bot_lobby_line(view: Dictionary) -> void:
	if not _bot_mode():
		return
	var names: Array = view.get("seats", []).map(func(s): return "%s%s" % [str(s.get("name", "?")).replace(" ", "_"), "+" if s.get("host", false) or s.get("ready", false) else "-"])
	print("NETLOBBY view peer=%d seats=%d ready=%d/%d hash=%s cards=[%s]" % [Net.local_peer_id(), view.get("seats", []).size(), _bot_ready_count(view),
		view.get("seats", []).size(), Net.lobby_hash(view), "|".join(names)])


func _bot_mode() -> bool:
	for a in OS.get_cmdline_user_args():
		if a == "--bot" or a.begins_with("--bot="):
			return true
	return false


## The host bot's line when a hero changes hands (Net.seat_changed): away, back, claimed from a save.
func _bot_print_seat(hero_id: String, owner: int, away: bool) -> void:
	(func():
		if GameState.players.has(hero_id):
			print("NETSEAT %s owner=%d %s" % ["away" if away else "back", owner, _bot_hero_line(hero_id)])).call_deferred()


## One hero as the scenarios compare it: id, name, XP, level, HP, items, conditions.
func _bot_hero_line(id: String) -> String:
	var h: Dictionary = GameState.players[id]
	var conds: Array = h.get("conditions", []).map(func(c): return str(c.get("id", "?")))
	return "hero=%s name=%s xp=%d level=%d hp=%d/%d items=%s conditions=%s away=%s" % [id, str(h["name"]).replace(" ", "_"), int(h.get("xp", 0)),
		int(h.get("level", 1)), int(h["hp"]), int(h["max_hp"]), "+".join(h["inventory"].map(func(i): return (str(i["key"]) + ("x%d" % int(i["n"]) if int(i.get("n", 1)) > 1 else "")) if typeof(i) == TYPE_DICTIONARY else str(i).replace(" ", "_"))) if not h["inventory"].is_empty() else "-",
		"+".join(conds) if not conds.is_empty() else "-", h.get("away", false)]


## `--gift=NAME` (host bot): when a hero named NAME joins, the host's dev ops give it 900 XP and
## a potion (recorded debug inputs), so XP and items to come back to are not those of a new hero,
## and spawn two goblins in the room where everyone starts, so a fight (and NAME's turn) comes.
func _bot_gift_on_join(ev: Dictionary) -> void:
	if ev.get("type") != "spawned" or not GameState.players.has(str(ev.get("actor", ""))):
		return
	var id := str(ev["actor"])
	if str(GameState.players[id]["name"]) != _bot_gift or int(GameState.players[id]["owner"]) == 1:
		return
	_bot_gift = ""   # once: a hero is "spawned" again on every new level
	(func():
		var mine := ""
		for hid in GameState.player_order:
			if int(GameState.players[hid]["owner"]) == 1:
				mine = hid
				break
		if mine == "" or not GameState.players.has(id):
			return
		GameState.handle_intent(1, {"type": "debug", "op": "set_xp", "actor": mine, "target": id, "xp": 900})
		GameState.handle_intent(1, {"type": "debug", "op": "give", "actor": mine, "target": id, "item": "a potion of healing"})
		# and a fight at once, in the room where everyone starts, so the friend's turn comes up
		GameState.handle_intent(1, {"type": "debug", "op": "spawn", "actor": mine, "key": "goblin", "count": 2})
		print("NETGIFT %s" % _bot_hero_line(id))).call_deferred()


## `--save-to=SLOT` (host bot): out of a fight (the dev op `clear` ends one) the host saves, as F5
## does, and prints NETSAVE and a NETSEAT line per hero (what the friends must get back).
func _bot_save() -> void:
	var me: String = _own_heroes()[0] if not _own_heroes().is_empty() else ""
	if GameState.game_over and GameState.debug_enabled:   # a wiped party: back on their feet first (dev op revive)
		for id in GameState.player_order.duplicate():
			GameState.handle_intent(1, {"type": "debug", "op": "revive", "actor": me, "target": id})
	if GameState.mode == "combat" and GameState.debug_enabled:
		GameState.handle_intent(1, {"type": "debug", "op": "clear", "actor": me})
	var err := SaveGame.write(_bot_save_to, _save_extra())
	print("NETSAVE slot=%s error=%s mode=%s seats=%d state=%s file=%s" % [_bot_save_to, err.replace(" ", "_") if err != "" else "-", GameState.mode, Net.save_seats().size(),
		GameState.state_hash(), ProjectSettings.globalize_path(SaveGame.path_for(_bot_save_to))])
	for id in GameState.player_order:
		print("NETSEAT saved owner=%d %s" % [int(GameState.players[id]["owner"]), _bot_hero_line(id)])


func _bot_count_delves(ev: Dictionary) -> void:
	if ev["type"] == "reset":
		_bot_delves += 1


func _bot_play(steps: int) -> void:
	var waited_turn := ""
	var i := 0
	while i < steps:
		_bot_steps_left = steps - i
		if not in_game:
			return
		if GameState.game_over and end_screen != null and end_screen.visible:
			# 0.10.0 integration: the delve is over and its end screen is up: keys would press its
			# buttons (a friend's Title leaves the table), so the step passes with no key, as long
			# as a key's step takes (the scenarios' timing stays as it was)
			i += 1
			await get_tree().create_timer(0.03).timeout
			continue
		# `--await-drop` (host): until a friend has left, a friend's turn in a fight spends
		# none of the bot's steps. The friend may be gone (a crash is noticed only after
		# ENet's timeout, up to Net.PEER_TIMEOUT_MS) and key presses out of turn do nothing,
		# so a fixed step budget could run out before the host notices. It waits for the
		# turn to pass instead, once per turn and at most a few seconds past that timeout.
		if _bot_await_drop and not _bot_seen_drop and Net.is_authority() and _bot_friend_holds_turn():
			var turn := "%d/%s" % [GameState.round_num, GameState.current_actor()]
			if turn != waited_turn:
				waited_turn = turn
				await _bot_wait_turn_passes(Net.PEER_TIMEOUT_MS + 5000)
				continue
		i += 1
		if _bot_hold_for > 0 and not _bot_held and GameState.mode == "combat":
			await _bot_hold_combat()
		if _bot_drop != "" and _bot_my_turn():
			_bot_leave_now()
			return
		if _bot_spam:
			for intent in NetBot.spam_intents(Net.local_peer_id(), i):
				Net.send_intent(intent)
		if _bot_mouse and await _bot_mouse_step():
			continue
		if _smoke_wants_second_wind():
			_smoke_press(KEY_C)
			await get_tree().create_timer(0.03).timeout
			continue
		if _smoke_wants_shot():
			_smoke_press(KEY_F)   # aim, then let fly: the real targeting mode, over the network
			await get_tree().create_timer(0.03).timeout
			_smoke_press(KEY_F)
			await get_tree().create_timer(0.03).timeout
			continue
		if _smoke_wants_door_key():
			_smoke_press(KEY_E)   # search the room, or take the stairs (the host presses twice: confirm)
			await get_tree().create_timer(0.03).timeout
			if _smoke_on_stairs() and Net.is_authority():
				_smoke_press(KEY_E)
				await get_tree().create_timer(0.03).timeout
			continue
		_smoke_move(_smoke_next_step())
		await get_tree().create_timer(0.03).timeout
	if _bot_drop != "":
		print("NETDROP none: no turn in a fight came up")


## `--bot-mouse`: one click as a player would make it (the nearest closed door, or a foe
## next to the hero on its turn), through main.gd's own click handling, then wait for the
## walk: on a client each step goes to the host and must come back in a snapshot before
## the next. True if the click did something.
func _bot_mouse_step() -> bool:
	var target := _smoke_mouse_target(false)
	if target == MouseController.NO_TILE:
		return false
	var id := _acting_id()
	var before: Vector2i = GameState.players[id]["pos"]
	var seq := GameState.event_seq
	_map_click(target)
	_bot_mouse_clicks += 1
	var until := Time.get_ticks_msec() + 8000
	var at := before
	while mouse.walking() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
		if GameState.players.has(id) and GameState.players[id]["pos"] != at:
			at = GameState.players[id]["pos"]
			_bot_mouse_steps += 1
	await get_tree().create_timer(0.05).timeout
	if not GameState.players.has(id):
		return true
	return GameState.players[id]["pos"] != before or GameState.event_seq != seq


## A fight is on and the hero whose turn it is belongs to another machine.
func _bot_friend_holds_turn() -> bool:
	var cur := GameState.current_actor()
	return GameState.mode == "combat" and not GameState.game_over and GameState.players.has(cur) \
		and int(GameState.players[cur]["owner"]) != Net.local_peer_id()


## Waits until the turn that is up now passes (or the fight or the game ends), at most `ms`.
func _bot_wait_turn_passes(ms: int) -> void:
	var cur := GameState.current_actor()
	var round_now := GameState.round_num
	var until := Time.get_ticks_msec() + ms
	while in_game and _bot_friend_holds_turn() and GameState.current_actor() == cur and GameState.round_num == round_now \
			and Time.get_ticks_msec() < until:
		await get_tree().create_timer(0.1).timeout


## It is one of our heroes' turn in a fight.
func _bot_my_turn() -> bool:
	var cur := GameState.current_actor()
	return GameState.players.has(cur) and int(GameState.players[cur]["owner"]) == Net.local_peer_id()


## `--drop-on-turn`: hang up in the middle of our own turn ("leave"), or die on the
## spot with no goodbye, as a crash or a pulled cable would ("crash").
func _bot_leave_now() -> void:
	var cur := GameState.current_actor()
	print("NETDROP peer=%d actor=%s round=%d how=%s" % [Net.local_peer_id(), cur, GameState.round_num, _bot_drop])
	_bot_dropped = true
	if _bot_drop == "crash":
		OS.kill(OS.get_process_id())
		return
	Net.leave()
	get_tree().quit(0)


## `--hold-combat-for=N`: the host's heroes stop acting in the first fight until N
## friends are in, so a friend can join mid-combat (at most 60 s).
func _bot_hold_combat() -> void:
	_bot_held = true
	print("NETHOLD round=%d friends=%d" % [GameState.round_num, Net.accepted_peers().size()])
	var until := Time.get_ticks_msec() + 60000
	while Net.accepted_peers().size() < _bot_hold_for and Time.get_ticks_msec() < until:
		await get_tree().create_timer(0.1).timeout


## `--gate=PATH`: before round `round_no`, wait (at most 120 s) for the test script to
## create PATH-<round_no>, e.g. once a dropped friend has come back.
func _bot_wait_gate(round_no: int) -> void:
	if _bot_gate == "":
		return
	var path := "%s-%d" % [_bot_gate, round_no]
	var until := Time.get_ticks_msec() + 120000
	while not FileAccess.file_exists(path) and Time.get_ticks_msec() < until:
		await get_tree().create_timer(0.1).timeout


## Host: one line per hero that joins (a friend's hello, a restart) and per friend
## who leaves, after the rules have dealt with it (deferred).
func _bot_print_peer(what: String, hero_id: String, peer: int) -> void:
	var cur := GameState.current_actor()
	var turn_owner := int(GameState.players[cur]["owner"]) if GameState.players.has(cur) else 0
	if what == "joined":
		if not GameState.players.has(hero_id):
			return
		var h: Dictionary = GameState.players[hero_id]
		print("NETPEER joined peer=%d hero=%s name=%s hp=%d/%d mode=%s in_initiative=%s party=%d" % [
			int(h["owner"]), hero_id, str(h["name"]).replace(" ", "_"), int(h["hp"]), int(h["max_hp"]),
			GameState.mode, GameState.initiative.has(hero_id), GameState.player_order.size()])
	else:
		var left := 0
		var away := 0
		for id in GameState.player_order:
			if int(GameState.players[id]["owner"]) == peer:
				left += 1
				away += 1 if GameState.players[id].get("away", false) else 0
		print("NETPEER left peer=%d away=%d heroes_left=%d mode=%s turn=%s turn_owner=%d round=%d party=%d bot_steps_left=%d view=%s" % [
			peer, away, left, GameState.mode, cur if cur != "" else "-", turn_owner, GameState.round_num, GameState.player_order.size(), _bot_steps_left, GameState.view_hash()])


## Waits until no state change for 2 s (every bot has stopped and the last snapshot
## arrived), at most 30 s.
func _bot_settle() -> void:
	var until := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() - _bot_last_change < 2000 and Time.get_ticks_msec() < until:
		await get_tree().create_timer(0.2).timeout


func _print_netbot(round_no: int) -> void:
	var party: Array = []
	for id in GameState.player_order:
		party.append("%s/%d" % [GameState.players[id]["name"], int(GameState.players[id]["owner"])])
	_ensure_controlled()
	var own := GameState.players.has(controlled_id) and int(GameState.players[controlled_id]["owner"]) == Net.local_peer_id()
	var heroes: Array = GameState.player_order.map(func(id): return Character.title(GameState.players[id]).replace(" ", "-"))
	var state := GameState.state_hash() if Net.is_authority() and GameState.dice else "-"
	# each hero's build: level-1 max HP/AC/scores (str.dex.con.int.wis.cha)/weapon, so a
	# hand-picked joiner can be checked (scripts/net-test.sh) whatever level it has reached
	# (max HP at level 1 from its scores; the Ability Score Improvement waits for level 4)
	var builds: Array = GameState.player_order.map(func(id):
		var h: Dictionary = GameState.players[id]
		return "%d/%d/%s/%s" % [Character.max_hp_at(h, 1, h["abilities"]), int(h["ac"]), ".".join(Rules.ABILITIES.map(func(a): return str(h["abilities"][a]))), str(h.get("weapon", "")).replace(" ", "-")])
	# 0.9.0: each hero's looks (skin.hair.hair_style.beard.mark.cloak.height) and the hash of the tokens this peer draws
	var looks: Array = GameState.player_order.map(func(id): return ".".join(Looks.PARTS.map(func(p): return str(GameState.players[id].get("looks", {}).get(p, "-")))))
	print("NETBOT round=%d peer=%d authority=%s in_game=%s rooms=%d level=%d mode=%s game_over=%s controls_own=%s delves=%d away_turns=%d view=%s state=%s heroes=%s builds=%s looks=%s tokens=%s party=[%s]" % [
		round_no, Net.local_peer_id(), Net.is_authority(), in_game, GameState.dungeon.rooms.size() if GameState.dungeon else 0, GameState.dungeon_level + 1,
		GameState.mode, GameState.game_over, own, _bot_delves, Net.away_turns, GameState.view_hash(), state, "|".join(heroes), "|".join(builds), "|".join(looks),
		HeroLooks.party_hash(GameState.players, GameState.player_order).left(16), "|".join(party)])
	if _bot_record != "" and Net.is_authority():
		var path := Replay.save("%s-%d.replay" % [_bot_record, round_no])
		print("NETREPLAY round=%d file=%s state=%s" % [round_no, ProjectSettings.globalize_path(path) if path != "" else "-", state])
	print("NETHUD round=%d %s" % [round_no, status_label.text.get_slice("\n", 0)])
	if _bot_mouse:
		print("NETMOUSE round=%d clicks=%d steps=%d last_stop=%s" % [round_no, _bot_mouse_clicks, _bot_mouse_steps, mouse.last_stop])
	if _bot_shot != "" and DisplayServer.get_name() != "headless":
		var path := _bot_shot.get_basename() + "-%d.png" % round_no
		get_viewport().get_texture().get_image().save_png(path)
		print("NETSHOT %s" % ProjectSettings.globalize_path(path))


func _bot_back_in_menu(reason: String) -> void:
	print("NETMENU in_game=%s menu=%s hud=%s map=%s reason=%s" % [in_game, menu.visible, hud.visible, board.visible, reason])
	for l in PerfCounters.netbytes_lines():   # payload bytes from the host (scripts/net-test.sh)
		print(l)
	get_tree().quit(0)


## `--ui-shots=DIR [--ui-scale=S]` (debug builds): a picture of every screen (UiShots).
func _ui_shots(args: PackedStringArray) -> void:
	var dir := ""
	var scale := 0.0
	for a in args:
		if a.begins_with("--ui-shots="):
			dir = a.trim_prefix("--ui-shots=")
		elif a.begins_with("--ui-scale="):
			scale = clampf(a.trim_prefix("--ui-scale=").to_float(), 0.75, 2.0)
	if dir != "":
		UiShots.run(self, dir, scale)


# --- replays ----------------------------------------------------------------------

## `-- --replay=<file>`: re-runs a recorded game and checks it reproduces (exit 0/1).
## With `--watch`, plays it in the window at reading speed instead. With `--spam-check`
## (debug builds), also proves every intent a `--spam` bot sent changed nothing.
func _run_replay(path: String, watch: bool) -> void:
	var rec := Replay.read(path)
	if rec.is_empty():
		print("REPLAY error=could not read %s" % path)
		get_tree().quit(2)
		return
	if "--spam-check" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var c := NetBot.spam_check(rec)
		print("SPAMCHECK error=%s spam=%d allowed=%d violations=%d matches=%s hash=%s first=%s" % [
			c["error"], c["spam"], c["allowed"], c["violations"], c["matches"], c["hash"], c["first"]])
		get_tree().quit(0 if c["error"] == "" and c["violations"] == 0 and c["matches"] else 1)
		return
	if not watch:
		var r := Replay.run(rec)
		print("REPLAY error=%s inputs=%d matches=%s data_changed=%s hash=%s" % [r["error"], r["inputs"], r["matches"], r["data_changed"], r["hash"]])
		get_tree().quit(0 if r["error"] == "" and r["matches"] else 1)
		return
	var err := Replay.begin(rec)
	if err != "":
		print("REPLAY error=%s" % err)
		get_tree().quit(2)
		return
	_show_game()
	for op in rec["inputs"]:
		Replay.step(op)
		await get_tree().create_timer(0.12).timeout
	print("REPLAY watched inputs=%d matches=%s" % [rec["inputs"].size(), GameState.state_hash() == str(rec.get("final_hash", ""))])


# --- dev smoke run -----------------------------------------------------------------

## `emberdeep.x86_64 -- --smoke [--shot=/path/to.png] [--steps=N]`
## Starts a seeded 2-hero hot-seat game and plays it by sending real key events
## through the input pipeline (walks to the nearest unexplored door, fights what it
## meets), then saves a screenshot, prints a summary and quits. A seed for playtest bots.
func _run_smoke() -> void:
	var shot := "user://smoke.png"
	var steps := 400
	var record := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--record="):
			record = a.trim_prefix("--record=")
		elif a.begins_with("--shot="):
			shot = a.trim_prefix("--shot=")
		elif a.begins_with("--steps="):
			steps = a.trim_prefix("--steps=").to_int()
	save_choices = false   # a bot run must not mark the player's hints as done
	seed_edit.text = "4242"
	heroes_spin.value = 2
	_select_world("random")   # whatever the settings say; --world=ID picks one
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--world="):
			_select_world(a.trim_prefix("--world="))
	_select_choice(Character.suggested(GameData.default_class))   # Fighter + a Rogue companion, whatever the settings say
	provider_option.select(0)
	_start_local()
	var potions_used := 0
	var shots := 0
	var second_winds := 0
	var use_mouse := "--mouse" in OS.get_cmdline_user_args()
	var mouse_walks := 0
	var mouse_steps := 0
	var mouse_attacks := 0
	for i in steps:
		if GameState.game_over:
			break
		if use_mouse:
			# --mouse: walk to the next door by clicking it, and strike foes by clicking them
			# like a player, look before clicking: let the camera settle on the hero first
			var settle_until := Time.get_ticks_msec() + 800
			var last_cam: Vector2 = board.camera_focus()
			while Time.get_ticks_msec() < settle_until:
				await get_tree().process_frame
				if board.camera_focus().distance_to(last_cam) < 0.25 / BoardView.TILE:   # a quarter pixel
					break
				last_cam = board.camera_focus()
			var target := _smoke_mouse_target()
			if target != MouseController.NO_TILE:
				var at_start: Vector2i = GameState.players[_acting_id()]["pos"]
				# counted by event number: recent_events is capped (it drops its oldest), so its
				# size before and after can go down
				var seq_before: int = GameState.event_seq
				var since := func(type: String) -> int:
					return GameState.recent_events.filter(func(e): return e["type"] == type and int(e["seq"]) > seq_before).size()
				_smoke_click(target)
				await get_tree().process_frame
				if mouse.walking():
					mouse_walks += 1
				var until := Time.get_ticks_msec() + 4000
				while mouse.walking() and Time.get_ticks_msec() < until:
					await get_tree().process_frame
				mouse_steps += since.call("moved")
				var hit: int = since.call("attack")
				mouse_attacks += hit
				await get_tree().process_frame
				if GameState.players.has(_acting_id()) and GameState.players[_acting_id()]["pos"] != at_start or hit > 0:
					continue   # the click did something; else the keys take this step
		if _smoke_wants_second_wind():
			_smoke_press(KEY_C)   # Second Wind, through the real class_action binding
			await get_tree().process_frame
			second_winds += 1
			continue
		if _smoke_wants_shot():
			_smoke_press(KEY_F)   # open the targeting mode
			await get_tree().process_frame
			if shots == 0:
				# a picture of the targeting mode, beside the run's own screenshot
				await get_tree().create_timer(0.4).timeout
				var aim_shot := shot.get_basename() + "-targeting.png"
				get_viewport().get_texture().get_image().save_png(aim_shot)
				print("SMOKE targeting_shot=%s banner=%s" % [ProjectSettings.globalize_path(aim_shot), Glyphs.plain(hud.banner_text).replace("\n", " | ")])
			_smoke_press(KEY_F)   # let fly
			await get_tree().process_frame
			await get_tree().process_frame
			shots += 1
			continue
		if _smoke_wants_potion():
			var drinker := _acting_id()
			var before := GameState.potion_count(GameState.players[drinker])
			_smoke_press(KEY_Q)   # drink, through the real use_item binding
			await get_tree().process_frame
			if GameState.players.has(drinker) and GameState.potion_count(GameState.players[drinker]) < before:
				potions_used += 1
			continue
		if _smoke_wants_door_key():
			_smoke_press(KEY_E)   # search the room, or take the stairs (pressed twice: lead everyone down)
			await get_tree().process_frame
			if _smoke_on_stairs():
				_smoke_press(KEY_E)
				await get_tree().process_frame
			await get_tree().process_frame
			continue
		_smoke_move(_smoke_next_step())
		await get_tree().process_frame
		await get_tree().process_frame
	print("SMOKE potions_used=%d shots=%d second_winds=%d searches=%d level=%d" % [potions_used, shots, second_winds, _bot_searched.size(), GameState.dungeon_level + 1])
	if use_mouse:
		print("SMOKE mouse_walks=%d mouse_steps=%d mouse_attacks=%d last_stop=%s" % [mouse_walks, mouse_steps, mouse_attacks, mouse.last_stop])
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(shot)
	if record != "":
		print("SMOKE replay=%s" % Replay.save(record))
	var hp: Array = []
	for id in GameState.player_order:
		hp.append("%s %d/%d" % [GameState.players[id]["name"], GameState.players[id]["hp"], GameState.players[id]["max_hp"]])
	print("SMOKE world=%s rooms=%d unexplored_doors=%d monsters=%d mode=%s game_over=%s log=%d heroes=[%s] shot=%s" % [
		GameState.setting_id if GameState.setting_id != "" else "classic", GameState.dungeon.rooms.size(), GameState.dungeon.doors.size(), GameState.monsters.size(),
		GameState.mode, GameState.game_over, GameState.log_seq, ", ".join(hp), ProjectSettings.globalize_path(shot)])
	get_tree().quit()


## A real left click (motion, press, release) at the centre of map square p.
func _smoke_click(p: Vector2i) -> void:
	# a real event comes in window pixels: undo the window's stretch (content scale)
	var at: Vector2 = get_tree().root.get_final_transform() * board.tile_to_screen(p)
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	Input.parse_input_event(move)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = at
		ev.global_position = at
		ev.pressed = pressed
		Input.parse_input_event(ev)


## --mouse smoke: what to click now: a foe next to the acting hero on its turn (an
## attack), else, exploring, the nearest closed door on the map part of the screen
## (a walk). NO_TILE: let the keys play this step.
func _smoke_mouse_target(on_screen: bool = true) -> Vector2i:
	var id := _acting_id()
	if not GameState.players.has(id) or int(GameState.players[id]["hp"]) <= 0:
		return MouseController.NO_TILE
	var hero: Dictionary = GameState.players[id]
	if GameState.mode == "combat":
		if GameState.current_actor() != id or not hero["has_action"]:
			return MouseController.NO_TILE
		for d in DungeonGenerator.DIRS:
			if mouse.visible_monster_at(hero["pos"] + d) != "":
				return hero["pos"] + d
		return MouseController.NO_TILE
	var view := get_viewport().get_visible_rect()
	view.size.x -= hud.side_width
	var best := MouseController.NO_TILE
	for door in GameState.dungeon.doors:
		var at: Vector2 = board.tile_to_screen(door)
		if GameState.dungeon.revealed.has(door) and (not on_screen or (view.grow(-24).has_point(at) and not hud.covers(at))):
			var path := mouse.find_path(hero["pos"], door, id)
			if not path.is_empty() and (best == MouseController.NO_TILE or path.size() < mouse.find_path(hero["pos"], best, id).size()):
				best = door
	return best


## A bot's or the smoke test's one grid step `d` (ZERO: Space, wait), pressed as a player
## would: the grid's own key top-down, and on the turned 2.5D board the key or two-key chord
## whose screen direction is `d` (ScreenMoves), so the bots walk through the same input code.
const SMOKE_MOVE_KEYS := {"move_up": KEY_W, "move_down": KEY_S, "move_left": KEY_A, "move_right": KEY_D}
func _smoke_move(d: Vector2i) -> void:
	if d == Vector2i.ZERO:
		_smoke_press(KEY_SPACE)
		return
	var actions: Array = ScreenMoves.keys_for(d) if ScreenMoves.applies(board) else []
	if actions.is_empty():
		actions = [InputBindings.MOVES.find_key(d)]
	for pressed in [true, false]:
		for a in actions:
			var ev := InputEventKey.new()
			ev.keycode = SMOKE_MOVE_KEYS[a]
			ev.physical_keycode = SMOKE_MOVE_KEYS[a]
			ev.pressed = pressed
			Input.parse_input_event(ev)


func _smoke_press(key: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()   # like a real keyboard: logical and physical code
		ev.keycode = key
		ev.physical_keycode = key
		ev.pressed = pressed
		Input.parse_input_event(ev)


## The acting hero carries a potion, may use it now, and is below half HP or next to
## a dying ally (Q gives it to them then).
func _smoke_wants_potion() -> bool:
	var id := _acting_id()
	if not GameState.players.has(id):
		return false
	var h: Dictionary = GameState.players[id]
	var may_act: bool = GameState.mode != "combat" or (GameState.current_actor() == id and h.get("has_bonus_action", true))
	var needed: bool = int(h["hp"]) * 2 < int(h["max_hp"]) or not GameState.dying_ally_next_to(h["pos"]).is_empty()
	return int(h["hp"]) > 0 and needed and GameState.potion_count(h) > 0 and may_act


## The acting hero should shoot or cast: its turn in a fight, its action left, a ranged
## option with a foe in sight and reach without Disadvantage, and no foe next to it.
func _smoke_wants_shot() -> bool:
	var id := _acting_id()
	if GameState.mode != "combat" or GameState.current_actor() != id or not GameState.players.has(id):
		return false
	var h: Dictionary = GameState.players[id]
	if int(h["hp"]) <= 0 or not h["has_action"] or GameState.foe_within_5ft(h["pos"]) != "":
		return false
	for mid in GameState.ranged_targets(h):
		if int(GameState.ranged_check(h, mid)["mode"]) == 0:
			return true
	return false


## The bots press E (search) once per hero and room past the entrance, out of a fight;
## the host's bot also presses it on the stairs once SMOKE_DESCEND_AFTER rooms are open.
const SMOKE_DESCEND_AFTER := 5
var _bot_searched := {}   # "level:room:hero" -> true: searched (a client can't see the host's list)


func _smoke_wants_door_key() -> bool:
	var id := _acting_id()
	if GameState.mode != "explore" or not GameState.players.has(id) or int(GameState.players[id]["hp"]) <= 0:
		return false
	if _smoke_on_stairs():
		return Net.is_authority() and GameState.dungeon.rooms.size() > SMOKE_DESCEND_AFTER
	var rid := GameState.dungeon.room_at(GameState.players[id]["pos"])
	var key := "%d:%d:%s" % [GameState.dungeon_level, rid, id]
	if rid <= 0 or _bot_searched.has(key):
		return false
	_bot_searched[key] = true
	return true


func _smoke_heads_down() -> bool:
	return Net.is_authority() and GameState.dungeon.stairs != DungeonGenerator.NO_STAIRS and GameState.dungeon.rooms.size() > SMOKE_DESCEND_AFTER


func _smoke_on_stairs() -> bool:
	var id := _acting_id()
	return GameState.players.has(id) and GameState.dungeon.stairs != DungeonGenerator.NO_STAIRS and GameState.players[id]["pos"] == GameState.dungeon.stairs


## A hurt Fighter on its turn, below half HP, with a Second Wind and a bonus action left.
func _smoke_wants_second_wind() -> bool:
	var id := _acting_id()
	if GameState.mode != "combat" or GameState.current_actor() != id or not GameState.players.has(id):
		return false
	var h: Dictionary = GameState.players[id]
	return int(h["hp"]) > 0 and int(h["hp"]) * 2 < int(h["max_hp"]) and int(h.get("second_wind", 0)) > 0 and h.get("has_bonus_action", true)


## First step of a shortest path to a goal (a foe to hit in combat, else an unexplored
## door), or ZERO for "end turn".
func _smoke_next_step(stairs_ok: bool = true) -> Vector2i:
	var id := _acting_id()
	if not GameState.players.has(id):
		return Vector2i.ZERO
	var hero: Dictionary = GameState.players[id]
	var start: Vector2i = hero["pos"]
	var combat := GameState.mode == "combat"
	if combat:
		for d in DungeonGenerator.DIRS:
			if hero["has_action"] and not GameState.monster_at(start + d).is_empty():
				return d
		if int(hero["moves_left"]) <= 0:
			return Vector2i.ZERO
		for d in DungeonGenerator.DIRS:
			if not GameState.monster_at(start + d).is_empty():
				return Vector2i.ZERO   # stepping away would provoke an opportunity attack: end the turn
	var first := {start: Vector2i.ZERO}
	var queue: Array = [start]
	while not queue.is_empty():
		var p: Vector2i = queue.pop_front()
		var goal := false
		if combat:
			for d in DungeonGenerator.DIRS:
				if not GameState.monster_at(p + d).is_empty():
					goal = true
		elif stairs_ok and _smoke_heads_down():
			goal = p == GameState.dungeon.stairs   # the host's bot heads for the stairs
		else:
			goal = DungeonGenerator.is_closed_door(GameState.dungeon.get_tile(p))
		if goal and p != start:
			return first[p]
		if DungeonGenerator.is_closed_door(GameState.dungeon.get_tile(p)):
			continue
		for d in DungeonGenerator.DIRS:
			var q: Vector2i = p + d
			if first.has(q) or not GameState.dungeon.is_walkable(q):
				continue
			if not GameState.player_at(q).is_empty() or not GameState.monster_at(q).is_empty():
				continue
			first[q] = d if p == start else first[p]
			queue.append(q)
	# no way to the stairs: the doors, then
	return _smoke_next_step(false) if stairs_ok and not combat and _smoke_heads_down() else Vector2i.ZERO
