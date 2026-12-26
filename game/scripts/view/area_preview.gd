class_name AreaPreview
extends RefCounted
## Draws the cast mode on the map's effects layer (roadmap 0.8.0 T4; DESIGN_NOTES B4 and B9:
## show the odds, telegraph): the squares in range, the spell's area exactly as Rules.area()
## gives it (the rules use the same squares), the foes inside bracketed, allies inside hatched
## with a "!" over them, the aim's point or direction, the creatures a creature spell may pick
## and the ones picked. Colour is never the only cue (Palette.SECOND_CUE: "area", "area_ally").
## Also the targeting mode (draw_targeting, both boards since 0.13.0) and its cover mark (a
## small shield with +2 or +5).

## One overlay (CastMode.overlay()) onto canvas `ci` with squares `tile` px wide. seen: the
## squares the party sees now (the light), for the range shading; drawn_origin: where the
## caster is drawn (its walk may still be playing), in squares.
static func draw(ci: CanvasItem, o: Dictionary, tile: int, seen: Dictionary, drawn_origin: Vector2 = Vector2(-9999, -9999)) -> void:
	if o.is_empty():
		return
	var origin: Vector2i = o["origin"]
	var reach := int(o.get("range", 0))
	var t := float(tile)
	var half := Vector2(t, t) / 2.0
	# range: faint squares in reach (point and creature spells; an area from the caster has none)
	if str(o.get("target", "")) != "self" and reach > 1:
		for p in seen:
			var d := Rules.squares_between(origin, p)
			if d == 0 or d > reach or GameState.dungeon == null or not GameState.dungeon.is_transparent(p):
				continue
			ci.draw_rect(Rect2(Vector2(p) * t, Vector2(t, t)).grow(-2), Color(1.0, 0.85, 0.45, 0.07))
	# the area: filled squares, one solid outline round the whole shape
	var tiles: Array = o.get("tiles", [])
	var inside := {}
	for p in tiles:
		inside[p] = true
	var fill := Color(Palette.AREA, 0.26 if o.get("in_range", true) else 0.12)
	var edge := Color(Palette.AREA, 0.95 if o.get("in_range", true) else 0.45)
	for p in tiles:
		ci.draw_rect(Rect2(Vector2(p) * t, Vector2(t, t)), fill)
	var w := maxf(2.0, t / 14.0)
	for p in tiles:
		var r := Rect2(Vector2(p) * t, Vector2(t, t))
		if not inside.has(p + Vector2i.UP):
			ci.draw_line(r.position, Vector2(r.end.x, r.position.y), edge, w)
		if not inside.has(p + Vector2i.DOWN):
			ci.draw_line(Vector2(r.position.x, r.end.y), r.end, edge, w)
		if not inside.has(p + Vector2i.LEFT):
			ci.draw_line(r.position, Vector2(r.position.x, r.end.y), edge, w)
		if not inside.has(p + Vector2i.RIGHT):
			ci.draw_line(Vector2(r.end.x, r.position.y), r.end, edge, w)
	# the creatures a creature spell may pick: square rings (foes' shape); the picked: filled corners
	for p in o.get("target_tiles", []):
		ci.draw_rect(Rect2(Vector2(p) * t, Vector2(t, t)).grow(-1), Color(Palette.TARGET, 0.5), false, 1.5)
	var picks: Array = o.get("picks", [])
	for k in picks.size():   # the creatures picked so far: a numbered disc on each (1, 2, 3...)
		var r := Rect2(Vector2(picks[k]) * t, Vector2(t, t))
		var c := r.position + Vector2(t * 0.14, t * 0.14)
		ci.draw_circle(c, t * 0.2, Palette.TARGET)
		ci.draw_arc(c, t * 0.2, 0, TAU, 16, Color(0.08, 0.06, 0.05), 1.5, true)
		ci.draw_string(ThemeDB.fallback_font, c + Vector2(-t * 0.2, t * 0.12), str(k + 1), HORIZONTAL_ALIGNMENT_CENTER, t * 0.4, maxi(8, int(t * 0.32)), Color(0.08, 0.06, 0.05))
	# foes inside the area: brackets; allies inside: hatched and a "!"
	for p in o.get("foe_tiles", []):
		_brackets(ci, Rect2(Vector2(p) * t, Vector2(t, t)).grow(2), Palette.TARGET, t)
	for p in o.get("ally_tiles", []):
		var cell := Rect2(Vector2(p) * t, Vector2(t, t))
		for k in range(-int(t), int(t), maxi(4, int(t / 5.0))):
			var p0 := cell.position + Vector2(maxf(0, k), maxf(0, -k))
			var p1 := cell.position + Vector2(minf(t, k + t), minf(t, t - k))
			ci.draw_line(p0, p1, Color(Palette.AREA_ALLY, 0.8), maxf(1.5, t / 20.0))
		ci.draw_rect(cell.grow(1), Palette.AREA_ALLY, false, maxf(2.0, t / 14.0))
		_bang(ci, cell, t)
	# the aim: brackets on a creature picked, a crosshair on a point, an arrow for a direction
	var a := Vector2(origin) * t + half   # from the square the area is worked out from
	if o.get("selected") != null:
		var sel: Vector2i = o["selected"]
		var b := Vector2(sel) * t + half
		ci.draw_dashed_line(a, b, Color(Palette.TARGET, 0.8), 2.0, 6.0, true)
		_brackets(ci, Rect2(Vector2(sel) * t, Vector2(t, t)).grow(3), Palette.TARGET, t)
	elif str(o.get("target", "")) == "point":
		var c := Vector2(o["point"]) * t + half
		var col := Palette.TARGET if o.get("in_range", true) else Palette.MISS
		ci.draw_dashed_line(a, c, Color(col, 0.6), 1.5, 5.0, true)
		ci.draw_arc(c, t * 0.32, 0, TAU, 20, col, 2.0, true)
		ci.draw_line(c - Vector2(t * 0.45, 0), c - Vector2(t * 0.15, 0), col, 2.0)
		ci.draw_line(c + Vector2(t * 0.15, 0), c + Vector2(t * 0.45, 0), col, 2.0)
		ci.draw_line(c - Vector2(0, t * 0.45), c - Vector2(0, t * 0.15), col, 2.0)
		ci.draw_line(c + Vector2(0, t * 0.15), c + Vector2(0, t * 0.45), col, 2.0)
		if not o.get("in_range", true):
			ci.draw_line(c - Vector2(t * 0.25, t * 0.25), c + Vector2(t * 0.25, t * 0.25), col, 2.5)
			ci.draw_line(c + Vector2(-t * 0.25, t * 0.25), c + Vector2(t * 0.25, -t * 0.25), col, 2.5)
	elif o.get("directional", false):
		var dir := Vector2(Rules.direction_8(origin, o["point"])) if str(o.get("shape", "")) != "line" else (Vector2(o["point"] - origin)).normalized()
		if str(o.get("shape", "")) != "line":
			dir = dir.normalized()
		var tip := a + dir * t * 1.05
		ci.draw_line(a + dir * t * 0.45, tip, Palette.TARGET, 3.0, true)
		ci.draw_line(tip, tip - dir * t * 0.25 + dir.orthogonal() * t * 0.18, Palette.TARGET, 3.0, true)
		ci.draw_line(tip, tip - dir * t * 0.25 - dir.orthogonal() * t * 0.18, Palette.TARGET, 3.0, true)


