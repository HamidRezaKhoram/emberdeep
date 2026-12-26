class_name EndScreen
extends UiScreen
## The end of a delve, won or lost (0.10.0 T1, ROADMAP "End-of-run screen"), in the 0.9.0
## style (UiTheme styles, the Card and Banner panels, HeroCard's tiles): what happened, from
## the `delve_over` event alone (every number is RunStats', counted from the event stream, so
## each peer shows the same page). View only: it sends no intent; main.gd answers its signals.
##
##   heading       "The delve is won" / "The party has fallen", and the world, seed, run length
##                 and how deep the party came
##   closing       the GM's closing paragraph when one arrives (set_closing()), else the world's
##                 offline line (the event's `closing`)
##   tiles         rooms, fights, rounds, creatures felled, the threat clock, secrets known
##   heroes        one row per hero: level, dealt, taken, critical hits, natural 1s, downs,
##                 potions, spells; a title earned; the fallen marked
##   lines         creatures felled by kind, who got whom back up, the omens, the fallen
##   buttons       New delve (the same party), Change heroes, Title; a caption with where the
##                 chronicle page was saved
##
## Keys: Enter/A presses the focused button (New delve first); the buttons take pad focus.

signal new_delve_requested
signal change_heroes_requested
signal title_requested

const COLUMNS := [["level", "Lvl"], ["dealt", "Dealt"], ["taken", "Taken"], ["crits", "Crits"], ["ones", "1s"],
	["downs", "Downs"], ["potions", "Potions"], ["spells", "Spells"]]

