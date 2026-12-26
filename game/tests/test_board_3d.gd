class_name Board3DTests
extends RefCounted
## Tests for the 2.5D board (0.13.0 T1, DESIGN_NOTES 9.8, view-contract.md; scripts/view3d/
## board_3d.gd, board_meshes.gd, camera_rig.gd): the whole BoardView contract, made headless
## with .new(); the canvas transform reset and `visible` forwarded to the 3D (the title screen
## shows no dungeon); the Presenter connected once, adopted or not; picking by the floor plane
## (screen_to_tile(tile_to_screen(t)) == t for every visible square, its corners too, at every
## whole zoom step and four window sizes) and points above the floor projected up the screen;
## the token anchors; the camera following the hero; whole pixels (whole zoom steps, a square
## exactly TILE * zoom px wide, a face 48 * zoom px tall, the camera snapped); the meshes (every
## revealed square's quads, chunked, at most three nodes a chunk, a wall's faces only toward
## what doesn't stand and only where the camera sees them, the stairs a step down, fallback
## faces drawn when there is no art); a door opening rebuilding only its chunks; and the live
## swap in main.gd both ways. Run from test_main.gd: await Board3DTests.run(self).

const WINDOWS := [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1920, 1080), Vector2i(1024, 600)]
const ZOOMS := [1.0, 2.0, 3.0, 4.0]
const T := DungeonGenerator.Tile


static func run(t: Node) -> void:
	_test_contract(t)
	await _test_tree(t)
	_test_rig(t)
	_test_meshes(t)
	await _test_round_trip(t)
	await _test_door(t)
	await _test_swap(t)


## A small explored map: a new game with a few doors opened.
static func _map(seed_value: int = 321, doors: int = 6) -> DungeonGenerator:
	GameState.new_game(seed_value, ["Ann", "Bob"], 1)
	var d: DungeonGenerator = GameState.dungeon
	for k in doors:
		if d.doors.is_empty():
			break
		var keys: Array = d.doors.keys()
		keys.sort()
		d.open_door(keys[0])
	return d


static func _connections(pr: Presenter) -> int:
	var n := 0
	for c in GameState.game_event.get_connections():
		if c["callable"] == Callable(pr, "push"):
			n += 1
	return n


static func _test_contract(t: Node) -> void:
	var b := Board3D.new()
	var problems := BoardView.conformance(b)
	t.check(problems.is_empty(), "board 3d: Board3D.new() implements the whole BoardView contract (missing: %s)" % ", ".join(problems))
	t.check(b.world is Node3D and b.rig is Camera3D and b.rig.projection == Camera3D.PROJECTION_ORTHOGONAL and b.overlay is Node2D and b.meshes is BoardMeshes,
		"board 3d: made with .new(), it has its world, its orthographic camera, its screen-space overlay and its meshes")
	if b.parts().is_empty():
		t.check(b.tokens_3d == null and b.light_3d == null and b.overlays_3d == null and b.picking == null and b.occlusion == null,
			"board 3d: alone (no part of T2-T4 in this build) every slot is empty and the plain versions draw")
	else:
		t.check(b.parts().all(func(part): return part.has_method("attach")), "board 3d: every part in its slot has attach(board, world, camera, overlay)")
	b.free()


