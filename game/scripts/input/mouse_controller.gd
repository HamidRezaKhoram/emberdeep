class_name MouseController
extends RefCounted
## Mouse play (docs/INPUT.md, "Mouse"): what a click on a map square would do, the path
## preview drawn while hovering, and click-to-move, which walks a path by sending one
## `move` intent per step on the game's clock. Like every input here it only ever sends
## intents (`send`); GameState decides what happens. View logic, no nodes: main.gd owns
## one and feeds it the hovered tile, clicks and frame times; tests drive it directly.
##
## What the preview may know: only tiles the party has explored (dungeon.revealed), of the
## kinds a hero can plainly walk on (floor, open doors, stairs; a closed door only as the
## goal: a plain or found secret door to open, a locked one to work, a found trap to make
## safe; a hidden secret door is wall to the map and so to the preview too),
## and only creatures the map shows (`shows_creature`, the same test the map draws by).
## So a path never runs through unexplored dark, never finds a hidden way, and never
## bends around a creature the party can't see. A walk stops before stepping onto any
## creature it didn't plan for, so a hidden one is not attacked by accident either.
##
## A walk stops when anything that matters changes: a door opens (the map changed), a
## creature wakes, a fight starts or the turn passes, the hero is hurt, a step does not
## land (refused by the host, or no answer within STEP_TIMEOUT), or the player presses
## a key, right-clicks or presses Esc.

## How many squares the flood from the hero may cover: bounds the cost of a preview
## however big the map grows (scripts/bench.sh `path_preview_*`). A widest-zoom screen
## holds about 1700 squares, so anything on screen that can be reached is found.
const PATH_BUDGET := 2400
## Seconds a sent step may take to land before the walk gives up (a client waits for the host).
const STEP_TIMEOUT := 2.0
## Tiles a path may cross. Anything else (walls, rubble, the unknown, closed doors, a hidden
## secret door, which the map shows as wall) is closed to the preview until the rules make
## it one of these.
const PATH_TILES := [DungeonGenerator.Tile.FLOOR, DungeonGenerator.Tile.DOOR_OPEN, DungeonGenerator.Tile.STAIRS_DOWN]
## Closed doors a path may end at, and what a click there does (the last step walks into
## it, as the move key would): open it ("door": a plain door, or a secret door someone
## found), work its lock ("lock": pick with Thieves' Tools or force it), or make a found
## trap safe ("trap"; a failed try may spring it).
const DOOR_GOALS := {DungeonGenerator.Tile.DOOR_UNEXPLORED: "door", DungeonGenerator.Tile.DOOR_SECRET: "door",
	DungeonGenerator.Tile.DOOR_LOCKED: "lock", DungeonGenerator.Tile.DOOR_TRAPPED: "trap"}
const NO_TILE := Vector2i(-99999, -99999)

## (intent: Dictionary) -> void. Net.send_intent in the game.
var send: Callable
## (p: Vector2i, awake: bool) -> bool: the map draws a creature on p (BoardView.shows_creature).
var shows_creature: Callable
## Seconds between steps of a walk (the held-move repeat interval, settings [controls]).
var interval := 0.11
## true on the host and in local games: an intent lands at once, so a refused step is
## seen at once instead of after STEP_TIMEOUT.
var local := true
## Settings > Controls > "Click to move": off, a click on the floor does nothing (clicks
## on creatures and heroes still act) and no path is drawn.
var click_to_move := true

var hover := NO_TILE
## The current walk, or {}: {actor, steps: Array[Vector2i] (tiles), next, awaiting (tile
## or NO_TILE), waited, cooldown, watch}. Read-only for others.
var walk: Dictionary = {}
## Why the last walk ended ("arrived", "door", "woke", "combat", "turn", "hurt", "failed",
## "blocked", "cancel", "key", ...). For tests and the debug overlay.
var last_stop := ""

var _cache_key: Array = []
var _cache: Dictionary = {}
## The flood from the hero (a "Dijkstra map"): every known square it can walk to, nearest
## first, and the square each is reached from. Made once per hero position and state
## change, so each new hovered square only follows it back: O(path length), not a search.
var _rev := 0
var _flood_key: Array = []
var _came_from: Dictionary = {}   # Vector2i -> the previous square (the start -> itself)
var _dist: Dictionary = {}        # Vector2i -> steps from the start