## The targeting mode (BoardView.targeting) onto canvas `ci` with squares `tile` px wide: the
## squares in reach and sight (`reach`: [near, far], BoardView.targeting_squares), the foes in
## reach ringed, the line from `drawn_origin` (where the shooter is drawn, in squares) to the
## chosen target, brackets on it, its cover mark. Both boards draw it: the top-down board on its
## effects layer, the 2.5D board on its floor overlay (0.13.0 T4: scripts/view3d/overlays_3d.gd).
static func draw_targeting(ci: CanvasItem, t: Dictionary, reach: Array, drawn_origin: Vector2, tile: int) -> void:
	var half := Vector2(tile, tile) / 2
	for p in reach[0]:
		var cell := Rect2(Vector2(p) * tile, Vector2(tile, tile)).grow(-2)
		ci.draw_rect(cell, Color(1.0, 0.85, 0.45, 0.12))
		ci.draw_rect(cell, Color(1.0, 0.85, 0.45, 0.35), false, 1.0)
	for p in reach[1]:
		ci.draw_rect(Rect2(Vector2(p) * tile, Vector2(tile, tile)).grow(-2), Color(0.85, 0.6, 0.35, 0.18), false, 1.0)
	for p in t.get("targets", []):   # foes in reach: a square ring (foes' shape, Palette)
		ci.draw_rect(Rect2(Vector2(p) * tile, Vector2(tile, tile)).grow(-1), Color(Palette.TARGET, 0.55), false, 1.5)
	if t.has("selected"):
		var sel: Vector2i = t["selected"]
		# from where the hero is drawn (its walk may still be playing), not only where it stands
		var a: Vector2 = drawn_origin * tile + half
		var b := Vector2(sel) * tile + half
		var disadv := int(t.get("mode", 0)) < 0
		var col := Palette.TARGET_DISADV if disadv else Palette.TARGET
		if disadv:   # Disadvantage: a dotted line and a hatched square, not only a colour
			ci.draw_dashed_line(a, b, Color(col, 0.85), 2.0, 2.5, true)
			var cell := Rect2(Vector2(sel) * tile, Vector2(tile, tile))
			for k in range(-tile, tile, 6):
				var p0 := cell.position + Vector2(maxf(0, k), maxf(0, -k))
				var p1 := cell.position + Vector2(minf(tile, k + tile), minf(tile, tile - k))
				ci.draw_line(p0, p1, Color(col, 0.45), 1.5)
		else:
			ci.draw_dashed_line(a, b, Color(col, 0.8), 2.0, 6.0, true)
		if int(t.get("cover", 0)) > 0:   # behind cover: a shield with its +2 or +5 (Palette "cover")
			draw_cover_mark(ci, Rect2(Vector2(sel) * tile, Vector2(tile, tile)), int(t["cover"]), tile)
		var rc := Rect2(Vector2(sel) * tile, Vector2(tile, tile)).grow(3)
		var arm := 9.0
		for corner in [rc.position, Vector2(rc.end.x, rc.position.y), rc.end, Vector2(rc.position.x, rc.end.y)]:
			var sx := 1.0 if corner.x == rc.position.x else -1.0
			var sy := 1.0 if corner.y == rc.position.y else -1.0
			ci.draw_line(corner, corner + Vector2(arm * sx, 0), col, 3.0)
			ci.draw_line(corner, corner + Vector2(0, arm * sy), col, 3.0)


