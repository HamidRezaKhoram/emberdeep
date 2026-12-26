class_name LobbyScreen
extends UiScreen
## The table before the delve (0.10.0 T2, docs/NETWORKING.md "Lobby"): the host opens it
## (Host for friends > Open the table, or a saved delve under Continue with friends) and friends
## who join sit down here until the host starts.
##
##   left:   a hero card per seat (HeroCard, compact: the paper doll with its looks, name, species,
##           class, background, numbers), the host's heroes first, each with its ready mark
##           ("Host", "Ready", "Not ready yet") and, continuing a save, the hero it takes back
##   right:  "The delve": world, the generic options (OPTIONS: run length, difficulty), the game
##           master and "If a friend drops" (the host picks; friends see the words);
##           "Continuing" (a saved delve: its party and who has sat down for whom);
##           `chat_slot`, an empty VBoxContainer named "chat_slot" for the chat panel (0.10.0 T3)
##   bottom: what we wait for, Leave, and Ready (friends) or Start the delve (the host: only
##           when every friend is ready)
##
## View only: main.gd connects the signals to Net (Net.set_ready(), Net.set_lobby_option(),
## main._start_lobby_delve()) and calls show_lobby() whenever Net.lobby_changed fires.
##
## The option slots are fed by OPTIONS (key -> {label, values: [[id, words], ...], default,
## tooltip}); the host's choices travel in the lobby view and land in Net.lobby_options[key]
## when the delve starts. A track adds or changes one with one line, e.g.
##   LobbyScreen.OPTIONS["run_length"]["values"] = [["short", "Short (2 levels)"], ...]
## and reads it at the start with Net.lobby_options["run_length"]. The first value each slot
## shows is [delve] <key> in settings.cfg when that is a known id, else its default.

signal start_requested
signal leave_requested
signal ready_changed(on: bool)
signal option_changed(key: String, value: String)

## The delve's options besides the world, the game master and the away rule (see above).
static var OPTIONS := {
	"run_length": {"label": "Run length", "default": "standard",
		"values": [["short", "Short"], ["standard", "Standard"], ["long", "Long"]],
		"tooltip": "How deep the delve's heart lies: Short, Standard or Long."},
	"difficulty": {"label": "Difficulty", "default": "standard",
		"values": [["story", "Story"], ["standard", "Standard"], ["grim", "Grim"], ["custom", "Custom"]],
		"tooltip": "Story is gentle, Standard is the rules as written, Grim is hard; Custom uses your sliders."},
}
const AWAY_WORDS := {"pass": "Their turns pass", "bot": "My game plays them"}
const SEAT_WIDTH := 250.0
const SIDE_WIDTH := 360.0

var is_host := false
var my_peer := 0
var view: Dictionary = {}
var heading: Label
var address_line: Label
var seats_flow: HFlowContainer
var seat_cards: Array = []      # [{card: HeroCard, mark: Label, claim: Label}], in seat order
var options_box: VBoxContainer
var option_controls := {}       # key -> OptionButton (host) or Label (friend): world, every OPTIONS key, gm, away
var resume_card: Control
var resume_box: VBoxContainer
var chat_slot: VBoxContainer    # 0.10.0 T3 puts the chat panel here
var status_line: Label
var leave_button: Button
var ready_button: Button
var start_button: Button
var _side: VBoxContainer
var _quiet := false             # while show_lobby() fills the option buttons: no option_changed


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var bg := TextureRect.new()
	bg.texture = UiTheme.vignette()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 24)
	add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	margin.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	center.add_child(col)
	heading = label(col, "The table", "Heading")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	address_line = note(col, "")
	address_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	col.add_child(row)
	var seats := card(row, "At the table", SEAT_WIDTH * 3 + 2 * 10 + 26)   # three cards a row, then the next row
	seats.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seats.get_parent().size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	seats_flow = HFlowContainer.new()
	seats_flow.add_theme_constant_override("h_separation", 10)
	seats_flow.add_theme_constant_override("v_separation", 10)
	seats.add_child(seats_flow)
	_side = VBoxContainer.new()
	_side.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_side.add_theme_constant_override("separation", 12)
	sized(_side, Vector2(SIDE_WIDTH, 0))
	row.add_child(_side)
	options_box = card(_side, "The delve", 0)
	_build_options()
	resume_box = card(_side, "Continuing", 0)
	resume_card = resume_box.get_parent()
	chat_slot = VBoxContainer.new()
	chat_slot.name = "chat_slot"
	chat_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_side.add_child(chat_slot)
	status_line = note(col, "", "Status")
	status_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	col.add_child(buttons)
	leave_button = button(buttons, "Leave", func(): leave_requested.emit(), "Large")
	ready_button = button(buttons, "I'm ready", _toggle_ready, "LargePrimary")
	ready_button.toggle_mode = true
	ready_button.tooltip_text = "Tell the host you are ready to start."
	start_button = button(buttons, "Start the delve", func(): start_requested.emit(), "LargePrimary")
	for b in [leave_button, ready_button, start_button]:
		sized(b, Vector2(200, 44))
	sized(start_button, Vector2(240, 44))


