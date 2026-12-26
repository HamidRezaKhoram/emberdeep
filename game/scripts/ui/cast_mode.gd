class_name CastMode
extends RefCounted
## The cast mode (roadmap 0.8.0 T4): after a spell is picked from the spell bar (keys 1-9, a
## click) or the pad's spell wheel, the player aims it, sees what it would do, and casts. View
## state only: the one thing it makes is the "cast" intent of the spell UI contract
## (SpellUi.cast_intent), which main.gd sends. docs/INPUT.md, "Casting".
##
## How it aims, by the spell's target (SpellUi entries):
##   creature  the move keys (or Tab) step through the foes in range and sight (the heroes for a
##             spell meant for allies: `ally`); a click picks one. A spell for
##             several creatures (count > 1) adds each pick; casting again casts with those.
##   point     the move keys move the point a square (never out of range), Tab jumps it to the
##             next creature in sight; the mouse puts it where it points.
##   self      an area from the caster (Cone, Cube, Line): the move keys turn it 45 degrees
##             towards the way pressed, Tab points it at the next creature, the mouse aims it;
##             an Emanation just goes round the caster.
## Before a cast that would catch an ally (the caster too) the first press asks, naming them,
## and the next press casts (DESIGN_NOTES B4: show the odds; telegraph).

var hero_id := ""
var entry: Dictionary = {}
var level := 0
var point := Vector2i.ZERO
var candidates: Array = []    # creature and hero ids this spell may target (creature spells)
var index := 0
var picks: Array = []         # chosen so far (count > 1)
## The warning shown by the last press (an ally inside): the next press with the same aim casts.
var armed := ""
## (pos: Vector2i, awake: bool) -> bool: the creatures the party sees (BoardView.shows_creature).
var shows: Callable
## The bar slot (0-8) the spell came from, for the bar's highlight.
var slot := -1


## Starts aiming `e` (a SpellUi entry) for hero `id`. Returns false (and stays inactive) when
## the hero can't act.
func begin(id: String, e: Dictionary, bar_slot: int = -1) -> bool:
	if not GameState.players.has(id) or int(GameState.players[id]["hp"]) <= 0:
		return false
	var hero: Dictionary = GameState.players[id]
	hero_id = id
	entry = SpellUi.normalised(e, hero)
	slot = bar_slot
	level = SpellUi.default_level(hero, entry)
	if level < 0:
		level = int(entry["level"])
	picks = []
	armed = ""
	index = 0
	_find_candidates()
	point = hero["pos"]
	match str(entry["target"]):
		"point":
			if not candidates.is_empty():
				point = _pos_of(str(candidates[0]))
		"self":
			if _directional():
				var foe := _nearest_foe(maxi(int(entry["area"]["size_tiles"]), int(entry["range_tiles"])))
				point = _pos_of(foe) if foe != "" else Vector2i(hero["pos"]) + Vector2i(maxi(1, int(entry["area"]["size_tiles"])), 0)
	return true


func active() -> bool:
	return hero_id != ""


func end() -> void:
	hero_id = ""
	entry = {}
	candidates = []
	picks = []
	armed = ""
	slot = -1


func hero() -> Dictionary:
	return GameState.players.get(hero_id, {})


## Re-reads the creatures after a change (one fell, a snapshot came in). False when the
## cast can't go on (the hero is down or gone): main.gd then puts the mode away.
func refresh() -> bool:
	if not active() or not GameState.players.has(hero_id) or int(GameState.players[hero_id]["hp"]) <= 0 or GameState.game_over:
		return false
	var keep := selected()
	_find_candidates()
	index = maxi(0, candidates.find(keep)) if keep != "" else 0
	picks = picks.filter(func(id): return candidates.has(id))
	return true


## The creature the cast would target now (creature spells), or "".
func selected() -> String:
	if str(entry.get("target", "")) != "creature" or candidates.is_empty():
		return ""
	return str(candidates[clampi(index, 0, candidates.size() - 1)])


