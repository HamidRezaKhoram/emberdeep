class_name SpellBar
extends PanelContainer
## The spell bar (roadmap 0.8.0 T4): the acting hero's spells along the bottom of the map
## area, one slot per number key (1-9), with its key's picture, its name, its level and
## whether it can be cast now (dimmed with the reason in its tooltip when not), and under
## them the spell slots left as pips per level and what the hero concentrates on. Hovering a
## slot shows its numbers (SpellUi.numbers_line) and a tiny picture of its area
## (AreaPreview.draw_mini); a click picks it (`picked`), as its key does; main.gd opens the
## cast mode. Hidden for heroes with no spells. View only (DESIGN_NOTES B4: show the odds).
##
## 0.9.0 T2: the bar folds into the action bar (ActionBar, `in_action_bar`): its slots are
## buttons of the same bar, drawn the same way (ActionBar.draw_button: the spell's icon by what
## it does, its level at the corner, its key), `slot_side` px square; the slots-left pips move
## under the action bar (ResourcePips). Standing alone (tests, the dev gallery) it is 0.8.0's.
##
## Fits any width: slots share what the map area allows, up to SLOT_WIDTH each at the UI
## scale; when they get too narrow for names, the names go and the keys and levels stay (the
## tooltip still names each one). Text never goes under UiTheme.SMALL.

signal picked(index: int)

const SLOT_WIDTH := 92.0    # at UI scale 1.0
const SLOT_HEIGHT := 46.0
const NAME_MIN := 34.0      # narrower slots show the name's first letters only

var ui_scale := 1.0
## The width the bar may take (the map area less its margins): set by the HUD on relayout.
var max_width := 800.0
var entries: Array = []     # SpellUi entries, in bar order
var states: Array = []      # per slot: {ok, why, level}
var selected := -1          # the slot being cast (CastMode), -1 for none
var slot_line: Dictionary = {}   # SpellUi.slots(): {level: [left, max]}
var concentration := ""     # what the hero concentrates on, "" for nothing
var row: HBoxContainer
var pips: _Pips
## 0.9.0 T2: a part of the action bar (no panel, no pips of its own, square slots).
var in_action_bar := false:
	set(v):
		in_action_bar = v
		theme_type_variation = "Bare" if v else "Banner"
		if pips:
			pips.visible = not v
## The slots' side in the action bar (ActionBar sets it).
var slot_side := 40.0
## Where the slots go in the action bar (its grid, which places them); null: the bar's own row.
var slot_parent: Control
var _slots: Array = []


func _init() -> void:
	theme_type_variation = "Banner"
	mouse_filter = Control.MOUSE_FILTER_STOP   # a click on the bar is not a click on the map
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 2)
	add_child(col)
	row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	pips = _Pips.new()
	pips.bar = self
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pips.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(pips)
	visible = false


## Shows `hero`'s spells (SpellUi.entries), or hides the bar when it has none.
func show_hero(hero: Dictionary, list: Array = []) -> void:
	entries = list if not list.is_empty() else (SpellUi.entries(hero) if not hero.is_empty() else [])
	visible = not entries.is_empty()
	if not visible:
		for sl in _slots:
			sl.visible = false   # in the action bar the slots live outside this node
		slot_line = {}
		return
	slot_line = SpellUi.slots(hero)
	var conc = hero.get("concentration", null)
	concentration = ""
	if StatusIcons.concentrating(conc):
		concentration = StatusIcons.info("concentration")["name"]
		var items := StatusIcons.of({"concentration": conc})
		if not items.is_empty():
			concentration = str(items[0]["name"])
	states = []
	for e in entries:
		var lv := SpellUi.default_level(hero, e)
		var can := SpellUi.can_cast(hero, e, lv if lv >= 0 else int(e["level"]))
		states.append({"ok": can["ok"] and lv >= 0, "why": str(can["why"]) if not can["ok"] else ("no slot left" if lv < 0 else ""), "level": lv})
	while _slots.size() < entries.size():
		_slots.append(_make_slot(_slots.size()))
	for i in _slots.size():
		var s: _Slot = _slots[i]
		s.visible = i < entries.size()
		if s.visible:
			s.entry = entries[i]
			s.state = states[i]
			s.key = "spell_%d" % (i + 1)
			s.lit = i == selected
			s.tooltip_text = tooltip_for(i)
			s.queue_redraw()
	_layout()


## The words of slot i's tooltip: the numbers line, and why it can't be cast now.
func tooltip_for(i: int) -> String:
	if i < 0 or i >= entries.size():
		return ""
	var e: Dictionary = entries[i]
	var lv := int(states[i]["level"]) if int(states[i]["level"]) >= 0 else int(e["level"])
	var text := SpellUi.numbers_line(e, lv)
	if str(e.get("summary", "")) != "":
		text += "\n" + str(e["summary"])
	if str(e.get("upcast", "")) != "":
		text += "\nAt higher levels: " + str(e["upcast"])
	if not states[i]["ok"]:
		text += "\nNot now: " + str(states[i]["why"])
	return text


