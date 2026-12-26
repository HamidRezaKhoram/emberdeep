class_name BoardViewTests
extends RefCounted
## Tests for the board seam (0.13.0 T0, DESIGN_NOTES 9.8; scripts/view/board_view.gd): every
## board under scripts/ (any script that extends BoardView: today the top-down MapView, from
## T1 the 2.5D board) implements the whole contract; the game's own scripts call the map only
## through the contract's names (no reaching into a board's layers); and on the top-down board,
## for every visible square at every zoom step and four window sizes, screen_to_tile(
## tile_to_screen(t)) == t, point_to_screen agrees with tile_to_screen, point_to_local and
## local_to_point invert each other, a token's anchors sit on its square (the head above the
## feet), camera_focus is where the camera looks, and overlay_squares() gives the targeting
## mode's squares; and main.gd's set_board() swaps the board live (the Presenter, the settings,
## the pings and every caller go to the new one). 0.13.0 T4 adds the 2.5D board to the round trip (a click on a figure's upper
## half picks its square). Run from test_main.gd: await BoardViewTests.run(self).

## The window sizes the round trip runs at (the owner's 720p, a Steam Deck, 1080p, a small window).
const WINDOWS := [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1920, 1080), Vector2i(1024, 600)]
## Zoom steps: the limits, the wheel's steps between them (BoardView.zoom_by: x1.15) and fit_zoom's.
const ZOOMS := [BoardView.ZOOM_MIN, 1.0, 1.15, 1.5, 2.0, 2.25, 3.0, BoardView.ZOOM_MAX]
## The 2.5D board's zoom steps: whole numbers, so sprites keep whole pixels (view-contract.md 4).
const ZOOMS_3D := [1.0, 2.0, 3.0, 4.0]
## The 2.5D board the tests run: T1's Board3D once it exists, else T4's stub (tests/stub_board_3d.gd).
const BOARD_3D := "res://scripts/view3d/board_3d.gd"
const STUB_3D := "res://tests/stub_board_3d.gd"
## "Nothing hides" (0.13.0 T4): ten recorded map set-ups [seed, doors opened in order]; the
## heroes and the hovered square are put where walls hide most (the squares just behind a wall
## as the camera sees it), see _test_nothing_hides.
const HIDE_SETUPS := [[321, 6], [4242, 8], [7, 4], [99, 10], [2024, 6], [555, 12], [1, 3], [8080, 9], [31337, 7], [600, 5]]


static func run(t: Node) -> void:
	_test_contract(t)
	_test_callers_use_the_contract(t)
	await _test_round_trip(t)
	await _test_round_trip_25d(t)
	await _test_upper_half_click(t)
	await _test_nothing_hides(t)
	await _test_swap(t)


## Every script under res://scripts/ that extends BoardView, as a path list.
static func boards() -> Array:
	var out: Array = []
	_scan("res://scripts", out)
	return out


static func _scan(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".gd"):
			continue
		var path := dir.path_join(f)
		if path == "res://scripts/view/board_view.gd":
			continue
		var s: Script = load(path)
		while s != null:
			if s.resource_path == "res://scripts/view/board_view.gd":
				out.append(path)
				break
			s = s.get_base_script()
	for d in DirAccess.get_directories_at(dir):
		_scan(dir.path_join(d), out)


static func _test_contract(t: Node) -> void:
	var found := boards()
	t.check(found.has("res://scripts/world/map_view.gd"), "board seam: the top-down MapView is a BoardView (%s)" % ", ".join(found))
	for path in found:
		var b = load(path).new()
		t.add_child(b)   # in the tree, so its own layers are its children and go with it
		var problems := BoardView.conformance(b)
		t.check(problems.is_empty(), "board seam: %s implements the whole BoardView contract (missing: %s)" % [path.get_file(), ", ".join(problems)])
		b.queue_free()
	var bare := BoardView.new()
	var bare_problems := BoardView.conformance(bare)
	t.check(bare_problems.size() == BoardView.VIRTUAL.size(), "board seam: the bare interface implements none of its virtual methods (%d of %d)" % [bare_problems.size(), BoardView.VIRTUAL.size()])
	bare.free()
	var names := {}
	for e in BoardView.CONTRACT:
		names[e[0]] = true
	var all_virtual := BoardView.VIRTUAL.all(func(n): return names.has(n) or n.begins_with("_"))
	t.check(all_virtual and names.size() == BoardView.CONTRACT.size(), "board seam: every virtual method is in the contract, no name twice")


