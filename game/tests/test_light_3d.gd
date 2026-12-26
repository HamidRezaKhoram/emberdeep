class_name Light3DTests
extends RefCounted
## 0.13.0 T3, light and fog for the 2.5D view (scripts/view3d/light_3d.gd, BoardLight3D, and
## game/shaders/fog.gdshaderinc), headless, on the STUB board tests/light_stub_board_3d.gd (T1's
## real Board3D isn't merged yet; the stub makes the same one-line hooks):
## - the seen set equals the top-down view's for many party positions on the bench's dungeon
##   (LightOverlay.seen and Lighting.visible_from, the same eyes), and every texel of the fog
##   texture reads as Lighting.classify for its square (seen / remembered / unexplored), covering
##   every explored square;
## - the texture is updated incrementally: a step rewrites only the texels that changed and ends
##   byte for byte like a fresh full paint; a quiet frame does no work; a door that reveals squares
##   updates just them (or repaints once when they fall outside); a new map repaints and re-tints;
## - torches: one per hero who sees, the biome's torch colour, energy shared by the square root of
##   the party, the Light cantrip's radius, no shadows; fixed lights only where the party sees;
##   never more than 8 lights touching a board chunk (the bench's 300 rooms, many positions);
## - the globals, the fog-off switch, a board swap leaving the fog to the new part, the include's
##   functions and project.godot's [shader_globals];
## - view only: the state hash doesn't move.
## The GPU side (the include's squares and classes read back pixel by pixel, the look against the
## top-down blend) is tests/light_3d_render_check.tscn, which needs a window (xvfb).
## Run from test_main.gd: await Light3DTests.run(self).

const STUB := preload("res://tests/light_stub_board_3d.gd")


static func run(t: Node) -> void:
	await _test_sets_and_texels(t)
	await _test_incremental(t)
	await _test_doors_and_new_map(t)
	await _test_torches(t)
	await _test_chunk_limit(t)
	await _test_globals_and_swap(t)
	_test_include(t)


static func _party(seed_value: int, n: int, rooms: int) -> DungeonGenerator:
	var names := ["Ann", "Bob", "Cid", "Dee", "Eve", "Fay"].slice(0, n)
	GameState.new_game(seed_value, names, 1)
	var d: DungeonGenerator = GameState.dungeon
	while d.rooms.size() < rooms and not d.doors.is_empty():
		var keys: Array = d.doors.keys()
		keys.sort()
		d.open_door(keys[0])
	return d


static func _board(t: Node):
	var b = STUB.new()
	b.reduce_motion = true
	t.add_child(b)
	return b


## Floor squares of the explored map, every `step`-th in a fixed order.
static func _floors(d: DungeonGenerator, step: int) -> Array:
	var out: Array = []
	var keys: Array = d.revealed.keys()
	keys.sort()
	for i in range(0, keys.size()):
		var p: Vector2i = keys[i]
		if d.is_walkable(p) and i % step == 0:
			out.append(p)
	return out


static func _place(spots: Array) -> void:
	var i := 0
	for id in GameState.player_order:
		GameState.players[id]["pos"] = spots[i % spots.size()]
		i += 1


## Every texel of the texture against the rules' own classification, and every explored square
## inside the texture. Returns the number of mismatches.
static func _texel_mismatches(light: BoardLight3D, d: DungeonGenerator) -> int:
	var bad := 0
	var r := light.rect()
	for p in d.revealed:
		if not r.has_point(p):
			bad += 1
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			if BoardLight3D.seen_of(light.texel_at(p)) != Lighting.classify(d, p, light.seen):
				bad += 1
	return bad


