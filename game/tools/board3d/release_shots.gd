extends Node
## 0.13.0 integration: the owner's pictures of the 2.5D view (not part of the game; tools/* is
## excluded from exports). The real main scene, a local game, the 2.5D board as the player sees
## it at the camera's angle (CameraRig: pitch 50, yaw 45), and the same start room top-down:
##
##   xvfb-run -a .tools/godot --path game --resolution 1280x720 res://tools/board3d/release_shots.tscn -- --out=DIR
##
## Writes in --out: 01_start_room, 02_start_room_topdown, 03_zoom1, 04_zoom3, 05_door_closed,
## 06_door_open, 07_wall_fades_in_front_of_hero (and _off: the same with the cut-away off),
## 08_remembered_rooms, 09..13 biome_<id> (the classic dungeon's five), each .png, and prints
## a `RELEASESHOTS` line per picture. Moves the heroes and opens doors through debug intents (as
## the dev panel does); the wall-fade picture places the heroes by hand (a picture tool only).

var out_dir := ""
var main: Node


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path("user://release_shots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	main = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	add_child(main)
	await _frames(4)
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 4
	main._start_local()
	await _frames(20)
	_dismiss_hints()
	main.apply_view("2.5d")
	await _frames(60)
	await _shot("01_start_room")
	main.apply_view("top_down")
	await _frames(40)
	await _shot("02_start_room_topdown")
	main.apply_view("2.5d")
	await _frames(40)
	var b: BoardView = main.board
	for z in [1.0, 3.0]:
		b.zoom_level = z
		b._zoomed_by_hand = true
		await _frames(50)
		await _shot("03_zoom1" if z == 1.0 else "04_zoom3")
	b.reset_zoom()
	await _frames(30)
	# a door: the hero walks into the room's nearest closed door (the rules open it)
	var hero: String = GameState.player_order[0]
	var door := _nearest_door(GameState.players[hero]["pos"])
	if door != Vector2i(-1, -1):
		await _walk_next_to(hero, door)
		await _shot("05_door_closed")
		print("RELEASESHOTS door %s hero %s" % [door, GameState.players[hero]["pos"]])
		Net.send_intent({"type": "move", "dir": door - Vector2i(GameState.players[hero]["pos"]), "actor": hero})
		await _frames(50)
		print("RELEASESHOTS door now %d" % GameState.dungeon.get_tile(door))
		await _shot("06_door_open")
	# a wall in front of a hero fades (T4's cut-away), the same with it off for comparison
	await _wall_fade()
	# remembered rooms: doors opened round about, the party out of sight of them
	_debug("reveal", {"rooms": 3})
	await _frames(40)
	b = main.board
	b.zoom_level = 1.0
	b._zoomed_by_hand = true
	await _frames(50)
	await _shot("08_remembered_rooms")
	b.reset_zoom()
	# the classic dungeon's five biomes, each from its first level's entrance
	var n := 9
	for biome in ["cellars", "overgrown", "mines", "crypt", "fungal_deep"]:
		_debug("jump_biome", {"world": "classic", "biome": biome})
		await _frames(30)
		_dismiss_hints()
		_debug("reveal", {"rooms": 1})
		await _frames(60)
		await _shot("%02d_biome_%s" % [n, biome])
		n += 1
	print("RELEASESHOTS done dir=%s" % out_dir)
	get_tree().quit()


func _debug(op: String, extra: Dictionary = {}) -> void:
	var intent := {"type": "debug", "op": op, "actor": GameState.player_order[0]}
	intent.merge(extra, true)
	Net.send_intent(intent)


func _dismiss_hints() -> void:
	if main.get("hud") != null and main.hud.has_method("hold_hint"):
		main.hud.hold_hint(true)   # the first-steps hint box would cover the room's front


## The closed door nearest p among the explored squares, or (-1, -1).
func _nearest_door(p: Vector2i) -> Vector2i:
	var d: DungeonGenerator = GameState.dungeon
	var best := Vector2i(-1, -1)
	var best_d := INF
	for q in d.revealed:
		if DungeonGenerator.is_closed_door(d.get_tile(q)) and d.get_tile(q) == DungeonGenerator.Tile.DOOR_UNEXPLORED:
			var dist := Vector2(q - p).length()
			if dist < best_d:
				best_d = dist
				best = q
	return best


## Walks `id` by move intents to a floor square beside `door` (the room side).
func _walk_next_to(id: String, door: Vector2i) -> void:
	var d: DungeonGenerator = GameState.dungeon
	var goal := Vector2i(-1, -1)
	for dir in Rules.DIRS_8:
		var q: Vector2i = door + dir
		if d.revealed.has(q) and d.get_tile(q) == DungeonGenerator.Tile.FLOOR and dir.x * dir.y == 0:
			goal = q
			break
	if goal == Vector2i(-1, -1):
		for dir in Rules.DIRS_8:
			print("RELEASESHOTS near door %s: %s tile %d revealed %s" % [door, door + dir, d.get_tile(door + dir), d.revealed.has(door + dir)])
		return
	for step in 40:
		var at: Vector2i = GameState.players[id]["pos"]
		if at == goal:
			break
		var path: Array = Pathfinder.find_path(at, goal, func(q: Vector2i) -> bool: return d.is_walkable(q) and q != door)
		if path.is_empty():
			print("RELEASESHOTS no path from %s to %s" % [at, goal])
			break
		Net.send_intent({"type": "move", "dir": Vector2i(path[0]) - at, "actor": id})   # the path leaves out the start
		await _frames(12)
	await _frames(40)


## The heroes put just behind a wall as the camera sees it, the hero in front of the camera's
## view of them faded away (T4). Shot with the cut-away on and off.
func _wall_fade() -> void:
	var b = main.board
	var d: DungeonGenerator = GameState.dungeon
	var spots: Array = []
	var down := Vector2i(roundi(CameraRig.screen_down().x), roundi(CameraRig.screen_down().y))
	for p in d.revealed:
		if d.get_tile(p) == DungeonGenerator.Tile.FLOOR and Occlusion3D.stands(d, p + down) and Occlusion3D.stands(d, p + Vector2i(down.x, 0)) and Occlusion3D.stands(d, p + Vector2i(0, down.y)):
			spots.append(p)
	if spots.is_empty():
		return
	spots.sort_custom(func(a, c): return Vector2(a - Vector2i(GameState.players[GameState.player_order[0]]["pos"])).length() < Vector2(c - Vector2i(GameState.players[GameState.player_order[0]]["pos"])).length())
	var hero: String = GameState.player_order[0]
	GameState.players[hero]["pos"] = spots[0]
	b.presenter.mark_stale()
	b.refresh()
	await _frames(60)
	await _shot("07_wall_fades_in_front_of_hero")
	var occ = b.get("occlusion")
	if occ != null:
		occ.enabled = false
		occ.settle()
		await _frames(30)
		await _shot("07_wall_fades_in_front_of_hero_off")
		occ.enabled = true
		occ.settle()
		await _frames(10)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := out_dir.path_join(name + ".png")
	get_viewport().get_texture().get_image().save_png(path)
	print("RELEASESHOTS %s" % path)