## The values a slot takes (ids), or [] for an unknown key.
static func option_ids(key: String) -> Array:
	if not OPTIONS.has(key):
		return []
	return OPTIONS[key]["values"].map(func(v): return str(v[0]))


## Every OPTIONS slot at its first value: [delve] <key> in `cfg` when that is a known id, else
## its default.
static func default_options(cfg: ConfigFile = null) -> Dictionary:
	var out := {}
	for key in OPTIONS:
		var want := str(OPTIONS[key]["default"])
		if cfg != null:
			var v := str(cfg.get_value("delve", key, want))
			if option_ids(key).has(v):
				want = v
		out[key] = want
	return out


## The words for a value of a slot ("Standard"), or the id itself.
static func option_words(key: String, value: String) -> String:
	if key == "away":
		return str(AWAY_WORDS.get(value, value))
	if key == "world":
		if value == "random":
			return "Random"
		if value == "":
			return "Classic"
		var w: WorldSetting = GameData.settings.get(value)
		return w.name if w != null else value
	if key == "gm":
		var i := SettingsScreen.provider_index(value)
		return str(SettingsScreen.PROVIDERS[i]["label"]).get_slice(" (", 0) if i >= 0 else value
	if key == "run_length" and value == "":
		return "No end (an older save)"
	for v in OPTIONS.get(key, {}).get("values", []):
		if str(v[0]) == value:
			return str(v[1])
	return value


## [[id, words]] of a slot, the world, the game master and the away rule included.
static func option_values(key: String) -> Array:
	match key:
		"world":
			var out: Array = [["random", "Random"], ["", "Classic"]]
			var ids: Array = GameData.settings.keys()
			ids.sort()
			for id in ids:
				out.append([id, GameData.settings[id].name])
			return out
		"gm":   # the provider's name without its parenthesis ("Offline storyteller")
			return SettingsScreen.PROVIDERS.map(func(p): return [str(p["id"]), str(p["label"]).get_slice(" (", 0)])
		"away":
			return [["pass", AWAY_WORDS["pass"]], ["bot", AWAY_WORDS["bot"]]]
	return OPTIONS.get(key, {}).get("values", [])


func _option_keys() -> Array:
	return ["world"] + OPTIONS.keys() + ["gm", "away"]


func _option_label(key: String) -> String:
	match key:
		"world": return "World"
		"gm": return "Game master"
		"away": return "If a friend drops"
	return str(OPTIONS[key]["label"])


func _build_options() -> void:
	for c in options_box.get_children():
		if c is Label and c.theme_type_variation == "Subheading":
			continue
		options_box.remove_child(c)
		c.queue_free()
	option_controls.clear()
	for key in _option_keys():
		var grid := HBoxContainer.new()
		options_box.add_child(grid)
		var l := label(grid, _option_label(key))
		sized(l, Vector2(140, 0))
		var tip := ""
		match key:
			"world": tip = "The world the delve is in (its names, tales and creatures' voices)."
			"gm": tip = "Who tells the story. It runs on the host's computer only."
			"away": tip = "A friend whose game drops keeps their hero for %d minutes. Meanwhile their turns pass, or the host's game plays them." % int(Net.AWAY_MINUTES)
			_: tip = str(OPTIONS[key].get("tooltip", ""))
		var opt := OptionButton.new()
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opt.clip_text = true
		opt.fit_to_longest_item = false
		opt.tooltip_text = tip
		for v in option_values(key):
			opt.add_item(str(v[1]))
			opt.set_item_metadata(opt.item_count - 1, str(v[0]))
		opt.item_selected.connect(func(i: int):
			if not _quiet:
				option_changed.emit(key, str(opt.get_item_metadata(i))))
		grid.add_child(opt)
		var words := Label.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.tooltip_text = tip
		words.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_child(words)
		option_controls[key] = {"option": opt, "words": words}


