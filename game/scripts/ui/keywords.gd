class_name Keywords
extends RefCounted
## Game words in tooltips (ROADMAP 0.9.0 T3 "keywords", DESIGN_NOTES 9.3; the idea is Slay the
## Spire's keyword tooltips): Bloodied, Prone, Advantage, Cover, Concentration, every
## condition, Opportunity Attack, Reaction, Bonus Action, Saving Throw... are coloured and
## underlined wherever a tooltip says them, and the long tooltip (held Alt / pad Y) adds each
## one's rule. The words and rules: conditions.json (each condition's name and `rule`) and
## data/rules/glossary.json (our words after the SRD 5.2.1 Rules Glossary, CC-BY-4.0).
## Matching is by whole word, case as the data writes each form, longest first.
##
## Public API (MapTooltip, T2's HUD, tests):
##   Keywords.entry(id) -> {id, name, short, rule, color, kind: "condition"|"glossary", played} or {}
##   Keywords.lookup(word) -> the entry a form names ("Prone", "free swing"), or {}
##   Keywords.find(text) -> [{id, start, length, form}] the keywords in `text`, in order
##   Keywords.markup(text) -> BBCode for a RichTextLabel: escaped, keywords coloured and underlined
##   Keywords.rules(text) -> ["Prone: Its only movement option...", ...] one per keyword found
##   Keywords.color(id) -> the keyword's colour (a condition's own, else KEYWORD), readable on panels
##   Keywords.ids() -> every keyword id; Keywords.refs(rule) -> the [[Name]]s a rule names

const GLOSSARY_PATH := "res://data/rules/glossary.json"
const KEYWORD := Color("f0c070")   # glossary words: the candle gold (UiTheme.CANDLE)
const PANEL := Color("2a211a")     # the tooltip's panel (UiTheme "HintPanel"): colours are checked against it

static var _entries: Dictionary = {}     # id -> entry
static var _forms: Array = []            # [form, id], longest form first
static var _regex: RegEx
static var errors: Array[String] = []


static func ensure_loaded() -> void:
	if _entries.is_empty():
		reload()


## Reads the glossary and the conditions again (tests; the dev mode's data reload).
static func reload() -> void:
	_entries.clear()
	_forms.clear()
	errors.clear()
	GameData.ensure_loaded()
	for id in GameData.conditions:
		var c: GameData.ConditionSpec = GameData.conditions[id]
		_add(str(id), {"id": str(id), "name": c.name, "short": c.rule, "rule": c.rule, "color": _readable(c.color),
			"kind": "condition", "played": true}, [c.name])
	var data = JSON.parse_string(FileAccess.get_file_as_string(GLOSSARY_PATH))
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("terms")) != TYPE_DICTIONARY:
		errors.append("%s: missing or not valid JSON" % GLOSSARY_PATH)
	else:
		for id in data["terms"]:
			var t = data["terms"][id]
			if typeof(t) != TYPE_DICTIONARY or str(t.get("name", "")) == "" or str(t.get("rule", "")) == "":
				errors.append("%s: %s: needs a name and a rule" % [GLOSSARY_PATH, id])
				continue
			if _entries.has(str(id)):
				errors.append("%s: %s: already a condition" % [GLOSSARY_PATH, id])
				continue
			var forms: Array = t.get("forms", [t["name"]])
			if not forms.has(t["name"]):
				forms = [t["name"]] + forms
			_add(str(id), {"id": str(id), "name": str(t["name"]), "short": str(t.get("short", t["rule"])), "rule": str(t["rule"]),
				"color": KEYWORD, "kind": "glossary", "played": bool(t.get("played", true))}, forms)
	_forms.sort_custom(func(a, b): return a[0].length() > b[0].length() if a[0].length() != b[0].length() else a[0] < b[0])
	var alts := PackedStringArray()
	for f in _forms:
		alts.append(_regex_escape(str(f[0])))
	_regex = RegEx.new()
	# whole words: no letter or digit just before or after (a form may hold spaces or a hyphen)
	_regex.compile("(?<![A-Za-z0-9])(" + "|".join(alts) + ")(?![A-Za-z0-9])")


static func _add(id: String, e: Dictionary, forms: Array) -> void:
	_entries[id] = e
	for f in forms:
		var s := str(f)
		for other in _forms:
			if other[0] == s and other[1] != id:
				errors.append("keyword form '%s' names both %s and %s" % [s, other[1], id])
		_forms.append([s, id])


static func ids() -> Array:
	ensure_loaded()
	return _entries.keys()


static func entry(id: String) -> Dictionary:
	ensure_loaded()
	return _entries.get(id, {})


## The entry that a form names, exactly as written ("Prone", "free swing"), else by its
## name in any case ("prone"); {} when none.
static func lookup(word: String) -> Dictionary:
	ensure_loaded()
	for f in _forms:
		if f[0] == word:
			return _entries[f[1]]
	for id in _entries:
		if str(_entries[id]["name"]).to_lower() == word.to_lower():
			return _entries[id]
	return {}


static func color(id: String) -> Color:
	return entry(id).get("color", KEYWORD)


## The keywords in `text`, in order: [{id, start, length, form}].
static func find(text: String) -> Array:
	ensure_loaded()
	var out: Array = []
	if _regex == null or text == "":
		return out
	for m in _regex.search_all(text):
		var form := m.get_string(1)
		for f in _forms:
			if f[0] == form:
				out.append({"id": f[1], "start": m.get_start(1), "length": form.length(), "form": form})
				break
	return out


## `text` as BBCode: brackets escaped, each keyword in its colour and underlined (the
## underline is the second cue besides colour).
static func markup(text: String) -> String:
	var found := find(text)
	var out := ""
	var at := 0
	for k in found:
		out += _esc(text.substr(at, int(k["start"]) - at))
		out += "[color=#%s][u]%s[/u][/color]" % [color(str(k["id"])).to_html(false), _esc(str(k["form"]))]
		at = int(k["start"]) + int(k["length"])
	return out + _esc(text.substr(at))


## One line per keyword in `text` (each once, in the order met): "Prone: <its rule>".
static func rules(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var seen := {}
	for k in find(text):
		var id := str(k["id"])
		if seen.has(id):
			continue
		seen[id] = true
		var e := entry(id)
		out.append("%s: %s" % [e["name"], str(e["rule"]).replace("[[", "").replace("]]", "")])
	return out


## The [[Name]] references in a rule (each should name a keyword: a test checks).
static func refs(rule: String) -> Array:
	var re := RegEx.new()
	re.compile("\\[\\[([^\\]]+)\\]\\]")
	var out: Array = []
	for m in re.search_all(rule):
		out.append(m.get_string(1))
	return out


## WCAG contrast ratio of two colours (1 to 21).
static func contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


static func _lum(c: Color) -> float:
	var f := func(v: float) -> float: return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * f.call(c.r) + 0.7152 * f.call(c.g) + 0.0722 * f.call(c.b)


## A condition's colour lightened until it reads at 4.5:1 on the tooltip's panel.
static func _readable(c: Color) -> Color:
	var out := c
	var guard := 0
	while contrast(out, PANEL) < 4.5 and guard < 20:
		out = out.lightened(0.1)
		guard += 1
	return out


static func _esc(t: String) -> String:
	return t.replace("[", "[lb]")


static func _regex_escape(s: String) -> String:
	var out := ""
	for ch in s:
		if ch in "\\^$.|?*+()[]{}-":
			out += "\\" + ch
		else:
			out += ch
	return out
