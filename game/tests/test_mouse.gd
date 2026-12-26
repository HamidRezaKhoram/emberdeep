class_name MouseTests
extends RefCounted
## Mouse play and the character sheet (docs/ROADMAP.md M2): the path preview knows only
## what the party knows and how far a hero may go this turn; click-to-move sends exactly
## its steps and stops when something changes; clicks on the HUD never reach the map; a
## client only ever moves its own hero; the sheet's numbers are the rules' numbers for
## every class, and its Use button sends the potion intent. Run from test_main.gd:
## await MouseTests.run(self).

const FAR := CombatTests.FAR
const UI_SIZES := [Vector2(1280, 720), Vector2(1706, 720), Vector2(1280, 1024), Vector2(1600, 900)]
const UI_SCALES := [0.75, 1.0, 1.5, 2.0]


static func run(t: Node) -> void:
	_test_preview_knows_only_the_known(t)
	_test_preview_moves_left(t)
	_test_walk_sends_its_steps(t)
	_test_walk_stops_on_change(t)
	_test_walk_as_a_client(t)
	_test_click_actions(t)
	_test_tooltip_words(t)
	_test_door_kinds(t)
	_test_hints_and_help(t)
	_test_sheet_numbers(t)
	await _test_sheet_layout(t)
	await _test_mouse_in_the_game(t)


## The combat tests' open hall, explored (every tile of it revealed), heroes at FAR + (2 + 2i, 12).
static func _hall(classes: Array) -> void:
	CombatTests._arena(classes)
	for p in GameState.dungeon.tiles:
		GameState.dungeon.revealed[p] = true


static func _hero(i: int) -> Dictionary:
	return GameState.players[GameState.player_order[i]]


## A controller whose intents go straight to the host (this machine), and are listed in `sent`.
static func _controller(sent: Array, shows: Callable = func(_p, _a): return true) -> MouseController:
	var mc := MouseController.new(func(intent: Dictionary):
		sent.append(intent.duplicate())
		GameState.handle_intent(1, intent), shows)
	mc.interval = 0.1
	return mc


static func _walk_out(mc: MouseController, max_ticks: int = 200) -> int:
	var n := 0
	while mc.walking() and n < max_ticks:
		mc.tick(0.05)
		n += 1
	return n


static func _test_preview_knows_only_the_known(t: Node) -> void:
	_hall(["fighter"])
	var d: DungeonGenerator = GameState.dungeon
	var id: String = GameState.player_order[0]
	var start: Vector2i = _hero(0)["pos"]   # FAR + (2, 12)
	var sent: Array = []
	var mc := _controller(sent)
	# forget the right half of the hall: unexplored dark
	for p in d.tiles.keys():
		if p.x >= FAR.x + 10:
			d.revealed.erase(p)
	var dark := FAR + Vector2i(14, 12)
	t.check(mc.plan(id, dark)["kind"] == "none" and (mc.plan(id, dark)["path"] as Array).is_empty(), "no path into unexplored dark")
	# an explored island in the dark: known, but no known way there
	d.revealed[FAR + Vector2i(14, 3)] = true
	mc.invalidate()
	t.check(mc.plan(id, FAR + Vector2i(14, 3))["kind"] == "blocked", "an explored square with no known way to it: no path (%s)" % mc.plan(id, FAR + Vector2i(14, 3))["kind"])
	var all_known := true
	for goal in [FAR + Vector2i(9, 1), FAR + Vector2i(0, 0), FAR + Vector2i(9, 14), FAR + Vector2i(5, 5)]:
		mc.invalidate()
		for p in mc.plan(id, goal)["path"]:
			if not d.revealed.has(p) or not d.get_tile(p) in MouseController.PATH_TILES:
				all_known = false
	t.check(all_known, "every path square is explored floor")
	# a wall with a closed door: the door is a goal, never a way through
	for y in 15:
		d.tiles[FAR + Vector2i(6, y)] = DungeonGenerator.Tile.WALL
	d.tiles[FAR + Vector2i(6, 12)] = DungeonGenerator.Tile.DOOR_UNEXPLORED
	mc.invalidate()
	var to_door := mc.plan(id, FAR + Vector2i(6, 12))
	t.check(to_door["kind"] == "door" and to_door["path"][-1] == FAR + Vector2i(6, 12), "a closed door: walk there and open it")
	mc.invalidate()
	t.check(mc.plan(id, FAR + Vector2i(8, 12))["kind"] == "blocked", "no path through a closed door to the room behind it")
	t.check(mc.plan(id, FAR + Vector2i(6, 5))["kind"] == "none", "a wall (or anything that looks like one) is never a goal")
	# a creature the party can't see: the path neither bends round it nor shows it
	for y in 15:
		d.tiles[FAR + Vector2i(6, y)] = DungeonGenerator.Tile.FLOOR
	mc.invalidate()
	var straight := mc.find_path(start, start + Vector2i(4, 0), id)
	var mid := CombatTests._creature("goblin", Vector2i(4, 12), true)
	var hidden := _controller(sent, func(_p, _a): return false)
	var seen := _controller(sent)
	t.check(hidden.find_path(start, start + Vector2i(4, 0), id) == straight, "a hidden creature changes no path")
	t.check(seen.find_path(start, start + Vector2i(4, 0), id) != straight and not (seen.find_path(start, start + Vector2i(4, 0), id) as Array).has(GameState.monsters[mid]["pos"]), "a seen one is walked round")
	t.check(hidden.describe(id, GameState.monsters[mid]["pos"]).find(GameState.monsters[mid]["name"]) < 0, "hovering a hidden creature names nothing")
	t.check(hidden.plan(id, GameState.monsters[mid]["pos"])["kind"] != "attack", "and offers no attack")
	# a walk never steps onto a creature it did not plan for
	var hsent: Array = []
	var walker := _controller(hsent, func(_p, _a): return false)
	CombatTests._fight(id)   # already fighting, so the steps themselves start nothing
	walker.click(id, start + Vector2i(4, 0))
	_walk_out(walker)
	t.check(walker.last_stop == "blocked" and GameState.monster_at(_hero(0)["pos"] + Vector2i.RIGHT) == mid and hsent.size() == 1,
		"a walk stops before a creature it couldn't see (stop: %s, %d steps)" % [walker.last_stop, hsent.size()])


