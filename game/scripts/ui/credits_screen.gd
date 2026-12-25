class_name CreditsScreen
extends UiScreen
## Credits, opened from the title screen and the in-game menu (docs/LEGAL.md says what
## must be shown). Built from data so it can't drift from the files it credits:
##
##   data/credits.json        the game, the SRD 5.2.1 attribution, fonts, the open GM guides
##   data/settings/*.json     each world and the public-domain works it borrows from (`sources`)
##   the Godot binary itself  Engine.get_license_text(), get_copyright_info(), get_license_info():
##                            the engine's MIT notice and its third-party components, as Godot's
##                            "Complying with licenses" page asks of every game
##
## Scrolls with the mouse wheel, the arrow keys / d-pad (held, too), Page Up/Down, and the
## controller's right stick. Esc or B closes it. "Full license texts" adds the text of every
## license the engine's components use (long; built when asked).

signal closed

const DATA := "res://data/credits.json"
const SCROLL_SPEED := 900.0   # px per second at full tilt, at UI scale 1
const STICK_DEADZONE := 0.25

var _bg_art: TextureRect
var _bg_dim: ColorRect
var panel: PanelContainer
var scroll: ScrollContainer
var content: VBoxContainer
var back_button: Button
var licenses_button: Button
var _licenses_box: VBoxContainer
var _built := false


func _init() -> void:
	super()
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
	label(header, "Credits", "Heading")
	var hint := note(header, "Scroll with the arrows, the d-pad or the right stick. Esc or B goes back.")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	outer.add_child(footer)
	licenses_button = button(footer, "Full license texts", _show_licenses)
	back_button = button(footer, "Back", close, "Primary")
	sized(licenses_button, Vector2(220, 40))
	sized(back_button, Vector2(160, 40))
	resized.connect(_fit_panel)
	ui_scale_changed.connect(func(_s): _fit_panel())
	visible = false


## The panel is at most 860 px wide (at scale 1), centred, like Settings.
func _fit_panel() -> void:
	var margin := 24.0 * ui_scale
	var width := minf(860.0 * ui_scale, size.x - 2 * margin)
	var side := maxf(margin, (size.x - width) / 2.0)
	var top := minf(margin, size.y * 0.04)
	panel.offset_left = side
	panel.offset_right = -side
	panel.offset_top = top
	panel.offset_bottom = -top


## Opens over the title (`over_game` false: its own background) or over the game.
func open(over_game: bool = false) -> void:
	if not _built:
		build()
	_bg_art.visible = not over_game
	visible = true
	_fit_panel()
	focus_first([back_button])
	_scroll_to_top.call_deferred()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _scroll_to_top() -> void:
	await get_tree().process_frame
	scroll.scroll_vertical = 0


# --- what it says -------------------------------------------------------------------

## Every line the screen shows, in order, as [variation, text] ("Heading", "Subheading",
## "" for body, "Note"). Static so tests and the release packaging can read the same text.
static func entries() -> Array:
	var out: Array = []
	var data := _read_json(DATA)
	for section in data.get("sections", []):
		out.append(["Subheading", str(section.get("heading", ""))])
		for key in section:   # "text" and "items" in the order the file gives them
			if key == "text":
				for line in section["text"]:
					var t := str(line)
					if t.begins_with("@"):
						t = str(data.get(t.trim_prefix("@"), t))
					out.append(["", t])
			elif key == "items":
				for item in section["items"]:
					out.append(["", _item_line(item)])
	out.append_array(world_entries())
	out.append_array(engine_entries())
	return out


static func _item_line(item: Dictionary) -> String:
	var t := str(item.get("title", ""))
	if str(item.get("by", "")) != "":
		t += ", by " + str(item["by"])
	if str(item.get("note", "")) != "":
		t += " (" + str(item["note"]) + ")"
	return "•  " + t


## The worlds, and the public-domain works each one borrows from (its `sources`).
static func world_entries() -> Array:
	var out: Array = [["Subheading", "The worlds"],
		["", "Each world is original text written for Emberdeep. They borrow folk motifs, not sentences, from public-domain works (the texts only, never the illustrations of modern editions):"]]
	var files := Array(DirAccess.get_files_at(GameData.SETTINGS_DIR))
	files.sort()
	for f in files:
		if not f.ends_with(".json"):
			continue
		var w := _read_json(GameData.SETTINGS_DIR + f)
		if w.is_empty():
			continue
		var works: Array = []
		for s in w.get("sources", []):
			if typeof(s) == TYPE_DICTIONARY:
				works.append("%s (%s; %s)" % [str(s.get("title", "?")), str(s.get("author", "?")), str(s.get("license", "?"))])
		out.append(["", "•  %s: %s" % [str(w.get("name", f.get_basename())), ", ".join(works)]])
	return out


