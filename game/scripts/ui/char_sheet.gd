class_name CharSheet
extends UiScreen
## The character sheet and inventory (I, pad right stick up; or click your own hero): one hero's
## class, species and background, abilities, defences, attacks, skills, features and what
## they carry, with a Use button for potions. Over the game, which goes on underneath
## (at a friend's table nothing waits for you). View only, like every screen: Use asks
## main.gd to send the `use_item` intent (`use_requested`). All the numbers come from
## `model()`, which reads the hero and Character / Rules, so tests check the sheet against
## the rules for every class (tests/test_main.gd `_test_char_sheet`).
##
## 0.9.0 T4 (DESIGN_NOTES 9.3 "Menus"): it fits 1280x720 at UI scale 1 without scrolling
## (tests/test_menus.gd): a header (the paper doll, name, level, class, background, the looks
## line, the XP bar to the next level, Long rest and the hero buttons), the six abilities as a
## strip of tiles with their saves, then three columns: defence (with conditions, their rules
## in the tooltip) and attacks; features (with their uses left, which 0.9.0's party frames no
## longer show) and spells; what the hero carries (potions with Use) and skills, the trained
## ones first. At big UI scales on small windows the columns scroll.
##
## Keyboard and controller: the arrow keys / D-pad move between the buttons (Long rest,
## Previous and Next hero, Close, each Use), Enter / A presses, Esc / B or the sheet key again closes.

signal use_requested(hero_id: String, item_index: int, target: String)
## The Long rest button (main.gd sends the long_rest intent).
signal long_rest_requested(hero_id: String)
## The Inventory button (0.11.0 T3: main.gd opens the InventoryPanel on that hero).
signal inventory_requested(hero_id: String)
signal closed

const WIDTH := 1200.0      # the panel at UI scale 1, at most (a margin all round)
const COLUMNS := 3
const TILE_MIN := 100.0   # a tile of the strip at scale 1, at least
const FEATURES_IN_COLUMN := 7
const CARRIED_ROWS := 3         # 0.11.0 T3: the Carried card's rows at most (the rest: the Inventory)   # a hero with no spells and more features than this: some go beside the attacks

var hero_id := ""
var panel: PanelContainer
var scroll: ScrollContainer
var body: VBoxContainer      # what scrolls (on a small window at a big scale): the strip and the columns
var flow: HBoxContainer      # the three columns
var columns: Array[VBoxContainer] = []
var strip: GridContainer     # the abilities and the defences, one row (two or three on a narrow window at a big scale)
var title_label: Label
var portrait: TextureRect   # the paper doll (HeroLooks)
var sub_label: Label
var xp_bar: ProgressBar
var xp_label: Label
var status_label: Label
var rest_button: Button
var inventory_button: Button   # 0.11.0 T3: the whole pack, item cards, equip, attune, give, drop
var purse_label: Label         # 0.11.0 T3: the gold on the Carried card (the five coins on hover)
var prev_button: Button
var next_button: Button
var close_button: Button
var use_buttons: Array[Button] = []
## main.gd sets this: which heroes this screen may act for ((id) -> bool).
var is_mine: Callable = func(_id: String) -> bool: return true
var _cards: Array = []
var _stick_down := false   # the sheet's stick binding is pushed (a push that opened the sheet doesn't close it)
var _balance_turn := 0      # the latest refresh's _balance (an older one waiting a frame gives way)


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_STOP   # the map underneath never gets these clicks
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	panel = PanelContainer.new()
	add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	panel.add_child(outer)
	var header := HBoxContainer.new()
	outer.add_child(header)
	portrait = HeroLooks.make_rect(48)   # 0.9.0: the hero's paper doll
	header.add_child(portrait)
	var names := column(header)
	names.add_theme_constant_override("separation", 0)
	title_label = label(names, "", "Heading")
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub_label = note(names, "")
	var xp_row := HBoxContainer.new()
	names.add_child(xp_row)
	xp_bar = ProgressBar.new()
	xp_bar.show_percentage = false
	xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sized(xp_bar, Vector2(160, 10))
	xp_row.add_child(xp_bar)
	xp_label = label(xp_row, "", "Caption")
	xp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_label = note(names, "", "Status")   # conditions and resistances, their rules in the tooltip
	inventory_button = button(header, "Inventory", func(): inventory_requested.emit(hero_id), "Small")
	inventory_button.tooltip_text = "Everything carried, with item cards: equip, attune, use, give, drop (O)."
	rest_button = button(header, "Long rest", func(): long_rest_requested.emit(hero_id), "Small")
	prev_button = button(header, "‹ Hero", func(): _step(-1), "Small")
	next_button = button(header, "Hero ›", func(): _step(1), "Small")
	close_button = button(header, "Close", close, "Small")
	for b in [inventory_button, rest_button, prev_button, next_button, close_button]:
		b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	body = VBoxContainer.new()   # the strip and the columns: at 1280x720 and scale 1 nothing to scroll
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	scroll.add_child(body)
	strip = GridContainer.new()
	strip.columns = 11
	strip.add_theme_constant_override("h_separation", 6)
	strip.add_theme_constant_override("v_separation", 6)
	body.add_child(strip)
	flow = HBoxContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("separation", 10)
	body.add_child(flow)
	for i in COLUMNS:
		var c := VBoxContainer.new()
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_theme_constant_override("separation", 8)
		flow.add_child(c)
		columns.append(c)
	resized.connect(_fit)
	ui_scale_changed.connect(func(_s): _fit())
	visible = false


