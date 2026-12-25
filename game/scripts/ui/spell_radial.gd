class_name SpellRadial
extends Control
## The pad's spell wheel (roadmap 0.8.0 T4): the spell bar's spells on a ring over the map,
## opened with the spell-menu input (right stick left by default; B on a keyboard). The left
## stick points at a spell, the D-pad (or the move keys) steps round the ring; the end-turn
## button (pad A, Space) or the fire input picks it and the cast mode opens; Cancel (pad B,
## Esc) closes the wheel. A mouse can point and click too. The middle shows the pointed
## spell's name, its numbers and a tiny picture of its area. View only: `picked(i)` and
## `closed` tell main.gd. docs/INPUT.md, "Casting".

signal picked(index: int)
signal closed

var entries: Array = []
var states: Array = []      # SpellBar's per-slot {ok, why, level}
var index := 0
var ui_scale := 1.0
## The map area this wheel sits over (the window less the side panel), in its parent's pixels.
var area := Rect2(0, 0, 800, 600)
## Where the ring goes inside it (under the turn bar and banner, over the spell bar), same pixels.
var ring := Rect2(0, 0, 800, 600)
var _stick := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func open(list: Array, slot_states: Array, at_index: int = 0) -> void:
	entries = list
	states = slot_states
	index = clampi(at_index, 0, maxi(0, list.size() - 1))
	_stick = Vector2.ZERO
	visible = not list.is_empty()
	position = area.position
	size = area.size
	queue_redraw()


## The mouse over the wheel (it covers the map area, so the map never sees these).
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		handle(event)
		accept_event()


func close() -> void:
	if visible:
		visible = false
		closed.emit()


## An input while the wheel is open. Returns true when it used it (main.gd marks it handled).
func handle(event: InputEvent) -> bool:
	if not visible:
		return false
	if event is InputEventJoypadMotion:
		var m := event as InputEventJoypadMotion
		if m.axis == JOY_AXIS_LEFT_X or m.axis == JOY_AXIS_LEFT_Y:
			var v := Vector2(Input.get_joy_axis(m.device, JOY_AXIS_LEFT_X), Input.get_joy_axis(m.device, JOY_AXIS_LEFT_Y))
			if m.axis == JOY_AXIS_LEFT_X:
				v.x = m.axis_value
			else:
				v.y = m.axis_value
			_stick = v
			if v.length() > 0.55:
				point_at(v)
			return true
		# the wheel's own button again, a trigger or the other stick: closes or ignored
		if event.is_action_pressed("cancel"):
			close()
		return true
	if event is InputEventMouseMotion:
		var i := index_at(event.position)
		if i >= 0 and i != index:
			index = i
			queue_redraw()
		return true
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var i := index_at(event.position)
			if i >= 0:
				index = i
				_pick()
			else:
				close()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			close()
		return true
	if not (event is InputEventKey or event is InputEventJoypadButton) or not event.is_pressed() or event.is_echo():
		return event is InputEventKey or event is InputEventJoypadButton
	if event.is_action_pressed("cancel") or event.is_action_pressed("spell_menu") or event.is_action_pressed("pause"):
		close()
	elif event.is_action_pressed("end_turn") or event.is_action_pressed("fire") or event.is_action_pressed("talk"):
		_pick()
	elif event.is_action_pressed("move_right") or event.is_action_pressed("move_down") or event.is_action_pressed("switch_hero"):
		step(1)
	elif event.is_action_pressed("move_left") or event.is_action_pressed("move_up"):
		step(-1)
	else:
		for k in 9:
			if event.is_action_pressed("spell_%d" % (k + 1)) and k < entries.size():
				index = k
				_pick()
	return true


func step(by: int) -> void:
	if entries.is_empty():
		return
	index = posmod(index + by, entries.size())
	queue_redraw()


## Points at the spell whose place on the ring is nearest the direction `v` (stick axes).
func point_at(v: Vector2) -> void:
	if entries.is_empty() or v.length() < 0.01:
		return
	var best := 0
	var best_d := INF
	for i in entries.size():
		var d := absf(angle_difference(v.angle(), angle_of(i)))
		if d < best_d:
			best_d = d
			best = i
	if best != index:
		index = best
		queue_redraw()


## The middle's lines for spell e at slot level `level`, short enough for the ring:
## "3rd level  ·  150 ft", "20-ft Sphere", "DC 13 Dex save, half", "8d6 fire".
static func short_lines(e: Dictionary, level: int) -> PackedStringArray:
	var out := PackedStringArray()
	var lv := int(e["level"])
	out.append("%s  ·  %s" % ["cantrip" if lv == 0 else "%s level" % SpellUi.ORDINALS[clampi(level if level > 0 else lv, 1, 9)], SpellUi.range_words(e)])
	if e.has("area"):
		out.append(SpellUi.area_words(e["area"]))
	if str(e.get("save", "")) != "":
		out.append("DC %d %s save%s" % [int(e.get("dc", 0)), str(e["save"]).capitalize(), ", half" if e.get("half_on_save", false) else ""])
	elif e.get("attack", false):
		out.append("%+d to hit" % int(e.get("bonus", 0)))
	var dmg := SpellUi.damage_at(e, level if level > 0 else lv)
	if dmg != "":
		out.append("%s %s" % [dmg, str(e.get("damage_type", ""))])
	if str(e.get("heal", "")) != "":
		out.append("heals " + str(e["heal"]))
	if e.get("concentration", false):
		out.append("Concentration")
	return out


