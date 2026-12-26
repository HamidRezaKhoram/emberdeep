class_name Difficulty
extends RefCounted
## Difficulty (ROADMAP 0.10.0): Story, Standard, Grim and custom sliders. The data is
## balance.json `difficulty` (docs/DATA.md, Difficulty); each knob scales or replaces one
## number of the rules, read through this class where the rules use it. Standard is every
## knob at its standard value, which is the rules exactly: a Standard delve rolls the same
## dice, emits the same events and saves the same file as before difficulty existed.
##
## The public API (the lobby, the end screen, the title screen, tests):
##   Difficulty.options()            [{id, label, blurb}] in the lobby's order (story, standard, grim, custom)
##   Difficulty.knobs()              [{id, label, min, max, step, standard, format}] for custom's sliders
##   Difficulty.label(d)             "Story", "Custom" for an id or a resolved difficulty
##   Difficulty.summary(d)           ["Foes per room: x0.75", ...] the knobs that differ from standard
##   Difficulty.describe(d)          "Story" or "Custom (Foes per room x0.9, Potions to start 3)"
##   Difficulty.resolve(choice)      {id, values: {knob: value}}: every knob, clamped (choice: an id,
##                                   or {id: "custom", values: {...}}; anything else is standard)
##   Difficulty.preset_values(id)    {knob: value}, every knob, for a preset (custom: standard's)
##   Difficulty.is_standard(d)       every knob at its standard value
## A new game takes GameState.difficulty_choice (set it just before GameState.new_game(); it is
## used once, then back to standard); the game's own is GameState.difficulty.

const STANDARD := "standard"
const CUSTOM := "custom"
## The knobs the rules read (each needs a hook where its number is used). Data may tune each
## knob's label, range and the presets' values, but not add knobs.
const KNOB_IDS: Array[String] = ["encounter_share", "monster_chance", "starting_potions", "potions_found", "mercy", "xp_share", "long_rest_interrupt"]
const POTION := "a potion of healing"

static var _knobs: Array = []        # [{id, label, min, max, step, standard, format}]
static var _presets: Dictionary = {} # id -> {label, blurb, values}
static var _order: Array = []


## Reads balance.json `difficulty` (GameData.load_all, after the balance).
static func load_from(r: GameData._Reader) -> void:
	_knobs = []
	_presets = {}
	_order = []
	var b: GameData.Balance = GameData.balance
	var sec := r.child("difficulty") if r.data.has("difficulty") else GameData._Reader.new({}, r.path + ".difficulty", GameData._scratch())
	var kr := sec.child("knobs") if sec.data.has("knobs") else GameData._Reader.new({}, sec.path + ".knobs", GameData._scratch())
	for id in KNOB_IDS:
		var std := _standard_of(id, b)
		var k := {"id": id, "label": id.capitalize(), "min": std, "max": std, "step": 0.0, "standard": std, "format": "times"}
		if kr.data.has(id):
			var e := kr.child(id)
			k["label"] = e.str_("label", k["label"])
			k["min"] = e.float_("min", std, 0.0, 100.0)
			k["max"] = e.float_("max", std, float(k["min"]), 100.0)
			k["step"] = e.float_("step", 0.0, 0.0, 100.0)
			k["format"] = e.str_("format", "times") if e.data.has("format") else "times"
			if not k["format"] in ["times", "percent", "count"]:
				e.fail("format", "must be times, percent or count")
				k["format"] = "times"
			if std < float(k["min"]) - 0.0001 or std > float(k["max"]) + 0.0001:
				e.fail("standard", "the standard value %s is outside min..max" % str(std))
		_knobs.append(k)
	for key in kr.keys():
		if not key in KNOB_IDS:
			kr.fail(key, "is not a knob the rules read (%s)" % ", ".join(KNOB_IDS))
	var pr := sec.child("presets") if sec.data.has("presets") else GameData._Reader.new({}, sec.path + ".presets", GameData._scratch())
	for id in pr.keys():
		var e := pr.child(id)
		var values := {}
		var vr := e.child("values") if e.data.has("values") else GameData._Reader.new({}, e.path + ".values", GameData._scratch())
		for kid in vr.keys():
			var k := knob(kid)
			if k.is_empty():
				vr.fail(kid, "is not a knob")
				continue
			values[kid] = _clamp(k, vr.float_(kid, float(k["standard"]), float(k["min"]), float(k["max"])))
		_presets[id] = {"label": e.str_("label", str(id).capitalize()), "blurb": e.str_("blurb", "") if e.data.has("blurb") else "", "values": values}
	if not _presets.has(STANDARD):
		_presets[STANDARD] = {"label": "Standard", "blurb": "", "values": {}}
	elif not _presets[STANDARD]["values"].is_empty():
		pr.fail(STANDARD, "values: must be empty (standard is the rules as they are)")
		_presets[STANDARD]["values"] = {}
	if not _presets.has(CUSTOM):
		_presets[CUSTOM] = {"label": "Custom", "blurb": "", "values": {}}
	for id in sec.strings("order", []) if sec.data.has("order") else []:
		if _presets.has(id) and not id in _order:
			_order.append(id)
	for id in _presets:
		if not id in _order:
			_order.append(id)