func _fit() -> void:
	var margin := 24.0 * ui_scale
	var width := minf(WIDTH * ui_scale, size.x - 2 * margin)
	var side := maxf(margin, (size.x - width) / 2.0)
	var top := minf(margin, size.y * 0.03)
	panel.offset_left = side
	panel.offset_right = size.x - side
	panel.offset_top = top
	panel.offset_bottom = size.y - top
	# three columns when each gets 260 px (at scale 1), else one (a narrow window at a big scale)
	var inner := width - 2 * 14.0 * ui_scale - 12.0 * ui_scale
	var wide := inner >= COLUMNS * 260.0 * ui_scale
	for c in _cards:
		if is_instance_valid(c):
			var col: int = c.get_meta("column", 0)
			var want: VBoxContainer = columns[col] if wide else columns[0]
			if c.get_parent() != want:
				c.reparent(want, false)
	for i in COLUMNS:
		columns[i].visible = wide or i == 0
	# the strip's tiles stay wide enough for their numbers ("38 / 38", "save +5 ●")
	var tiles := maxi(1, strip.get_child_count())
	var per := floori((inner + 6.0 * ui_scale) / (TILE_MIN * ui_scale + 6.0 * ui_scale))
	strip.columns = tiles if per >= tiles else (6 if per >= 6 else maxi(1, mini(per, 4)))


func open(id: String) -> void:
	hero_id = id
	_stick_down = InputBindings.axis_held("sheet") if InputMap.has_action("sheet") else false
	visible = true
	refresh()
	_fit()
	focus_first(use_buttons.filter(func(b): return not b.disabled) + [close_button])


func close() -> void:
	if not visible:
		return
	visible = false
	get_viewport().gui_release_focus()   # game keys go back to the game
	closed.emit()


func _step(by: int) -> void:
	var order: Array = GameState.player_order
	if order.is_empty():
		return
	hero_id = str(order[posmod(order.find(hero_id) + by, order.size())])
	refresh()
	_fit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventJoypadMotion:
		# the stick that opened the sheet (right stick up) closes it on a new push only
		if InputMap.has_action("sheet") and InputMap.event_is_action(event, "sheet"):
			var pushed := event.is_action_pressed("sheet")
			if pushed and not _stick_down:
				close()
			_stick_down = pushed
			get_viewport().set_input_as_handled()
		return
	if UiScreen.is_back(event) or event.is_action_pressed("sheet") or (InputMap.has_action("pause") and event.is_action_pressed("pause")):
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()   # other game keys wait until the sheet is closed


func _gui_input(event: InputEvent) -> void:
	# a click beside the panel closes the sheet
	if event is InputEventMouseButton and event.pressed and not panel.get_global_rect().has_point(event.global_position):
		close()
		accept_event()


