class_name SpellUi
extends RefCounted
## The spell UI contract (docs/ARCHITECTURE.md, "Spell UI contract"; roadmap 0.8.0 T4): what
## the spell bar, the pad radial and the cast mode read about a hero's spells, and the one
## intent they send. Read-only over GameState: nothing here changes the game.
##
## A spell entry (one per spell the hero can cast now, cantrips included, in bar order):
##   {id, name, level (0: cantrip), range_tiles (0: self, 1: touch), target: "creature" |
##    "self" | "point", count? (creatures it may target, 1), ally? (meant for allies: heals,
##    Bless), area?: {shape: "sphere" | "cube" | "cone" | "line" | "emanation", size_tiles},
##    save?: ability id, attack?: true (a spell attack), dc?, bonus? (the caster's), damage?
##    ("8d6"), damage_at? ({"4": "9d6"}: by slot level), damage_type?, half_on_save? (true
##    when it has a save and damage), heal? ("2d8+3"), concentration?, time? ("action" |
##    "bonus" | "reaction" | "attack": in place of an attack of the Attack action), upcast? (words:
##    "+1d6 for each slot level above 3rd"), summary?, uses_left? (a species trait's uses: 0 dims it),
##    free? (a Tiefling's legacy spell castable at its own level without a slot, 0.10.0)}
## The cast intent:
##   {type: "cast", actor, spell, level, target?: creature or hero id, targets?: [ids] (count
##    > 1), point?: Vector2i (target "point", or the aim of an area from "self")}
## Where the entries come from, first that answers: `provider` (tests, the dev gallery), the
## spellcasting engine's `Spellcasting.ui_entries(hero)` / `ui_slots(hero)` when that class
## exists (0.8.0 T2), else the hero's own `spells` (entries, or ids of spells.json) and
## `slots` / `slots_max` ({level: n} or [n per level, index 0 unused]).

## (hero) -> Array of entries; set by tests and the dev mode. Empty: the engine or the hero.
static var provider: Callable
## (hero) -> {level: [left, max]}; as provider.
static var slot_provider: Callable

## false: read the hero's own `spells` / `slots` even with the engine there (tests of that path).
static var use_engine := true
const ORDINALS := ["cantrip", "1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th", "9th"]
static var _engine: Variant = null
static var _engine_looked := false


## The hero's spells as entries (the contract above), in bar order: cantrips first, then by
## level, then by name. At most 9 (the number keys).
static func entries(hero: Dictionary) -> Array:
	var raw: Array = []
	if provider.is_valid():
		raw = provider.call(hero)
	elif use_engine and _engine_has("ui_entries"):
		raw = _spellcasting().call("ui_entries", hero)
	else:
		var ids := {}
		for field in ["cantrips", "spells", "prepared"]:
			var list = hero.get(field, [])
			if typeof(list) != TYPE_ARRAY:
				continue
			for s in list:
				var key := str(s.get("id", "")) if typeof(s) == TYPE_DICTIONARY else str(s)
				if key == "" or ids.has(key):
					continue
				ids[key] = true
				var e := _entry_of(s, hero)
				if not e.is_empty():
					raw.append(e)
	var out: Array = []
	for e in raw:
		if typeof(e) == TYPE_DICTIONARY and str(e.get("id", "")) != "":
			out.append(normalised(e, hero))
	out.sort_custom(func(a, b):
		if int(a["level"]) != int(b["level"]):
			return int(a["level"]) < int(b["level"])
		return str(a["name"]) < str(b["name"]))
	return out.slice(0, 9)


