class_name Storyteller
extends RefCounted
## The storyteller's table (data/rules/storyteller.json; docs/AI_GAME_MASTER.md, "The
## storyteller's lines", and docs/DATA.md#the-storyteller): which game events the world's
## voice tells in the log (conditions, spells, concentration, creature traits, Heroic
## Inspiration), which sounds they play, how a fight's moments are told to the GM in the
## combat_over event, where STATE finds a hero's conditions, concentration and slots, and the
## limits on Heroic Inspiration and the GM's `inspire`.
##
## Every entry is keyed by the event type exactly as GameState emits it, so a track that names
## an event differently is matched by renaming the key in the data, not by code. An event type
## with no entry is ignored. Lines are picked by the dungeon's own RNG (never the dice), keyed
## on the game's position, so the same game tells the same lines and replays reproduce them.

const PATH := "res://data/rules/storyteller.json"
const SCHEMA := 1
## Placeholders every line may use besides its family's refine fields.
const ALWAYS := ["name"]
const MAX_LINE := 300

# --- Heroic Inspiration ---------------------------------------------------------------
static var auto_arm := true                  # a hero who gains it has it armed at once
static var rerolls: Array[String] = ["attack", "save", "check", "death_save"]   # d20 kinds it rerolls
static var gm_per_room := 1                  # the GM's inspire: at most this many per room (each level's rooms count apart)
static var gm_per_delve := 8                 # and this many in a delve
static var gm_events: Array[String] = ["player_action", "check_result"]   # only in reply to these GM events
static var gm_refuse_words: Array[String] = ["inspir"]   # refused when the player's own words ask for it
static var reason_chars := 80
# --- STATE ------------------------------------------------------------------------------
static var state_fields: Dictionary = {}     # "conditions" | "concentration" | "slots" | "slots_max" -> Array of hero keys
# --- events -----------------------------------------------------------------------------
static var fight_note_cap := 6
## type -> {line, refine: Array, who: Array, chance, unless: {field: [values]}, sound, note}
static var events: Dictionary = {}
static var classic_lines: Dictionary = {}    # line key -> Array[String]
static var named_sounds: Array[String] = []  # concrete names beyond the bases (cast_evocation, launch_fireball)


## Reads the table (GameData.load_all calls it, before the settings, which it checks).
static func load_from(r: GameData._Reader) -> void:
	if r.data.has("schema") and r.int_("schema", SCHEMA, SCHEMA, SCHEMA) != SCHEMA:
		return
	var ins := r.child("inspiration")
	auto_arm = ins.bool_("auto_arm", true)
	rerolls = []
	for k in ins.strings("rerolls", ["attack", "save", "check", "death_save"]):
		if k in ["attack", "save", "check", "death_save", "initiative"]:
			rerolls.append(k)
		else:
			ins.fail("rerolls", "'%s' is not a d20 test kind (attack, save, check, death_save, initiative)" % k)
	var gm := ins.child("gm")
	gm_per_room = gm.int_("per_room", 1, 0, 20)
	gm_per_delve = gm.int_("per_delve", 8, 0, 200)
	gm_events = gm.strings("events", ["player_action", "check_result"])
	gm_refuse_words = []
	for w in gm.array("refuse_when_asked"):
		if typeof(w) == TYPE_STRING and not str(w).strip_edges().is_empty():
			gm_refuse_words.append(str(w).strip_edges().to_lower())
		else:
			gm.fail("refuse_when_asked", "every entry must be non-empty text")
	reason_chars = gm.int_("reason_chars", 80, 8, 200)
	state_fields = {}
	var sf := r.child("state_fields")
	for key in ["conditions", "concentration", "slots", "slots_max"]:
		state_fields[key] = sf.strings(key, [key])
	fight_note_cap = r.int_("fight_notes", 6, 0, 30)
	events = {}
	var ev := r.child("events")
	for type in ev.keys():
		var e := ev.child(type)
		var entry := {
			"line": e.str_("line", ""), "refine": [], "who": [], "chance": e.float_("chance", 0.0, 0.0, 1.0),
			"unless": {}, "when": {}, "sound": e.str_("sound", ""), "note": e.str_("note", ""),
		}
		for f in e.array("refine"):
			if typeof(f) == TYPE_STRING and _is_id(str(f)):
				entry["refine"].append(str(f))
			else:
				e.fail("refine", "every entry must be an event field name")
		for f in e.array("who"):
			if typeof(f) == TYPE_STRING and _is_id(str(f)):
				entry["who"].append(str(f))
			else:
				e.fail("who", "every entry must be an event field name")
		for key in ["unless", "when"]:
			var cond = e.data.get(key, {})
			if typeof(cond) != TYPE_DICTIONARY:
				e.fail(key, "expected {field: [values]}")
				continue
			for f in cond:
				if typeof(cond[f]) == TYPE_ARRAY:
					entry[key][str(f)] = cond[f].map(func(v): return str(v).to_lower())
				else:
					e.fail(key, "%s: expected a list of values" % f)
		if entry["line"] != "" and not _is_id(entry["line"]):
			e.fail("line", "'%s' must be lowercase letters, digits and underscores" % entry["line"])
			entry["line"] = ""
		if entry["sound"] != "" and not _is_id(entry["sound"]):
			e.fail("sound", "'%s' must be lowercase letters, digits and underscores" % entry["sound"])
			entry["sound"] = ""
		var bad := placeholder_problem(entry["note"], entry["refine"])
		if bad != "":
			e.fail("note", bad)
			entry["note"] = ""
		events[type] = entry
	classic_lines = read_lines(r.child("classic_lines"))
	GMItems.load_from(r.child("gm_items"), r.child("item_lines"))   # 0.11.0 T5: the GM's give_item limits, item lines
	named_sounds = []
	for n in r.array("named_sounds"):
		if typeof(n) == TYPE_STRING and _is_id(str(n)):
			named_sounds.append(str(n))
		else:
			r.fail("named_sounds", "every entry must be a sound name (lowercase letters, digits, underscores)")