## In the tree: the canvas transform, visibility, the Presenter's connection.
static func _test_tree(t: Node) -> void:
	_map()
	var vp := t.get_viewport()
	var was_ct := vp.canvas_transform
	vp.canvas_transform = Transform2D(0.0, Vector2(123, 45)).scaled(Vector2(2, 2))   # as MapView's Camera2D leaves it
	var b := Board3D.new()
	b.focus_id = GameState.player_order[0]
	t.add_child(b)
	b.refresh()
	await t._settle()
	t.check(vp.canvas_transform == Transform2D.IDENTITY, "board 3d: its _ready resets the canvas transform (its overlays are in screen space)")
	t.check(_connections(b.presenter) == 1, "board 3d: the Presenter hears GameState once (%d)" % _connections(b.presenter))
	b.visible = false
	t.check(not b.world.visible and not b.rig.current and b.env.environment == null, "board 3d: hidden (menus, the title screen), its 3D world, camera and environment go too")
	b.visible = true
	t.check(b.world.visible and b.rig.current and b.env.environment == b.environment, "board 3d: shown again, they come back")
	# adopted from a top-down board: the same Presenter, still one connection
	var flat: BoardView = load("res://scripts/world/map_view.gd").new()
	t.add_child(flat)
	await t._settle()
	flat.zoom_level = 2.3
	flat._zoomed_by_hand = true   # the player zoomed: carried over, snapped
	var b2 := Board3D.new()
	b2.adopt(flat)
	t.add_child(b2)
	await t._settle()
	t.check(b2.presenter == flat.presenter and _connections(b2.presenter) == 1, "board 3d: adopting a board keeps its Presenter, connected once (%d)" % _connections(b2.presenter))
	t.check(is_equal_approx(b2.zoom_level, 2.0), "board 3d: an adopted 2.3x zoom snaps to the whole step 2 (%.2f)" % b2.zoom_level)
	b2.zoom_by(1.0)
	var z1 := b2.zoom_level
	b2.zoom_by(0.5)
	var z_half := b2.zoom_level
	b2.zoom_by(0.5)
	t.check(is_equal_approx(z1, 3.0) and is_equal_approx(z_half, 3.0) and is_equal_approx(b2.zoom_level, 4.0), "board 3d: the wheel zooms in whole steps (half steps add up)")
	b2.zoom_by(5.0)
	var top := b2.zoom_level
	b2.zoom_by(-9.0)
	t.check(is_equal_approx(top, Board3D.ZOOM_STEPS_MAX) and is_equal_approx(b2.zoom_level, Board3D.ZOOM_STEPS_MIN), "board 3d: zoom stays within 1..4")
	# the overlay: an attached node goes in it, the plain overlays draw
	var ping := Node2D.new()
	b2.attach_overlay(ping)
	var next: Vector2i = GameState.players[GameState.player_order[0]]["pos"] + Vector2i(1, 0)
	b2.path_preview = {"path": [next], "reach": 1, "goal": next, "kind": "move"}
	await t._settle()
	t.check(ping.get_parent() == b2.overlay or (b2.overlays_3d != null and b2.is_ancestor_of(ping)),
		"board 3d: attach_overlay() puts a node in the screen-space overlay (or T4's floor canvas)")
	b2.path_preview = {}
	flat.queue_free()
	b.queue_free()
	b2.queue_free()
	await t._settle()
	vp.canvas_transform = was_ct


static func _test_rig(t: Node) -> void:
	var p := deg_to_rad(CameraRig.PITCH_DEG)
	t.check(is_equal_approx(CameraRig.wall_height(), 1.5 / cos(p)) and is_equal_approx(CameraRig.sprite_scale_y(), 1.0 / cos(p)),
		"camera rig: a wall stands 1.5 / cos(pitch) (a 48 px face shows 48 px), sprites scale 1 / cos(pitch)")
	t.check(CameraRig.back_dir().is_normalized() and is_equal_approx(CameraRig.back_dir().y, sin(p)), "camera rig: the camera looks down at the pitch")
	var b := CameraRig.view_basis()
	var right3 := Vector3(CameraRig.screen_right().x, 0.0, CameraRig.screen_right().y)
	t.check((-b.z).is_equal_approx(-CameraRig.back_dir()) and b.x.is_equal_approx(right3) and b.x.is_equal_approx(Vector3.RIGHT) == (CameraRig.YAW_DEG == 0.0),
		"camera rig: it looks along -back_dir(); screen_right() is the camera's right (east at yaw 0, yaw now %d)" % CameraRig.YAW_DEG)
	var pos := Vector3(3.217, 33.1, 21.9)
	var s := CameraRig.snap(pos, b, 2.0)
	var step := 1.0 / (BoardView.TILE * 2.0)
	t.check(absf(fposmod(s.dot(b.x), step)) < 1e-4 or absf(fposmod(s.dot(b.x), step) - step) < 1e-4, "camera rig: its position snaps to the screen's pixel grid")
	t.check(absf(s.dot(b.z) - pos.dot(b.z)) < 1e-4, "camera rig: snapping never moves it along its view (an orthographic camera shows the same)")
	var r := CameraRig.new()
	r.zoom_shown = 2.0
	var vp := Vector2(1280, 720)
	var inside := r.keep_in_view(Vector2(10, 10), Vector2(11, 10.5), vp)
	var far := Vector2(10, 10) + CameraRig.screen_right() * 30.0   # far to the right on screen
	var outside := r.keep_in_view(Vector2(10, 10), far, vp)
	var moved := outside - Vector2(10, 10)
	t.check(inside == Vector2(10, 10) and moved.dot(CameraRig.screen_right()) > 0.0 and absf(moved.dot(CameraRig.screen_down())) < 1e-4,
		"camera rig: another creature's turn moves the view only when it leaves the middle of the map area (along the screen's axes)")
	r.free()