static func _test_sets_and_texels(t: Node) -> void:
	var d := _party(4242, 4, 80)
	var b = _board(t)
	var hash_moved := 0
	var overlay := LightOverlay.new()
	t.add_child(overlay)
	var sight := int(GameData.balance.sight_tiles)
	var spots := _floors(d, 7)
	var positions := 0
	var set_bad := 0
	var lighting_bad := 0
	var texel_bad := 0
	var counts := [0, 0, 0]
	for k in range(0, spots.size(), 3):
		# the party in a cluster (four squares near each other) or spread over the map
		var group: Array = [spots[k]]
		for j in 3:
			group.append(spots[(k + (j + 1) * (1 if k % 2 == 0 else 37)) % spots.size()])
		_place(group)
		var hash_before := GameState.state_hash() if k % 9 == 0 else ""
		b.refresh()
		b.update_light(0.016)
		if k % 9 == 0 and GameState.state_hash() != hash_before:
			hash_moved += 1
		var lights := {}
		var eyes: Array = []
		for id in GameState.player_order:
			lights[id] = Vector2(GameState.players[id]["pos"])
			eyes.append(Vector2i(GameState.players[id]["pos"]))
		overlay.mark_dirty()
		overlay.update(d, lights, Rect2i(-200, -200, 400, 400), sight, 0.0)
		positions += 1
		if overlay.seen != b.seen_tiles():
			set_bad += 1
		if Lighting.visible_from(d, eyes, sight) != b.light.seen:
			lighting_bad += 1
		if k % 9 == 0:   # every texel of the texture (the whole explored map) for a third of them
			texel_bad += _texel_mismatches(b.light, d)
		for p in d.revealed:
			counts[Lighting.classify(d, p, b.light.seen)] += 1
	t.check(positions >= 40 and set_bad == 0, "light 3d: the seen set equals the top-down view's (LightOverlay.seen) for %d party positions on an 80-room map (%d differ)" % [positions, set_bad])
	t.check(lighting_bad == 0, "light 3d: the seen set is Lighting.visible_from of the heroes' squares (%d differ)" % lighting_bad)
	t.check(texel_bad == 0 and counts[Lighting.Seen.VISIBLE] > 0 and counts[Lighting.Seen.REMEMBERED] > 0,
		"light 3d: every texel of the fog texture reads as Lighting.classify for its square and covers every explored square (%d mismatches; %d seen, %d remembered square-checks)" % [texel_bad, counts[2], counts[1]])
	var out: PackedByteArray = b.light.texel_at(b.light.rect().position - Vector2i(5, 5))
	t.check(BoardLight3D.seen_of(out) == Lighting.Seen.UNKNOWN, "light 3d: a square outside the texture is unexplored")
	t.check(hash_moved == 0, "light 3d: view only, the state hash is the same before and after its updates (%d of the positions moved it)" % hash_moved)
	overlay.queue_free()
	b.queue_free()
	await t.get_tree().process_frame


static func _test_incremental(t: Node) -> void:
	var d := _party(4243, 3, 60)
	var b = _board(t)
	var spots := _floors(d, 5)
	_place([spots[10], spots[11], spots[12]])
	b.update_light(0.016)
	var light: BoardLight3D = b.light
	var full := light.full_paints
	var area := light.rect().size.x * light.rect().size.y
	var sights := light.sight_updates
	var written := light.texels_written
	for i in 5:
		b.update_light(0.016)
	t.check(light.sight_updates == sights and light.texels_written == written and light.full_paints == full,
		"light 3d: quiet frames recompute nothing and write no texel")
	# one hero steps to a neighbouring floor square
	var hero: Dictionary = GameState.players[GameState.player_order[0]]
	var from: Vector2i = hero["pos"]
	for dir in DungeonGenerator.DIRS:
		if d.is_walkable(from + dir):
			hero["pos"] = from + dir
			break
	b.update_light(0.016)
	var step_texels := light.last_texels
	t.check(light.full_paints == full and light.sight_updates == sights + 1 and step_texels > 0 and step_texels < area / 4,
		"light 3d: a step rewrites only the texels that changed (%d of %d), no full paint" % [step_texels, area])
	# many moves, then a fresh part: byte for byte the same texture
	for k in 30:
		_place([spots[(k * 7) % spots.size()], spots[(k * 7 + 1) % spots.size()], spots[(k * 13 + 5) % spots.size()]])
		b.update_light(0.016)
	var fresh = _board(t)
	fresh.update_light(0.016)
	var same: bool = fresh.light.rect() == light.rect()
	if same:
		var r := light.rect()
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				if fresh.light.texel_at(Vector2i(x, y)) != light.texel_at(Vector2i(x, y)):
					same = false
	t.check(same and light.full_paints == full, "light 3d: after 30 moves the incremental texture equals a fresh full paint, byte for byte (one full paint in all)")
	var t0 := Time.get_ticks_usec()
	_place([spots[3], spots[4], spots[5]])
	b.update_light(0.016)
	var move_ms := (Time.get_ticks_usec() - t0) / 1000.0
	t.check(move_ms < 20.0, "light 3d: a move's update (sight, texels, upload, lights) takes %.2f ms on a 60-room map" % move_ms)
	print("LIGHT3D move_update_ms=%.2f step_texels=%d texture=%dx%d" % [move_ms, step_texels, light.rect().size.x, light.rect().size.y])
	fresh.queue_free()
	b.queue_free()
	await t.get_tree().process_frame


