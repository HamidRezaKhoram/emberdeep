class_name TargetingTests
extends RefCounted
## Tests for seeing spells and tricks (roadmap 0.8.0 T4): Rules.area() (golden squares for
## every shape and orientation, walls stopping areas as SRD 5.2.1's Area of Effect says),
## Rules.cover() (a table of map set-ups) and Cover in play (AC, Dexterity saves, the odds),
## the spell UI contract (SpellUi), the cast mode (keys, pad, mouse; area previews hit exactly
## the squares the rules hit), the spell bar and the pad radial, the examine panel, the
## status icons, and the layouts at every window size and UI scale.
## 0.13.0 T4: the floor overlay's squares equal Rules.area()'s and the path's in both views.
## Run from test_main.gd: await TargetingTests.run(self).

const FAR := CombatTests.FAR


static func run(t: Node) -> void:
	_test_area_shapes(t)
	_test_area_rotations(t)
	_test_area_walls(t)
	_test_spell_area(t)
	_test_cover_table(t)
	_test_cover_fast_path(t)
	_test_cover_in_play(t)
	_test_spell_ui_contract(t)
	_test_preview_matches_rules(t)
	await _test_overlays_both_views(t)
	_test_cast_mode(t)
	_test_status_icons(t)
	_test_examine_model(t)
	await _test_spell_layout(t)
	await _test_spells_in_the_game(t)
	await _test_real_spells_in_the_game(t)
	SpellShots.off()
	Glyphs._set_device("keyboard", "xbox")


static func _v(list: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for p in list:
		out.append(Vector2i(p[0], p[1]))
	out.sort_custom(func(a, b): return a.y < b.y if a.y != b.y else a.x < b.x)
	return out


static func _sorted(list: Array[Vector2i]) -> Array[Vector2i]:
	var out := list.duplicate()
	out.sort_custom(func(a, b): return a.y < b.y if a.y != b.y else a.x < b.x)
	return out


## A hand-made open floor from (-12,-12) to (12,12), walls where asked.
static func _floor(walls: Array = []) -> DungeonGenerator:
	var d := DungeonGenerator.new(1)
	d.tiles.clear()
	for x in range(-12, 13):
		for y in range(-12, 13):
			d.tiles[Vector2i(x, y)] = DungeonGenerator.Tile.FLOOR
	for w in walls:
		d.tiles[w] = DungeonGenerator.Tile.WALL
	return d


# --- Rules.area(): the shapes -------------------------------------------------------------------

static func _test_area_shapes(t: Node) -> void:
	var o := Vector2i.ZERO
	# Cone (SRD 5.2.1: as wide as it is far from its origin; the origin not included)
	t.check(Rules.area("cone", o, 3, Vector2i(9, 0)) == _v([[2, -1], [3, -1], [1, 0], [2, 0], [3, 0], [2, 1], [3, 1]]),
		"area: a 15-ft Cone east is 1, 3 and 3 squares wide, 7 in all, the caster's own square left out")
	t.check(Rules.area("cone", o, 3, Vector2i(5, 5)) == _v([[1, 1], [2, 1], [1, 2], [2, 2], [3, 2], [2, 3], [3, 3]]),
		"area: a 15-ft Cone south-east is a wedge of 7 squares too")
	t.check(Rules.area("cone", o, 6, Vector2i(9, 0)).size() == 1 + 3 + 3 + 5 + 5 + 7, "area: a 30-ft Cone: rows of 1, 3, 3, 5, 5, 7 squares")
	# Sphere: radius by the grid's own count (a diagonal is one square), origin included
	var s1 := Rules.area("sphere", Vector2i(5, 5), 1)
	t.check(s1.size() == 9 and s1.has(Vector2i(5, 5)) and s1.has(Vector2i(4, 4)) and s1.has(Vector2i(6, 6)), "area: a 5-ft Sphere is the 3 x 3 block round its point, the point too")
	var s4 := Rules.area("sphere", o, 4)
	t.check(s4.size() == 81 and s4.has(Vector2i(4, 4)) and not s4.has(Vector2i(5, 0)), "area: a 20-ft Sphere (Fireball) reaches every square 4 away, as range counts: 9 x 9")
	t.check(s4.all(func(p): return Rules.squares_between(o, p) <= 4), "area: no square of a Sphere is further than its radius by the range rule")
	var em := Rules.area("emanation", o, 3)
	t.check(em.size() == 48 and not em.has(o), "area: a 15-ft Emanation (Spirit Guardians) is the 7 x 7 block less its creator's square")
	# Cube at a point (Web), and from its creator (Thunderwave)
	t.check(Rules.area("square", o, 3) == _v([[-1, -1], [0, -1], [1, -1], [-1, 0], [0, 0], [1, 0], [-1, 1], [0, 1], [1, 1]]), "area: a 15-ft Cube set at a point is centred on it")
	var web := Rules.area("square", o, 4)
	t.check(web.size() == 16 and web.has(Vector2i(-1, -1)) and web.has(Vector2i(2, 2)) and not web.has(Vector2i(-2, 0)), "area: a 20-ft Cube (Web): 4 x 4, one more square right and down")
	t.check(Rules.area("cube", o, 3, Vector2i(4, 1)) == _v([[1, -1], [2, -1], [3, -1], [1, 0], [2, 0], [3, 0], [1, 1], [2, 1], [3, 1]]),
		"area: a 15-ft Cube from its creator (Thunderwave) east: its near face on the creator's square, the creator left out")
	t.check(Rules.area("cube", o, 3, Vector2i(3, -3)) == _v([[1, -3], [2, -3], [3, -3], [1, -2], [2, -2], [3, -2], [1, -1], [2, -1], [3, -1]]),
		"area: and diagonally: the 3 x 3 block off the creator's corner")
	# Line: any direction, 5 ft wide, its origin not included
	t.check(Rules.area("line", o, 4, Vector2i(30, 0)) == _v([[1, 0], [2, 0], [3, 0], [4, 0]]), "area: a Line runs its full length past the point aimed at")
	t.check(Rules.area("line", o, 4, Vector2i(2, 1)) == [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 2), Vector2i(4, 2)], "area: a Line aimed between the 8 directions steps along it, one square a step")
	t.check(Rules.area("line", o, 20, Vector2i(-7, 3)).size() == 20, "area: a 100-ft Line (Lightning Bolt) is 20 squares")
	t.check(Rules.area("cone", o, 0, Vector2i(1, 0)).is_empty() and Rules.area("nonsense", o, 3).is_empty(), "area: size 0 or an unknown shape: nothing")


## Each shape turned through the 8 directions keeps its count and is the east one turned.
static func _test_area_rotations(t: Node) -> void:
	var bad: Array = []
	for shape in ["cone", "cube", "line"]:
		var east := Rules.area(shape, Vector2i.ZERO, 4, Vector2i(9, 0))
		var se := Rules.area(shape, Vector2i.ZERO, 4, Vector2i(9, 9))
		for i in 8:
			var d: Vector2i = Rules.DIRS_8[i]
			var got := Rules.area(shape, Vector2i.ZERO, 4, d * 9)
			var base := east if i % 2 == 0 else se
			var turned: Array[Vector2i] = []
			for p in base:
				var q := p
				for k in int(i / 2):   # a quarter turn clockwise on screen: (x, y) -> (-y, x)
					q = Vector2i(-q.y, q.x)
				turned.append(q)
			if _sorted(turned) != _sorted(got):
				bad.append("%s %s" % [shape, d])
		# the snap: a point just off a straight direction still counts as it
	t.check(bad.is_empty(), "area: Cones, Cubes and Lines in all 8 directions are the same shape turned %s" % str(bad))
	t.check(Rules.direction_8(Vector2i.ZERO, Vector2i(5, 2)) == Vector2i(1, 0) and Rules.direction_8(Vector2i.ZERO, Vector2i(5, 3)) == Vector2i(1, 1)
		and Rules.direction_8(Vector2i.ZERO, Vector2i(-1, -6)) == Vector2i(0, -1) and Rules.direction_8(Vector2i(3, 3), Vector2i(3, 3)) == Vector2i(1, 0),
		"area: the aim snaps to the nearest of 8 directions (22.5 degrees each side)")
	var cones := {}
	for d in Rules.DIRS_8:
		cones[Rules.area("cone", Vector2i.ZERO, 3, d).size()] = true
	t.check(cones.keys() == [7], "area: a 15-ft Cone covers 7 squares whichever way it points")


