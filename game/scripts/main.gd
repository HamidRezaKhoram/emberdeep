extends Node
## Entry scene. Builds the menu and the in-game HUD in code so the skeleton's .tscn
## files stay trivial; move these into real scenes as the UI grows.

const MapViewScript := preload("res://scripts/world/map_view.gd")
const PROVIDERS := ["offline", "local", "claude"]

var cfg: ConfigFile
var gm: GameMaster
var map_view: Node2D
var in_game := false
var controlled_id := ""
var repeater: MoveRepeater
var audio: AudioDirector
var debug: DebugTools   # debug builds only
var ui_scale := 1.0
var save_choices := true   # off for command-line sessions, so test runs don't overwrite settings
var port_override := 0     # `--port=N` (command line) instead of [net] port
var host_addresses: Array = []   # while hosting: what friends can type (read once, when hosting starts)

# menu widgets
var menu: Control
var name_edit: LineEdit
var class_option: OptionButton
var species_option: OptionButton
var background_option: OptionButton
var build_label: Label
var heroes_spin: SpinBox
var seed_edit: LineEdit
var provider_option: OptionButton
var world_option: OptionButton    # "random", "" (classic) or a setting id, as item metadata
var ip_edit: LineEdit
var lan_list: ItemList
var menu_status: Label
var continue_button: Button

# HUD widgets
var hud: Control
var status_label: Label
var log_label: RichTextLabel
var input_line: LineEdit
var help_label: Label

const HUD_WIDTH := 420


func _ready() -> void:
	cfg = Settings.load_config()
	InputBindings.apply(cfg)
	repeater = MoveRepeater.new(float(cfg.get_value("controls", "move_repeat_delay")), float(cfg.get_value("controls", "move_repeat_interval")))
	ui_scale = Settings.ui_scale(cfg)
	map_view = MapViewScript.new()
	map_view.visible = false
	add_child(map_view)
	audio = AudioDirector.new()
	add_child(audio)
	audio.apply_volumes(cfg)
	map_view.presenter.played.connect(audio.on_played)
	GameState.log_added.connect(audio.on_log)
	var ui := CanvasLayer.new()
	add_child(ui)
	_build_menu(ui)
	_build_hud(ui)
	_apply_ui_scale()
	GameState.log_added.connect(_on_log)
	GameState.changed.connect(_on_state_changed)
	Net.status.connect(func(t): menu_status.text = t)
	Net.lan_game_found.connect(_on_lan_found)
	Net.joined.connect(_show_game)
	Net.disconnected.connect(_return_to_menu)
	Net.start_discovery()
	if OS.is_debug_build():
		debug = DebugTools.new()
		debug.map_view = map_view
		debug.acting_id = _acting_id
		debug.reload_assets = func():
			map_view.reload_art()
			audio.reload_sounds()
		add_child(debug)
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--fake-version=") and OS.is_debug_build():
			Net.version_override = a.trim_prefix("--fake-version=")
	_apply_choice_args(args)
	if "--play" in args:
		_quick_play.call_deferred(args)
	if "--smoke" in args:
		_run_smoke.call_deferred()
	_quick_net.call_deferred(args)
	for a in args:
		if a.begins_with("--replay="):
			_run_replay.call_deferred(a.trim_prefix("--replay="), "--watch" in args)


# --- menu ------------------------------------------------------------------------