## The meshes of a map, read through square_quads (the build's own function).
static func _test_meshes(t: Node) -> void:
	var d := _map(321, 8)
	var m := BoardMeshes.new()
	m.build(d)
	var chunks := {}
	for p in d.revealed:
		chunks[BoardMeshes.chunk_of(p)] = true
	var per_chunk_ok := true
	for ch in m.chunks:
		per_chunk_ok = per_chunk_ok and (m.chunks[ch] as Dictionary).size() <= 3
	t.check(m.chunks.size() == chunks.size() and per_chunk_ok, "board meshes: one chunk per 16x16 block with explored squares (%d), at most three MultiMeshes each (flat, faces, dressing)" % m.chunks.size())
	var total := 0
	var faces_ok := true
	var tops_ok := true
	var floors_ok := true
	var stairs_seen := 0
	var stairs_ok := true
	var h := CameraRig.wall_height()
	var cam_dirs := camera_dirs()
	for p in d.revealed:
		var q := m.square_quads(d, p)
		var n: int = q["flat"].size() + q["face"].size() + q["dressing"].size()
		total += n
		var tile := d.get_tile(p)
		if tile in BoardMeshes.STANDING:
			tops_ok = tops_ok and q["flat"].size() == 1 and is_equal_approx((q["flat"][0][0] as Transform3D).origin.y, h)
			# a face toward each side the camera sees (south at yaw 0; south and east at 45),
			# a standing neighbour's side too (a cut-away wall in front leaves no hole)
			faces_ok = faces_ok and q["face"].size() == cam_dirs.size()
			for e in q["face"]:
				var xf: Transform3D = e[0]
				var nrm := xf.basis.z.normalized()
				var dir := Vector2i(roundi(nrm.x), roundi(nrm.z))
				faces_ok = faces_ok and cam_dirs.has(dir) and is_equal_approx(xf.basis.y.length(), h) \
					and xf.origin.is_equal_approx(Vector3(p.x + dir.x * 0.5, h / 2.0, p.y + dir.y * 0.5))
		elif tile == T.STAIRS_DOWN:
			stairs_seen += 1
			stairs_ok = stairs_ok and q["flat"].size() == 1 and (q["flat"][0][0] as Transform3D).origin.y < 0.0
		else:
			floors_ok = floors_ok and q["flat"].size() == 1 and is_equal_approx((q["flat"][0][0] as Transform3D).origin.y, 0.0) and q["face"].is_empty()
	t.check(total == m.quad_count() and total > 0, "board meshes: the chunks draw every square's quads (%d of %d)" % [m.quad_count(), total])
	t.check(tops_ok and faces_ok, "board meshes: a standing square has its top at the wall's height and a face toward the camera unless a known standing square is there")
	t.check(floors_ok, "board meshes: a floor, open door or rubble is one flat quad on the floor, no face")
	# the stairs: a step down, with a riser facing the camera (on any map that has them)
	var sd := DungeonGenerator.new()
	sd.world_seed = 5
	for x in range(-1, 2):
		for y in range(-1, 2):
			sd.tiles[Vector2i(x, y)] = T.FLOOR
			sd.revealed[Vector2i(x, y)] = true
	sd.tiles[Vector2i.ZERO] = T.STAIRS_DOWN
	sd.tiles[Vector2i(0, -1)] = T.WALL
	var sq := m.square_quads(sd, Vector2i.ZERO)
	stairs_ok = stairs_ok and sq["flat"].size() == 1 and is_equal_approx((sq["flat"][0][0] as Transform3D).origin.y, -BoardMeshes.STAIRS_DEPTH) \
		and sq["face"].size() == cam_dirs.size()
	for e in sq["face"]:   # each riser on the pit's far edge, facing back toward the camera
		var xf: Transform3D = e[0]
		var nrm := xf.basis.z.normalized()
		var dir := Vector2i(roundi(nrm.x), roundi(nrm.z))
		stairs_ok = stairs_ok and cam_dirs.has(dir) and xf.origin.is_equal_approx(Vector3(-dir.x * 0.5, -BoardMeshes.STAIRS_DEPTH / 2.0, -dir.y * 0.5))
	t.check(stairs_ok, "board meshes: the stairs are a step down (%d on the map), the pit's far side a riser facing the camera" % stairs_seen)
	# every picture in one atlas: all rectangles inside it, a face 32x48
	var atlas_ok := true
	var face_rect := Rect2()
	for p in d.revealed:
		var q := m.square_quads(d, p)
		for kind in q:
			for e in q[kind]:
				var r: Rect2 = e[2]
				atlas_ok = atlas_ok and Rect2(Vector2.ZERO, Vector2(m.atlas.size())).encloses(r) and r.size.x > 0
				if kind == "face" and face_rect.size == Vector2.ZERO:
					face_rect = r
	t.check(atlas_ok and m.atlas.texture.get_width() == BoardMeshes.BoardAtlas.WIDTH, "board meshes: every quad's picture lies in the one atlas (%d pictures, %s)" % [m.atlas.count(), m.atlas.size()])
	t.check(face_rect.size == Vector2(32, 48), "board meshes: a wall face is 32x48 (art or the drawn fallback: %s)" % face_rect.size)
	var wall_face := BoardMeshes.fallback_face(T.WALL, Color("6b6276"))
	var door_face := BoardMeshes.fallback_face(T.DOOR_LOCKED, Color("6b6276"))
	t.check(wall_face.get_size() == Vector2i(32, 48) and door_face.get_size() == Vector2i(32, 48) and wall_face.get_data() != door_face.get_data(),
		"board meshes: a face with no art is drawn (32x48), a door's face shows a door")
	t.check(m.materials.size() == 3 and m.materials.values().all(func(mt): return mt.get_shader_parameter("albedo_tex") == m.atlas.texture),
		"board meshes: three materials (flat, face, dressing), all on the atlas")
	# the camera's angle: no face turned away or edge-on is built (at yaw 0 only the south
	# faces; at yaw 45 the south and east ones), and an east face is drawn a shade darker
	var away := 0
	var shades_ok := true
	for p in d.revealed:
		for e in m.square_quads(d, p)["face"]:
			var nrm := (e[0] as Transform3D).basis.z.normalized()
			var dir := Vector2i(roundi(nrm.x), roundi(nrm.z))
			if not cam_dirs.has(dir):
				away += 1
			var c: Color = e[1]
			shades_ok = shades_ok and is_equal_approx(c.r, 1.0 if dir.y != 0 else BoardMeshes.SIDE_SHADE)
	t.check(away == 0 and shades_ok and cam_dirs.size() == (1 if CameraRig.YAW_DEG == 0.0 else 2),
		"board meshes: only faces toward the camera are built (%s at yaw %d), the sides a shade darker" % [cam_dirs, CameraRig.YAW_DEG])
	m.set_fog_visible(false)
	t.check(m.materials.values().all(func(mt): return mt.get_shader_parameter("fog_enabled") == false), "board meshes: the dev panel's fog off reaches every material")
	m.free()