## An entry with every key the UI reads: defaults filled, the caster's DC and attack bonus
## worked out when the entry has none (8 + PB + spellcasting modifier; PB + modifier).
static func normalised(e: Dictionary, hero: Dictionary) -> Dictionary:
	var out := e.duplicate(true)
	out["name"] = str(out.get("name", str(out["id"]).capitalize()))
	out["level"] = clampi(int(out.get("level", 0)), 0, 9)
	out["target"] = str(out.get("target", "creature"))
	if not out["target"] in ["creature", "self", "point"]:
		out["target"] = "creature"
	out["range_tiles"] = maxi(0, int(out.get("range_tiles", 0)))
	out["count"] = maxi(1, int(out.get("count", 1)))
	out["time"] = str(out.get("time", "action"))
	if not out.has("dc") or not out.has("bonus"):
		var cast := caster_numbers(hero)
		if not out.has("dc"):
			out["dc"] = cast["dc"]
		if not out.has("bonus"):
			out["bonus"] = cast["bonus"]
	if str(out.get("save", "")) != "" and str(out.get("damage", "")) != "" and not out.has("half_on_save"):
		out["half_on_save"] = true
	return out


## {dc, bonus, ability} of a spellcasting hero: SRD 5.2.1 Spells, Spell Save DC and Spell
## Attack Modifier; {dc 0, bonus 0, ability ""} for a hero whose class casts no spells.
static func caster_numbers(hero: Dictionary) -> Dictionary:
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
	if cls == null or cls.spellcasting == "" or not hero.has("abilities"):
		return {"dc": 0, "bonus": 0, "ability": ""}
	var prof := Rules.proficiency_bonus(int(hero.get("level", 1)))
	var mod := Rules.ability_modifier(int(hero["abilities"][cls.spellcasting]))
	return {"dc": 8 + prof + mod, "bonus": prof + mod, "ability": cls.spellcasting}


## Spell slots: {level: [left, max]} for every level the hero has slots at (none: {}).
static func slots(hero: Dictionary) -> Dictionary:
	if slot_provider.is_valid():
		return slot_provider.call(hero)
	if use_engine and _engine_has("ui_slots"):
		return _spellcasting().call("ui_slots", hero)
	var out := {}
	var left = hero.get("slots", {})
	var most = hero.get("slots_max", left)
	for level in range(1, 10):
		var l := _at(left, level)
		var m := maxi(_at(most, level), l)
		if m > 0:
			out[level] = [l, m]
	return out


static func _at(v: Variant, level: int) -> int:
	if typeof(v) == TYPE_DICTIONARY:
		return int(v.get(level, v.get(str(level), 0)))
	if typeof(v) == TYPE_ARRAY:
		return int(v[level]) if level < v.size() else 0
	return 0


## The slot level a cast uses by default: the spell's own level when a slot of it is left, else
## the lowest higher level with one; a cantrip 0. -1 when no slot can cast it.
static func default_level(hero: Dictionary, e: Dictionary) -> int:
	var lv := int(e["level"])
	if lv == 0 or e.get("free", false):
		return lv   # a cantrip; a Tiefling's legacy spell cast without a slot (0.10.0)
	var s := slots(hero)
	for level in range(lv, 10):
		if s.has(level) and int(s[level][0]) > 0:
			return level
	return -1


## The next slot level up (by = 1) or down (by = -1) from `level` with a slot left, no lower
## than the spell's own; `level` itself when there is none that way. Cantrips stay at 0.
static func step_level(hero: Dictionary, e: Dictionary, level: int, by: int) -> int:
	if int(e["level"]) == 0:
		return 0
	var s := slots(hero)
	var l := level + by
	while l >= int(e["level"]) and l <= 9:
		if s.has(l) and int(s[l][0]) > 0:
			return l
		l += by
	return level


