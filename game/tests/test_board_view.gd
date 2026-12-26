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


static func run(t: Node) -> void:
	_test_contract(t)
	_test_callers_use_the_contract(t)
	await _test_round_trip(t)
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