## Rebuilds the cards from the hero as it is now (main.gd calls it on every state change).
func refresh() -> void:
	if not GameState.players.has(hero_id):
		if GameState.player_order.is_empty():
			close()
			return
		hero_id = str(GameState.player_order[0])
	var had_focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var focus_index := use_buttons.find(had_focus)
	var h: Dictionary = GameState.players[hero_id]
	var m := model(h)
	title_label.text = m["title"]
	var bg_line: String = str(m["subtitle"]).get_slice("  ·  ", 0)   # the class's note is in the tooltip: its features are listed below
	sub_label.text = bg_line + ("  ·  " + m["looks"] if m.get("looks", "") != "" else "")
	sub_label.tooltip_text = m["subtitle"]
	sub_label.mouse_filter = Control.MOUSE_FILTER_PASS
	portrait.texture = HeroLooks.token(h) if h.has("looks") else null
	var xp: Dictionary = m["xp"]
	xp_bar.min_value = int(xp["from"])
	xp_bar.max_value = maxi(int(xp["to"]), int(xp["from"]) + 1)
	xp_bar.value = int(xp["xp"]) if int(xp["to"]) >= 0 else xp_bar.max_value
	xp_label.text = xp["text"]
	prev_button.visible = GameState.player_order.size() > 1
	next_button.visible = prev_button.visible
	rest_button.visible = m["mine"]
	rest_button.disabled = m["long_rest"] != ""
	rest_button.tooltip_text = m["long_rest"] if m["long_rest"] != "" else "A long rest brings back all HP, Hit Point Dice and spell slots: once per level of the deep, at the landing or by the stairs down; something may come out of the dark."
	for c in strip.get_children():
		strip.remove_child(c)
		c.queue_free()
	for col in columns:
		for c in col.get_children():
			col.remove_child(c)
			c.queue_free()
	_cards.clear()
	use_buttons.clear()
	_abilities_strip(m)
	_attacks_card(m, 0)
	_spells_card(m, 0)
	if m["spells"].is_empty() and m["features"].size() > FEATURES_IN_COLUMN:
		# no spells: the first features beside the attacks, the rest in the middle column
		_features_card(m, 0, m["features"].slice(0, m["features"].size() - FEATURES_IN_COLUMN), "Features")
		_features_card(m, 1, m["features"].slice(m["features"].size() - FEATURES_IN_COLUMN), "More features")
	else:
		_features_card(m, 1, m["features"], "Features")
	_inventory_card(m, 2)
	_skills_card(m, 2)
	_status_line(m)
	if m["mine"]:
		use_buttons.append(rest_button)   # after the potions: the sheet opens on a Use
	_fit()
	_queue_balance()
	if focus_index >= 0:
		var usable := use_buttons.filter(func(b): return not b.disabled)
		if not usable.is_empty():
			usable[mini(focus_index, usable.size() - 1)].grab_focus.call_deferred()
		else:
			close_button.grab_focus.call_deferred()


func _card(heading: String, col: int) -> VBoxContainer:
	var c := PanelContainer.new()
	c.theme_type_variation = "Card"
	c.set_meta("column", col)
	columns[col].add_child(c)
	_cards.append(c)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	c.add_child(box)
	label(box, heading, "Subheading")
	return box


func _pair(parent: Control, left: String, right: String, left_variation: String = "", tip: String = "") -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := label(row, left, left_variation)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var r := label(row, right, left_variation)
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if right.length() > 18:   # a long value ("6500 XP (the highest level played)") wraps beside its name, never the name letter by letter
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.size_flags_stretch_ratio = 1.6
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if tip != "":
		for c in [l, r]:
			c.tooltip_text = tip
			c.mouse_filter = Control.MOUSE_FILTER_PASS
	return row


## The numbers that matter most as one strip of tiles: the six abilities (score and modifier
## large, the save under it, ● proficient), the Proficiency Bonus, then Armor Class, Hit
## Points (and Hit Point Dice), Initiative and Speed.
func _abilities_strip(m: Dictionary) -> void:
	for a in m["abilities"]:
		var sv: Dictionary = m["saves"][a["id"]]
		_tile(str(a["id"]).to_upper(), "%d %+d" % [a["score"], a["mod"]], "save %+d%s" % [sv["bonus"], " ●" if sv["proficient"] else ""],
			"%s %d: modifier %+d; saving throw %+d%s." % [a["name"], a["score"], a["mod"], sv["bonus"], " (proficient: + Proficiency Bonus)" if sv["proficient"] else ""])
	_tile("PROF", "%+d" % m["proficiency"], "● saves", "Your Proficiency Bonus: added to trained skills, proficient saves and attacks.")
	var d := {}
	for pair in m["defence"]:
		d[pair[0]] = pair[1]
	_tile("AC", str(d.get("Armor Class", "")), "armor", "Armor Class: what a foe's attack roll must reach to hit you.")
	_tile("HP", str(d.get("Hit Points", "")), "dice %s" % str(d.get("Hit Point Dice", "")).get_slice(" (", 0).replace(" of ", "/"),
		"Hit Points %s; Hit Point Dice %s (spent on a short rest)." % [d.get("Hit Points", ""), d.get("Hit Point Dice", "")])
	_tile("INIT", str(d.get("Initiative", "")), "initiative", "Initiative: added to your roll for the turn order.")
	_tile("SPEED", str(d.get("Speed", "")).get_slice(" (", 0), str(d.get("Speed", "")).get_slice(" (", 1).trim_suffix(")"), "Speed: how far you move on your turn.")


