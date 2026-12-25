class_name StatusIcons
extends RefCounted
## Status icons (roadmap 0.8.0 T4): a creature's or hero's conditions (and Concentration) as
## small badges on its map token, its turn-bar chip, its party row, the examine panel and the
## tooltip, each with its name and a one-line rule. View only.
##
## Reads, read-only, what the conditions engine (0.8.0 T1) keeps on a creature or hero:
## `conditions`: [{id, source?, duration?}], and the spellcasting engine (T2) `concentration`
## (a spell id or {spell}). Names and one-line rules come from data/rules/conditions.json
## (T1: `conditions.<id>.name` and `summary` / `rule`), with the SRD 5.2.1 wording below until
## that file exists. Pictures: art/ui/status/<id>.png by file name (AssetLibrary; T1 adds the
## game-icons.net set), else a drawn badge: a dark disc in the condition's own colour with its
## letter, so each still reads without art.

const DATA_PATH := "res://data/rules/conditions.json"
const ART := "ui/status/"
## SRD 5.2.1 Rules Glossary, Conditions (and Concentration), in one line each: shown until the
## conditions data (0.8.0 T1) gives its own. SRD-derived: from the System Reference Document 5.2.1
## by Wizards of the Coast LLC, CC-BY-4.0 (attribution: docs/LEGAL.md).
const FALLBACK := {
	"blinded": ["Blinded", "Can't see; attacks against it have Advantage, its attacks have Disadvantage."],
	"frightened": ["Frightened", "Disadvantage on checks and attacks while it can see the source; can't move closer to it."],
	"grappled": ["Grappled", "Speed 0; Disadvantage on attacks against anyone but the grappler."],
	"incapacitated": ["Incapacitated", "No actions, bonus actions or reactions; can't concentrate."],
	"invisible": ["Invisible", "Its attacks have Advantage, attacks against it Disadvantage."],
	"paralyzed": ["Paralyzed", "Incapacitated, Speed 0; fails Str and Dex saves; hits within 5 ft are critical."],
	"poisoned": ["Poisoned", "Disadvantage on attack rolls and ability checks."],
	"prone": ["Prone", "Crawls; Disadvantage on its attacks; attacks within 5 ft have Advantage, farther ones Disadvantage."],
	"restrained": ["Restrained", "Speed 0; attacks against it have Advantage, its attacks and Dex saves Disadvantage."],
	"unconscious": ["Unconscious", "Incapacitated and Prone; fails Str and Dex saves; hits within 5 ft are critical."],
	"stunned": ["Stunned", "Incapacitated; fails Str and Dex saves; attacks against it have Advantage."],
	"charmed": ["Charmed", "Can't attack the charmer; the charmer has Advantage on social checks against it."],
	"concentration": ["Concentrating", "Keeps a spell going; taking damage calls for a Constitution save (DC 10 or half the damage)."],
}
## Each condition's own badge colour (a second cue is its letter and its name in words).
const TINTS := {
	"blinded": Color("8a8a9a"), "frightened": Color("cc79a7"), "grappled": Color("e69f00"), "incapacitated": Color("b8b8c8"),
	"invisible": Color("56b4e9"), "paralyzed": Color("f0e442"), "poisoned": Color("3fc79a"), "prone": Color("d9743a"),
	"restrained": Color("e69f00"), "unconscious": Color("6b6276"), "stunned": Color("f0e442"), "charmed": Color("cc79a7"),
	"concentration": Color("56b4e9"),
}

static var _data: Dictionary = {}
static var _loaded := false
static var art := AssetLibrary.new("res://art/")
## Tests and the dev gallery: {id: {name, summary}} used before the data file.
static var info_override: Dictionary = {}


## The statuses on creature or hero `c`, in a fixed order (conditions as listed, then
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
				src = str(entry.get("source", ""))
				dur = duration_words(entry.get("duration", entry.get("until", "")))
			else:
				id = str(entry)
			if id == "" or seen.has(id):
				continue
			seen[id] = true
			out.append(_item(id, src, dur))
	var conc = c.get("concentration", null)
	if conc != null and str(conc) != "" and str(conc) != "{}":
		var spell := str(conc.get("spell", conc.get("id", ""))) if typeof(conc) == TYPE_DICTIONARY else str(conc)
		var it := _item("concentration", spell, "")
		if spell != "":
			it["name"] = "Concentrating on %s" % _spell_name(spell)
			it["words"] = "%s: %s" % [it["name"], it["rule"]]
		out.append(it)
	return out


static func _item(id: String, src: String, dur: String) -> Dictionary:
	var inf := info(id)
	var words := "%s: %s" % [inf["name"], inf["rule"]] if str(inf["rule"]) != "" else str(inf["name"])
	if dur != "":
		words += " (%s)" % dur
	return {"id": id, "name": inf["name"], "rule": inf["rule"], "source": src, "duration": dur, "words": words}


