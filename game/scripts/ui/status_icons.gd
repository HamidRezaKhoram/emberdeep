class_name StatusIcons
extends RefCounted
## Status icons (0.8.0; docs/ASSETS.md, Status icons): a creature's or hero's conditions (and
## Concentration) as small badges on its map token, its turn-bar chip, its party row, the
## examine panel, the tooltip and the sheet, each with its name and a one-line rule. View only:
## reads GameData and what the conditions engine (Conditions, track T1) and Spellcasting (T2)
## keep on a creature: `conditions` [{id, source: {id, name}, duration}] and `concentration`.
##
## The picture for a condition is art/ui/status/<icon>.png (conditions.json `icon`), found by
## file name through AssetLibrary; without the file a stand-in is drawn here: a dark disc in
## the condition's colour with a small pictogram, so every status has a look before any art.

const DIR := "res://art/"
## Statuses that aren't conditions in data/rules/conditions.json (Concentration; conditions
## Emberdeep doesn't play, should a stat block name them): SRD 5.2.1 Rules Glossary, one line
## each in our words. SRD-derived (System Reference Document 5.2.1, CC-BY-4.0; docs/LEGAL.md).
const FALLBACK := {
	"stunned": ["Stunned", "Incapacitated; fails Str and Dex saves; attacks against it have Advantage."],
	"charmed": ["Charmed", "Can't attack the charmer; the charmer has Advantage on social checks against it."],
	"concentration": ["Concentrating", "Keeps a spell going; taking damage calls for a Constitution save (DC 10 or half the damage)."],
}
## Badge colours of the statuses that have no colour in conditions.json.
const TINTS := {"stunned": Color("f0e442"), "charmed": Color("cc79a7"), "concentration": Color("56b4e9")}

static var _art: AssetLibrary
## Tests and the dev gallery: {id: {name, summary}} used before the data.
static var info_override: Dictionary = {}


## The condition ids `c` shows, its own, oldest first, each once (Paralyzed shows as Paralyzed,
## not also as Incapacitated).
static func ids_of(c: Dictionary) -> Array:
	var out: Array = []
	var list = c.get("conditions", [])
	if typeof(list) != TYPE_ARRAY:
		return out
	for e in list:
		var id := str(e.get("id", "")) if typeof(e) == TYPE_DICTIONARY else str(e)
		if GameData.conditions.has(id) and not id in out:
			out.append(id)
	return out


## The statuses on creature or hero `c`, in a fixed order (its conditions, oldest first, then
## Concentration): [{id, name, rule, source, duration, words}] (words: the tooltip's line).
static func of(c: Dictionary) -> Array:
	var out: Array = []
	var list = c.get("conditions", [])
	if typeof(list) == TYPE_ARRAY:
		var seen := {}
		for entry in list:
			var id := ""
			var src := ""
			var dur := ""
			if typeof(entry) == TYPE_DICTIONARY:
				id = str(entry.get("id", ""))
				var s = entry.get("source", "")
				src = str(s.get("name", s.get("id", ""))) if typeof(s) == TYPE_DICTIONARY else str(s)
				var d = entry.get("duration", entry.get("until", ""))
				dur = Conditions.duration_text(GameState, c, d) if typeof(d) == TYPE_DICTIONARY and d.has("until") else duration_words(d)
			else:
				id = str(entry)
			if id == "" or seen.has(id):
				continue
			seen[id] = true
			out.append(_item(id, src, dur))
	var conc = c.get("concentration", null)
	if StatusIcons.concentrating(conc):
		var spell := str(conc.get("spell", conc.get("id", ""))) if typeof(conc) == TYPE_DICTIONARY else str(conc)
		var it := _item("concentration", spell, "")
		if spell != "":
			it["name"] = "Concentrating on %s" % _spell_name(spell)
			it["words"] = "%s: %s" % [it["name"], it["rule"]]
		out.append(it)
	return out


## Whether a hero's `concentration` value says it concentrates (T2 keeps {} when it doesn't).
static func concentrating(conc: Variant) -> bool:
	if typeof(conc) == TYPE_DICTIONARY:
		return not (conc as Dictionary).is_empty() and str(conc.get("spell", conc.get("id", ""))) != ""
	return conc != null and typeof(conc) in [TYPE_STRING, TYPE_STRING_NAME] and str(conc) != ""


