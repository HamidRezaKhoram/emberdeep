extends Node
## The 2.5D tokens' pictures and numbers (0.13.0 T2), on the STUB board (tests/stub_board_3d_t2.gd)
## until T1's Board3D lands: a fight in one room with six heroes (paper dolls, rings, badges,
## statuses), 40 creatures (duplicates' letters, Bloodied, intents, a sleeper, the turn's
## square), floor items, floaters, an impact ring and a bolt in flight; at zoom 1, 2 and 3. It
## prints `TOKENS3D ...` lines: the draw calls and nodes the tokens add, the frame time, and
## whether a 32x48 picture shows as exactly 32x48 whole pixels per zoom step.
##
##   xvfb-run -a .tools/godot --path game --resolution 1280x720 res://tests/tokens_3d_shots.tscn -- --out=$PWD/build/tokens3d

const STUB := "res://tests/stub_board_3d_t2.gd"
const FRAMES := 120
var out_dir := "user://tokens3d"
var board: BoardView
var results := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	await get_tree().process_frame
	_scene()
	board = load(STUB).new()
	board.reduce_motion = true
	board.hud_width = 0
	board.focus_id = GameState.player_order[2]
	board.zoom_level = 2.0
	board._zoomed_by_hand = true   # the zoom steps set here, not the window's fit
	add_child(board)
	board.refresh()
	await _frames(10)
	board.refresh_intents(true)
	await _frames(3)
	await _measure("room_zoom2")
	await _probe_pixels()
	for z in [1.0, 2.0, 3.0]:
		board.zoom_level = z
		_effects()
		await _frames(4)
		await _shot("tokens_zoom%d.png" % int(z))
	await _explore()
	var f := FileAccess.open(out_dir.path_join("results.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(results, "  "))
	get_tree().quit()


## The fight: ReadabilityTests' arena, six heroes, 40 creatures in front of them.
func _scene() -> void:
	ReadabilityTests._arena(["fighter", "wizard", "rogue", "cleric", "fighter", "wizard"], ["human", "elf", "halfling", "dwarf", "orc", "tiefling"])
	var hp: Vector2i = GameState.players[GameState.player_order[0]]["pos"]
	var keys := ["goblin", "skeleton", "zombie", "bandit", "cultist", "giant_rat", "wolf", "darkmantle"]
	var n := 0
	for dy in range(-4, 0):
		for dx in range(-1, 13):
			if n >= 40:
				continue
			var k: String = keys[n % keys.size()]
			if GameData.monster(k) == null:
				k = "goblin"
			var id := ReadabilityTests._creature(k, hp + Vector2i(dx, dy - 1))
			if n % 7 == 3:
				GameState.monsters[id]["hp"] = 20   # Bloodied (of 50)
			n += 1
	CombatTests._creature("goblin", hp + Vector2i(13, 2) - CombatTests.FAR, false)   # asleep
	CombatTests._fight(GameState.player_order[1])
	var h0: Dictionary = GameState.players[GameState.player_order[0]]
	Conditions.apply(GameState, h0, "prone")
	Conditions.apply(GameState, h0, "poisoned")
	var h3: Dictionary = GameState.players[GameState.player_order[3]]
	Conditions.apply(GameState, h3, "frightened")
	GameState.players[GameState.player_order[5]]["hp"] = 0   # down
	for i in 3:
		GameState.items.append({"id": "it%d" % i, "name": "Potion of Healing", "key": ["potion_of_healing", "longsword", Inventory.GOLD_KEY][i], "pos": hp + Vector2i(1 + 2 * i, 1)})


## Out of a fight: four heroes, a goblin pair (letters), a sleeper, an owlbear without art (the
## card and its initial), items on the floor, the turn bar's highlight on a goblin.
func _explore() -> void:
	board.queue_free()
	await _frames(2)
	ReadabilityTests._arena(["fighter", "wizard", "rogue", "cleric"], ["goliath", "gnome", "dragonborn", "human"])
	var hp: Vector2i = GameState.players[GameState.player_order[0]]["pos"]
	var g1 := ReadabilityTests._creature("goblin", hp + Vector2i(2, -3))
	ReadabilityTests._creature("goblin", hp + Vector2i(4, -3))
	ReadabilityTests._creature("owlbear", hp + Vector2i(6, -2))
	CombatTests._creature("skeleton", hp + Vector2i(-1, -3) - CombatTests.FAR, false)
	for i in 2:
		GameState.items.append({"id": "e%d" % i, "name": "", "key": ["shortbow", "potion_of_healing"][i], "pos": hp + Vector2i(3 + 2 * i, 1)})
	board = load(STUB).new()
	board.reduce_motion = true
	board.hud_width = 0
	board.focus_id = GameState.player_order[1]
	board.zoom_level = 2.0
	board._zoomed_by_hand = true   # the zoom steps set here, not the window's fit
	add_child(board)
	board.refresh()
	board.highlight_id = g1
	await _frames(8)
	await _shot("tokens_explore_zoom2.png")


## A floater over a creature, a crit's ring, a bolt in flight (re-made before each shot).
func _effects() -> void:
	var pr: Presenter = board.presenter
	var target: Vector2 = Vector2(GameState.players[GameState.player_order[2]]["pos"]) + Vector2(0, -2)
	pr.floaters = [{"pos": target, "text": "CRIT 14", "color": Presenter.HIT_COLOR, "t": 0.8, "dur": 0.9, "size": Presenter.CRIT_PX, "base": 0.0}]
	pr.rings = [{"pos": target, "color": Presenter.CRIT_COLOR, "t": 0.25, "dur": 0.45, "from": 0.3, "to": 1.4, "width": 3.0}]
	pr.projectiles = [{"from": Vector2(GameState.players[GameState.player_order[1]]["pos"]), "to": target + Vector2(3, -1), "k": 0.55, "color": Presenter.FIRE_COLOR, "kind": "bolt"}]


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(file))
	print("TOKENS3D shot %s" % file)


## Draw calls, objects and frame time with the tokens and without them.
func _measure(label: String) -> void:
	var tk: Tokens3D = board.tokens
	var on := await _frame_stats()
	tk.visible = false
	tk.marks.visible = false
	tk.effects.visible = false
	var off := await _frame_stats()
	tk.visible = true
	var sprites_only := await _frame_stats()
	tk.visible = false
	tk.marks.visible = true
	tk.effects.visible = true
	var marks_only := await _frame_stats()
	tk.visible = true
	var sprites := 0
	for s in tk._sprites.values():
		sprites += 1 if s.visible else 0
	var nodes := _count(tk) - 1
	var t0 := Time.get_ticks_usec()
	for i in 50:
		tk.sync()
	var sync_ms := (Time.get_ticks_usec() - t0) / 50000.0
	var r := {"draw_calls": on["draw"], "draw_calls_without_tokens": off["draw"], "draw_calls_sprites_only": sprites_only["draw"], "draw_calls_marks_only": marks_only["draw"], "objects": on["objects"], "frame_ms_avg": on["avg"],
		"frame_ms_p95": on["p95"], "frame_ms_p95_without_tokens": off["p95"], "token_sprites": sprites, "token_nodes": nodes,
		"items": tk.drawn_items.size(), "sync_ms": snappedf(sync_ms, 0.001), "floor_marks": tk._floor.size(), "intents": tk.intents.shown.size(),
		"overlay_nodes": _count(tk.marks) + _count(tk.effects)}
	results[label] = r
	print("TOKENS3D %s %s" % [label, JSON.stringify(r)])


func _frame_stats() -> Dictionary:
	await _frames(20)
	var times: Array = []
	var draws := 0
	var objects := 0
	var last := Time.get_ticks_usec()
	for i in FRAMES:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		draws = maxi(draws, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		objects = maxi(objects, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
	times.sort()
	var sum := 0.0
	for x in times:
		sum += x
	return {"draw": draws, "objects": objects, "avg": snappedf(sum / times.size(), 0.01), "p95": snappedf(times[int(times.size() * 0.95)], 0.01)}


static func _count(n: Node) -> int:
	var k := 1
	for c in n.get_children():
		k += _count(c)
	return k


## A 32x48 picture, unlit, on an empty square: its on-screen box at each zoom step must be
## exactly 32 x 48 times the zoom (whole pixels: scale.y = 1/cos(pitch), the snap).
func _probe_pixels() -> void:
	var img := Image.create_empty(32, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 1))
	var tex := ImageTexture.create_from_image(img)
	var tk: Tokens3D = board.tokens
	var s := tk._new_sprite()
	s.shaded = false
	var at := Vector2(GameState.players[GameState.player_order[0]]["pos"]) + Vector2(-1.63, 0.4)   # off-centre on purpose, in the open
	var ok := true
	var sizes: Array = []
	for z in [1.0, 2.0, 3.0, 4.0]:
		board.zoom_level = z
		await _frames(3)
		tk._set_picture(s, tex, at, Color.WHITE, 1.0, 1.0 / cos(tk.pitch()), 1.0)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var shot := get_viewport().get_texture().get_image()
		var box := _magenta_box(shot)
		sizes.append("x%d: %dx%d" % [int(z), box.size.x, box.size.y])
		ok = ok and box.size == Vector2i(32 * int(z), 48 * int(z))
	s.queue_free()
	results["pixel_probe"] = {"ok": ok, "sizes": sizes}
	print("TOKENS3D pixel_probe ok=%s %s" % [ok, ", ".join(sizes)])
	board.zoom_level = 2.0


static func _magenta_box(img: Image) -> Rect2i:
	var lo := Vector2i(100000, 100000)
	var hi := Vector2i(-1, -1)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.r > 0.9 and c.b > 0.9 and c.g < 0.1:
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	return Rect2i(lo, hi - lo + Vector2i.ONE) if hi.x >= 0 else Rect2i()
