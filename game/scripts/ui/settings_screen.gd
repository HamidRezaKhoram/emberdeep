class_name SettingsScreen
extends UiScreen
## Settings, opened from the title screen or the in-game menu. Every change goes
## straight into the ConfigFile it was given (settings.cfg, see core/settings.gd) and
## takes effect at once (volumes, UI scale, move repeat); main.gd saves the file when
## the screen closes. Sections: Game master (provider, Claude model and effort, local
## URL and model, where your key comes from, what leaves this computer), Sound,
## Display & hints (UI scale, reduce motion, Show FPS, colours, hints), Controls (move repeat, click to move,
## button pictures, and "Change controls", the rebinding screen: rebind_screen.gd), Network.
## A saved API key is never shown.

signal changed(section: String, key: String)
signal closed

## The game masters, in menu order. `short` is the one-line privacy note on the title
## screen; `privacy` the full one here. Keep README "Choosing a game master" in step.
const PROVIDERS := [
	{"id": "offline", "label": "Offline storyteller (no AI)",
		"short": "Nothing leaves this computer.",
		"privacy": "Offline storyteller: lines written into the game itself. Nothing leaves this computer, no model or key is needed, and it works without the internet."},
	{"id": "local", "label": "Local LLM (Ollama / llama.cpp / LM Studio)",
		"short": "The story goes only to the model at the URL you set (this computer, unless you change it).",
		"privacy": "Local LLM: each turn of the game master sends the game's state (the party, the rooms you have seen, recent events) and what players type to the URL below. If that is this computer (localhost or 127.0.0.1), nothing leaves it. If it is another machine, that machine sees what the game master sees."},
	{"id": "claude", "label": "Claude API (needs ANTHROPIC_API_KEY)",
		"short": "The story is sent to Anthropic's API under your own key.",
		"privacy": "Claude API: each turn of the game master sends the game's state (the party, the rooms you have seen, recent events) and what players type to Anthropic's API, under your key and your account's terms. Nothing else on this computer is sent. Only the host's choice counts: friends who join send nothing anywhere."},
]
## Offered in the model list; another model typed into settings.cfg is kept and shown too.
const CLAUDE_MODELS := ["claude-opus-5-6", "claude-opus-5-5", "claude-sonnet-5-6", "claude-haiku-5-5", "claude-fable-5-2"]
const EFFORTS := ["low", "medium", "high", "xhigh", "max"]
const VOLUMES := [["master", "Master"], ["music", "Music"], ["sfx", "Sound effects"], ["ambience", "Ambience"], ["ui", "Menu sounds"]]

var cfg: ConfigFile
var _bg_dim: ColorRect
var _bg_art: TextureRect
var panel: PanelContainer
var scroll: ScrollContainer
var provider_option: OptionButton
var privacy_label: RichTextLabel
var model_option: OptionButton
var effort_option: OptionButton
var key_label: Label
var forget_key_button: Button
var local_url_edit: LineEdit
var local_model_edit: LineEdit
var local_note: Label
var volume_sliders := {}   # key -> HSlider
var scale_slider: HSlider
var hints_check: CheckBox
var reduce_motion_check: CheckBox
var font_option: OptionButton   # Settings > Display > UI font ([ui] font; UiTheme.UI_FONTS)
var show_fps_check: CheckBox
var hints_reset_button: Button
var repeat_delay_slider: HSlider
var repeat_interval_slider: HSlider
var click_to_move_check: CheckBox
var colours_option: OptionButton
var colour_swatches: HBoxContainer
var glyphs_option: OptionButton
var rebind_button: Button
var rebind: RebindScreen
var fight := FightSettings.new()   # follow turns, enemy turn speed, risky-move question (T3)
var port_spin: SpinBox
var back_button: Button
var _loading := false
var _scale_timer: Timer


static func provider_index(id: String) -> int:
	for i in PROVIDERS.size():
		if PROVIDERS[i]["id"] == id:
			return i
	return -1