static func _item(id: String, src: String, dur: String) -> Dictionary:
	var inf := info(id)
	var words := "%s: %s" % [inf["name"], inf["rule"]] if str(inf["rule"]) != "" else str(inf["name"])
	if dur != "":
		words += " (%s)" % dur
	return {"id": id, "name": inf["name"], "rule": inf["rule"], "source": src, "duration": dur, "words": words}


## {name, rule} of a status id: conditions.json's, else the line above, else the id in words.
static func info(id: String) -> Dictionary:
	if info_override.has(id):
		var o: Dictionary = info_override[id]
		return {"name": str(o.get("name", id.capitalize())), "rule": str(o.get("summary", o.get("rule", "")))}
	var spec: GameData.ConditionSpec = GameData.conditions.get(id)
	if spec != null:
		return {"name": spec.name, "rule": spec.rule}
	if FALLBACK.has(id):
		return {"name": FALLBACK[id][0], "rule": FALLBACK[id][1]}
	var words := id.replace("_", " ")
	return {"name": words.left(1).to_upper() + words.substr(1), "rule": ""}


## A status's badge colour: its condition's (conditions.json `color`), else TINTS'.
static func tint(id: String) -> Color:
	var spec: GameData.ConditionSpec = GameData.conditions.get(id)
	return spec.color if spec != null else TINTS.get(id, UiTheme.INK)


## A duration as words: a string as it is ("save ends"), a {kind/until, rounds?, save?}
## dictionary in words, "" for none. (Conditions.duration_text() words the engine's own.)
static func duration_words(d: Variant) -> String:
	if typeof(d) == TYPE_STRING:
		return "" if str(d) == "permanent" else str(d).replace("_", " ")
	if typeof(d) == TYPE_DICTIONARY:
		var kind := str(d.get("kind", d.get("until", "")))
		match kind:
			"save_ends", "save", "save_end":
				var ab := str(d.get("save", d.get("ability", "")))
				return "a %s save ends it" % Rules.ABILITY_NAMES.get(ab, "").strip_edges() if ab != "" and typeof(d.get("save")) != TYPE_DICTIONARY else "a save ends it"
			"end_of_turn", "turn_end":
				return "until the end of its turn"
			"start_of_turn", "turn_start":
				return "until the start of its next turn"
			"concentration":
				return "while the caster concentrates"
			"rounds":
				return "%d rounds" % int(d.get("rounds", 1))
			"permanent", "":
				return ""
		if d.has("rounds"):
			return "%d rounds" % int(d["rounds"])
		return kind.replace("_", " ")
	if typeof(d) == TYPE_INT or typeof(d) == TYPE_FLOAT:
		return "%d rounds" % int(d) if int(d) > 0 else ""
	return ""


## The picture for status `id` (art/ui/status/<icon>.png; a condition's `icon` from its data,
## else its id), or null (draw() then draws the stand-in).
static func texture(id: String) -> Texture2D:
	var spec: GameData.ConditionSpec = GameData.conditions.get(id)
	if _art == null:
		_art = AssetLibrary.new(DIR)
	var list := _art.textures("ui/status/" + (spec.icon if spec != null else id))
	return list[0] if not list.is_empty() else null


## Draws status `id`'s icon in `rect` on `ci` (during its _draw).
static func draw(ci: CanvasItem, id: String, rect: Rect2, dim: float = 1.0) -> void:
	var col := tint(id)
	var tex := texture(id)
	var center := rect.get_center()
	var rad := minf(rect.size.x, rect.size.y) / 2.0
	ci.draw_circle(center, rad, Color(0.06, 0.04, 0.05, 0.9 * dim))
	if tex != null:
		ci.draw_texture_rect(tex, rect.grow(-rad * 0.12), false, Color(1, 1, 1, dim))
	else:
		draw_glyph(ci, id, center, rad * 0.72, Color(col, dim))
	ci.draw_arc(center, rad, 0, TAU, 20, Color(col, 0.95 * dim), maxf(1.0, rad * 0.16), true)