func _init(sender: Callable = Callable(), shows: Callable = Callable()) -> void:
	send = sender
	shows_creature = shows


## Forget the cached plan: the state changed (GameState.changed).
func invalidate() -> void:
	_cache_key = []
	_rev += 1


# --- what a click would do --------------------------------------------------------------

## What a left click on `goal` would do for hero `actor_id`:
##   {kind, actor, goal, path: Array[Vector2i] (tiles to walk, without the start),
##    reach: how many of them can be walked now (combat: moves left, 0 when it isn't
##    the hero's turn), target: creature or hero id, provokes: tile index where the walk
##    leaves a visible foe's reach (an opportunity attack), or -1}
## kind: "none" (nothing to do), "move", "door" (walk there and open it), "lock" (walk there
## and pick or force the lock), "trap" (walk there and make the found trap safe), "stairs"
## (walk onto the stairs down; the search key there takes the party down), "attack" (a foe
## next to the hero), "aim" (a foe in reach of the hero's ranged option), "approach"
## (walk next to a foe or a dying ally), "help" (a dying ally next to the hero), "self"
## (the hero itself: its sheet), "blocked" (no known way there), "busy" (not this hero's
## turn, or it can't act).
func plan(actor_id: String, goal: Vector2i) -> Dictionary:
	var hero: Dictionary = GameState.players.get(actor_id, {})
	var d: DungeonGenerator = GameState.dungeon
	if hero.is_empty() or d == null:
		return _result("none", actor_id, goal)
	var key := [actor_id, hero["pos"], goal, click_to_move]
	if key == _cache_key:
		return _cache
	_cache_key = key
	_cache = _plan(hero, goal)
	return _cache


func _plan(hero: Dictionary, goal: Vector2i) -> Dictionary:
	var d: DungeonGenerator = GameState.dungeon
	var id := str(hero["id"])
	var start: Vector2i = hero["pos"]
	if goal == start:
		return _result("self", id, goal, [], 0, id)
	if not d.revealed.has(goal) or GameState.game_over:
		return _result("none", id, goal)
	var combat := GameState.mode == "combat"
	var can_act := int(hero["hp"]) > 0 and not GameState.game_over and (not combat or GameState.current_actor() == id)
	var moves := int(hero["moves_left"]) if combat else 1 << 30
	var mid := visible_monster_at(goal)
	if mid != "":
		var m: Dictionary = GameState.monsters[mid]
		if not can_act:
			return _result("busy", id, goal, [], 0, mid)
		if _manhattan(start, goal) == 1:
			return _result("attack", id, goal, [], 0, mid)
		if mid in GameState.ranged_targets(hero):
			return _result("aim", id, goal, [], 0, mid)
		return _approach(hero, goal, mid, moves)
	var ally := _hero_at(goal)
	if ally != "":
		if GameState.is_dying(GameState.players[ally]):
			if not can_act:
				return _result("busy", id, goal, [], 0, ally)
			if _manhattan(start, goal) == 1:
				return _result("help", id, goal, [], 0, ally)
			return _approach(hero, goal, ally, moves)
		return _result("none", id, goal, [], 0, ally)
	if not click_to_move:
		return _result("none", id, goal)
	var tile := d.get_tile(goal)
	var door_kind: String = DOOR_GOALS.get(tile, "")
	if door_kind == "" and not tile in PATH_TILES:
		return _result("none", id, goal)
	var path := find_path(start, goal, id)
	if path.is_empty():
		return _result("blocked", id, goal)
	var kind := door_kind if door_kind != "" else ("stairs" if tile == DungeonGenerator.Tile.STAIRS_DOWN else "move")
	var r := _result(kind, id, goal, path, mini(path.size(), moves) if can_act else 0)
	if not can_act:
		r["kind"] = "busy"
	r["provokes"] = provoking_step(hero, path)
	return r


