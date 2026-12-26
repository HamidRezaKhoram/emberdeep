class_name RunStats
extends RefCounted
## The run's numbers for the end screen (0.10.0 T1), counted from the event stream alone:
## GameState._emit() feeds every event it emits, in order, and `reset` starts again. Nothing
## here reads the game's state, so a test can recount the same events its own way and must
## get the same totals (tests/test_run.gd). Saved with the game (to_dict / from_dict: a delve
## loaded halfway keeps what it had counted), never part of the state hash.
##
## Heroes are told from creatures by their ids ("h1", "h2" ...; creatures are "m..."), as
## GameState gives them.
##
## The numbers (to_dict()):
##   rooms          door_open events (a new room each)
##   levels         the deepest level reached (descend `level`, 1 before any)
##   fights, rounds combat_start events; the highest turn_start `round` of each fight, summed
##   felled         {creature key: how many}, felled_names {key: its name}, felled_total
##   dealt, taken   {hero id: damage}: a hero's attack, ranged_attack, spell_hit and Weapon
##                  Mastery damage, and the damage of a creature's save against the hero's spell
##                  or feature (`by`); damage a hero took from attacks, shots, spells, its own
##                  saves and traps
##   crits, ones    {hero id: count}: a hero's critical hits (attack, ranged_attack); natural 1s
##                  on the hero's own d20s (attacks, checks, saves of every kind, death saves)
##   downs          {hero id: times dropped to 0 HP} (hero_down)
##   revives        [[by, whom]]: each time a hero came back from 0 HP (revived) and who did it:
##                  the `by` of the heal that followed, or the hero itself (a natural 20, waking
##                  up stable)
##   potions        {hero id: potions given or drunk} (healed from a consumable, by `by`)
##   spells         {hero id: spells cast}, spell_kinds {spell name: casts}
##   threat, threat_of, portents  the clock's last step, its size, the portents it brought (text)
##   secrets, secrets_of          the world's secrets known, of how many
##   fallen         [hero ids] in the order they died (hero_die)
##   lair_felled    the dread creature fell (lair_felled)

const SAVE_TYPES := ["save", "rider_save", "condition_save", "concentration_save", "death_save", "check_success", "check_fail"]

var d: Dictionary = {}
var _fight_round := 0
var _pending: Array = []   # heroes revived whose healer is not known yet


func _init() -> void:
	reset()


func reset() -> void:
	d = {"rooms": 0, "levels": 1, "fights": 0, "rounds": 0, "felled": {}, "felled_names": {}, "felled_total": 0,
		"dealt": {}, "taken": {}, "crits": {}, "ones": {}, "downs": {}, "revives": [], "potions": {},
		"spells": {}, "spell_kinds": {}, "threat": 0, "threat_of": 0, "portents": [], "secrets": 0, "secrets_of": 0,
		"fallen": [], "lair_felled": false}
	_fight_round = 0
	_pending = []


static func is_hero(id: Variant) -> bool:
	return str(id).begins_with("h")


func _add(key: String, id: Variant, n: int) -> void:
	var t: Dictionary = d[key]
	t[str(id)] = int(t.get(str(id), 0)) + n