## An area that goes out from the caster in a direction (Cone, Cube, Line).
func _directional() -> bool:
	return entry.has("area") and str(entry["target"]) == "self" and str(entry["area"].get("shape", "")) in ["cone", "cube", "line"]


## A move key in the cast mode.
func move(dir: Vector2i) -> void:
	armed = ""
	var h := hero()
	match str(entry["target"]):
		"creature":
			step(1 if dir.x > 0 or dir.y > 0 else -1)
		"point":
			var to := point + dir
			if Rules.squares_between(h["pos"], to) <= int(entry["range_tiles"]):
				point = to
		"self":
			if _directional():
				var cur := Rules.direction_8(h["pos"], point)
				var want := Rules.DIRS_8.find(dir)
				var at := Rules.DIRS_8.find(cur)
				if want >= 0 and at >= 0 and want != at:
					var cw := posmod(want - at, 8)
					at = posmod(at + (1 if cw <= 4 else -1), 8)   # 45 degrees towards the key
				var d: Vector2i = Rules.DIRS_8[at]
				point = Vector2i(h["pos"]) + d * maxi(1, int(entry["area"]["size_tiles"]))


## Tab: the next (or previous) creature: picked, or the point or the aim put on it.
func step(by: int) -> void:
	armed = ""
	if candidates.is_empty():
		return
	index = posmod(index + by, candidates.size())
	if str(entry["target"]) != "creature":
		point = _pos_of(str(candidates[index]))


## The mouse over `tile`: a creature spell picks the creature there (if it may), a point spell
## moves its point there (in range), an area from the caster turns to it.
func aim_at(tile: Vector2i) -> void:
	var h := hero()
	match str(entry["target"]):
		"creature":
			for i in candidates.size():
				if _pos_of(str(candidates[i])) == tile:
					if i != index:
						armed = ""
					index = i
		"point":
			if tile != point and Rules.squares_between(h["pos"], tile) <= int(entry["range_tiles"]):
				point = tile
				armed = ""
		"self":
			if _directional() and tile != Vector2i(h["pos"]) and tile != point:
				point = tile
				armed = ""


## The slot level one up or down (SpellUi.step_level): upcasting.
func change_level(by: int) -> void:
	var l := SpellUi.step_level(hero(), entry, level, by)
	if l != level:
		level = l
		armed = ""


## What the cast would do now (SpellUi.preview) plus the creature picked.
func preview() -> Dictionary:
	var h := hero()
	if h.is_empty():
		return {}
	var target := selected()
	var p := SpellUi.preview(h, entry, level, point, target, shows)
	p["selected"] = target
	return p


## A press of the cast key (or a click on the aim). Returns {send: intent} to cast now,
## {ask: words} when it waits for one more press (an ally inside, more creatures to pick),
## or {why: words} when it can't be cast like this.
func confirm() -> Dictionary:
	var h := hero()
	if h.is_empty():
		return {"why": "nobody to cast it"}
	var can := SpellUi.can_cast(h, entry, level)
	if not can["ok"]:
		return {"why": str(can["why"])}
	var p := preview()
	match str(entry["target"]):
		"creature":
			var target := selected()
			if target == "":
				return {"why": "no creature in range and sight"}
			if not p["in_range"]:
				return {"why": "out of range or sight"}
			if SpellUi.count_at(entry, level) > 1:
				if not picks.has(target):
					picks.append(target)
				if picks.size() < SpellUi.count_at(entry, level) and picks.size() < candidates.size():
					step(1)
					return {"ask": "%d of %d chosen: pick another, or press %s again to cast now" % [picks.size(), SpellUi.count_at(entry, level), Glyphs.tag("fire")]}
				return {"send": SpellUi.cast_intent(h, entry, level, picks)}
		"point":
			if not p["in_range"]:
				return {"why": "out of range or out of sight"}
	var warn := str(p.get("warn", ""))
	if warn != "" and armed != _aim_key():
		armed = _aim_key()
		return {"ask": "%s %s. Press again to cast anyway." % [str(entry["name"]), warn]}
	var targets: Array = [selected()] if selected() != "" else []
	return {"send": SpellUi.cast_intent(h, entry, level, targets, point if (str(entry["target"]) == "point" or entry.has("area")) else null)}