func _tile(cap: String, big: String, small: String, tip: String) -> void:
	var t := PanelContainer.new()
	t.theme_type_variation = "Card"
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.tooltip_text = tip
	strip.add_child(t)
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", 0)
	t.add_child(b)
	for pair in [[cap, "Caption"], [big, "BannerLabel"], [small, "Caption"]]:
		var l := label(b, pair[0], pair[1])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


## What the strip doesn't show: resistances and conditions (each condition's rule in its tooltip).
const IN_STRIP := ["Armor Class", "Hit Points", "Hit Point Dice", "Speed", "Initiative", "Experience"]


## What the strip doesn't show, in one line under the name: the hero's state (dying, stable),
## resistances and each condition with how long it lasts (their rules in the tooltip).
func _status_line(m: Dictionary) -> void:
	var bits: Array = []
	for pair in m["defence"]:
		if pair[0] in IN_STRIP:
			continue
		match str(pair[0]):
			"Condition": bits.append(str(pair[1]).capitalize())
			"Resistance": bits.append("Resists %s" % pair[1])
			_: bits.append("%s (%s)" % [pair[0], pair[1]])
	status_label.text = " · ".join(bits)
	status_label.visible = not bits.is_empty()
	status_label.tooltip_text = "\n".join(m.get("conditions", []))
	status_label.mouse_filter = Control.MOUSE_FILTER_PASS


func _attacks_card(m: Dictionary, col: int) -> void:
	var box := _card("Attacks", col)
	for a in m["attacks"]:
		_pair(box, a["name"], a["odds"], "", a["detail"])
		var short := str(a["detail"]).get_slice(";", 0).get_slice(" (", 0)   # the whole line in the tooltip
		var l := note(box, short)
		l.tooltip_text = a["detail"]
		l.mouse_filter = Control.MOUSE_FILTER_PASS


func _features_card(_m: Dictionary, col: int, list: Array, heading: String) -> void:
	var box := _card(heading, col)
	box.get_parent().set_meta("features", true)
	for f in list:
		var text := str(f)
		var name := text.get_slice(":", 0) if ":" in text else text
		var rest := text.substr(name.length() + 1).strip_edges() if ":" in text else ""
		var r := RichTextLabel.new()
		r.bbcode_enabled = true
		r.fit_content = true
		r.scroll_active = false
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r.focus_mode = Control.FOCUS_NONE
		r.theme_type_variation = UiTheme.variation("secondary", true)
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.text = "[color=#%s][b]%s[/b][/color]%s" % [UiTheme.INK.to_html(false), name.replace("[", "[lb]"), (": " + rest.replace("[", "[lb]")) if rest != "" else ""]
		r.tooltip_text = text
		box.add_child(r)


## 0.10.0: once laid out (a frame after a refresh or a resize), a features card that makes the
## sheet taller than its room (Open Sans is wider than Atkinson Hyperlegible; the newer species
## have more lines) gives its last features to a "More features" card in the shortest other
## column, one at a time, while that column still fits. One column (a narrow window at
## a big scale) scrolls instead.
func _queue_balance() -> void:
	_balance_turn += 1
	var turn := _balance_turn
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if turn == _balance_turn and is_inside_tree() and visible:
		_balance()


func _balance() -> void:
	if not columns[COLUMNS - 1].visible:
		return
	var over := body.get_combined_minimum_size().y - scroll.size.y
	if over <= 0.5:
		return
	var tallest := 0
	for i in COLUMNS:
		if columns[i].get_combined_minimum_size().y > columns[tallest].get_combined_minimum_size().y:
			tallest = i
	var card: Control = null
	for c in columns[tallest].get_children():
		if c.has_meta("features"):
			card = c
	if card == null:
		return
	var box: VBoxContainer = card.get_child(0)
	var items: Array = box.get_children().filter(func(n): return n is RichTextLabel)
	var target := -1
	for i in COLUMNS:
		if i != tallest and (target < 0 or columns[i].get_combined_minimum_size().y < columns[target].get_combined_minimum_size().y):
			target = i
	var sep := float(box.get_theme_constant("separation"))
	var col_sep := float(columns[target].get_theme_constant("separation"))
	var head := card.get_combined_minimum_size().y
	for r in items:
		head -= (r as Control).get_combined_minimum_size().y + sep
	var others := body.get_combined_minimum_size().y - columns[tallest].get_combined_minimum_size().y
	var room := scroll.size.y - others   # how tall a column may stand
	var low := columns[target].get_combined_minimum_size().y + col_sep + head
	var moving: Array = []
	for i in range(items.size() - 1, 0, -1):   # the first feature always stays
		if over <= 0.5:
			break
		var hgt: float = (items[i] as Control).get_combined_minimum_size().y + sep
		if low + hgt > room:
			break
		moving.push_front(items[i])
		low += hgt
		over -= hgt
	if moving.is_empty():
		return
	var more := _card("More features", target)
	for r in moving:
		r.reparent(more, false)