## Can `hero` cast entry `e` at `level` now? {ok, why} (why: words for the bar and banner).
static func can_cast(hero: Dictionary, e: Dictionary, level: int) -> Dictionary:
	if int(hero.get("hp", 0)) <= 0:
		return {"ok": false, "why": "%s is down" % hero.get("name", "")}
	if e.has("uses_left") and int(e["uses_left"]) <= 0:
		return {"ok": false, "why": "none left (a long rest)"}   # 0.10.0: a Dragonborn's Breath Weapon
	if int(e["level"]) > 0 and not (e.get("free", false) and level == int(e["level"])):
		if level < int(e["level"]):
			return {"ok": false, "why": "no %s-level slot left" % ORDINALS[int(e["level"])]}
		var s := slots(hero)
		if not s.has(level) or int(s[level][0]) <= 0:
			return {"ok": false, "why": "no %s-level slot left" % ORDINALS[clampi(level, 1, 9)]}
	if GameState.mode == "combat":
		if GameState.current_actor() != str(hero.get("id", "")):
			return {"ok": false, "why": "not your turn"}
		var time := str(e.get("time", "action"))
		if time == "bonus" and not hero.get("has_bonus_action", true):
			return {"ok": false, "why": "bonus action used"}
		if time == "action" and not hero.get("has_action", true):
			return {"ok": false, "why": "action already used"}
		if time == "reaction":
			return {"ok": false, "why": "cast as a reaction, when it is called for"}
		if time == "attack" and not GameState.can_attack(hero):
			return {"ok": false, "why": "no attack left this turn"}   # in place of an attack (the Breath Weapon)
	return {"ok": true, "why": ""}


## The intent the cast mode sends (the contract above). targets: creature or hero ids.
static func cast_intent(hero: Dictionary, e: Dictionary, level: int, targets: Array = [], point: Variant = null) -> Dictionary:
	if e.has("throw_key") or e.has("item_key"):
		return item_intent(hero, e, level, targets, point)
	var intent := {"type": "cast", "actor": str(hero["id"]), "spell": str(e["id"]), "level": level}
	if count_at(e, level) > 1 and not targets.is_empty():
		intent["targets"] = targets.duplicate()
	elif not targets.is_empty():
		intent["target"] = str(targets[0])
	if point != null and (str(e["target"]) == "point" or e.has("area")):
		intent["point"] = point
	return intent


## 0.11.0 T2: an item aimed with the cast mode (ItemEffects.throw_entry(), item_entry()): the throw
## intent {actor, key, at} for thrown gear, else use_item {actor, key, target? / point?, level?}.
static func item_intent(hero: Dictionary, e: Dictionary, level: int, targets: Array = [], point: Variant = null) -> Dictionary:
	var key := str(e.get("throw_key", e.get("item_key", "")))
	var intent := {"type": "throw" if e.has("throw_key") else "use_item", "actor": str(hero["id"]), "key": key}
	if not targets.is_empty():
		intent["target"] = str(targets[0])
		var c := _creature(str(targets[0]))
		if e.has("throw_key") and not c.is_empty():
			intent["at"] = c["pos"]
	if point != null:
		intent["at" if e.has("throw_key") else "point"] = point
	if e.has("item_key") and level > 0:
		intent["level"] = level
	return intent


## The damage dice at a slot level: damage_at[level] when the entry lists it, else damage.
static func damage_at(e: Dictionary, level: int) -> String:
	var at = e.get("damage_at", {})
	if typeof(at) == TYPE_DICTIONARY and at.has(str(level)):
		return str(at[str(level)])
	return str(e.get("damage", ""))


## The average of a dice expression ("8d6" -> 28.0, "2d8+3" -> 12.0), 0 when not dice.
static func average(expr: String) -> float:
	var spec := Dice.parse(expr)
	if spec.is_empty():
		return 0.0
	return int(spec["count"]) * (int(spec["sides"]) + 1) / 2.0 + int(spec["modifier"])


