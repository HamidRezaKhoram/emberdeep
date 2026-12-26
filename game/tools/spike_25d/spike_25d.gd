extends Node
## 0.13.0 T0's spike for the 2.5D view (DESIGN_NOTES 9.8, ROADMAP 0.13.0): not part of the game
## and not exported (export_presets.cfg excludes tools/*). It answers, in the Compatibility
## renderer the game uses, what a 3D board with an orthographic camera and 2D sprites costs:
##
## 1. One room of 12x10 squares (floors and wall tops from the square tile PNGs, standing wall
##    faces from the wall's colour, a door and two pillars), six torch OmniLight3Ds, 40
##    billboard Sprite3D tokens from the creature PNGs, under an orthographic Camera3D at yaw 0
##    and pitch 50, 55 and 60 degrees (and yaw 45 at 55 for comparison): a PNG of each, then
##    draw calls, objects and frame times (average, p95) per variant: a node per square or a
##    MultiMesh per texture (chunked), torches with and without shadows, lit or unlit tokens.
## 2. The bench's 300-room dungeon (seed 4242, the doors opened in order as tests/bench.gd does):
##    every revealed square built as chunked MultiMeshes, timed; one door opening rebuilt
##    (only the chunks its squares touch), timed; the nodes; and the draw calls and frame
##    time of a view over it with six hero torches and the biome's fixed lights.
##
## Run it (a window: xvfb-run on a server):
##   xvfb-run -a .tools/godot --path game --resolution 1280x720 res://tools/spike_25d/spike_25d.tscn -- --out=$PWD/build/spike
## It writes pitch_50.png, pitch_55.png, pitch_60.png, yaw45_pitch_55.png, variant shots and
## results.json in --out, prints one `SPIKE ...` line per measurement, and quits.

const PX := 32.0                   # art pixels per square
const ZOOM := 2.0                  # screen pixels per art pixel (BoardView.zoom_level's meaning)
const FACE_PX := 48.0              # a wall face's art height (tiles/wall_face.png is 32x48)
const TOKEN_PX := Vector2(32, 32)  # today's creature PNGs (standing tokens will be 32x48)
var CHUNK := 16                    # squares per MultiMesh chunk side (lights per object stay low); --chunk=N
const WALL_COLOR := Color("6b6276")
const TORCH := Color(1.0, 0.72, 0.42)
const TORCH_RANGE := 4.5
const MEASURE_FRAMES := 240
const WARM_FRAMES := 30

var out_dir := ""
var level_only := false
var results := {"room": [], "level": {}}
var _tex := {}
var _mats := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--chunk="):
			CHUNK = maxi(2, a.substr(8).to_int())
		elif a == "--level-only":
			level_only = true
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path("user://spike_25d")
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	results["renderer"] = RenderingServer.get_current_rendering_method()
	results["adapter"] = "%s / %s" % [RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name()]
	results["window"] = get_viewport().get_visible_rect().size
	results["max_lights_per_object"] = ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object", 8)
	print("SPIKE renderer=%s adapter=%s window=%s" % [results["renderer"], results["adapter"], results["window"]])
	if not level_only:
		await _room_variants()
	await _level()
	var f := FileAccess.open(out_dir.path_join("results.json" if not level_only else "results_chunk%d.json" % CHUNK), FileAccess.WRITE)
	f.store_string(JSON.stringify(results, "  "))
	f.close()
	print("SPIKE done dir=%s" % out_dir)
	get_tree().quit()


# --- one room ------------------------------------------------------------------------------