## Walk to the square next to a foe or a dying ally (the path's last tile, its own, is dropped).
func _approach(hero: Dictionary, goal: Vector2i, target: String, moves: int) -> Dictionary:
	var id := str(hero["id"])
	if not click_to_move:
		return _result("none", id, goal, [], 0, target)
	var path := find_path(hero["pos"], goal, id, true)
	if path.size() < 2:
		return _result("blocked", id, goal, [], 0, target)
	path.pop_back()
	var r := _result("approach", id, goal, path, mini(path.size(), moves), target)
	r["provokes"] = provoking_step(hero, path)
	return r


func _result(kind: String, actor: String, goal: Vector2i, path: Array[Vector2i] = [], reach: int = 0, target: String = "") -> Dictionary:
	return {"kind": kind, "actor": actor, "goal": goal, "path": path, "reach": reach, "target": target, "provokes": -1}


## Shortest known path from `start` to `goal` (not including start), or []. Only explored
## PATH_TILES; the goal itself may also be a closed door (DOOR_GOALS), or (goal_occupied) the tile of
## the creature or hero being walked to. Read from the flood (_flood()).
func find_path(start: Vector2i, goal: Vector2i, actor_id: String, goal_occupied: bool = false) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if GameState.dungeon == null or start == goal:
		return path
	_flood(start, actor_id)
	var last := goal
	if not _came_from.has(goal):
		# a closed door, or the square of the creature or hero walked to: entered from
		# its nearest flooded neighbour (ties: the first in DIRS order, so it's stable)
		if not goal_occupied and not DOOR_GOALS.has(GameState.dungeon.get_tile(goal)):
			return path
		var best := NO_TILE
		for dir in DungeonGenerator.DIRS:
			var n: Vector2i = goal + dir
			if _dist.has(n) and (best == NO_TILE or int(_dist[n]) < int(_dist[best])):
				best = n
		if best == NO_TILE:
			return path
		path.append(goal)
		last = best
	while last != start:
		path.append(last)
		last = _came_from[last]
	path.reverse()
	return path


## Floods from `start` over the squares a path may cross (explored PATH_TILES with no
## creature the map shows and no other hero), breadth first in DIRS order, up to
## PATH_BUDGET squares. Cached until the hero moves or the state changes (invalidate()).
func _flood(start: Vector2i, actor_id: String) -> void:
	var key := [start, actor_id, _rev]
	if key == _flood_key:
		return
	_flood_key = key
	var t0 := Time.get_ticks_usec()   # counted as pathfinding (PerfCounters' path_ms; view only)
	_came_from = {start: start}
	_dist = {start: 0}
	var d: DungeonGenerator = GameState.dungeon
	var blocked := {}
	for mid in GameState.monsters:
		var mp: Vector2i = GameState.monsters[mid]["pos"]
		if visible_monster_at(mp) != "":
			blocked[mp] = true
	for hid in GameState.player_order:
		var h: Dictionary = GameState.players[hid]
		if hid != actor_id and not h.get("dead", false):
			blocked[h["pos"]] = true
	var tiles: Dictionary = d.tiles
	var revealed: Dictionary = d.revealed
	var floor_tile := int(DungeonGenerator.Tile.FLOOR)
	var open_door := int(DungeonGenerator.Tile.DOOR_OPEN)
	var stairs := int(DungeonGenerator.Tile.STAIRS_DOWN)
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size() and queue.size() < PATH_BUDGET:
		var p: Vector2i = queue[head]
		head += 1
		var next := int(_dist[p]) + 1
		for dir in DungeonGenerator.DIRS:
			var q: Vector2i = p + dir
			if _came_from.has(q) or blocked.has(q) or not revealed.has(q):
				continue
			var tile := int(tiles.get(q, 0))
			if tile != floor_tile and tile != open_door and tile != stairs:   # PATH_TILES, spelled out: this loop is hot
				continue
			_came_from[q] = p
			_dist[q] = next
			queue.append(q)
	Pathfinder.spent_usec += Time.get_ticks_usec() - t0