## Godot's MIT notice (word for word, as the engine reports it), the FreeType credit its
## license asks for, and every third-party component compiled into this binary.
static func engine_entries() -> Array:
	var out: Array = [["Subheading", "Godot Engine"],
		["", "This game uses Godot Engine, available under the following license:"],
		["Note", Engine.get_license_text().strip_edges()]]
	var freetype := ""
	for c in Engine.get_copyright_info():
		if str(c.get("name", "")) == "The FreeType Project":
			for p in c.get("parts", []):
				freetype = ", ".join(PackedStringArray(p.get("copyright", [])))
	if freetype != "":
		var years := freetype.get_slice(",", 0).strip_edges()
		out.append(["", "Portions of this software are copyright © %s The FreeType Project (www.freetype.org). All rights reserved." % years])
	out.append(["Subheading", "Components inside the engine"])
	out.append(["Note", "Godot is built with these third-party components, each under its own license. The full texts are under \"Full license texts\"."])
	for c in Engine.get_copyright_info():
		var name := str(c.get("name", ""))
		if name == "Godot Engine":
			continue
		var holders: Array = []
		var licenses: Array = []
		for p in c.get("parts", []):
			for h in p.get("copyright", []):
				if not h in holders:
					holders.append(h)
			if not p.get("license", "") in licenses:
				licenses.append(p.get("license", ""))
		out.append(["Note", "%s  ·  © %s  ·  %s" % [name, "; ".join(holders), ", ".join(licenses)]])
	return out


## The text of every license the engine's components use: [name, text] pairs.
static func license_texts() -> Array:
	var out: Array = []
	var info := Engine.get_license_info()
	var names := info.keys()
	names.sort()
	for n in names:
		out.append([str(n), str(info[n]).strip_edges()])
	return out


## The whole screen as plain text (packaged next to the builds as licenses.txt).
static func plain_text(with_licenses: bool = true) -> String:
	var lines: PackedStringArray = ["Emberdeep %s: credits and licenses" % ProjectSettings.get_setting("application/config/version", "?"), ""]
	for e in entries():
		if e[0] == "Subheading":
			lines.append("")
			lines.append("== %s ==" % e[1])
		else:
			lines.append(e[1])
	if with_licenses:
		lines.append("")
		lines.append("== Full license texts ==")
		for pair in license_texts():
			lines.append("")
			lines.append("--- %s ---" % pair[0])
			lines.append(pair[1])
	return "\n".join(lines) + "\n"


static func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var v = JSON.parse_string(f.get_as_text())
	return v if typeof(v) == TYPE_DICTIONARY else {}


func build() -> void:
	_built = true
	for e in entries():
		if e[0] == "Subheading" and content.get_child_count() > 0:
			content.add_child(HSeparator.new())
		var l := note(content, e[1], e[0])
		if e[0] == "":
			l.theme_type_variation = ""


func _show_licenses() -> void:
	if _licenses_box == null:
		_licenses_box = VBoxContainer.new()
		content.add_child(_licenses_box)
		_licenses_box.add_child(HSeparator.new())
		label(_licenses_box, "Full license texts", "Subheading")
		for pair in license_texts():
			label(_licenses_box, pair[0])
			note(_licenses_box, pair[1])
	licenses_button.disabled = true
	_scroll_to.call_deferred(_licenses_box)


func _scroll_to(c: Control) -> void:
	await get_tree().process_frame
	scroll.scroll_vertical = int(c.position.y)
	focus_first([back_button])


# --- scrolling ----------------------------------------------------------------------

## Held arrows / d-pad and the right stick scroll smoothly; the left/right keys still
## move between the two buttons.
func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var v := Input.get_axis("ui_up", "ui_down")
	for pad in Input.get_connected_joypads():
		var y := Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y)
		if absf(y) > STICK_DEADZONE:
			v += y
	if absf(v) > 0.01:
		scroll.scroll_vertical += roundi(clampf(v, -1.0, 1.0) * SCROLL_SPEED * ui_scale * delta)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action("ui_up") or event.is_action("ui_down"):
		get_viewport().set_input_as_handled()   # scroll (in _process), don't move focus
	elif event.is_action_pressed("ui_page_down"):
		scroll.scroll_vertical += roundi(scroll.size.y * 0.9)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_page_up"):
		scroll.scroll_vertical -= roundi(scroll.size.y * 0.9)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_home"):
		scroll.scroll_vertical = 0
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_end"):
		scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and UiScreen.is_back(event):
		close()
		get_viewport().set_input_as_handled()
