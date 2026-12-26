class_name SettingsScreen
extends UiScreen
## Settings, opened from the title screen or the in-game menu. Every change goes
## straight into the ConfigFile it was given (settings.cfg, see core/settings.gd) and
## takes effect at once (volumes, UI scale, move repeat); main.gd saves the file when
## the screen closes. A saved API key is never shown.
##
## 0.9.0 T4 (DESIGN_NOTES 9.3 "Menus"): sections in a column on the left, one page each on the
## right; every option is one row with a one-line description under it (the long text in its
## tooltip). Moving the focus along the column (arrows, D-pad, LB/RB) shows that section;
## Right goes into its page. Sections (SECTIONS):
##   Game master    who tells the story, Claude's model and effort, a local model's URL and name
##   Privacy        what leaves this computer, the API key, the settings folder
##   Display        the view (2.5D or top-down, 0.13.0: ViewSetting), text and HUD size,
##                  UI font, Show FPS, follow turns
##   Accessibility  reduce motion, colours, first-run hints
##   Sound          five volumes
##   Controls       held moves, click to move, enemy turns, risky moves, button pictures and
##                  "Change controls", the rebinding screen (rebind_screen.gd)
##   Network        the port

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
const VOLUME_LINES := {"master": "Everything at once.", "music": "The tune of each world and each fight.",
	"sfx": "Blows, spells, doors and dice.", "ambience": "The room's own sound: drips, wind, fire.", "ui": "The clicks and slides of these screens."}
## [id, label] in the column's order.
const SECTIONS := [["gm", "Game master"], ["privacy", "Privacy"], ["display", "Display"], ["access", "Accessibility"],
	["sound", "Sound"], ["controls", "Controls"], ["network", "Network"]]
const LABEL_WIDTH := 220.0

var cfg: ConfigFile
var _bg_dim: ColorRect
var _bg_art: TextureRect
var panel: PanelContainer
var scroll: ScrollContainer
var section_buttons := {}   # section id -> Button (the column)
var pages := {}             # section id -> VBoxContainer
var section := "gm"
var nav: VBoxContainer
var open_folder_button: Button
var descriptions: Array[Label] = []   # every option's one line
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
var view := ViewSetting.new()   # Display > View: 2.5D or top-down ([ui] view; 0.13.0 T6)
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
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	outer.add_child(body)
	var nav_scroll := ScrollContainer.new()   # a short window at a big scale: the column scrolls too
	nav_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	nav_scroll.follow_focus = true
	body.add_child(nav_scroll)
	nav = VBoxContainer.new()
	nav_scroll.add_child(nav)
	var group := ButtonGroup.new()
	for pair in SECTIONS:
		var id: String = pair[0]
		var b := button(nav, pair[1], func(): show_section(id), "Large")
		b.toggle_mode = true
		b.button_group = group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sized(b, Vector2(200, 44))
		b.focus_entered.connect(func(): show_section(id, false))   # moving along the column shows the section
		section_buttons[id] = b
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	_build_gm(content)
	_build_privacy(content)
	_build_display(content)
	_build_access(content)
	_build_sound(content)
	_build_controls(content)
	_build_network(content)
	show_section("gm", false)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	outer.add_child(footer)
	back_button = button(footer, "Back", close, "LargePrimary")
	sized(back_button, Vector2(160, 44))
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


## The panel is at most 1100 px wide (at scale 1), centred, with a margin all round; on a
## narrow window at a big scale the column's buttons get narrower.
func _fit_panel() -> void:
	var margin := 24.0 * ui_scale
	var width := minf(1100.0 * ui_scale, size.x - 2 * margin)
	var col := clampf(width * 0.24, 120.0 * ui_scale, 200.0 * ui_scale)
	for id in section_buttons:
		section_buttons[id].custom_minimum_size.x = col
	for l in _row_labels:
		l.custom_minimum_size.x = minf(LABEL_WIDTH * ui_scale, (width - col) * 0.34)
	var side := maxf(margin, (size.x - width) / 2.0)
	var top := minf(margin, size.y * 0.04)
	panel.offset_left = side
	panel.offset_right = -side
	panel.offset_top = top
	panel.offset_bottom = -top


