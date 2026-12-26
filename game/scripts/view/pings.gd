class_name Pings
extends Node2D
## Context pings on the map (ROADMAP 0.10.0 T3): "this foe", "open here", "go here", "help me",
## "careful". Each shows on every peer as a marker in the pinger's hero colour: a ring that
## pulses out, the kind's picture (art/ui/pings/<kind>.png, scripts/make-ping-icons.py; a plain
## stand-in when one is missing) and the kind and the name in words under it (colour is never the
## only cue), with a short sound (AudioDirector: ping_<kind>, else ping, else ui_ping). It fades
## after LIFE seconds. A ping off the screen shows as a small arrow at the edge of the map area.
## Chatter (scripts/net/chatter.gd) carries them and rate-limits them on the host.
##
## The ping mode (main.gd opens it with the ping key, P, or the action bar's button: a pad
## reaches it with LB/RB): a square cursor starts under the mouse (or on the acting hero) with
## the kind the square suggests (context_kind()); the move keys or D-pad move it, the mouse
## points it, Tab (pad X) or 1-5 pick another kind, P / Enter / Space (pad A) or a click pings,
## Esc (pad B) or a right click puts it away. View only: a ping changes nothing in the game.
##
## Child of the board (BoardView.attach_overlay: its point_to_local space; on the top-down
## board world coordinates, one map square = BoardView.TILE), unlit.

signal sent(kind: String, pos: Vector2i)

const LIFE := 5.0          # seconds a marker stays
const FADE := 1.2          # its last seconds fade out
const PULSE := 0.7         # the ring's wave, at the start
const MAX_SHOWN := 12      # markers kept at once (oldest go first)
const ICON_DIR := "res://art/ui/pings/"
const ICON_PX := 26.0      # the picture's size on screen, px at UI scale 1.0

var tile := 32
var reduce_motion := false
var ui_scale := 1.0
## Markers on screen: {kind, pos, name, color, peer, age, level}.
var markers: Array = []
## The ping mode: {cursor: Vector2i, kind: String} while open, else {}.
var mode: Dictionary = {}
var is_seen := Callable()     # is_seen(pos) -> bool: the party has seen this square (else no ping)
## 0.13.0: on the 2.5D board (Board3D.attach_overlay sets it) this node lies on the floor, so it
## draws only what lies on the floor (the ring, the wave, the cursor's corners); the board draws
## the standing part (the pin's head over any figure there, the words, the edge arrows) in screen
## space with draw_standing(). False on the top-down board: nothing there changes.
var standing := false
var _icons: Dictionary = {}


func _ready() -> void:
	light_mask = 0
	z_index = 5
	for k in Chatter.KINDS:
		var path: String = ICON_DIR + str(k) + ".png"
		_icons[k] = load(path) if ResourceLoader.exists(path) else null


## A ping arrived (Chatter.pinged): add its marker. Pings of another level are dropped.
func add(p: Dictionary) -> void:
	if int(p.get("level", 0)) != GameState.dungeon_level:
		return
	markers.append({"kind": str(p["kind"]), "pos": Vector2i(p["pos"]), "name": str(p.get("name", "")), "color": int(p.get("color", -1)),
		"peer": int(p.get("peer", 0)), "age": 0.0, "level": int(p.get("level", 0))})
	while markers.size() > MAX_SHOWN:
		markers.pop_front()
	queue_redraw()


func clear_markers() -> void:
	markers.clear()
	queue_redraw()


func _process(delta: float) -> void:
	if markers.is_empty() and mode.is_empty():
		return
	for m in markers:
		m["age"] = float(m["age"]) + delta
	markers = markers.filter(func(m): return float(m["age"]) < LIFE)
	queue_redraw()


# --- the ping mode ------------------------------------------------------------------------

func open(cursor: Vector2i, kind: String) -> void:
	mode = {"cursor": cursor, "kind": kind if kind in Chatter.KINDS else "go"}
	queue_redraw()


func close() -> void:
	mode = {}
	queue_redraw()


func is_open() -> bool:
	return not mode.is_empty()


func move_cursor(to: Vector2i, kind: String = "") -> void:
	if mode.is_empty():
		return
	mode["cursor"] = to
	if kind != "":
		mode["kind"] = kind
	queue_redraw()


