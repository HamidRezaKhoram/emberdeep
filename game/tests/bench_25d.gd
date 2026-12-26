class_name Bench25D
extends RefCounted
## 0.13.0 T6: the 2.5D view's budgets (docs/PERFORMANCE.md "The 2.5D view's budgets"), measured
## by tests/bench.gd when it is given `--view=2.5d`: `scripts/bench.sh --view=2.5d` runs it in a
## window (xvfb-run on a server: draw calls, lights and frame times need a real renderer; the
## Compatibility renderer the game ships with), at 1280x720.
##
## On the bench's 300-room dungeon (seed 4242, the doors opened in order and the rooms filled as
## bench.gd does) with six heroes in a room in the middle, about 40 figures in view and the
## path and aiming overlays on, it measures:
##   view25d_build_ms         a new level's 3D board: the board added to the tree and its first
##                            refresh() (the whole level built; part of the 0.5 s for a new level)
##   view25d_board_nodes      every node under the board after that (meshes, lights, figures, its 2D overlay)
##   view25d_draw_calls       the most draw calls in a frame of that view
##   view25d_frame_p95_ms     the 95th percentile frame time in that view (xvfb llvmpipe: a
##                            regression guard, not the 60 fps target)
##   view25d_lights_per_chunk the most omni and spot lights whose range touches one mesh chunk
##                            (the renderer's per-object limit: past 8 lights flicker out)
##   view25d_shadowed_lights  lights casting shadows anywhere in the scene (0.13.0: none)
##   view25d_door_ms          a door opening's refresh(), the room filled first (not timed),
##                            the average of 20 (median and max in the note)
## and, for comparison, the top-down map's draw calls and frame p95 in the same view (info).
##
## The board is scripts/view3d/board_3d.gd (Board3D, 0.13.0 T1), or `--board3d=res://...`
## (tests/stub_board_3d_t6.gd, a STUB, checks this harness without it). When the build has no
## 2.5D board every line is a skip and the pass is clean, so branches before T1 pass.

const WARM_FRAMES := 30
const MEASURE_FRAMES := 240
const KEYS := ["view25d_build_ms", "view25d_board_nodes", "view25d_draw_calls", "view25d_frame_p95_ms",
	"view25d_lights_per_chunk", "view25d_shadowed_lights", "view25d_door_ms"]
## Figures wanted in view (six heroes and the creatures), as T0's spike room had.
const FIGURES := 40


static func board_path(args: PackedStringArray) -> String:
	for a in args:
		if a.begins_with("--board3d="):
			return a.trim_prefix("--board3d=")
	return ViewSetting.BOARD_3D_PATH