## SRD 5.2.1, Area of Effect: a location every straight line from the origin to which is
## blocked (Total Cover) is not in the area. Walls and closed doors block; the game's line
## of sight decides, so a spell reaches what the caster could see from the origin.
static func _test_area_walls(t: Node) -> void:
	var wall := [Vector2i(2, -1), Vector2i(2, 0), Vector2i(2, 1)]
	var d := _floor(wall)
	var s := Rules.area("sphere", Vector2i.ZERO, 4, Vector2i.ZERO, d)
	t.check(not s.has(Vector2i(2, 0)) and not s.has(Vector2i(3, 0)) and not s.has(Vector2i(4, 0)), "area walls: the wall and the squares right behind it are out of the Sphere")
	t.check(s.has(Vector2i(1, 0)) and s.has(Vector2i(4, 4)) and s.has(Vector2i(-4, 0)), "area walls: squares the point sees stay in")
	t.check(s.all(func(p): return d.is_transparent(p) and d.has_line_of_sight(Vector2i.ZERO, p)), "area walls: every square of the Sphere is open floor in the origin's line of sight")
	t.check(Rules.area("line", Vector2i.ZERO, 6, Vector2i(9, 0), d) == [Vector2i(1, 0)], "area walls: a Line stops at the wall")
	var corner := _floor([Vector2i(1, 0), Vector2i(0, 1)])
	t.check(Rules.area("line", Vector2i.ZERO, 6, Vector2i(5, 5), corner).is_empty(), "area walls: a Line can't slip between two walls that meet at a corner")
	var cone := Rules.area("cone", Vector2i.ZERO, 3, Vector2i(9, 0), d)
	t.check(cone == [Vector2i(1, 0)], "area walls: a Cone into a wall keeps only the square before it (%s)" % str(cone))
	var door := _floor()
	door.tiles[Vector2i(0, 2)] = DungeonGenerator.Tile.DOOR_UNEXPLORED
	t.check(not Rules.area("sphere", Vector2i.ZERO, 3, Vector2i.ZERO, door).has(Vector2i(0, 3)), "area walls: a closed door blocks like a wall")
	var room := _floor()
	for x in range(-12, 13):
		room.tiles[Vector2i(x, -1)] = DungeonGenerator.Tile.WALL
	t.check(Rules.area("sphere", Vector2i.ZERO, 2, Vector2i.ZERO, room).all(func(p): return p.y >= 0), "area walls: a Sphere against a room's wall stays in the room")


## spell_area(): the spell UI contract's area ({shape, size_tiles}) read the way the rules read it.
static func _test_spell_area(t: Node) -> void:
	var fireball := {"id": "fireball", "target": "point", "area": {"shape": "sphere", "size_tiles": 4}}
	t.check(Rules.spell_area(fireball, Vector2i.ZERO, Vector2i(10, 0)) == Rules.area("sphere", Vector2i(10, 0), 4), "spell area: a Sphere at a point is centred there")
	var hands := {"id": "burning_hands", "target": "self", "area": {"shape": "cone", "size_tiles": 3}}
	t.check(Rules.spell_area(hands, Vector2i(1, 1), Vector2i(1, -8)) == Rules.area("cone", Vector2i(1, 1), 3, Vector2i(1, -8)), "spell area: a Cone from the caster points at the aim")
	var web := {"target": "point", "area": {"shape": "cube", "size_tiles": 4}}
	var wave := {"target": "self", "area": {"shape": "cube", "size_tiles": 3}}
	t.check(Rules.spell_area(web, Vector2i.ZERO, Vector2i(5, 5)).size() == 16 and Rules.spell_area(wave, Vector2i.ZERO, Vector2i(0, 5)) == Rules.area("cube", Vector2i.ZERO, 3, Vector2i(0, 5)),
		"spell area: a Cube at a point is set down there; from the caster it goes the way aimed")
	var guardians := {"target": "self", "area": {"shape": "emanation", "size_tiles": 3}}
	t.check(Rules.spell_area(guardians, Vector2i(2, 2), Vector2i(9, 9)).size() == 48, "spell area: an Emanation goes round the caster wherever the aim is")
	t.check(Rules.spell_area({"target": "creature"}, Vector2i.ZERO, Vector2i(3, 3)).is_empty(), "spell area: a spell without an area has none")


# --- cover ----------------------------------------------------------------------------------------

## The table of map set-ups (attacker at the origin): what Rules.cover() says, and why.
static func _test_cover_table(t: Node) -> void:
	var slit_walls: Array = []
	for x in range(-12, 13):
		if x != 5:
			slit_walls.append(Vector2i(x, 3))
	var cases := [
		# [what, walls, creatures, target, degree, by]
		["open floor", [], [], Vector2i(5, 0), "none", ""],
		["next to the attacker", [Vector2i(1, 1)], [], Vector2i(1, 0), "none", ""],
		["an ally in the way", [], [Vector2i(3, 0)], Vector2i(8, 0), "half", "creature"],
		["a foe off the line", [], [Vector2i(3, 2)], Vector2i(8, 0), "none", ""],
		["peeking past a wall's end", [Vector2i(3, 1), Vector2i(3, 2)], [], Vector2i(3, 3), "half", "wall"],
		["right behind a wall", [Vector2i(3, 1), Vector2i(3, 2)], [], Vector2i(5, 2), "total", "wall"],
		["in a doorway seen at an angle", slit_walls, [], Vector2i(5, 3), "half", "wall"],
		["through an arrow slit", slit_walls, [], Vector2i(8, 5), "three_quarters", "wall"],
		["a wall and an ally: the wall's degree", slit_walls, [Vector2i(4, 2)], Vector2i(8, 5), "three_quarters", "wall"],
		["along a corridor", [Vector2i(1, -1), Vector2i(2, -1), Vector2i(3, -1), Vector2i(4, -1), Vector2i(5, -1), Vector2i(6, -1),
			Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 1), Vector2i(6, 1)], [], Vector2i(6, 0), "none", ""],
		["along a corridor past a friend", [Vector2i(1, -1), Vector2i(2, -1), Vector2i(3, -1), Vector2i(4, -1), Vector2i(5, -1), Vector2i(6, -1),
			Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 1), Vector2i(6, 1)], [Vector2i(3, 0)], Vector2i(6, 0), "half", "creature"],
	]
	var bad: Array = []
	for c in cases:
		var map := _floor(c[1])
		var crea: Array = c[2]
		var got := Rules.cover(Vector2i.ZERO, c[3], map, func(p): return crea.has(p))
		if got["degree"] != c[4] or got["by"] != c[5]:
			bad.append("%s: %s by %s (want %s by %s)" % [c[0], got["degree"], got["by"], c[4], c[5]])
		elif int(got["bonus"]) != {"none": 0, "half": 2, "three_quarters": 5, "total": 0}[c[4]]:
			bad.append("%s: bonus %d" % [c[0], got["bonus"]])
	t.check(bad.is_empty(), "cover: the map set-ups give the SRD 5.2.1 degrees (half +2, three-quarters +5, total: no target) %s" % str(bad))
	# symmetry of the corner test's choice: the attacker picks its best corner
	var slit := _floor(slit_walls)
	t.check(Rules.cover(Vector2i(5, 0), Vector2i(5, 6), slit)["degree"] == "none", "cover: straight through the gap, nothing is in the way")
	t.check(Rules.cover(Vector2i.ZERO, Vector2i(3, 0), null)["degree"] == "none", "cover: no map, no cover")
	t.check(Cover.words({"degree": "half", "bonus": 2, "by": "creature"}) == "Half Cover behind a creature (+2 AC)" and Cover.words({"degree": "none", "bonus": 0}) == "",
		"cover: the words the odds show")