## The game's own scripts reach the map through `board.<name>` (main.gd's and the shot
## runners' `main.board`, the glue's `board`) with names from the contract only.
static func _test_callers_use_the_contract(t: Node) -> void:
	var names := {}
	for e in BoardView.CONTRACT:
		names[e[0]] = true
	var re := RegEx.create_from_string("\\bboard\\.([a-zA-Z_][a-zA-Z0-9_]*)")
	var bad: PackedStringArray = []
	var files: Array = []
	_gd_files("res://scripts", files)
	var calls := 0
	for path in files:
		if path in ["res://scripts/view/board_view.gd", "res://scripts/world/map_view.gd"] or path.begins_with("res://scripts/view3d/"):
			continue   # the boards themselves
		var src := FileAccess.get_file_as_string(path)
		for m in re.search_all(src):
			calls += 1
			var n := m.get_string(1)
			if not names.has(n) and not n in ["visible", "get_viewport", "is_inside_tree", "queue_free", "add_child"]:
				bad.append("%s: board.%s" % [path.get_file(), n])
	t.check(calls > 50 and bad.is_empty(), "board seam: the game calls the map only through BoardView's names (%d calls; outside it: %s)" % [calls, ", ".join(bad)])
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(not "map_view" in main_src.replace("map_view.gd", ""), "board seam: main.gd holds the map as `board`, never as map_view")