func _build_menu(ui: CanvasLayer) -> void:
	menu = CenterContainer.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(menu)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(460 * ui_scale, 0)
	box.add_theme_constant_override("separation", 8)
	menu.add_child(box)

	var title := Label.new()
	title.text = "EMBERDEEP"
	title.add_theme_font_size_override("font_size", roundi(40 * ui_scale))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	name_edit = _labeled(box, "Your name", LineEdit.new())
	name_edit.text = str(cfg.get_value("player", "name"))
	_build_hero_picker(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	heroes_spin = _labeled(_column(row), "Heroes on this screen", SpinBox.new())
	heroes_spin.tooltip_text = "Hot-seat: more heroes played on this computer (also when hosting)."
	heroes_spin.min_value = 1
	heroes_spin.max_value = 4
	heroes_spin.value = 1
	seed_edit = _labeled(_column(row), "World seed (blank = random)", LineEdit.new())
	provider_option = _labeled(box, "Game master", OptionButton.new())
	provider_option.add_item("Offline storyteller (no AI)")
	provider_option.add_item("Local LLM (Ollama / llama.cpp / LM Studio)")
	provider_option.add_item("Claude API (needs ANTHROPIC_API_KEY)")
	provider_option.select(maxi(0, PROVIDERS.find(str(cfg.get_value("gm", "provider")))))
	world_option = _labeled(box, "World", _world_picker(str(cfg.get_value("world", "setting", "random"))))

	continue_button = Button.new()
	continue_button.text = "Continue (quick save)"
	continue_button.pressed.connect(_continue)
	continue_button.visible = SaveGame.exists(SaveGame.QUICK)
	box.add_child(continue_button)
	_button(box, "Play on this computer", _start_local)
	_button(box, "Host a game for friends (LAN or direct IP)", _host_lan)
	box.add_child(HSeparator.new())
	var join_row := HBoxContainer.new()
	box.add_child(join_row)
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "Join by address: 192.168.1.20, host:port, [IPv6]:port"
	ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_edit.text_submitted.connect(func(t): _join(t.strip_edges()))
	join_row.add_child(ip_edit)
	_button(join_row, "Join", func(): _join(ip_edit.text.strip_edges()))
	var found := Label.new()
	found.text = "Games on your network (double-click to join):"
	box.add_child(found)
	lan_list = ItemList.new()
	lan_list.custom_minimum_size = Vector2(0, 72)
	lan_list.item_activated.connect(func(i): _join(str(lan_list.get_item_metadata(i))))
	box.add_child(lan_list)
	menu_status = Label.new()
	menu_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(menu_status)


## Class, species and background (SRD 5.2.1, level 1), remembered in settings
## ([player] class, species, background). Picking a class also picks its suggested
## species and background; change them after. The line below shows the hero you get.
func _build_hero_picker(box: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	class_option = _picker(row, "Class", GameData.classes)
	species_option = _picker(row, "Species", GameData.species)
	background_option = _picker(row, "Background", GameData.backgrounds)
	build_label = Label.new()
	build_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	build_label.add_theme_color_override("font_color", Color("c9bfa8"))
	build_label.add_theme_font_size_override("font_size", roundi(13 * ui_scale))
	box.add_child(build_label)
	_select_choice(Character.choice({"class": cfg.get_value("player", "class", ""),
		"species": cfg.get_value("player", "species", ""), "background": cfg.get_value("player", "background", "")}))
	class_option.item_selected.connect(func(_i): _select_choice(Character.suggested(_my_choice()["class"])))
	species_option.item_selected.connect(func(_i): _update_build_label())
	background_option.item_selected.connect(func(_i): _update_build_label())


## The setting ("world") the host's delve uses: Random (picked from the seed), the
## classic dungeon, or one of game/data/settings/. Remembered as [world] setting.
func _world_picker(selected: String) -> OptionButton:
	var option := OptionButton.new()
	option.add_item("Random (picked from the seed)")
	option.set_item_metadata(0, "random")
	option.add_item("Classic dungeon")
	option.set_item_metadata(1, "")
	var ids: Array = GameData.settings.keys()
	ids.sort()
	for id in ids:
		var w: WorldSetting = GameData.settings[id]
		option.add_item("%s (%s)" % [w.name, ", ".join(w.tone.slice(0, 3))])
		option.set_item_metadata(option.item_count - 1, id)
	for i in option.item_count:
		if str(option.get_item_metadata(i)) == selected:
			option.select(i)
	var show_blurb := func(i: int) -> void:
		var w := GameData.setting(str(option.get_item_metadata(i)))
		option.tooltip_text = w.blurb if w != null else "A random world each delve, or the plain old dungeon."
	option.item_selected.connect(show_blurb)
	show_blurb.call(option.selected)
	return option


func _select_world(want: String) -> void:
	for i in world_option.item_count:
		if str(world_option.get_item_metadata(i)) == ("" if want == "classic" else want):
			world_option.select(i)


func _world_choice() -> String:
	return str(world_option.get_item_metadata(world_option.selected)) if world_option.selected >= 0 else "random"


func _column(row: HBoxContainer) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	return col


func _picker(row: HBoxContainer, text: String, entries: Dictionary) -> OptionButton:
	var option: OptionButton = _labeled(_column(row), text, OptionButton.new())
	for id in entries:
		option.add_item(entries[id].name)
		option.set_item_metadata(option.item_count - 1, id)
	return option


func _select_choice(choice: Dictionary) -> void:
	for pair in [[class_option, "class"], [species_option, "species"], [background_option, "background"]]:
		var option: OptionButton = pair[0]
		for i in option.item_count:
			if str(option.get_item_metadata(i)) == str(choice[pair[1]]):
				option.select(i)
	_update_build_label()


## The hero this player picked in the menu: {class, species, background}.
func _my_choice() -> Dictionary:
	return Character.choice({
		"class": class_option.get_item_metadata(class_option.selected),
		"species": species_option.get_item_metadata(species_option.selected),
		"background": background_option.get_item_metadata(background_option.selected),
	})


func _update_build_label() -> void:
	build_label.text = Character.describe(_my_choice())


## `--class=X --species=Y --background=Z` on the command line pick the menu's hero;
## `--world=ID|random|classic` picks the world.
func _apply_choice_args(args: PackedStringArray) -> void:
	var raw := {}
	for a in args:
		if a.begins_with("--world="):
			_select_world(a.trim_prefix("--world="))
		for key in ["class", "species", "background"]:
			if a.begins_with("--%s=" % key):
				raw[key] = a.trim_prefix("--%s=" % key)
	if raw.is_empty():
		return
	var ch := Character.choice(raw.merged({"class": _my_choice()["class"]}))
	_select_choice(ch)


func _labeled(parent: Control, text: String, control: Control) -> Control:
	var l := Label.new()
	l.text = text
	parent.add_child(l)
	parent.add_child(control)
	return control


func _button(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)


func _save_menu_choices() -> void:
	if not save_choices:
		return
	cfg.set_value("player", "name", name_edit.text.strip_edges())
	var ch := _my_choice()
	for key in ch:
		cfg.set_value("player", key, ch[key])
	cfg.set_value("gm", "provider", PROVIDERS[provider_option.selected])
	cfg.set_value("world", "setting", _world_choice())
	Settings.save_config(cfg)


func _start_local() -> void:
	_save_menu_choices()
	_start_gm()
	var names := _local_hero_names()
	GameState.new_game(seed_edit.text.to_int(), names, 1, Character.party_choices(_my_choice(), names.size()), _world_choice())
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
	GameState.new_game(seed_edit.text.to_int(), names, 1, Character.party_choices(_my_choice(), names.size()), _world_choice())
	_show_game()


## Host, after a party wipe: a new delve with everyone still here. Our heroes come
## back, and each connected friend gets a fresh hero with the same name.
func _restart_online() -> void:
	_start_gm()
	GameState.new_game_with_party(seed_edit.text.to_int(), GameState.party_for_restart(Net.accepted_peers()), _world_choice())


func _join(address: String) -> void:
	if address.is_empty():
		return
	_save_menu_choices()
	Net.join(address, name_edit.text, _net_port(), _my_choice())


func _on_lan_found(info: Dictionary) -> void:
	var address := str(info["address"])
	var text := "%s's game (%d/%d heroes) - %s" % [info.get("name", "?"), int(info.get("players", 0)), int(info.get("max", 0)), address]
	for i in lan_list.item_count:
		if str(lan_list.get_item_metadata(i)) == address:
			lan_list.set_item_text(i, text)
			return
	var idx := lan_list.add_item(text)
	lan_list.set_item_metadata(idx, address)


## The online game ended under us (host quit, refused us, unreachable): back to the
## menu, saying why.
func _return_to_menu(reason: String) -> void:
	in_game = false
	repeater = MoveRepeater.new(float(cfg.get_value("controls", "move_repeat_delay")), float(cfg.get_value("controls", "move_repeat_interval")))
	input_line.release_focus()
	hud.visible = false
	map_view.visible = false
	menu.visible = true
	log_label.clear()
	lan_list.clear()   # stale entries; live hosts re-announce within a second
	controlled_id = ""
	continue_button.visible = SaveGame.exists(SaveGame.QUICK)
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
	hud = PanelContainer.new()
	hud.anchor_left = 1.0
	hud.anchor_right = 1.0
	hud.anchor_bottom = 1.0
	hud.offset_left = -HUD_WIDTH
	hud.visible = false
	ui.add_child(hud)
	var box := VBoxContainer.new()
	hud.add_child(box)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status_label)
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(log_label)
	input_line = LineEdit.new()
	input_line.placeholder_text = "Enter: tell the GM what you do or say"
	input_line.text_submitted.connect(_on_say)
	box.add_child(input_line)
	help_label = Label.new()
	help_label.text = InputBindings.help_text()
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(help_label)


## One theme for every menu and HUD control: text size and panel width follow the
## player's ui scale. The map is not scaled (it has its own camera).
func _apply_ui_scale() -> void:
	var theme := Theme.new()
	theme.default_font_size = roundi(16 * ui_scale)
	menu.theme = theme
	hud.theme = theme
	help_label.add_theme_font_size_override("font_size", roundi(12 * ui_scale))
	var width := roundi(HUD_WIDTH * ui_scale)
	hud.offset_left = -width
	map_view.hud_width = width


func _show_game() -> void:
	in_game = true
	menu.visible = false
	hud.visible = true
	map_view.visible = true
	controlled_id = ""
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


func _unhandled_input(event: InputEvent) -> void:
	if not in_game:
		return
	if input_line.has_focus():
		if event.is_action_pressed("cancel"):
			input_line.release_focus()
			get_viewport().set_input_as_handled()
		return
	for action in InputBindings.MOVES:
		if event.is_action_released(action):
			repeater.release(InputBindings.MOVES[action])
		elif event.is_action_pressed(action):
			# moves fire on the press itself (no waiting for the next frame); holding
			# repeats on the game's clock in _process
			_send_move(repeater.press(InputBindings.MOVES[action]))
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("end_turn"):
		Net.send_intent({"type": "end_turn", "actor": _acting_id()})
	elif event.is_action_pressed("switch_hero"):
		_cycle_hero()
	elif event.is_action_pressed("use_item"):
		_use_potion()
	elif event.is_action_pressed("talk"):
		input_line.grab_focus.call_deferred()   # deferred: the same key must not also submit the box
	elif event.is_action_pressed("restart") and GameState.game_over and Net.is_authority():
		if Net.is_online():
			_restart_online()
		else:
			_start_local()
	elif event.is_action_pressed("quick_save") and Net.is_authority():
		var err := SaveGame.write(SaveGame.QUICK, {"gm_history": gm.history if gm else [], "gm_story": gm.story if gm else []})
		GameState.add_log("system", "Saved." if err.is_empty() else "Could not save: " + err)
	elif event.is_action_pressed("quick_load") and not Net.is_online():
		_load_quicksave()
	elif event.is_action_pressed("save_replay") and Net.is_authority():
		var path := Replay.save()
		GameState.add_log("system", "Replay saved to %s" % ProjectSettings.globalize_path(path) if path != "" else "Nothing to save as a replay.")
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not in_game or input_line.has_focus():
		return
	var held := repeater.held()
	if held == Vector2i.ZERO:
		return
	var action := ""
	for a in InputBindings.MOVES:
		if InputBindings.MOVES[a] == held:
			action = a
	_send_move(repeater.tick(delta, Input.is_action_pressed(action)))


func _send_move(dir: Vector2i) -> void:
	if dir != Vector2i.ZERO:
		Net.send_intent({"type": "move", "dir": dir, "actor": _acting_id()})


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
	if not text.strip_edges().is_empty():
		Net.send_intent({"type": "say", "text": text, "actor": _acting_id()})


func _on_state_changed() -> void:
	if not in_game:
		return
	map_view.focus_id = _acting_id()
	audio.focus_id = map_view.focus_id
	map_view.refresh()
	var lines: Array = []
	for id in GameState.player_order:
		var h: Dictionary = GameState.players[id]
		var marker := ">" if id == _acting_id() else " "
		var cond := GameState.hero_condition(h)
		lines.append("%s %s (%s)  HP %d/%d  AC %d  Potions %d%s" % [marker, h["name"], Character.title(h), h["hp"], h["max_hp"], h["ac"], GameState.potion_count(h), "" if cond == "ok" else "  (" + cond + ")"])
	var header := "Exploring" if GameState.mode == "explore" else "COMBAT, round %d" % GameState.round_num
	var cur := GameState.current_actor()
	if GameState.players.has(cur):
		var h: Dictionary = GameState.players[cur]
		header += ": %s's turn (%d moves%s)" % [h["name"], h["moves_left"], ", attack ready" if h["has_action"] else ""]
	if GameState.game_over:
		header = "The party has fallen. " + ("Press R to start a new delve." if Net.is_authority() else "The host can start a new delve.")
	if Net.is_hosting():
		header = _hosting_line() + "\n" + header
	status_label.text = header + "\n" + "\n".join(lines)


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
	var text := str(entry["text"]).replace("[", "[lb]")
	match str(entry["kind"]):
		"gm": log_label.append_text("[color=#f0d9a0][i]%s[/i][/color]\n\n" % text)
		"player": log_label.append_text("[color=#8fd3ff]%s[/color]\n" % text)
		"roll": log_label.append_text("[color=#9be07a]%s[/color]\n" % text)
		"combat": log_label.append_text("[color=#ff9f8a]%s[/color]\n" % text)
		_: log_label.append_text("[color=#a9a3b3]%s[/color]\n" % text)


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
## `--record=PATH`, `--drop-on-turn[=crash]`, `--hold-combat-for=N`, `--spam`.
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
	if not host and join.is_empty():
		return
	save_choices = false
	provider_option.select(0)
	GameState.changed.connect(func(): _bot_last_change = Time.get_ticks_msec())
	GameState.game_event.connect(_bot_count_delves)
	if bot >= 0:
		Net.disconnected.connect(_bot_back_in_menu)
	if host:
		_host_lan()
		if not Net.is_hosting():
			print("NETBOT error=could not host: %s" % menu_status.text)
			get_tree().quit(1)
			return
		if bot >= 0:
			GameState.game_event.connect(func(ev: Dictionary):
				if ev["type"] == "spawned":
					_bot_print_peer.call_deferred("joined", str(ev.get("actor", "")), 0))
			multiplayer.peer_disconnected.connect(func(id: int): _bot_print_peer.call_deferred("left", "", id))
	else:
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
	if host and wait_friends > 0:
		var until := Time.get_ticks_msec() + 30000
		while Net.accepted_peers().size() < wait_friends and Time.get_ticks_msec() < until:
			await get_tree().create_timer(0.1).timeout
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
	if host:
		await get_tree().create_timer(hold).timeout
		Net.leave()
		get_tree().quit(0)


var _bot_last_change := 0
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


func _bot_count_delves(ev: Dictionary) -> void:
	if ev["type"] == "reset":
		_bot_delves += 1


func _bot_play(steps: int) -> void:
	var keys := {Vector2i.UP: KEY_W, Vector2i.DOWN: KEY_S, Vector2i.LEFT: KEY_A, Vector2i.RIGHT: KEY_D}
	for i in steps:
		if not in_game:
			return
		if _bot_hold_for > 0 and not _bot_held and GameState.mode == "combat":
			await _bot_hold_combat()
		if _bot_drop != "" and _bot_my_turn():
			_bot_leave_now()
			return
		if _bot_spam:
			for intent in NetBot.spam_intents(Net.local_peer_id(), i):
				Net.send_intent(intent)
		var d := _smoke_next_step()
		_smoke_press(keys[d] if d != Vector2i.ZERO else KEY_SPACE)
		await get_tree().create_timer(0.03).timeout
	if _bot_drop != "":
		print("NETDROP none: no turn in a fight came up")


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
		for id in GameState.player_order:
			if int(GameState.players[id]["owner"]) == peer:
				left += 1
		print("NETPEER left peer=%d heroes_left=%d mode=%s turn=%s turn_owner=%d round=%d party=%d view=%s" % [
			peer, left, GameState.mode, cur if cur != "" else "-", turn_owner, GameState.round_num, GameState.player_order.size(), GameState.view_hash()])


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
	print("NETBOT round=%d peer=%d authority=%s in_game=%s rooms=%d mode=%s game_over=%s controls_own=%s delves=%d view=%s state=%s heroes=%s party=[%s]" % [
		round_no, Net.local_peer_id(), Net.is_authority(), in_game, GameState.dungeon.rooms.size() if GameState.dungeon else 0,
		GameState.mode, GameState.game_over, own, _bot_delves, GameState.view_hash(), state, "|".join(heroes), "|".join(party)])
	if _bot_record != "" and Net.is_authority():
		var path := Replay.save("%s-%d.replay" % [_bot_record, round_no])
		print("NETREPLAY round=%d file=%s state=%s" % [round_no, ProjectSettings.globalize_path(path) if path != "" else "-", state])
	print("NETHUD round=%d %s" % [round_no, status_label.text.get_slice("\n", 0)])
	if _bot_shot != "" and DisplayServer.get_name() != "headless":
		var path := _bot_shot.get_basename() + "-%d.png" % round_no
		get_viewport().get_texture().get_image().save_png(path)
		print("NETSHOT %s" % ProjectSettings.globalize_path(path))


func _bot_back_in_menu(reason: String) -> void:
	print("NETMENU in_game=%s menu=%s hud=%s map=%s reason=%s" % [in_game, menu.visible, hud.visible, map_view.visible, reason])
	get_tree().quit(0)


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
	seed_edit.text = "4242"
	heroes_spin.value = 2
	_select_world("random")   # whatever the settings say; --world=ID picks one
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--world="):
			_select_world(a.trim_prefix("--world="))
	_select_choice(Character.suggested(GameData.default_class))   # Fighter + a Rogue companion, whatever the settings say
	provider_option.select(0)
	_start_local()
	var keys := {Vector2i.UP: KEY_W, Vector2i.DOWN: KEY_S, Vector2i.LEFT: KEY_A, Vector2i.RIGHT: KEY_D}
	var potions_used := 0
	for i in steps:
		if GameState.game_over:
			break
		if _smoke_wants_potion():
			var drinker := _acting_id()
			var before := GameState.potion_count(GameState.players[drinker])
			_smoke_press(KEY_Q)   # drink, through the real use_item binding
			await get_tree().process_frame
			if GameState.players.has(drinker) and GameState.potion_count(GameState.players[drinker]) < before:
				potions_used += 1
			continue
		var d := _smoke_next_step()
		_smoke_press(keys[d] if d != Vector2i.ZERO else KEY_SPACE)
		await get_tree().process_frame
		await get_tree().process_frame
	print("SMOKE potions_used=%d" % potions_used)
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
	var may_act: bool = GameState.mode != "combat" or (GameState.current_actor() == id and h["has_action"])
	var needed: bool = int(h["hp"]) * 2 < int(h["max_hp"]) or not GameState.dying_ally_next_to(h["pos"]).is_empty()
	return int(h["hp"]) > 0 and needed and GameState.potion_count(h) > 0 and may_act


## First step of a shortest path to a goal (a foe to hit in combat, else an unexplored
## door), or ZERO for "end turn".
func _smoke_next_step() -> Vector2i:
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
	var first := {start: Vector2i.ZERO}
	var queue: Array = [start]
	while not queue.is_empty():
		var p: Vector2i = queue.pop_front()
		var goal := false
		if combat:
			for d in DungeonGenerator.DIRS:
				if not GameState.monster_at(p + d).is_empty():
					goal = true
		else:
			goal = GameState.dungeon.get_tile(p) == DungeonGenerator.Tile.DOOR_UNEXPLORED
		if goal and p != start:
			return first[p]
		if GameState.dungeon.get_tile(p) == DungeonGenerator.Tile.DOOR_UNEXPLORED:
			continue
		for d in DungeonGenerator.DIRS:
			var q: Vector2i = p + d
			if first.has(q) or not GameState.dungeon.is_walkable(q):
				continue
			if not GameState.player_at(q).is_empty() or not GameState.monster_at(q).is_empty():
				continue
			first[q] = d if p == start else first[p]
			queue.append(q)
	return Vector2i.ZERO