## {name, rule} of a condition id: the data file's, else the SRD line above, else the id.
static func info(id: String) -> Dictionary:
	if info_override.has(id):
		var o: Dictionary = info_override[id]
		return {"name": str(o.get("name", id.capitalize())), "rule": str(o.get("summary", o.get("rule", "")))}
	_load()
	if _data.has(id) and typeof(_data[id]) == TYPE_DICTIONARY:
		var d: Dictionary = _data[id]
		var rule := ""
		for k in ["summary", "rule", "short", "text", "description"]:
			if str(d.get(k, "")) != "":
				rule = str(d[k])
				break
		return {"name": str(d.get("name", id.capitalize())), "rule": rule}
	if FALLBACK.has(id):
		return {"name": FALLBACK[id][0], "rule": FALLBACK[id][1]}
	var words := id.replace("_", " ")
	return {"name": words.left(1).to_upper() + words.substr(1), "rule": ""}


## A duration as words: a string as it is ("until the end of its next turn", "save ends"), a
## {kind, rounds?, save?} dictionary in words, "" for none.
static func duration_words(d: Variant) -> String:
	if typeof(d) == TYPE_STRING:
		return str(d).replace("_", " ")
	if typeof(d) == TYPE_DICTIONARY:
		var kind := str(d.get("kind", d.get("until", "")))
		match kind:
			"save_ends", "save":
				return "a %s save ends it" % Rules.ABILITY_NAMES.get(str(d.get("save", d.get("ability", ""))), "").strip_edges() if str(d.get("save", d.get("ability", ""))) != "" else "a save ends it"
			"end_of_turn", "turn_end":
				return "until the end of its turn"
			"start_of_turn", "turn_start":
				return "until the start of its next turn"
			"concentration":
				return "while the caster concentrates"
			"rounds":
				return "%d rounds" % int(d.get("rounds", 1))
		if d.has("rounds"):
			return "%d rounds" % int(d["rounds"])
		return kind.replace("_", " ")
	if typeof(d) == TYPE_INT or typeof(d) == TYPE_FLOAT:
		return "%d rounds" % int(d) if int(d) > 0 else ""
	return ""


## The picture for status `id` (art/ui/status/<id>.png), or null: draw_badge() then draws one.
static func texture(id: String) -> Texture2D:
	var v := art.textures(ART + id)
	return null if v.is_empty() else v[0]


## Draws a row of status badges (at most `most`; a "+n" after) at `at` (top left), each `size`
## px, onto `ci` (a token on the map, a chip, a row). Returns the width drawn.
static func draw_row(ci: CanvasItem, items: Array, at: Vector2, size: float, most: int = 4) -> float:
	var x := at.x
	var n := mini(items.size(), most)
	for i in n:
		draw_badge(ci, str(items[i]["id"]), Rect2(Vector2(x, at.y), Vector2(size, size)))
		x += size + 1.0
	if items.size() > most:
		var font := ThemeDB.fallback_font
		ci.draw_string_outline(font, Vector2(x, at.y + size * 0.85), "+%d" % (items.size() - most), HORIZONTAL_ALIGNMENT_LEFT, -1, int(size * 0.8), 3, Color(0, 0, 0, 0.85))
		ci.draw_string(font, Vector2(x, at.y + size * 0.85), "+%d" % (items.size() - most), HORIZONTAL_ALIGNMENT_LEFT, -1, int(size * 0.8), UiTheme.INK)
		x += size
	return x - at.x


## One badge: the condition's picture, or a dark disc ringed in its colour with its letter.
static func draw_badge(ci: CanvasItem, id: String, r: Rect2) -> void:
	var tex := texture(id)
	var tint: Color = TINTS.get(id, UiTheme.INK)
	var c := r.get_center()
	var rad := minf(r.size.x, r.size.y) / 2.0
	ci.draw_circle(c, rad, Color(0.06, 0.04, 0.03, 0.92))
	if tex:
		ci.draw_texture_rect(tex, r.grow(-rad * 0.18), false, tint)
	else:
		var letter := str(info(id)["name"]).left(1).to_upper()
		var font := ThemeDB.fallback_font
		var fs := maxi(6, int(rad * 1.25))
		ci.draw_string(font, Vector2(r.position.x, c.y + fs * 0.36), letter, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, tint)
	ci.draw_arc(c, rad - 0.5, 0, TAU, 18, tint, maxf(1.0, rad * 0.16), true)


## "Prone, Poisoned" (names only), "" for none: the party row's and turn bar tooltip's words.
static func names(c: Dictionary) -> String:
	return ", ".join(PackedStringArray(of(c).map(func(it): return str(it["name"]))))


## One line per status for a tooltip: "Prone: Crawls; ... (until the end of its turn)".
static func lines(c: Dictionary) -> PackedStringArray:
	return PackedStringArray(of(c).map(func(it): return str(it["words"])))


static func _spell_name(id: String) -> String:
	var sp = GameData.spell(id) if GameData.spells.has(id) else null
	return sp.name if sp != null else id.replace("_", " ").capitalize()


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(DATA_PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if typeof(d) == TYPE_DICTIONARY:
		_data = d.get("conditions", d) if typeof(d.get("conditions", null)) == TYPE_DICTIONARY else d


## A control that shows a row of badges, sized `size` px each, with the names and rules in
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