## "Fireball  ·  3rd level  ·  150 ft  ·  20-ft Sphere  ·  DC 13 Dexterity save, half on a
## success  ·  8d6 fire (8-48)": the tooltip's and the banner's numbers line.
static func numbers_line(e: Dictionary, level: int) -> String:
	var parts := PackedStringArray([str(e["name"])])
	var lv := int(e["level"])
	parts.append("cantrip" if lv == 0 else ("%s level" % ORDINALS[clampi(level if level > 0 else lv, 1, 9)]))
	parts.append(range_words(e))
	if e.has("area"):
		parts.append(area_words(e["area"]))
	if str(e.get("save", "")) != "":
		parts.append("DC %d %s save%s" % [int(e.get("dc", 0)), Rules.ABILITY_NAMES.get(str(e["save"]), str(e["save"])), ", half on a success" if e.get("half_on_save", false) else ""])
	elif e.get("attack", false):
		parts.append("%+d to hit" % int(e.get("bonus", 0)))
	var dmg := damage_at(e, level if level > 0 else lv)
	if dmg != "":
		var spec := Dice.parse(dmg)
		var lo := int(spec.get("count", 0)) + int(spec.get("modifier", 0))
		var hi := int(spec.get("count", 0)) * int(spec.get("sides", 0)) + int(spec.get("modifier", 0))
		parts.append("%s %s (%d-%d)" % [dmg, str(e.get("damage_type", "")), maxi(lo, 0), maxi(hi, 0)] if spec.size() > 0 else dmg)
	if str(e.get("heal", "")) != "":
		parts.append("heals %s" % e["heal"])
	if e.get("concentration", false):
		parts.append("Concentration")
	if count_at(e, level) > 1:
		parts.append("up to %d creatures" % count_at(e, level))
	return "  ·  ".join(parts)


static func range_words(e: Dictionary) -> String:
	var r := int(e["range_tiles"])
	var feet := GameData.heroes.feet_per_square
	if str(e["target"]) == "self" and r == 0:
		return "self"
	if r <= 1 and str(e["target"]) != "point":
		return "touch" if r == 1 else "self"
	return "%d ft" % (r * feet)


## "20-ft Sphere", "15-ft Cone", "100-ft Line", "20-ft Cube", "15-ft Emanation".
static func area_words(a: Dictionary) -> String:
	var feet := GameData.heroes.feet_per_square
	return "%d-ft %s" % [int(a.get("size_tiles", 0)) * feet, str(a.get("shape", "")).capitalize()]