## The first index of `path` whose step leaves a visible awake foe's reach (the foe then
## gets an opportunity attack, as GameState._opportunity_attacks_on_hero has it), or -1.
## Only in a fight, and not after Disengage.
func provoking_step(hero: Dictionary, path: Array[Vector2i]) -> int:
	if GameState.mode != "combat" or hero.get("disengaged", false):
		return -1
	var from: Vector2i = hero["pos"]
	for i in path.size():
		for dir in DungeonGenerator.DIRS:
			var mid := visible_monster_at(from + dir)
			if mid != "" and GameState.monsters[mid].get("awake", true) and _manhattan(from + dir, path[i]) > 1:
				return i
		from = path[i]
	return -1


## A creature on p that the map shows, or "".
func visible_monster_at(p: Vector2i) -> String:
	var mid := GameState.monster_at(p)
	if mid == "":
		return ""
	if shows_creature.is_valid() and not shows_creature.call(p, GameState.monsters[mid].get("awake", true)):
		return ""
	return mid


## A hero (alive, or down but not dead) standing on p other than `except`, or "".
func _hero_at(p: Vector2i, except: String = "") -> String:
	for hid in GameState.player_order:
		var h: Dictionary = GameState.players[hid]
		if hid != except and h["pos"] == p and not h.get("dead", false):
			return hid
	return ""


static func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


# --- clicks -------------------------------------------------------------------------------

## A left click on `tile` for hero `actor_id`. Sends what it can at once (an attack, help
## for a dying ally) or starts a walk, and returns the plan (main.gd opens the targeting
## mode for "aim" and the sheet for "self").
func click(actor_id: String, tile: Vector2i) -> Dictionary:
	stop("click")
	var p := plan(actor_id, tile)
	match str(p["kind"]):
		"attack", "help":
			var hero: Dictionary = GameState.players[actor_id]
			send.call({"type": "move", "dir": tile - Vector2i(hero["pos"]), "actor": actor_id})
		"move", "door", "lock", "trap", "stairs", "approach":
			var steps: Array[Vector2i] = []
			steps.assign((p["path"] as Array).slice(0, int(p["reach"])))
			if not steps.is_empty():
				_start_walk(actor_id, steps)
	return p


## Right click, Esc or a key: stop walking.
func stop(why: String = "cancel") -> void:
	if not walk.is_empty():
		last_stop = why
	walk = {}


func walking() -> bool:
	return not walk.is_empty()


func _start_walk(actor_id: String, steps: Array[Vector2i]) -> void:
	walk = {"actor": actor_id, "steps": steps, "next": 0, "awaiting": NO_TILE, "waited": 0.0, "cooldown": 0.0, "watch": _watch(actor_id)}
	last_stop = ""
	tick(0.0)   # the first step goes on the click itself, like a key press


## What a walk keeps an eye on: if any of it changes, the walk stops.
func _watch(actor_id: String) -> Dictionary:
	var awake := 0
	for mid in GameState.monsters:
		if GameState.monsters[mid].get("awake", true):
			awake += 1
	var h: Dictionary = GameState.players.get(actor_id, {})
	return {"mode": GameState.mode, "map": GameState.map_version, "awake": awake, "hp": int(h.get("hp", 0)),
		"turn": GameState.current_actor(), "round": GameState.round_num, "over": GameState.game_over}


## Why the walk must stop now, or "".
func _interrupted() -> String:
	var id := str(walk["actor"])
	if not GameState.players.has(id):
		return "gone"
	var was: Dictionary = walk["watch"]
	var now := _watch(id)
	if now["over"]:
		return "over"
	if now["map"] != was["map"]:
		return "door"
	if now["mode"] != was["mode"]:
		return "combat"
	if now["awake"] > was["awake"]:
		return "woke"
	if now["hp"] < was["hp"]:
		return "hurt"
	if now["turn"] != was["turn"] or now["round"] != was["round"]:
		return "turn"
	return ""