## Another kind: `by` steps along Chatter.KINDS.
func cycle_kind(by: int = 1) -> void:
	if mode.is_empty():
		return
	var i := Chatter.KINDS.find(str(mode["kind"]))
	mode["kind"] = Chatter.KINDS[posmod(i + by, Chatter.KINDS.size())]
	queue_redraw()


func pick_kind(index: int) -> void:
	if not mode.is_empty() and index >= 0 and index < Chatter.KINDS.size():
		mode["kind"] = Chatter.KINDS[index]
		queue_redraw()


## The kind a square suggests: a creature the party sees there "foe", a closed door or the
## stairs "open", the hero who pings "help", anything else "go". `sees_creature(pos)` returns
## the id of a creature drawn there, or "".
static func context_kind(gs: Node, pos: Vector2i, actor: String, sees_creature: Callable = Callable()) -> String:
	if sees_creature.is_valid() and str(sees_creature.call(pos)) != "":
		return "foe"
	if gs.players.has(actor) and Vector2i(gs.players[actor]["pos"]) == pos:
		return "help"
	var d: DungeonGenerator = gs.dungeon
	if d != null:
		var t := d.get_tile(pos)
		if DungeonGenerator.is_closed_door(t) or (d.stairs == pos and pos != DungeonGenerator.NO_STAIRS):
			return "open"
	return "go"


## The banner line while the ping mode is open: the kinds (the chosen one marked) and the keys.
static func banner_text(kind: String) -> String:
	var parts: Array = []
	for i in Chatter.KINDS.size():
		var k: String = Chatter.KINDS[i]
		var w: String = Chatter.KIND_WORDS[k]
		parts.append("[%d %s]" % [i + 1, w] if k == kind else "%d %s" % [i + 1, w])
	return "Ping: %s\n%s / 1-5: kind  ·  %s or the mouse: square  ·  %s, %s or a click: ping  ·  %s: back" % [
		"  ".join(parts), Glyphs.tag("switch_hero"), Glyphs.tag("move"), Glyphs.tag("ping"), Glyphs.tag("end_turn"), Glyphs.tag("cancel")]


# --- drawing --------------------------------------------------------------------------------

func _zoom() -> float:
	var z := get_viewport().get_canvas_transform().x.x if is_inside_tree() else 1.0
	return maxf(0.25, z)


## The part of the screen the map shows (left of the story page, under the turn bar, above
## the action bar), in world coordinates: markers outside it get an arrow at its edge.
var hud_right := 0.0     # the HUD's width at the right (main.gd: board.hud_width)
var reserve_top := 64.0
var reserve_bottom := 96.0


func _map_area() -> Rect2:
	var view := get_viewport_rect()
	var r := Rect2(Vector2(16, reserve_top), Vector2(view.size.x - hud_right - 32, view.size.y - reserve_top - reserve_bottom))
	var inv := get_viewport().get_canvas_transform().affine_inverse()
	var a: Vector2 = inv * r.position
	var b: Vector2 = inv * r.end
	return Rect2(a, b - a)


func _draw() -> void:
	var z := _zoom()
	var area := _map_area()
	for m in markers:
		if int(m.get("level", GameState.dungeon_level)) == GameState.dungeon_level:   # gone down the stairs: last level's pings aren't here
			_draw_marker(m, z, area)
	if not mode.is_empty():
		_draw_cursor(z)


## The colour a ping is drawn in: its pinger's hero colour; candle for no hero.
static func color_of(i: int) -> Color:
	return Palette.hero(i) if i >= 0 else UiTheme.CANDLE


func _alpha(age: float) -> float:
	return clampf((LIFE - age) / FADE, 0.0, 1.0)