static func run(bench: Node) -> void:
	var path := board_path(OS.get_cmdline_user_args())
	if not ResourceLoader.exists(path):
		for k in KEYS:
			bench.skip(k, "no 2.5D board in this build (%s): measured once T1 is merged" % path)
		return
	if DisplayServer.get_name() == "headless":
		for k in KEYS:
			bench.report(k, INF, "can't measure headless: run scripts/bench.sh --view=2.5d (a window, xvfb-run on a server)")
		return
	var tree: SceneTree = bench.get_tree()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp := bench.get_viewport()
	print("bench 2.5d: board %s, renderer %s, %s, window %s" % [path, RenderingServer.get_current_rendering_method(),
		RenderingServer.get_video_adapter_name(), vp.get_visible_rect().size])

	# the bench's 300-room dungeon, six heroes, rooms filled as play does
	GameState.new_game(4242, ["Ann", "Bob", "Cy", "Di", "Ed", "Flo"], 1)
	var d: DungeonGenerator = GameState.dungeon
	while d.rooms.size() < int(bench.budgets["rooms"]) and not d.doors.is_empty():
		var keys: Array = d.doors.keys()
		keys.sort()
		var room := d.open_door(keys[0])
		if not room.is_empty():
			GameState._populate_room(room)
	var mid: Dictionary = d.rooms[d.rooms.size() / 2]
	_place_party(d, mid)
	var view := Rect2i(Vector2i(mid["center"]) - Vector2i(10, 6), Vector2i(21, 12))
	_fill_view(d, mid, view)
	var hero_id: String = GameState.player_order[0]

	# the top-down map in the same view, for comparison (no budget)
	var flat: BoardView = load(ViewSetting.TOP_DOWN_PATH).new()
	flat.focus_id = hero_id
	flat.zoom_level = 2.0
	bench.add_child(flat)
	flat.refresh()
	_overlays(flat, hero_id)
	await _settle_camera(flat, tree)
	var m2 := await _measure(tree, vp)
	bench.info("topdown_draw_calls", m2["draw_calls"], "the top-down map, same view (no budget)")
	bench.info("topdown_frame_p95_ms", m2["p95"], "the top-down map, same view, avg %.2f ms (no budget)" % m2["avg"])
	var pr: Presenter = flat.presenter
	flat.queue_free()
	await tree.process_frame
	await tree.process_frame

	# a new level's 3D board: in the tree and built
	var b: BoardView = load(path).new()
	b.presenter = pr
	b.focus_id = hero_id
	b.zoom_level = 2.0
	var t := Time.get_ticks_usec()
	bench.add_child(b)
	b.refresh()
	bench.report("view25d_build_ms", _ms(t), "%d revealed squares, %d rooms (add_child + the first refresh)" % [d.revealed.size(), d.rooms.size()])
	var all: Array = b.find_children("*", "", true, false)
	var n3 := 0
	for n in all:
		if n is Node3D:
			n3 += 1
	bench.report("view25d_board_nodes", all.size(), "%d of them 3D; %d creatures on the level" % [n3, GameState.monsters.size()])
	_overlays(b, hero_id)
	await _settle_camera(b, tree)
	var in_view := 0   # figures whose feet are drawn inside the window
	var screen := vp.get_visible_rect()
	for id in GameState.players.keys() + GameState.monsters.keys():
		var at = b.token_anchor(id, "feet")
		if at != null and screen.has_point(at):
			in_view += 1
	var m := await _measure(tree, vp)
	bench.report("view25d_draw_calls", m["draw_calls"], "six heroes, %d figures drawn, path and aim overlays, %d objects, zoom %.1f" % [in_view, m["objects"], b.zoom_level])
	bench.report("view25d_frame_p95_ms", m["p95"], "avg %.2f ms, CPU render %.2f ms (xvfb llvmpipe: a regression guard)" % [m["avg"], m["cpu"]])
	var lit := _lights_per_object(b, tree)
	bench.report("view25d_lights_per_chunk", lit["chunks"], "%d lights in the scene, %d mesh chunks; the most on one figure: %d" % [lit["lights"], lit["chunk_count"], lit["figures"]])
	var shadowed := 0
	for l in tree.root.find_children("*", "Light3D", true, false):
		if (l as Light3D).shadow_enabled and (l as Light3D).is_visible_in_tree():
			shadowed += 1
	bench.report("view25d_shadowed_lights", shadowed, "lights with shadow_enabled in the scene")

	# a door opening: the rules first (not timed), then the board's refresh
	var times: Array = []
	for k in 20:
		if d.doors.is_empty():
			break
		var keys: Array = d.doors.keys()
		keys.sort()
		var room := d.open_door(keys[0])
		if not room.is_empty():
			GameState._populate_room(room)
		t = Time.get_ticks_usec()
		b.refresh()
		times.append(_ms(t))
		await tree.process_frame
	times.sort()
	var sum := 0.0
	for x in times:
		sum += x
	bench.report("view25d_door_ms", sum / maxi(times.size(), 1), "%d doors, median %.2f ms, max %.2f ms (the board's refresh after a door, the generation not timed)" % [
		times.size(), times[times.size() / 2] if not times.is_empty() else 0.0, times[-1] if not times.is_empty() else 0.0])
	if GameState.game_event.is_connected(pr.push):
		GameState.game_event.disconnect(pr.push)
	b.queue_free()
	await tree.process_frame


## The six heroes on floor squares of `room`, around its centre.
static func _place_party(d: DungeonGenerator, room: Dictionary) -> void:
	var free: Array = _floor_squares(d, room)
	var c: Vector2i = room["center"]
	free.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(c) < b.distance_squared_to(c))
	var i := 0
	for id in GameState.player_order:
		while i < free.size() and GameState.monster_at(free[i]) != "":
			i += 1
		if i < free.size():
			GameState.players[id]["pos"] = free[i]   # a bench, not a game: no input needed
			i += 1


