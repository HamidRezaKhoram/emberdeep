class_name Rules
extends RefCounted
## A small slice of the SRD 5.2.1 core mechanics (see docs/LEGAL.md and docs/DESIGN.md).
## Only what the skeleton needs: ability modifiers, d20 tests, attacks and damage.

const ABILITIES := ["str", "dex", "con", "int", "wis", "cha"]
const ABILITY_NAMES := {
	"str": "Strength", "dex": "Dexterity", "con": "Constitution",
	"int": "Intelligence", "wis": "Wisdom", "cha": "Charisma",
}


static func ability_modifier(score: int) -> int:
	return floori((score - 10) / 2.0)


static func proficiency_bonus(level: int) -> int:
	return 2 + floori((maxi(level, 1) - 1) / 4.0)


## Ability modifier plus proficiency when the hero is trained in the requested skill
## (doubled with Expertise).
static func check_modifier(hero: Dictionary, ability: String, skill_id: String = "") -> int:
	return ability_modifier(int(hero["abilities"][ability])) + skill_proficiency(hero, skill_id)


## What proficiency adds to a check with this skill: 0 untrained, the Proficiency
## Bonus when trained, twice that with Expertise (SRD 5.2.1 Rules Glossary).
static func skill_proficiency(hero: Dictionary, skill_id: String) -> int:
	if skill_id == "" or not skill_id in hero.get("skills", []):
		return 0
	var bonus := proficiency_bonus(int(hero.get("level", 1)))
	return bonus * 2 if skill_id in hero.get("expertise", []) else bonus


## Ability check or saving throw. A natural 20 or 1 has no special effect here
## (in the 2024 rules only attack rolls treat them specially).
## lucky: Halfling Luck (see Dice.d20).
static func ability_check(dice: Dice, modifier: int, dc: int, mode: int = 0, lucky: bool = false) -> Dictionary:
	var r := dice.d20(mode, lucky)
	var natural: int = int(r["natural"])
	var total: int = natural + modifier
	return {"natural": natural, "rolls": r["rolls"], "modifier": modifier, "total": total, "dc": dc, "success": total >= dc, "rerolled": r["rerolled"]}


## Attack roll against an Armor Class. A natural 20 always hits and is a
## critical hit; a natural 1 always misses. mode: 1 Advantage, -1 Disadvantage
## (`rolls` then holds both d20s). crit_on: the lowest natural roll that is a Critical
## Hit (19 with the Champion's Improved Critical); a natural 1 still always misses.
static func attack_roll(dice: Dice, attack_bonus: int, armor_class: int, mode: int = 0, lucky: bool = false, crit_on: int = 20) -> Dictionary:
	var r := dice.d20(mode, lucky)
	var natural: int = int(r["natural"])
	var total: int = natural + attack_bonus
	var crit := natural >= clampi(crit_on, 2, 20)
	var hit := crit or (natural != 1 and total >= armor_class)
	return {"natural": natural, "rolls": r["rolls"], "total": total, "hit": hit, "crit": crit, "rerolled": r["rerolled"]}