## What a cast at `point` (or at creature `target_id`) would do, for the preview and the
## banner (pure): {tiles: the area's squares (Rules.spell_area), foes: [ids], allies: [hero
## ids, the caster too], in_range, origin, odds: [{id, name, ally, chance, expected}],
## expected: the total expected damage to foes, ally_hit: expected damage to allies,
## warn: words naming the allies inside ("" for none)}. shows: (pos, awake) -> bool, which
## creatures the party sees (the map's own test): unseen ones are never counted or named.
static func preview(hero: Dictionary, e: Dictionary, level: int, point: Vector2i, target_id: String = "", shows: Callable = Callable()) -> Dictionary:
	var caster: Vector2i = hero["pos"]
	var out := {"tiles": [] as Array[Vector2i], "foes": [], "allies": [], "in_range": true, "origin": caster, "odds": [], "expected": 0.0, "ally_hit": 0.0, "warn": ""}
	var reach := int(e["range_tiles"])
	if str(e["target"]) == "point":
		out["in_range"] = Rules.squares_between(caster, point) <= reach and (GameState.dungeon == null or GameState.can_see(caster, point) or caster == point)
		out["origin"] = point
	elif str(e["target"]) == "creature" and target_id != "":
		var who := _creature(target_id)
		out["in_range"] = not who.is_empty() and Rules.squares_between(caster, who["pos"]) <= maxi(reach, 1) and (GameState.dungeon == null or GameState.can_see(caster, who["pos"]) or who["pos"] == caster)
	var tiles: Array[Vector2i] = []
	if e.has("area"):
		tiles = Rules.spell_area(e, caster, point, GameState.dungeon)
	out["tiles"] = tiles
	var hit: Array = []
	if e.has("area"):
		for p in tiles:
			var mid := GameState.monster_at(p)
			if mid != "":
				var m: Dictionary = GameState.monsters[mid]
				if not shows.is_valid() or shows.call(m["pos"], m.get("awake", true)):
					hit.append(mid)
			for hid in GameState.player_order:
				var h: Dictionary = GameState.players[hid]
				if h["pos"] == p and not h.get("dead", false):
					hit.append(hid)
	elif target_id != "":
		hit.append(target_id)
	var dmg := damage_at(e, level if level > 0 else int(e["level"]))
	var avg := average(dmg)
	var names: PackedStringArray = []
	for id in hit:
		var c := _creature(id)
		if c.is_empty():
			continue
		var ally := GameState.players.has(id)
		if ally and e.get("foes_only", false) and e.has("area"):
			continue   # Spirit Guardians: the caster's allies are spared
		(out["allies"] if ally else out["foes"]).append(id)
		var o := odds_against(hero, e, c, out["origin"])   # cover from the area's point of origin
		o["id"] = id
		o["name"] = str(c["name"])
		o["ally"] = ally
		var expected := 0.0
		if avg > 0.0 and str(e.get("heal", "")) == "":
			var full := float(Resolve.adjust_damage(GameState, c, roundi(avg), str(e.get("damage_type", "")))["amount"])
			if o.has("fail"):
				expected = full * float(o["fail"]) + (full * 0.5 * (1.0 - float(o["fail"])) if e.get("half_on_save", false) else 0.0)
			elif o.has("hit"):
				expected = full * float(o["hit"]) + average(_dice_only(dmg)) * float(o.get("crit", 0.0))
			else:
				expected = full   # no roll: it just lands (Magic Missile)
		o["expected"] = expected
		if str(e.get("heal", "")) != "":
			o["heal"] = average(str(e["heal"]))
		(out["odds"] as Array).append(o)
		if ally:
			out["ally_hit"] = float(out["ally_hit"]) + expected
			if avg > 0.0 and str(e.get("heal", "")) == "" and not e.get("ally", false):
				names.append("you" if id == str(hero["id"]) else str(c["name"]))
		else:
			out["expected"] = float(out["expected"]) + expected
	if not names.is_empty():
		if names.has("you"):   # the caster first
			names.remove_at(names.find("you"))
			names.insert(0, "you")
		out["warn"] = "hits %s too" % ", ".join(names)
	(out["odds"] as Array).sort_custom(func(a, b): return not a["ally"] and b["ally"])   # foes first
	return out


## The dice of an expression without its modifier ("2d8+3" -> "2d8"): what a crit doubles.
static func _dice_only(expr: String) -> String:
	var spec := Dice.parse(expr)
	return "%dd%d" % [int(spec["count"]), int(spec["sides"])] if not spec.is_empty() else ""


## The odds of entry `e` against creature `c` (pure): a save spell {fail: chance it fails,
## dc, save, modifier, mode, cover}; an attack spell {hit, crit, need, ac, mode, cover}; {} when
## it rolls nothing. Through Resolve's pipeline (conditions, cover from the area's origin), so
## the numbers agree with the roll.
static func odds_against(hero: Dictionary, e: Dictionary, c: Dictionary, origin: Vector2i) -> Dictionary:
	if str(e.get("save", "")) != "":
		var ability := str(e["save"])
		var extra := {"source": hero, "with": str(e["id"]), "preview": true}
		if e.has("area"):
			extra["origin"] = origin
		if e.get("ignores_cover", false):
			extra["ignores_cover"] = true
		var st := Resolve.save_test(GameState, c, ability, int(e["dc"]), extra)
		var mod := Resolve.save_modifier(GameState, c, ability) + int(st["flat"])
		var fail := 1.0 if str(st["auto_fail"]) != "" else Rules.fail_chance(mod, int(e["dc"]), int(st["mode"]))
		var cover := ""
		for b in st["bonuses"]:
			if str(b.get("cover", "")) != "":
				cover = str(b["why"])
		return {"fail": fail, "dc": int(e["dc"]), "save": ability, "modifier": mod, "mode": int(st["mode"]), "cover": cover}
	if e.get("attack", false):
		var test := Resolve.attack_test(GameState, hero, c, "spell", {"preview": true, "ignores_cover": e.get("ignores_cover", false)})
		var bonus := int(e["bonus"]) + int(test["flat"])
		var ac := int(c["ac"]) + int(test["ac_plus"])
		var h := Rules.hit_chance(bonus, ac, int(test["mode"]))
		var cover := ""
		for b in test["ac_bonus"]:
			if str(b.get("cover", "")) != "":
				cover = str(b["why"])
		return {"hit": h["hit"], "crit": h["crit"], "need": h["need"], "ac": ac, "bonus": bonus, "mode": int(test["mode"]), "cover": cover}
	return {}


