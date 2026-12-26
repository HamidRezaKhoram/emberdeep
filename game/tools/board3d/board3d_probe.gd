extends Node
## 0.13.0 T1's probe of the 2.5D board (not part of the game; export_presets.cfg excludes
## tools/*): the real main scene with a local game, switched live to Board3D
## (main.set_board(Board3D.new())), pictures of it, and the renderer's own numbers (draw
## calls, objects, frame times) in the bench's 300-room level. Needs a window (xvfb-run on a
## server: the headless renderer draws nothing):
##
##   xvfb-run -a .tools/godot --path game --resolution 1280x720 res://tools/board3d/board3d_probe.tscn -- --out=$PWD/build/board3d
##
## Writes room_start.png, room_zoom1/3.png, door_open.png, topdown_start.png (the same game in
## the top-down board, for comparison), level_300.png and results.json in --out, prints a
## `BOARD3D ...` line per measurement and quits.

const MEASURE_FRAMES := 180
var out_dir := ""
var results := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path("user://board3d_probe")
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	results["renderer"] = RenderingServer.get_current_rendering_method()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	add_child(main)
	await _frames(4)
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 4
	main._start_local()
	await _frames(30)
	await _shot("topdown_start")
	results["topdown_start"] = await _measure("topdown_start", null)
	main.set_board(Board3D.new())
	await _frames(40)
	await _shot("room_start")
	var b: Board3D = main.board

	results["start"] = await _measure("start", b)
	for z in [1.0, 3.0]:
		b.zoom_level = z
		b._zoomed_by_hand = true
		await _frames(40)
		await _shot("room_zoom%d" % int(z))
	b.reset_zoom()
	await _frames(30)
	# open the nearest door by the rules' own intent path is the game's; here just the map
	var d: DungeonGenerator = GameState.dungeon
	if not d.doors.is_empty():
		var keys: Array = d.doors.keys()
		keys.sort()
		d.open_door(keys[0])
		b.refresh()
		await _frames(20)
		await _shot("door_open")
	# the bench's 300-room level, heroes spread round the middle
	while d.rooms.size() < 300 and not d.doors.is_empty():
		var keys: Array = d.doors.keys()
		keys.sort()
		var room := d.open_door(keys[0])
		if not room.is_empty():
			GameState._populate_room(room)
	var t0 := Time.get_ticks_usec()
	b.refresh()
	var build_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var spot: Vector2i = d.rooms[d.rooms.size() / 2]["center"]
	var k := 0
	for id in GameState.player_order:
		GameState.players[id]["pos"] = spot + Vector2i(k % 2, k / 2)
		k += 1
	b.presenter.mark_stale()
	b.refresh()
	await _frames(60)
	await _shot("level_300")
	var r := await _measure("level_300", b)
	r["build_ms"] = build_ms
	r["nodes"] = b.node_count()
	r["chunks"] = b.meshes.chunks.size()
	r["quads"] = b.meshes.quad_count()
	r["in_view"] = b.drawn_in_view()
	results["level_300"] = r
	print("BOARD3D level_300 build_ms=%.1f nodes=%d chunks=%d quads=%d in_view=%s" % [build_ms, r["nodes"], r["chunks"], r["quads"], r["in_view"]])
	var f := FileAccess.open(out_dir.path_join("results.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(results, "  "))
	f.close()
	print("BOARD3D done dir=%s" % out_dir)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))


func _measure(label: String, b) -> Dictionary:
	await _frames(20)
	var times: Array = []
	var last := Time.get_ticks_usec()
	var vp := get_viewport().get_viewport_rid()
	var cpu := 0.0
	for i in MEASURE_FRAMES:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
	times.sort()
	var sum := 0.0
	for t in times:
		sum += t
	var r := {"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"frame_avg_ms": sum / times.size(), "frame_p95_ms": times[int(times.size() * 0.95)], "cpu_render_ms": cpu / MEASURE_FRAMES,
		"estimate": b.drawn_in_view() if b != null else {}}
	print("BOARD3D %s draw_calls=%d objects=%d frame_avg_ms=%.2f frame_p95_ms=%.2f cpu_render_ms=%.2f estimate=%s" % [label, r["draw_calls"], r["objects"], r["frame_avg_ms"], r["frame_p95_ms"], r["cpu_render_ms"], r["estimate"]])
	return r