static func _test_preview_moves_left(t: Node) -> void:
	_hall(["fighter", "rogue"])
	var a: String = GameState.player_order[0]
	var b: String = GameState.player_order[1]
	CombatTests._creature("goblin", Vector2i(35, 2), true)
	CombatTests._fight(a)
	var mc := _controller([])
	var hero := _hero(0)
	var goal: Vector2i = hero["pos"] + Vector2i(0, -9)
	var p := mc.plan(a, goal)
	t.check(p["kind"] == "move" and (p["path"] as Array).size() == 9 and int(p["reach"]) == int(hero["moves_left"]) and int(hero["moves_left"]) == 6,
		"in a fight the preview reaches as far as the moves left (%d of %d)" % [p["reach"], (p["path"] as Array).size()])
	t.check("too far" in mc.action_text(p), "and the tooltip says it is too far (%s)" % mc.action_text(p))
	var near := mc.plan(a, hero["pos"] + Vector2i(0, -3))
	t.check(int(near["reach"]) == 3 and "3 of 6 moves" in mc.action_text(near), "a near square: '3 of 6 moves' (%s)" % mc.action_text(near))
	hero["moves_left"] = 2
	mc.invalidate()
	t.check(int(mc.plan(a, goal)["reach"]) == 2, "fewer moves left, shorter reach")
	CombatTests._fight(b)
	mc.invalidate()
	var busy := mc.plan(a, goal)
	t.check(busy["kind"] == "busy" and int(busy["reach"]) == 0, "on another hero's turn nothing can be walked (%s)" % busy["kind"])
	GameState.mode = "explore"
	mc.invalidate()
	t.check(int(mc.plan(a, goal)["reach"]) == 9, "exploring: the whole way")
	# leaving a foe's reach is marked (an opportunity attack)
	_hall(["fighter"])
	var f: String = GameState.player_order[0]
	var fpos: Vector2i = _hero(0)["pos"]
	CombatTests._creature("goblin", fpos - FAR + Vector2i.RIGHT, true)
	CombatTests._fight(f)
	var away := mc.plan(f, fpos + Vector2i(0, -3))
	t.check(int(away["provokes"]) == 0 and "free swing" in mc.action_text(away), "stepping away from a foe warns of its free swing")
	_hero(0)["disengaged"] = true
	mc.invalidate()
	t.check(int(mc.plan(f, fpos + Vector2i(0, -3))["provokes"]) == -1, "not after Disengage")