## True for a URL on this computer (what the privacy note promises stays here).
static func is_local_url(url: String) -> bool:
	var rest := url.strip_edges()
	if "://" in rest:
		rest = rest.get_slice("://", 1)
	rest = rest.get_slice("/", 0)
	if "@" in rest:
		rest = rest.get_slice("@", 1)
	var host := rest
	if rest.begins_with("["):
		host = rest.substr(1, rest.find("]") - 1)
	elif rest.count(":") == 1:
		host = rest.get_slice(":", 0)
	host = host.to_lower()
	return host in ["localhost", "127.0.0.1", "::1"] or host.begins_with("127.")


func _init(config: ConfigFile) -> void:
	super()
	cfg = config
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bg_art = TextureRect.new()
	_bg_art.texture = UiTheme.vignette()
	_bg_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_art.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(_bg_art)
	_bg_dim = ColorRect.new()
	_bg_dim.color = UiTheme.DIM
	_bg_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_bg_dim)
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	var outer := VBoxContainer.new()
	panel.add_child(outer)
	var header := HBoxContainer.new()
	outer.add_child(header)
	label(header, "Settings", "Heading")
	var hint := note(header, "Changes take effect at once and are saved when you leave this screen.")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	_build_gm(content)
	_build_sound(content)
	_build_display(content)
	_build_controls(content)
	_build_network(content)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	outer.add_child(footer)
	back_button = button(footer, "Back", close, "Primary")
	sized(back_button, Vector2(160, 40))
	_scale_timer = Timer.new()
	_scale_timer.one_shot = true
	_scale_timer.wait_time = 0.25
	_scale_timer.timeout.connect(func(): changed.emit("ui", "scale"))
	add_child(_scale_timer)
	rebind = RebindScreen.new(cfg)
	add_child(rebind)
	rebind.changed.connect(func(): changed.emit("input", ""))
	rebind.closed.connect(_on_rebind_closed)
	resized.connect(_fit_panel)
	ui_scale_changed.connect(func(s: float):
		_fit_panel()
		rebind.set_ui_scale(s)
		_update_swatches())
	visible = false


## The panel is at most 860 px wide (at scale 1), centred, with a margin all round.
func _fit_panel() -> void:
	var margin := 24.0 * ui_scale
	var width := minf(860.0 * ui_scale, size.x - 2 * margin)
	var side := maxf(margin, (size.x - width) / 2.0)
	var top := minf(margin, size.y * 0.04)
	panel.offset_left = side
	panel.offset_right = -side
	panel.offset_top = top
	panel.offset_bottom = -top


# --- sections ---------------------------------------------------------------------

func _section(parent: Control, title: String) -> VBoxContainer:
	if parent.get_child_count() > 0:
		parent.add_child(HSeparator.new())
	label(parent, title, "Subheading")
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	return box


## `text` on the left, `control` filling the rest of the row.
func _row(parent: Control, text: String, control: Control) -> Control:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := label(row, text)
	sized(l, Vector2(210, 0))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return control


func _slider(parent: Control, text: String, lo: float, hi: float, step: float, fmt: Callable, on_change: Callable) -> HSlider:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := label(row, text)
	sized(l, Vector2(210, 0))
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sized(s, Vector2(0, 24))
	row.add_child(s)
	var v := label(row, "")
	sized(v, Vector2(64, 0))
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(x: float):
		v.text = fmt.call(x)
		if not _loading:
			on_change.call(x))
	return s