static func _test_doors_and_new_map(t: Node) -> void:
	var d := _party(4244, 2, 3)
	var b = _board(t)
	_place([d.rooms[0]["center"]])
	b.update_light(0.016)
	var light: BoardLight3D = b.light
	var full := light.full_paints
	var n := d.revealed.size()
	# open doors one at a time until one reveals squares (most do)
	var grew := false
	for k in 6:
		if d.doors.is_empty():
			break
		var keys: Array = d.doors.keys()
		keys.sort()
		d.open_door(keys[0])
		b.refresh()
		b.update_light(0.016)
		if d.revealed.size() > n:
			grew = true
		n = d.revealed.size()
	t.check(grew and _texel_mismatches(light, d) == 0, "light 3d: doors that reveal squares: every texel still the rules' class, the new squares covered (%d full paints for 6 doors)" % (light.full_paints - full))
	# a door opened, no hero moved: sight is recomputed (lines of sight changed)
	var sights := light.sight_updates
	if not d.doors.is_empty():
		var keys2: Array = d.doors.keys()
		keys2.sort()
		d.open_door(keys2[0])
	b.update_light(0.016)
	t.check(light.sight_updates == sights + 1, "light 3d: opening a door recomputes sight with no hero moving")
	# a new map (the stairs, a load, a new delve): repainted and re-tinted for its biome
	GameState.debug_enabled = true
	GameState.handle_intent(1, {"type": "debug", "op": "jump_biome", "world": "classic", "biome": "mines", "actor": GameState.player_order[0]})
	GameState.debug_enabled = false
	var full2 := light.full_paints
	b.level_biome = ""
	b.update_light(0.016)
	var biome := BiomeLook.level_biome(GameState.dungeon, GameState.setting_id)
	t.check(light.full_paints == full2 + 1 and light.biome == biome and biome == "mines", "light 3d: a new map is painted once, whole, for its own biome (%s)" % light.biome)
	t.check(light.torch_color == BiomeLook.torch_color(biome, GameState.setting_id) and light.remembered_color == BiomeLook.remembered_color(biome, GameState.setting_id),
		"light 3d: the torches and the remembered tint are the biome's (BiomeLook, the top-down view's)")
	t.check(_texel_mismatches(light, GameState.dungeon) == 0, "light 3d: the new map's texels are the rules' classes")
	b.queue_free()
	await t.get_tree().process_frame


