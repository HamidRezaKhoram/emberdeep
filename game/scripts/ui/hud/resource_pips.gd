class_name ResourcePips
extends Control
## The turn's resources as pips under the action bar (roadmap 0.9.0 T2; DESIGN_NOTES 9.3):
## in a fight, the action (a disc), the bonus action (a triangle), the reaction (a diamond)
## and the movement left as squares, one per square of Speed (a Dash adds more); then the
## spell slots left by level, arcane blue with a star or divine gold with a sun (Palette's
## meanings), the level as a digit. Filled: there; hollow: spent. Shape is the second cue
## beside colour (DESIGN_NOTES B18). Out of a fight only the spell slots show.
## No words: the digits are numbers, and the tooltip names each group. View only.

const PIP := 12.0       # a pip's side at UI scale 1.0 (12 px: the type scale's minimum)
const GAP := 3.0
const GROUP_GAP := 12.0
const MOVE_MAX := 16    # more squares than this (a Dash and Speed 35): the rest as "+N"

var ui_scale := 1.0
var max_width := 800.0
## What shows: {combat, action, bonus, reaction, moves, speed, slots: {level: [left, max]}, kind}.
var state: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	visible = false


## Reads the acting hero (and the spell slots the SpellBar already read).
func show_hero(hero: Dictionary, slot_line: Dictionary, kind: String) -> void:
	var combat := GameState.mode == "combat" and not hero.is_empty()
	state = {"combat": combat, "action": bool(hero.get("has_action", true)) or int(hero.get("attacks_left", 0)) > 0,
		"bonus": bool(hero.get("has_bonus_action", true)), "reaction": bool(hero.get("has_reaction", true)),
		"moves": int(hero.get("moves_left", 0)), "speed": int(hero.get("speed", 6)), "slots": slot_line, "kind": kind}
	tooltip_text = words()
	relayout()


## The pips in words (the tooltip, and a test's second cue): "Action, Bonus Action, Reaction ·
## 4 of 6 moves · 1st-level slots 2 of 3".
func words() -> String:
	var parts := PackedStringArray()
	if state.get("combat", false):
		var have := PackedStringArray()
		for pair in [["action", "Action"], ["bonus", "Bonus Action"], ["reaction", "Reaction"]]:
			have.append("%s %s" % [pair[1], "ready" if state[pair[0]] else "used"])
		parts.append(", ".join(have))
		parts.append("%d of %d moves" % [int(state["moves"]), int(state["speed"])])
	var slots: Dictionary = state.get("slots", {})
	for lv in slots:
		parts.append("%s-level slots %d of %d" % [SpellUi.ORDINALS[int(lv)], int(slots[lv][0]), int(slots[lv][1])])
	return "\n".join(parts)


func relayout() -> void:
	var w := _wanted_width()
	visible = w > 0.0
	custom_minimum_size = Vector2(minf(w, max_width), roundf(PIP * ui_scale) + 2.0) if visible else Vector2.ZERO
	queue_redraw()


func _wanted_width() -> float:
	var s := ui_scale
	var p := PIP * s
	var g := GAP * s
	var w := 0.0
	if state.get("combat", false):
		w += 3.0 * (p + g) + GROUP_GAP * s
		var n := mini(maxi(int(state["moves"]), int(state["speed"])), MOVE_MAX)
		w += n * (p * 0.8 + g * 0.6) + GROUP_GAP * s
		if int(state["moves"]) > MOVE_MAX:
			w += _digit_w("+%d" % (int(state["moves"]) - MOVE_MAX)) + g
	var slots: Dictionary = state.get("slots", {})
	for lv in slots:
		w += _digit_w(str(lv)) + g + int(slots[lv][1]) * (p + g) + GROUP_GAP * s
	return maxf(0.0, w - GROUP_GAP * s)


func _digit_w(t: String) -> float:
	return UiTheme.font("label").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs()).x


func _fs() -> int:
	return maxi(UiTheme.size("caption", ui_scale), 9)


## The smallest text this draws (the font-size test): the slot levels' digits.
func text_px() -> int:
	return _fs()