## A caster's spells (0.8.0): slots, the save DC and attack, Concentration, then each spell's
## name and level (its numbers in the tooltip).
func _spells_card(m: Dictionary, col: int) -> void:
	if m["spells"].is_empty():
		return
	var sp: Dictionary = m["spells"]
	var box := _card("Spells", col)
	_pair(box, "Spell slots", sp["slots"])
	_pair(box, "Save DC, attack", "%d, %+d" % [sp["dc"], sp["attack"]])
	if sp["concentration"] != "":
		note(box, "Concentrating on %s" % sp["concentration"], "Body")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("v_separation", 0)
	box.add_child(grid)
	for e in sp["items"]:
		var l := label(grid, "%s  · %s" % [e["name"], e["level"]], "Note")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.tooltip_text = e["tip"]
		l.mouse_filter = Control.MOUSE_FILTER_PASS


## Skills in two columns, the trained ones first (body), the rest after (secondary).
func _skills_card(m: Dictionary, col: int) -> void:
	var box := _card("Skills", col)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 0)
	box.add_child(grid)
	var ordered: Array = m["skills"].filter(func(s): return s["trained"]) + m["skills"].filter(func(s): return not s["trained"])
	for s in ordered:
		var mark := " ◆" if s["expert"] else (" ●" if s["trained"] else "")
		var row := _pair(grid, str(s["name"]).get_slice(" (", 0) + mark, "%+d" % s["bonus"], "" if s["trained"] else "Note",
			"%s: %+d%s" % [s["name"], s["bonus"], " (expert: twice your Proficiency Bonus)" if s["expert"] else (" (trained: + Proficiency Bonus)" if s["trained"] else "")])
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note(box, "● trained (+ Proficiency Bonus) · ◆ expert (twice that)", "Caption")


func _inventory_card(m: Dictionary, col: int) -> void:
	var box := _card("Carried", col)
	# 0.11.0 T3: the purse on the heading's line, as gold (the five coins on hover)
	var head: Label = box.get_child(0)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	box.add_child(top)
	box.move_child(top, 0)
	head.reparent(top, false)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var coin := TextureRect.new()
	coin.texture = InventoryPanel.coin_texture(32)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.mouse_filter = Control.MOUSE_FILTER_PASS
	coin.custom_minimum_size = Vector2(16, 16) * ui_scale
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin.tooltip_text = Shop.coins_text(int(m["gold_cp"]))
	top.add_child(coin)
	purse_label = label(top, "Purse: %s" % Shop.gold_text(int(m["gold_cp"])))
	purse_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	purse_label.mouse_filter = Control.MOUSE_FILTER_PASS
	purse_label.tooltip_text = coin.tooltip_text
	if m["inventory"].is_empty():
		note(box, "Nothing yet.")
	# the things you'd use first (potions), then the rest, at most CARRIED_ROWS: the whole pack
	# is the Inventory's (so the sheet still fits 1280x720 with a full pack)
	var shown: Array = m["inventory"].filter(func(e): return e["usable"]) + m["inventory"].filter(func(e): return not e["usable"])
	var more := maxi(0, shown.size() - CARRIED_ROWS)
	shown = shown.slice(0, CARRIED_ROWS)
	for it in shown:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		box.add_child(row)
		var pic := TextureRect.new()   # 0.11.0 T3: the item's icon (T5's, or a stand-in square)
		pic.texture = InventoryPanel.icon(str(it.get("key", "")), str(it.get("category", "")))
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.custom_minimum_size = Vector2(18, 18) * ui_scale
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pic)
		var l := label(row, it["name"])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if it["usable"] and m["mine"]:
			var b := button(row, it["use_label"], func(): use_requested.emit(hero_id, int(it["index"]), str(it["target"])), "Small")
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			b.disabled = it["why_not"] != ""
			b.tooltip_text = it["why_not"]
			use_buttons.append(b)
			if it["why_not"] != "":
				l.tooltip_text = it["why_not"]
				l.mouse_filter = Control.MOUSE_FILTER_PASS
				note(box, it["why_not"], "Caption")
	if more > 0:
		var rest := note(box, "…and %d more in the Inventory (%s)." % [more, Hints.keys_for("inventory").get_slice(" ", 0) if InputMap.has_action("inventory") else "O"], "Caption")
		rest.tooltip_text = ", ".join(m["inventory"].slice(0).map(func(e): return str(e["name"])))
		rest.mouse_filter = Control.MOUSE_FILTER_PASS