static func _test_torches(t: Node) -> void:
	for n in [1, 2, 4, 6]:
		var d := _party(4245, n, 4)
		var b = _board(t)
		var spots: Array = []
		for r in d.rooms:
			spots.append(r["center"])
		_place([d.rooms[0]["center"]])
		b.update_light(0.016)
		var torches: Array = b.light.get_children().filter(func(c): return c is OmniLight3D and str(c.name).begins_with("Torch") and c.visible)
		var energy_ok := torches.all(func(l): return absf(l.light_energy - BoardLight3D.TORCH_ENERGY / sqrt(float(n))) < 0.0001)
		var colour_ok := torches.all(func(l): return l.light_color == b.light.torch_color)
		var shadows: int = b.light.get_children().filter(func(c): return c is Light3D and c.shadow_enabled).size()
		t.check(torches.size() == n and energy_ok and colour_ok and shadows == 0,
			"light 3d: %d hero(es): %d torch(es), the biome's colour, energy %.3f each (shared by sqrt), no shadows" % [n, torches.size(), BoardLight3D.TORCH_ENERGY / sqrt(float(n))])
		if n == 2:
			# a fallen hero carries no torch
			GameState.players[GameState.player_order[1]]["dead"] = true
			b.update_light(0.016)
			var lit: Array = b.light.get_children().filter(func(c): return c is OmniLight3D and str(c.name).begins_with("Torch") and c.visible)
			t.check(lit.size() == 1, "light 3d: a fallen hero carries no torch")
			GameState.players[GameState.player_order[1]]["dead"] = false
		b.queue_free()
		await t.get_tree().process_frame
	# reduce motion off: the torches flicker round their energy (view only, from the clock)
	var d2 := _party(4246, 1, 2)
	var b2 = STUB.new()
	t.add_child(b2)
	b2.reduce_motion = false
	var seen_e := {}
	for k in 8:
		b2.update_light(0.05)
		seen_e[snappedf(b2.light.get_node("Torch0").light_energy, 0.0001)] = true
	t.check(seen_e.size() > 3, "light 3d: torches flicker unless Reduce motion (%d energies in 8 frames)" % seen_e.size())
	b2.reduce_motion = true
	b2.update_light(0.05)
	t.check(absf(b2.light.get_node("Torch0").light_energy - BoardLight3D.TORCH_ENERGY) < 0.0001, "light 3d: Reduce motion stops the flicker")
	# fixed lights only where the party sees them
	var lit_unseen := 0
	for l in b2.light.get_children():
		if l is OmniLight3D and str(l.name).begins_with("Fixed") and l.visible:
			if not b2.light.seen.has(Vector2i(roundi(l.position.x), roundi(l.position.z))):
				lit_unseen += 1
	t.check(lit_unseen == 0, "light 3d: fixed lights burn only where the party sees")
	b2.queue_free()
	await t.get_tree().process_frame