static func _gd_files(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_gd_files(dir.path_join(d), out)


## The top-down board in a SubViewport of each window size: every visible square maps back to
## itself at every zoom step.
static func _test_round_trip(t: Node) -> void:
	GameState.new_game(321, ["Ann", "Bob"], 1)
	var d: DungeonGenerator = GameState.dungeon
	for k in 6:
		if d.doors.is_empty():
			break
		var keys: Array = d.doors.keys()
		keys.sort()
		d.open_door(keys[0])
	var hero_id: String = GameState.player_order[0]
	var hero_at: Vector2i = GameState.players[hero_id]["pos"]
	var checked := 0
	var bad: PackedStringArray = []
	var anchors_ok := true
	var focus_ok := true
	for size in WINDOWS:
		var sv := SubViewport.new()
		sv.size = size
		sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		t.add_child(sv)
		var b: BoardView = load("res://scripts/world/map_view.gd").new()
		b.reduce_motion = true   # the camera cuts to its zoom and subject: no easing to wait for
		b.hud_width = 0
		b.focus_id = hero_id
		sv.add_child(b)
		b.refresh()
		for z in ZOOMS:
			b.zoom_level = z
			b._zoomed_by_hand = true
			for i in 3:
				await t.get_tree().process_frame
			var area := Rect2(Vector2.ZERO, Vector2(size))
			var r := b.visible_tiles()
			for x in range(r.position.x, r.end.x):
				for y in range(r.position.y, r.end.y):
					var p := Vector2i(x, y)
					var s := b.tile_to_screen(p)
					if not area.has_point(s):
						continue
					checked += 1
					if b.screen_to_tile(s) != p or not b.point_to_screen(Vector2(p)).is_equal_approx(s) \
							or not b.local_to_point(b.point_to_local(Vector2(p) + Vector2(0.25, -0.25))).is_equal_approx(Vector2(p) + Vector2(0.25, -0.25)):
						if bad.size() < 5:
							bad.append("%s at x%.2f %s" % [p, z, size])
					# the square's own corners (just inside) pick it too
					for c in [Vector2(-0.49, -0.49), Vector2(0.49, 0.49)]:
						if b.screen_to_tile(b.point_to_screen(Vector2(p) + c)) != p and bad.size() < 5:
							bad.append("corner %s of %s at x%.2f %s" % [c, p, z, size])
			var feet = b.token_anchor(hero_id, "feet")
			var head = b.token_anchor(hero_id, "head")
			var mid = b.token_anchor(hero_id, "center")
			anchors_ok = anchors_ok and feet != null and head != null and mid != null and head.y < mid.y and mid.y < feet.y \
				and b.screen_to_tile(mid) == hero_at and b.token_anchor("nobody") == null
		for i in 30:   # the camera eases onto the hero it follows
			await t.get_tree().process_frame
		focus_ok = focus_ok and b.camera_focus().distance_to(Vector2(hero_at)) < 0.05
		sv.queue_free()
		await t.get_tree().process_frame
	t.check(checked > 2000 and bad.is_empty(), "board seam: top-down, screen_to_tile(tile_to_screen(t)) == t for every visible square, 8 zoom steps, 4 window sizes (%d squares; wrong: %s)" % [checked, ", ".join(bad)])
	t.check(anchors_ok, "board seam: a token's head is above its middle, its middle above its feet, on its square; an unknown id has no anchor")
	t.check(focus_ok, "board seam: camera_focus() is the followed hero's square")
	# the overlays' squares: the targeting mode's, as the top-down board draws them
	var b2: BoardView = load("res://scripts/world/map_view.gd").new()
	t.add_child(b2)
	b2.refresh()
	b2.update_light(0.016)
	var tgt := {"actor": hero_id, "origin": hero_at, "normal": 4, "long": 8, "targets": [], "kind": "weapon"}
	b2.targeting = tgt
	var o := b2.overlay_squares()
	var near: Array = o["reach_near"]
	var far: Array = o["reach_far"]
	var sound := near.all(func(p): return Rules.squares_between(hero_at, p) <= 4) and far.all(func(p): return Rules.squares_between(hero_at, p) > 4 and Rules.squares_between(hero_at, p) <= 8)
	t.check(not near.is_empty() and sound and o["path"].is_empty(), "board seam: overlay_squares() gives the targeting mode's squares by range (%d near, %d far)" % [near.size(), far.size()])
	b2.targeting = {}
	b2.path_preview = {"path": [hero_at + Vector2i(1, 0)], "reach": 1, "goal": hero_at + Vector2i(1, 0), "kind": "move"}
	t.check(b2.overlay_squares()["path"] == [hero_at + Vector2i(1, 0)], "board seam: overlay_squares() gives the mouse's path")
	b2.queue_free()
	await t.get_tree().process_frame


## main.gd's set_board(): a new board takes over in a running game (T6's live View switch).
static func _test_swap(t: Node) -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	await t._settle()
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 2
	main._start_local()
	await t._settle()
	var old: BoardView = main.board
	old.zoom_by(1.0)
	old.highlight_id = "nobody"
	var pr: Presenter = old.presenter
	var focus: String = old.focus_id
	var zoom: float = old.zoom_level
	var hud_w: int = old.hud_width
	var b: BoardView = load("res://scripts/world/map_view.gd").new()
	main.set_board(b)
	await t._settle()
	t.check(main.board == b and not is_instance_valid(old), "board swap: main.gd's board is the new one, the old one goes")
	t.check(b.presenter == pr and GameState.game_event.is_connected(pr.push) and b.focus_id == focus and is_equal_approx(b.zoom_level, zoom) and b.hud_width == hud_w and b.highlight_id == "nobody",
		"board swap: the new board keeps the Presenter, the hero it follows, the zoom, the HUD's width and the highlight")
	t.check(main.fight.board == b and main.spells.board == b and b.seen_changed.is_connected(main.fight._on_seen_changed) and main.table.pings.get_parent() == b,
		"board swap: the fight glue, the spells glue and the pings move to the new board")
	var hero_at: Vector2i = GameState.players[GameState.player_order[0]]["pos"]
	t.check(main.mouse.shows_creature.call(hero_at, true) == b.shows_creature(hero_at, true) and b.seen_tiles().has(hero_at), "board swap: the mouse asks the new board what the party sees")
	t.check((b as Node).get("tile_layer").get_used_cells().size() == GameState.dungeon.revealed.size(), "board swap: the new board draws the whole explored map at once")
	main._leave_game()
	main.queue_free()
	await t._settle()


# --- 0.13.0 T4: the 2.5D board's picking and "nothing hides" --------------------------------

static func board_3d_path() -> String:
	return BOARD_3D if ResourceLoader.exists(BOARD_3D) else STUB_3D


## A 2.5D board in a SubViewport of `size`, following hero `focus`, the camera cut (reduce motion).
static func _board_3d(t: Node, size: Vector2i, focus: String) -> BoardView:
	var sv := SubViewport.new()
	sv.size = size
	sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.add_child(sv)
	var b: BoardView = load(board_3d_path()).new()
	b.reduce_motion = true
	b.hud_width = 0
	b.focus_id = focus
	sv.add_child(b)
	b.refresh()
	return b


## The figures drawn now: [{id, feet, head, half}] (half: half a square's width on screen).
static func _figures(b: BoardView) -> Array:
	var out: Array = []
	var sq := (b.point_to_screen(Vector2(1, 0)) - b.point_to_screen(Vector2.ZERO)).length()
	for id in Picking3D.figure_ids():
		var feet = b.token_anchor(str(id), "feet")
		var head = b.token_anchor(str(id), "head")
		if feet != null and head != null:
			out.append({"id": str(id), "feet": feet, "head": head, "half": sq / 2.0})
	return out


## The figure whose drawn rectangle holds screen point s, or {}.
static func _figure_over(figs: Array, s: Vector2) -> Dictionary:
	for f in figs:
		if absf(s.x - f["feet"].x) <= f["half"] and s.y >= f["head"].y - 1.0 and s.y <= f["feet"].y + 1.0:
			return f
	return {}


## The 2.5D board: every visible square maps back to itself at every zoom step and four window
## sizes, except where a standing figure's picture covers the square's centre (then a point on
## the figure's upper half picks the figure's square, by design: counted and checked apart).
static func _test_round_trip_25d(t: Node) -> void:
	GameState.new_game(321, ["Ann", "Bob"], 1)
	var d: DungeonGenerator = GameState.dungeon
	for k in 6:
		if d.doors.is_empty():
			break
		var keys: Array = d.doors.keys()
		keys.sort()
		d.open_door(keys[0])
	var hero_id: String = GameState.player_order[0]
	var hero_at: Vector2i = GameState.players[hero_id]["pos"]
	var checked := 0
	var under := 0
	var bad: PackedStringArray = []
	var anchors_ok := true
	var focus_ok := true
	for size in WINDOWS:
		var b := _board_3d(t, size, hero_id)
		for z in ZOOMS_3D:
			b.zoom_level = z
			b._zoomed_by_hand = true
			for i in 3:
				await t.get_tree().process_frame
			var figs := _figures(b)
			var area := Rect2(Vector2.ZERO, Vector2(size))
			var r := b.visible_tiles()
			for x in range(r.position.x, r.end.x):
				for y in range(r.position.y, r.end.y):
					var p := Vector2i(x, y)
					var s := b.tile_to_screen(p)
					if not area.has_point(s):
						continue
					var f := _figure_over(figs, s)
					if not f.is_empty():
						under += 1
						var k: float = (s.y - f["head"].y) / maxf(1.0, f["feet"].y - f["head"].y)
						if absf(s.x - f["feet"].x) < f["half"] * 0.6 and k < 0.45 and b.screen_to_tile(s) != Picking3D.figure_square(f["id"]) and bad.size() < 5:
							bad.append("%s under %s's head at x%d %s" % [p, f["id"], z, size])
						continue
					checked += 1
					if b.screen_to_tile(s) != p or not b.point_to_screen(Vector2(p)).is_equal_approx(s) \
							or not b.local_to_point(b.point_to_local(Vector2(p) + Vector2(0.25, -0.25))).is_equal_approx(Vector2(p) + Vector2(0.25, -0.25)):
						if bad.size() < 5:
							bad.append("%s at x%d %s" % [p, z, size])
					for c in [Vector2(-0.49, -0.49), Vector2(0.49, 0.49)]:
						var cs := b.point_to_screen(Vector2(p) + c)
						if _figure_over(figs, cs).is_empty() and b.screen_to_tile(cs) != p and bad.size() < 5:
							bad.append("corner %s of %s at x%d %s" % [c, p, z, size])
			var feet = b.token_anchor(hero_id, "feet")
			var head = b.token_anchor(hero_id, "head")
			var mid = b.token_anchor(hero_id, "center")
			anchors_ok = anchors_ok and feet != null and head != null and mid != null and head.y < mid.y and mid.y < feet.y \
				and b.screen_to_tile(feet) == hero_at and b.token_anchor("nobody") == null
		for i in 30:
			await t.get_tree().process_frame
		focus_ok = focus_ok and b.camera_focus().distance_to(Vector2(hero_at)) < 0.05
		b.get_parent().queue_free()
		await t.get_tree().process_frame
	t.check(checked > 1000 and bad.is_empty(), "board seam: 2.5D (%s), screen_to_tile(tile_to_screen(t)) == t for every visible square, 4 zoom steps, 4 window sizes (%d squares; %d under a figure's picture, its upper half picking the figure; wrong: %s)" % [board_3d_path().get_file(), checked, under, ", ".join(bad)])
	t.check(anchors_ok, "board seam: 2.5D, a figure's head is above its middle, its middle above its feet, its feet on its square; an unknown id has no anchor")
	t.check(focus_ok, "board seam: 2.5D, camera_focus() is the followed hero's square")


## A click on a standing figure's upper half picks the figure's square, the front one where two
## overlap; its lower half keeps the floor's square, so the square behind it stays reachable.
static func _test_upper_half_click(t: Node) -> void:
	CombatTests._arena(["fighter", "wizard"])

	for q in GameState.dungeon.tiles:   # the arena, explored (what the party sees and the path need it)
		GameState.dungeon.revealed[q] = true
	var ftr := CombatTests._hero(0)
	var wiz := CombatTests._hero(1)
	ftr["pos"] = CombatTests.FAR + Vector2i(10, 8)
	wiz["pos"] = CombatTests.FAR + Vector2i(14, 8)
	# just north of the fighter: behind it on screen (straight up at yaw 0, up and to the right at 45)
	var gob := CombatTests._creature("goblin", Vector2i(10, 7))
	var b := _board_3d(t, Vector2i(1280, 720), str(ftr["id"]))
	b.zoom_level = 2.0
	b._zoomed_by_hand = true
	for i in 4:
		await t.get_tree().process_frame
	var lines: PackedStringArray = []
	var ok := true
	for id in [str(ftr["id"]), str(wiz["id"]), gob]:
		var feet: Vector2 = b.token_anchor(id, "feet")
		var head: Vector2 = b.token_anchor(id, "head")
		var at := Picking3D.figure_square(id)
		var top := head.lerp(feet, 0.2)       # the head
		var upper := head.lerp(feet, 0.45)    # just above the middle
		var low := head.lerp(feet, 0.6)       # the lower half, above the square north of the feet
		var pk: Picking3D = b.get("picking")
		var floor_top: Vector2i = pk.floor_tile(top) if pk != null else at
		var front: bool = id != gob or b.screen_to_tile(top) == at   # the fighter's head covers the goblin's feet, not its head
		var picks := b.screen_to_tile(top) == at and b.screen_to_tile(upper) == at and floor_top != at
		ok = ok and picks and front
		var low_ok := true
		if id == str(wiz["id"]):   # nobody in front of the wizard: its lower half is the floor's
			low_ok = pk != null and b.screen_to_tile(low) == pk.floor_tile(low) and b.screen_to_tile(feet) == at
			ok = ok and low_ok
		lines.append("%s: head %s upper %s (floor there %s)%s" % [id, b.screen_to_tile(top), b.screen_to_tile(upper), floor_top, "" if low_ok else " LOW"])
	# where the fighter (in front) overlaps the goblin behind it, the fighter wins
	var f_head: Vector2 = b.token_anchor(str(ftr["id"]), "head")
	var f_feet: Vector2 = b.token_anchor(str(ftr["id"]), "feet")
	var g_feet: Vector2 = b.token_anchor(gob, "feet")
	var g_head: Vector2 = b.token_anchor(gob, "head")
	# a point both pictures cover: across, the middle of where their rectangles overlap
	var pk3: Picking3D = b.get("picking")
	var fr: Rect2 = pk3.figure_rect(str(ftr["id"]))
	var gr: Rect2 = pk3.figure_rect(gob)
	var both := Vector2((maxf(fr.position.x, gr.position.x) + minf(fr.end.x, gr.end.x)) / 2.0, f_head.lerp(f_feet, 0.1).y)
	var overlap := both.y > g_head.y and both.y < g_feet.y and fr.has_point(both) and gr.has_point(both)
	ok = ok and overlap and b.screen_to_tile(both) == Picking3D.figure_square(str(ftr["id"]))
	if not overlap or b.screen_to_tile(both) != Picking3D.figure_square(str(ftr["id"])):
		lines.append("overlap %s picks %s (both %s, fighter %s..%s, goblin %s..%s)" % [overlap, b.screen_to_tile(both), both, f_head, f_feet, g_head, g_feet])
	# a creature asleep where the party never looked has no picture and picks nothing
	GameState.monsters[gob]["awake"] = true
	var unseen := CombatTests._creature("goblin", Vector2i(30, 13))
	var far_ok: bool = b.token_anchor(unseen, "head") == null or b.seen_tiles().has(GameState.monsters[unseen]["pos"])
	t.check(ok and far_ok, "picking: a click on a figure's upper half picks its square, the front figure where two overlap, the lower half the floor's (%s)" % "; ".join(lines))
	b.get_parent().queue_free()
	await t.get_tree().process_frame


## Floor squares just behind a standing square as the camera sees it (the neighbour down the
## screen stands: the south one at yaw 0; at yaw 45 the south-east one, or the south or east one),
## in a stable order: where heroes and the hovered square hide most.
static func _behind_walls(d: DungeonGenerator) -> Array:
	var out: Array = []
	var down := -screen_up_step()
	var steps := [down]
	for dir in Board3DTests.camera_dirs():
		if not steps.has(dir):
			steps.append(dir)
	for p in d.revealed:
		if d.get_tile(p) != DungeonGenerator.Tile.FLOOR:
			continue
		for st in steps:
			if Occlusion3D.stands(d, p + st):
				out.append(p)
				break
	out.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	return out


## Ten recorded map set-ups: no hero and no hovered square is fully hidden (the fade or the
## outline shows), reading the occlusion function the picture uses (Occlusion3D.figure_state,
## tile_state); with the cut-away off the same set-ups do hide them (the test can fail); every
## drawn figure a wall covers is outlined.
static func _test_nothing_hides(t: Node) -> void:
	var hidden: PackedStringArray = []
	var heroes := 0
	var tiles := 0
	var covered_off := 0
	var hidden_off := 0
	var tiles_off := 0
	var outlined := 0
	var outline_missing: PackedStringArray = []
	var faded := 0
	var usec := 0
	for setup in HIDE_SETUPS:
		GameState.new_game(int(setup[0]), ["Ann", "Bob", "Cat", "Dan"], 1)
		var d: DungeonGenerator = GameState.dungeon
		for k in int(setup[1]):
			if d.doors.is_empty():
				break
			var keys: Array = d.doors.keys()
			keys.sort()
			d.open_door(keys[0])
		d.take_changes([] as Array[Vector2i])
		var spots := _behind_walls(d)
		if spots.size() < 6:
			hidden.append("set-up %s: only %d squares behind walls" % [setup[0], spots.size()])
			continue
		var step := spots.size() / 6
		for i in GameState.player_order.size():
			GameState.players[GameState.player_order[i]]["pos"] = spots[i * step]
		var hover: Vector2i = spots[4 * step]
		var b := _board_3d(t, Vector2i(1280, 720), GameState.player_order[0])
		var occ: Occlusion3D = b.get("occlusion")
		occ.follow_mouse = false
		occ.hovered = hover
		for i in 3:
			await t.get_tree().process_frame
		b.update_light()
		occ.settle()
		usec = maxi(usec, occ.spent_usec)
		faded += occ.wanted.size()
		for id in GameState.player_order:
			heroes += 1
			var st := occ.figure_state(id)
			if st["hidden"] or st["samples"] == 0:
				hidden.append("%s %s at %s" % [setup[0], id, GameState.players[id]["pos"]])
		tiles += 1
		if occ.tile_state(hover)["hidden"]:
			hidden.append("%s hovered %s" % [setup[0], hover])
		for id in Picking3D.figure_ids():
			if occ.figure_samples(str(id)).is_empty():
				continue
			if occ.outlined.has(id):
				outlined += 1
			# covered at full height (a wall stands in front): it must be outlined
			occ.enabled = false
			var full := occ.figure_state(str(id))
			occ.enabled = true
			if full["covered"] > 0 and not occ.outlined.has(id):
				outline_missing.append("%s %s" % [setup[0], id])
		# the control: the cut-away and outlines off
		occ.enabled = false
		occ.settle()
		for id in GameState.player_order:
			var st := occ.figure_state(id)
			if st["covered"] > 0:
				covered_off += 1
			if st["hidden"]:
				hidden_off += 1
		if occ.tile_state(hover)["hidden"]:
			tiles_off += 1
		b.get_parent().queue_free()
		await t.get_tree().process_frame
	t.check(hidden.is_empty() and heroes == 40 and tiles == 10, "nothing hides: in ten recorded map set-ups, no hero (%d) and no hovered square (%d) is fully hidden: the walls in front fade (%d squares) or the outline shows (%s)" % [heroes, tiles, faded, ", ".join(hidden)])
	t.check(covered_off >= 20 and tiles_off >= 5, "nothing hides: with the cut-away and outlines off, the same set-ups cover %d heroes in part (%d wholly) and hide %d hovered squares wholly (the test can fail)" % [covered_off, hidden_off, tiles_off])
	t.check(outline_missing.is_empty() and outlined > 0, "nothing hides: every drawn figure a wall covers is outlined (%d outlined; missing: %s)" % [outlined, ", ".join(outline_missing)])
	t.check(usec < 2000, "nothing hides: working out the fades and outlines takes %d µs at most (under 2 ms; only when a figure, the hovered square or the map changes)" % usec)


## The grid step nearest straight up the screen at CameraRig's yaw: (0, -1) at yaw 0, (-1, -1) at 45.
static func screen_up_step() -> Vector2i:
	var up := -CameraRig.screen_down()
	return Vector2i(roundi(up.x), roundi(up.y))
