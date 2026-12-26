extends Node
## 0.13.0 T4: pictures of the 2.5D board's overlays, picking and "nothing hides", on T4's STUB
## board (tests/stub_board_3d.gd) until T1's Board3D merges (then on Board3D). Tests only, not
## shipped. Run in a window (xvfb-run on a server):
##   xvfb-run -a .tools/godot --path game --resolution 1280x720 res://tests/overlay_shots_25d.tscn -- --out=$PWD/build/t4shots
## Writes cutaway-off.png / cutaway-on.png (heroes and the hovered square behind walls, without
## and with the cut-away and outlines), outline.png (a goblin behind a wall), aoe-fireball.png, path.png, targeting-cover.png,
## pings.png, and prints T4SHOTS lines.

var out_dir := ""
var board: BoardView


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path("user://t4shots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	await _walls()
	await _arena()
	print("T4SHOTS done dir=%s" % out_dir)
	get_tree().quit()


func _new_board(focus: String) -> void:
	if board != null:
		board.queue_free()
		await get_tree().process_frame
	board = load(BoardViewTests.board_3d_path()).new()
	board.reduce_motion = true
	board.hud_width = 0
	board.focus_id = focus
	add_child(board)
	board.zoom_level = 2.0
	board._zoomed_by_hand = true
	board.refresh()


func _shot(name: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("T4SHOTS %s" % name)


func _walls() -> void:
	GameState.new_game(4242, ["Ann", "Bob", "Cat"], 1)
	var d: DungeonGenerator = GameState.dungeon
	for k in 8:
		var keys: Array = d.doors.keys()
		keys.sort()
		d.open_door(keys[0])
	d.take_changes([] as Array[Vector2i])
	var spots := BoardViewTests._behind_walls(d)
	# the first hero just behind a wall, a friend two squares off, the hovered square nearby
	var a: Vector2i = spots[spots.size() / 2]
	GameState.players[GameState.player_order[0]]["pos"] = a
	GameState.players[GameState.player_order[1]]["pos"] = a + Vector2i(2, -1)
	GameState.players[GameState.player_order[2]]["pos"] = a + Vector2i(-1, -3)
	await _new_board(GameState.player_order[0])
	var occ: Occlusion3D = board.get("occlusion")
	occ.follow_mouse = false
	occ.hovered = a + Vector2i(3, 0)
	occ.enabled = false
	occ.settle()
	await _shot("cutaway-off")
	occ.enabled = true
	occ.settle()
	print("T4SHOTS faded=%d outlined=%s usec=%d" % [occ.wanted.size(), str(occ.outlined.keys()), occ.spent_usec])
	await _shot("cutaway-on")
	# a creature behind a wall the heroes' cut doesn't open: its outline shows through
	var seen: Dictionary = board.seen_tiles()
	for p in spots:
		var clear := seen.has(p) and GameState.player_order.all(func(id): return absi(Vector2i(GameState.players[id]["pos"]).x - p.x) > 2)
		if clear:
			var id := "m%d" % GameState._next_id
			GameState._next_id += 1
			var spec := GameData.monster("goblin")
			GameState.monsters[id] = {"id": id, "key": "goblin", "name": spec.name, "pos": p, "hp": 7, "max_hp": 7, "ac": spec.ac,
				"attack_bonus": spec.attack_bonus, "damage": spec.damage, "speed": spec.speed, "dex": spec.dex, "awake": true,
				"room": -1, "lost_turns": 0, "has_reaction": true}
			break
	board.refresh()
	for i in 3:
		await get_tree().process_frame
	occ.settle()
	print("T4SHOTS outlined=%s" % str(occ.outlined.keys()))
	await _shot("outline")


func _arena() -> void:
	CombatTests._arena(["wizard", "fighter"])
	for q in GameState.dungeon.tiles:
		GameState.dungeon.revealed[q] = true
	var far := CombatTests.FAR
	var wiz := CombatTests._hero(0)
	var ftr := CombatTests._hero(1)
	wiz["pos"] = far + Vector2i(14, 6)
	ftr["pos"] = far + Vector2i(17, 7)
	var g1 := CombatTests._creature("goblin", Vector2i(18, 4))
	CombatTests._creature("goblin", Vector2i(17, 3))
	CombatTests._creature("goblin", Vector2i(23, 5))   # behind the wall at x = 20
	SpellShots.use_fixtures()
	await _new_board(str(wiz["id"]))
	var occ: Occlusion3D = board.get("occlusion")
	occ.follow_mouse = false
	var cm := CastMode.new()
	for e in SpellShots.FIXTURES:
		if str(e.get("id", "")) == "fireball":
			cm.begin(wiz["id"], e)
	if cm.entry.is_empty():
		for e in SpellShots.FIXTURES:
			if e.has("area") and str(e.get("target", "")) == "point":
				cm.begin(wiz["id"], e)
				break
	cm.point = far + Vector2i(17, 4)
	board.casting = cm.overlay()
	await _shot("aoe-fireball")
	board.casting = {}
	var mouse := MouseController.new(Callable(), board.shows_creature)
	board.path_preview = mouse.plan(str(wiz["id"]), far + Vector2i(11, 2))
	await _shot("path")
	board.path_preview = {}
	board.targeting = {"actor": str(wiz["id"]), "origin": wiz["pos"], "normal": 4, "long": 8,
		"targets": [GameState.monsters[g1]["pos"]], "selected": GameState.monsters[g1]["pos"], "kind": "weapon", "cover": 2}
	await _shot("targeting-cover")
	board.targeting = {}
	var pings := Pings.new()
	board.attach_overlay(pings)
	pings.add({"kind": "foe", "pos": GameState.monsters[g1]["pos"], "name": "H1", "color": 0, "level": GameState.dungeon_level})
	pings.add({"kind": "go", "pos": far + Vector2i(12, 9), "name": "H2", "color": 1, "level": GameState.dungeon_level})
	for i in 50:   # past the pulse
		await get_tree().process_frame
	await _shot("pings")
	SpellShots.off()