## Casts with the creatures picked so far (a spell for several, the spell's key again).
func cast_now() -> Dictionary:
	if SpellUi.count_at(entry, level) > 1 and not picks.is_empty():
		var can := SpellUi.can_cast(hero(), entry, level)
		if not can["ok"]:
			return {"why": str(can["why"])}
		return {"send": SpellUi.cast_intent(hero(), entry, level, picks)}
	return confirm()


func _aim_key() -> String:
	return "%s@%s/%d" % [selected(), str(point), level]


## The map overlay (MapView.casting; AreaPreview draws it): {origin, point, range, tiles,
## ally_tiles, foe_tiles, target_tiles, picks, shape, directional, in_range, warn}.
func overlay() -> Dictionary:
	var h := hero()
	if h.is_empty():
		return {}
	var p := preview()
	var ally_tiles: Array = []
	var foe_tiles: Array = []
	for id in p.get("allies", []):
		ally_tiles.append(_pos_of(str(id)))
	for id in p.get("foes", []):
		foe_tiles.append(_pos_of(str(id)))
	var target_tiles: Array = []
	for id in candidates:
		target_tiles.append(_pos_of(str(id)))
	var pick_tiles: Array = []
	for id in picks:
		pick_tiles.append(_pos_of(str(id)))
	var sel := selected()
	return {"actor": hero_id, "origin": h["pos"], "point": point, "range": int(entry["range_tiles"]), "tiles": p.get("tiles", []),
		"ally_tiles": ally_tiles, "foe_tiles": foe_tiles, "target_tiles": target_tiles, "picks": pick_tiles,
		"selected": _pos_of(sel) if sel != "" else null, "shape": str(entry.get("area", {}).get("shape", "")),
		"target": str(entry["target"]), "directional": _directional(), "in_range": p.get("in_range", true), "warn": str(p.get("warn", "")),
		"has_area": entry.has("area")}