## A knob's standard value: the number the rules use today.
static func _standard_of(id: String, b: GameData.Balance) -> float:
	match id:
		"monster_chance":
			return b.monster_chance
		"starting_potions":
			return float(b.starting_items.count(POTION))
		"long_rest_interrupt":
			return b.long_rest_interrupt_chance
		"mercy":
			return 0.0
	return 1.0


static func _clamp(k: Dictionary, v: float) -> float:
	v = clampf(v, float(k["min"]), float(k["max"]))
	if str(k["format"]) == "count":
		v = roundf(v)
	return v


# --- the API --------------------------------------------------------------------------

static func options() -> Array:
	GameData.ensure_loaded()
	var out: Array = []
	for id in _order:
		out.append({"id": id, "label": str(_presets[id]["label"]), "blurb": str(_presets[id]["blurb"])})
	return out


static func knobs() -> Array:
	GameData.ensure_loaded()
	return _knobs.duplicate(true)


static func knob(id: String) -> Dictionary:
	for k in _knobs:
		if k["id"] == id:
			return k
	return {}


static func preset_values(id: String) -> Dictionary:
	GameData.ensure_loaded()
	var out := {}
	for k in _knobs:
		out[k["id"]] = float(k["standard"])
	if _presets.has(id):
		out.merge(_presets[id]["values"], true)
	return out


## {id, values} with every knob: a preset's values, or (custom) the given values clamped onto
## standard's. Untrusted input (a host's lobby, a save, a replay): unknown ids are standard,
## unknown knobs dropped, numbers clamped to each slider.
static func resolve(choice: Variant) -> Dictionary:
	GameData.ensure_loaded()
	var id := STANDARD
	var given := {}
	if typeof(choice) == TYPE_STRING or typeof(choice) == TYPE_STRING_NAME:
		id = str(choice)
	elif typeof(choice) == TYPE_DICTIONARY:
		id = str(choice.get("id", STANDARD))
		if typeof(choice.get("values")) == TYPE_DICTIONARY:
			given = choice["values"]
	if not _presets.has(id):
		id = STANDARD
	var values := preset_values(id)
	if id == CUSTOM:
		for kid in given:
			var k := knob(str(kid))
			if not k.is_empty() and typeof(given[kid]) in [TYPE_INT, TYPE_FLOAT]:
				values[str(kid)] = _clamp(k, float(given[kid]))
	return {"id": id, "values": values}


static func is_standard(d: Dictionary) -> bool:
	var values: Dictionary = d.get("values", {})
	for k in _knobs:
		if absf(float(values.get(k["id"], k["standard"])) - float(k["standard"])) > 0.00001:
			return false
	return true


static func label(d: Variant) -> String:
	GameData.ensure_loaded()
	var id := str(d.get("id", STANDARD)) if typeof(d) == TYPE_DICTIONARY else str(d)
	return str(_presets[id]["label"]) if _presets.has(id) else str(_presets[STANDARD]["label"])


## The knobs that differ from standard, one line each: "Foes per room: x0.75".
static func summary(d: Dictionary) -> Array:
	var out: Array = []
	var values: Dictionary = d.get("values", {})
	for k in _knobs:
		var v := float(values.get(k["id"], k["standard"]))
		if absf(v - float(k["standard"])) > 0.00001:
			out.append("%s: %s" % [k["label"], format_value(k, v)])
	return out


## "x0.75", "35 %", "3".
static func format_value(k: Dictionary, v: float) -> String:
	match str(k.get("format", "times")):
		"percent":
			return Rules.percent(v)
		"count":
			return str(int(round(v)))
	return "x%s" % String.num(v, 2)


## "Story", or for custom "Custom (Foes per room x0.9, Potions to start 3)".
static func describe(d: Dictionary) -> String:
	var name := label(d)
	if str(d.get("id", STANDARD)) != CUSTOM:
		return name
	var parts := summary(d).map(func(s): return str(s).replace(": ", " "))
	return name + (" (%s)" % ", ".join(parts) if not parts.is_empty() else " (as standard)")