func _build_gm(content: Control) -> void:
	var box := _section(content, "Game master")
	provider_option = _row(box, "Who tells the story", OptionButton.new())
	for p in PROVIDERS:
		provider_option.add_item(p["label"])
	provider_option.item_selected.connect(func(i: int):
		_put("gm", "provider", PROVIDERS[i]["id"])
		_update_privacy())
	privacy_label = RichTextLabel.new()
	privacy_label.bbcode_enabled = true
	privacy_label.fit_content = true
	privacy_label.scroll_active = false
	privacy_label.focus_mode = Control.FOCUS_NONE
	privacy_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(privacy_label)

	label(box, "Claude", "Note")
	model_option = _row(box, "Model", OptionButton.new())
	model_option.item_selected.connect(func(i: int): _put("gm", "claude_model", str(model_option.get_item_metadata(i))))
	effort_option = _row(box, "Effort", OptionButton.new())
	for e in EFFORTS:
		effort_option.add_item(e)
	effort_option.item_selected.connect(func(i: int): _put("gm", "claude_effort", EFFORTS[i]))
	note(box, "Haiku answers fastest and costs least; Opus and Fable tell richer stories and cost more. Low effort keeps narration snappy. Your Anthropic account is billed.")
	key_label = note(box, "", "Label")
	var key_row := HBoxContainer.new()
	box.add_child(key_row)
	forget_key_button = button(key_row, "Forget the key saved in settings.cfg", func():
		_put("gm", "claude_api_key", "")
		_update_key(), "Small")

	label(box, "Local model", "Note")
	local_url_edit = _row(box, "Chat completions URL", LineEdit.new())
	local_url_edit.placeholder_text = "http://127.0.0.1:11434/v1/chat/completions"
	local_url_edit.text_changed.connect(func(t: String):
		_put("gm", "local_url", t.strip_edges())
		_update_privacy())
	local_model_edit = _row(box, "Model name", LineEdit.new())
	local_model_edit.placeholder_text = "llama3.1:8b"
	local_model_edit.text_changed.connect(func(t: String): _put("gm", "local_model", t.strip_edges()))
	local_note = note(box, "")


func _build_sound(content: Control) -> void:
	var box := _section(content, "Sound")
	for pair in VOLUMES:
		var key: String = pair[0]
		volume_sliders[key] = _slider(box, pair[1], 0.0, 1.0, 0.05, func(x): return "%d%%" % roundi(x * 100),
			func(x): _put("audio", key, snappedf(x, 0.01)))


func _build_display(content: Control) -> void:
	var box := _section(content, "Display and hints")
	scale_slider = _slider(box, "Text and HUD size", 0.75, 2.0, 0.05, func(x): return "%.2fx" % x, func(x):
		cfg.set_value("ui", "scale", snappedf(x, 0.01))
		_scale_timer.start())   # applied when the slider rests, so it doesn't resize under the pointer
	note(box, "1.25 to 1.5 suits a Steam Deck or a TV across the room.")
	reduce_motion_check = CheckBox.new()
	reduce_motion_check.text = "Reduce motion"
	reduce_motion_check.toggled.connect(func(on: bool): _put("ui", "reduce_motion", on))
	box.add_child(reduce_motion_check)
	note(box, "No screen shake, nudges or torch flicker; dice land at once; the story appears whole.")
	show_fps_check = CheckBox.new()
	show_fps_check.text = "Show FPS"
	show_fps_check.toggled.connect(func(on: bool): _put("ui", "show_fps", on))
	box.add_child(show_fps_check)
	note(box, "Frames a second, the time a frame takes and the memory the game uses, small in a corner of the map.")
	font_option = _row(box, "UI font", OptionButton.new())
	for f in UiTheme.UI_FONTS:
		font_option.add_item(f[1])
	font_option.item_selected.connect(func(i: int): _put("ui", "font", UiTheme.UI_FONTS[i][0]))
	note(box, "Atkinson Hyperlegible is made to be told apart letter by letter (l, I and 1 differ); Open Sans is the plainer choice. Titles and the story keep their book type.")
	colours_option = _row(box, "Colours", OptionButton.new())
	for m in Palette.MODES:
		colours_option.add_item(m[1])
	colours_option.item_selected.connect(func(i: int):
		_put("ui", "colours", Palette.MODES[i][0])
		Palette.set_mode(Palette.MODES[i][0])
		_update_swatches())
	colour_swatches = HBoxContainer.new()
	box.add_child(colour_swatches)
	note(box, "The heroes' colours and the game's warnings are picked to stay apart with colour blindness, and never stand alone: every hero carries a number, friends have round rings and foes square ones, and a shot with Disadvantage is hatched.")
	fight.add_display(self, box, _put)
	hints_check = CheckBox.new()
	hints_check.text = "Show first-run hints"
	hints_check.toggled.connect(func(on: bool):
		if not _loading:
			_put("hints", "enabled", on))
	box.add_child(hints_check)
	hints_reset_button = button(box, "Show all the hints again", func():
		Hints.new(cfg).reset()
		_load_values()
		changed.emit("hints", "reset"), "Small")
	hints_reset_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