# --- sections ---------------------------------------------------------------------

var _row_labels: Array[Label] = []


## Shows section `id`'s page; `focus` moves the focus to its button (a click, LB/RB).
func show_section(id: String, focus: bool = true) -> void:
	if not pages.has(id):
		return
	section = id
	for k in pages:
		pages[k].visible = k == id
	for k in section_buttons:
		section_buttons[k].set_pressed_no_signal(k == id)
	if focus and is_visible_in_tree():
		section_buttons[id].grab_focus()
	if is_inside_tree():
		_scroll_to_top.call_deferred()


func _section(parent: Control, id: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	parent.add_child(box)
	var title := ""
	for pair in SECTIONS:
		if pair[0] == id:
			title = pair[1]
	label(box, title, "Subheading")
	pages[id] = box
	return box


## The one-line description under an option (14 px, muted); `more` is the long text, in
## the tooltips of the option and its line.
func describe(parent: Control, line: String, more: String = "", controls: Array = []) -> Label:
	var l := note(parent, line)
	descriptions.append(l)
	var gap := Control.new()
	sized(gap, Vector2(0, 6))
	parent.add_child(gap)
	if more != "":
		l.tooltip_text = more
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		for c in controls:
			c.tooltip_text = more
	return l


## `text` on the left, `control` filling the rest of the row, `line` under it.
func _row(parent: Control, text: String, control: Control, line: String = "", more: String = "") -> Control:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := label(row, text)
	_row_labels.append(l)
	l.custom_minimum_size.x = LABEL_WIDTH * ui_scale
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if control is OptionButton:
		control.fit_to_longest_item = false   # the row sets the width, not the longest name
		control.clip_text = true
	row.add_child(control)
	if line != "":
		describe(parent, line, more, [control])
	return control


func _check(parent: Control, text: String, line: String, more: String = "") -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	parent.add_child(c)
	describe(parent, line, more, [c])
	return c


func _slider(parent: Control, text: String, lo: float, hi: float, step: float, fmt: Callable, on_change: Callable, line: String = "", more: String = "") -> HSlider:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := label(row, text)
	_row_labels.append(l)
	l.custom_minimum_size.x = LABEL_WIDTH * ui_scale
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
	if line != "":
		describe(parent, line, more, [s])
	return s


func _build_gm(content: Control) -> void:
	var box := _section(content, "gm")
	provider_option = _row(box, "Who tells the story", OptionButton.new(), "Offline needs nothing; a local model or Claude tells richer stories.",
		"Offline: lines written into the game. Local: a model on your computer (or one you point at). Claude: Anthropic's API under your key. Privacy says what each sends.")
	for p in PROVIDERS:
		provider_option.add_item(p["label"])
	provider_option.item_selected.connect(func(i: int):
		_put("gm", "provider", PROVIDERS[i]["id"])
		_update_privacy())
	model_option = _row(box, "Claude model", OptionButton.new(), "Haiku answers fastest and costs least; Opus and Fable tell richer stories.",
		"Your Anthropic account is billed for every turn of the game master.")
	model_option.item_selected.connect(func(i: int): _put("gm", "claude_model", str(model_option.get_item_metadata(i))))
	effort_option = _row(box, "Claude effort", OptionButton.new(), "Low keeps narration snappy; more effort thinks longer and costs more.")
	for e in EFFORTS:
		effort_option.add_item(e)
	effort_option.item_selected.connect(func(i: int): _put("gm", "claude_effort", EFFORTS[i]))
	local_url_edit = _row(box, "Local model URL", LineEdit.new())
	local_url_edit.placeholder_text = "http://127.0.0.1:11434/v1/chat/completions"
	local_url_edit.text_changed.connect(func(t: String):
		_put("gm", "local_url", t.strip_edges())
		_update_privacy())
	local_note = describe(box, "", "Ollama, llama.cpp's llama-server and LM Studio all work: their chat completions address.", [local_url_edit])
	local_model_edit = _row(box, "Local model name", LineEdit.new(), "The model your local server runs, for example llama3.1:8b.")
	local_model_edit.placeholder_text = "llama3.1:8b"
	local_model_edit.text_changed.connect(func(t: String): _put("gm", "local_model", t.strip_edges()))


func _build_privacy(content: Control) -> void:
	var box := _section(content, "privacy")
	privacy_label = RichTextLabel.new()
	privacy_label.bbcode_enabled = true
	privacy_label.fit_content = true
	privacy_label.scroll_active = false
	privacy_label.focus_mode = Control.FOCUS_NONE
	privacy_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(privacy_label)
	var gap := Control.new()
	sized(gap, Vector2(0, 8))
	box.add_child(gap)
	key_label = note(box, "", "Body")
	var key_row := HBoxContainer.new()
	box.add_child(key_row)
	forget_key_button = button(key_row, "Forget the key saved in settings.cfg", func():
		_put("gm", "claude_api_key", "")
		_update_key())
	describe(box, "Only the host's game master counts: friends who join send nothing anywhere.")
	open_folder_button = button(box, "Open the settings folder", func(): OS.shell_open(ProjectSettings.globalize_path("user://")))
	open_folder_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	describe(box, "settings.cfg, your saves and replays: %s" % ProjectSettings.globalize_path("user://"))


func _build_sound(content: Control) -> void:
	var box := _section(content, "sound")
	for pair in VOLUMES:
		var key: String = pair[0]
		volume_sliders[key] = _slider(box, pair[1], 0.0, 1.0, 0.05, func(x): return "%d%%" % roundi(x * 100),
			func(x): _put("audio", key, snappedf(x, 0.01)), VOLUME_LINES[key])


func _build_display(content: Control) -> void:
	var box := _section(content, "display")
	view.add_display(self, box, _put)
	scale_slider = _slider(box, "Text and HUD size", 0.75, 2.0, 0.05, func(x): return "%.2fx" % x, func(x):
		cfg.set_value("ui", "scale", snappedf(x, 0.01))
		_scale_timer.start(),   # applied when the slider rests, so it doesn't resize under the pointer
		"1.25 to 1.5 suits a Steam Deck or a TV across the room.")
	font_option = _row(box, "UI font", OptionButton.new(), "Open Sans is the plain one; Atkinson Hyperlegible tells l, I and 1 apart.",
		"Open Sans, the default, is the plain choice; Atkinson Hyperlegible is made to be told apart letter by letter (l, I and 1 differ). Titles and the story keep their book type.")
	for f in UiTheme.UI_FONTS:
		font_option.add_item(f[1])
	font_option.item_selected.connect(func(i: int):
		_put("ui", "font_chosen", true)   # a pick of the player's: never migrated (Settings.migrate_font)
		_put("ui", "font", UiTheme.UI_FONTS[i][0]))
	show_fps_check = _check(box, "Show FPS", "Frames a second, frame time and memory, small in a corner of the map.")
	show_fps_check.toggled.connect(func(on: bool): _put("ui", "show_fps", on))
	fight.add_display(self, box, _put)


func _build_access(content: Control) -> void:
	var box := _section(content, "access")
	reduce_motion_check = _check(box, "Reduce motion", "No shake, nudges or torch flicker; dice land at once; the story appears whole.")
	reduce_motion_check.toggled.connect(func(on: bool): _put("ui", "reduce_motion", on))
	colours_option = _row(box, "Colours", OptionButton.new())
	for m in Palette.MODES:
		colours_option.add_item(m[1])
	colours_option.item_selected.connect(func(i: int):
		_put("ui", "colours", Palette.MODES[i][0])
		Palette.set_mode(Palette.MODES[i][0])
		_update_swatches())
	colour_swatches = HBoxContainer.new()
	box.add_child(colour_swatches)
	describe(box, "Sets for colour blindness; every hero also has a number and friends and foes differ in shape.",
		"The heroes' colours and the game's warnings are picked to stay apart with colour blindness, and never stand alone: every hero carries a number, friends have round rings and foes square ones, and a shot with Disadvantage is hatched.", [colours_option])
	hints_check = _check(box, "Show first-run hints", "Short callouts that teach a key the first time it matters.")
	hints_check.toggled.connect(func(on: bool):
		if not _loading:
			_put("hints", "enabled", on))
	hints_reset_button = button(box, "Show all the hints again", func():
		Hints.new(cfg).reset()
		_load_values()
		changed.emit("hints", "reset"))
	hints_reset_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	describe(box, "Every hint shows once more, from the first.")


func _build_controls(content: Control) -> void:
	var box := _section(content, "controls")
	repeat_delay_slider = _slider(box, "Held move: first repeat", 0.1, 0.5, 0.01, func(x): return "%.2f s" % x,
		func(x): _put("controls", "move_repeat_delay", snappedf(x, 0.01)), "How long a held direction waits before it steps again.")
	repeat_interval_slider = _slider(box, "Held move: then every", 0.05, 0.3, 0.01, func(x): return "%.2f s" % x,
		func(x): _put("controls", "move_repeat_interval", snappedf(x, 0.01)), "How fast a held direction keeps stepping.")
	click_to_move_check = _check(box, "Click to move", "Click a square to walk there; clicks on creatures act either way.",
		"Mouse: click a square to walk there along the dotted path (in a fight, as far as your moves go), click a foe to attack or aim, a dying friend next to you to help them, your hero for the sheet. Right-click or Esc stops a walk; the wheel zooms. With this off, clicks on creatures still act. The view follows your hero, so there is no edge scrolling.")
	click_to_move_check.toggled.connect(func(on: bool): _put("controls", "click_to_move", on))
	fight.add_controls(self, box, _put)
	glyphs_option = _row(box, "Button pictures", OptionButton.new(), "Hints show your keys or your pad's buttons, whichever you used last.",
		"Hints and the action bar show the keyboard's keys or your pad's buttons, whichever you used last. A pad that names itself oddly (Steam Input shows most pads as Xbox) can be set here.")
	for o in Glyphs.OVERRIDES:
		glyphs_option.add_item(o[1])
	glyphs_option.item_selected.connect(func(i: int):
		_put("controls", "glyphs", Glyphs.OVERRIDES[i][0])
		Glyphs.apply(cfg))
	rebind_button = button(box, "Change controls…", open_rebind, "Large")
	rebind_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	describe(box, "Every action with its key and pad button: press a new one, swap, clear or reset.",
		"Every action, with keyboard and controller columns: press the new key or button, swap or clear one already in use, reset one or all. Saved in the [input] section of settings.cfg (docs/INPUT.md), in %s" % ProjectSettings.globalize_path("user://"), [rebind_button])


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
	pad.custom_minimum_size.x = _row_labels[0].custom_minimum_size.x if not _row_labels.is_empty() else LABEL_WIDTH * ui_scale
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
	var box := _section(content, "network")
	port_spin = _row(box, "Port (UDP)", SpinBox.new(), "The host opens it in their firewall; friends type host:port when it isn't %d." % Net.GAME_PORT)
	port_spin.min_value = 1024
	port_spin.max_value = 65535
	port_spin.value_changed.connect(func(v: float):
		if not _loading:
			_put("net", "port", int(v)))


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
	show_section(section, false)
	focus_first([section_buttons[section]])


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
	if not is_visible_in_tree() or rebind.visible:
		return
	if UiScreen.is_back(event):
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		var ids: Array = SECTIONS.map(func(p): return p[0])
		var by := -1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1
		show_section(ids[posmod(ids.find(section) + by, ids.size())])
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
	font_option.select(maxi(0, UiTheme.font_index(str(cfg.get_value("ui", "font", UiTheme.DEFAULT_UI_FONT)))))
	glyphs_option.select(Glyphs.overrides_index(str(cfg.get_value("controls", "glyphs", "auto"))))
	fight.load_values(cfg)
	view.load_values(cfg)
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
		local_note.text = "This URL is on this computer: nothing leaves it."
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