## The angle of spell i on the ring: the first straight up, then clockwise.
func angle_of(i: int) -> float:
	return -PI / 2.0 + TAU * i / maxf(1.0, entries.size())


func _radius() -> float:
	var r := ring if ring.size.y > 120.0 else area
	return minf(r.size.x, r.size.y) * 0.36


func _center() -> Vector2:
	var r := ring if ring.size.y > 120.0 else area
	return r.get_center() - area.position


func _cell() -> float:
	return clampf(_radius() * 0.5, 40.0 * ui_scale, 96.0 * ui_scale)


## The spell under a point (this control's own coordinates), or -1.
func index_at(p: Vector2) -> int:
	for i in entries.size():
		var c := _center() + Vector2.from_angle(angle_of(i)) * _radius()
		if p.distance_to(c) <= _cell() * 0.55:
			return i
	return -1


func _pick() -> void:
	if index >= 0 and index < entries.size():
		visible = false
		picked.emit(index)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.02, 0.02, 0.72))
	var c := _center()
	var r := _radius()
	var cell := _cell()
	var font := get_theme_font("font", "Label")
	var fs := UiTheme.px(UiTheme.SMALL, ui_scale)
	draw_arc(c, r, 0, TAU, 64, Color(UiTheme.EDGE, 0.8), 2.0, true)
	for i in entries.size():
		var at := c + Vector2.from_angle(angle_of(i)) * r
		var ok: bool = states[i]["ok"] if i < states.size() else true
		var lit := i == index
		draw_circle(at, cell * 0.5, Color("2a211a", 0.96) if ok else Color("1a1410", 0.92))
		draw_arc(at, cell * 0.5, 0, TAU, 32, UiTheme.CANDLE if lit else Color(UiTheme.EDGE, 0.95), 3.0 * ui_scale if lit else 1.5, true)
		var e: Dictionary = entries[i]
		var name := SpellBar.fit(font, str(e.get("name", "")), fs, cell * 0.92)
		draw_string(font, at + Vector2(-cell * 0.5, fs * 0.36), name, HORIZONTAL_ALIGNMENT_CENTER, cell, fs, UiTheme.INK if ok else UiTheme.MUTED)
		var lv := int(e.get("level", 0))
		var tag: String = "action" if e.has("action") else ("cantrip" if lv == 0 else SpellUi.ORDINALS[lv])
		draw_string(font, at + Vector2(-cell * 0.5, -cell * 0.18), tag, HORIZONTAL_ALIGNMENT_CENTER, cell, maxi(9, fs - 1), UiTheme.CANDLE if lv > 0 and not e.has("action") else UiTheme.MUTED)
		if not ok:
			draw_line(at + Vector2(-cell * 0.3, cell * 0.3), at + Vector2(cell * 0.3, -cell * 0.3), Color(UiTheme.MUTED, 0.5), 1.5)
	if index < 0 or index >= entries.size():
		return
	# the middle: the pointed spell's numbers, a tiny picture of its area, why not when it can't
	var e: Dictionary = entries[index]
	var lvl := int(states[index]["level"]) if index < states.size() and int(states[index]["level"]) >= 0 else int(e.get("level", 0))
	var w := r * 1.3
	var lines: PackedStringArray = e["lines"] if e.has("lines") else short_lines(e, lvl)
	var why: bool = index < states.size() and not states[index]["ok"]
	# fit the middle inside the ring of spells: without the picture when it can't, and the keys
	# under the ring when even that is too tall (a large UI scale)
	var inner := 2.0 * (r * 0.82 - cell * 0.5) - fs * 0.5   # the ring's lowest spells sit higher than its bottom
	var text_h := fs * 1.5 + (lines.size() + (1 if why else 0)) * fs * 1.3
	var pic_h := 0.0 if e.has("action") else maxf(r * 0.26, 24.0)
	var keys_h := fs * 1.4
	if text_h + pic_h + keys_h > inner:
		pic_h = 0.0
	var keys_inside := text_h + pic_h + keys_h <= inner
	var y := c.y - (text_h + pic_h + (keys_h if keys_inside else 0.0)) / 2.0 + fs
	draw_string(font, Vector2(c.x - w / 2.0, y), SpellBar.fit(font, str(e["name"]), UiTheme.px(UiTheme.FONT, ui_scale), w), HORIZONTAL_ALIGNMENT_CENTER, w, UiTheme.px(UiTheme.FONT, ui_scale), UiTheme.CANDLE)
	y += fs * 1.5
	for line in lines:
		draw_string(font, Vector2(c.x - w / 2.0, y), SpellBar.fit(font, line, fs, w), HORIZONTAL_ALIGNMENT_CENTER, w, fs, UiTheme.INK)
		y += fs * 1.3
	if why:
		draw_string(font, Vector2(c.x - w / 2.0, y), "Not now: " + str(states[index]["why"]), HORIZONTAL_ALIGNMENT_CENTER, w, fs, UiTheme.MUTED)
		y += fs * 1.3
	var pic := Rect2(Vector2(c.x - r * 0.3, y - fs), Vector2(r * 0.6, pic_h))
	if pic_h > 0.0:
		AreaPreview.draw_mini(self, e, pic)
	var keys := "%s: pick  ·  %s: back" % [Glyphs.name_for("end_turn"), Glyphs.name_for("cancel")]
	var keys_y := pic.end.y + fs * 1.4 if keys_inside else c.y + r + cell * 0.5 + fs * 1.4
	draw_string(font, Vector2(c.x - w / 2.0, keys_y), keys, HORIZONTAL_ALIGNMENT_CENTER, w, fs, UiTheme.MUTED)