## The banner while casting (tagged text: Glyphs.rich): what, at what level, at whom, the odds
## and the expected damage, any warning, and the keys.
func banner() -> String:
	var h := hero()
	if h.is_empty():
		return ""
	var p := preview()
	var lv := "" if int(entry["level"]) == 0 else "  ·  %s-level slot" % SpellUi.ORDINALS[clampi(level, 1, 9)]
	if int(entry["level"]) > 0 and (SpellUi.step_level(h, entry, level, 1) != level or SpellUi.step_level(h, entry, level, -1) != level):
		lv += " (%s %s)" % [Glyphs.tag("spell_level_down"), Glyphs.tag("spell_level_up")]
	var line := "%s%s" % [entry["name"], lv]
	if str(entry.get("save", "")) != "":
		line += "  ·  DC %d %s save" % [int(entry["dc"]), str(entry["save"]).capitalize()]
	elif entry.get("attack", false):
		line += "  ·  %+d to hit" % int(entry["bonus"])
	var dmg := SpellUi.damage_at(entry, level if level > 0 else int(entry["level"]))
	if dmg != "":
		line += "  ·  %s %s" % [dmg, str(entry.get("damage_type", ""))]
	var odds: Array = p.get("odds", [])
	if entry.has("area"):
		var foes := (p.get("foes", []) as Array).size()
		line += "  ·  %s" % ("no foe inside" if foes == 0 else ("%d foe%s" % [foes, "" if foes == 1 else "s"]))
	var shown := 0
	for o in odds:
		if o["ally"] and entry.has("area") and not entry.get("ally", false):
			continue   # friends caught in it are named in the warning line
		if shown >= 2:
			line += ", ..."
			break
		line += ("  ·  " if shown == 0 else ", ") + SpellUi.odds_words(o, entry)
		shown += 1
	if float(p.get("expected", 0.0)) > 0.0 and odds.size() > 1:
		line += "  ·  ~%d in all" % roundi(float(p["expected"]))
	if str(entry["target"]) == "creature" and selected() == "":
		line += "  ·  no creature in range and sight"
	elif not p.get("in_range", true):
		line += "  ·  out of range or sight"
	if SpellUi.count_at(entry, level) > 1:
		line += "  ·  %d/%d chosen" % [picks.size(), SpellUi.count_at(entry, level)]
	var can := SpellUi.can_cast(h, entry, level)
	if not can["ok"]:
		line += "  ·  " + str(can["why"])
	var warn := str(p.get("warn", ""))
	var verb := "throw" if entry.has("throw_key") else ("use" if entry.has("item_key") else "cast")   # 0.11.0 T2: an item aimed
	var keys := "%s: %s  ·  %s: aim  ·  %s: next  ·  %s: back" % [Glyphs.tag("fire"), verb, Glyphs.tag("move"), Glyphs.tag("switch_hero"), Glyphs.tag("cancel")]
	if entry.has("throw_key") or entry.has("item_key"):
		keys += "  ·  %s: item" % Glyphs.tag("use_gear")
	if warn != "" and armed == _aim_key():
		return "%s\nIt %s! %s again: cast anyway  ·  %s: aim elsewhere  ·  %s: back" % [line, warn, Glyphs.tag("fire"), Glyphs.tag("move"), Glyphs.tag("cancel")]
	if warn != "":
		return "%s\nCareful: it %s.  %s" % [line, warn, keys]
	return "%s\n%s" % [line, keys]


func _find_candidates() -> void:
	candidates = []
	var h := hero()
	if h.is_empty():
		return
	var reach := maxi(int(entry["range_tiles"]), 1 if str(entry["target"]) == "creature" else int(entry["range_tiles"]))
	if str(entry["target"]) == "self":
		reach = maxi(reach, int(entry.get("area", {}).get("size_tiles", 0)))
	var foes: Array = []
	for mid in GameState.monsters:
		var m: Dictionary = GameState.monsters[mid]
		if Rules.squares_between(h["pos"], m["pos"]) > reach:
			continue
		if shows.is_valid() and not shows.call(m["pos"], m.get("awake", true)):
			continue
		if GameState.dungeon != null and not GameState.can_see(h["pos"], m["pos"]):
			continue
		foes.append(mid)
	var friends: Array = []
	if str(entry["target"]) == "creature" and entry.get("ally", false):   # spells for friends pick friends; the rest, foes
		for id in GameState.player_order:
			var o: Dictionary = GameState.players[id]
			if o.get("dead", false) or Rules.squares_between(h["pos"], o["pos"]) > reach:
				continue
			if GameState.dungeon != null and id != hero_id and not GameState.can_see(h["pos"], o["pos"]):
				continue
			friends.append(id)
	var by_distance := func(a, b):
		var da := Rules.squares_between(h["pos"], _pos_of(a))
		var db := Rules.squares_between(h["pos"], _pos_of(b))
		return da < db if da != db else str(a) < str(b)
	foes.sort_custom(by_distance)
	friends.sort_custom(by_distance)
	if str(entry["target"]) == "creature":
		candidates = friends if entry.get("ally", false) else foes
	else:
		candidates = foes   # a point or a direction: Tab jumps to the foes


func _nearest_foe(reach: int) -> String:
	for id in candidates:
		if GameState.monsters.has(id) and Rules.squares_between(hero()["pos"], _pos_of(str(id))) <= reach:
			return str(id)
	return ""


static func _pos_of(id: String) -> Vector2i:
	if GameState.monsters.has(id):
		return GameState.monsters[id]["pos"]
	if GameState.players.has(id):
		return GameState.players[id]["pos"]
	return Vector2i.ZERO