func _draw() -> void:
	var s := ui_scale
	var p := PIP * s
	var g := GAP * s
	var x := maxf(0.0, (size.x - _wanted_width()) / 2.0)
	var cy := size.y / 2.0
	var line := maxf(1.0, 1.2 * s)
	if state.get("combat", false):
		var action_c := UiTheme.CANDLE
		_disc(Vector2(x + p / 2.0, cy), p * 0.46, action_c, state["action"], line)
		x += p + g
		_tri(Vector2(x + p / 2.0, cy), p * 0.5, Palette.FRIEND, state["bonus"], line)
		x += p + g
		_diamond(Vector2(x + p / 2.0, cy), p * 0.5, Palette.REDDISH_PURPLE, state["reaction"], line)
		x += p + g + GROUP_GAP * s - g
		var moves := int(state["moves"])
		var n := mini(maxi(moves, int(state["speed"])), MOVE_MAX)
		var mw := p * 0.8
		for k in n:
			var r := Rect2(Vector2(x, cy - mw / 2.0), Vector2(mw, mw))
			if k < moves:
				draw_rect(r, UiTheme.INK)
			else:
				draw_rect(r.grow(-line / 2.0), Color(UiTheme.MUTED, 0.8), false, line)
			x += mw + g * 0.6
		if moves > MOVE_MAX:
			draw_string(UiTheme.font("label"), Vector2(x, cy + _fs() * 0.36), "+%d" % (moves - MOVE_MAX), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(), UiTheme.INK)
			x += _digit_w("+%d" % (moves - MOVE_MAX)) + g
		x += GROUP_GAP * s - g * 0.6
	var slots: Dictionary = state.get("slots", {})
	var divine := str(state.get("kind", "")) == "divine"
	var col := Palette.SLOT_DIVINE if divine else Palette.SLOT_ARCANE
	for lv in slots:
		var t := str(lv)
		draw_string(UiTheme.font("label"), Vector2(x, cy + _fs() * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(), UiTheme.MUTED)
		x += _digit_w(t) + g
		for k in int(slots[lv][1]):
			var c := Vector2(x + p / 2.0, cy)
			if k < int(slots[lv][0]):
				draw_circle(c, p * 0.46, col)
				_mark(c, p * 0.24, divine)
			else:
				draw_arc(c, p * 0.42, 0, TAU, 16, Color(col, 0.75), line, true)
			x += p + g
		x += GROUP_GAP * s - g


func _disc(c: Vector2, r: float, col: Color, full: bool, line: float) -> void:
	if full:
		draw_circle(c, r, col)
	else:
		draw_arc(c, r - line / 2.0, 0, TAU, 16, Color(col, 0.6), line, true)


func _tri(c: Vector2, r: float, col: Color, full: bool, line: float) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.95, r * 0.8), c + Vector2(-r * 0.95, r * 0.8)])
	if full:
		draw_colored_polygon(pts, col)
	else:
		pts.append(pts[0])
		draw_polyline(pts, Color(col, 0.6), line, true)


func _diamond(c: Vector2, r: float, col: Color, full: bool, line: float) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.8, 0), c + Vector2(0, r), c + Vector2(-r * 0.8, 0)])
	if full:
		draw_colored_polygon(pts, col)
	else:
		pts.append(pts[0])
		draw_polyline(pts, Color(col, 0.6), line, true)


## A slot's mark: a star (arcane) or a sun's dot and rays (divine): the second cue.
func _mark(c: Vector2, r: float, divine: bool) -> void:
	var ink := Color(0.08, 0.05, 0.04, 0.85)
	if divine:
		draw_circle(c, r * 0.45, ink)
		for k in 4:
			var a := k * PI / 2.0 + PI / 4.0
			draw_line(c + Vector2.from_angle(a) * r * 0.6, c + Vector2.from_angle(a) * r, ink, maxf(1.0, r * 0.3))
	else:
		var pts := PackedVector2Array()
		for k in 8:
			pts.append(c + Vector2.from_angle(-PI / 2.0 + k * PI / 4.0) * (r if k % 2 == 0 else r * 0.4))
		draw_colored_polygon(pts, ink)