## The bench's 300-room dungeon: for many party positions (all six heroes together, and spread),
## no chunk is touched by more than 8 lit lights, and the fixed lights stay under FIXED_MAX.
static func _test_chunk_limit(t: Node) -> void:
	var d := _party(4242, 6, 300)
	var b = _board(t)
	var t0 := Time.get_ticks_usec()
	b.update_light(0.016)
	var first_ms := (Time.get_ticks_usec() - t0) / 1000.0
	t.check(first_ms < 150.0, "light 3d: a new 300-room level's first light update (sight, the whole fog texture, the lights) takes %.1f ms (inside the 300 ms 3D build budget)" % first_ms)
	print("LIGHT3D new_level_ms=%.1f texture=%dx%d revealed=%d" % [first_ms, b.light.rect().size.x, b.light.rect().size.y, d.revealed.size()])
	var spots := _floors(d, 97)
	var worst := 0
	var fixed_max := 0
	var positions := 0
	var over := 0
	var lit_max := 0
	for k in spots.size():
		var c: Vector2i = spots[k]
		var group: Array = []
		for j in 6:
			group.append(c if k % 3 != 0 else spots[(k + j * 11) % spots.size()])
		_place(group)
		b.update_light(0.016)
		positions += 1
		var counts: Dictionary = b.light.lights_per_chunk()
		for ch in counts:
			worst = maxi(worst, int(counts[ch]))
			if int(counts[ch]) > BoardLight3D.MAX_LIGHTS_PER_CHUNK:
				over += 1
		var fixed := 0
		for l in b.light.get_children():
			if l is OmniLight3D and str(l.name).begins_with("Fixed") and l.visible:
				fixed += 1
		fixed_max = maxi(fixed_max, fixed)
		lit_max = maxi(lit_max, b.light.lit_lights().size())
	t.check(positions >= 100 and over == 0 and worst <= BoardLight3D.MAX_LIGHTS_PER_CHUNK and fixed_max <= BoardLight3D.FIXED_MAX,
		"light 3d: %d party positions on the 300-room bench map: at most %d lights touch a chunk (limit 8), at most %d fixed lights lit, %d lights in all" % [positions, worst, fixed_max, lit_max])
	print("LIGHT3D chunk_limit positions=%d most_lights_per_chunk=%d fixed_max=%d lit_max=%d rooms=%d" % [positions, worst, fixed_max, lit_max, d.rooms.size()])
	# doors opening on the 300-room map: the light's share of a door's update
	var door_ms: Array = []
	var fulls: int = b.light.full_paints
	var by_box: int = b.light.fresh_by_box
	for k in 10:
		if d.doors.is_empty():
			break
		var keys: Array = d.doors.keys()
		keys.sort()
		d.open_door(keys[0])
		var t1 := Time.get_ticks_usec()
		b.refresh()
		b.update_light(0.016)
		door_ms.append((Time.get_ticks_usec() - t1) / 1000.0)
	door_ms.sort()
	t.check(door_ms.size() == 10 and door_ms[door_ms.size() / 2] < 4.0 and _texel_mismatches(b.light, d) == 0,
		"light 3d: a door opening on the 300-room map: the light's update %.2f ms median, %.2f max (%d full repaints, %d of 10 reveals found from the doors' box), every texel still right" % [door_ms[door_ms.size() / 2], door_ms[-1], b.light.full_paints - fulls, b.light.fresh_by_box - by_box])
	print("LIGHT3D door_update_ms median=%.2f max=%.2f full_repaints=%d by_box=%d" % [door_ms[door_ms.size() / 2], door_ms[-1], b.light.full_paints - fulls, b.light.fresh_by_box - by_box])
	# a stress case: every room a light source, the party in one spot: still at most 8 a chunk
	b.light._sources.clear()
	for r in d.rooms:
		b.light._sources.append(b.light._source(BoardLight3D.ROOM_LIGHTS["shrine"], r["center"], ""))
	var c0: Vector2i = d.rooms[d.rooms.size() / 2]["center"]
	_place([c0])
	for sq in Lighting.visible_from(d, [c0], int(GameData.balance.sight_tiles)):
		b.light._sources.append(b.light._source(BoardLight3D.ROOM_LIGHTS["lair"], sq, ""))
	b.light._place_fixed()
	var worst2 := 0
	var counts2: Dictionary = b.light.lights_per_chunk()
	for ch in counts2:
		worst2 = maxi(worst2, int(counts2[ch]))
	t.check(worst2 <= BoardLight3D.MAX_LIGHTS_PER_CHUNK, "light 3d: with a light source on every seen square, still at most %d lights touch a chunk (%d)" % [BoardLight3D.MAX_LIGHTS_PER_CHUNK, worst2])
	# chunks_touched: a light in the middle of a chunk touches only it; on a corner, four
	var mid := BoardLight3D.chunks_touched(Vector3(7.5, 1.2, 7.5), 4.5, 16)
	var corner := BoardLight3D.chunks_touched(Vector3(15.5, 1.2, 15.5), 4.5, 16)
	t.check(mid == [Vector2i(0, 0)] and corner.size() == 4, "light 3d: chunks a light touches (mid-chunk %s, on a corner %d)" % [mid, corner.size()])
	b.queue_free()
	await t.get_tree().process_frame