## One event, in the order GameState emitted it.
func feed(ev: Dictionary) -> void:
	var type := str(ev.get("type", ""))
	if not _pending.is_empty() and not type in ["healed", "condition_off", "condition_on"]:
		for who in _pending:
			d["revives"].append([who, who])   # up again by themselves
		_pending = []
	match type:
		"reset":
			reset()
		"door_open":
			d["rooms"] = int(d["rooms"]) + 1
		"descend":
			d["levels"] = maxi(int(d["levels"]), int(ev.get("level", 1)))
		"combat_start":
			d["fights"] = int(d["fights"]) + 1
			_fight_round = 0
		"turn_start":
			_fight_round = maxi(_fight_round, int(ev.get("round", 0)))
		"combat_end":
			d["rounds"] = int(d["rounds"]) + _fight_round
			_fight_round = 0
		"monster_die":
			_add("felled", ev.get("key", "?"), 1)
			d["felled_names"][str(ev.get("key", "?"))] = str(ev.get("name", ""))
			d["felled_total"] = int(d["felled_total"]) + 1
		"attack", "ranged_attack":
			var by = ev.get("attacker", "")
			var to = ev.get("target", "")
			var dmg := int(ev.get("damage", 0))
			if is_hero(by):
				_add("dealt", by, dmg)
				if ev.get("crit", false):
					_add("crits", by, 1)
				if int(ev.get("natural", 0)) == 1:
					_add("ones", by, 1)
			if is_hero(to):
				_add("taken", to, dmg)
		"spell_hit":
			if is_hero(ev.get("attacker", "")):
				_add("dealt", ev["attacker"], int(ev.get("damage", 0)))
			if is_hero(ev.get("target", "")):
				_add("taken", ev["target"], int(ev.get("damage", 0)))
		"mastery":
			if is_hero(ev.get("actor", "")) and int(ev.get("damage", 0)) > 0:
				_add("dealt", ev["actor"], int(ev["damage"]))
		"trap_triggered":
			if is_hero(ev.get("actor", "")):
				_add("taken", ev["actor"], int(ev.get("damage", 0)))
		"hero_down":
			_add("downs", ev.get("actor", "?"), 1)
		"revived":
			_pending.append(str(ev.get("actor", "")))
		"healed":
			var who := str(ev.get("actor", ""))
			if who in _pending:
				_pending.erase(who)
				d["revives"].append([str(ev.get("by", who)) if str(ev.get("by", "")) != "" else who, who])
			if (GameData.consumable_named(str(ev.get("item", ""))) != null or str(ev.get("item_id", "")).begins_with("potion_of_healing")) and is_hero(ev.get("by", "")):
				_add("potions", ev["by"], 1)
		"spell_cast":
			_add("spells", ev.get("actor", "?"), 1)
			_add("spell_kinds", ev.get("name", ev.get("spell", "?")), 1)
		"threat":
			d["threat"] = int(ev.get("clock", 0))
			d["threat_of"] = int(ev.get("of", 0))
			if int(ev.get("portent", -1)) >= 0:
				d["portents"].append(str(ev.get("text", "")))
		"secret_revealed":
			d["secrets"] = int(ev.get("known", 0))
			d["secrets_of"] = int(ev.get("of", 0))
		"hero_die":
			d["fallen"].append(str(ev.get("actor", "")))
		"lair_felled":
			d["lair_felled"] = true
	if type == "save":   # a creature's save against a hero's spell or feature, or a hero's own
		var dmg := int(ev.get("damage", 0))
		if is_hero(ev.get("actor", "")):
			_add("taken", ev["actor"], dmg)
		elif is_hero(ev.get("by", "")):
			_add("dealt", ev["by"], dmg)
	if type in SAVE_TYPES and is_hero(ev.get("actor", "")) and int(ev.get("natural", 0)) == 1:
		_add("ones", ev["actor"], 1)


## The numbers so far (a copy).
func to_dict() -> Dictionary:
	var out := d.duplicate(true)
	if not _pending.is_empty():   # a revive still waiting for its healer counts as by themselves
		for who in _pending:
			out["revives"].append([who, who])
	return out


## What a save carried (untrusted file): only the known keys, of the right kinds.
func from_dict(v: Variant) -> void:
	reset()
	if typeof(v) != TYPE_DICTIONARY:
		return
	for k in d:
		if v.has(k) and typeof(v[k]) == typeof(d[k]):
			d[k] = v[k].duplicate(true) if (v[k] is Dictionary or v[k] is Array) else v[k]


## The sum of a per-hero table ("dealt", "taken" ...).
static func total(stats: Dictionary, key: String) -> int:
	var n := 0
	for k in stats.get(key, {}):
		n += int(stats[key][k])
	return n