## A world's or the classic dungeon's event lines: {key: [lines]}, each key a line family
## ("cast") or a family refined by one value ("cast.fireball"), each line within MAX_LINE and
## with only the placeholders its family knows. Problems go to r; bad lines are dropped.
static func read_lines(r: GameData._Reader) -> Dictionary:
	var out := {}
	for key in r.keys():
		var family := str(key).get_slice(".", 0)
		var sub := str(key).substr(family.length() + 1) if "." in str(key) else ""
		var fields := refine_fields(family)
		if fields.is_empty() and not family in families():
			r.fail(key, "'%s' is not a line family of data/rules/storyteller.json (%s)" % [family, ", ".join(families())])
			continue
		if "." in str(key) and (not _is_id(sub) or fields.is_empty()):
			r.fail(key, "refine a family by one lowercase id ('cast.fireball'), and only a family with refine fields")
			continue
		var lines: Array[String] = []
		for line in r.strings(key, []):
			var t := line.strip_edges()
			if t.length() > MAX_LINE:
				r.fail(key, "a line is %d characters, at most %d" % [t.length(), MAX_LINE])
				t = t.left(MAX_LINE)
			var bad := placeholder_problem(t, fields)
			if bad != "":
				r.fail(key, bad)
				continue
			lines.append(t)
		if not lines.is_empty():
			out[str(key)] = lines
	return out


## Every line family the table uses.
static func families() -> Array[String]:
	var out: Array[String] = []
	for type in events:
		var f: String = events[type]["line"]
		if f != "" and not f in out:
			out.append(f)
	out.sort()
	return out


## The fields that refine a family (the union over its entries).
static func refine_fields(family: String) -> Array:
	var out: Array = []
	for type in events:
		if events[type]["line"] == family:
			for f in events[type]["refine"]:
				if not f in out:
					out.append(f)
	return out


## "" or what is wrong with a line's {placeholders}.
static func placeholder_problem(text: String, fields: Array) -> String:
	var re := RegEx.create_from_string("\\{([^}]*)\\}")
	for m in re.search_all(text):
		var p := m.get_string(1)
		if not (p in ALWAYS or p in fields):
			return "unknown placeholder {%s} (use %s)" % [p, ", ".join((ALWAYS + fields).map(func(x): return "{%s}" % x))]
	return ""


static func _is_id(s: String) -> bool:
	return RegEx.create_from_string("^[a-z][a-z0-9_]*$").search(s) != null


# --- events -----------------------------------------------------------------------------