func set_selected(i: int) -> void:
	selected = i
	for k in _slots.size():
		_slots[k].lit = k == i
		_slots[k].queue_redraw()


func set_ui_scale(s: float) -> void:
	ui_scale = s
	if visible:
		_layout()


## Every slot as wide as the bar allows, up to SLOT_WIDTH (at the UI scale).
func _layout() -> void:
	var s := ui_scale
	var n := maxi(1, entries.size())
	var sep := maxf(1.0, roundf(3.0 * s))
	row.add_theme_constant_override("separation", int(sep))
	if in_action_bar:
		for sl in _slots:
			sl.ui_scale = s
			sl.in_bar = true
			sl.queue_redraw()   # ActionBar places and sizes them
		pips.visible = false
		reset_size()
		return
	var pad := get_theme_stylebox("panel").get_minimum_size().x if has_theme_stylebox("panel") else 0.0
	var avail := max_width - pad - sep * n - 2.0
	var w := floorf(minf(SLOT_WIDTH * s, avail / n))
	w = maxf(w, 10.0)
	for i in _slots.size():
		var sl: _Slot = _slots[i]
		if not sl.visible:
			continue
		sl.ui_scale = s
		sl.show_name = w >= NAME_MIN * s
		sl.custom_minimum_size = Vector2(w, roundf(SLOT_HEIGHT * s))
	pips.ui_scale = s
	pips.custom_minimum_size = Vector2(minf(max_width - pad, pips.wanted_width()), roundf(UiTheme.SMALL * s * 1.5))
	pips.queue_redraw()
	reset_size()


func _make_slot(i: int) -> _Slot:
	var s := _Slot.new()
	s.mouse_filter = Control.MOUSE_FILTER_STOP
	(slot_parent if slot_parent != null else row).add_child(s)
	s.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			picked.emit(i)
			accept_event())
	return s