static func _test_walk_sends_its_steps(t: Node) -> void:
	_hall(["fighter"])
	var id: String = GameState.player_order[0]
	var sent: Array = []
	var mc := _controller(sent)
	var start: Vector2i = _hero(0)["pos"]
	var goal := start + Vector2i(5, -4)
	var path: Array = mc.plan(id, goal)["path"]
	mc.click(id, goal)
	t.check(sent.size() == 1, "the first step goes on the click itself")
	_walk_out(mc)
	var steps_ok: bool = sent.size() == path.size()
	for i in sent.size():
		steps_ok = steps_ok and sent[i]["type"] == "move" and sent[i]["actor"] == id and Vector2i(sent[i]["dir"]) == Vector2i(path[i]) - (start if i == 0 else Vector2i(path[i - 1]))
	t.check(steps_ok and _hero(0)["pos"] == goal and mc.last_stop == "arrived", "a click walks there: one move intent per step, exactly the path (%d sent, %d steps, %s)" % [sent.size(), path.size(), mc.last_stop])
	# paced on the game clock: no second step before the interval
	sent.clear()
	mc.click(id, start)
	mc.tick(0.05)
	t.check(sent.size() == 1, "the next step waits for the interval (%d)" % sent.size())
	mc.tick(0.06)
	t.check(sent.size() == 2, "then goes")
	mc.stop("cancel")
	t.check(not mc.walking() and mc.last_stop == "cancel", "right-click / Esc stops the walk")
	var before := sent.size()
	mc.tick(1.0)
	t.check(sent.size() == before, "and nothing more is sent")
	# in a fight: as far as the moves go, and no further
	_hall(["fighter"])
	id = GameState.player_order[0]
	CombatTests._creature("goblin", Vector2i(35, 2), true)
	CombatTests._fight(id)
	sent.clear()
	mc = _controller(sent)
	mc.click(id, _hero(0)["pos"] + Vector2i(0, -9))
	_walk_out(mc)
	t.check(sent.size() == 6 and int(_hero(0)["moves_left"]) == 0, "in a fight a far click walks the 6 moves left and stops (%d sent, stop %s)" % [sent.size(), mc.last_stop])


static func _test_walk_stops_on_change(t: Node) -> void:
	var cases := {
		"woke": func(): GameState._wake(CombatTests._creature("goblin", Vector2i(38, 0), false), "hears something"),
		"door": func(): GameState.map_version += 1,
		"combat": func(): GameState.mode = "combat",
		"hurt": func(): _hero(0)["hp"] = int(_hero(0)["hp"]) - 1,
	}
	for why in cases:
		_hall(["fighter"])
		var id: String = GameState.player_order[0]
		var sent: Array = []
		var mc := _controller(sent)
		mc.click(id, _hero(0)["pos"] + Vector2i(0, -8))
		mc.tick(0.11)
		var n := sent.size()
		cases[why].call()
		_walk_out(mc)
		t.check(mc.last_stop == why and sent.size() == n, "a walk stops when %s (stop %s, %d then %d steps)" % [why, mc.last_stop, n, sent.size()])
	# a step the host refuses: the walk ends at once
	_hall(["fighter"])
	var id2: String = GameState.player_order[0]
	var refused: Array = []
	var mc2 := MouseController.new(func(intent): refused.append(intent), func(_p, _a): return true)
	mc2.click(id2, _hero(0)["pos"] + Vector2i(0, -4))
	t.check(refused.size() == 1 and mc2.last_stop == "failed" and not mc2.walking(), "a step that does not land stops the walk (%s)" % mc2.last_stop)
	# a door on the way: the walk opens it and stops there
	_hall(["fighter"])
	var d: DungeonGenerator = GameState.dungeon
	var id3: String = GameState.player_order[0]
	var hpos: Vector2i = _hero(0)["pos"]
	for y in 15:
		d.tiles[Vector2i(hpos.x + 3, FAR.y + y)] = DungeonGenerator.Tile.WALL
	var sent3: Array = []
	var mc3 := _controller(sent3)
	var door := hpos + Vector2i(3, 0)
	d.tiles[door] = DungeonGenerator.Tile.DOOR_UNEXPLORED
	if d.rooms.is_empty():   # the arena is one big hall with no room record: give it one
		d.rooms.append({"id": 0, "rect": Rect2i(FAR, Vector2i(40, 15)), "depth": 0, "kind": "hall", "center": FAR + Vector2i(10, 7), "entry": FAR})
	d.doors[door] = {"dir": Vector2i.RIGHT, "room": 0}   # a known, plain door
	var version := GameState.map_version
	mc3.click(id3, door)
	_walk_out(mc3)
	t.check(GameState.map_version != version and sent3.size() == 3 and not mc3.walking(), "walking to a closed door opens it, then stops (%d steps, %s)" % [sent3.size(), mc3.last_stop])


## A client: intents go to the host and come back as snapshots. The walk waits for each
## step to land before the next, and gives up if one never does.
static func _test_walk_as_a_client(t: Node) -> void:
	_hall(["fighter"])
	var id: String = GameState.player_order[0]
	var inbox: Array = []
	var mc := MouseController.new(func(intent): inbox.append(intent), func(_p, _a): return true)
	mc.local = false
	mc.interval = 0.1
	var start: Vector2i = _hero(0)["pos"]
	mc.click(id, start + Vector2i(3, 0))
	mc.tick(0.5)
	mc.tick(0.5)
	t.check(inbox.size() == 1, "a client sends one step and waits for it to land (%d)" % inbox.size())
	GameState.handle_intent(1, inbox[0])   # the host's answer arrives
	mc.tick(0.05)
	t.check(inbox.size() == 1, "landed: the interval still paces the next")
	mc.tick(0.06)
	t.check(inbox.size() == 2, "then the next step goes")
	mc.tick(MouseController.STEP_TIMEOUT + 0.1)
	t.check(mc.last_stop == "failed" and not mc.walking(), "a step that never lands ends the walk (%s)" % mc.last_stop)