func _build_controls(content: Control) -> void:
	var box := _section(content, "Controls")
	repeat_delay_slider = _slider(box, "Held move: first repeat", 0.1, 0.5, 0.01, func(x): return "%.2f s" % x,
		func(x): _put("controls", "move_repeat_delay", snappedf(x, 0.01)))
	repeat_interval_slider = _slider(box, "Held move: then every", 0.05, 0.3, 0.01, func(x): return "%.2f s" % x,
		func(x): _put("controls", "move_repeat_interval", snappedf(x, 0.01)))
	click_to_move_check = CheckBox.new()
	click_to_move_check.text = "Click to move"
	click_to_move_check.toggled.connect(func(on: bool): _put("controls", "click_to_move", on))
	box.add_child(click_to_move_check)
	note(box, "Mouse: click a square to walk there along the dotted path (in a fight, as far as your moves go), click a foe to attack or aim, a dying friend next to you to help them, your hero for the sheet. Right-click or Esc stops a walk; the wheel zooms. With this off, clicks on creatures still act. The view follows your hero, so there is no edge scrolling.")
	fight.add_controls(self, box, _put)
	glyphs_option = _row(box, "Button pictures", OptionButton.new())
	for o in Glyphs.OVERRIDES:
		glyphs_option.add_item(o[1])
	glyphs_option.item_selected.connect(func(i: int):
		_put("controls", "glyphs", Glyphs.OVERRIDES[i][0])
		Glyphs.apply(cfg))
	note(box, "Hints and the help line show the keyboard's keys or your pad's buttons, whichever you used last. A pad that names itself oddly (Steam Input shows most pads as Xbox) can be set here.")
	rebind_button = button(box, "Change controls…", open_rebind)
	rebind_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	note(box, "Every action, with keyboard and controller columns: press the new key or button, swap or clear one already in use, reset one or all. Saved in the [input] section of settings.cfg (docs/INPUT.md), in %s" % ProjectSettings.globalize_path("user://"))
	var open := button(box, "Open the settings folder", func(): OS.shell_open(ProjectSettings.globalize_path("user://")), "Small")
	open.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


## The rebinding screen, over this one (whose panel hides, so focus can't wander behind).
func open_rebind() -> void:
	panel.visible = false
	rebind.open()


func _on_rebind_closed() -> void:
	panel.visible = true
	rebind_button.grab_focus.call_deferred()


## Six swatches with the heroes' numbers, in the chosen colours.
func _update_swatches() -> void:
	if colour_swatches == null:
		return
	for c in colour_swatches.get_children():
		colour_swatches.remove_child(c)
		c.queue_free()
	var pad := Control.new()
	pad.custom_minimum_size.x = 210 * ui_scale
	colour_swatches.add_child(pad)
	for i in Palette.heroes().size():
		var badge := Label.new()
		badge.text = Palette.hero_badge(i)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.custom_minimum_size = Vector2(28, 24) * ui_scale
		badge.add_theme_stylebox_override("normal", UiTheme.box(Palette.hero(i), Color(0, 0, 0, 0.6), 1, roundi(4 * ui_scale), 0))
		badge.add_theme_color_override("font_color", Palette.ink_on(Palette.hero(i)))
		colour_swatches.add_child(badge)


func _build_network(content: Control) -> void:
	var box := _section(content, "Network")
	port_spin = _row(box, "Port (UDP)", SpinBox.new())
	port_spin.min_value = 1024
	port_spin.max_value = 65535
	port_spin.value_changed.connect(func(v: float):
		if not _loading:
			_put("net", "port", int(v)))
	note(box, "The host opens this port in their firewall. Friends who join by address type host:port when it isn't %d." % Net.GAME_PORT)


# --- values -----------------------------------------------------------------------

func _put(section: String, key: String, value: Variant) -> void:
	if _loading:
		return
	cfg.set_value(section, key, value)
	changed.emit(section, key)