## Called every frame (main.gd _process) with the frame time: sends the walk's next step
## once the last one has landed and `interval` has passed.
func tick(delta: float) -> void:
	if walk.is_empty():
		return
	var why := _interrupted()
	if why != "":
		stop(why)
		return
	var hero: Dictionary = GameState.players[walk["actor"]]
	var awaiting: Vector2i = walk["awaiting"]
	if awaiting != NO_TILE:
		if hero["pos"] == awaiting:
			walk["awaiting"] = NO_TILE
			walk["next"] = int(walk["next"]) + 1
			walk["cooldown"] = interval
		else:
			walk["waited"] = float(walk["waited"]) + delta
			if float(walk["waited"]) > STEP_TIMEOUT:
				stop("failed")
			return
	var steps: Array = walk["steps"]
	if int(walk["next"]) >= steps.size():
		stop("arrived")
		return
	walk["cooldown"] = float(walk["cooldown"]) - delta
	if float(walk["cooldown"]) > 0.0:
		return
	var to: Vector2i = steps[int(walk["next"])]
	var dir: Vector2i = to - Vector2i(hero["pos"])
	if absi(dir.x) + absi(dir.y) != 1:
		stop("off path")
		return
	if GameState.monster_at(to) != "" or _hero_at(to, str(hero["id"])) != "":
		stop("blocked")   # something stands there now (one the party couldn't see, too)
		return
	walk["awaiting"] = to
	walk["waited"] = 0.0
	var actor := str(walk["actor"])
	send.call({"type": "move", "dir": dir, "actor": actor})
	if walk.is_empty() or not local:
		return
	# the host applied it at once: anything the step changed shows now
	var landed: bool = GameState.players.has(actor) and GameState.players[actor]["pos"] == to
	if not landed:
		stop(_interrupted() if _interrupted() != "" else "failed")
		return
	walk["awaiting"] = NO_TILE
	walk["next"] = int(walk["next"]) + 1
	walk["cooldown"] = interval
	if int(walk["next"]) >= steps.size():
		stop("arrived")
	else:
		why = _interrupted()
		if why != "":
			stop(why)


# --- words --------------------------------------------------------------------------------

## The tooltip for hovering `tile`: what stands there in the world's words (a creature's
## state in words, never its numbers), and what a click would do. "" for nothing to say.
func describe(actor_id: String, tile: Vector2i) -> String:
	var lines: PackedStringArray = []
	var p := plan(actor_id, tile)
	var mid := visible_monster_at(tile)
	if mid != "":
		var m: Dictionary = GameState.monsters[mid]
		var state := "asleep" if not m.get("awake", true) else "awake"
		lines.append("%s  ·  %s, %s" % [_cap(str(m["name"])), Rules.health_word(int(m["hp"]), int(m["max_hp"])), state])
		lines.append_array(StatusIcons.lines(m))   # its conditions, a one-line rule each (0.8.0)
		var me: Dictionary = GameState.players.get(actor_id, {})
		if GameState.mode == "combat" and m.get("awake", true) and not me.is_empty() and int(me["hp"]) > 0:
			# the threat, before it lands (DESIGN_NOTES B3): its chance to hit the hero
			var f := Odds.foe_hits(m, me)
			lines.append("Its %s: %s to hit %s  ·  %s (%d-%d)" % [f["with"], Rules.percent(float(f["chance"])), me["name"], f["damage"], int(f["min"]), int(f["max"])])
	var hid := _hero_at(tile)
	if hid != "":
		var h: Dictionary = GameState.players[hid]
		var cond := GameState.hero_condition(h)
		lines.append("%s, %s  ·  HP %d/%d%s" % [h["name"], Character.title(h), int(h["hp"]), int(h["max_hp"]), "" if cond == "ok" else "  ·  " + cond])
		lines.append_array(StatusIcons.lines(h))
	if mid == "" and hid == "" and GameState.dungeon != null and GameState.dungeon.revealed.has(tile):
		for it in GameState.items:
			if it["pos"] == tile:
				lines.append(_cap(GameState.item_display_name(str(it["name"]))))
		var what := tile_words(actor_id, tile)
		if what != "":
			lines.append(what)
	var act := action_text(p)
	if act != "":
		lines.append(act)
	if mid != "" or hid != "":
		lines.append("Right-click: look closer")
	return "\n".join(lines)