## Squares between two tiles for range and "within 5 feet": a diagonal step counts as
## one square, like a straight one (each square is 5 feet). Movement stays four-way.
static func squares_between(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## Damage from a dice expression. A critical hit doubles the dice, not the modifier.
## min_die: each die counts at least this much (Great Weapon Fighting: 3); the same dice are rolled.
static func damage(dice: Dice, expr: String, crit: bool = false, min_die: int = 1) -> int:
	var spec := Dice.parse(expr)
	if spec.is_empty():
		return 0
	var count: int = int(spec["count"]) * (2 if crit else 1)
	var total: int = int(spec["modifier"])
	for i in count:
		total += maxi(dice.roll_die(int(spec["sides"])), min_die)
	return maxi(total, 0)


## The chance of each natural d20 result (index 1..20; index 0 unused) for a roll made as
## Dice.d20() makes it: mode 1 Advantage, -1 Disadvantage (they cancel out before this),
## lucky: Halfling Luck rerolls a 1 on the die that counts, once (with two dice, the first
## die showing 1 is rolled again and the higher or lower kept again). Exact, not sampled.
static func d20_distribution(mode: int = 0, lucky: bool = false) -> PackedFloat64Array:
	var p := PackedFloat64Array()
	p.resize(21)
	p.fill(0.0)
	if mode == 0:
		for n in range(1, 21):
			if lucky and n == 1:
				for r in range(1, 21):
					p[r] += 1.0 / 400.0
			else:
				p[n] += 1.0 / 20.0
		return p
	for a in range(1, 21):
		for b in range(1, 21):
			var pick := maxi(a, b) if mode > 0 else mini(a, b)
			if lucky and pick == 1:
				# Dice.d20: rolls[rolls.find(1)] is rolled again; the other die stays
				var other := b if a == 1 else a
				for r in range(1, 21):
					p[maxi(r, other) if mode > 0 else mini(r, other)] += 1.0 / 8000.0
			else:
				p[pick] += 1.0 / 400.0
	return p


## The odds of an attack roll (Rules.attack_roll with the same arguments), worked out
## exactly: {hit: 0..1, crit: 0..1 (a part of hit), mode, need: the lowest natural d20 that
## hits}. A natural 20 always hits and a natural 1 always misses (SRD 5.2.1 Playing the
## Game, Attack Rolls); crit_on 19: the Champion's Improved Critical. mode is clamped to
## -1..1: sources of Advantage and Disadvantage cancel out before the roll. Every number on
## screen about a hit comes from here (hover, targeting, the sheet), so they agree.
static func hit_chance(attack_bonus: int, armor_class: int, mode: int = 0, lucky: bool = false, crit_on: int = 20) -> Dictionary:
	var m := clampi(mode, -1, 1)
	var p := d20_distribution(m, lucky)
	var c := clampi(crit_on, 2, 20)
	var hit := 0.0
	var crit := 0.0
	var need := 21
	for n in range(1, 21):
		var is_crit := n >= c
		if is_crit or (n != 1 and n + attack_bonus >= armor_class):
			hit += p[n]
			need = mini(need, n)
		if is_crit:
			crit += p[n]
	return {"hit": hit, "crit": crit, "mode": m, "need": need}


## The chance a d20 Test with this modifier fails against a DC (Rules.ability_check): a
## saving throw has no automatic success or failure on a 20 or a 1 (SRD 5.2.1). For a
## spell that forces a save, this is the chance the target takes the full effect.
static func fail_chance(modifier: int, dc: int, mode: int = 0, lucky: bool = false) -> float:
	var p := d20_distribution(clampi(mode, -1, 1), lucky)
	var fail := 0.0
	for n in range(1, 21):
		if n + modifier < dc:
			fail += p[n]
	return fail


## A chance as the screen shows it: "65%", with "<1%" and ">99%" at the ends so a sure
## thing is never promised unless it is one ("0%" and "100%" only when exact).
static func percent(chance: float) -> String:
	if chance <= 0.0:
		return "0%"
	if chance >= 1.0:
		return "100%"
	var v := roundi(chance * 100.0)
	if v < 1:
		return "<1%"
	if v > 99:
		return ">99%"
	return "%d%%" % v


## Bloodied (SRD 5.2.1 Rules Glossary): a creature with half its Hit Points or fewer left.
## Shown on creatures' tokens, the turn bar and the tooltip; it changes no rule here.
static func is_bloodied(hp: int, max_hp: int) -> bool:
	return hp > 0 and hp * 2 <= maxi(1, max_hp)


## How a creature looks, in words, for the tooltip and the turn bar: "unhurt", "wounded",
## "Bloodied" (half its Hit Points or fewer), "down" at 0.
static func health_word(hp: int, max_hp: int) -> String:
	if hp <= 0:
		return "down"
	if hp >= max_hp:
		return "unhurt"
	return "Bloodied" if is_bloodied(hp, max_hp) else "wounded"


# --- areas of effect and cover on the grid (roadmap 0.8.0 T4) ---------------------------------
# SRD 5.2.1 Rules Glossary, Area of Effect: an area has a point of origin and extends in
# straight lines from it; "If all straight lines extending from the point of origin to a
# location in the area of effect are blocked", that location is not in the area, and only
# Total Cover blocks a line. The shapes: Cone, Cube, Emanation, Line, Sphere (Cylinder plays
# as a Sphere on a flat map). The SRD gives no grid templates, so Emanation places them on the
# squares with its own grid rules (Playing the Game: each square is 5 feet, a diagonal step
# counts as one square, as squares_between() counts range), which keep one distance rule for
# range and areas: a creature 4 squares away is in reach of a 20-ft range and inside a 20-ft
# Sphere alike. docs/ARCHITECTURE.md, "Spell UI contract", has the tables and pictures.

## The shapes area() knows. "square" is a Cube placed at a point (Web), "cube" a Cube that
## originates from its creator (Thunderwave); "emanation" leaves out its creator's square.
const AREA_SHAPES := ["sphere", "emanation", "square", "cube", "cone", "line"]
## The eight directions a Cone, a Cube from its creator or a Line snaps to (east first,
## clockwise on screen: y grows downwards).
const DIRS_8 := [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]


## The squares an area of effect covers, sorted by row then column (a Line: in order from its
## origin) (pure; the preview and the
## rules call this same function, so the picture is the truth). Sizes are in squares.
##   sphere     every square within `size` of `origin` (the point), origin included
##   emanation  as sphere around a creature at `origin`, its own square left out
##   square     a Cube of side `size` set down at the point `origin` (centred; an even side
##              reaches one square further right and down), origin included
##   cube       a Cube of side `size` from a creature at `origin` towards `toward`: its near
##              face touches the creature's square (diagonally: the corner)
##   cone       from a creature at `origin` towards `toward` (snapped to 8 directions), `size`
##              squares long; the row k squares out is k squares wide at its far edge, so it
##              holds 2*floor(k/2)+1 squares: 1, 3, 3, 5, 5... (a 15-ft Cone: 7 squares)
##   line       from `origin` towards `toward` (any direction), `size` squares long, 1 wide
## map: the DungeonGenerator, or null for open floor (the spell bar's little pictures, tests).
## With a map, only squares light passes through count (walls and closed doors never), and
## only those the origin has a line of sight to (DungeonGenerator.has_line_of_sight, the
## game's own sight); a Line stops at the first square it cannot enter, or where it would
## slip diagonally between two blocked squares.
static func area(shape: String, origin: Vector2i, size: int, toward: Vector2i = Vector2i.ZERO, map: DungeonGenerator = null) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var n := maxi(0, size)
	match shape:
		"sphere", "emanation":
			for y in range(-n, n + 1):
				for x in range(-n, n + 1):
					var p := origin + Vector2i(x, y)
					if (x != 0 or y != 0 or shape == "sphere") and _area_reaches(map, origin, p):
						out.append(p)
			return out
		"square":
			var lo := -floori((n - 1) / 2.0)
			for y in range(lo, lo + n):
				for x in range(lo, lo + n):
					var p := origin + Vector2i(x, y)
					if _area_reaches(map, origin, p):
						out.append(p)
			return out
		"line":
			return _area_line(origin, n, toward, map)
	var d := direction_8(origin, toward)
	if shape == "cone":
		for k in range(1, n + 1):
			var half := floori(k / 2.0)
			if d.x == 0 or d.y == 0:
				var across := Vector2i(-d.y, d.x)
				for o in range(-half, half + 1):
					_area_add(out, map, origin, origin + d * k + across * o)
			else:
				_area_add(out, map, origin, origin + Vector2i(d.x * k, d.y * k))
				for o in range(1, half + 1):
					_area_add(out, map, origin, origin + Vector2i(d.x * k, d.y * (k - o)))
					_area_add(out, map, origin, origin + Vector2i(d.x * (k - o), d.y * k))
	elif shape == "cube":
		if d.x == 0 or d.y == 0:
			var across := Vector2i(-d.y, d.x)
			var lo := -floori((n - 1) / 2.0)
			for k in range(1, n + 1):
				for o in range(lo, lo + n):
					_area_add(out, map, origin, origin + d * k + across * o)
		else:
			for a in range(1, n + 1):
				for b in range(1, n + 1):
					_area_add(out, map, origin, origin + Vector2i(d.x * a, d.y * b))
	out.sort_custom(_row_major)
	return out


## The direction from `origin` to `toward` snapped to the nearest of the 8 (DIRS_8); east
## when they are the same square. Ties at exactly 22.5 degrees go to the straight direction.
static func direction_8(origin: Vector2i, toward: Vector2i) -> Vector2i:
	var v := toward - origin
	if v == Vector2i.ZERO:
		return Vector2i(1, 0)
	var ax := absi(v.x)
	var ay := absi(v.y)
	# tan(22.5) = 0.41421...: within it, straight; else diagonal. Integer test, no floats.
	if ay * 1000 <= ax * 414:
		return Vector2i(signi(v.x), 0)
	if ax * 1000 <= ay * 414:
		return Vector2i(0, signi(v.y))
	return Vector2i(signi(v.x), signi(v.y))


## A spell's area (ARCHITECTURE.md, spell UI contract: area {shape, size_tiles}) for a cast
## by a creature at `caster` aimed at `point`: a spell that targets a point sets a Sphere
## or a Cube down there ("square"); a spell from the caster ("self") sends its Cone, Cube or
## Line towards the point, and an Emanation or a Sphere goes round the caster.
static func spell_area(spell: Dictionary, caster: Vector2i, point: Vector2i, map: DungeonGenerator = null) -> Array[Vector2i]:
	var a = spell.get("area")
	if typeof(a) != TYPE_DICTIONARY:
		return [] as Array[Vector2i]
	var shape := str(a.get("shape", ""))
	var size := int(a.get("size_tiles", 0))
	var at_point := str(spell.get("target", "")) == "point"
	match shape:
		"sphere", "cylinder":
			return area("sphere", point if at_point else caster, size, point, map)
		"emanation":
			return area("emanation", caster, size, point, map)
		"cube":
			return area("square", point, size, point, map) if at_point else area("cube", caster, size, point, map)
		"cone", "line":
			return area(shape, caster, size, point, map)
	return [] as Array[Vector2i]


static func _row_major(a: Vector2i, b: Vector2i) -> bool:
	return a.y < b.y if a.y != b.y else a.x < b.x


static func _area_add(out: Array[Vector2i], map: DungeonGenerator, origin: Vector2i, p: Vector2i) -> void:
	if _area_reaches(map, origin, p):
		out.append(p)


## An area reaches p from its origin: open floor (light passes) in the origin's line of sight.
static func _area_reaches(map: DungeonGenerator, origin: Vector2i, p: Vector2i) -> bool:
	if map == null:
		return true
	if not map.is_transparent(p):
		return false
	return p == origin or map.has_line_of_sight(origin, p)


static func _area_line(origin: Vector2i, n: int, toward: Vector2i, map: DungeonGenerator) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var v := toward - origin
	if v == Vector2i.ZERO:
		v = Vector2i(1, 0)
	var steps := maxi(absi(v.x), absi(v.y))
	var prev := origin
	for k in range(1, n + 1):
		var p := origin + Vector2i(roundi(float(k * v.x) / steps), roundi(float(k * v.y) / steps))
		if map != null:
			if not map.is_transparent(p):
				break
			var step := p - prev
			if step.x != 0 and step.y != 0 and not map.is_transparent(prev + Vector2i(step.x, 0)) and not map.is_transparent(prev + Vector2i(0, step.y)):
				break   # no slipping between two walls that meet at a corner
		out.append(p)
		prev = p
	return out


## Cover (SRD 5.2.1 Rules Glossary, Cover; Playing the Game, Combat): Half Cover +2 to AC and
## Dexterity saving throws, Three-Quarters Cover +5, Total Cover: can't be targeted directly;
## only the best degree counts; walls and creatures (friend or foe) give it, a creature at most
## Half Cover; and only from an effect on the far side. The SRD leaves how to read it off a
## grid to the table; Emberdeep uses the usual corner test: from the corner of the attacker's
## square that sees best, draw lines to the four corners of the target's square. A line is
## blocked where it passes through the inside of a wall square (or a creature's square), or
## runs along an edge with a blocked square on both sides; touching a corner blocks nothing.
##   no line blocked                    none
##   1-2 lines blocked by walls, or any by a creature   half (+2)
##   3-4 lines blocked by walls         three-quarters (+5)
##   no line of sight (the game's own)  total: can't be targeted
## Returns {degree: "none"|"half"|"three_quarters"|"total", bonus: 0|2|5, by: ""|"wall"|"creature"}.
## occupied: where creatures stand, as dictionaries keyed by square (any value; e.g. the
## creature index and the heroes' squares), or a Callable (Vector2i) -> bool; the attacker's
## and target's own squares never block. Pure; adjacent squares have none.
static func cover(from: Vector2i, to: Vector2i, map: DungeonGenerator, occupied: Variant = null) -> Dictionary:
	var none := {"degree": "none", "bonus": 0, "by": ""}
	if map == null or from == to:
		return none
	if squares_between(from, to) <= 1:
		return none   # neighbours always see each other (no square between)
	# every corner-to-corner line, and the line of sight, stays inside the two squares' bounding
	# box: nothing in it, no cover; no wall in it, nothing blocks the sight
	var lo := Vector2i(mini(from.x, to.x), mini(from.y, to.y))
	var hi := Vector2i(maxi(from.x, to.x), maxi(from.y, to.y))
	# the box's squares, each worked out once (what _blocker() gives) and read by the lines; a
	# line whose squares hold none of the box's blockers is clear without walking it
	var grid := PackedByteArray()
	var blockers: Array[Vector2i] = []
	var w := hi.x - lo.x + 1
	if w * (hi.y - lo.y + 1) <= 400:
		var walls := _box_grid(grid, blockers, lo, hi, from, to, map, occupied)
		if walls and not map.has_line_of_sight(from, to):
			return {"degree": "total", "bonus": 0, "by": "wall"}
		if blockers.is_empty():
			return none
	elif not map.has_line_of_sight(from, to):
		return {"degree": "total", "bonus": 0, "by": "wall"}
	var targets := [Vector2(to), Vector2(to) + Vector2(1, 0), Vector2(to) + Vector2(0, 1), Vector2(to) + Vector2(1, 1)]
	var best := 99
	var best_by := ""
	# the attacker's corners nearest the target first (most often the best), and a corner stops
	# being counted once it can't beat the best so far
	var corners := [Vector2(from), Vector2(from) + Vector2(1, 0), Vector2(from) + Vector2(0, 1), Vector2(from) + Vector2(1, 1)]
	var mid := Vector2(to) + Vector2(0.5, 0.5)
	corners.sort_custom(func(a, b): return a.distance_squared_to(mid) < b.distance_squared_to(mid))
	for corner in corners:
		var walls := 0
		var creatures := 0
		var beaten := false
		for t in targets:
			var b := _segment_in_box(corner, t, from, to, map, occupied, grid, lo, hi, w, blockers) if not grid.is_empty() \
				else _segment_blocked(corner, t, from, to, map, occupied)
			if b == 2:
				walls += 1
			elif b == 1:
				creatures += 1
			if (walls >= 3 and best <= 2) or ((walls >= 1 or creatures >= 1) and best <= 1):
				beaten = true
				break
		if beaten:
			continue
		var level := 0
		var by := ""
		if walls >= 3:
			level = 2
			by = "wall"
		elif walls >= 1:
			level = 1
			by = "wall"
		elif creatures >= 1:
			level = 1
			by = "creature"
		if level < best:
			best = level
			best_by = by
		if best == 0:
			return none
	return {"degree": "half" if best == 1 else "three_quarters", "bonus": 2 if best == 1 else 5, "by": best_by}


## What a square does to a line: 0 nothing, 1 a creature stands there, 2 a wall (light can't pass).
static func _blocker(p: Vector2i, from: Vector2i, to: Vector2i, map: DungeonGenerator, occupied: Variant) -> int:
	if p == from or p == to:
		return 0
	if not map.is_transparent(p):
		return 2
	if occupied is Array:
		for d in occupied:
			if (d as Dictionary).has(p):
				return 1
	elif occupied is Callable and (occupied as Callable).call(p):
		return 1
	return 0


## Fills cover()'s grid (lo..hi, row by row) with what _blocker() gives each square, and lists
## the squares that block; true when one is a wall (2). Reads the map's tiles and the
## creatures' squares directly: the same as _blocker() (map.is_transparent(); a creature's
## square; never from or to), square by square.
static func _box_grid(grid: PackedByteArray, blockers: Array[Vector2i], lo: Vector2i, hi: Vector2i, from: Vector2i, to: Vector2i,
		map: DungeonGenerator, occupied: Variant) -> bool:
	var w := hi.x - lo.x + 1
	grid.resize(w * (hi.y - lo.y + 1))
	var walls := false
	if not occupied is Array:
		var i := 0
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var v := _blocker(Vector2i(x, y), from, to, map, occupied)
				grid[i] = v
				if v != 0:
					blockers.append(Vector2i(x, y))
					walls = walls or v == 2
				i += 1
		return walls
	grid.fill(0)
	var tiles: Dictionary = map.tiles
	var k := 0
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var t := int(tiles.get(Vector2i(x, y), DungeonGenerator.Tile.VOID))
			if t != DungeonGenerator.Tile.FLOOR and t != DungeonGenerator.Tile.DOOR_OPEN and t != DungeonGenerator.Tile.STAIRS_DOWN:
				grid[k] = 2
				walls = true
			k += 1
	for d in occupied:
		for p in d:
			if p is Vector2i and p.x >= lo.x and p.y >= lo.y and p.x <= hi.x and p.y <= hi.y:
				var i: int = (p.y - lo.y) * w + p.x - lo.x
				if grid[i] == 0:
					grid[i] = 1
	grid[(from.y - lo.y) * w + from.x - lo.x] = 0
	grid[(to.y - lo.y) * w + to.x - lo.x] = 0
	k = 0
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			if grid[k] != 0:
				blockers.append(Vector2i(x, y))
			k += 1
	return walls


## _blocker() for p, read from cover()'s grid when p is inside its box.
static func _box_blocker(p: Vector2i, from: Vector2i, to: Vector2i, map: DungeonGenerator, occupied: Variant,
		grid: PackedByteArray, lo: Vector2i, hi: Vector2i, w: int) -> int:
	if p.x < lo.x or p.y < lo.y or p.x > hi.x or p.y > hi.y:
		return _blocker(p, from, to, map, occupied)
	return grid[(p.y - lo.y) * w + p.x - lo.x]


## The worst blocker a line from a to b (grid points) passes through: 0, 1 (a creature) or 2
## (a wall). Exact: walks the columns the line crosses and the rows it covers in each.
static func _segment_blocked(a: Vector2, b: Vector2, from: Vector2i, to: Vector2i, map: DungeonGenerator, occupied: Variant) -> int:
	var worst := 0
	if a.x == b.x or a.y == b.y:
		# along a grid line: blocked where both squares beside it block (the lesser of the two)
		var vertical := a.x == b.x
		var lo := int(minf(a.y, b.y)) if vertical else int(minf(a.x, b.x))
		var hi := int(maxf(a.y, b.y)) if vertical else int(maxf(a.x, b.x))
		var line := int(a.x) if vertical else int(a.y)
		for k in range(lo, hi):
			var s1 := Vector2i(line - 1, k) if vertical else Vector2i(k, line - 1)
			var s2 := Vector2i(line, k) if vertical else Vector2i(k, line)
			worst = maxi(worst, mini(_blocker(s1, from, to, map, occupied), _blocker(s2, from, to, map, occupied)))
			if worst == 2:
				return 2
		return worst
	var x0 := minf(a.x, b.x)
	var x1 := maxf(a.x, b.x)
	var slope := (b.y - a.y) / (b.x - a.x)
	for cx in range(floori(x0), ceili(x1)):
		var sx0 := maxf(x0, float(cx))
		var sx1 := minf(x1, float(cx + 1))
		if sx1 - sx0 <= 1e-9:
			continue
		var ya := a.y + (sx0 - a.x) * slope
		var yb := a.y + (sx1 - a.x) * slope
		var ylo := minf(ya, yb)
		var yhi := maxf(ya, yb)
		for cy in range(floori(ylo + 1e-9), ceili(yhi - 1e-9)):
			# the open segment meets the open square: the rows strictly inside (ylo, yhi)
			if float(cy) + 1.0 <= ylo + 1e-9 or float(cy) >= yhi - 1e-9:
				continue
			worst = maxi(worst, _blocker(Vector2i(cx, cy), from, to, map, occupied))
			if worst == 2:
				return 2
	return worst


## _segment_blocked() reading the squares of cover()'s box from `grid` (lo..hi, w wide: the
## values _blocker() gives, 255 for one not worked out yet); a square outside the box (beside a
## grid line on its edge) asks _blocker() itself.
static func _segment_in_box(a: Vector2, b: Vector2, from: Vector2i, to: Vector2i, map: DungeonGenerator, occupied: Variant,
		grid: PackedByteArray, lo: Vector2i, hi: Vector2i, w: int, blockers: Array[Vector2i]) -> int:
	# _segment_blocked()'s walk, visiting only the squares that block (any other square adds 0):
	# a blocker counts exactly when the walk would reach it
	var worst := 0
	if a.x == b.x or a.y == b.y:
		# along a grid line: where both squares beside it block; the side inside the box (one
		# always is) holds the blockers to try, the other side is asked square by square
		var vertical := a.x == b.x
		var k0 := int(minf(a.y, b.y)) if vertical else int(minf(a.x, b.x))
		var k1 := int(maxf(a.y, b.y)) if vertical else int(maxf(a.x, b.x))
		var line := int(a.x) if vertical else int(a.y)
		var inside := line if line - 1 < (lo.x if vertical else lo.y) else line - 1
		var other := line - 1 if inside == line else line
		for q in blockers:
			var across := q.x if vertical else q.y
			var along := q.y if vertical else q.x
			if across != inside or along < k0 or along >= k1:
				continue
			var mine := int(grid[(q.y - lo.y) * w + q.x - lo.x])
			if mine <= worst:
				continue
			var o := Vector2i(other, along) if vertical else Vector2i(along, other)
			worst = maxi(worst, mini(mine, _box_blocker(o, from, to, map, occupied, grid, lo, hi, w)))
			if worst == 2:
				return 2
		return worst
	var x0 := minf(a.x, b.x)
	var x1 := maxf(a.x, b.x)
	var slope := (b.y - a.y) / (b.x - a.x)
	var cx_lo := floori(x0)
	var cx_hi := ceili(x1)
	for q in blockers:
		var cx := q.x
		if cx < cx_lo or cx >= cx_hi:
			continue
		var v := int(grid[(q.y - lo.y) * w + cx - lo.x])
		if v <= worst:
			continue
		var sx0 := maxf(x0, float(cx))
		var sx1 := minf(x1, float(cx + 1))
		if sx1 - sx0 <= 1e-9:
			continue
		var ya := a.y + (sx0 - a.x) * slope
		var yb := a.y + (sx1 - a.x) * slope
		var ylo := minf(ya, yb)
		var yhi := maxf(ya, yb)
		var cy := q.y
		if cy < floori(ylo + 1e-9) or cy >= ceili(yhi - 1e-9):
			continue
		if float(cy) + 1.0 <= ylo + 1e-9 or float(cy) >= yhi - 1e-9:
			continue
		worst = v
		if worst == 2:
			return 2
	return worst