func _draw_marker(m: Dictionary, z: float, area: Rect2) -> void:
	var age := float(m["age"])
	var a := _alpha(age)
	var col := color_of(int(m["color"]))
	var c := Vector2(m["pos"]) * tile + Vector2(tile, tile) / 2.0
	var s := ui_scale / z   # screen px -> world units
	var kind := str(m["kind"])
	if standing:   # the 2.5D board: the floor's part only (draw_standing does the rest)
		var par := get_parent()
		if par != null and par.has_method("floor_color_at"):
			col = BiomeLook.readable(col, par.floor_color_at(Vector2i(m["pos"])))
		draw_arc(c, tile * 0.55, 0, TAU, 40, Color(col, a), maxf(2.0 * s, 1.0), true)
		if age < PULSE and not reduce_motion:
			var kk := age / PULSE
			draw_arc(c, lerpf(tile * 0.55, tile * 1.8, kk), 0, TAU, 40, Color(col, (1.0 - kk) * a), 3.0 * s, true)
		return
	if not area.has_point(c):
		_draw_edge_arrow(c, area, col, a, s, kind)
		return
	# on the floor: a ring round the square, and the wave that grows out of it at the start
	var parent := get_parent()
	if parent != null and parent.has_method("floor_color_at"):   # 0.12.0 T3: 3:1 over the biome's floor
		col = BiomeLook.readable(col, parent.floor_color_at(Vector2i(m["pos"])))
	var ring := Color(col, a)
	draw_arc(c, tile * 0.55, 0, TAU, 40, ring, maxf(2.0 * s, 1.0), true)
	if age < PULSE and not reduce_motion:
		var k := age / PULSE
		draw_arc(c, lerpf(tile * 0.55, tile * 1.8, k), 0, TAU, 40, Color(col, (1.0 - k) * a), 3.0 * s, true)
	# above it, like a pin: the kind's picture on a disc ringed in the pinger's colour, so the
	# creature or door under it stays in sight
	var r := ICON_PX * 0.72 * s
	var bob := 0.0 if reduce_motion else sin(age * 6.0) * 1.5 * s
	var head := c - Vector2(0, tile * 0.55 + r + 2.0 * s + bob)
	draw_line(head + Vector2(0, r), c - Vector2(0, tile * 0.55), ring, maxf(2.0 * s, 1.0))
	draw_circle(head, r, Color(0.06, 0.04, 0.03, 0.85 * a))
	draw_arc(head, r, 0, TAU, 32, ring, maxf(2.5 * s, 1.0), true)
	_draw_icon(kind, head, ICON_PX * s, a)
	# the words under the square: the kind, and who (the second cue beside colour)
	var words := str(Chatter.KIND_WORDS.get(kind, "Ping"))
	if str(m["name"]) != "":
		words += " · " + str(m["name"])
	var fs := maxi(5, roundi(UiTheme.size("secondary", ui_scale) / z))
	var font := UiTheme.font("label")
	var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var top := c + Vector2(0, tile * 0.55 + 2.0 * s)
	var plate := Rect2(top - Vector2(w / 2.0 + 4.0 * s, 0), Vector2(w + 8.0 * s, fs * 1.35))
	draw_rect(plate, Color(0.06, 0.04, 0.03, 0.82 * a))
	draw_rect(Rect2(plate.position, Vector2(3.0 * s, plate.size.y)), ring)
	draw_string(font, Vector2(plate.position.x + 4.0 * s, top.y + fs * 1.02), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiTheme.INK, a))


func _draw_icon(kind: String, c: Vector2, px: float, a: float) -> void:
	var tex: Texture2D = _icons.get(kind)
	var mod := Color(1, 1, 1, a)
	if tex != null:
		draw_texture_rect(tex, Rect2(c - Vector2(px, px) / 2.0, Vector2(px, px)), false, mod)
		return
	# stand-in: the kind's first letter on a disc
	draw_circle(c, px * 0.42, Color(UiTheme.INK, a))
	var font := UiTheme.font("label")
	var fs := maxi(5, roundi(px * 0.6))
	draw_string(font, c + Vector2(-px, fs * 0.35), str(kind).left(1).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, px * 2, fs, Color(0.08, 0.05, 0.04, a))