## Shows `v` (a Net.lobby_view()): `host` is true on the host's screen, `peer` our own peer id.
func show_lobby(v: Dictionary, host: bool, peer: int) -> void:
	var first := not visible
	view = v
	is_host = host
	my_peer = peer
	visible = true
	var seats: Array = v.get("seats", []) if typeof(v.get("seats")) == TYPE_ARRAY else []
	var resume: Dictionary = v.get("resume", {}) if typeof(v.get("resume")) == TYPE_DICTIONARY else {}
	var awaited: Array = []   # a continued save's heroes whose friend hasn't sat down: a dim card each
	for p in resume.get("party", []):
		if typeof(p) == TYPE_DICTIONARY and str(p.get("claimed", "")) == "":
			awaited.append({"name": str(p.get("name", "?")), "hero": p.get("hero", {}), "awaited": true, "peer": -1, "claim": {}})
	_show_seats(seats + awaited)
	_show_options(v.get("options", {}) if typeof(v.get("options")) == TYPE_DICTIONARY else {}, resume)
	_show_resume(resume)
	var host_name := str(v.get("host_name", "the host")).left(24)
	heading.text = "Your table" if host else "%s's table" % host_name
	ready_button.visible = not host
	start_button.visible = host
	var missing: Array = []
	var me := {}
	for s in seats:
		if typeof(s) == TYPE_DICTIONARY and not s.get("host", false) and not s.get("ready", false):
			missing.append(str(s.get("name", "?")))
		if typeof(s) == TYPE_DICTIONARY and int(s.get("peer", 0)) == peer and not host:
			me = s
	ready_button.set_pressed_no_signal(bool(me.get("ready", false)))
	ready_button.text = "Not ready after all" if ready_button.button_pressed else "I'm ready"
	start_button.disabled = not missing.is_empty()
	start_button.tooltip_text = "Every friend is ready." if missing.is_empty() else "Waiting for %s." % _names(missing)
	var friends := seats.filter(func(s): return typeof(s) == TYPE_DICTIONARY and not s.get("host", false)).size()
	if host:
		if friends == 0 and not resume.is_empty():
			status_line.text = "Nobody has come back yet. Start now and their heroes wait for them; they can still come back."
		elif friends == 0:
			status_line.text = "No friends at the table yet. You can start alone; friends who come later still join."
		elif missing.is_empty():
			status_line.text = "Everyone is ready. Start the delve when you are."
		else:
			status_line.text = "Waiting for %s to be ready." % _names(missing)
	else:
		if not bool(me.get("ready", false)):
			status_line.text = "Press Ready when you are. %s starts the delve once everyone is." % host_name
		elif missing.is_empty():
			status_line.text = "Everyone is ready. Waiting for %s to start the delve." % host_name
		else:
			status_line.text = "You are ready. Waiting for %s." % _names(missing)
	if first:
		focus_first([start_button if host else ready_button, leave_button])


## The host's line under the heading: where friends join (main.gd's hosting line).
func set_address(text: String) -> void:
	address_line.text = text
	address_line.visible = text != ""


func close() -> void:
	visible = false
	view = {}


static func _names(names: Array) -> String:
	if names.size() <= 1:
		return ", ".join(names)
	return "%s and %s" % [", ".join(names.slice(0, names.size() - 1)), names[-1]]