## In a SubViewport of each window size at every whole zoom step: the round trip, the corners,
## heights up the screen, whole pixels, anchors, the camera on the hero.
static func _test_round_trip(t: Node) -> void:
	var d := _map(321, 6)
	var hero_id: String = GameState.player_order[0]
	var hero_at: Vector2i = GameState.players[hero_id]["pos"]
	var figures := {}
	for id in GameState.players:
		figures[GameState.players[id]["pos"]] = true
	for id in GameState.monsters:
		figures[GameState.monsters[id]["pos"]] = true
	var checked := 0
	var bad: PackedStringArray = []
	var pixels_bad: PackedStringArray = []
	var anchors_ok := true
	var focus_ok := true
	var vis_ok := true
	var fit: Array = []
	for size in WINDOWS:
		var sv := SubViewport.new()
		sv.size = size
		sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		sv.own_world_3d = true
		t.add_child(sv)
		var b := Board3D.new()
		b.reduce_motion = true   # the camera cuts to its zoom and subject
		b.hud_width = 0
		b.focus_id = hero_id
		sv.add_child(b)
		b.refresh()
		await t._settle()
		fit.append(b.fit_zoom())
		for z in ZOOMS:
			b.zoom_level = z
			b._zoomed_by_hand = true
			for i in 3:
				await t.get_tree().process_frame
			var area := Rect2(Vector2.ZERO, Vector2(size))
			var r := b.visible_tiles()
			var on_screen := 0
			for x in range(r.position.x, r.end.x):
				for y in range(r.position.y, r.end.y):
					var p := Vector2i(x, y)
					var s := b.tile_to_screen(p)
					if not area.has_point(s):
						continue
					checked += 1
					on_screen += 1
					# T4's picking: a point on a figure's upper half picks the figure's square
					var picked := b.screen_to_tile(s)
					if picked != p and b.picking != null and figures.has(picked):
						continue
					if picked != p or not b.point_to_screen(Vector2(p)).is_equal_approx(s) \
							or not b.local_to_point(b.point_to_local(Vector2(p) + Vector2(0.25, -0.25))).is_equal_approx(Vector2(p) + Vector2(0.25, -0.25)):
						if bad.size() < 5:
							bad.append("%s at x%.0f %s" % [p, z, size])
					for c in [Vector2(-0.49, -0.49), Vector2(0.49, 0.49), Vector2(0.49, -0.49)]:
						var pc := b.screen_to_tile(b.point_to_screen(Vector2(p) + c))
						if pc != p and not (b.picking != null and figures.has(pc)) and bad.size() < 5:
							bad.append("corner %s of %s at x%.0f %s" % [c, p, z, size])
			# every square on screen is inside visible_tiles (its corners too)
			for c in [Vector2.ZERO, Vector2(size.x - 1, 0), Vector2(0, size.y - 1), Vector2(size) - Vector2.ONE]:
				vis_ok = vis_ok and r.has_point(b.screen_to_tile(c))
			vis_ok = vis_ok and on_screen > 0
			# whole pixels: a square's width along the screen (one square along the camera's right:
			# east at yaw 0; at yaw 45 a square is a diamond whose side runs along it) is TILE * zoom
			# px, a face 48 * zoom px tall, the followed square's centre on whole px
			var a := b.tile_to_screen(hero_at)
			var e := b.point_to_screen(Vector2(hero_at) + CameraRig.screen_right())
			var up := b.point_to_screen(Vector2(hero_at), CameraRig.wall_height())
			if absf(e.x - a.x - BoardView.TILE * z) > 0.01 or absf(e.y - a.y) > 0.01 or absf(a.y - up.y - 48.0 * z) > 0.01 or absf(a.x - roundf(a.x)) > 0.01 or absf(a.y - roundf(a.y)) > 0.01:
				pixels_bad.append("x%.0f %s: across %.3f, face %.3f, x %.3f y %.3f" % [z, size, e.x - a.x, a.y - up.y, a.x, a.y])
			var feet = b.token_anchor(hero_id, "feet")
			var head = b.token_anchor(hero_id, "head")
			var mid = b.token_anchor(hero_id, "center")
			anchors_ok = anchors_ok and feet != null and head != null and mid != null and head.y < mid.y and mid.y < feet.y \
				and absf(head.x - feet.x) < 0.01 and b.screen_to_tile(feet) == hero_at and b.token_anchor("nobody") == null
			focus_ok = focus_ok and b.camera_focus().distance_to(Vector2(hero_at)) < 0.05 \
				and b.screen_to_tile(Vector2(size) / 2.0) == hero_at
		sv.queue_free()
		await t.get_tree().process_frame
	t.check(checked > 2000 and bad.is_empty(), "board 3d: screen_to_tile(tile_to_screen(t)) == t (and the corners) for every visible square, 4 zoom steps, 4 window sizes (%d squares; wrong: %s)" % [checked, ", ".join(bad)])
	t.check(pixels_bad.is_empty(), "board 3d: whole pixels at every zoom and window: a square TILE * zoom px wide, a face 48 * zoom px tall, square centres on whole px (%s)" % ", ".join(pixels_bad))
	t.check(anchors_ok, "board 3d: a token's head stands straight above its middle, its middle above its feet, its feet on its square; an unknown id has none")
	t.check(focus_ok, "board 3d: the camera looks at the hero it follows (camera_focus, the screen's centre picks its square with no HUD)")
	t.check(vis_ok, "board 3d: visible_tiles() covers every square on screen")
	t.check(fit == [2.0, 2.0, 3.0, 1.0], "board 3d: fit_zoom is whole: 2 at 720 and 800 lines, 3 at 1080, 1 at 600 (%s)" % str(fit))
	# the HUD: the hero sits in the middle of what it leaves
	var sv2 := SubViewport.new()
	sv2.size = Vector2i(1280, 720)
	sv2.render_target_update_mode = SubViewport.UPDATE_DISABLED
	sv2.own_world_3d = true
	t.add_child(sv2)
	var b2 := Board3D.new()
	b2.reduce_motion = true
	b2.hud_width = 400
	b2.top_reserve = 60
	b2.focus_id = hero_id
	sv2.add_child(b2)
	b2.refresh()
	await t._settle()
	var at := b2.tile_to_screen(hero_at)
	t.check(absf(at.x - (1280 - 400) / 2.0) < 1.01 and absf(at.y - (720 + 60) / 2.0) < 1.01, "board 3d: with a HUD on the right and a turn bar on top the hero is in the middle of the rest (%s)" % at)
	# peek: the camera goes to another creature for a moment, then back
	var other: String = GameState.player_order[1]
	var other_at: Vector2i = GameState.players[other]["pos"]
	if other_at != hero_at:
		b2.peek(other, 0.2)
		await t._settle()
		var peeked := b2.camera_focus().distance_to(Vector2(other_at)) < 0.05 or other_at.distance_to(hero_at) < 3
		for i in 20:
			await t.get_tree().process_frame
		t.check(peeked and b2.camera_focus().distance_to(Vector2(hero_at)) < 0.05, "board 3d: peek() shows another creature for a moment, then the hero again")
	# shake: the Presenter's shake moves the camera, Reduce motion keeps it still
	var still := b2.rig.position
	b2.presenter.shake = 0.3
	b2.reduce_motion = false
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	var shook := not b2.rig.position.is_equal_approx(still)
	b2.presenter.shake = 0.3
	b2.reduce_motion = true
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	t.check(shook and b2.rig.position.is_equal_approx(still), "board 3d: the Presenter's shake shakes the camera, not with Reduce motion")
	b2.presenter.shake = 0.0
	t.check(b2.seen_tiles().has(hero_at) and b2.shows_creature(hero_at, true), "board 3d: what the party sees, from the heroes' squares (Lighting)")
	if GameState.game_event.is_connected(b2.presenter.push):
		GameState.game_event.disconnect(b2.presenter.push)
	sv2.queue_free()
	await t.get_tree().process_frame