## The line keys an event may use, most specific first: cast.fireball, cast.evocation, cast.
static func line_keys(ev: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var entry: Dictionary = events.get(str(ev.get("type", "")), {})
	if entry.is_empty() or entry["line"] == "":
		return out
	for f in entry["refine"]:
		var v := field_value(ev, f)
		if v != "":
			out.append("%s.%s" % [entry["line"], v])
	out.append(entry["line"])
	return out


## Which sound files an event may play, most specific first (AudioDirector.sound_for falls
## back to this for event types it doesn't know): cast_fireball, cast_evocation, cast.
static func sounds_for(ev: Dictionary) -> Array[String]:
	GameData.ensure_loaded()
	var out: Array[String] = []
	var entry: Dictionary = events.get(str(ev.get("type", "")), {})
	if entry.is_empty() or entry["sound"] == "" or not applies(entry, ev):
		return out
	for f in entry["refine"]:
		var v := field_value(ev, f)
		if v != "":
			out.append("%s_%s" % [entry["sound"], v])
	out.append(entry["sound"])
	return out


## The sound names: each entry's base and the named_sounds (their templated forms: sound_patterns()).
static func sound_bases() -> Array[String]:
	GameData.ensure_loaded()
	var out: Array[String] = []
	for type in events:
		var s: String = events[type]["sound"]
		if s != "" and not s in out:
			out.append(s)
	for n in named_sounds:
		if not n in out:
			out.append(n)
	out.sort()
	return out


static func sound_patterns() -> Array[String]:
	GameData.ensure_loaded()
	var out: Array[String] = []
	for type in events:
		var s: String = events[type]["sound"]
		for f in events[type]["refine"]:
			var p := "%s_<%s>" % [s, f]
			if s != "" and not p in out:
				out.append(p)
	return out


## An event field as an id ("fireball", "paralyzed"), lowercased. A spell's school comes from
## spells.json when the event doesn't carry it.
## Whether an entry speaks of event `ev` at all: every field of its `when` has one of the
## values listed (a concentration event only when it ends badly: {on: [false], why: [...]}).
static func applies(entry: Dictionary, ev: Dictionary) -> bool:
	var when: Dictionary = entry.get("when", {})
	for f in when:
		if not field_value(ev, f) in when[f]:
			return false
	return true


static func field_value(ev: Dictionary, field: String) -> String:
	var v = ev.get(field)
	if (v == null or str(v) == "") and field == "school":
		var spec = GameData.spells.get(str(ev.get("spell", "")))
		if spec != null and "school" in spec:
			v = spec.get("school")
	if v == null or typeof(v) not in [TYPE_STRING, TYPE_STRING_NAME, TYPE_INT, TYPE_BOOL]:
		return ""
	return str(v).strip_edges().to_lower().replace(" ", "_")


## A field's value as words: a spell's name from spells.json, else the id in words
## ("pack_tactics" -> "Pack Tactics").
static func display(field: String, value: String) -> String:
	if field == "spell":
		var spec = GameData.spells.get(value)
		if spec != null and "name" in spec:
			return str(spec.get("name"))
	return value.capitalize()


## The creature an event is about (its id), from the entry's `who` fields.
static func who(ev: Dictionary) -> String:
	var entry: Dictionary = events.get(str(ev.get("type", "")), {})
	for f in entry.get("who", []):
		if str(ev.get(f, "")) != "":
			return str(ev[f])
	return ""


## A creature's name for a line: a hero's own name, "the hob of the hill" for a creature.
static func name_of(gs: Node, id: String) -> String:
	if gs.players.has(id):
		return str(gs.players[id]["name"])
	if gs.monsters.has(id):
		return "the " + str(gs.monsters[id]["name"])
	return "someone"


## A line or note with its placeholders filled, its first letter capitalized.
static func fill(text: String, gs: Node, ev: Dictionary) -> String:
	var out := text.replace("{name}", name_of(gs, who(ev)))
	var entry: Dictionary = events.get(str(ev.get("type", "")), {})
	for f in entry.get("refine", []):
		out = out.replace("{%s}" % f, display(f, field_value(ev, f)))
	return out.left(1).to_upper() + out.substr(1) if out != "" else out


## The world's (or the classic dungeon's) lines for the event's most specific key that has any.
static func lines_for(ev: Dictionary, world: WorldSetting) -> Array:
	var table: Dictionary = world.event_lines if world != null else classic_lines
	for key in line_keys(ev):
		if table.has(key) and not (table[key] as Array).is_empty():
			return table[key]
	return []


## Called by GameState._emit() for every event: a line in the log now and then (chance), and a
## note for the GM's combat_over text. Changes only the log and gs.story_notes, through
## GameState; deterministic (the dungeon's RNG keyed on the game's position).
static func on_event(gs: Node, type: String, ev: Dictionary) -> void:
	var entry = events.get(type)
	if entry == null or not applies(entry, ev):
		return
	if gs.mode == "combat" and entry["note"] != "" and gs.story_notes.size() < fight_note_cap:
		var note := fill(entry["note"], gs, ev)
		if not note in gs.story_notes:
			gs.story_notes.append(note)
	if entry["line"] == "" or float(entry["chance"]) <= 0.0 or gs.dungeon == null:
		return
	for f in entry["unless"]:
		if field_value(ev, f) in entry["unless"][f]:
			return
	var lines := lines_for(ev, gs.world())
	if lines.is_empty():
		return
	var rng: RandomNumberGenerator = gs.dungeon.rng_for("story:%s:%s:%d:%d:%d" % [type, who(ev), gs.round_num, gs.turn_index, gs.log_entries.size()])
	if rng.randf() >= float(entry["chance"]):
		return
	gs.add_log("gm", fill(str(lines[rng.randi() % lines.size()]), gs, ev))


## The fight's moments for the GM's combat_over event: " In the fight: Ann cast Bless; ..." or "".
static func notes_text(notes: Array) -> String:
	if notes.is_empty():
		return ""
	return " In the fight: %s." % "; ".join(notes)


# --- STATE (GameMaster.build_message) -----------------------------------------------------

## What STATE adds to a hero's party entry, only the keys that apply: conditions (names),
## concentrating (a spell's name), slots ("1st 2/3, 2nd 0/2"), inspiration ("armed" or "held").
## Read from the hero's keys named in state_fields, so a track's own layout is a data change.
static func hero_state(h: Dictionary) -> Dictionary:
	GameData.ensure_loaded()
	var out := {}
	var conds := conditions_of(h)
	if not conds.is_empty():
		out["conditions"] = conds
	var conc: Variant = _first(h, "concentration")
	var spell := ""
	if typeof(conc) == TYPE_DICTIONARY:
		spell = str(conc.get("spell", conc.get("id", "")))
	elif typeof(conc) in [TYPE_STRING, TYPE_STRING_NAME]:
		spell = str(conc)
	if spell != "":
		out["concentrating"] = display("spell", spell.to_lower())
	var most: Variant = _first(h, "slots_max")
	if most == null and h.has("slots"):
		most = Spellcasting.slots_max(h)   # the spellcasting engine keeps only what is left: the class table gives the rest
	var slots := slots_text(_first(h, "slots"), most)
	if slots != "":
		out["slots"] = slots
	if h.get("inspiration", false):
		out["inspiration"] = "armed" if h.get("inspiration_armed", false) else "held"
	return out


## A creature's or hero's conditions as names ("Paralyzed"), from a list of {id} or of ids,
## or a dictionary keyed by id.
static func conditions_of(c: Dictionary) -> Array:
	var v = _first(c, "conditions")
	var ids: Array = []
	if typeof(v) == TYPE_ARRAY:
		for e in v:
			if typeof(e) == TYPE_DICTIONARY:
				ids.append(str(e.get("id", e.get("condition", ""))))
			else:
				ids.append(str(e))
	elif typeof(v) == TYPE_DICTIONARY:
		ids = v.keys().map(func(k): return str(k))
	var out: Array = []
	for id in ids:
		var n := display("condition", id.strip_edges().to_lower())
		if n != "" and not n in out:
			out.append(n)
	return out


## "1st 2/3, 2nd 0/2" from slots left and the most (a list by level, or {level: n}); "" if none.
static func slots_text(left: Variant, most: Variant) -> String:
	var l := _by_level(left)
	var m := _by_level(most)
	var parts: Array = []
	for lvl in range(1, 10):
		if l.has(lvl) or m.has(lvl):
			var n := int(l.get(lvl, 0))
			parts.append(("%s %d/%d" % [_ordinal(lvl), n, int(m[lvl])]) if m.has(lvl) else ("%s %d" % [_ordinal(lvl), n]))
	return ", ".join(parts)


static func _by_level(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) == TYPE_ARRAY:
		for i in v.size():
			if typeof(v[i]) in [TYPE_INT, TYPE_FLOAT] and int(v[i]) >= 0:
				out[i + 1] = int(v[i])
	elif typeof(v) == TYPE_DICTIONARY:
		for k in v:
			if str(k).is_valid_int() and typeof(v[k]) in [TYPE_INT, TYPE_FLOAT]:
				out[int(str(k))] = int(v[k])
	return out


static func _ordinal(n: int) -> String:
	return str(n) + ("st" if n == 1 else ("nd" if n == 2 else ("rd" if n == 3 else "th")))


static func _first(c: Dictionary, what: String) -> Variant:
	for k in state_fields.get(what, [what]):
		if c.has(k) and c[k] != null:
			return c[k]
	return null