static func _test_click_actions(t: Node) -> void:
	_hall(["fighter", "rogue", "cleric"])
	var f: String = GameState.player_order[0]
	var r: String = GameState.player_order[1]
	var fpos: Vector2i = _hero(0)["pos"]
	var mid := CombatTests._creature("goblin", fpos - FAR + Vector2i.UP, true)
	CombatTests._fight(f)
	var sent: Array = []
	var mc := _controller(sent)
	var attacks := GameState.recent_events.filter(func(e): return e["type"] == "attack").size()
	var p := mc.click(f, fpos + Vector2i.UP)
	t.check(p["kind"] == "attack" and sent.size() == 1 and Vector2i(sent[0]["dir"]) == Vector2i.UP and GameState.recent_events.filter(func(e): return e["type"] == "attack").size() == attacks + 1,
		"a click on a foe next to the hero attacks it (one move intent into it)")
	# the rogue's shortbow: a foe in reach opens the aim, nothing is sent yet
	CombatTests._fight(r)
	sent.clear()
	mc.invalidate()
	var far_foe := CombatTests._creature("goblin", _hero(1)["pos"] - FAR + Vector2i(0, -8), true)
	GameState._join_initiative(far_foe)
	CombatTests._fight(r)
	p = mc.click(r, GameState.monsters[far_foe]["pos"])
	t.check(p["kind"] == "aim" and p["target"] == far_foe and sent.is_empty(), "a click on a foe in reach of a bow aims at it (%s, %d sent)" % [p["kind"], sent.size()])
	# a dying ally next to the hero: help them
	CombatTests._fight(r)
	var c := _hero(2)
	c["hp"] = 0
	c["pos"] = _hero(1)["pos"] + Vector2i.LEFT
	sent.clear()
	mc.invalidate()
	p = mc.click(r, c["pos"])
	t.check(p["kind"] == "help" and sent.size() == 1 and Vector2i(sent[0]["dir"]) == Vector2i.LEFT, "a click on a dying ally next to the hero helps them (%s)" % p["kind"])
	mc.invalidate()
	t.check(mc.plan(r, _hero(1)["pos"])["kind"] == "self", "a click on the hero itself is its sheet")
	# Click to move off: floor clicks do nothing, creatures still act
	mc.click_to_move = false
	mc.invalidate()
	sent.clear()
	t.check(mc.click(r, _hero(1)["pos"] + Vector2i(2, 0))["kind"] == "none" and sent.is_empty(), "with Click to move off a floor click does nothing")
	t.check(mc.plan(r, GameState.monsters[far_foe]["pos"])["kind"] == "aim", "but a foe can still be clicked")
	GameState.monsters.erase(mid)
	GameState._rebuild_indexes()


static func _test_tooltip_words(t: Node) -> void:
	_hall(["fighter"])
	var id: String = GameState.player_order[0]
	var mid := CombatTests._creature("goblin", Vector2i(10, 3), false, 7)
	GameState.monsters[mid]["hp"] = 2
	var mc := _controller([])
	var text := mc.describe(id, GameState.monsters[mid]["pos"])
	var first := text.get_slice("\n", 0)
	var digits := false
	for ch in first:
		digits = digits or ch in "0123456789"
	t.check(GameState.monsters[mid]["name"].to_lower() in first.to_lower() and "Bloodied" in first and "asleep" in first and not digits,
		"a creature's tooltip: its name and state in words, no numbers (%s)" % first)
	var hero_text := mc.describe(id, _hero(0)["pos"])
	t.check(_hero(0)["name"] in hero_text and "HP %d/%d" % [_hero(0)["hp"], _hero(0)["max_hp"]] in hero_text, "a hero's tooltip shows their HP")