func _room_variants() -> void:
	var variants := [
		{"name": "pitch_50", "pitch": 50.0, "yaw": 0.0, "multimesh": true, "shadows": false, "shaded": true, "shot": true},
		{"name": "pitch_55", "pitch": 55.0, "yaw": 0.0, "multimesh": true, "shadows": false, "shaded": true, "shot": true},
		{"name": "pitch_60", "pitch": 60.0, "yaw": 0.0, "multimesh": true, "shadows": false, "shaded": true, "shot": true},
		{"name": "yaw45_pitch_55", "pitch": 55.0, "yaw": 45.0, "multimesh": true, "shadows": false, "shaded": true, "shot": true},
		{"name": "pernode_55", "pitch": 55.0, "yaw": 0.0, "multimesh": false, "shadows": false, "shaded": true},
		{"name": "shadows_55", "pitch": 55.0, "yaw": 0.0, "multimesh": true, "shadows": true, "shaded": true, "shot": true},
		{"name": "pernode_shadows_55", "pitch": 55.0, "yaw": 0.0, "multimesh": false, "shadows": true, "shaded": true},
		{"name": "unlit_tokens_55", "pitch": 55.0, "yaw": 0.0, "multimesh": true, "shadows": false, "shaded": false},
		{"name": "no_lights_55", "pitch": 55.0, "yaw": 0.0, "multimesh": true, "shadows": false, "shaded": true, "lights": 0},
	]
	for v in variants:
		var root := Node3D.new()
		add_child(root)
		var nodes_before := get_tree().get_node_count()
		_build_room(root, v)
		var cam := _camera(root, Vector3(5.5, 0, 3.6), float(v["pitch"]), float(v["yaw"]))
		var r := await _measure(str(v["name"]))
		r["nodes"] = get_tree().get_node_count() - nodes_before
		r.merge(v)
		results["room"].append(r)
		print("SPIKE room %s draw_calls=%d objects=%d primitives=%d frame_avg_ms=%.2f frame_p95_ms=%.2f cpu_render_ms=%.2f gpu_render_ms=%.2f nodes=%d" % [
			v["name"], r["draw_calls"], r["objects"], r["primitives"], r["frame_avg_ms"], r["frame_p95_ms"], r["cpu_render_ms"], r["gpu_render_ms"], r["nodes"]])
		if v.get("shot", false):
			get_viewport().get_texture().get_image().save_png(out_dir.path_join(str(v["name"]) + ".png"))
		cam.queue_free()
		root.queue_free()
		await get_tree().process_frame


## The room: floor x 0..11, y 0..9, walls round it, a door in the south wall, two pillars.
func _room_tiles() -> Dictionary:
	var t := {}
	for x in range(-1, 13):
		for y in range(-1, 11):
			var inside := x >= 0 and x <= 11 and y >= 0 and y <= 9
			t[Vector2i(x, y)] = DungeonGenerator.Tile.FLOOR if inside else DungeonGenerator.Tile.WALL
	t[Vector2i(3, 3)] = DungeonGenerator.Tile.WALL
	t[Vector2i(8, 6)] = DungeonGenerator.Tile.WALL
	t[Vector2i(5, 10)] = DungeonGenerator.Tile.DOOR_OPEN
	return t


func _build_room(root: Node3D, v: Dictionary) -> void:
	var tiles := _room_tiles()
	var wall_h := wall_height(float(v["pitch"]))
	if v["multimesh"]:
		_build_multimesh(root, tiles, wall_h, func(p): return tiles.get(p, -1))
	else:
		_build_pernode(root, tiles, wall_h)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.055, 0.043, 0.035)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.32, 0.3, 0.36)
	e.ambient_light_energy = 0.55
	env.environment = e
	root.add_child(env)
	var spots := [Vector2(1, 1), Vector2(10, 1), Vector2(1, 8), Vector2(10, 8), Vector2(5.5, 4.5), Vector2(6, 9)]
	for i in int(v.get("lights", 6)):
		root.add_child(_torch(Vector3(spots[i].x, 1.1, spots[i].y), v["shadows"]))
	var keys: Array = []
	for f in DirAccess.get_files_at("res://art/monsters"):
		if f.ends_with(".png"):
			keys.append("res://art/monsters/" + f)
	var n := 0
	for y in range(0, 10):
		for x in range(0, 12):
			if n >= 40 or tiles[Vector2i(x, y)] != DungeonGenerator.Tile.FLOOR or (x + y * 3) % 3 == 0:
				continue
			root.add_child(_token(load(keys[n % keys.size()]), Vector3(x, 0, y), float(v["pitch"]), v["shaded"]))
			n += 1


## How tall a wall stands (squares) so its 48 px face shows as 48 whole screen pixels per 32 of
## width at this pitch: an upright quad of height h is drawn h * cos(pitch) high.
static func wall_height(pitch: float) -> float:
	return FACE_PX / PX / cos(deg_to_rad(pitch))