## One creature's odds as the banner says it: "Goblin 65% fails (half on a save) ~9",
## "Bram 30% hit, Half Cover".
static func odds_words(o: Dictionary, e: Dictionary) -> String:
	var text := str(o.get("name", "?")).capitalize() if not o.get("ally", false) else str(o.get("name", "?"))
	if o.has("fail"):
		text += " %s fails" % Rules.percent(float(o["fail"]))
	elif o.has("hit"):
		text += " %s to hit" % Rules.percent(float(o["hit"]))
	if float(o.get("expected", 0.0)) > 0.0:
		text += " ~%d" % roundi(float(o["expected"]))
	if float(o.get("heal", 0.0)) > 0.0:
		text += " heals ~%d" % roundi(float(o["heal"]))
	if str(o.get("cover", "")) != "":
		text += " (%s)" % str(o["cover"]).get_slice(" (", 0).replace(" behind a creature", "")
	return text


static func _creature(id: String) -> Dictionary:
	if GameState.monsters.has(id):
		return GameState.monsters[id]
	return GameState.players.get(id, {})


## An entry from a hero's `spells` list: an entry already, or the id of a spell in
## spells.json (read as from_data() reads it).
static func _entry_of(s: Variant, hero: Dictionary) -> Dictionary:
	if typeof(s) == TYPE_DICTIONARY:
		return s
	var raw := _raw_spell(str(s))
	if not raw.is_empty():
		return from_data(str(s), raw, hero)
	var sp: GameData.SpellSpec = GameData.spell(str(s))
	if sp == null:
		return {}
	var e := {"id": sp.id, "name": sp.name, "level": 0, "range_tiles": sp.range / GameData.heroes.feet_per_square, "target": "creature",
		"damage": sp.damage_at(int(hero.get("level", 1))), "damage_type": sp.damage_type}
	if sp.kind == "save":
		e["save"] = sp.save
		e["half_on_save"] = false
	else:
		e["attack"] = true
	return e


static func _engine_has(method: String) -> bool:
	var sc = _spellcasting()
	if sc == null:
		return false
	for m in (sc as Script).get_script_method_list():
		if str(m["name"]) == method:
			return true
	return false