## The door kinds and the stairs (doors and dungeon levels): a found secret door is a door,
## a locked door and a found trap are goals only (the last step works them), the stairs
## are floor to walk over and a goal of their own, and a hidden secret door (wall on the
## map) is never a way through. The tooltip says what each is.
static func _test_door_kinds(t: Node) -> void:
	for cls in ["fighter", "rogue"]:
		_hall([cls])
		var d: DungeonGenerator = GameState.dungeon
		var id: String = GameState.player_order[0]
		var T := DungeonGenerator.Tile
		d.rooms.append({"id": 0, "rect": Rect2i(FAR, Vector2i(40, 15)), "depth": 0, "kind": "hall", "center": FAR + Vector2i(10, 7), "entry": FAR})
		for y in 15:
			d.tiles[FAR + Vector2i(25, y)] = T.WALL
		var kinds := {2: T.DOOR_LOCKED, 4: T.DOOR_TRAPPED, 6: T.DOOR_SECRET, 8: T.WALL, 10: T.DOOR_UNEXPLORED}
		for y in kinds:
			var p := FAR + Vector2i(25, y)
			d.tiles[p] = kinds[y]
			d.doors[p] = {"dir": Vector2i.RIGHT, "room": 0}
		d.doors[FAR + Vector2i(25, 2)]["lock"] = true
		d.doors[FAR + Vector2i(25, 4)].merge({"trap": "poisoned_needle", "trap_found": true})
		d.doors[FAR + Vector2i(25, 6)].merge({"secret": true, "found": true})
		d.doors[FAR + Vector2i(25, 8)]["secret"] = true   # not found: the map shows wall
		var stairs := FAR + Vector2i(6, 12)
		d.tiles[stairs] = T.STAIRS_DOWN
		var mc := _controller([])
		var want := {2: "lock", 4: "trap", 6: "door", 8: "none", 10: "door"}
		for y in want:
			var p := FAR + Vector2i(25, y)
			var pl := mc.plan(id, p)
			var ok: bool = str(pl["kind"]) == want[y] and (want[y] == "none" or ((pl["path"] as Array).back() == p and (pl["path"] as Array).filter(func(q): return q.x == p.x).size() == 1))
			t.check(ok, "%s: a click on the %s at y=%d plans %s (%s)" % [cls, ["locked door", "found trap", "found secret door", "hidden secret door", "plain door"][[2, 4, 6, 8, 10].find(y)], y, want[y], pl["kind"]])
		t.check(str(mc.plan(id, FAR + Vector2i(30, 8))["kind"]) in ["blocked", "none"], "%s: no path runs through a closed or hidden door to the far side" % cls)
		var sp := mc.plan(id, stairs)
		var through := mc.plan(id, FAR + Vector2i(8, 12))
		t.check(str(sp["kind"]) == "stairs" and stairs in (through["path"] as Array), "%s: the stairs are a goal of their own and floor to walk over" % cls)
		var lock_words := mc.describe(id, FAR + Vector2i(25, 2))
		var tools: bool = cls == "rogue"
		t.check("A locked door" in lock_words and (("Thieves" in lock_words and "pick the lock" in lock_words) if tools else ("force" in lock_words)),
			"%s: the tooltip says a locked door and how this hero gets through (%s)" % [cls, lock_words.replace("\n", " / ")])
		var trap_words := mc.describe(id, FAR + Vector2i(25, 4))
		t.check("poisoned needle" in trap_words and "Careful" in trap_words and "make the trap safe" in trap_words, "%s: a found trap: its name, a warning, the click (%s)" % [cls, trap_words.replace("\n", " / ")])
		t.check("hidden door" in mc.describe(id, FAR + Vector2i(25, 6)) and "Stairs down" in mc.describe(id, stairs), "%s: found secret door and stairs named" % cls)
		t.check(not "door" in mc.describe(id, FAR + Vector2i(25, 8)).to_lower(), "%s: a hidden secret door says nothing" % cls)
		# a click on the locked door walks there and its last step works the lock
		var sent: Array = []
		var mc2 := _controller(sent)
		mc2.click(id, FAR + Vector2i(25, 2))
		_walk_out(mc2)
		var last: Dictionary = sent.back() if not sent.is_empty() else {}
		t.check(not sent.is_empty() and Vector2i(_hero(0)["pos"]) + Vector2i(last.get("dir", Vector2i.ZERO)) == FAR + Vector2i(25, 2) or d.get_tile(FAR + Vector2i(25, 2)) != T.DOOR_LOCKED,
			"%s: clicking a locked door walks to it and steps into it (%d steps, %s)" % [cls, sent.size(), mc2.last_stop])

static func _test_hints_and_help(t: Node) -> void:
	InputBindings.apply(null)
	var h := Hints.new(Settings.load_config("user://test_mouse_hints_missing.cfg"))
	for id in ["move", "talk", "switch_hero"]:
		h.mark_done(id)
	t.check(h.pick({"steps": 11}) == "" and h.pick({"steps": 12}) == "click" and "click" in Hints.text("click").to_lower(), "after a dozen steps: the mouse hint")
	t.check(Hints.hint_for_action("mouse_click") == "click" and Hints.hint_for_action("sheet") == "sheet", "a click and the sheet key do their hints")
	h.mark_done("click")
	t.check(h.pick({"steps": 20}) == "sheet" and "I" in Hints.text("sheet"), "then the sheet hint names its key")
	t.check(h.pick({"steps": 30, "combat": true, "my_turn": true}) != "click", "no mouse hint in a fight")
	t.check(InputMap.has_action("sheet") and InputMap.action_get_events("sheet").size() >= 2, "the sheet has a key and a pad button")
	t.check("I: sheet" in InputBindings.help_text(), "the help line names the sheet key")
	var cfg := Settings.load_config("user://test_mouse_missing.cfg")
	t.check(bool(cfg.get_value("controls", "click_to_move")) == true, "Click to move is on by default")


