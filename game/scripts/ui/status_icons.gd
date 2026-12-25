class_name StatusIcons
extends RefCounted
## Status icons for conditions (0.8.0 T1; docs/ASSETS.md, Status icons): the picture for a
## condition is art/ui/status/<icon>.png (conditions.json `icon`), found by file name through
## AssetLibrary; without the file, a stand-in is drawn here: a dark disc in the condition's
## colour with a small pictogram, so every condition has a look before any art exists. The
## turn bar, the tooltip and the sheet draw them; tokens and party rows can call the same
## draw_row(). View only: reads GameData and a creature's `conditions`.

const DIR := "res://art/"
static var _art: AssetLibrary


## The condition ids `c` shows, its own, oldest first, each once (Paralyzed shows as Paralyzed,
## not also as Incapacitated).
static func ids_of(c: Dictionary) -> Array:
	var out: Array = []
	for e in c.get("conditions", []):
		var id := str(e["id"])
		if GameData.conditions.has(id) and not id in out:
			out.append(id)
	return out


## The picture for condition `id`, or null (draw() then draws the stand-in).
static func texture(id: String) -> Texture2D:
	var spec: GameData.ConditionSpec = GameData.conditions.get(id)
	if spec == null:
		return null
	if _art == null:
		_art = AssetLibrary.new(DIR)
	var list := _art.textures("ui/status/" + spec.icon)
	return list[0] if not list.is_empty() else null


## Draws condition `id`'s icon in `rect` on `ci` (during its _draw).
static func draw(ci: CanvasItem, id: String, rect: Rect2, dim: float = 1.0) -> void:
	var spec: GameData.ConditionSpec = GameData.conditions.get(id)
	if spec == null:
		return
	var tex := texture(id)
	var center := rect.get_center()
	var rad := minf(rect.size.x, rect.size.y) / 2.0
	ci.draw_circle(center, rad, Color(0.06, 0.04, 0.05, 0.9 * dim))
	if tex != null:
		ci.draw_texture_rect(tex, rect.grow(-rad * 0.12), false, Color(1, 1, 1, dim))
	else:
		draw_glyph(ci, id, center, rad * 0.72, Color(spec.color, dim))
	ci.draw_arc(center, rad, 0, TAU, 20, Color(spec.color, 0.95 * dim), maxf(1.0, rad * 0.16), true)


## A row of icons for creature `c`, from `at` (top left), `side` px each, at most `most`
## (then a "+N"). Returns the width used.
static func draw_row(ci: CanvasItem, c: Dictionary, at: Vector2, side: float, most: int = 4, dim: float = 1.0) -> float:
	var ids := ids_of(c)
	var x := 0.0
	for i in mini(ids.size(), most):
		draw(ci, ids[i], Rect2(at + Vector2(x, 0), Vector2(side, side)), dim)
		x += side + 1.0
	if ids.size() > most:
		ci.draw_string(ThemeDB.fallback_font, at + Vector2(x, side * 0.8), "+%d" % (ids.size() - most), HORIZONTAL_ALIGNMENT_LEFT, -1, int(side * 0.7), Color(1, 1, 1, dim))
		x += side
	return x


## The words for tooltips and the sheet: "Prone (until it stands): Disadvantage on its attacks..."
## one line per condition, from Conditions.describe().
static func lines(gs: Node, c: Dictionary, with_rule: bool = true) -> PackedStringArray:
	var out := PackedStringArray()
	for d in Conditions.describe(gs, c):
		var head := str(d["name"])
		if str(d["until"]) != "":
			head += " (%s)" % d["until"]
		out.append(head + ((": " + str(d["rule"])) if with_rule else ""))
	return out


## The stand-in pictogram of each condition: simple strokes in the condition's colour.
static func draw_glyph(ci: CanvasItem, id: String, c: Vector2, r: float, col: Color) -> void:
	var w := maxf(1.0, r * 0.22)
	match id:
		"blinded":   # a closed eye: an arc and a bar through it
			ci.draw_arc(c + Vector2(0, -r * 0.1), r * 0.8, PI * 0.15, PI * 0.85, 12, col, w, true)
			ci.draw_line(c + Vector2(-r * 0.9, -r * 0.7), c + Vector2(r * 0.9, r * 0.7), col, w, true)
		"frightened":   # wide eyes and an open mouth
			ci.draw_circle(c + Vector2(-r * 0.38, -r * 0.25), r * 0.22, col)
			ci.draw_circle(c + Vector2(r * 0.38, -r * 0.25), r * 0.22, col)
			ci.draw_arc(c + Vector2(0, r * 0.45), r * 0.25, 0, TAU, 12, col, w, true)
		"grappled":   # a hand closing: three fingers over a bar
			ci.draw_line(c + Vector2(-r * 0.8, r * 0.15), c + Vector2(r * 0.8, r * 0.15), col, w * 1.3, true)
			for k in 3:
				var x := (k - 1) * r * 0.45
				ci.draw_line(c + Vector2(x, -r * 0.7), c + Vector2(x, r * 0.4), col, w, true)
		"incapacitated":   # stars: a dizzy ring
			ci.draw_arc(c, r * 0.6, 0, TAU, 14, Color(col, 0.6), w * 0.7, true)
			for k in 3:
				var a := TAU * k / 3.0 - PI / 2
				ci.draw_circle(c + Vector2(cos(a), sin(a)) * r * 0.6, r * 0.2, col)
		"invisible":   # a dashed outline
			for k in 8:
				var a := TAU * k / 8.0
				ci.draw_arc(c, r * 0.75, a, a + TAU / 16.0, 4, col, w, true)
		"paralyzed":   # a lightning zigzag
			ci.draw_polyline(PackedVector2Array([c + Vector2(r * 0.3, -r * 0.9), c + Vector2(-r * 0.3, 0), c + Vector2(r * 0.25, 0), c + Vector2(-r * 0.3, r * 0.9)]), col, w, true)
		"poisoned":   # a drop
			ci.draw_circle(c + Vector2(0, r * 0.25), r * 0.45, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.85), c + Vector2(-r * 0.42, r * 0.15), c + Vector2(r * 0.42, r * 0.15)]), col)
		"prone":   # a body lying down: a head and a flat line
			ci.draw_circle(c + Vector2(-r * 0.6, r * 0.2), r * 0.22, col)
			ci.draw_line(c + Vector2(-r * 0.3, r * 0.25), c + Vector2(r * 0.85, r * 0.25), col, w * 1.3, true)
			ci.draw_line(c + Vector2(-r * 0.9, r * 0.65), c + Vector2(r * 0.9, r * 0.65), Color(col, 0.6), w * 0.7, true)
		"restrained":   # a chain: two links
			ci.draw_arc(c + Vector2(-r * 0.3, 0), r * 0.35, 0, TAU, 12, col, w, true)
			ci.draw_arc(c + Vector2(r * 0.3, 0), r * 0.35, 0, TAU, 12, col, w, true)
		"unconscious":   # Zz
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.7, -r * 0.6), c + Vector2(0, -r * 0.6), c + Vector2(-r * 0.7, r * 0.1), c + Vector2(0, r * 0.1)]), col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(r * 0.1, r * 0.15), c + Vector2(r * 0.7, r * 0.15), c + Vector2(r * 0.1, r * 0.75), c + Vector2(r * 0.7, r * 0.75)]), col, w * 0.8, true)
		_:
			ci.draw_circle(c, r * 0.4, col)