## Sleeping creatures in the rooms around the party until about FIGURES figures stand in `view`.
static func _fill_view(d: DungeonGenerator, room: Dictionary, view: Rect2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var near: Array = []
	for r in d.rooms:
		if view.grow(4).has_point(r["center"]):
			near.append(r)
	if near.is_empty():
		near.append(room)
	var keys := ["goblin", "skeleton", "giant_rat"]
	for k in 400:
		var in_view := GameState.players.size()
		for id in GameState.monsters:
			if view.has_point(GameState.monsters[id]["pos"]):
				in_view += 1
		if in_view >= FIGURES:
			break
		GameState._spawn_monster(keys[k % keys.size()], near[k % near.size()], rng, false)


static func _floor_squares(d: DungeonGenerator, room: Dictionary) -> Array:
	var out: Array = []
	var r: Rect2i = room["rect"]
	for x in range(r.position.x, r.end.x):
		for y in range(r.position.y, r.end.y):
			var p := Vector2i(x, y)
			if d.get_tile(p) == DungeonGenerator.Tile.FLOOR:
				out.append(p)
	return out


## The path preview to a far square and the aiming overlay at the creatures in sight.
static func _overlays(b: BoardView, hero_id: String) -> void:
	var hero: Dictionary = GameState.players[hero_id]
	var mc := MouseController.new(func(_i): pass, b.shows_creature)
	var goal: Vector2i = hero["pos"] + Vector2i(6, 3)
	var best := goal
	for p in GameState.dungeon.revealed:
		if GameState.dungeon.get_tile(p) == DungeonGenerator.Tile.FLOOR and p.distance_squared_to(goal) < best.distance_squared_to(goal):
			best = p
	b.path_preview = mc.plan(hero_id, best)
	var targets: Array = []
	for id in GameState.monsters:
		var p: Vector2i = GameState.monsters[id]["pos"]
		if p.distance_squared_to(hero["pos"]) <= 144:
			targets.append(p)
	var t := {"actor": hero_id, "origin": hero["pos"], "normal": 6, "long": 12, "kind": "weapon", "targets": targets}
	if not targets.is_empty():
		t["selected"] = targets[0]
		t["mode"] = 0
		t["cover"] = 2
	b.targeting = t


## Waits until the camera stops moving (as the smoke bot does), at most 3 s.
static func _settle_camera(b: BoardView, tree: SceneTree) -> void:
	var last := b.camera_focus()
	var until := Time.get_ticks_msec() + 3000
	var still := 0
	while Time.get_ticks_msec() < until and still < 10:
		await tree.process_frame
		var now := b.camera_focus()
		still = still + 1 if now.distance_to(last) < 0.25 / BoardView.TILE else 0
		last = now


static func _measure(tree: SceneTree, vp: Viewport) -> Dictionary:
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	for i in WARM_FRAMES:
		await tree.process_frame
	var times: Array = []
	var last := Time.get_ticks_usec()
	var cpu := 0.0
	var calls := 0
	var objects := 0
	for i in MEASURE_FRAMES:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid())
		calls = maxi(calls, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		objects = maxi(objects, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
	times.sort()
	var sum := 0.0
	for x in times:
		sum += x
	return {"p95": times[int(times.size() * 0.95)], "avg": sum / times.size(), "cpu": cpu / MEASURE_FRAMES, "draw_calls": calls, "objects": objects}


## The most lights (omni and spot, visible, with energy) whose range touches one mesh chunk of the
## board (a MultiMeshInstance3D or MeshInstance3D), and one other figure (a Sprite3D...).
static func _lights_per_object(b: BoardView, tree: SceneTree) -> Dictionary:
	var lights: Array = []
	for l in tree.root.find_children("*", "Light3D", true, false):
		if (l is OmniLight3D or l is SpotLight3D) and (l as Light3D).is_visible_in_tree() and (l as Light3D).light_energy > 0.0:
			lights.append(l)
	var most_chunk := 0
	var most_figure := 0
	var chunks := 0
	for g in b.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if not gi.is_visible_in_tree():
			continue
		var box: AABB = gi.global_transform * gi.get_aabb()
		var n := 0
		for l in lights:
			var r: float = (l as OmniLight3D).omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range
			var at: Vector3 = (l as Node3D).global_position
			var closest := Vector3(clampf(at.x, box.position.x, box.end.x), clampf(at.y, box.position.y, box.end.y), clampf(at.z, box.position.z, box.end.z))
			if closest.distance_to(at) <= r:
				n += 1
		if gi is MultiMeshInstance3D or gi is MeshInstance3D:
			chunks += 1
			most_chunk = maxi(most_chunk, n)
		else:
			most_figure = maxi(most_figure, n)
	return {"chunks": most_chunk, "figures": most_figure, "lights": lights.size(), "chunk_count": chunks}


static func _ms(start_usec: int) -> float:
	return (Time.get_ticks_usec() - start_usec) / 1000.0