## A shield on the top-left of square `cell` with the AC bonus (+2 or +5): the target is behind
## cover (Palette "cover": the shape and the number are the cue).
static func draw_cover_mark(ci: CanvasItem, cell: Rect2, bonus: int, t: float) -> void:
	var s := t * 0.56
	var o := cell.position + Vector2(-s * 0.4, -s * 0.4)
	var pts := PackedVector2Array([o, o + Vector2(s, 0), o + Vector2(s, s * 0.55), o + Vector2(s * 0.5, s), o + Vector2(0, s * 0.55)])
	ci.draw_colored_polygon(pts, Color(0.08, 0.06, 0.05, 0.9))
	var ring := pts.duplicate()
	ring.append(pts[0])
	ci.draw_polyline(ring, Palette.COVER, maxf(1.5, t / 20.0), true)
	ci.draw_string(ThemeDB.fallback_font, o + Vector2(0, s * 0.66), "+%d" % bonus, HORIZONTAL_ALIGNMENT_CENTER, s, maxi(9, int(s * 0.56)), Palette.COVER)


static func _brackets(ci: CanvasItem, rc: Rect2, col: Color, t: float) -> void:
	var arm := t * 0.28
	for corner in [rc.position, Vector2(rc.end.x, rc.position.y), rc.end, Vector2(rc.position.x, rc.end.y)]:
		var sx := 1.0 if corner.x == rc.position.x else -1.0
		var sy := 1.0 if corner.y == rc.position.y else -1.0
		ci.draw_line(corner, corner + Vector2(arm * sx, 0), col, 3.0)
		ci.draw_line(corner, corner + Vector2(0, arm * sy), col, 3.0)