## The sheet shows the rules' numbers for every class.
static func _test_sheet_numbers(t: Node) -> void:
	var sheet := CharSheet.new()
	for cls in GameData.classes:
		GameState.new_game(77, ["Ann"], 1, [{"class": cls}], "")
		var h: Dictionary = GameState.players[GameState.player_order[0]]
		var built := Character.build(Character.suggested(cls))
		var m := sheet.model(h)
		var ok: bool = int(h["ac"]) == int(built["ac"]) and m["defence"][0][1] == str(built["ac"])
		for a in m["abilities"]:
			ok = ok and int(a["mod"]) == Rules.ability_modifier(int(h["abilities"][a["id"]])) and int(a["score"]) == int(built["abilities"][a["id"]])
		ok = ok and int(m["attacks"][0]["bonus"]) == int(built["attack_bonus"]) and m["attacks"][0]["damage"] == built["damage"]
		var opt := Character.ranged_option(h)
		if not opt.is_empty():
			ok = ok and m["attacks"].size() == 2 and int(m["attacks"][1]["bonus"]) == int(opt["dc"] if str(opt["kind"]) == "save" else opt["bonus"])
		var trained := 0
		for s in m["skills"]:
			ok = ok and int(s["bonus"]) == Rules.check_modifier(h, s["ability"], s["id"]) and s["trained"] == (s["id"] in built["skills"]) and s["expert"] == (s["id"] in built["expertise"])
			trained += 1 if s["trained"] else 0
		ok = ok and trained == built["skills"].size() and m["skills"].size() == GameData.skills.size()
		ok = ok and ("%d / %d" % [h["hp"], h["max_hp"]]) == m["defence"][1][1] and int(m["proficiency"]) == Rules.proficiency_bonus(1)
		var feats: String = " ".join(m["features"])
		ok = ok and (("Sneak Attack" in feats) == (Character.sneak_attack_dice(h) != "")) and (("Second Wind" in feats) == (Character.second_wind_max(h) > 0))
		t.check(ok, "the %s's sheet: abilities, AC, HP, attacks, skills and features match the rules" % cls)
		t.check((("Thieves' Tools" in feats) == GameState.has_thieves_tools(h)) and m["defence"].any(func(r): return r[0] == "Experience" and "0 of 300 XP for level 2" in r[1]),
			"the %s's sheet: Thieves' Tools only when proficient, XP toward level 2" % cls)
		# at level 5 the sheet lists the level features the engine plays, with uses left
		h.merge(Character.level_state(h), false)
		while int(h["level"]) < 5:
			h["xp"] = Character.xp_for_level(int(h["level"]) + 1)
			Character.level_up(h)
		var f5: String = " ".join(sheet.model(h)["features"])
		var want: Dictionary = {"fighter": ["Action Surge: 1 of 1", "Improved Critical", "Extra Attack: 2 attacks", "Second Wind: 3 of 3"],
			"rogue": ["Cunning Action", "Steady Aim", "Uncanny Dodge", "Sneak Attack: +3d6"],
			"cleric": ["Divine Spark: 2 of 2"], "wizard": ["Scholar: Expertise in Arcana", "Potent Cantrip"]}
		var missing: Array = want.get(cls, []).filter(func(w): return not w in f5)
		t.check(missing.is_empty() and "the highest level" in str(sheet.model(h)["defence"].filter(func(r): return r[0] == "Experience")),
			"the level-5 %s's sheet lists its features and XP at the top level (missing %s)" % [cls, str(missing)])
	# the inventory in the world's words, potions grouped, with a reason when it can't be used
	GameState.new_game(77, ["Ann"], 1, [{"class": "fighter"}], "hollow_hill")
	var h2: Dictionary = GameState.players[GameState.player_order[0]]
	var m2 := sheet.model(h2)
	var potion: Dictionary = m2["inventory"][0] if not m2["inventory"].is_empty() else {}
	t.check(not potion.is_empty() and potion["usable"] and GameState.world().potion_name.to_lower() in str(potion["name"]).to_lower() and "×" in str(potion["name"]) and potion["why_not"] == "Not hurt.",
		"the sheet lists potions in the world's words, grouped, 'Not hurt.' at full HP (%s)" % str(potion))
	sheet.free()