## Rules.cover()'s fast path (the box's squares worked out once, lines tried against its
## blockers only) gives what the plain walk of every line gives, on random maps and crowds,
## with the creatures given as dictionaries (the game's way) or as a Callable.
static func _test_cover_fast_path(t: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	var bad: Array = []
	var tried := 0
	for n in 300:
		var walls: Array = []
		var crea := {}
		for k in rng.randi_range(0, 14):
			walls.append(Vector2i(rng.randi_range(-6, 6), rng.randi_range(-6, 6)))
		for k in rng.randi_range(0, 8):
			crea[Vector2i(rng.randi_range(-6, 6), rng.randi_range(-6, 6))] = true
		var map := _floor(walls)
		var from := Vector2i(rng.randi_range(-6, 6), rng.randi_range(-6, 6))
		var to := Vector2i(rng.randi_range(-6, 6), rng.randi_range(-6, 6))
		var want := _cover_walk(from, to, map, [crea])
		var got := Rules.cover(from, to, map, [crea, {}])
		var got2 := Rules.cover(from, to, map, func(p): return crea.has(p))
		tried += 1
		if got != want or got2 != want:
			bad.append("%s->%s: %s / %s, want %s" % [from, to, got, got2, want])
	t.check(bad.is_empty() and tried == 300, "cover: the fast path agrees with walking every line (300 random maps) %s" % str(bad.slice(0, 3)))


## The corner test the slow way (Rules.cover() before its fast path): every line walked square by square.
static func _cover_walk(from: Vector2i, to: Vector2i, map: DungeonGenerator, occupied: Variant) -> Dictionary:
	var none := {"degree": "none", "bonus": 0, "by": ""}
	if from == to:
		return none
	if not map.has_line_of_sight(from, to):
		return {"degree": "total", "bonus": 0, "by": "wall"}
	if Rules.squares_between(from, to) <= 1:
		return none
	var targets := [Vector2(to), Vector2(to) + Vector2(1, 0), Vector2(to) + Vector2(0, 1), Vector2(to) + Vector2(1, 1)]
	var best := 99
	var best_by := ""
	var corners := [Vector2(from), Vector2(from) + Vector2(1, 0), Vector2(from) + Vector2(0, 1), Vector2(from) + Vector2(1, 1)]
	var mid := Vector2(to) + Vector2(0.5, 0.5)
	corners.sort_custom(func(a, b): return a.distance_squared_to(mid) < b.distance_squared_to(mid))
	for corner in corners:
		var walls := 0
		var creatures := 0
		for tp in targets:
			var b := Rules._segment_blocked(corner, tp, from, to, map, occupied)
			if b == 2:
				walls += 1
			elif b == 1:
				creatures += 1
		var level := 2 if walls >= 3 else (1 if walls >= 1 or creatures >= 1 else 0)
		var by := "wall" if walls >= 1 else ("creature" if creatures >= 1 else "")
		if level < best:
			best = level
			best_by = by
	if best == 0:
		return none
	return {"degree": "half" if best == 1 else "three_quarters", "bonus": 2 if best == 1 else 5, "by": best_by}


## Cover in play: the "d20" provider gives the target its AC bonus against ranged and spell
## attacks (not melee), a Dexterity save from a point its bonus, and the odds on screen agree.
static func _test_cover_in_play(t: Node) -> void:
	CombatTests._arena(["rogue", "fighter"])
	var rogue := CombatTests._hero(0)
	var fighter := CombatTests._hero(1)
	rogue["pos"] = FAR + Vector2i(2, 5)
	fighter["pos"] = FAR + Vector2i(5, 5)
	var mid := CombatTests._creature("goblin", Vector2i(9, 5))
	var m: Dictionary = GameState.monsters[mid]
	GameState._rebuild_indexes()
	var test := Resolve.attack_test(GameState, rogue, m, "ranged", {"preview": true})
	t.check(int(test["ac_plus"]) == 2 and str(test["ac_bonus"][0]["cover"]) == "half", "cover in play: a friend between the archer and the goblin gives the goblin +2 AC")
	var melee := Resolve.attack_test(GameState, rogue, m, "melee", {"preview": true})
	t.check(int(melee["ac_plus"]) == 0, "cover in play: melee attacks get none")
	var odds := Odds.ranged(rogue, mid)
	t.check(odds["ok"] and int(odds["ac"]) == int(m["ac"]) + 2 and odds["cover"] == "half" and "Half Cover" in Odds.line(odds),
		"cover in play: the odds count the +2 and say why (%s)" % Odds.line(odds).replace("\n", " | "))
	var plain := Rules.hit_chance(int(odds["bonus"]), int(m["ac"]), int(odds["mode"]), Character.is_lucky(rogue), Character.crit_on(rogue))
	t.check(float(odds["chance"]) < float(plain["hit"]), "cover in play: the hit chance on screen drops with cover")
	t.check(int(Resolve.attack_test(GameState, rogue, m, "ranged", {"preview": true, "ignores_cover": true})["ac_plus"]) == 0, "cover in play: an attack that ignores cover gets none")
	fighter["pos"] = FAR + Vector2i(5, 8)
	t.check(int(Resolve.attack_test(GameState, rogue, m, "ranged", {"preview": true})["ac_plus"]) == 0, "cover in play: the friend steps aside, the cover goes")
	fighter["pos"] = FAR + Vector2i(5, 5)
	var st := Resolve.save_test(GameState, m, "dex", 13, {"origin": FAR + Vector2i(2, 5), "preview": true})
	t.check(int(st["flat"]) == 2, "cover in play: a Dexterity save against an effect from a point behind a creature: +2")
	t.check(int(Resolve.save_test(GameState, m, "con", 13, {"origin": FAR + Vector2i(2, 5), "preview": true})["flat"]) == 0
		and int(Resolve.save_test(GameState, m, "dex", 13, {"preview": true})["flat"]) == 0
		and int(Resolve.save_test(GameState, m, "dex", 13, {"origin": FAR + Vector2i(2, 5), "ignores_cover": true, "preview": true})["flat"]) == 0,
		"cover in play: not other saves, not without an origin, not when the effect ignores cover (Sacred Flame)")
	# the creature's shot at the archer: the fighter between gives the rogue cover too
	var fh := Odds.foe_hits(m, rogue)
	t.check(int(fh["ac"]) == int(rogue["ac"]) + 2 or m.get("ranged") == null, "cover in play: a creature's shot through a hero gives the hero cover too")


# --- the spell UI contract -------------------------------------------------------------------

## The contract's entries from 0.8.0 T2's data shape (spells.json: feet, target words, kind),
## the caster's numbers, slots, levels and the intent.
static func _test_spell_ui_contract(t: Node) -> void:
	CombatTests._arena(["wizard", "cleric"])
	var wiz := CombatTests._hero(0)
	var fb := SpellUi.from_data("fireball", {"name": "Fireball", "level": 3, "casting": "action", "range": 150, "target": "point", "area": {"shape": "sphere", "size": 20},
		"kind": "save", "save": "dex", "half": true, "damage": "8d6", "damage_type": "fire", "upcast": {"damage": "1d6"}}, wiz)
	t.check(fb["target"] == "point" and fb["range_tiles"] == 30 and fb["area"] == {"shape": "sphere", "size_tiles": 4} and fb["save"] == "dex" and fb["half_on_save"]
		and fb["damage_at"]["4"] == "9d6" and fb["damage_at"]["5"] == "10d6", "contract: a spells.json spell reads as an entry (feet to squares, upcast dice by slot level) %s" % str(fb))
	var bh := SpellUi.from_data("burning_hands", {"name": "Burning Hands", "level": 1, "range": 0, "target": "self_area", "area": {"shape": "cone", "size": 15}, "kind": "save", "save": "dex", "half": true, "damage": "3d6"}, wiz)
	t.check(bh["target"] == "self" and bh["area"]["size_tiles"] == 3, "contract: an area from the caster is target self")
	var mm := SpellUi.from_data("magic_missile", {"name": "Magic Missile", "level": 1, "range": 120, "target": "foe", "count": 3, "count_per_level": 1, "kind": "auto", "damage": "1d4+1"}, wiz)
	t.check(mm["target"] == "creature" and not mm.get("ally", false) and SpellUi.count_at(mm, 1) == 3 and SpellUi.count_at(mm, 3) == 5, "contract: Magic Missile: three darts, one more per slot level")
	var hw := SpellUi.from_data("healing_word", {"name": "Healing Word", "level": 1, "casting": "bonus", "range": 60, "target": "ally", "kind": "heal", "heal": "2d4", "heal_mod": true}, CombatTests._hero(1))
	t.check(hw["ally"] and hw["time"] == "bonus" and str(hw["heal"]).begins_with("2d4+"), "contract: a healing spell is for allies, a bonus action, with the caster's modifier (%s)" % hw["heal"])
	var n := SpellUi.normalised(fb, wiz)
	var cast := SpellUi.caster_numbers(wiz)
	t.check(int(n["dc"]) == int(cast["dc"]) and int(cast["dc"]) == 8 + 2 + Rules.ability_modifier(int(wiz["abilities"]["int"])) and cast["ability"] == "int",
		"contract: the spell save DC is 8 + Proficiency Bonus + Intelligence (SRD 5.2.1) for a Wizard")
	SpellUi.use_engine = false   # the hero's own slots and spells (a hero without the engine's keys)
	wiz["slots"] = {1: 2, 3: 0}
	wiz["slots_max"] = {1: 2, 2: 2, 3: 1}
	var sl := SpellUi.slots(wiz)
	t.check(sl.keys() == [1, 2, 3] and sl[1] == [2, 2] and sl[2] == [0, 2] and sl[3] == [0, 1], "contract: slots left and most per level %s" % str(sl))
	t.check(SpellUi.default_level(wiz, n) == -1 and not SpellUi.can_cast(wiz, n, 3)["ok"], "contract: no 3rd-level slot left: Fireball can't be cast")
	t.check(SpellUi.default_level(wiz, SpellUi.normalised(bh, wiz)) == 1 and SpellUi.step_level(wiz, SpellUi.normalised(bh, wiz), 1, 1) == 1, "contract: Burning Hands at 1st; no higher slot left to upcast")
	wiz["slots"] = {1: 2, 2: 1, 3: 1}
	t.check(SpellUi.step_level(wiz, SpellUi.normalised(bh, wiz), 1, 1) == 2 and SpellUi.step_level(wiz, SpellUi.normalised(bh, wiz), 2, -1) == 1, "contract: up and down through the slots left")
	var intent := SpellUi.cast_intent(wiz, n, 3, [], FAR + Vector2i(9, 9))
	t.check(intent == {"type": "cast", "actor": wiz["id"], "spell": "fireball", "level": 3, "point": FAR + Vector2i(9, 9)}, "contract: a point spell's intent %s" % str(intent))
	var mmn := SpellUi.normalised(mm, wiz)
	t.check(SpellUi.cast_intent(wiz, mmn, 1, ["a", "b"]) == {"type": "cast", "actor": wiz["id"], "spell": "magic_missile", "level": 1, "targets": ["a", "b"]}
		and SpellUi.cast_intent(wiz, SpellUi.normalised(SpellShots.FIXTURES[0], wiz), 0, ["m1"]) == {"type": "cast", "actor": wiz["id"], "spell": "fire_bolt", "level": 0, "target": "m1"},
		"contract: several creatures as targets, one as target")
	var line := SpellUi.numbers_line(n, 3)
	t.check("Fireball" in line and "3rd level" in line and "150 ft" in line and "20-ft Sphere" in line and "Dexterity save, half on a success" in line and "8d6 fire (8-48)" in line,
		"contract: the numbers line (%s)" % line)
	SpellShots.use_fixtures()
	t.check(SpellUi.entries(wiz).size() == 9 and SpellUi.entries(wiz)[0]["id"] == "fire_bolt" and SpellUi.entries(CombatTests._hero(1)).is_empty(), "contract: a provider (tests, pictures) gives the bar, cantrips first")
	SpellShots.off()
	var keep := {"cantrips": wiz.get("cantrips", []), "prepared": wiz.get("prepared", [])}
	wiz.erase("cantrips")
	wiz.erase("prepared")
	wiz["spells"] = ["fire_bolt"]
	var own := SpellUi.entries(wiz)
	wiz.merge(keep)
	t.check(own.size() == 1 and own[0]["attack"] and own[0]["range_tiles"] == 24, "contract: a hero's own spell ids read from spells.json (%s)" % str(own))
	wiz.erase("spells")
	wiz.erase("slots")
	wiz.erase("slots_max")
	SpellUi.use_engine = true


## The preview hits exactly the squares the rules hit: the overlay's squares are
## Rules.spell_area()'s on the real map, and who is inside is who stands there.
static func _test_preview_matches_rules(t: Node) -> void:
	CombatTests._arena(["wizard", "fighter"])
	var wiz := CombatTests._hero(0)
	var ftr := CombatTests._hero(1)
	wiz["pos"] = FAR + Vector2i(16, 5)
	ftr["pos"] = FAR + Vector2i(18, 5)
	var g1 := CombatTests._creature("goblin", Vector2i(19, 5))
	var g2 := CombatTests._creature("goblin", Vector2i(23, 5))   # behind the wall at x = 20
	var g3 := CombatTests._creature("goblin", Vector2i(17, 2))
	SpellShots.use_fixtures()
	var bad: Array = []
	var cm := CastMode.new()
	for e in SpellShots.FIXTURES:
		if not e.has("area"):
			continue
		for aim in [Vector2i(19, 5), Vector2i(17, 2), Vector2i(16, 9), Vector2i(12, 5), Vector2i(19, 8)]:
			cm.begin(wiz["id"], e)
			cm.point = FAR + aim
			var o := cm.overlay()
			var want := Rules.spell_area(cm.entry, wiz["pos"], FAR + aim, GameState.dungeon)
			if o["tiles"] != want:
				bad.append("%s at %s" % [e["id"], aim])
			var p := cm.preview()
			for mid in [g1, g2, g3]:
				var inside: bool = want.has(GameState.monsters[mid]["pos"])
				if inside != (p["foes"] as Array).has(mid):
					bad.append("%s at %s: %s" % [e["id"], aim, mid])
			if want.has(ftr["pos"]) != (p["allies"] as Array).has(ftr["id"]):
				bad.append("%s at %s: the fighter" % [e["id"], aim])
	t.check(bad.is_empty(), "preview: every area's squares and who is inside are exactly the rules' (Rules.spell_area on the map) %s" % str(bad))
	var lb: Dictionary = SpellShots.FIXTURES[8]
	cm.begin(wiz["id"], lb)
	cm.aim_at(FAR + Vector2i(24, 5))
	var p := cm.preview()
	t.check((p["foes"] as Array).has(g1) and not (p["foes"] as Array).has(g2) and (p["allies"] as Array).has(ftr["id"]) and str(p["warn"]) == "hits H2 too",
		"preview: Lightning Bolt east stops at the wall: the goblin before it in, the one behind out, the friend in its way warned of (%s)" % str(p["warn"]))
	var guardians := {"id": "spirit_guardians", "name": "Spirit Guardians", "level": 3, "target": "self", "area": {"shape": "emanation", "size_tiles": 3}, "save": "wis", "damage": "3d8", "foes_only": true}
	cm.begin(wiz["id"], guardians)
	p = cm.preview()
	t.check((p["allies"] as Array).is_empty() and str(p["warn"]) == "" and (p["foes"] as Array).has(g1), "preview: an area that spares friends (Spirit Guardians) warns of none")
	var o: Dictionary = (cm.preview()["odds"] as Array)[0]
	t.check(o.has("fail") and float(o["fail"]) > 0.0 and float(o["expected"]) > 0.0, "preview: each foe inside has its chance to fail and its expected damage")
	SpellShots.off()


## 0.13.0 T4: both boards mark the rules' own squares. The top-down board (overlay_squares(),
## what its layers draw) and the 2.5D board's floor overlay (Overlays3D.drawn, what its canvas
## draws) give, for every area spell and aim, exactly Rules.spell_area() on the map and who is
## inside; for the mouse's path, MouseController.plan()'s; for the targeting mode,
## BoardView.targeting_squares() on what the party sees (the same in both views).
static func _test_overlays_both_views(t: Node) -> void:
	CombatTests._arena(["wizard", "fighter"])
	var wiz := CombatTests._hero(0)
	var ftr := CombatTests._hero(1)
	wiz["pos"] = FAR + Vector2i(16, 5)
	ftr["pos"] = FAR + Vector2i(18, 5)
	var g1 := CombatTests._creature("goblin", Vector2i(19, 5))
	CombatTests._creature("goblin", Vector2i(23, 5))
	for q in GameState.dungeon.tiles:   # the arena, explored (what the party sees and the path need it)
		GameState.dungeon.revealed[q] = true   # behind the wall at x = 20
	CombatTests._creature("goblin", Vector2i(17, 2))
	SpellShots.use_fixtures()
	var boards: Array = []
	for path in ["res://scripts/world/map_view.gd", BoardViewTests.board_3d_path()]:
		var sv := SubViewport.new()
		sv.size = Vector2i(1280, 720)
		sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		t.add_child(sv)
		var b: BoardView = load(path).new()
		b.reduce_motion = true
		b.focus_id = str(wiz["id"])
		sv.add_child(b)
		b.refresh()
		b.update_light(0.016)
		boards.append(b)
	await t.get_tree().process_frame
	var b2: BoardView = boards[0]
	var b3: BoardView = boards[1]
	var ov: Overlays3D = b3.get("overlays")
	var bad: Array = []
	var cm := CastMode.new()
	var areas := 0
	for e in SpellShots.FIXTURES:
		if not e.has("area"):
			continue
		for aim in [Vector2i(19, 5), Vector2i(17, 2), Vector2i(16, 9), Vector2i(12, 5), Vector2i(19, 8)]:
			cm.begin(wiz["id"], e)
			cm.point = FAR + aim
			var o := cm.overlay()
			var want := Rules.spell_area(cm.entry, wiz["pos"], FAR + aim, GameState.dungeon)
			for b in boards:
				b.casting = o
			var top := b2.overlay_squares()
			var floor3: Dictionary = ov.drawn
			areas += 1
			if top["area"] != want or floor3["area"] != want:
				bad.append("%s at %s: area" % [e["id"], aim])
			if floor3["foes_in_area"] != top["foes_in_area"] or floor3["allies_in_area"] != top["allies_in_area"] or floor3["area_range"] != top["area_range"]:
				bad.append("%s at %s: who is inside, the range" % [e["id"], aim])
			for p in floor3["foes_in_area"]:
				if not want.has(p):
					bad.append("%s at %s: a foe outside the area" % [e["id"], aim])
	for b in boards:
		b.casting = {}
	t.check(areas >= 20 and bad.is_empty(), "overlays: both views mark exactly Rules.spell_area()'s squares and who is inside (%d areas; 2.5D: %s) %s" % [areas, BoardViewTests.board_3d_path().get_file(), str(bad)])
	# the mouse's path
	var mouse := MouseController.new(Callable(), b3.shows_creature)
	var paths_ok := true
	var steps := 0
	for goal in [FAR + Vector2i(10, 12), FAR + Vector2i(25, 3), FAR + Vector2i(18, 6), g1]:
		var at: Vector2i = goal if goal is Vector2i else GameState.monsters[goal]["pos"]
		var plan := mouse.plan(str(wiz["id"]), at)
		for b in boards:
			b.path_preview = plan
		steps += (plan.get("path", []) as Array).size()
		paths_ok = paths_ok and b2.overlay_squares()["path"] == plan["path"] and ov.drawn["path"] == plan["path"] and ov.drawn["path_reach"] == int(plan.get("reach", 0))
	for b in boards:
		b.path_preview = {}
	t.check(paths_ok and steps > 10 and (ov.drawn["path"] as Array).is_empty(), "overlays: both views mark exactly the path MouseController.plan() walks (%d steps)" % steps)
	# the targeting mode: the squares in reach by range, the targets, the chosen one and its cover
	var tgt := {"actor": str(wiz["id"]), "origin": wiz["pos"], "normal": 4, "long": 8, "targets": [GameState.monsters[g1]["pos"]],
		"selected": GameState.monsters[g1]["pos"], "kind": "weapon", "cover": 2}
	for b in boards:
		b.targeting = tgt
	var same_seen := b2.seen_tiles().size() == b3.seen_tiles().size() and b2.seen_tiles().keys().all(func(p): return b3.seen_tiles().has(p))
	var reach := BoardView.targeting_squares(tgt, b3.seen_tiles())
	var top := b2.overlay_squares()
	var tgt_ok: bool = ov.drawn["reach_near"] == reach[0] and ov.drawn["reach_far"] == reach[1] and top["reach_near"] == reach[0] and top["reach_far"] == reach[1] \
		and ov.drawn["targets"] == tgt["targets"] and ov.drawn["selected"] == tgt["selected"] and ov.drawn["cover"] == 2
	t.check(same_seen and tgt_ok and not reach[0].is_empty(), "overlays: both views mark the targeting mode's squares in reach (%d near, %d far), its target and its cover from the same seen squares" % [reach[0].size(), reach[1].size()])
	for b in boards:
		b.targeting = {}
		b.get_parent().queue_free()
	SpellShots.off()
	await t.get_tree().process_frame


## The cast mode by its own functions: aim, step, levels, the ally question, picks, why not.
static func _test_cast_mode(t: Node) -> void:
	CombatTests._arena(["wizard", "fighter"])
	var wiz := CombatTests._hero(0)
	var ftr := CombatTests._hero(1)
	wiz["pos"] = FAR + Vector2i(5, 5)
	ftr["pos"] = FAR + Vector2i(7, 5)
	var g1 := CombatTests._creature("goblin", Vector2i(8, 5))
	var g2 := CombatTests._creature("goblin", Vector2i(10, 8))
	SpellShots.use_fixtures()
	CombatTests._fight(wiz["id"])
	var cm := CastMode.new()
	var fireball: Dictionary = SpellShots.FIXTURES[7]
	t.check(cm.begin(wiz["id"], fireball) and cm.level == 3 and cm.point == GameState.monsters[g1]["pos"], "cast mode: a point spell starts on the nearest foe at its own level")
	cm.move(Vector2i.RIGHT)
	t.check(cm.point == GameState.monsters[g1]["pos"] + Vector2i.RIGHT, "cast mode: a move key moves the point a square")
	for i in 40:
		cm.move(Vector2i.RIGHT)
	t.check(Rules.squares_between(wiz["pos"], cm.point) == 30, "cast mode: the point never leaves the range (150 ft)")
	cm.step(1)
	t.check(cm.point == GameState.monsters[g1]["pos"] or cm.point == GameState.monsters[g2]["pos"], "cast mode: Tab jumps the point to a foe")
	cm.point = GameState.monsters[g1]["pos"]
	var r := cm.confirm()
	t.check(r.has("ask") and "H2" in str(r["ask"]) and "you" in str(r["ask"]), "cast mode: a Fireball that catches friends asks first, naming them (%s)" % str(r))
	t.check("It hits you, H2 too!" in cm.banner(), "cast mode: and the banner says the next press casts anyway (%s)" % cm.banner().replace("\n", " | "))
	r = cm.confirm()
	t.check(r.has("send") and r["send"]["spell"] == "fireball" and r["send"]["level"] == 3 and r["send"]["point"] == GameState.monsters[g1]["pos"], "cast mode: the second press casts")
	cm.move(Vector2i.UP)
	t.check(cm.confirm().has("ask"), "cast mode: aiming elsewhere asks again")
	cm.change_level(1)
	t.check(cm.level == 3, "cast mode: no 4th-level slot, no upcast")
	var bh: Dictionary = SpellShots.FIXTURES[2]
	cm.begin(wiz["id"], bh)
	t.check(cm.level == 1 and Rules.direction_8(wiz["pos"], cm.point) == Vector2i(1, 0), "cast mode: a Cone starts towards the nearest foe")
	cm.change_level(1)
	t.check(cm.level == 2 and "4d6" in cm.banner(), "cast mode: upcast to 2nd: 4d6 (%s)" % cm.banner().get_slice("\n", 0))
	cm.move(Vector2i.DOWN)
	t.check(Rules.direction_8(wiz["pos"], cm.point) == Vector2i(1, 1), "cast mode: a move key turns a Cone 45 degrees towards it")
	cm.move(Vector2i.DOWN)
	t.check(Rules.direction_8(wiz["pos"], cm.point) == Vector2i(0, 1), "cast mode: and again")
	cm.aim_at(FAR + Vector2i(1, 5))
	t.check(Rules.direction_8(wiz["pos"], cm.point) == Vector2i(-1, 0), "cast mode: the mouse aims it at once")
	var mm: Dictionary = SpellShots.FIXTURES[1]
	cm.begin(wiz["id"], mm)
	t.check(cm.candidates == [g1, g2] and cm.selected() == g1, "cast mode: Magic Missile picks among the foes in range and sight, nearest first (not friends)")
	r = cm.confirm()
	t.check(r.has("ask") and cm.picks == [g1] and cm.selected() == g2, "cast mode: the first dart placed, on to the next foe")
	r = cm.cast_now()
	t.check(r.has("send") and r["send"]["targets"] == [g1], "cast mode: the spell's key again casts with the darts placed so far")
	wiz["has_action"] = false
	cm.begin(wiz["id"], fireball)
	r = cm.confirm()
	t.check(r.has("why") and "action" in str(r["why"]), "cast mode: no action left: it says why (%s)" % str(r))
	wiz["has_action"] = true
	var sleep: Dictionary = SpellShots.FIXTURES[4]
	cm.begin(wiz["id"], sleep)
	cm.point = FAR + Vector2i(25, 5)   # behind the wall at x = 20: out of sight
	t.check(cm.confirm().has("why") and not cm.preview()["in_range"], "cast mode: a point out of sight can't be cast at")
	t.check(cm.refresh() and cm.active(), "cast mode: refresh keeps it while the hero can act")
	wiz["hp"] = 0
	t.check(not cm.refresh(), "cast mode: the caster drops: it goes")
	wiz["hp"] = int(wiz["max_hp"])
	SpellShots.off()


# --- status icons and the examine panel ---------------------------------------------------------

static func _test_status_icons(t: Node) -> void:
	var c := {"conditions": [{"id": "prone", "source": "", "duration": ""}, {"id": "poisoned", "duration": {"kind": "save_ends", "save": "con"}},
		{"id": "prone"}, {"id": "frightened", "duration": {"kind": "rounds", "rounds": 2}}], "concentration": "fireball"}
	var items := StatusIcons.of(c)
	t.check(items.map(func(it): return it["id"]) == ["prone", "poisoned", "frightened", "concentration"], "status icons: each condition once, in order, then Concentration")
	t.check(str(items[1]["words"]).begins_with("Poisoned: ") and "a Constitution save ends it" in str(items[1]["words"]) and "2 rounds" in str(items[2]["words"]),
		"status icons: a one-line rule and the duration in words (%s)" % items[1]["words"])
	t.check(StatusIcons.names(c) == "Prone, Poisoned, Frightened, Concentrating on Fireball" or StatusIcons.names(c).begins_with("Prone, Poisoned, Frightened, Concentrating"),
		"status icons: names for the party row (%s)" % StatusIcons.names(c))
	StatusIcons.info_override = {"prone": {"name": "Prone", "summary": "From the data."}}
	t.check(StatusIcons.info("prone")["rule"] == "From the data." and StatusIcons.info("made_up")["name"] == "Made up", "status icons: data first; an unknown id still gets a name")
	StatusIcons.info_override = {}
	t.check(StatusIcons.of({}).is_empty() and StatusIcons.of({"conditions": "nonsense"}).is_empty(), "status icons: none, or bad data, shows nothing")
	# on the turn bar: the chip's slot and tooltip
	CombatTests._arena(["fighter"])
	var mid := CombatTests._creature("goblin", Vector2i(5, 5))
	GameState.monsters[mid]["conditions"] = [{"id": "prone"}]
	CombatTests._fight()
	var list := TurnBar.entries_from_state(GameState.current_actor(), func(_id): return true, 1, func(_i): return Color.WHITE)
	var e: Dictionary = list.filter(func(x): return x["id"] == mid)[0]
	t.check(e["statuses"].size() == 1 and "Prone: " in TurnBar.chip_words(e), "status icons: the turn bar's entry carries them and the chip's tooltip names them")
	var bar := TurnBar.new()
	bar.show_entries(list, 1)
	var chip: Dictionary = bar._chips[list.find(e)]
	t.check((chip["icons"] as StatusIcons.Row).items.size() == 1 and (chip["icons"] as StatusIcons.Row).visible, "status icons: the chip's slot shows the badge")
	bar.free()
	var row := StatusIcons.Row.new()
	row.show_items(StatusIcons.of(c), 14.0)
	t.check(row.custom_minimum_size.x > 0 and "Concentrating" in row.tooltip_text, "status icons: a row control sizes to its badges, names in its tooltip")
	row.free()
	t.check(Hud.gear_text({"potions": 1, "statuses": StatusIcons.of({"conditions": [{"id": "restrained"}]})}).ends_with("Restrained"), "status icons: the party row says them in words too")


static func _test_examine_model(t: Node) -> void:
	CombatTests._arena(["fighter", "wizard"])
	var mid := CombatTests._creature("skeleton", Vector2i(6, 12))
	var m: Dictionary = GameState.monsters[mid]
	m["conditions"] = [{"id": "frightened", "duration": {"kind": "rounds", "rounds": 1}}]
	var ex := ExaminePanel.new()
	var md := ex.model(mid)
	t.check(md["title"] == str(m["name"]).capitalize() and "AC %d" % int(m["ac"]) in str(md["subtitle"]) and md["statuses"].size() == 1 and "Frightened" in str(md["lines"][0]),
		"examine: a creature's name, AC, how hurt it looks, its conditions with their rules")
	t.check("Nothing out of the ordinary" in "\n".join(PackedStringArray(md["lines"])) or int(md["traits_unknown"]) > 0, "examine: nothing seen yet says so")
	ex.note_event({"type": "attack", "target": mid, "adjust": "vulnerable", "damage_type": "bludgeoning"})
	md = ex.model(mid)
	t.check("Takes double from bludgeoning damage" in "\n".join(PackedStringArray(md["lines"])), "examine: a blow seen doing double: the party knows it (%s)" % str(md["lines"]))
	var other := CombatTests._creature("skeleton", Vector2i(8, 12))
	t.check("Takes double from bludgeoning damage" in "\n".join(PackedStringArray(ex.model(other)["lines"])), "examine: what the party learnt of one skeleton holds for the next")
	ex.note_event({"type": "reset"})
	t.check(ex.known.is_empty(), "examine: a new delve forgets it")
	var hd := ex.model(CombatTests._hero(1)["id"])
	t.check(hd["hero"] and "Wizard" in str(hd["subtitle"]) and "HP" in str(hd["subtitle"]), "examine: a hero's summary (%s)" % hd["subtitle"])
	t.check(ex.open(mid) and ex.visible and ex.subject == mid, "examine: opens on a creature")
	GameState._remove_monster(mid) if GameState.has_method("_remove_monster") else GameState.monsters.erase(mid)
	ex.refresh()
	t.check(not ex.visible, "examine: closes when the creature is gone")
	var traits := ExaminePanel.traits_of("no_such_creature")
	t.check(traits.is_empty(), "examine: an unknown kind has no traits")
	ex.free()


# --- layout: the bar, the wheel and the panel at every window size and UI scale ------------------

static func _test_spell_layout(t: Node) -> void:
	SpellShots.use_fixtures()
	CombatTests._arena(["wizard"])
	var wiz := CombatTests._hero(0)
	var problems: Array = []
	for size in [Vector2(1280, 720), Vector2(1280, 800), Vector2(1920, 1080), Vector2(1706, 720), Vector2(1280, 1024)]:
		for scale in [0.75, 1.0, 1.5, 2.0]:
			var hud := Hud.new()
			var frame: Control = t._ui_frame(hud, size, scale)
			var dcfg := ConfigFile.new()
			dcfg.set_value("ui", "scale", scale)
			var dice := DiceRoller.create(frame, Presenter.new(), dcfg)
			hud.attach_dice(dice)
			hud.show_banner("Fireball  ·  3rd-level slot  ·  DC 13 Dexterity save  ·  3 foes  ·  Goblin 55% fails ~19, Goblin 55% fails ~19\n{{fire}}: cast  ·  {{move}}: aim  ·  {{cancel}}: back", true)
			hud.show_hint("move", Hints.text("move"))
			hud.show_actions(wiz, {"own_heroes": 1}, 7)   # 0.9.0 T2: the spells are slots of the action bar
			await t._settle()
			hud._relayout()
			await t._settle()
			var where := "%dx%d x%.2f" % [size.x, size.y, scale]
			var area := Rect2(Vector2.ZERO, size)
			var blocks: Dictionary = hud.blocks()
			var bar: Rect2 = blocks.get("action bar", Rect2())
			if not hud.spell_bar.visible or not t._inside(bar, area):
				problems.append("bar %s off screen at %s" % [bar, where])
			problems.append_array(HudTests._blocks_problems(t, hud, dice, size, where))
			for i in 9:
				var sl: Control = hud.spell_bar.slot(i)
				if sl == null or sl.size.x < 10.0 or not bar.encloses(sl.get_global_rect().grow(-0.5)):
					problems.append("slot %d at %s" % [i + 1, where])
			hud.show_examine(wiz["id"])
			await t._settle()
			problems.append_array(HudTests._blocks_problems(t, hud, dice, size, where + " examine"))
			hud.examine.close()
			hud.radial.open(hud.spell_bar.entries, hud.spell_bar.states, 7)
			await t._settle()
			for i in 9:
				var c := hud.radial._center() + Vector2.from_angle(hud.radial.angle_of(i)) * hud.radial._radius()
				var cell := Rect2(c - Vector2.ONE * hud.radial._cell() / 2.0, Vector2.ONE * hud.radial._cell())
				if not Rect2(Vector2.ZERO, Vector2(size.x - hud.side_width, size.y)).encloses(cell):
					problems.append("wheel spell %d leaves the map area at %s" % [i + 1, where])
			hud.radial.close()
			frame.queue_free()
	t.check(problems.is_empty(), "layout: the spell bar, the examine panel and the spell wheel fit every window size and UI scale 0.75-2.0, covering nothing %s" % str(problems.slice(0, 6)))
	SpellShots.off()


# --- in the game: keys, pad and mouse ------------------------------------------------------------

static func _key(t: Node, key: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = key
		ev.physical_keycode = key
		ev.pressed = down
		Input.parse_input_event(ev)
		await t.get_tree().process_frame
	await t._settle()


static func _pad(t: Node, button: JoyButton) -> void:
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = down
		ev.pressure = 1.0 if down else 0.0
		Input.parse_input_event(ev)
		await t.get_tree().process_frame
	await t._settle()


static func _stick(t: Node, axis: JoyAxis, value: float) -> void:
	for v in [value, 0.0]:
		var ev := InputEventJoypadMotion.new()
		ev.axis = axis
		ev.axis_value = v
		Input.parse_input_event(ev)
		await t.get_tree().process_frame
	await t._settle()


static func _test_spells_in_the_game(t: Node) -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	await t._settle()
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 1
	main._start_local()
	await t._settle()
	SpellUi.provider = func(_h): return SpellShots.FIXTURES.duplicate(true)
	SpellUi.slot_provider = func(_h): return SpellShots.FIXTURE_SLOTS.duplicate(true)
	main._on_state_changed()
	for i in 10:
		await t.get_tree().process_frame
	var sent: Array = []
	main.spells.send = func(intent: Dictionary): sent.append(intent)
	var id: String = main._acting_id()
	t.check(main.hud.spell_bar.visible and main.hud.spell_bar.entries.size() == 9, "in the game: the spell bar shows the acting hero's spells")
	# keyboard: 2 picks Burning Hands, = upcasts, an arrow turns it, F casts
	await _key(t, KEY_2)
	t.check(main.spells.casting() and main.spells.cast.entry["id"] == "burning_hands" and not main.board.casting.is_empty() and main.hud.spell_bar.selected == 1,
		"keys: 2 opens the cast mode on spell 2, the area on the map, its slot lit")
	t.check("Burning Hands" in main.hud.banner_text, "keys: the banner says what is being cast (%s)" % main.hud.banner_text.get_slice("\n", 0))
	await _key(t, KEY_EQUAL)
	t.check(main.spells.cast.level == 2, "keys: = picks a higher slot (upcast)")
	await _key(t, KEY_MINUS)
	t.check(main.spells.cast.level == 1, "keys: - a lower one")
	var before: Vector2i = main.spells.cast.point
	await _key(t, KEY_DOWN)
	t.check(main.spells.cast.point != before, "keys: an arrow turns the Cone")
	var pos: Vector2i = GameState.players[id]["pos"]
	await _key(t, KEY_F)
	t.check(sent.size() == 1 and sent[0]["type"] == "cast" and sent[0]["spell"] == "burning_hands" and sent[0]["level"] == 1 and sent[0].has("point") and not main.spells.casting(),
		"keys: F casts: one cast intent, the mode put away %s" % str(sent))
	t.check(GameState.players[id]["pos"] == pos, "keys: the arrow in the cast mode moved nobody")
	await _key(t, KEY_8)
	await _key(t, KEY_ESCAPE)
	t.check(not main.spells.casting() and not main.pause_menu.visible and main.board.casting.is_empty(), "keys: Esc puts the cast away (and opens no menu)")
	# the pad: right stick left opens the wheel, the D-pad steps, A picks, A casts
	Glyphs._set_device("xbox", "xbox")
	await _stick(t, JOY_AXIS_RIGHT_X, -1.0)
	t.check(main.hud.radial.visible, "pad: right stick left opens the spell wheel")
	await _pad(t, JOY_BUTTON_DPAD_RIGHT)
	t.check(main.hud.radial.index == 1, "pad: the D-pad steps round it")
	await _stick(t, JOY_AXIS_LEFT_Y, 1.0)
	var down_at: int = main.hud.radial.index
	t.check(down_at >= 0 and absf(angle_difference(main.hud.radial.angle_of(down_at), PI / 2.0)) <= TAU / 18.0 + 0.01, "pad: the left stick points at the spell that way (%d)" % down_at)
	await _pad(t, JOY_BUTTON_DPAD_LEFT)
	main.hud.radial.index = 1
	await _pad(t, JOY_BUTTON_A)
	t.check(not main.hud.radial.visible and main.spells.casting() and main.spells.cast.entry["id"] == "burning_hands", "pad: A picks the spell: the cast mode")
	await _pad(t, JOY_BUTTON_RIGHT_SHOULDER)
	t.check(main.spells.cast.level == 2, "pad: RB upcasts while casting (and drinks no potion)")
	await _pad(t, JOY_BUTTON_A)
	t.check(sent.size() == 2 and sent[1]["level"] == 2 and not main.spells.casting(), "pad: A casts")
	await _stick(t, JOY_AXIS_RIGHT_X, -1.0)
	await _pad(t, JOY_BUTTON_B)
	t.check(not main.hud.radial.visible and not main.spells.casting(), "pad: B closes the wheel")
	Glyphs._set_device("keyboard", "xbox")
	# the mouse: a click on the bar, the pointer aims, a click casts (the second, past the warning)
	var slot: Control = main.hud.spell_bar.slot(7)
	await MouseTests._click_at(t, slot.get_global_rect().get_center())
	t.check(main.spells.casting() and main.spells.cast.entry["id"] == "fireball", "mouse: a click on the bar's slot opens the cast mode")
	var spot := UiShots.far_floor(id, 3)
	var move := InputEventMouseMotion.new()
	move.position = main.board.tile_to_screen(spot)
	move.global_position = move.position
	t.get_viewport().push_input(move, true)
	await t._settle()
	t.check(main.spells.cast.point == spot and main.tooltip.visible and "Click: cast Fireball" in main.tooltip.text_label.text, "mouse: the pointer puts the point there, the tooltip says what a click does")
	await MouseTests._click_at(t, main.board.tile_to_screen(spot))
	t.check(sent.size() == 2 and main.spells.casting() and "you" in main.hud.banner_text, "mouse: a Fireball on your own head asks first")
	await MouseTests._click_at(t, main.board.tile_to_screen(spot))
	t.check(sent.size() == 3 and sent[2]["spell"] == "fireball" and sent[2]["point"] == spot, "mouse: the second click casts")
	await MouseTests._click_at(t, slot.get_global_rect().get_center())
	await MouseTests._click_at(t, main.board.tile_to_screen(spot), MOUSE_BUTTON_RIGHT)
	t.check(not main.spells.casting(), "mouse: a right click puts it away")
	# examine: a right-click on the hero, L, Esc
	await MouseTests._click_at(t, main.board.tile_to_screen(GameState.players[id]["pos"]), MOUSE_BUTTON_RIGHT)
	t.check(main.hud.examine.visible and main.hud.examine.subject == id, "examine: a right-click on a hero looks closer")
	await _key(t, KEY_ESCAPE)
	t.check(not main.hud.examine.visible and not main.pause_menu.visible, "examine: Esc closes it (and opens no menu)")
	await _key(t, KEY_L)
	t.check(main.hud.examine.visible, "examine: L looks at the nearest")
	await _key(t, KEY_L)
	t.check(not main.hud.examine.visible, "examine: L again closes it")
	t.check(sent.size() == 3, "nothing else was sent")
	SpellShots.off()
	Net.leave()
	main.queue_free()
	await t._settle()


## The merged 0.8.0 (no fixtures): a Wizard's own spells from the spellcasting engine on the bar
## (Spellcasting.ui_entries / ui_slots), a number key and F cast Magic Missile through the real
## cast intent, the slot is spent and the spell_cast event is emitted; the pad's wheel holds
## the spells and Heroic Inspiration, and picking it sends arm_inspiration.
static func _test_real_spells_in_the_game(t: Node) -> void:
	SpellShots.off()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	await t._settle()
	main.seed_edit.text = "4243"
	main.heroes_spin.value = 1
	main.title.pick_class("wizard")
	main._start_local()
	await t._settle()
	var id: String = main._acting_id()
	var wiz: Dictionary = GameState.players[id]
	t.check(str(wiz["class_id"]) == "wizard", "real spells: the hero is a Wizard")
	main._on_state_changed()
	for i in 5:
		await t.get_tree().process_frame
	var bar: Array = main.hud.spell_bar.entries
	var ids: Array = bar.map(func(e): return str(e["id"]))
	t.check(not bar.is_empty() and ids.all(func(x): return Spellcasting.knows(wiz, x)) and "magic_missile" in ids,
		"real spells: the bar shows the Wizard's own spells from the engine %s" % str(ids))
	t.check(SpellUi.slots(wiz) == Spellcasting.ui_slots(wiz) and SpellUi.slots(wiz).get(1, [0, 0])[0] == 2, "real spells: the bar's pips are the engine's slots %s" % str(SpellUi.slots(wiz)))
	var spot := UiShots.far_floor(id, 3)
	var gob := "m%d" % GameState._next_id
	GameState._next_id += 1
	var spec := GameData.monster("goblin")
	GameState.monsters[gob] = {"id": gob, "key": "goblin", "name": spec.name, "pos": spot, "hp": 60, "max_hp": 60, "ac": spec.ac, "attack_bonus": spec.attack_bonus,
		"damage": spec.damage, "speed": spec.speed, "dex": spec.dex, "awake": true, "room": -1, "lost_turns": 0, "has_reaction": true}
	GameState._rebuild_indexes()
	main._on_state_changed()
	await t._settle()
	var k: int = ids.find("magic_missile")
	var fired: Array = []
	var watch := func(ev: Dictionary): if str(ev.get("type", "")) == "spell_cast": fired.append(ev)
	GameState.game_event.connect(watch)
	await _key(t, KEY_1 + k)
	t.check(main.spells.casting() and main.spells.cast.entry["id"] == "magic_missile", "real spells: key %d opens Magic Missile" % (k + 1))
	await _key(t, KEY_F)
	await t._settle()
	GameState.game_event.disconnect(watch)
	t.check(not fired.is_empty() and str(fired[0]["spell"]) == "magic_missile" and int(GameState.players[id]["slots"][0]) == 1,
		"real spells: F casts it through the cast intent: spell_cast, a 1st-level slot spent (%s, slots %s)" % [str(fired), str(GameState.players[id]["slots"])])
	t.check(int(GameState.monsters[gob]["hp"]) < 60 if GameState.monsters.has(gob) else true, "real spells: the darts hit the goblin")
	# the pad's wheel: the spells and, for a hero with it, Heroic Inspiration
	Inspiration.grant(GameState, GameState.players[id], "dev", "test")
	main._on_state_changed()
	var sent: Array = []
	main.spells.send = func(intent: Dictionary): sent.append(intent)
	Glyphs._set_device("xbox", "xbox")
	await _stick(t, JOY_AXIS_RIGHT_X, -1.0)
	var wheel: Array = main.hud.radial.entries
	t.check(main.hud.radial.visible and wheel.size() == bar.size() + 1 and str(wheel[-1].get("action", "")) == "inspiration",
		"pad: the wheel holds the spells and Heroic Inspiration (%d entries)" % wheel.size())
	main.hud.radial.index = wheel.size() - 1
	await _pad(t, JOY_BUTTON_A)
	t.check(sent.size() == 1 and sent[0]["type"] == "arm_inspiration" and sent[0]["actor"] == id and sent[0]["on"] == false and not main.hud.radial.visible,
		"pad: picking Inspiration in the wheel sends arm_inspiration (keep it: it was ready) %s" % str(sent))
	Glyphs._set_device("keyboard", "xbox")
	Net.leave()
	main.queue_free()
	await t._settle()