static func _test_globals_and_swap(t: Node) -> void:
	_party(4247, 2, 3)
	var a = _board(t)
	a.update_light(0.016)
	t.check(BoardLight3D._owner_id == a.light.get_instance_id(), "light 3d: the attached part owns the fog's globals")
	var env := BoardLight3D._find_environment(a.world)
	t.check(env != null and env.environment.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR and env.environment.background_mode == Environment.BG_COLOR,
		"light 3d: the world gets a WorldEnvironment with the even ambient light and the unknown colour behind")
	var on = RenderingServer.global_shader_parameter_get("fog_on")
	a.fog_visible = false   # the dev panel's fog off (BoardView's setter -> _fog_visible_changed)
	var off = RenderingServer.global_shader_parameter_get("fog_on")
	a.fog_visible = true
	t.check(a.light.fog_visible and (on == null or (on == true and off == false)), "light 3d: fog off and on reach the shader's fog_on (renderer read back: %s, %s)" % [on, off])
	# a swap: the new board's part attaches before the old one is freed; the fog stays on
	var b2 = _board(t)
	b2.update_light(0.016)
	a.queue_free()
	await t.get_tree().process_frame
	t.check(BoardLight3D._owner_id == b2.light.get_instance_id(), "light 3d: a board swap leaves the fog to the new board's part")
	b2.queue_free()
	await t.get_tree().process_frame
	t.check(BoardLight3D._owner_id == 0, "light 3d: the last part gone, nobody owns the fog (fog_on off)")
	# no map: nothing seen, no torches, no error
	var none = _board(t)
	var keep = GameState.dungeon
	GameState.dungeon = null
	none.update_light(0.016)
	t.check(none.seen_tiles().is_empty() and none.light.lit_lights().is_empty(), "light 3d: with no map nothing is seen and no light burns")
	GameState.dungeon = keep
	none.queue_free()
	await t.get_tree().process_frame


static func _test_include(t: Node) -> void:
	var inc := FileAccess.get_file_as_string("res://shaders/fog.gdshaderinc")
	var fns := ["ivec2 fog_square(", "vec4 fog_texel(", "vec4 fog_overlay(", "vec4 fog_at(", "float fog_seen_at(",
		"float fog_albedo_scale(", "vec3 fog_emission(", "vec3 fog_lambert("]
	var missing := fns.filter(func(f): return not f in inc)
	t.check(missing.is_empty(), "light 3d: fog.gdshaderinc has every function board.gdshader calls (missing: %s)" % ", ".join(missing))
	var globals := ["fog_data", "fog_origin", "fog_size", "fog_on", "fog_remembered", "fog_unknown", "fog_dusk"]
	var undeclared: Array = []
	for g in globals:
		if not ProjectSettings.has_setting("shader_globals/" + g) or not ("global uniform" in inc and g in inc):
			undeclared.append(g)
	t.check(undeclared.is_empty(), "light 3d: every fog global is in project.godot's [shader_globals] and the include (missing: %s)" % ", ".join(undeclared))
	var stub := FileAccess.get_file_as_string("res://tests/light_stub_board.gdshader")
	t.check('#include "res://shaders/fog.gdshaderinc"' in stub and "fog_lambert(" in stub and "fog_seen_at(" in stub,
		"light 3d: the stub board shader calls the include as the doc says board.gdshader must")
	# the texel encoding round-trips Lighting's classes and the dusk
	var d := _party(4248, 1, 2)
	var vis := Lighting.visible_from(d, [Vector2i(d.rooms[0]["center"])], 8)
	var ok := true
	for p in d.revealed:
		var bytes := BoardLight3D.texel(d, p, vis, [Vector2(d.rooms[0]["center"])], 8)
		if BoardLight3D.seen_of(bytes) != Lighting.classify(d, p, vis):
			ok = false
	var far := BoardLight3D.texel(d, d.rooms[0]["center"], vis, [Vector2(d.rooms[0]["center"]) + Vector2(20, 0)], 8)
	var near := BoardLight3D.texel(d, d.rooms[0]["center"], vis, [Vector2(d.rooms[0]["center"])], 8)
	t.check(ok and near[2] == 0 and far[2] == 255, "light 3d: texels encode the classes and the dusk (0 by a torch, 255 at the edge of sight)")
