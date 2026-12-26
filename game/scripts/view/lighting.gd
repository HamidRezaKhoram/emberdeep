class_name Lighting
extends RefCounted
## What the party sees right now, as pure functions (no nodes), so it is tested headless.
## The map view shades every tile from these: tiles in a hero's sight are lit (warm near the
## hero, falling off toward the edge of sight), explored tiles out of sight are remembered
## (drawn dimmer and colder), and unexplored tiles stay dark. View only: the rules' own
## awareness check (GameState._update_awareness) decides who notices whom; this uses the
## same reach (same room, or within `sight` steps with line of sight) so what you see on
## screen is what your heroes can see.

enum Seen { UNKNOWN, REMEMBERED, VISIBLE }

## Overlay colors, drawn over tiles and tokens. Light is the cozy thing; the dark eats it
## (docs/DESIGN_NOTES.md): cold blue-black over what is out of sight; the warm lamplight
## comes from the torches (LightOverlay). All of them are near-black, so blending between
## neighbouring tiles only darkens: it never tints an edge.
const UNKNOWN_COLOR := Color(0.02, 0.016, 0.03, 1.0)
const REMEMBERED_COLOR := Color(0.03, 0.04, 0.08, 0.66)
const NEAR_COLOR := Color(0.03, 0.03, 0.05, 0.0)     # right around a hero: nothing over it
const DUSK_COLOR := Color(0.03, 0.03, 0.06, 0.38)    # in sight, at the edge of it
const TORCH_RADIUS := 2.0   # tiles of full warm light before the falloff starts


## Every tile seen from `eyes` (tile positions of heroes who can see): the whole room an
## eye stands in (with its walls and doors), and any tile within `sight` steps that has a
## clear line of sight. Only tiles near the eyes are looked at, so the cost does not grow
## with the dungeon. {Vector2i: true}
static func visible_from(d: DungeonGenerator, eyes: Array, sight: int) -> Dictionary:
	var out := {}
	if d == null:
		return out
	for e in eyes:
		var eye: Vector2i = e
		out[eye] = true
		var rid := d.room_at(eye)
		if rid >= 0:
			var rect: Rect2i = d.rooms[rid]["rect"]
			rect = rect.grow(1)
			for x in range(rect.position.x, rect.end.x):
				for y in range(rect.position.y, rect.end.y):
					out[Vector2i(x, y)] = true
		for dx in range(-sight, sight + 1):
			var reach := sight - absi(dx)
			for dy in range(-reach, reach + 1):
				var p := Vector2i(eye.x + dx, eye.y + dy)
				if out.has(p) or not d.revealed.has(p):
					continue
				if d.has_line_of_sight(eye, p):
					out[p] = true
	return out


## How one tile is seen, given the set from visible_from().
static func classify(d: DungeonGenerator, p: Vector2i, visible: Dictionary) -> int:
	if d == null or not d.revealed.has(p):
		return Seen.UNKNOWN
	return Seen.VISIBLE if visible.has(p) else Seen.REMEMBERED


## Distance in tiles from p to the nearest light (heroes' positions, may be fractional
## while they move). INF when there is none.
static func nearest_light(p: Vector2, lights: Array) -> float:
	var best := INF
	for l in lights:
		best = minf(best, p.distance_to(l))
	return best


## The overlay color for a tile seen as `seen`, `dist` tiles from the nearest light.
static func shade(seen: int, dist: float, sight: int) -> Color:
	match seen:
		Seen.UNKNOWN:
			return UNKNOWN_COLOR
		Seen.REMEMBERED:
			return REMEMBERED_COLOR
	var t := clampf((dist - TORCH_RADIUS) / maxf(1.0, float(sight) - TORCH_RADIUS), 0.0, 1.0)
	return NEAR_COLOR.lerp(DUSK_COLOR, t * t * (3.0 - 2.0 * t))   # smoothstep falloff


## The overlay for `area` (in tiles) as RGBA8 bytes, one pixel per tile, row by row.
## Drawn scaled up with linear filtering, so light falls off smoothly between tiles.
## `remembered_color`: the overlay on remembered tiles (0.12.0: the biome's, BiomeLook).
static func paint(d: DungeonGenerator, area: Rect2i, visible: Dictionary, lights: Array, sight: int, remembered_color: Color = REMEMBERED_COLOR) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(area.size.x * area.size.y * 4)
	var unknown := _rgba8(UNKNOWN_COLOR)
	var remembered := _rgba8(remembered_color)
	var i := 0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var p := Vector2i(x, y)
			var c := unknown
			if d != null and d.revealed.has(p):
				if visible.has(p):
					c = _rgba8(shade(Seen.VISIBLE, nearest_light(Vector2(p), lights), sight))
				else:
					c = remembered
			bytes[i] = c[0]
			bytes[i + 1] = c[1]
			bytes[i + 2] = c[2]
			bytes[i + 3] = c[3]
			i += 4
	return bytes


static func _rgba8(c: Color) -> PackedByteArray:
	return PackedByteArray([c.r8, c.g8, c.b8, c.a8])