## `text` cut to fit `width` px at size fs, ending in "." when cut ("Magic Missile" -> "Magic Mis.").
static func fit(font: Font, text: String, fs: int, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width:
		return text
	var t := text
	while t.length() > 1 and font.get_string_size(t + ".", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		t = t.left(t.length() - 1)
	return t.strip_edges() + "."


## The slot of spell i (tests and the pictures' checks), or null.
func slot(i: int) -> Control:
	return _slots[i] if i < _slots.size() and _slots[i].visible else null


## One spell's slot: its key's picture (top left), its level (top right: C for a cantrip), its
## name (when it fits), a bar over it when lit (being cast); dimmed with a slash when it can't
## be cast now.
class _Slot:
	extends Control
	var entry: Dictionary = {}
	var state: Dictionary = {}
	var key := ""
	var lit := false
	var show_name := true
	var ui_scale := 1.0
	var in_bar := false     # drawn as an action bar button (0.9.0 T2)
	var focused := false    # the pad's focus walking the action bar
	var _hover := false

	func _init() -> void:
		mouse_entered.connect(func(): _hover = true; queue_redraw())
		mouse_exited.connect(func(): _hover = false; queue_redraw())

	func _draw() -> void:
		if entry.is_empty():
			return
		if in_bar:
			var lvl := int(entry.get("level", 0))
			var icon_name := ActionBar.spell_icon(entry)
			ActionBar.draw_button(self, Rect2(Vector2.ZERO, size), ActionBar.icon(icon_name), icon_name, ActionBar.glyph_binding(key),
				state.get("ok", false), lit, focused, _hover, ui_scale, "C" if lvl == 0 else str(lvl))
			if entry.get("concentration", false):   # a small ring at the upper left: a Concentration spell
				var rr := maxf(3.0, size.y * 0.09)
				draw_arc(Vector2(rr + 3.0, rr + 3.0), rr, 0, TAU, 12, StatusIcons.TINTS["concentration"], maxf(1.0, ui_scale), true)
			return
		var r := Rect2(Vector2.ZERO, size)
		var ok: bool = state.get("ok", false)
		var bg := Color("2a211a", 0.95) if ok else Color("1a1410", 0.9)
		draw_rect(r, bg)
		draw_rect(r.grow(-0.5), Color(UiTheme.CANDLE, 0.95) if lit else Color(UiTheme.EDGE, 0.9), false, maxf(1.0, 2.0 * ui_scale) if lit else 1.0)
		var font := get_theme_font("font", "Label")
		var fs := maxi(UiTheme.px(UiTheme.SMALL, ui_scale), 9)
		var ink := UiTheme.INK if ok else UiTheme.MUTED
		var pad := 3.0 * ui_scale
		# the key: its picture when the device has one (Glyphs), else its name
		var b := Glyphs.binding_for(key)
		var tex := Glyphs.texture(b, "keyboard" if not Glyphs.is_pad_binding(b) else Glyphs.pad_family, fs + 4) if b != "" else null
		var kh := float(fs + 2)
		if tex:
			var kw := tex.get_width() * kh / maxf(1.0, tex.get_height())
			draw_texture_rect(tex, Rect2(Vector2(pad, pad), Vector2(kw, kh)), false, Color(1, 1, 1, 1.0 if ok else 0.6))
		else:
			draw_string(font, Vector2(pad, pad + fs), Glyphs.label(b) if b != "" else "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.CANDLE)
		var lv := int(entry.get("level", 0))
		var lv_text := "C" if lv == 0 else str(lv)
		draw_string(font, Vector2(0, pad + fs), lv_text, HORIZONTAL_ALIGNMENT_RIGHT, size.x - pad, fs, UiTheme.CANDLE if lv > 0 else UiTheme.MUTED)
		if entry.get("concentration", false):   # a small ring under the level: a Concentration spell
			draw_arc(Vector2(size.x - pad - fs * 0.3, pad + fs * 1.55), fs * 0.25, 0, TAU, 12, StatusIcons.TINTS["concentration"], maxf(1.0, ui_scale), true)
		if show_name:
			var name := SpellBar.fit(font, str(entry.get("name", "")), fs, size.x - 2.0 * pad)
			draw_string(font, Vector2(pad, size.y - pad - 2.0), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
		else:
			draw_string(font, Vector2(0, size.y - pad - 2.0), str(entry.get("name", "?")).left(2), HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, ink)
		if not ok:
			draw_line(Vector2(pad, size.y - pad), Vector2(size.x - pad, pad), Color(UiTheme.MUTED, 0.45), maxf(1.0, ui_scale))
		if lit:
			draw_rect(Rect2(Vector2(0, 0), Vector2(size.x, maxf(2.0, 3.0 * ui_scale))), UiTheme.CANDLE)

	## Hovering a slot: its numbers and a tiny picture of its area (the dev gallery's).
	func _make_custom_tooltip(for_text: String) -> Object:
		var box := VBoxContainer.new()
		var l := Label.new()
		l.text = for_text
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(320.0 * ui_scale, 0)
		box.add_child(l)
		var pic := _Mini.new()
		pic.entry = entry
		pic.custom_minimum_size = Vector2(120, 72) * ui_scale
		box.add_child(pic)
		return box


class _Mini:
	extends Control
	var entry: Dictionary = {}

	func _draw() -> void:
		AreaPreview.draw_mini(self, entry, Rect2(Vector2.ZERO, size))


## The slots left, as pips per level ("1st ●●○  2nd ●○"), and Concentration.
class _Pips:
	extends Control
	var bar: SpellBar
	var ui_scale := 1.0

	func wanted_width() -> float:
		var font := get_theme_font("font", "Label")
		var fs := UiTheme.px(UiTheme.SMALL, ui_scale)
		var w := 0.0
		for level in bar.slot_line:
			w += font.get_string_size(SpellUi.ORDINALS[int(level)], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 6.0 * ui_scale
			w += int(bar.slot_line[level][1]) * fs * 0.8 + 12.0 * ui_scale
		if bar.concentration != "":
			w += font.get_string_size(bar.concentration, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 16.0 * ui_scale
		return w

	func _draw() -> void:
		var font := get_theme_font("font", "Label")
		var fs := UiTheme.px(UiTheme.SMALL, ui_scale)
		var x := maxf(0.0, (size.x - wanted_width()) / 2.0)
		var y := size.y * 0.5
		for level in bar.slot_line:
			var name: String = SpellUi.ORDINALS[int(level)]
			draw_string(font, Vector2(x, y + fs * 0.36), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.MUTED)
			x += font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 6.0 * ui_scale
			var left := int(bar.slot_line[level][0])
			for k in int(bar.slot_line[level][1]):
				var c := Vector2(x + fs * 0.35, y)
				if k < left:
					draw_circle(c, fs * 0.3, UiTheme.CANDLE)
				else:
					draw_arc(c, fs * 0.28, 0, TAU, 14, UiTheme.MUTED, 1.2, true)
				x += fs * 0.8
			x += 12.0 * ui_scale
		if bar.concentration != "":
			StatusIcons.draw_badge(self, "concentration", Rect2(Vector2(x, y - fs * 0.5), Vector2(fs, fs)))
			draw_string(font, Vector2(x + fs + 3.0, y + fs * 0.36), bar.concentration, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.INK)