## The click line of a plan: "Click: attack", "Click: walk here (3 of 6 moves)", ...
func action_text(p: Dictionary) -> String:
	var hero: Dictionary = GameState.players.get(str(p.get("actor", "")), {})
	if hero.is_empty():
		return ""
	var n := (p["path"] as Array).size()
	var reach := int(p["reach"])
	var combat := GameState.mode == "combat"
	var moves := ""
	if combat and n > 0:
		moves = " (%d of %d move%s)" % [n, int(hero["moves_left"]), "" if int(hero["moves_left"]) == 1 else "s"] if reach >= n else " (too far: %d move%s left)" % [int(hero["moves_left"]), "" if int(hero["moves_left"]) == 1 else "s"]
	elif n > 0:
		moves = " (%d step%s)" % [n, "" if n == 1 else "s"]
	var warn := ""
	if int(p.get("provokes", -1)) >= 0 and int(p["provokes"]) < maxi(reach, 1):
		warn = "\nLeaving a foe's reach gives it a free swing (%s: Disengage)" % Hints.keys_for("disengage").get_slice(" ", 0)
	match str(p["kind"]):
		"attack":
			var o := Odds.melee(hero, str(p.get("target", "")))
			var odds := ("\n" + Odds.line(o)) if o.get("ok", false) else ""
			return "Click: attack with the %s (%+d vs AC %d)" % [hero["weapon"], int(hero["attack_bonus"]), int(o.get("ac", 0))] + ("" if GameState.can_attack(hero) or not combat else ", but the attack is used this turn") + odds
		"aim":
			var opt := Character.ranged_option(hero)
			var o := Odds.ranged(hero, str(p.get("target", "")))
			return "Click: aim the %s, click again to let fly" % opt.get("name", "shot") + (("\n" + Odds.line(o)) if o.get("ok", false) else "")
		"help":
			return "Click: steady them (a Medicine check)  ·  %s gives them a potion" % Hints.keys_for("use_item").get_slice(" ", 0)
		"approach":
			var then := ""
			if GameState.monsters.has(str(p.get("target", ""))):
				var o := Odds.melee(hero, str(p["target"]))   # the blow once there (as things stand now)
				then = "\nThen the %s: %s" % [hero["weapon"], Odds.line(o).replace("\n", "  ·  ")]
			return "Click: walk next to it%s%s%s" % [moves, then, warn]
		"move":
			return ("Click: walk here%s%s" % [moves, warn]) if reach > 0 else "Out of moves this turn  ·  %s ends it" % Hints.keys_for("end_turn").get_slice(" ", 0)
		"door":
			return "Click: walk there and open it%s%s" % [moves, warn]
		"lock":
			var opt := GameState.lock_option(hero)
			return "Click: walk there and %s%s%s" % ["pick the lock" if opt["method"] == "pick" else "force it (loud)", " (your action)" if combat else "", moves + warn]
		"trap":
			return "Click: walk there and make the trap safe%s%s%s" % [" (your action)" if combat else "", moves, warn]
		"stairs":
			return ("Click: walk to the stairs%s%s" % [moves, warn]) if reach > 0 else "Out of moves this turn  ·  %s ends it" % Hints.keys_for("end_turn").get_slice(" ", 0)
		"self":
			return "Click: %s's sheet (%s)" % [hero["name"], Hints.keys_for("sheet").get_slice(" ", 0)]
		"blocked":
			return "No known way there"
		"busy":
			return "Not %s's turn" % hero["name"] if combat and int(hero["hp"]) > 0 else ""
	return ""