# --- the numbers ----------------------------------------------------------------------

## Everything the sheet shows, from the hero and the rules (no nodes; tests read it):
## {title, subtitle, mine, proficiency, abilities: [{id, name, score, mod}], defence:
## [[label, value]], attacks: [{name, odds, detail, bonus, damage}], skills: [{id, name,
## ability, bonus, trained, expert}], features: [String], inventory: [{index (of the
## first of its kind in the hero's inventory), item, count, name (the world's words),
## usable, use_label, target (a dying ally next to the hero, who gets it), why_not}]}.
func model(h: Dictionary) -> Dictionary:
	var level := int(h.get("level", 1))
	var prof := Rules.proficiency_bonus(level)
	var sp: GameData.SpeciesSpec = GameData.species_of(str(h.get("species", "")))
	var bg: GameData.BackgroundSpec = GameData.background_of(str(h.get("background", "")))
	var cls: GameData.HeroClass = GameData.classes.get(str(h.get("class_id", "")))
	var feet := GameData.heroes.feet_per_square
	var out := {"title": "%s  ·  Level %d %s" % [h["name"], level, Character.title(h)],
		"subtitle": ("Background: %s" % bg.name if bg else "") + ("  ·  " + cls.note if cls and cls.note != "" else ""),
		"mine": is_mine.call(str(h["id"])), "proficiency": prof,
		"looks": Looks.sentence(h["looks"], sp.name if sp else "") if typeof(h.get("looks")) == TYPE_DICTIONARY else ""}
	var abilities: Array = []
	for a in Rules.ABILITIES:
		var score := int(h["abilities"][a])
		abilities.append({"id": a, "name": Rules.ABILITY_NAMES[a], "score": score, "mod": Rules.ability_modifier(score)})
	out["abilities"] = abilities
	# saving throws (0.8.0 T1): the ability modifier, plus the Proficiency Bonus for the class's two
	var saves := {}
	for a in Rules.ABILITIES:
		saves[a] = {"bonus": Resolve.save_modifier(GameState, h, a), "proficient": a in h.get("save_proficiencies", [])}
	out["saves"] = saves
	var hd_max := level * GameData.heroes.hit_dice_per_level
	var defence: Array = [
		["Armor Class", str(int(h["ac"]))],
		["Hit Points", "%d / %d" % [maxi(0, int(h["hp"])), int(h["max_hp"])]],
		["Hit Point Dice", "%d of %d (d%d)" % [int(h.get("hit_dice", 0)), hd_max, int(h.get("hit_die", 8))]],
		["Speed", "%d ft (%d squares)" % [int(h.get("speed", 6)) * feet, int(h.get("speed", 6))]],
		["Initiative", "%+d" % Character.initiative_bonus(h)],
	]
	var next := Character.next_level_xp(h)
	var from := Character.xp_for_level(level)
	out["xp"] = {"xp": int(h.get("xp", 0)), "from": from, "to": next,
		"text": ("%d / %d XP to level %d" % [int(h.get("xp", 0)), next, level + 1]) if next >= 0 else "%d XP: the highest level played" % int(h.get("xp", 0))}
	defence.append(["Experience", ("%d of %d XP for level %d" % [int(h.get("xp", 0)), next, level + 1]) if next >= 0 else "%d XP (the highest level played)" % int(h.get("xp", 0))])
	var cond := GameState.hero_condition(h)
	if cond != "ok":
		defence.append(["Condition", cond])
	if not h.get("resistances", []).is_empty():
		defence.append(["Resistance", ", ".join(h["resistances"])])
	for d in Conditions.describe(GameState, h):   # each condition, how long, and its rule (0.8.0 T1)
		defence.append([str(d["name"]), str(d["until"]) if str(d["until"]) != "" else "until it ends"])
	out["conditions"] = Conditions.describe(GameState, h).map(func(d): return "%s: %s" % [d["name"], d["rule"]])
	out["defence"] = defence
	var attacks: Array = [{"name": _cap(str(h["weapon"])),
		"odds": "%+d to hit" % int(h["attack_bonus"]), "bonus": int(h["attack_bonus"]), "damage": str(h["damage"]),
		"detail": "Melee: %s%s damage; walk into a foe (or click it) to strike" % [h["damage"], (" " + str(h["damage_type"])) if str(h.get("damage_type", "")) != "" else ""]}]
	var opt := Character.ranged_option(h)
	if not opt.is_empty():
		var reach := "%d ft" % int(opt["normal_ft"]) if int(opt["normal_ft"]) == int(opt["long_ft"]) else "%d/%d ft" % [opt["normal_ft"], opt["long_ft"]]
		var damage := "%s%s" % [opt["damage"], (" " + str(opt["damage_type"])) if str(opt["damage_type"]) != "" else ""]
		if str(opt["kind"]) == "save":
			attacks.append({"name": _cap(str(opt["name"])), "odds": "DC %d %s save" % [opt["dc"], Rules.ABILITY_NAMES.get(str(opt["save"]), "Dexterity")],
				"bonus": int(opt["dc"]), "damage": str(opt["damage"]), "detail": "Cantrip, %s: %s damage on a failed save (%s to aim)" % [reach, damage, Hints.keys_for("fire").get_slice(" ", 0)]})
		else:
			attacks.append({"name": _cap(str(opt["name"])), "odds": "%+d to hit" % int(opt["bonus"]), "bonus": int(opt["bonus"]), "damage": str(opt["damage"]),
				"detail": "%s, %s: %s damage (%s to aim)" % ["Ranged" if str(opt["kind"]) == "weapon" else "Spell attack", reach, damage, Hints.keys_for("fire").get_slice(" ", 0)]})
	out["attacks"] = attacks
	var skills: Array = []
	var ids: Array = GameData.skills.keys()
	ids.sort_custom(func(x, y): return GameData.skills[x].name < GameData.skills[y].name)
	for s in ids:
		var spec: GameData.SkillSpec = GameData.skills[s]
		skills.append({"id": s, "name": "%s (%s)" % [spec.name, spec.ability.capitalize()], "ability": spec.ability,
			"bonus": Rules.check_modifier(h, spec.ability, s), "trained": s in h.get("skills", []), "expert": s in h.get("expertise", [])})
	out["skills"] = skills
	var features: Array = []
	var key1 := Hints.keys_for("class_action").get_slice(" ", 0)
	var key2 := Hints.keys_for("class_action_2").get_slice(" ", 0)
	var sneak := Character.sneak_attack_dice(h)
	if sneak != "":
		features.append("Sneak Attack: +%s once a turn with a finesse or ranged weapon, with Advantage or when an ally stands next to the target" % sneak)
	if Character.second_wind_max(h) > 0:
		features.append("Second Wind: %d of %d left; a bonus action, regain %s + %d HP (%s)" % [int(h.get("second_wind", 0)), Character.second_wind_max(h),
			Character.second_wind_dice(h), level, key1])
	features.append_array(level_features(h, key1, key2))
	features.append_array(Traits.sheet_lines(h))   # 0.8.0 T3: Fighting Style, Weapon Mastery, Divine Order, Channel Divinity
	if GameState.has_thieves_tools(h):
		var tc := GameState.tool_check(h)
		features.append("%s: pick locks and make traps safe, %+d%s (walk into the door)" % [GameData.thieves_tools.name, int(tc["modifier"]),
			", with Advantage (%s)" % GameData.skill(GameData.thieves_tools.skill).name if int(tc["mode"]) > 0 else ""])
	if Character.is_lucky(h):
		features.append("Luck: a natural 1 on a d20 is rolled again, once")
	if sp and sp.hp_per_level > 0:
		features.append("Toughness: +%d HP a level" % sp.hp_per_level)
	features.append_array(SpeciesTraits.sheet_lines(h))   # 0.9.0: Gnome, Goliath, Orc traits; what isn't played
	for f in Character._feats_of(h):
		features.append("Feat: %s" % f.name)
	if features.is_empty():
		features.append("Nothing special yet: levels bring more")
	out["features"] = features
	var inventory: Array = []
	var ally := GameState.dying_ally_next_to(h["pos"])
	var by_name := {}   # the same thing twice is one line: "A potion of healing  ×2"
	var inv: Array = Inventory.stacks(h)   # 0.11.0 T2: stacks {key, n}
	for i in inv.size():
		var st: Dictionary = inv[i]
		var item := str(st["key"])
		if by_name.has(item) and not Inventory.unique(item):
			by_name[item]["count"] += int(st.get("n", 1))
			continue
		var it := GameData.item(item)   # 0.11.0 T3: the Carried card's category and rarity colour
		var heal := str(Inventory.magic(item).get("use", {}).get("kind", "")) == "heal"
		var entry := {"index": i, "key": item, "item": item, "count": int(st.get("n", 1)), "name": _cap(Inventory.display_name(GameState, st)),
			"category": str(it.get("category", "")), "rarity": str(it.get("rarity", "mundane")),
			"usable": heal, "use_label": "Use", "target": "", "why_not": ""}
		by_name[item] = entry
		if heal:
			if ally != "":
				entry["use_label"] = "Give to %s" % GameState.players[ally]["name"]
				entry["target"] = ally
			entry["why_not"] = _why_not(h, ally)
		inventory.append(entry)
	for entry in inventory:
		if int(entry["count"]) > 1:
			entry["name"] += "  ×%d" % int(entry["count"])
	out["gold_cp"] = Inventory.gold(h)
	out["inventory"] = inventory
	out["spells"] = {}
	if Spellcasting.is_caster(h):
		var sum := Spellcasting.summary(h)
		var list: Array = []
		var items: Array = []
		for id in Spellcasting.known(h):
			list.append(Spellcasting.describe(h, id))
			var spec := GameData.spell(id)
			items.append({"id": id, "name": spec.name, "level": "cantrip" if spec.level == 0 else "level %d" % spec.level, "tip": Spellcasting.describe(h, id)})
		out["spells"] = {"slots": sum["slots"], "concentration": sum["concentration"], "dc": Spellcasting.save_dc(h), "attack": Spellcasting.attack_bonus(h), "list": list, "items": items}
	out["long_rest"] = Spellcasting.long_rest_problem(GameState) if GameState.dungeon != null else "No delve yet."
	return out