## A door opening: only its chunks are rebuilt; the others keep their nodes.
static func _test_door(t: Node) -> void:
	var d := _map(4242, 30)
	var b := Board3D.new()
	b.focus_id = GameState.player_order[0]
	t.add_child(b)
	b.refresh()
	await t._settle()
	var before := {}
	for ch in b.meshes.chunks:
		for k in b.meshes.chunks[ch]:
			before[b.meshes.chunks[ch][k]] = ch
	var builds := b.meshes.builds
	var keys: Array = d.doors.keys()
	keys.sort()
	var door_at: Vector2i = keys[0]
	var was_standing: bool = d.get_tile(door_at) in BoardMeshes.STANDING
	var rebuilt := []
	b.meshes.chunks_rebuilt.connect(func(k): rebuilt.append_array(k), CONNECT_ONE_SHOT)
	d.open_door(door_at)
	b.refresh()
	var kept := 0
	var same_chunks := 0
	for ch in b.meshes.chunks:
		if rebuilt.has(ch):
			continue
		same_chunks += 1
		for k in b.meshes.chunks[ch]:
			if before.has(b.meshes.chunks[ch][k]):
				kept += 1
	var q := b.meshes.square_quads(d, door_at)
	t.check(b.meshes.builds == builds and not rebuilt.is_empty() and rebuilt.size() <= 6 and rebuilt.has(BoardMeshes.chunk_of(door_at)),
		"board 3d: a door opening rebuilds only the chunks it touched (%d of %d), no full build" % [rebuilt.size(), b.meshes.chunks.size()])
	t.check(kept > 0 and same_chunks > 0, "board 3d: the untouched chunks keep their nodes (%d)" % kept)
	t.check(was_standing and q["face"].is_empty() and q["flat"].size() == 1 and is_equal_approx((q["flat"][0][0] as Transform3D).origin.y, 0.0),
		"board 3d: the opened door no longer stands: a flat open door on the floor")
	t.check(b.meshes.last_update_ms < 50.0, "board 3d: a door's rebuild is quick (%.2f ms; the bench holds the budget)" % b.meshes.last_update_ms)
	# a new map: everything built again, the biome taken
	var n_builds := b.meshes.builds
	GameState.new_game(77, ["Ann"], 1)
	b.refresh()
	t.check(b.meshes.builds == n_builds + 1 and b.level_biome == BiomeLook.level_biome(GameState.dungeon, GameState.setting_id), "board 3d: a new map builds the board again with its biome")
	b.reload_art()
	t.check(b.meshes.builds == n_builds + 2 and b.meshes.quad_count() > 0, "board 3d: F8 forgets the art and builds again")
	if GameState.game_event.is_connected(b.presenter.push):
		GameState.game_event.disconnect(b.presenter.push)
	b.queue_free()
	await t._settle()