# --- what the rules read (GameState's difficulty) ---------------------------------------

## A command line's difficulty: "story", "grim", "custom:encounter_share=0.8,mercy=2" -> a choice
## for resolve() (an id, or {id: "custom", values}).
static func parse(text: String) -> Variant:
	if not text.begins_with(CUSTOM):
		return text
	var values := {}
	for part in text.trim_prefix(CUSTOM).trim_prefix(":").split(",", false):
		if part.contains("="):
			values[part.get_slice("=", 0).strip_edges()] = part.get_slice("=", 1).to_float()
	return {"id": CUSTOM, "values": values}


## The value of `id` for the game in `gs` (its standard value when the game has none).
static func value(gs: Node, id: String) -> float:
	var d: Dictionary = gs.difficulty if gs != null else {}
	var values: Dictionary = d.get("values", {})
	if values.has(id):
		return float(values[id])
	var k := knob(id)
	return float(k.get("standard", 1.0))


static func differs(gs: Node, id: String) -> bool:
	return absf(value(gs, id) - float(knob(id).get("standard", 1.0))) > 0.00001


## The share of new rooms with creatures (encounters.monster_chance at standard).
static func monster_chance(gs: Node) -> float:
	return value(gs, "monster_chance") if differs(gs, "monster_chance") else GameData.balance.monster_chance


## x a room's XP budget (1 at standard).
static func encounter_share(gs: Node) -> float:
	return value(gs, "encounter_share") if differs(gs, "encounter_share") else 1.0


static func xp_share(gs: Node) -> float:
	return value(gs, "xp_share") if differs(gs, "xp_share") else 1.0


static func long_rest_interrupt(gs: Node) -> float:
	return value(gs, "long_rest_interrupt") if differs(gs, "long_rest_interrupt") else GameData.balance.long_rest_interrupt_chance


## How many times this delve the GM may still show mercy.
static func mercy_left(gs: Node) -> int:
	return maxi(0, int(round(value(gs, "mercy"))) - int(gs.mercy_used))


## A new hero's inventory: balance.json starting_items with its potions of healing made
## `starting_potions` (the same list at standard).
static func starting_items(gs: Node) -> Array:
	var items: Array = []   # untyped, as heroes' inventories always were (the state hash sees the difference)
	for n in GameData.balance.starting_items:
		items.append(n)
	if not differs(gs, "starting_potions"):
		return items
	var want := int(round(value(gs, "starting_potions")))
	var out: Array = items.filter(func(n): return n != POTION)
	var at := items.find(POTION)
	at = out.size() if at < 0 else mini(at, out.size())
	for i in want:
		out.insert(at, POTION)
	return out


## After a new room's contents are rolled (GameState._populate_room): potions_found below 1
## takes away some of the potions just placed, above 1 may add one, each on the room's own
## difficulty RNG, so the room's other draws (and standard games) never change.
## `first_item`: the index in gs.items of the first item placed in this room.
static func adjust_room_potions(gs: Node, room: Dictionary, first_item: int) -> void:
	if not differs(gs, "potions_found"):
		return
	var scale := value(gs, "potions_found")
	var rng: RandomNumberGenerator = gs.dungeon.rng_for("difficulty:potions:%d" % int(room["id"]))
	if scale < 1.0:
		for i in range(gs.items.size() - 1, first_item - 1, -1):
			if str(gs.items[i]["name"]) == POTION and rng.randf() >= scale:
				gs.items.remove_at(i)
		return
	# Above 1: one more potion with the chance that makes rooms hold `scale` times the potions
	# they would (a room's own chance of a potion is item_chance x the potions' share of items).
	var share := float(GameData.flavor_items.count(POTION)) / maxf(1.0, float(GameData.flavor_items.size()))
	var extra := (scale - 1.0) * GameData.balance.item_chance * share
	while extra > 0.0:
		if rng.randf() < minf(extra, 1.0):
			gs._place_item(POTION, room, rng)
		extra -= 1.0


## The text for the start of a delve's log ("" at standard, which logs nothing new).
static func start_line(d: Dictionary) -> String:
	return "" if is_standard(d) and str(d.get("id", STANDARD)) == STANDARD else "Difficulty: %s." % describe(d)


## What a save, a snapshot and the hash keep: {} for a standard game (left out, so those
## stay as they were before difficulty).
static func saved(d: Dictionary) -> Dictionary:
	if str(d.get("id", STANDARD)) == STANDARD:
		return {}
	return {"id": str(d["id"]), "values": d.get("values", {}).duplicate()}