## A spell of data/srd/spells.json as an entry of the contract (0.8.0 T2's data: range and
## area sizes in feet; target "foe" | "ally" | "self" | "self_area" | "point" | "space" |
## "dying" | "dead"; kind "attack" | "save" | "auto" | "heal" | "effect"; half; casting;
## count and count_per_level; upcast {damage | heal: dice per slot level above}; foes_only).
static func from_data(id: String, d: Dictionary, hero: Dictionary = {}) -> Dictionary:
	var feet := maxi(1, GameData.heroes.feet_per_square)
	var tgt := str(d.get("target", "foe"))
	var e := {"id": id, "name": str(d.get("name", id.capitalize())), "level": int(d.get("level", 0)),
		"range_tiles": int(d.get("range", 0)) / feet, "time": str(d.get("casting", "action")),
		"count": maxi(1, int(d.get("count", 1))), "count_per_level": int(d.get("count_per_level", 0))}
	match tgt:
		"ally", "dying", "dead":
			e["target"] = "creature"
			e["ally"] = true
		"self", "self_area":
			e["target"] = "self"
		"point", "space":
			e["target"] = "point"
		_:
			e["target"] = "creature"
	if typeof(d.get("area")) == TYPE_DICTIONARY:
		var a: Dictionary = d["area"]
		e["area"] = {"shape": str(a.get("shape", "sphere")), "size_tiles": int(a.get("size", a.get("size_tiles", 0) * feet)) / feet}
	match str(d.get("kind", "")):
		"save":
			e["save"] = str(d.get("save", "dex"))
			e["half_on_save"] = bool(d.get("half", false))
		"attack":
			e["attack"] = true
	for k in ["damage", "damage_type", "heal", "concentration", "foes_only", "summary"]:
		if d.has(k):
			e[k] = d[k]
	if typeof(d.get("upgrade")) == TYPE_DICTIONARY and not hero.is_empty():   # a cantrip's dice by character level
		for lv in d["upgrade"]:
			if int(hero.get("level", 1)) >= int(lv):
				e["damage"] = str(d["upgrade"][lv])
	if e["level"] > 0 and typeof(d.get("upcast")) == TYPE_DICTIONARY:
		var up: Dictionary = d["upcast"]
		var at := {}
		for key in ["damage", "heal"]:
			if str(up.get(key, "")) != "" and str(d.get(key, "")) != "":
				for lv in range(int(e["level"]) + 1, 10):
					var more := _add_dice(str(d[key]), str(up[key]), lv - int(e["level"]))
					if more != "" and key == "damage":
						at[str(lv)] = more
				e["upcast"] = "+%s for each slot level above %s" % [up[key], ORDINALS[int(e["level"])]]
		if not at.is_empty():
			e["damage_at"] = at
	if int(e["count_per_level"]) > 0:
		e["upcast"] = "one more creature for each slot level above %s" % ORDINALS[maxi(1, int(e["level"]))]
	if str(d.get("kind", "")) == "heal" and d.get("heal_mod", false) and not hero.is_empty():
		var cast := caster_numbers(hero)
		if cast["ability"] != "":
			e["heal"] = "%s%+d" % [d["heal"], Rules.ability_modifier(int(hero["abilities"][cast["ability"]]))]
	return e


## How many creatures entry `e` may target at a slot level (count_per_level more per level).
static func count_at(e: Dictionary, level: int) -> int:
	return maxi(1, int(e.get("count", 1)) + int(e.get("count_per_level", 0)) * maxi(0, level - int(e.get("level", 0))))


## "8d6" + "1d6" x 2 -> "10d6" (the same die); "" when the dice differ.
static func _add_dice(base: String, per: String, times: int) -> String:
	var a := Dice.parse(base)
	var b := Dice.parse(per)
	if a.is_empty() or b.is_empty() or int(a["sides"]) != int(b["sides"]):
		return ""
	var n := int(a["count"]) + int(b["count"]) * times
	var mod := int(a["modifier"]) + int(b["modifier"]) * times
	return "%dd%d%s" % [n, int(a["sides"]), ("%+d" % mod) if mod != 0 else ""]


static var _raw: Dictionary = {}
static var _raw_loaded := false


## One spell of data/srd/spells.json as written there, or {}.
static func _raw_spell(id: String) -> Dictionary:
	if not _raw_loaded:
		_raw_loaded = true
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/srd/spells.json"))
		if typeof(d) == TYPE_DICTIONARY and typeof(d.get("spells")) == TYPE_DICTIONARY:
			_raw = d["spells"]
	var r = _raw.get(id, {})
	return r if typeof(r) == TYPE_DICTIONARY else {}


## The spellcasting engine (0.8.0 T2's `Spellcasting`) when the game has it, else null.
static func _spellcasting() -> Variant:
	if not _engine_looked:
		_engine_looked = true
		for c in ProjectSettings.get_global_class_list():
			if str(c["class"]) == "Spellcasting":
				_engine = load(str(c["path"]))
	return _engine