## main.gd's set_board() to the 2.5D board and back, in a running game.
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
	var pr: Presenter = old.presenter
	var b := Board3D.new()
	main.set_board(b)
	await t._settle()
	t.check(main.board == b and not is_instance_valid(old) and b.presenter == pr and _connections(pr) == 1,
		"board 3d swap: main.gd shows the 2.5D board, the old one goes, the Presenter carries over and is connected once")
	t.check(main.fight.board == b and main.spells.board == b and b.seen_changed.is_connected(main.fight._on_seen_changed) and b.is_ancestor_of(main.table.pings),
		"board 3d swap: the fight and spells glue and the pings move to the 2.5D board")
	var hero_at: Vector2i = GameState.players[GameState.player_order[0]]["pos"]
	t.check(b.meshes.quad_count() > 0 and b.seen_tiles().has(hero_at) and main.mouse.shows_creature.call(hero_at, true),
		"board 3d swap: the 2.5D board draws the explored map at once and the mouse asks it what the party sees")
	t.check(t.get_viewport().get_camera_3d() == b.rig and t.get_viewport().canvas_transform == Transform2D.IDENTITY, "board 3d swap: its camera is the 3D view's, the canvas in screen space")
	var flat: BoardView = load("res://scripts/world/map_view.gd").new()
	main.set_board(flat)
	await t._settle()
	t.check(main.board == flat and not is_instance_valid(b) and flat.presenter == pr and _connections(pr) == 1 and flat.is_ancestor_of(main.table.pings),
		"board 3d swap: and back to the top-down board, the pings with it")
	t.check(t.get_viewport().get_camera_3d() == null and (flat as Node).get("tile_layer").get_used_cells().size() == GameState.dungeon.revealed.size(),
		"board 3d swap: back top-down, no 3D camera is left and the map is drawn whole")
	main._leave_game()
	main.queue_free()
	await t._settle()


## The sides of a square the camera sees at CameraRig's yaw: the directions whose face it builds.
static func camera_dirs() -> Array:
	var out: Array = []
	var back := CameraRig.back_dir()
	var flat := Vector2(back.x, back.z).normalized()
	for dir in BoardMeshes.FACE_DIRS:
		if Vector2(dir).dot(flat) > 0.01:
			out.append(dir)
	return out
