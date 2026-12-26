extends Node
## 0.13.0 T3's render check for light and fog (not part of run-tests.sh: it needs a real GPU
## context, so it runs in a window, under xvfb on a server):
##
##   xvfb-run -a .tools/godot --path game --resolution 1280x720 res://tests/light_3d_render_check.tscn -- --out=$PWD/build/light3d
##
## On the STUB board (tests/light_stub_board_3d.gd, the shader calling fog.gdshaderinc as T1's
## board.gdshader must), for each set-up (a world and biome, the party moved round the explored
## rooms): renders the board in the stub shader's id mode, where every pixel is painted with the
## square fog.gdshaderinc gives its fragment and the class that square's texel reads as, and
## checks every 2nd pixel against the top-down view's own sets (Lighting.classify over
## Lighting.visible_from, which LightOverlay draws): the GPU's fog is the same squares. Then
## renders the real look and saves a PNG of it (and one with the fog off), checks no chunk is
## touched by more than 8 lights and none casts a shadow, prints `LIGHT3D ...` lines and exits 1 on
## any mismatch.

const STUB := preload("res://tests/light_stub_board_3d.gd")
const ZOOM_PX := 64.0      # a square 64 px wide: zoom 2
const STEP := 2            # check every 2nd pixel each way
const LOOK_TOLERANCE := 14.0

var out_dir := ""
var board
var failures := 0
var checked := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path("user://light3d")
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.debug_enabled = true
	var setups := [
		{"world": "classic", "biome": "cellars", "seed": 4242},
		{"world": "classic", "biome": "overgrown", "seed": 4243},
		{"world": "classic", "biome": "mines", "seed": 4244},
		{"world": "classic", "biome": "crypt", "seed": 4245},
		{"world": "classic", "biome": "fungal_deep", "seed": 4246},
	]
	print("LIGHT3D renderer=%s adapter=%s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name()])
	for s in setups:
		await _setup(s)
	print("LIGHT3D done checked=%d mismatches=%d dir=%s" % [checked, failures, out_dir])
	get_tree().quit(1 if failures > 0 else 0)


func _setup(s: Dictionary) -> void:
	GameState.new_game(int(s["seed"]), ["Ann", "Bob", "Cid", "Dee"], 1)
	var actor: String = GameState.player_order[0]
	if s["biome"] != "cellars":
		GameState.handle_intent(1, {"type": "debug", "op": "jump_biome", "world": s["world"], "biome": s["biome"], "actor": actor})
	GameState.handle_intent(1, {"type": "debug", "op": "reveal", "rooms": 4, "actor": GameState.player_order[0]})
	var d: DungeonGenerator = GameState.dungeon
	if board != null:
		board.queue_free()
		await get_tree().process_frame
	board = STUB.new()
	add_child(board)
	board.level_biome = BiomeLook.level_biome(d, GameState.setting_id)
	board.build(d)
	# the party in turn in each explored room's middle (and the start), spread round it
	var spots: Array = []
	for r in d.rooms:
		spots.append(r["center"])
	for k in mini(spots.size(), 4):
		var c: Vector2i = spots[k]
		var i := 0
		for id in GameState.player_order:
			var p: Vector2i = c + [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)][i % 4]
			if not d.is_walkable(p):
				p = c
			GameState.players[id]["pos"] = p
			i += 1
		board.presenter.mark_stale()
		board.refresh()
		board.update_light(0.016)
		board.look_at_point(Vector2(c), ZOOM_PX)
		var label := "%s_%d" % [s["biome"], k]
		var ids: Dictionary = await _check_ids(d, label)
		var look := await _shot(s["biome"] if k == 0 else "")
		board.fog_visible = false
		var bare := await _shot(s["biome"] + "_fog_off" if k == 0 else "")
		board.fog_visible = true
		_check_look(d, label, ids, look, bare)
		_check_lights(label)


func _frames(n: int = 4) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(label: String) -> Image:
	board.stub_mode = 0
	await _frames()
	var img := get_viewport().get_texture().get_image()
	if label != "":
		img.save_png(out_dir.path_join("light3d_%s.png" % label))
		print("LIGHT3D shot %s" % label)
	return img


## Every STEP-th pixel showing a board surface: the square the shader gave it (mod 16, resolved
## against the floor point under the pixel) and its class must be the top-down view's.
## Returns {Vector2i pixel: square} for the checked pixels, for the look check.
func _check_ids(d: DungeonGenerator, label: String) -> Dictionary:
	var ids := {}
	board.stub_mode = 1
	var planes: Array = []
	for bit in 4:
		board.stub_bit = bit
		await _frames()
		var img := get_viewport().get_texture().get_image()
		if OS.get_cmdline_user_args().has("--save-ids"):
			img.save_png(out_dir.path_join("ids_%s_bit%d.png" % [label, bit]))
		planes.append(img)
	var cam: Camera3D = board.camera
	var visible: Dictionary = Lighting.visible_from(d, _eyes(), GameData.balance.sight_tiles)
	var same_sets: bool = visible == board.light.seen
	if not same_sets:
		failures += 1
	var bad := 0
	var n := 0
	var counts := [0, 0, 0, 0]
	var first_bad := ""
	var w: int = planes[0].get_width()
	var h: int = planes[0].get_height()
	for y in range(0, h, STEP):
		for x in range(0, w, STEP):
			if planes[2].get_pixel(x, y).b < 0.5 or planes[3].get_pixel(x, y).b < 0.5:
				continue   # the background: nothing drawn
			var mx := 0
			var my := 0
			for bit in 4:
				var c: Color = planes[bit].get_pixel(x, y)
				if c.r > 0.5:
					mx |= 1 << bit
				if c.g > 0.5:
					my |= 1 << bit
			var cls := (1 if planes[0].get_pixel(x, y).b > 0.5 else 0) | (2 if planes[1].get_pixel(x, y).b > 0.5 else 0)
			var o := cam.project_ray_origin(Vector2(x, y))
			var dir := cam.project_ray_normal(Vector2(x, y))
			var hit := o + dir * (-o.y / dir.y)
			var sq := Vector2i(_resolve(mx, hit.x), _resolve(my, hit.z))
			var want := Lighting.classify(d, sq, visible)
			ids[Vector2i(x, y)] = sq
			counts[cls] += 1
			n += 1
			if want != cls:
				bad += 1
				if first_bad == "":
					first_bad = "pixel %d,%d square %s shader %d rules %d" % [x, y, sq, cls, want]
	checked += n
	failures += bad
	print("LIGHT3D ids %s pixels=%d seen=%d remembered=%d unexplored=%d mismatches=%d seen_set_same=%s %s" % [label, n, counts[2], counts[1], counts[0], bad, same_sets, first_bad])
	return ids