## Opens the screen over the title (`over_game` false: it brings its own background)
## or over the game (the map shows dimly through).
func open(over_game: bool) -> void:
	_bg_art.visible = not over_game
	panel.visible = true
	rebind.visible = false
	_load_values()
	visible = true
	_fit_panel()
	focus_first([provider_option])
	_scroll_to_top.call_deferred()


func _scroll_to_top() -> void:
	await get_tree().process_frame
	scroll.scroll_vertical = 0


func close() -> void:
	if not visible:
		return
	if rebind.visible:
		rebind.close()
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and not rebind.visible and UiScreen.is_back(event):
		close()
		get_viewport().set_input_as_handled()


func _load_values() -> void:
	_loading = true
	provider_option.select(maxi(0, provider_index(str(cfg.get_value("gm", "provider")))))
	model_option.clear()
	var current := str(cfg.get_value("gm", "claude_model"))
	var models: Array = CLAUDE_MODELS.duplicate()
	if not models.has(current):
		models.append(current)
	for m in models:
		model_option.add_item(m)
		model_option.set_item_metadata(model_option.item_count - 1, m)
		if m == current:
			model_option.select(model_option.item_count - 1)
	effort_option.select(maxi(0, EFFORTS.find(str(cfg.get_value("gm", "claude_effort")))))
	local_url_edit.text = str(cfg.get_value("gm", "local_url"))
	local_model_edit.text = str(cfg.get_value("gm", "local_model"))
	for key in volume_sliders:
		volume_sliders[key].value = float(cfg.get_value("audio", key, 1.0))
	scale_slider.value = Settings.ui_scale(cfg)
	hints_check.button_pressed = Hints.new(cfg).enabled()
	reduce_motion_check.button_pressed = Settings.reduce_motion(cfg)
	show_fps_check.button_pressed = Settings.show_fps(cfg)
	repeat_delay_slider.value = float(cfg.get_value("controls", "move_repeat_delay"))
	repeat_interval_slider.value = float(cfg.get_value("controls", "move_repeat_interval"))
	click_to_move_check.button_pressed = bool(cfg.get_value("controls", "click_to_move", true))
	colours_option.select(Palette.mode_index(str(cfg.get_value("ui", "colours", "default"))))
	font_option.select(maxi(0, UiTheme.font_index(str(cfg.get_value("ui", "font", "atkinson")))))
	glyphs_option.select(Glyphs.overrides_index(str(cfg.get_value("controls", "glyphs", "auto"))))
	fight.load_values(cfg)
	port_spin.value = Settings.net_port(cfg)
	_loading = false
	_update_privacy()
	_update_key()
	_update_swatches()


func _update_privacy() -> void:
	# the chosen game master in full; the others in a line each, so all three are compared
	var lines: Array[String] = ["[color=#b3a68c]What leaves this computer:[/color]"]
	var chosen := provider_option.selected
	for i in PROVIDERS.size():
		var p: Dictionary = PROVIDERS[i]
		if i == chosen:
			lines.append("[color=#f0c070]»[/color] [color=#efe3c8]%s[/color]" % str(p["privacy"]).replace("[", "[lb]"))
		else:
			lines.append("[color=#8f846f]   %s: %s[/color]" % [str(p["label"]).get_slice(" (", 0), str(p["short"]).replace("[", "[lb]")])
	privacy_label.text = "\n".join(lines)
	var url := str(cfg.get_value("gm", "local_url"))
	if is_local_url(url):
		local_note.text = "This URL is on this computer: nothing leaves it. Ollama, llama.cpp's llama-server and LM Studio all work."
	else:
		local_note.text = "This URL is another machine: everything the game master sees goes there."


func _update_key() -> void:
	var stored := str(cfg.get_value("gm", "claude_api_key", ""))
	forget_key_button.visible = stored != ""
	if not OS.get_environment("ANTHROPIC_API_KEY").is_empty():
		key_label.text = "API key: found in the ANTHROPIC_API_KEY environment variable."
	elif stored != "":
		key_label.text = "API key: a key is saved in settings.cfg as plain text (not shown here). The ANTHROPIC_API_KEY environment variable is safer."
	else:
		key_label.text = "API key: none found. Set ANTHROPIC_API_KEY before starting Emberdeep; without it the offline storyteller takes over."