func _texture(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex[path]


func _material(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	match key:
		"face":
			var face := _texture("res://art/tiles/wall_face.png")
			if face:
				m.albedo_texture = face
			else:
				m.albedo_color = WALL_COLOR.darkened(0.25)   # no face art: the wall's colour, a shade darker
		"face_side":
			m.albedo_color = WALL_COLOR.darkened(0.4)
		_:
			m.albedo_texture = _texture("res://art/tiles/%s.png" % key)
	_mats[key] = m
	return m


## The floor-ish art for a square: floor variants, the wall's top, the open door.
func _top_key(t: int, p: Vector2i) -> String:
	match t:
		DungeonGenerator.Tile.FLOOR:
			return ["floor", "floor_2", "floor_3"][posmod(p.x * 7 + p.y * 13, 3)]
		DungeonGenerator.Tile.WALL, DungeonGenerator.Tile.DOOR_SECRET:
			return "wall"
		DungeonGenerator.Tile.STAIRS_DOWN:
			return "stairs_down"
		DungeonGenerator.Tile.RUBBLE:
			return "rubble"
		DungeonGenerator.Tile.DOOR_UNEXPLORED, DungeonGenerator.Tile.DOOR_LOCKED, DungeonGenerator.Tile.DOOR_TRAPPED:
			return "door_closed"
	return "door_open"


static func _stands(t: int) -> bool:
	return t in [DungeonGenerator.Tile.WALL, DungeonGenerator.Tile.DOOR_SECRET, DungeonGenerator.Tile.DOOR_UNEXPLORED,
		DungeonGenerator.Tile.DOOR_LOCKED, DungeonGenerator.Tile.DOOR_TRAPPED]


## The quads of square p: [material key, Transform3D] each. Floors at y 0; a standing square's
## top at wall_h and its faces toward every neighbour that doesn't stand (or isn't known). Square (x, y) is
## centred on (x, 0, y).
func _quads(p: Vector2i, t: int, wall_h: float, tile_of: Callable) -> Array:
	var out: Array = []
	var c := Vector3(p.x, 0, p.y)
	if not _stands(t):
		out.append([_top_key(t, p), Transform3D(Basis(), c)])
		return out
	out.append([_top_key(t, p), Transform3D(Basis(), c + Vector3(0, wall_h, 0))])
	# QuadMesh faces +Z; each face is that quad turned to face its open neighbour
	for side in [[Vector2i(0, 1), 0.0, "face"], [Vector2i(1, 0), PI / 2, "face_side"], [Vector2i(-1, 0), -PI / 2, "face_side"], [Vector2i(0, -1), PI, "face_side"]]:
		var n: int = tile_of.call(p + side[0])
		if n >= 0 and _stands(n):
			continue   # faces toward the unknown stay: the outer walls stand against the dark
		var b := Basis(Vector3.UP, side[1]).scaled(Vector3(1, wall_h, 1))
		out.append([side[2], Transform3D(b, c + Vector3(side[0].x * 0.5, wall_h * 0.5, side[0].y * 0.5))])
	return out


func _floor_mesh() -> PlaneMesh:
	var m := PlaneMesh.new()
	m.size = Vector2(1, 1)
	return m


func _face_mesh() -> QuadMesh:
	var m := QuadMesh.new()
	m.size = Vector2(1, 1)
	return m


func _build_pernode(root: Node3D, tiles: Dictionary, wall_h: float) -> void:
	var plane := _floor_mesh()
	var quad := _face_mesh()
	for p in tiles:
		for q in _quads(p, tiles[p], wall_h, func(n): return tiles.get(n, -1)):
			var mi := MeshInstance3D.new()
			mi.mesh = quad if str(q[0]).begins_with("face") else plane
			mi.material_override = _material(q[0])
			mi.transform = q[1]
			root.add_child(mi)


## One MultiMeshInstance3D per material per CHUNK x CHUNK block of squares. Returns the nodes
## by chunk ({Vector2i chunk: [nodes]}) so a door opening rebuilds only its chunks.
func _build_multimesh(root: Node3D, tiles: Dictionary, wall_h: float, tile_of: Callable, only_chunks: Dictionary = {}) -> Dictionary:
	var by_chunk := {}   # chunk -> {material key: [Transform3D]}
	for p in tiles:
		var ch := Vector2i(floori(float(p.x) / CHUNK), floori(float(p.y) / CHUNK))
		if not only_chunks.is_empty() and not only_chunks.has(ch):
			continue
		if not by_chunk.has(ch):
			by_chunk[ch] = {}
		for q in _quads(p, tiles[p], wall_h, tile_of):
			if not by_chunk[ch].has(q[0]):
				by_chunk[ch][q[0]] = []
			by_chunk[ch][q[0]].append(q[1])
	var nodes := {}
	var plane := _floor_mesh()
	var quad := _face_mesh()
	for ch in by_chunk:
		nodes[ch] = []
		for key in by_chunk[ch]:
			var list: Array = by_chunk[ch][key]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = quad if str(key).begins_with("face") else plane
			mm.instance_count = list.size()
			for i in list.size():
				mm.set_instance_transform(i, list[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = _material(key)
			root.add_child(mmi)
			nodes[ch].append(mmi)
	return nodes


func _torch(at: Vector3, shadows: bool) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = TORCH
	l.light_energy = 1.6
	l.omni_range = TORCH_RANGE
	l.omni_attenuation = 1.2
	l.shadow_enabled = shadows
	return l


## A token standing on its square: a Y-billboard, its feet at the square's centre, nearest
## filtered, scaled up by 1 / cos(pitch) so its art shows as whole screen pixels.
func _token(tex: Texture2D, at: Vector3, pitch: float, shaded: bool) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = 1.0 / PX
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.shaded = shaded
	s.centered = true
	s.offset = Vector2(0, tex.get_height() / 2.0)   # the feet on the square
	s.position = at
	s.scale = Vector3(1, 1.0 / cos(deg_to_rad(pitch)), 1)
	return s


## An orthographic camera on `target` at `pitch` down and `yaw` round, a square TILE * ZOOM
## screen pixels wide.
func _camera(root: Node3D, target: Vector3, pitch: float, yaw: float) -> Camera3D:
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = get_viewport().get_visible_rect().size.y / (PX * ZOOM)
	cam.near = 0.05
	cam.far = 200.0
	root.add_child(cam)
	var p := deg_to_rad(pitch)
	var y := deg_to_rad(yaw)
	cam.position = target + Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * 40.0
	cam.look_at(target, Vector3.UP)
	cam.make_current()
	return cam


func _measure(label: String) -> Dictionary:
	for i in WARM_FRAMES:
		await get_tree().process_frame
	var times: Array = []
	var last := Time.get_ticks_usec()
	var cpu := 0.0
	var gpu := 0.0
	var vp := get_viewport().get_viewport_rid()
	for i in MEASURE_FRAMES:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	times.sort()
	var sum := 0.0
	for t in times:
		sum += t
	return {"label": label,
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"frame_avg_ms": sum / times.size(), "frame_p95_ms": times[int(times.size() * 0.95)],
		"cpu_render_ms": cpu / MEASURE_FRAMES, "gpu_render_ms": gpu / MEASURE_FRAMES}


# --- the bench's 300-room dungeon -------------------------------------------------------------

func _level() -> void:
	GameState.new_game(4242, ["Ann", "Bob"], 1)
	var d: DungeonGenerator = GameState.dungeon
	while d.rooms.size() < 300 and not d.doors.is_empty():
		var keys: Array = d.doors.keys()
		keys.sort()
		d.open_door(keys[0])
	var changed: Array[Vector2i] = []
	d.take_changes(changed)
	var tile_of := func(p: Vector2i) -> int: return d.get_tile(p) if d.revealed.has(p) else -1
	var pitch := 55.0
	var wall_h := wall_height(pitch)
	var root := Node3D.new()
	add_child(root)
	var tiles := {}
	for p in d.revealed:
		tiles[p] = d.get_tile(p)
	var nodes_before := get_tree().get_node_count()
	var t0 := Time.get_ticks_usec()
	var chunks := _build_multimesh(root, tiles, wall_h, tile_of)
	var build_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var nodes := get_tree().get_node_count() - nodes_before
	var quads := 0
	for p in tiles:
		quads += _quads(p, tiles[p], wall_h, tile_of).size()
	# one door opening: the squares it changed and their neighbours, their chunks rebuilt
	var door_ms: Array = []
	for k in 10:
		var keys: Array = d.doors.keys()
		keys.sort()
		d.open_door(keys[0])
		var t1 := Time.get_ticks_usec()
		changed.clear()
		d.take_changes(changed)
		var touched := {}
		for p in changed:
			for dp in [Vector2i.ZERO, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				var q: Vector2i = p + dp
				touched[Vector2i(floori(float(q.x) / CHUNK), floori(float(q.y) / CHUNK))] = true
		for ch in touched:
			for n in chunks.get(ch, []):
				n.queue_free()
			chunks.erase(ch)
		var sub := {}
		for ch in touched:   # only the touched chunks' squares: the cost doesn't grow with the map
			for x in range(ch.x * CHUNK, ch.x * CHUNK + CHUNK):
				for y in range(ch.y * CHUNK, ch.y * CHUNK + CHUNK):
					if d.revealed.has(Vector2i(x, y)):
						sub[Vector2i(x, y)] = d.get_tile(Vector2i(x, y))
		var rebuilt := _build_multimesh(root, sub, wall_h, tile_of, touched)
		chunks.merge(rebuilt, true)
		door_ms.append((Time.get_ticks_usec() - t1) / 1000.0)
	door_ms.sort()
	# a view over the middle of it: six hero torches and a fixed light every few rooms in view
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.055, 0.043, 0.035)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.32, 0.3, 0.36)
	e.ambient_light_energy = 0.55
	env.environment = e
	root.add_child(env)
	var spot: Vector2i = d.rooms[d.rooms.size() / 2]["center"]
	for k in 6:
		root.add_child(_torch(Vector3(spot.x + (k % 3) - 1, 1.1, spot.y + k / 3), false))
	var fixed := 0
	for r in d.rooms:
		var c: Vector2i = r["center"]
		if absi(c.x - spot.x) < 20 and absi(c.y - spot.y) < 14 and fixed < 6:
			root.add_child(_torch(Vector3(c.x, 1.6, c.y), false))
			fixed += 1
	var keys2: Array = []
	for f in DirAccess.get_files_at("res://art/monsters"):
		if f.ends_with(".png"):
			keys2.append("res://art/monsters/" + f)
	var tokens := 0
	for p in d.revealed:
		if tokens >= 40:
			break
		if d.get_tile(p) == DungeonGenerator.Tile.FLOOR and absi(p.x - spot.x) < 12 and absi(p.y - spot.y) < 7 and (p.x + p.y) % 4 == 0:
			root.add_child(_token(load(keys2[tokens % keys2.size()]), Vector3(p.x, 0, p.y), pitch, true))
			tokens += 1
	var cam := _camera(root, Vector3(spot.x, 0, spot.y), pitch, 0.0)
	var r := await _measure("level_300")
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("level_300_pitch_55.png"))
	results["level"] = {"chunk": CHUNK, "rooms": d.rooms.size(), "revealed": d.revealed.size(), "quads": quads, "chunks": chunks.size(),
		"nodes": nodes, "build_ms": build_ms, "door_rebuild_ms_median": door_ms[door_ms.size() / 2], "door_rebuild_ms_max": door_ms[-1],
		"lights_in_view": 6 + fixed, "tokens": tokens, "view": r}
	print("SPIKE level chunk=%d rooms=%d revealed=%d quads=%d chunks=%d nodes=%d build_ms=%.1f door_ms_median=%.2f door_ms_max=%.2f draw_calls=%d objects=%d frame_avg_ms=%.2f frame_p95_ms=%.2f lights=%d tokens=%d" % [
		CHUNK, d.rooms.size(), d.revealed.size(), quads, chunks.size(), nodes, build_ms, door_ms[door_ms.size() / 2], door_ms[-1],
		r["draw_calls"], r["objects"], r["frame_avg_ms"], r["frame_p95_ms"], 6 + fixed, tokens])
	cam.queue_free()
	root.queue_free()
	await get_tree().process_frame