## A ping outside the map area: an arrow at its edge pointing at it, with the kind's picture.
func _draw_edge_arrow(c: Vector2, area: Rect2, col: Color, a: float, s: float, kind: String) -> void:
	var inner := area.grow(-28.0 * s)
	if inner.size.x <= 0 or inner.size.y <= 0:
		return
	var mid := inner.get_center()
	var d := c - mid
	if d.length() < 0.01:
		return
	var tx := (inner.size.x / 2.0) / absf(d.x) if absf(d.x) > 0.001 else 1e9
	var ty := (inner.size.y / 2.0) / absf(d.y) if absf(d.y) > 0.001 else 1e9
	var at := mid + d * minf(minf(tx, ty), 1.0)
	var dir := d.normalized()
	var side := Vector2(-dir.y, dir.x)
	var fill := Color(col, a)
	# drawn round the origin: a small triangle far out in world coordinates fails to triangulate
	draw_set_transform(at)
	draw_colored_polygon(PackedVector2Array([dir * 24.0 * s, dir * 10.0 * s + side * 9.0 * s, dir * 10.0 * s - side * 9.0 * s]), fill)
	draw_set_transform(Vector2.ZERO)
	draw_circle(at, 13.0 * s, Color(0.06, 0.04, 0.03, 0.85 * a))
	draw_arc(at, 13.0 * s, 0, TAU, 24, fill, maxf(2.0 * s, 1.0), true)
	_draw_icon(kind, at, 20.0 * s, a)


func _draw_cursor(z: float) -> void:
	var p: Vector2i = mode["cursor"]
	var ok := not is_seen.is_valid() or bool(is_seen.call(p))
	var col := UiTheme.CANDLE if ok else Palette.MISS
	var rect := Rect2(Vector2(p) * tile, Vector2(tile, tile)).grow(-1.0)
	var w := maxf(2.0 / z, 1.0)
	# a dashed square: the four corners
	var l := tile * 0.32
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var sx := 1.0 if corner.x == rect.position.x else -1.0
		var sy := 1.0 if corner.y == rect.position.y else -1.0
		draw_line(corner, corner + Vector2(l * sx, 0), col, w)
		draw_line(corner, corner + Vector2(0, l * sy), col, w)
	if standing:
		return
	var r := ICON_PX * 0.72 * ui_scale / z
	var c := rect.get_center() - Vector2(0, tile * 0.5 + r + 4.0 / z)
	draw_circle(c, r, Color(0.06, 0.04, 0.03, 0.7))
	draw_arc(c, r, 0, TAU, 32, Color(col, 0.9), w, true)
	_draw_icon(str(mode["kind"]), c, ICON_PX * ui_scale / z, 0.9 if ok else 0.4)


# --- 0.13.0: the standing part on the 2.5D board ---------------------------------------------