## What a door or the stairs is, in words, for the tooltip (only what the party knows: the
## map shows a hidden secret door as wall, and peers' maps hold no unfound trap). "" for
## any other square.
func tile_words(actor_id: String, tile: Vector2i) -> String:
	var d: DungeonGenerator = GameState.dungeon
	var hero: Dictionary = GameState.players.get(actor_id, {})
	match d.get_tile(tile):
		DungeonGenerator.Tile.DOOR_UNEXPLORED:
			return "A closed door"
		DungeonGenerator.Tile.DOOR_SECRET:
			return "A hidden door someone found"
		DungeonGenerator.Tile.DOOR_LOCKED:
			if hero.is_empty():
				return "A locked door"
			var opt := GameState.lock_option(hero)
			if opt["method"] == "pick":
				return "A locked door  ·  %s can pick it with %s (DC %d)" % [hero["name"], GameData.thieves_tools.name, int(opt["dc"])]
			return "A locked door  ·  %s can force it (Strength, DC %d; the noise wakes what sleeps near)" % [hero["name"], int(opt["dc"])]
		DungeonGenerator.Tile.DOOR_TRAPPED:
			var rec: Dictionary = d.doors.get(tile, {})
			var t: GameData.TrapSpec = GameData.traps.get(str(rec.get("trap", "")))
			if t == null:
				return "A door with a trap someone found"
			var careful := "\nCareful: a failed try springs it" if t.disarm_fail_triggers and t.disarm_dc > 0 else ""
			return "A door with a trap someone found: %s%s" % [t.name, careful]
		DungeonGenerator.Tile.STAIRS_DOWN:
			return "Stairs down  ·  %s here takes the party down" % Hints.keys_for("search").get_slice(" ", 0)
	return ""


static func _cap(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1) if s != "" else s


# --- drawing --------------------------------------------------------------------------------

## Draws a plan on the map's effects layer (map_view.gd): a dot per step, warm for the
## steps that can be walked now and dim red beyond them, and a mark on the goal.
static func draw_preview(ci: CanvasItem, p: Dictionary, tile: int) -> void:
	if p.is_empty():
		return
	var half := Vector2(tile, tile) / 2
	var reach := int(p.get("reach", 0))
	var path: Array = p.get("path", [])
	var warm := Color(Palette.PATH_OK, 0.9)
	var far := Color(Palette.PATH_FAR, 0.8)
	var provokes := int(p.get("provokes", -1))
	for i in path.size():
		var c := warm if i < reach else far
		if provokes >= 0 and i >= provokes and i < reach:
			c = Color(1.0, 0.55, 0.25, 0.95)
		var at := Vector2(path[i]) * tile + half
		if i < reach:
			draw_dot(ci, at, 4.0 if i < path.size() - 1 else 6.0, c)
		else:   # past this turn's moves: small hollow dots (a cue besides colour, Palette.PAIRS)
			ci.draw_arc(at, 3.0 if i < path.size() - 1 else 5.0, 0, TAU, 12, Color(0.05, 0.03, 0.04, c.a * 0.7), 3.0, true)
			ci.draw_arc(at, 3.0 if i < path.size() - 1 else 5.0, 0, TAU, 12, c, 1.5, true)
	var goal: Vector2i = p.get("goal", Vector2i.ZERO)
	var rect := Rect2(Vector2(goal) * tile, Vector2(tile, tile)).grow(-2)
	match str(p.get("kind", "")):
		"move", "door", "lock", "stairs":
			ci.draw_rect(rect, warm if reach >= path.size() else far, false, 2.0)
		"trap":
			ci.draw_rect(rect, Color(1.0, 0.55, 0.25, 0.95) if reach >= path.size() else far, false, 2.0)
		"approach", "help":
			ci.draw_rect(rect, Color(0.6, 0.9, 0.6, 0.8) if str(p["kind"]) == "help" else (warm if reach >= path.size() else far), false, 2.0)
		"attack":
			ci.draw_rect(rect, Color(1.0, 0.35, 0.25, 0.95), false, 3.0)
		"aim":
			ci.draw_arc(Vector2(goal) * tile + half, tile * 0.55, 0, TAU, 24, Color(1.0, 0.8, 0.4, 0.9), 2.0, true)
		"blocked", "busy":
			ci.draw_line(rect.position, rect.end, far, 2.0)
			ci.draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y), far, 2.0)


static func draw_dot(ci: CanvasItem, at: Vector2, r: float, c: Color) -> void:
	ci.draw_circle(at, r + 1.5, Color(0.05, 0.03, 0.04, c.a * 0.7))
	ci.draw_circle(at, r, c)