var heading: Label
var where_line: Label
var closing_label: RichTextLabel
var closing_by: Label
var tiles := {}            # key -> value Label
var heroes_grid: GridContainer
var lines_box: VBoxContainer
var new_button: Button
var change_button: Button
var title_button: Button
var saved_label: Label
var host_note: Label
var event: Dictionary = {}   # the delve_over event shown
var closing := ""            # the closing paragraph shown
var gm_closing := false      # true once the GM's own paragraph replaced the offline line
var _scroll: ScrollContainer
var _panel: PanelContainer


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = UiTheme.DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	_panel = panel
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	sized(outer, Vector2(820, 0))
	panel.add_child(outer)
	heading = label(outer, "", "TitleSmall")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	where_line = label(outer, "", "Note")
	where_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL   # _fit(): the card is the window's height, the numbers take the rest
	_scroll.custom_minimum_size = Vector2(0, 120)
	outer.add_child(_scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	_scroll.add_child(body)
	var story := PanelContainer.new()
	story.theme_type_variation = "Card"
	body.add_child(story)
	var sbox := VBoxContainer.new()
	story.add_child(sbox)
	closing_label = RichTextLabel.new()
	closing_label.bbcode_enabled = false
	closing_label.fit_content = true
	closing_label.scroll_active = false
	closing_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	closing_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.apply_label(closing_label, "story")
	sbox.add_child(closing_label)
	closing_by = label(sbox, "", "Caption")
	closing_by.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	body.add_child(row)
	for pair in [["rooms", "Rooms"], ["fights", "Fights"], ["rounds", "Rounds"], ["felled", "Felled"], ["threat", "Threat"], ["secrets", "Secrets"]]:
		var tile := PanelContainer.new()
		tile.theme_type_variation = "Banner"
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(tile)
		var tb := VBoxContainer.new()
		tb.add_theme_constant_override("separation", 0)
		tile.add_child(tb)
		var cap := label(tb, pair[1], "Caption")
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var v := label(tb, "", "BannerLabel")
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tiles[pair[0]] = v
	var party := PanelContainer.new()
	party.theme_type_variation = "Card"
	body.add_child(party)
	var pbox := VBoxContainer.new()
	party.add_child(pbox)
	label(pbox, "The party", "Subheading")
	heroes_grid = GridContainer.new()
	heroes_grid.columns = COLUMNS.size() + 1
	heroes_grid.add_theme_constant_override("h_separation", 14)
	heroes_grid.add_theme_constant_override("v_separation", 4)
	pbox.add_child(heroes_grid)
	lines_box = VBoxContainer.new()
	lines_box.add_theme_constant_override("separation", 4)
	body.add_child(lines_box)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	outer.add_child(buttons)
	new_button = button(buttons, "New delve", func(): new_delve_requested.emit(), "LargePrimary")
	change_button = button(buttons, "Change heroes", func(): change_heroes_requested.emit(), "Large")
	title_button = button(buttons, "Title", func(): title_requested.emit(), "Large")
	for b in [new_button, change_button, title_button]:
		sized(b, Vector2(200, 48))
	host_note = label(outer, "", "Caption")
	host_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	saved_label = label(outer, "", "Caption")
	saved_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	saved_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS   # never wider than the card
	saved_label.mouse_filter = Control.MOUSE_FILTER_PASS   # its tooltip: the whole path
	visible = false


func set_ui_scale(s: float) -> void:
	super(s)
	_fit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_fit()


## The numbers scroll in what the window leaves under the heading and above the buttons.
func _fit() -> void:
	if _scroll == null:
		return
	var h := size.y if size.y > 0 else 720.0
	_panel.custom_minimum_size.y = maxf(0.0, h - 40.0 * ui_scale)
	_scroll.custom_minimum_size.y = 120.0 * ui_scale


## Shows the delve_over event `ev`. `authority`: this machine may start the next delve (the
## host, or a local game); a friend's page says the host starts it.
func show_delve(ev: Dictionary, authority: bool = true) -> void:
	event = ev
	gm_closing = false
	var won := bool(ev.get("won", false))
	heading.text = "The delve is won" if won else "The party has fallen"
	heading.add_theme_color_override("font_color", UiTheme.CANDLE if won else Palette.meaning("hp_bloodied").lightened(0.35))
	var length := str(Run.LENGTH_NAMES.get(str(ev.get("run_length", "")), str(ev.get("run_length", ""))))
	var diff := str(ev.get("difficulty", "")).left(80)   # 0.10.0 T4: the delve's difficulty (Difficulty.describe)
	where_line.text = "%s  ·  seed %d  ·  %s run%s  ·  level %d of %d%s" % [ev.get("world_name", ""), int(ev.get("seed", 0)), length,
		("  ·  %s" % diff) if diff != "" else "", int(ev.get("level", 1)), int(ev.get("levels_total", 0)), ("  ·  the %s fell" % ev["lair"]) if won and str(ev.get("lair", "")) != "" else ""]
	_set_closing_text(str(ev.get("closing", "")), false)
	var st: Dictionary = ev.get("stats", {})
	tiles["rooms"].text = str(int(st.get("rooms", 0)))
	tiles["fights"].text = str(int(st.get("fights", 0)))
	tiles["rounds"].text = str(int(st.get("rounds", 0)))
	tiles["felled"].text = str(int(st.get("felled_total", 0)))
	tiles["threat"].text = "%d / %d" % [int(st.get("threat", 0)), int(st.get("threat_of", 0))] if int(st.get("threat_of", 0)) > 0 else "-"
	tiles["secrets"].text = "%d / %d" % [int(st.get("secrets", 0)), int(st.get("secrets_of", 0))] if int(st.get("secrets_of", 0)) > 0 else "-"
	_fill_heroes(ev, st)
	_fill_lines(ev, st)
	new_button.disabled = not authority
	change_button.disabled = not authority
	new_button.tooltip_text = "" if authority else "The host starts the next delve."
	host_note.text = "" if authority else "The host starts the next delve; you'll come back with them."
	host_note.visible = not authority
	saved_label.text = ""
	visible = true
	_scroll.scroll_vertical = 0
	focus_first([new_button, title_button])


## The GM's closing paragraph (the first GM line after delve_over, main.gd passes it on). The
## offline storyteller's idle turn is not one: it is ignored, and the world's line stays.
func set_closing(text: String) -> void:
	var t := text.strip_edges()
	if t == "" or gm_closing or t.ends_with(OfflineProvider.HINT):
		return
	_set_closing_text(t, true)


func _set_closing_text(t: String, by_gm: bool) -> void:
	closing = t
	gm_closing = by_gm
	closing_label.text = t
	closing_label.visible = t != ""
	closing_by.text = "the game master" if by_gm else ""
	closing_by.visible = by_gm


func set_saved(path: String) -> void:
	saved_label.text = ("Kept in the chronicle: %s" % path.get_file()) if path != "" else ""
	saved_label.tooltip_text = ProjectSettings.globalize_path(path) if path != "" else ""


func _fill_heroes(ev: Dictionary, st: Dictionary) -> void:
	for c in heroes_grid.get_children():
		heroes_grid.remove_child(c)
		c.queue_free()
	label(heroes_grid, "", "Caption")
	for col in COLUMNS:
		var h := label(heroes_grid, col[1], "Caption")
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for h in ev.get("heroes", []):
		var id := str(h.get("id", ""))
		var title := str(h.get("earned", "")) if str(h.get("earned", "")) != "" else str(h.get("title", ""))
		var name_cell := VBoxContainer.new()
		name_cell.add_theme_constant_override("separation", 0)
		name_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heroes_grid.add_child(name_cell)
		var n := label(name_cell, str(h.get("name", "")) + (" the " + title if title != "" else ""), "Body")
		n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if not h.get("alive", true):
			n.add_theme_color_override("font_color", UiTheme.MUTED)
		var sub := "%s %s" % [str(h.get("species", "")).capitalize(), h.get("class", "")]
		if not h.get("alive", true):
			sub += "  ·  fallen"
		elif str(h.get("earned", "")) != "":
			sub += "  ·  title earned"
		label(name_cell, sub, "Caption")
		for col in COLUMNS:
			var v := 0
			if col[0] == "level":
				v = int(h.get("level", 1))
			else:
				v = int(st.get(col[0], {}).get(id, 0))
			var cell := label(heroes_grid, str(v), "Body")
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _fill_lines(ev: Dictionary, st: Dictionary) -> void:
	for c in lines_box.get_children():
		lines_box.remove_child(c)
		c.queue_free()
	var names := {}
	for h in ev.get("heroes", []):
		names[str(h.get("id", ""))] = str(h.get("name", ""))
	var felled: Array = []
	var kinds: Array = st.get("felled", {}).keys()
	kinds.sort_custom(func(a, b): return int(st["felled"][a]) > int(st["felled"][b]) or (int(st["felled"][a]) == int(st["felled"][b]) and str(a) < str(b)))
	for k in kinds:
		felled.append("%s x%d" % [str(st.get("felled_names", {}).get(k, k)), int(st["felled"][k])])
	_line("Felled", ", ".join(felled) if not felled.is_empty() else "nothing")
	_hoard(ev)
	var ups: Array = []
	var times := {}   # "by>whom" -> how many times, in the order first seen
	for pair in st.get("revives", []):
		var k := "%s>%s" % [pair[0], pair[1]]
		times[k] = int(times.get(k, 0)) + 1
	for k in times:
		var ids: PackedStringArray = str(k).split(">")
		var by := str(names.get(ids[0], ids[0]))
		var who := str(names.get(ids[1], ids[1]))
		var line := ("%s got up on their own" % who) if ids[0] == ids[1] else ("%s got %s up" % [by, who])
		ups.append(line + (" (%d times)" % times[k] if int(times[k]) > 1 else ""))
	if not ups.is_empty():
		_line("Back on their feet", "; ".join(ups))
	var spells: Array = []
	for s in st.get("spell_kinds", {}):
		spells.append("%s x%d" % [s, int(st["spell_kinds"][s])])
	if not spells.is_empty():
		_line("Spells", ", ".join(spells))
	if not st.get("portents", []).is_empty():
		_line("Omens", "  ".join(st["portents"]))
	if not st.get("fallen", []).is_empty():
		_line("The fallen", ", ".join(st["fallen"].map(func(id): return names.get(str(id), str(id)))))


## The lair's hoard (0.11.0 T4: the delve_over event's `hoard`, Loot.hoard_facts()), when the
## lair was opened: what lay there, its rarity, and what the party left behind.
func _hoard(ev: Dictionary) -> void:
	var hoard = ev.get("hoard", [])
	if typeof(hoard) == TYPE_ARRAY and not hoard.is_empty():
		_line("The hoard", Loot.hoard_line(hoard.filter(func(h): return typeof(h) == TYPE_DICTIONARY).slice(0, 12)))


func _line(what: String, text: String) -> void:
	var l := RichTextLabel.new()
	l.bbcode_enabled = false
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.apply_label(l, "body")
	l.text = "%s:  %s" % [what, text]
	lines_box.add_child(l)


## What the page says, as plain text (tests, the bots).
func text() -> String:
	var out: Array = [heading.text, where_line.text, closing]
	for k in tiles:
		out.append("%s %s" % [k, tiles[k].text])
	for c in lines_box.get_children():
		out.append((c as RichTextLabel).text)
	return "\n".join(out)


func _unhandled_input(event_: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if UiScreen.is_back(event_):
		get_viewport().set_input_as_handled()   # the page stays until a button is chosen