## The class features of levels 2-5 the hero has and the engine plays, in words, with
## uses left and keys (docs/DATA.md, Levels). Second Wind and Sneak Attack are listed above.
static func level_features(h: Dictionary, key1: String, key2: String) -> Array:
	var out: Array = []
	if Character.has_feature(h, "action_surge"):
		out.append("Action Surge: %d of %d left; one more action this turn, back on a short rest (%s)" % [int(h.get("action_surge", 0)), Character.action_surge_max(h), key2])
	if Character.has_feature(h, "improved_critical"):
		out.append("Improved Critical: weapon attacks crit on a %d-20" % Character.crit_on(h))
	if Character.has_feature(h, "remarkable_athlete"):
		out.append("Remarkable Athlete: Advantage on Initiative")
	if Character.has_feature(h, "extra_attack"):
		out.append("Extra Attack: %d attacks when you take the Attack action; you may move between them" % Character.attacks_per_action(h))
	if Character.has_feature(h, "cunning_action"):
		out.append("Cunning Action: Dash (%s) or Disengage (%s) as a bonus action" % [key2, Hints.keys_for("disengage").get_slice(" ", 0)])
	if Character.has_feature(h, "steady_aim"):
		out.append("Steady Aim: a bonus action before you move, Advantage on your next attack (%s)" % key1)
	if Character.has_feature(h, "uncanny_dodge"):
		out.append("Uncanny Dodge: your Reaction halves a hit's damage")
	if Character.has_feature(h, "divine_spark"):
		var f := Character.feature("divine_spark")
		out.append("Divine Spark: %d of %d Channel Divinity left; heal %s + Wis within %d ft, or a foe saves against radiant (%s)" % [int(h.get("channel_divinity", 0)),
			Character.channel_divinity_max(h), f.dice, f.range, key1])
	if Character.has_feature(h, "scholar"):
		var picked: Array = Character.feature("scholar").skills.filter(func(sk): return sk in h.get("expertise", []))
		out.append("Scholar: Expertise in %s" % (", ".join(picked.map(func(sk): return GameData.skill(sk).name)) if not picked.is_empty() else "a study"))
	if Character.has_feature(h, "potent_cantrip"):
		out.append("Potent Cantrip: a cantrip that misses or is saved against still deals half")
	return out


## Why the hero can't use a potion now, in words, or "". The host checks again.
static func _why_not(h: Dictionary, ally: String) -> String:
	if int(h["hp"]) <= 0:
		return "Unconscious: can't act."
	if GameState.mode == "combat" and GameState.current_actor() != str(h["id"]):
		return "Only on %s's turn in a fight." % h["name"]
	if GameState.mode == "combat" and not h.get("has_bonus_action", true):
		return "Bonus action already used this turn."
	if ally == "" and int(h["hp"]) >= int(h["max_hp"]):
		return "Not hurt."
	return ""


static func _cap(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1) if s != "" else s