## One badge (the spell bar's Concentration mark, a token's row): draw() in `r`.
static func draw_badge(ci: CanvasItem, id: String, r: Rect2) -> void:
	draw(ci, id, r)


## A row of badges at `at` (top left), `side` px each, at most `most` (then a "+N"), onto
## `ci`. `what`: a creature or hero (its statuses, of()) or a list of of()'s items. Returns
## the width used.
static func draw_row(ci: CanvasItem, what: Variant, at: Vector2, side: float, most: int = 4, dim: float = 1.0) -> float:
	var items: Array = what if typeof(what) == TYPE_ARRAY else of(what)
	var x := 0.0
	for i in mini(items.size(), most):
		draw(ci, str(items[i]["id"]), Rect2(at + Vector2(x, 0), Vector2(side, side)), dim)
		x += side + 1.0
	if items.size() > most:
		var font := ThemeDB.fallback_font
		var p := at + Vector2(x, side * 0.85)
		ci.draw_string_outline(font, p, "+%d" % (items.size() - most), HORIZONTAL_ALIGNMENT_LEFT, -1, int(side * 0.8), 3, Color(0, 0, 0, 0.85 * dim))
		ci.draw_string(font, p, "+%d" % (items.size() - most), HORIZONTAL_ALIGNMENT_LEFT, -1, int(side * 0.8), Color(UiTheme.INK, dim))
		x += side
	return x


## "Prone, Poisoned" (names only), "" for none: the party row's and turn bar tooltip's words.
static func names(c: Dictionary) -> String:
	return ", ".join(PackedStringArray(of(c).map(func(it): return str(it["name"]))))


## The words for tooltips and the sheet, one line per status: lines(gs, c) gives
## "Prone (until it stands): Disadvantage on its attacks..." from Conditions.describe() (with_rule
## false: names and durations only); lines(c) gives of()'s words, Concentration included.
static func lines(a: Variant, b: Variant = null, with_rule: bool = true) -> PackedStringArray:
	if typeof(a) == TYPE_DICTIONARY:
		return PackedStringArray(of(a).map(func(it): return str(it["words"])))
	var out := PackedStringArray()
	var c: Dictionary = b if typeof(b) == TYPE_DICTIONARY else {}
	for d in Conditions.describe(a, c):
		var head := str(d["name"])
		if str(d["until"]) != "":
			head += " (%s)" % d["until"]
		out.append(head + ((": " + str(d["rule"])) if with_rule else ""))
	return out


static func _spell_name(id: String) -> String:
	var sp = GameData.spell(id) if GameData.spells.has(id) else null
	return sp.name if sp != null else id.replace("_", " ").capitalize()


## The stand-in pictogram of each status: simple strokes in its colour.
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
		"concentration":   # a focus: two rings and a dot
			ci.draw_arc(c, r * 0.75, 0, TAU, 16, col, w * 0.8, true)
			ci.draw_arc(c, r * 0.4, 0, TAU, 12, Color(col, 0.75), w * 0.7, true)
			ci.draw_circle(c, r * 0.15, col)
		_:   # its initial
			var font := ThemeDB.fallback_font
			var fs := maxi(6, int(r * 1.6))
			ci.draw_string(font, c + Vector2(-r, fs * 0.36), str(info(id)["name"]).left(1).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, col)


## A control that shows a row of badges, sized `badge` px each, with the names and rules in
## its tooltip (the turn bar's slot, the party rows, the examine panel).
class Row:
	extends Control
	var items: Array = []
	var badge := 14.0
	var most := 4

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS

	func show_items(list: Array, px: float) -> void:
		items = list
		badge = px
		custom_minimum_size = Vector2((badge + 1.0) * mini(items.size(), most) + (badge if items.size() > most else 0.0), badge if not items.is_empty() else 0.0)
		tooltip_text = "\n".join(PackedStringArray(items.map(func(it): return str(it["words"]))))
		visible = not items.is_empty()
		queue_redraw()

	func _draw() -> void:
		var w := (badge + 1.0) * mini(items.size(), most) + (badge if items.size() > most else 0.0)
		StatusIcons.draw_row(self, items, Vector2(maxf(0.0, (size.x - w) / 2.0), 0.0), badge, most)