static func _test_sheet_layout(t: Node) -> void:
	var bad: Array = []
	GameState.new_game(78, ["Bartholomew Underhill the Unready"], 1, [{"class": "rogue"}], "hollow_hill")
	for size in UI_SIZES:
		for scale in UI_SCALES:
			var sheet := CharSheet.new()
			var frame: Control = t._ui_frame(sheet, size, scale)
			sheet.open(GameState.player_order[0])
			await t._settle()
			var area := Rect2(Vector2.ZERO, size)
			var where := "%dx%d scale %.2f" % [size.x, size.y, scale]
			if not t._inside(sheet.panel.get_global_rect(), area) or not t._inside(sheet.close_button.get_global_rect(), area):
				bad.append("panel or Close off screen at " + where)
			var room := sheet.scroll.get_global_rect()
			for c in sheet._cards:
				var r: Rect2 = c.get_global_rect()
				if r.end.x > room.end.x + 1.0 or r.position.x < room.position.x - 1.0:
					bad.append("a card wider than the sheet at " + where)
					break
			frame.queue_free()
	t.check(bad.is_empty(), "the character sheet fits every window size and UI scale %s" % str(bad.slice(0, 4)))


static func _click_at(t: Node, at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	t.get_viewport().push_input(move, true)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.position = at
		ev.global_position = at
		ev.pressed = down
		t.get_viewport().push_input(ev, true)
	await t.get_tree().process_frame


static func _moves_so_far() -> int:
	return GameState.recent_events.filter(func(e): return e["type"] == "moved").size()


## The real main scene with real mouse events: clicks on the HUD and the sheet never move
## a hero; a click on the map walks; hot-seat clicks act for whoever's turn it is; online,
## only for this player's own hero; the sheet opens from I and its Use sends the intent.
static func _test_mouse_in_the_game(t: Node) -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	await t._settle()
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 2
	main._start_local()
	await t._settle()
	for i in 10:
		await t.get_tree().process_frame   # the camera settles on the hero
	var id: String = main._acting_id()
	var hero: Dictionary = GameState.players[id]
	var start: Vector2i = hero["pos"]
	var moves := _moves_so_far()
	var hud: Hud = main.hud
	main.hud.show_hint("move", Hints.text("move"))
	await t._settle()
	# 0.9.0: the HUD at the edges: a party frame (it opens the sheet), the story page, the talk
	# box, the hint callout, the banner, where you are, the action bar's edge
	var spots := {"party": hud.party_frames.cards()[0], "log": hud.log_label, "text box": hud.input_line, "hint": hud.hint_panel, "banner": hud.banner,
		"where": hud.where_panel, "bar": hud.action_bar._panels[0]}
	var leaked: Array = []
	for k in spots:
		var r := (spots[k] as Control).get_global_rect()
		await _click_at(t, r.get_center() if k != "bar" else r.position + Vector2(2, 2))
		await _click_at(t, r.position + Vector2(2, 2))
		for f in 4:
			main.mouse.tick(0.2)
			await t.get_tree().process_frame
		if _moves_so_far() != moves or main.mouse.walking() or GameState.players[id]["pos"] != start:
			leaked.append(k)
		main.input_line.release_focus()
		if main.sheet.visible:
			main.sheet.close()
	t.check(leaked.is_empty(), "clicks on the HUD never move a hero %s" % str(leaked))
	# a click on the map walks there, along the preview
	var goal := UiShots.far_floor(id, 4)
	var at: Vector2 = main.map_view.tile_to_screen(goal)
	await _click_at(t, at)
	t.check(main.mouse.hover == goal, "the pointer's square is the square drawn under it (%s vs %s)" % [main.mouse.hover, goal])
	for f in 60:
		await t.get_tree().process_frame
		if not main.mouse.walking():
			break
	t.check(GameState.players[id]["pos"] == goal, "a click on the map walks the hero there (%s, goal %s, stop %s)" % [GameState.players[id]["pos"], goal, main.mouse.last_stop])
	# hovering shows the path preview; the HUD drops it
	await _click_at(t, main.map_view.tile_to_screen(start), MOUSE_BUTTON_RIGHT)
	var hover := InputEventMouseMotion.new()
	hover.position = main.map_view.tile_to_screen(start)
	t.get_viewport().push_input(hover, true)
	await t._settle()
	t.check(not main.map_view.path_preview.is_empty() and main.tooltip.visible, "hovering the floor draws the path and the tooltip")
	hover = InputEventMouseMotion.new()
	hover.position = hud.log_label.get_global_rect().get_center()
	t.get_viewport().push_input(hover, true)
	await t._settle()
	t.check(main.map_view.path_preview.is_empty() and not main.tooltip.visible, "over the HUD the preview and the tooltip go away")
	# the wheel zooms the camera within limits
	var wheel_at: Vector2 = main.map_view.tile_to_screen(start)
	for i in 12:
		await _click_at(t, wheel_at, MOUSE_BUTTON_WHEEL_UP)
	t.check(is_equal_approx(main.map_view.zoom_level, MapViewScriptRef.ZOOM_MAX), "the wheel zooms in, up to the limit (%.2f)" % main.map_view.zoom_level)
	for i in 30:
		await _click_at(t, wheel_at, MOUSE_BUTTON_WHEEL_DOWN)
	t.check(is_equal_approx(main.map_view.zoom_level, MapViewScriptRef.ZOOM_MIN), "and out, down to the limit (%.2f)" % main.map_view.zoom_level)
	main.map_view.zoom_level = 1.0
	await _click_at(t, hud.log_label.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_UP)
	t.check(is_equal_approx(main.map_view.zoom_level, 1.0), "the wheel over the log scrolls the log, not the map")
	# hot-seat: in a fight the click acts as whoever's turn it is; online only your own hero
	var other: String = GameState.player_order[1]
	GameState.players[other]["owner"] = 7   # a friend's hero, played on their machine
	GameState.players[other]["pos"] = GameState.players[id]["pos"] + Vector2i(0, 2)
	GameState.mode = "combat"
	GameState.initiative = [other, id]
	GameState.turn_index = 0
	GameState.round_num = 1
	GameState.players[other]["moves_left"] = 6
	main._on_state_changed()
	await t._settle()
	var friend_at: Vector2i = GameState.players[other]["pos"]
	var mine_at: Vector2i = GameState.players[id]["pos"]
	moves = _moves_so_far()
	await _click_at(t, main.map_view.tile_to_screen(mine_at + Vector2i(1, 0)))
	for f in 6:
		await t.get_tree().process_frame
	t.check(_moves_so_far() == moves and GameState.players[other]["pos"] == friend_at and GameState.players[id]["pos"] == mine_at, "on a friend's turn a click moves nobody (theirs is theirs to move)")
	t.check(main._acting_id() == id, "the mouse acts for this player's own hero")
	GameState.players[other]["owner"] = 1
	# the Rogue's turn: a click on a foe in reach opens the aim on it, a second click lets fly
	var spot := UiShots.far_floor(other, 4)
	var foe := CombatTests._creature("goblin", spot - FAR, true)
	GameState.initiative = [other, foe]
	GameState.turn_index = 0
	GameState.players[other]["has_action"] = true
	main._on_state_changed()
	for f in 6:
		await t.get_tree().process_frame   # the light sees the goblin
	var reachable: bool = foe in GameState.ranged_targets(GameState.players[other])
	t.check(reachable, "(set-up: a goblin in the Rogue's sight and reach)")
	await _click_at(t, main.map_view.tile_to_screen(spot))
	t.check(not reachable or (not main._aim.is_empty() and main.aim_target() == foe), "a click on a foe in reach opens the targeting mode on it")
	await _click_at(t, main.map_view.tile_to_screen(spot))
	t.check(not reachable or (main._aim.is_empty() and not GameState.players[other]["has_action"]), "a second click lets fly (the action is spent)")
	GameState.monsters.erase(foe)
	GameState._rebuild_indexes()
	GameState.mode = "explore"
	GameState.initiative = []
	main._on_state_changed()
	# the sheet: I opens it, Use drinks, Esc closes; the map never gets its clicks
	GameState.players[id]["hp"] = 1
	main._on_state_changed()
	await t._press(KEY_I)
	t.check(main.sheet.visible, "I opens the character sheet")
	var potions := GameState.potion_count(GameState.players[id])
	var focused: Control = t.get_viewport().gui_get_focus_owner()
	t.check(focused != null and focused in main.sheet.use_buttons, "the sheet opens on the Use button of a hurt hero's potion (%s)" % str(focused))
	await t._press(KEY_ENTER)
	t.check(GameState.potion_count(GameState.players[id]) == potions - 1 and int(GameState.players[id]["hp"]) > 1, "Use (Enter) drinks the potion through the use_item intent")
	var pos_before: Vector2i = GameState.players[id]["pos"]
	await _click_at(t, main.sheet.panel.get_global_rect().get_center())
	t.check(GameState.players[id]["pos"] == pos_before and not main.mouse.walking(), "a click on the sheet moves nobody")
	await t._press(KEY_ESCAPE)
	t.check(not main.sheet.visible and not main.pause_menu.visible and t.get_viewport().gui_get_focus_owner() == null, "Esc closes the sheet (no menu, no focus kept)")
	var keys_before: Vector2i = GameState.players[main._acting_id()]["pos"]
	await t._press(KEY_D)
	await t._press(KEY_S)
	t.check(GameState.players[main._acting_id()]["pos"] != keys_before, "game keys work again after the sheet")
	# a click on your own hero opens the sheet; a key stops a walk
	await _click_at(t, main.map_view.tile_to_screen(GameState.players[main._acting_id()]["pos"]))
	await t._settle()
	t.check(main.sheet.visible, "a click on your own hero opens the sheet")
	main.sheet.close()
	Net.leave()
	main.queue_free()
	await t._settle()


const MapViewScriptRef := preload("res://scripts/world/map_view.gd")
