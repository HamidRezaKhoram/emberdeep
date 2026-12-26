class_name DungeonGenerator
extends RefCounted
## Grows the dungeon one room at a time, when a hero opens an unexplored door.
##
## Deterministic: the room behind a door depends only on (world_seed, door position),
## so the same seed plus the same doors opened gives the same map. That keeps saves
## tiny (seed + list of opened doors) and lets peers rebuild the map if needed.
## See docs/MAP_GENERATION.md for the design and the planned upgrades.
##
## Doors (generator v2): each new unexplored door rolls a kind from its own RNG, so the
## layout is the same as without kinds: plain, locked, trapped (a trap from
## data/srd/traps.json) or secret. A secret door's tile is WALL until it is found, so
## light, fog, line of sight and the map view treat it as wall. The door's record in
## `doors` holds the truth ({room, dir, lock, trap, trap_found, secret, found}); the tile
## shows what the party knows (door_tile()). Stairs down are one room's center tile.
## Levels: level n > 0 seeds every RNG with "L<n>|", so each level is its own map.
## Biomes (generator v3, 0.12.0 T1): each level is one biome (Biomes.of(world_id, level + 1,
## seed), pure), every room carries it as its `region`, and the biome weighs the room kinds
## (the same one draw of the layout RNG), the traps (the same one draw of the door's own RNG)
## and how a door's locked + trapped odds are shared out (its secret odds are the band's), so a
## v2 map rebuilds tile for tile once the saved door records are put back (SaveGame migrates).

enum Tile { VOID = 0, FLOOR = 1, WALL = 2, DOOR_UNEXPLORED = 3, DOOR_OPEN = 4, RUBBLE = 5,
	DOOR_LOCKED = 6, DOOR_TRAPPED = 7, DOOR_SECRET = 8, STAIRS_DOWN = 9 }
## Unexplored doors as the map shows them (a hidden secret door shows as WALL).
const CLOSED_DOORS := [Tile.DOOR_UNEXPLORED, Tile.DOOR_LOCKED, Tile.DOOR_TRAPPED, Tile.DOOR_SECRET]
const NO_STAIRS := Vector2i(-99999, -99999)

const DIRS := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

var world_seed: int
var tiles: Dictionary = {}      # Vector2i -> Tile
var revealed: Dictionary = {}   # Vector2i -> true (fog of war: what the party has seen)
var rooms: Array = []           # [{id, rect: Rect2i, depth, kind, center, entry}]
var doors: Dictionary = {}      # unexplored door Vector2i -> {room: id, dir: Vector2i, lock?, trap?, trap_found?, secret?, found?}
var opened_doors: Array = []    # Vector2i, in the order they were opened (for saves)
var level := 0                  # 0 = the first level; each level below is its own map
var stairs := NO_STAIRS         # the stairs down on this level, once a room has them
## 0.10.0 T1: the last level of a run with a goal (Run.generator()): no stairs down; the room
## that would get them by the same rule (dungeon.json goal: lair_min_depth, lair_chance,
## lair_guarantee_after_rooms; RNG lair:<room id>) becomes the lair (kind goal.lair_kind,
## `lair: true`). Set before create_start_room().
var lair_level := false
var lair_room := -1             # the lair's room id, once built
## 0.12.0 T1: the delve's world ("" for the classic dungeon): with the level and the seed it
## picks this level's biome. Set before create_start_room() (GameState sets it).
var world_id := ""
## false: the v2 rules (rooms and traps drawn evenly, the band's door odds), for tests that
## show a v3 map is a v2 map with other labels. Rooms still carry their region.
var biome_rules := true
## Saves from generator v1 (migrated, save format 9): the first `legacy_openings` door
## openings (and the start room) build v1 rooms, with plain doors and no stairs, so the
## old map rebuilds tile for tile. -1: none (every new game).
var legacy_openings := -1
var _secret_doors := 0          # how many entries of `doors` are secret (the frontier ignores them)
var _features := true           # the room being built rolls door kinds and stairs
var _room_of: Dictionary = {}   # floor Vector2i -> room id. Index for room_at(); rebuilt, never sent.
# View-only change tracking for the map view (never saved, sent or hashed):
var _changed: Dictionary = {}   # Vector2i -> true: tiles set or revealed since take_changes()
var _changed_all := true        # everything is new (fresh map, or loaded from a dict)