## Draws on `ci` (a screen-space canvas above the 3D figures) the part of each marker and of the
## cursor that stands up: the pin's head (the kind's picture on a disc) on a line from the floor,
## high enough to clear a figure standing on the square, the words under the square, and an arrow
## at the edge of `area` (screen px) for a marker off it. `floor_at(pos) -> Vector2` and
## `head_at(pos) -> Vector2` give a square's screen point on the floor and where the head goes.
func draw_standing(ci: CanvasItem, floor_at: Callable, head_at: Callable, area: Rect2) -> void:
	var s := ui_scale
	for m in markers:
		if int(m.get("level", GameState.dungeon_level)) != GameState.dungeon_level:
			continue
		var age := float(m["age"])
		var a := _alpha(age)
		var col := color_of(int(m["color"]))
		var kind := str(m["kind"])
		var c: Vector2 = floor_at.call(Vector2i(m["pos"]))
		var ring := Color(col, a)
		if not area.has_point(c):
			_draw_screen_arrow(ci, c, area, ring, a, s, kind)
			continue
		var r := ICON_PX * 0.72 * s
		var bob := 0.0 if reduce_motion else sin(age * 6.0) * 1.5 * s
		var top: Vector2 = head_at.call(Vector2i(m["pos"]))
		var head := Vector2(c.x, minf(top.y, c.y - 12.0 * s) - r - 2.0 * s - bob)
		ci.draw_line(head + Vector2(0, r), c, ring, maxf(2.0 * s, 1.0))
		ci.draw_circle(head, r, Color(0.06, 0.04, 0.03, 0.85 * a))
		ci.draw_arc(head, r, 0, TAU, 32, ring, maxf(2.5 * s, 1.0), true)
		_draw_icon_on(ci, kind, head, ICON_PX * s, a)
		var words := str(Chatter.KIND_WORDS.get(kind, "Ping"))
		if str(m["name"]) != "":
			words += " · " + str(m["name"])
		var fs := maxi(5, roundi(UiTheme.size("secondary", ui_scale)))
		var font := UiTheme.font("label")
		var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var wtop := c + Vector2(0, 10.0 * s)
		var plate := Rect2(wtop - Vector2(w / 2.0 + 4.0 * s, 0), Vector2(w + 8.0 * s, fs * 1.35))
		ci.draw_rect(plate, Color(0.06, 0.04, 0.03, 0.82 * a))
		ci.draw_rect(Rect2(plate.position, Vector2(3.0 * s, plate.size.y)), ring)
		ci.draw_string(font, Vector2(plate.position.x + 4.0 * s, wtop.y + fs * 1.02), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiTheme.INK, a))
	if not mode.is_empty():
		var p: Vector2i = mode["cursor"]
		var ok := not is_seen.is_valid() or bool(is_seen.call(p))
		var col := UiTheme.CANDLE if ok else Palette.MISS
		var c: Vector2 = floor_at.call(p)
		var top: Vector2 = head_at.call(p)
		var r := ICON_PX * 0.72 * s
		var head := Vector2(c.x, minf(top.y, c.y - 12.0 * s) - r - 4.0 * s)
		ci.draw_circle(head, r, Color(0.06, 0.04, 0.03, 0.7))
		ci.draw_arc(head, r, 0, TAU, 32, Color(col, 0.9), maxf(2.0 * s, 1.0), true)
		_draw_icon_on(ci, str(mode["kind"]), head, ICON_PX * s, 0.9 if ok else 0.4)


func _draw_icon_on(ci: CanvasItem, kind: String, c: Vector2, px: float, a: float) -> void:
	var tex: Texture2D = _icons.get(kind)
	if tex != null:
		ci.draw_texture_rect(tex, Rect2(c - Vector2(px, px) / 2.0, Vector2(px, px)), false, Color(1, 1, 1, a))
		return
	ci.draw_circle(c, px * 0.42, Color(UiTheme.INK, a))
	var font := UiTheme.font("label")
	var fs := maxi(5, roundi(px * 0.6))
	ci.draw_string(font, c + Vector2(-px, fs * 0.35), str(kind).left(1).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, px * 2, fs, Color(0.08, 0.05, 0.04, a))


## _draw_edge_arrow's screen-space twin (the 2.5D board).
func _draw_screen_arrow(ci: CanvasItem, c: Vector2, area: Rect2, fill: Color, a: float, s: float, kind: String) -> void:
	var inner := area.grow(-28.0 * s)
	if inner.size.x <= 0 or inner.size.y <= 0:
		return
	var mid := inner.get_center()
	var d := c - mid
	if d.length() < 0.01:
		return
	var tx := (inner.size.x / 2.0) / absf(d.x) if absf(d.x) > 0.001 else 1e9
	var ty := (inner.size.y / 2.0) / absf(d.y) if absf(d.y) > 0.001 else 1e9
	var at := mid + d * minf(minf(tx, ty), 1.0)
	var dir := d.normalized()
	var side := Vector2(-dir.y, dir.x)
	ci.draw_colored_polygon(PackedVector2Array([at + dir * 24.0 * s, at + dir * 10.0 * s + side * 9.0 * s, at + dir * 10.0 * s - side * 9.0 * s]), fill)
	ci.draw_circle(at, 13.0 * s, Color(0.06, 0.04, 0.03, 0.85 * a))
	ci.draw_arc(at, 13.0 * s, 0, TAU, 24, fill, maxf(2.0 * s, 1.0), true)
	_draw_icon_on(ci, kind, at, 20.0 * s, a)


## The part of the screen the map shows (screen px): left of the HUD, under the turn bar,
## above the action bar (what _map_area() is in world coordinates on the top-down board).
func screen_map_area(view_size: Vector2) -> Rect2:
	return Rect2(Vector2(16, reserve_top), Vector2(view_size.x - hud_right - 32, view_size.y - reserve_top - reserve_bottom))