## A "!" in a dark round badge over the square's top right: an ally the area would hit.
static func _bang(ci: CanvasItem, cell: Rect2, t: float) -> void:
	var c := Vector2(cell.end.x - t * 0.12, cell.position.y + t * 0.12)
	var r := t * 0.2
	ci.draw_circle(c, r, Color(0.08, 0.06, 0.05, 0.92))
	ci.draw_arc(c, r, 0, TAU, 16, Palette.AREA_ALLY, 1.5, true)
	ci.draw_string(ThemeDB.fallback_font, c + Vector2(-r, r * 0.6), "!", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, maxi(8, int(r * 1.6)), Palette.AREA_ALLY)


## A tiny picture of an area on open floor (the spell bar's tooltip, the radial, the dev
## gallery): the caster (a circle) and the area (Rules.spell_area, the same squares), drawn
## in `rect`. A spell without an area draws its range as a line to one target.
static func draw_mini(ci: CanvasItem, e: Dictionary, rect: Rect2) -> void:
	var tiles: Array[Vector2i] = []
	var caster := Vector2i.ZERO
	var point := Vector2i.ZERO
	if e.has("area"):
		var size := int(e["area"].get("size_tiles", 1))
		if str(e.get("target", "")) == "point":
			point = Vector2i(mini(int(e.get("range_tiles", 0)), size + 2), 0)
		else:
			point = Vector2i(size, 0)
		tiles = Rules.spell_area(e, caster, point, null)
	else:
		point = Vector2i(clampi(int(e.get("range_tiles", 1)), 1, 6), 0)
	var lo := Vector2i(0, 0)
	var hi := Vector2i(0, 0)
	var all: Array = [caster, point]
	all.append_array(tiles)
	for p in all:
		lo = Vector2i(mini(lo.x, p.x), mini(lo.y, p.y))
		hi = Vector2i(maxi(hi.x, p.x), maxi(hi.y, p.y))
	var span := Vector2(hi - lo + Vector2i.ONE)
	var cell := floorf(minf(rect.size.x / maxf(span.x, 3.0), rect.size.y / maxf(span.y, 3.0)))
	cell = maxf(cell, 2.0)
	var off := rect.position + (rect.size - span * cell) / 2.0 - Vector2(lo) * cell
	ci.draw_rect(rect, Color(0.05, 0.04, 0.03, 0.6))
	for p in tiles:
		ci.draw_rect(Rect2(off + Vector2(p) * cell, Vector2(cell, cell)).grow(-0.5), Color(Palette.AREA, 0.75))
	if tiles.is_empty():
		ci.draw_dashed_line(off + Vector2(0.5, 0.5) * cell, off + (Vector2(point) + Vector2(0.5, 0.5)) * cell, Color(Palette.TARGET, 0.9), maxf(1.0, cell * 0.15), maxf(2.0, cell * 0.5))
		ci.draw_rect(Rect2(off + Vector2(point) * cell, Vector2(cell, cell)).grow(-0.5), Color(Palette.FOE, 0.85), false, 1.0)
	ci.draw_circle(off + (Vector2(caster) + Vector2(0.5, 0.5)) * cell, cell * 0.42, Palette.FRIEND)