func _show_seats(seats: Array) -> void:
	while seat_cards.size() > seats.size():
		var gone: Dictionary = seat_cards.pop_back()
		seats_flow.remove_child(gone["card"])
		gone["card"].queue_free()
	while seat_cards.size() < seats.size():
		var c := HeroCard.new(true)
		c.attacks_box.visible = false   # the lobby shows who is who: doll, words, numbers (the sheet has the rest)
		c.ability_labels["str"].get_parent().get_parent().visible = false
		c.set_ui_scale(ui_scale)
		ui_scale_changed.connect(c.set_ui_scale)
		sized(c, Vector2(SEAT_WIDTH, 0))
		seats_flow.add_child(c)
		var mark := Label.new()
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.body.add_child(mark)
		var claim := Label.new()
		claim.theme_type_variation = "Note"
		claim.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		c.body.add_child(claim)
		seat_cards.append({"card": c, "mark": mark, "claim": claim})
	var colour := 0
	for i in seats.size():
		var s = seats[i]
		if typeof(s) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = seat_cards[i]
		var nm := str(s.get("name", "")).left(24)
		var hero: Dictionary = Character.choice(s.get("hero", {}))
		var looks := Looks.clamped(hero.get("looks"), nm, str(hero["species"])) if typeof(hero.get("looks")) == TYPE_DICTIONARY else {}
		e["card"].show_hero(hero, nm if nm != "" else "Hero %d" % (i + 1), looks, colour)
		colour += 1
		var mine: bool = int(s.get("peer", 0)) == my_peer and (not s.get("host", false) or is_host)
		var mark: Label = e["mark"]
		e["card"].modulate = Color(1, 1, 1, 0.55) if s.get("awaited", false) else Color.WHITE
		if s.get("awaited", false):
			mark.text = "Waiting for their friend"
			mark.theme_type_variation = "Note"
		elif s.get("host", false):
			mark.text = "Host" + ("  ·  you" if is_host else "")
			mark.theme_type_variation = "Subheading"
		elif s.get("ready", false):
			mark.text = "Ready" + ("  ·  you" if mine else "")
			mark.theme_type_variation = "Subheading"
		else:
			mark.text = "Not ready yet" + ("  ·  you" if mine else "")
			mark.theme_type_variation = "BannerLabel"   # as big as Ready, in ink not candle: words and colour
		var claim: Dictionary = s.get("claim", {}) if typeof(s.get("claim")) == TYPE_DICTIONARY else {}
		e["claim"].visible = not claim.is_empty()
		if not claim.is_empty():
			e["claim"].text = "Takes back %s, level %d %s." % [str(claim.get("name", "?")).left(24), int(claim.get("level", 1)), str(claim.get("title", ""))]


func _show_options(opts: Dictionary, resume: Dictionary = {}) -> void:
	_quiet = true
	for key in option_controls:
		var c: Dictionary = option_controls[key]
		var opt: OptionButton = c["option"]
		var value := str(opts.get(key, OPTIONS[key]["default"] if OPTIONS.has(key) else ""))
		var fixed: bool = key in ["world", "run_length", "difficulty"] and not resume.is_empty()   # a saved delve keeps its world, run length and difficulty
		if fixed:
			value = str(resume.get(key, ""))
		opt.visible = is_host and not fixed
		c["words"].visible = not opt.visible
		c["words"].text = option_words(key, value) + (" (the save's)" if fixed else "")
		if key == "run_length" and value == "":
			c["words"].text = option_words(key, value)
		var note := str(resume.get("difficulty_note", "")) if fixed else str(opts.get("difficulty_note", ""))
		if key == "difficulty" and note != "":   # 0.10.0: Custom's knobs in words
			c["words"].text = note.left(120) + (" (the save's)" if fixed else "")
			opt.tooltip_text = "%s\n%s" % [str(OPTIONS[key].get("tooltip", "")), c["words"].text]
		for i in opt.item_count:
			if str(opt.get_item_metadata(i)) == value:
				opt.select(i)
	_quiet = false


func _show_resume(resume: Dictionary) -> void:
	resume_card.visible = not resume.is_empty()
	for c in resume_box.get_children():
		if c is Label and c.theme_type_variation == "Subheading":
			continue
		resume_box.remove_child(c)
		c.queue_free()
	if resume.is_empty():
		return
	var world := option_words("world", str(resume.get("world", "")))
	note(resume_box, "A saved delve: %s, level %d%s." % [world if world != "Classic" else "the classic dungeon", int(resume.get("level", 1)),
		"" if str(resume.get("saved_at", "")) == "" else ", saved %s" % str(resume["saved_at"]).replace("T", " ").left(16)], "")
	var back: Array = []
	var waiting: Array = []
	for p in resume.get("party", []):
		if typeof(p) != TYPE_DICTIONARY or str(p.get("claimed", "")) == "host":
			continue
		(back if str(p.get("claimed", "")) != "" else waiting).append(str(p.get("name", "?")).left(24))
	if not back.is_empty():
		note(resume_box, "Back: %s." % _names(back), "")
	if not waiting.is_empty():
		note(resume_box, "Waiting for: %s." % _names(waiting))
	note(resume_box, "Friends take their heroes back by joining from the same computer under the same name. A hero whose friend doesn't come waits: their turns pass, or your game plays them (If a friend drops), and they can still come back later.", "Caption")


func _toggle_ready() -> void:
	ready_changed.emit(ready_button.button_pressed)


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and UiScreen.is_back(event):
		leave_requested.emit()
		get_viewport().set_input_as_handled()