## The look: at the middle of each floor square no light reaches (every remembered square, and
## seen squares past the torches), the 3D pixel is the top-down blend of the same surface with
## the top-down overlay's own colour for that square (Lighting.paint, as LightOverlay draws it):
## fog-off pixel * (1 - a) + overlay * a, within LOOK_TOLERANCE of 255 per channel. (The
## Compatibility renderer's output crushes the darkest values a little: under llvmpipe a 0.1
## comes out 22 of 255, a 0.04 as 4, so remembered squares read up to about 10 darker than the
## top-down blend (12.6 at worst, the fungal deep); mid tones come out exact.)
func _check_look(d: DungeonGenerator, label: String, ids: Dictionary, look: Image, bare: Image) -> void:
	var cam: Camera3D = board.camera
	var lights: Array = board.light.lit_lights()
	var sight := int(GameData.balance.sight_tiles)
	var seen: Dictionary = board.light.seen
	var n := [0, 0]
	var worst := 0.0
	var worst_seen := 0.0
	var bad := 0
	var done := {}
	for sq in seen.keys() + d.revealed.keys():
		var p: Vector2i = sq
		if done.has(p) or d.get_tile(p) != DungeonGenerator.Tile.FLOOR:
			continue
		done[p] = true
		var lit := false
		for l in lights:
			var at: Vector3 = l["at"]
			if Vector2(at.x, at.z).distance_to(Vector2(p)) < float(l["range"]) + 1.0:
				lit = true
				break
		if lit:
			continue
		var px := cam.unproject_position(Vector3(p.x, 0, p.y))
		var pi := Vector2i(int(px.x) / STEP * STEP, int(px.y) / STEP * STEP)
		if ids.get(pi, Vector2i(-99999, -99999)) != p:
			continue   # off screen, or a wall stands in front of the square's middle
		var ov := Lighting.paint(d, Rect2i(p, Vector2i.ONE), seen, board.light._points, sight, board.light.remembered_color)
		var a := ov[3] / 255.0
		var f := bare.get_pixel(pi.x, pi.y)
		var got := look.get_pixel(pi.x, pi.y)
		var want := Color(f.r * (1 - a) + ov[0] / 255.0 * a, f.g * (1 - a) + ov[1] / 255.0 * a, f.b * (1 - a) + ov[2] / 255.0 * a)
		var err := maxf(absf(got.r - want.r), maxf(absf(got.g - want.g), absf(got.b - want.b))) * 255.0
		if seen.has(p):
			worst_seen = maxf(worst_seen, err)
		else:
			worst = maxf(worst, err)
		n[1 if seen.has(p) else 0] += 1
		if err > LOOK_TOLERANCE:
			if bad == 0:
				print("LIGHT3D look first square %s got %s want %s bare %s overlay %s" % [p, got.to_html(false), want.to_html(false), f.to_html(false), ov])
			bad += 1
	failures += bad
	print("LIGHT3D look %s remembered_squares=%d worst_diff=%.1f unlit_seen_squares=%d worst_diff=%.1f over_tolerance=%d" % [label, n[0], worst, n[1], worst_seen, bad])


## The whole number x with x mod 16 == m nearest `near` (the floor point under the pixel: a wall
## hides at most two squares, so the right one is within 8).
static func _resolve(m: int, near: float) -> int:
	var base := floori(near) - posmod(floori(near), 16) + m
	var best := base
	for k in [base - 16, base + 16]:
		if absf(k - near) < absf(best - near):
			best = k
	return best


func _eyes() -> Array:
	var out: Array = []
	for id in GameState.player_order:
		var h: Dictionary = GameState.players[id]
		if not h.get("dead", false):
			out.append(Vector2i(h["pos"]))
	return out


func _check_lights(label: String) -> void:
	var counts: Dictionary = board.light.lights_per_chunk()
	var most := 0
	for ch in counts:
		most = maxi(most, int(counts[ch]))
	var shadows := 0
	for l in board.light.lit_lights():
		if l["shadow"]:
			shadows += 1
	if most > BoardLight3D.MAX_LIGHTS_PER_CHUNK or shadows > 0:
		failures += 1
	print("LIGHT3D lights %s lit=%d most_per_chunk=%d shadows=%d draw_calls=%d" % [label, board.light.lit_lights().size(), most, shadows,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