func _init(seed_value: int = 1, level_index: int = 0) -> void:
	world_seed = seed_value
	level = maxi(0, level_index)
	GameData.ensure_loaded()


## This level's biome (0.12.0 T1): a pure function of the world, the level and the seed.
func biome() -> String:
	return Biomes.of(world_id, level + 1, world_seed)


func rng_for(key: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d|%s" % [world_seed, key]) if level == 0 else hash("%d|L%d|%s" % [world_seed, level, key])
	return r


## The depth of this level's start room (rooms count depth from there).
func start_depth() -> int:
	return level * GameData.dungeon.depth_per_level


static func is_closed_door(t: int) -> bool:
	return t in CLOSED_DOORS


## What the map shows for a door record: a hidden secret door is wall; a found trap is
## shown over a lock; a found secret door has its own look.
static func door_tile(rec: Dictionary) -> int:
	if rec.get("secret", false) and not rec.get("found", false):
		return Tile.WALL
	if str(rec.get("trap", "")) != "" and rec.get("trap_found", false):
		return Tile.DOOR_TRAPPED
	if rec.get("lock", false):
		return Tile.DOOR_LOCKED
	if rec.get("secret", false):
		return Tile.DOOR_SECRET
	return Tile.DOOR_UNEXPLORED


## Changes an unexplored door's record (unlocked, trap found or gone, secret found) and
## repaints its tile. Only GameState calls this, from an input.
func set_door(p: Vector2i, changes: Dictionary) -> void:
	if not doors.has(p):
		return
	var rec: Dictionary = doors[p]
	var was_secret := bool(rec.get("secret", false))
	for k in changes:
		rec[k] = changes[k]
	_secret_doors += int(bool(rec.get("secret", false))) - int(was_secret)
	tiles[p] = door_tile(rec)
	_changed[p] = true


## An unexplored door the party can see and walk into (not a hidden secret).
func is_known_door(p: Vector2i) -> bool:
	return doors.has(p) and is_closed_door(get_tile(p))


func get_tile(p: Vector2i) -> int:
	return int(tiles.get(p, Tile.VOID))


## Heroes may step here (stepping on an unexplored door opens it, or tries its lock).
func is_walkable(p: Vector2i) -> bool:
	var t := get_tile(p)
	return t == Tile.FLOOR or t == Tile.DOOR_OPEN or t == Tile.STAIRS_DOWN or t in CLOSED_DOORS


## Monsters stay on explored ground.
func is_open_floor(p: Vector2i) -> bool:
	var t := get_tile(p)
	return t == Tile.FLOOR or t == Tile.DOOR_OPEN or t == Tile.STAIRS_DOWN


## Creatures and light pass through these.
func is_transparent(p: Vector2i) -> bool:
	var t := get_tile(p)
	return t == Tile.FLOOR or t == Tile.DOOR_OPEN or t == Tile.STAIRS_DOWN


## The room whose floor contains p, or -1 (corridors, walls, doors). O(1).
func room_at(p: Vector2i) -> int:
	return int(_room_of.get(p, -1))


## True when nothing opaque lies strictly between a and b. Symmetric: a sees b
## exactly when b sees a (a line is traced both ways and either clear line counts).
func has_line_of_sight(a: Vector2i, b: Vector2i) -> bool:
	return _ray_clear(a, b) or _ray_clear(b, a)


func _ray_clear(a: Vector2i, b: Vector2i) -> bool:
	# Bresenham's line; the end points themselves may be opaque (a creature in a doorway).
	var dx := absi(b.x - a.x)
	var dy := -absi(b.y - a.y)
	var sx := 1 if a.x < b.x else -1
	var sy := 1 if a.y < b.y else -1
	var err := dx + dy
	var p := a
	while true:
		if p != a and p != b and not is_transparent(p):
			return false
		if p == b:
			return true
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			p.x += sx
		if e2 <= dx:
			err += dx
			p.y += sy
	return true


func room_floor_tiles(room: Dictionary) -> Array:
	var out: Array = []
	var rect: Rect2i = room["rect"]
	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			out.append(Vector2i(x, y))
	return out


func unexplored_door_count() -> int:
	return doors.size()


func create_start_room() -> Dictionary:
	var rng := rng_for("start")
	var rules := GameData.dungeon
	_features = legacy_openings < 0
	var room := _carve_room(rules.start_rect, start_depth(), rules.start_kind if level == 0 else rules.landing_kind)
	for d in DIRS:
		_add_door_on_wall(room, d, rng)
	return room


## Opens the unexplored door at p and builds what lies behind it, whatever its kind
## (GameState decides who may open it: locks, traps and hidden doors are rules, not map).
## Returns the new room, or {} if there was no room to build (the door becomes rubble).
func open_door(p: Vector2i) -> Dictionary:
	if not doors.has(p):
		return {}
	_features = legacy_openings < 0 or opened_doors.size() >= legacy_openings
	var info: Dictionary = doors[p]
	var d: Vector2i = info["dir"]
	var parent: Dictionary = rooms[int(info["room"])]
	var rng := rng_for("door:%d,%d" % [p.x, p.y])
	var rules := GameData.dungeon
	for attempt in rules.max_attempts:
		var length := rng.randi_range(rules.corridor_length.x, rules.corridor_length.y)
		var along := rng.randi_range(rules.room_depth.x, rules.room_depth.y)
		var across := rng.randi_range(rules.room_width.x, rules.room_width.y)
		if attempt >= rules.shrink_after:
			length = rules.corridor_length.x
			along = rng.randi_range(rules.small_room.x, rules.small_room.y)
			across = rng.randi_range(rules.small_room.x, rules.small_room.y)
		var offset := rng.randi_range(0, across - 1)
		var plan := _plan(p, d, length, along, across, offset)
		if _fits(plan):
			opened_doors.append(p)
			return _build(p, d, plan, parent, rng, bool(info.get("secret", false)))
	tiles[p] = Tile.RUBBLE
	_changed[p] = true
	_erase_door(p)
	opened_doors.append(p)
	_ensure_frontier(rng)
	return {}


## For the map view: writes the tiles changed since the last call into `out` and
## returns false, or returns true when everything should be redrawn. Lets the view
## update only what a door opening touched, however big the map is.
func take_changes(out: Array[Vector2i]) -> bool:
	var all := _changed_all
	if not all:
		for p in _changed:
			out.append(p)
	_changed.clear()
	_changed_all = false
	return all


## SHA-256 of every tile, in a fixed order: two maps with the same hash are identical.
func map_hash() -> String:
	var keys: Array = tiles.keys()
	keys.sort()
	var buf := PackedInt32Array()
	buf.resize(keys.size() * 3)
	var i := 0
	for p in keys:
		buf[i] = p.x
		buf[i + 1] = p.y
		buf[i + 2] = int(tiles[p])
		i += 3
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(buf.to_byte_array())
	return ctx.finish().hex_encode()


## peers: the copy sent to other players leaves out what the party hasn't found (hidden
## secret doors, unfound traps), so a peer's game data holds no more than its screen.
func to_dict(peers: bool = false) -> Dictionary:
	var out := {"seed": world_seed, "tiles": tiles, "revealed": revealed, "rooms": rooms, "doors": doors}
	if level != 0 or stairs != NO_STAIRS:   # left out on a first level without stairs: older shapes stay as they were
		out["level"] = level
		out["stairs"] = stairs
	if peers:
		var shown := {}
		for p in doors:
			var rec: Dictionary = doors[p]
			if rec.get("secret", false) and not rec.get("found", false):
				continue
			if str(rec.get("trap", "")) != "" and not rec.get("trap_found", false):
				rec = rec.duplicate()
				rec.erase("trap")
			shown[p] = rec
		out["doors"] = shown
	return out


func from_dict(data: Dictionary) -> void:
	world_seed = int(data.get("seed", world_seed))
	tiles = data.get("tiles", {})
	revealed = data.get("revealed", {})
	rooms = data.get("rooms", [])
	doors = data.get("doors", {})
	level = int(data.get("level", 0))
	stairs = data.get("stairs", NO_STAIRS) if typeof(data.get("stairs")) == TYPE_VECTOR2I else NO_STAIRS
	_secret_doors = 0
	for p in doors:
		if doors[p].get("secret", false):
			_secret_doors += 1
	_changed.clear()
	_changed_all = true
	_room_of.clear()
	lair_room = -1
	for room in rooms:
		if room.get("lair", false):
			lair_room = int(room["id"])   # 0.10.0 T1: a peer's copy knows the lair from its room
		_index_room(room)


func _index_room(room: Dictionary) -> void:
	var rect: Rect2i = room["rect"]
	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			_room_of[Vector2i(x, y)] = int(room["id"])


# --- internals -------------------------------------------------------------

func _carve_room(rect: Rect2i, depth: int, kind: String) -> Dictionary:
	var room := {
		"id": rooms.size(), "rect": rect, "depth": depth, "kind": kind,
		"center": rect.position + rect.size / 2, "entry": Vector2i.ZERO, "region": biome(),
	}
	for x in range(rect.position.x - 1, rect.end.x + 1):
		for y in range(rect.position.y - 1, rect.end.y + 1):
			var p := Vector2i(x, y)
			if rect.has_point(p):
				tiles[p] = Tile.FLOOR
			elif get_tile(p) == Tile.VOID:
				tiles[p] = Tile.WALL
			revealed[p] = true
			_changed[p] = true
	rooms.append(room)
	_index_room(room)
	return room


func _add_door_on_wall(room: Dictionary, d: Vector2i, rng: RandomNumberGenerator, roll_kind: bool = true) -> bool:
	var rect: Rect2i = room["rect"]
	var p := Vector2i.ZERO
	if d == Vector2i.UP:
		p = Vector2i(rng.randi_range(rect.position.x, rect.end.x - 1), rect.position.y - 1)
	elif d == Vector2i.DOWN:
		p = Vector2i(rng.randi_range(rect.position.x, rect.end.x - 1), rect.end.y)
	elif d == Vector2i.LEFT:
		p = Vector2i(rect.position.x - 1, rng.randi_range(rect.position.y, rect.end.y - 1))
	else:
		p = Vector2i(rect.end.x, rng.randi_range(rect.position.y, rect.end.y - 1))
	if get_tile(p) != Tile.WALL or get_tile(p + d) != Tile.VOID or doors.has(p):
		return false
	var rec := {"room": room["id"], "dir": d}
	if _features and roll_kind:
		_roll_kind(p, rec, int(room["depth"]) - start_depth())
	doors[p] = rec
	if rec.get("secret", false):
		_secret_doors += 1
	tiles[p] = door_tile(rec)
	_changed[p] = true
	return true


## A new door's kind, from its own RNG (the layout's RNG is untouched). `depth` is the
## room's depth on this level plus the level's start depth, as GameData's bands expect.
func _roll_kind(p: Vector2i, rec: Dictionary, rel_depth: int) -> void:
	var depth := rel_depth + start_depth()
	if rel_depth <= 0 and level == 0:
		return   # the entrance hall's doors are always plain
	var band := GameData.dungeon.door_band(depth)
	if biome_rules:
		band = Biomes.door_odds(band, biome(), world_id)   # 0.12.0: the biome shares out locked and trapped
	var rng := rng_for("doorkind:%d,%d" % [p.x, p.y])
	var r := rng.randf()
	var locked := float(band["locked"])
	var trapped := float(band["trapped"])
	if r < locked:
		rec["lock"] = true
	elif r < locked + trapped:
		var options := GameData.traps_at(depth)
		if options.is_empty():
			return
		var tw: Array = Biomes.weights_of(biome(), "traps", world_id) if biome_rules else [{}, 1.0]
		var id: String = str(Biomes.pick(rng, options, tw[0], tw[1]))   # one draw, as the even pick was
		rec["trap"] = id
		if GameData.trap(id).on_lock:
			rec["lock"] = true
	elif r < locked + trapped + float(band["secret"]):
		rec["secret"] = true


func _erase_door(p: Vector2i) -> void:
	if doors.has(p) and doors[p].get("secret", false):
		_secret_doors -= 1
	doors.erase(p)


## Unexplored doors that are not secret: the ways on that need no search.
func plain_way_count() -> int:
	return doors.size() - _secret_doors


## Lays out a corridor of `length` tiles from the door, then a room whose entrance
## faces back down the corridor. `along` is the room's depth in direction d,
## `across` its width, `offset` shifts it sideways.
func _plan(p: Vector2i, d: Vector2i, length: int, along: int, across: int, offset: int) -> Dictionary:
	var perp := Vector2i(absi(d.y), absi(d.x))
	var corridor: Array = []
	for i in range(1, length + 1):
		corridor.append(p + d * i)
	var entry: Vector2i = p + d * (length + 1)
	var c1: Vector2i = entry + d + perp * (-offset)
	var c2: Vector2i = entry + d * along + perp * (across - 1 - offset)
	var lo := Vector2i(mini(c1.x, c2.x), mini(c1.y, c2.y))
	var hi := Vector2i(maxi(c1.x, c2.x), maxi(c1.y, c2.y))
	return {"corridor": corridor, "entry": entry, "rect": Rect2i(lo, hi - lo + Vector2i.ONE), "perp": perp}


func _fits(plan: Dictionary) -> bool:
	var rect: Rect2i = plan["rect"]
	var grown: Rect2i = rect.grow(1)
	for x in range(grown.position.x, grown.end.x):
		for y in range(grown.position.y, grown.end.y):
			if get_tile(Vector2i(x, y)) != Tile.VOID:
				return false
	var perp: Vector2i = plan["perp"]
	for c in plan["corridor"]:
		for q in [c, c + perp, c - perp]:
			if get_tile(q) != Tile.VOID:
				return false
	return true


func _build(p: Vector2i, d: Vector2i, plan: Dictionary, parent: Dictionary, rng: RandomNumberGenerator, secret: bool = false) -> Dictionary:
	var perp: Vector2i = plan["perp"]
	for c in plan["corridor"]:
		tiles[c] = Tile.FLOOR
		revealed[c] = true
		_changed[c] = true
		for side in [c + perp, c - perp]:
			if get_tile(side) == Tile.VOID:
				tiles[side] = Tile.WALL
			revealed[side] = true
			_changed[side] = true
	tiles[p] = Tile.DOOR_OPEN
	_changed[p] = true
	_erase_door(p)
	var depth: int = int(parent["depth"]) + 1
	var rules := GameData.dungeon
	var rw: Array = Biomes.weights_of(biome(), "rooms", world_id) if biome_rules else [{}, 1.0]
	var kind: String = str(Biomes.pick(rng, Array(rules.room_kinds), rw[0], rw[1]))   # 0.12.0: the biome's kinds, one draw as before
	var room := _carve_room(plan["rect"], depth, kind)
	var entry: Vector2i = plan["entry"]
	tiles[entry] = Tile.DOOR_OPEN
	_changed[entry] = true
	room["entry"] = entry
	if secret:
		room["secret"] = true   # found behind a secret door (GameState puts an item in it)
	if _features:
		_maybe_stairs(room)
	var exit_chance := rules.exit_chance if depth - start_depth() < rules.deep_after else rules.exit_chance_deep
	for nd in DIRS:
		if nd == -d:
			continue
		if rng.randf() < exit_chance:
			_add_door_on_wall(room, nd, rng)
	_ensure_frontier(rng)
	return room


## The level's one stair down, in a room deep enough on its level: by chance, and for
## certain once the level has enough rooms (own RNG: the layout is untouched).
func _maybe_stairs(room: Dictionary) -> void:
	var rules := GameData.dungeon
	if lair_level:
		_maybe_lair(room)
		return
	if stairs != NO_STAIRS or int(room["depth"]) - start_depth() < rules.stairs_min_depth:
		return
	if rooms.size() < rules.stairs_guarantee_after and rng_for("stairs:%d" % room["id"]).randf() >= rules.stairs_chance:
		return
	var c: Vector2i = room["center"]
	tiles[c] = Tile.STAIRS_DOWN
	_changed[c] = true
	room["stairs"] = c
	stairs = c


## The lair, on a run's last level, by the stairs' rule with the goal's numbers (own RNG).
func _maybe_lair(room: Dictionary) -> void:
	var rules := GameData.dungeon
	if lair_room >= 0 or int(room["depth"]) - start_depth() < rules.lair_min_depth:
		return
	if rooms.size() < rules.lair_guarantee_after and rng_for("lair:%d" % room["id"]).randf() >= rules.lair_chance:
		return
	room["kind"] = rules.lair_kind
	room["lair"] = true
	lair_room = int(room["id"])


## Never let the dungeon close itself off: if no unexplored door is left that needs no
## search (secret doors don't count), punch a plain one into the newest room that has
## space for it.
func _ensure_frontier(rng: RandomNumberGenerator) -> void:
	if plain_way_count() > 0:
		return
	for i in range(rooms.size() - 1, -1, -1):
		for d in DIRS:
			for _try in 4:
				if _add_door_on_wall(rooms[i], d, rng, false):
					return
