class_name Tokens3DTests
extends RefCounted
## Tests for the 2.5D board's tokens (0.13.0 T2: scripts/view3d/tokens_3d.gd), against the STUB
## board under tests/ (tests/stub_board_3d_t2.gd) until T1's Board3D is merged: the sprite rules
## (Y billboard, pixel_size 1/32, nearest, alpha cut, the feet on the node's origin, scale.y =
## 1/cos(pitch), whole pixels on screen), every hero, creature and item at the square the
## Presenter shows it on (slides and lunges), creatures the party doesn't see not drawn, the
## anchors (feet on the floor, head = the picture's top, badge; null when not drawn), the hit
## flash and the rim baked into the picture, a dying creature fading, the floor rings, the
## camera shake, the node budget for 40 tokens (no node per badge, ring or status icon), the
## board's visibility hiding the marks, and nothing of it changing the state hash.
## Run from test_main.gd: await Tokens3DTests.run(self).

const STUB := "res://tests/stub_board_3d_t2.gd"
## The board the tests run on: T1's Board3D with every part in its slot once it exists, else the STUB.
static func board_path() -> String:
	return ViewSetting.BOARD_3D_PATH if ResourceLoader.exists(ViewSetting.BOARD_3D_PATH) else STUB

const SIZE := Vector2i(1280, 720)


static func run(t: Node) -> void:
	await _test_sprites_and_anchors(t)
	await _test_presenter_moves_the_nodes(t)
	await _test_budget(t)
	_test_baked_pictures(t)


## A board in a 1280x720 SubViewport, in the arena (ReadabilityTests' open floor), zoom 2.
static func _board(t: Node, zoom: float = 2.0) -> Array:
	var sv := SubViewport.new()
	sv.size = SIZE
	sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.add_child(sv)
	var b: BoardView = load(board_path()).new()
	b.reduce_motion = true
	b.zoom_level = zoom
	b._zoomed_by_hand = true   # a real Board3D fits the window otherwise
	b.focus_id = GameState.player_order[0]
	sv.add_child(b)
	b.refresh()
	for i in 3:
		await t.get_tree().process_frame
	return [sv, b]


static func _test_sprites_and_anchors(t: Node) -> void:
	ReadabilityTests._arena(["fighter", "wizard", "rogue"])
	var hero_id: String = GameState.player_order[0]
	var hp: Vector2i = GameState.players[hero_id]["pos"]
	var near := ReadabilityTests._creature("goblin", hp + Vector2i(2, 0))
	var far := ReadabilityTests._creature("goblin", hp + Vector2i(20, 0))   # awake, beyond sight
	var sleeper := CombatTests._creature("goblin", hp + Vector2i(-1, 3) - CombatTests.FAR, false)
	GameState.items.append({"id": "it1", "name": "Potion of Healing", "key": "potion_of_healing", "pos": hp + Vector2i(1, 1)})
	var before := GameState.state_hash()
	var made: Array = await _board(t)
	var sv: SubViewport = made[0]
	var b: BoardView = made[1]
	var tk: Tokens3D = b.tokens
	t.check(BoardView.conformance(b).is_empty(), "2.5D tokens: the board is a whole BoardView (%s)" % ", ".join(BoardView.conformance(b)))
	t.check(tk.get_parent() == b.world and tk.marks.get_parent() == b.overlay and tk.effects.get_parent() == b.overlay,
		"2.5D tokens: attach() puts the sprites in the 3D world and the marks and effects on the screen-space overlay")
	var cosp := cos(CameraRig.pitch())
	var rules_ok := true
	var place_ok := true
	var whole_ok := true
	for id in GameState.player_order:
		var s: Sprite3D = tk._sprites.get(id)
		if s == null or not s.visible:
			rules_ok = false
			continue
		rules_ok = rules_ok and s.billboard == BaseMaterial3D.BILLBOARD_FIXED_Y and is_equal_approx(s.pixel_size, 1.0 / 32.0) \
			and s.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST and s.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD \
			and s.shaded == Tokens3D.SHADED and s.centered and is_equal_approx(s.offset.y, s.texture.get_height() / 2.0 - Tokens3D.pad_of(s.texture)) \
			and absf(s.scale.y - 1.0 / cosp) < 1e-4 and is_equal_approx(s.scale.x, 1.0)
		var at: Vector2i = GameState.players[id]["pos"]
		var px := 1.0 / (32.0 * 2.0)   # a screen pixel at zoom 2, in squares
		place_ok = place_ok and absf(s.position.x - at.x) <= px / sin(CameraRig.pitch()) and absf(s.position.z - at.y) <= px / sin(CameraRig.pitch()) and s.position.y == 0.0
		var feet = b.token_anchor(id, "feet")
		whole_ok = whole_ok and feet != null and absf(feet.x - roundf(feet.x)) < 0.02 and absf(feet.y - roundf(feet.y)) < 0.02
	t.check(rules_ok, "2.5D tokens: every hero is a Y-billboard Sprite3D, pixel_size 1/32, nearest, alpha cut, feet on the origin, scale.y = 1/cos(pitch %d)" % CameraRig.PITCH_DEG)
	t.check(place_ok, "2.5D tokens: every hero stands at its square's centre, on the floor (within a screen pixel)")
	t.check(whole_ok, "2.5D tokens: a token at rest stands on whole screen pixels (snapped to the camera's pixel lattice)")
	var ns: Sprite3D = tk._sprites.get(near)
	var fs: Sprite3D = tk._sprites.get(far)
	var ss: Sprite3D = tk._sprites.get(sleeper)
	t.check(ns != null and ns.visible and (fs == null or not fs.visible) and b.token_anchor(far) == null and b.token_anchor(near) != null,
		"2.5D tokens: a creature the party sees is drawn, an awake one out of sight is not (and has no anchor)")
	t.check(ss != null and ss.visible and ss.modulate.r < 0.6, "2.5D tokens: a sleeping creature is drawn, dimmed")
	var items_drawn := tk.drawn_items.size()
	var item_sprite: Sprite3D = tk._item_sprites[0] if not tk._item_sprites.is_empty() else null
	t.check(items_drawn == 1 and item_sprite != null and item_sprite.visible and is_equal_approx(item_sprite.pixel_size, Tokens3D.ITEM_SCALE / 32.0)
		and item_sprite.position.z < float(hp.y + 1), "2.5D tokens: a floor item stands half size at the back of its square (%d drawn)" % items_drawn)
	# the anchors
	var z := tk.zoom_px()
	var feet = b.token_anchor(hero_id, "feet")
	var mid = b.token_anchor(hero_id, "center")
	var head = b.token_anchor(hero_id, "head")
	var badge = b.token_anchor(hero_id, "badge")
	var tall := tk.head_px(hero_id)
	t.check(feet != null and head != null and mid != null and badge != null and head.y < mid.y and mid.y < feet.y
		and absf((feet.y - head.y) - tall * z) < 0.01 and absf(feet.x - head.x) < 0.01 and badge.x > feet.x and badge.y < feet.y
		and b.token_anchor("nobody") == null, "2.5D tokens: head above centre above feet, %.0f art px tall at zoom %.1f; the badge at the lower right; no anchor for an unknown id" % [tall, z])
	t.check(absf(z - 2.0) < 0.001, "2.5D tokens: zoom_px() reads the camera's zoom (%.3f)" % z)
	t.check(feet != null and (feet as Vector2).distance_to(b.point_to_screen(Vector2(hp))) < 0.6 and b.screen_to_tile(feet) == hp,
		"2.5D tokens: the feet are on the hero's square (point_to_screen, and picked back to it)")
	t.check(b.point_to_screen(Vector2(hp), 1.0).y < b.point_to_screen(Vector2(hp)).y, "2.5D tokens: point_to_screen lifts a point by its height")
	# the figures' rectangles for picking: the hero's covers its head, nearest first
	var rects := tk.figure_rects()
	var mine: Array = rects.filter(func(r): return r["id"] == hero_id)
	var depth_ok := true
	for i in range(1, rects.size()):
		depth_ok = depth_ok and rects[i - 1]["depth"] <= rects[i]["depth"]
	t.check(mine.size() == 1 and (mine[0]["rect"] as Rect2).grow(0.5).has_point(head) and mine[0]["square"] == hp and depth_ok and tk.sprite_of(far) == null,
		"2.5D tokens: figure_rects() gives each drawn figure's picture on screen, nearest the camera first (T4 picks a click on a head)")
	# rings on the floor: the player's ring per hero, the focus ring, and a highlight
	var rings := tk._floor.keys().filter(func(k): return str(k).begins_with("ring|")).size()
	t.check(rings == GameState.player_order.size() and tk._floor.has("focus|" + hero_id), "2.5D tokens: each hero's ring and the focus ring lie on the floor (%s)" % ", ".join(tk._floor.keys()))
	b.highlight_id = near
	await t.get_tree().process_frame
	var hl: Sprite3D = tk._floor.get("highlight|" + near)
	t.check(hl != null and hl.axis == Vector3.AXIS_Y and absf(hl.position.y - Tokens3D.MARK_Y) < 1e-6 and not hl.shaded,
		"2.5D tokens: the turn bar's highlight is a flat square on the creature's floor, unlit")
	b.highlight_id = ""
	await t.get_tree().process_frame
	t.check(not tk._floor.has("highlight|" + near), "2.5D tokens: the highlight goes when the pointer leaves the chip")
	# no node per mark: the overlay holds the two layers, IntentIcons' logic and the stamps' atlas (a SubViewport and its painter), not one a token
	var overlay_nodes := _count(tk.marks) + _count(tk.effects)
	t.check(overlay_nodes <= 6, "2.5D tokens: badges, statuses and letters are drawn, not nodes (%d overlay nodes)" % overlay_nodes)
	# the board hidden (a menu): the marks go with it
	b.visible = false
	t.check(not tk.marks.is_visible_in_tree() and not tk.effects.is_visible_in_tree(), "2.5D tokens: the marks hide with the board")
	b.visible = true
	t.check(GameState.state_hash() == before, "2.5D tokens: drawing changes no state (view only)")
	sv.queue_free()
	await t.get_tree().process_frame


static func _count(n: Node) -> int:
	var k := 1
	for c in n.get_children():
		k += _count(c)
	return k


## Slides, lunges, flashes, a dying creature's fade and the camera shake, driven by the
## Presenter's own events with a fake clock.
static func _test_presenter_moves_the_nodes(t: Node) -> void:
	ReadabilityTests._arena(["fighter", "cleric"])
	var hero_id: String = GameState.player_order[0]
	var hp: Vector2i = GameState.players[hero_id]["pos"]
	var gob := ReadabilityTests._creature("goblin", hp + Vector2i(1, 0))
	var made: Array = await _board(t)
	var sv: SubViewport = made[0]
	var b: BoardView = made[1]
	var tk: Tokens3D = b.tokens
	b.set_process(false)   # the test drives the Presenter's clock
	tk.set_process(false)
	var pr: Presenter = b.presenter
	GameState.players[hero_id]["pos"] = hp + Vector2i(0, 1)   # the rules moved it; the Presenter shows the step
	pr.push({"type": "moved", "actor": hero_id, "from": hp, "to": hp + Vector2i(0, 1)})
	pr.advance(Presenter.DURATIONS["moved"] * 0.5, b._truth)
	tk.sync()
	var s: Sprite3D = tk._sprites[hero_id]
	var mid_z := s.position.z
	pr.advance(1.0, b._truth)
	tk.sync()
	t.check(mid_z > hp.y + 0.2 and mid_z < hp.y + 0.95 and absf(s.position.z - (hp.y + 1)) < 0.02,
		"2.5D tokens: a step slides the hero's node between the squares (z %.2f halfway, %.2f after)" % [mid_z, s.position.z])
	var base_tex: Texture2D = tk._sprites[gob].texture
	pr.push({"type": "attack", "attacker": gob, "target": hero_id, "hit": true, "crit": false, "damage": 3})
	pr.advance(Presenter.DURATIONS["attack"] * 0.5, b._truth)
	tk.sync()
	var g: Sprite3D = tk._sprites[gob]
	var lunge := g.position.x - float(hp.x + 1)
	pr.advance(1.0, b._truth)
	tk.sync()
	t.check(lunge < -0.15 and absf(g.position.x - (hp.x + 1)) < 0.02, "2.5D tokens: an attack lunges the creature's node toward its target and back (%.2f)" % lunge)
	pr.flashes.clear()   # the blow's own flash on the hero
	tk.sync()
	var hero_tex: Texture2D = tk._sprites[hero_id].texture
	pr.flashes[gob] = 0.3
	pr.flashes[hero_id] = 0.3
	tk.sync()
	var lit_g: Texture2D = tk._sprites[gob].texture
	var lit_h: Texture2D = tk._sprites[hero_id].texture
	t.check(lit_g != base_tex and lit_h != hero_tex and _brightest(lit_g) > _brightest(base_tex) and tk._sprites[gob].modulate == Color.WHITE,
		"2.5D tokens: a hit flashes the picture brighter (a baked copy: a Sprite3D's modulate stops at 1)")
	pr.flashes.clear()
	tk.sync()
	t.check(tk._sprites[gob].texture == base_tex and tk._sprites[hero_id].texture == hero_tex, "2.5D tokens: after the flash the plain picture is back")
	# a dying creature fades: its ghost drawn with the alpha cut off
	var spec: Dictionary = GameState.monsters[gob]
	GameState.monsters.erase(gob)
	GameState._rebuild_indexes()
	pr.push({"type": "monster_die", "actor": gob, "pos": spec["pos"], "name": spec["name"], "key": spec["key"]})
	pr.advance(Presenter.DURATIONS["monster_die"] * 0.5, b._truth)
	tk.sync()
	var ghost: Sprite3D = tk._sprites.get(gob)
	t.check(ghost != null and ghost.visible and ghost.alpha_cut == SpriteBase3D.ALPHA_CUT_DISABLED and ghost.modulate.a < 0.9 and ghost.modulate.a > 0.1,
		"2.5D tokens: a dying creature fades out (alpha %.2f)" % (ghost.modulate.a if ghost else -1.0))
	pr.advance(1.0, b._truth)
	tk.sync()
	t.check(not tk._sprites.has(gob), "2.5D tokens: once its death has played the creature's node is gone")
	# the shake: the camera's offsets move with the Presenter's shake and come back
	var cam: Camera3D = b.camera
	var h0 := cam.h_offset
	b.reduce_motion = false
	pr.shake = 0.1
	tk._clock = 0.37
	tk._apply_shake(pr)
	var moved := absf(cam.h_offset - h0) + absf(cam.v_offset)
	pr.shake = 0.0
	tk._apply_shake(pr)
	var back := absf(cam.h_offset - h0) < 1e-6 and absf(cam.v_offset) < 1e-6
	b.reduce_motion = true
	pr.shake = 0.1
	tk._apply_shake(pr)
	var calm := absf(cam.h_offset - h0) < 1e-6
	pr.shake = 0.0
	if not tk.shake_camera and b.get("rig") is CameraRig:
		# on Board3D the camera rig shakes the camera (Tokens3D.shake_camera off): the tokens
		# leave the offsets alone, the rig's follow() wobbles with the shake and comes back
		var rig: CameraRig = b.get("rig")
		var vp := Vector2(SIZE)
		var focus_at := rig.focus
		rig.follow(focus_at, true, 0.016, vp, rig.zoom_shown, false, 0.0, 0.0)
		var still := rig.position
		rig._clock = 0.37
		rig.follow(focus_at, true, 0.016, vp, rig.zoom_shown, false, 0.0, 0.1)
		var shaken := rig.position
		rig.follow(focus_at, true, 0.016, vp, rig.zoom_shown, false, 0.0, 0.0)
		var calm_back := rig.position.is_equal_approx(still)
		rig.follow(focus_at, true, 0.016, vp, rig.zoom_shown, true, 0.0, 0.1)
		moved = 1.0 if not shaken.is_equal_approx(still) and absf(cam.h_offset - h0) < 1e-6 else 0.0
		back = calm_back
		calm = rig.position.is_equal_approx(still)
	t.check(moved > 0.0 and back and calm, "2.5D tokens: a crit shakes the camera and stops; none with reduce motion")
	sv.queue_free()
	await t.get_tree().process_frame


## The picture's summed brightness (opaque pixels).
static func _brightest(tex: Texture2D) -> float:
	var img := tex.get_image()
	var sum := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			if p.a > 0.5:
				sum += p.r + p.g + p.b
	return sum


## 40 creatures and six heroes in one room: one node each, and the floor marks bounded.
static func _test_budget(t: Node) -> void:
	ReadabilityTests._arena(["fighter", "wizard", "rogue", "cleric", "fighter", "wizard"])
	var hp: Vector2i = GameState.players[GameState.player_order[0]]["pos"]
	var keys := ["goblin", "skeleton", "zombie", "bandit", "cultist"]
	var n := 0
	for dy in range(-4, 0):
		for dx in range(-1, 13):
			if n >= 40:
				continue
			ReadabilityTests._creature(keys[n % keys.size()], hp + Vector2i(dx, dy))
			n += 1
	CombatTests._fight(GameState.player_order[0])
	var made: Array = await _board(t, 1.0)
	var sv: SubViewport = made[0]
	var b: BoardView = made[1]
	var tk: Tokens3D = b.tokens
	b.refresh_intents(true)
	await t.get_tree().process_frame
	var shown := 0
	for s in tk._sprites.values():
		shown += 1 if s.visible else 0
	var nodes := _count(tk) - 1
	t.check(shown == 46 and nodes <= 46 + 10, "2.5D tokens: 40 creatures and 6 heroes in view: %d sprites, %d nodes in all with the floor rings (budget 56)" % [shown, nodes])
	t.check(_count(tk.marks) + _count(tk.effects) <= 6 and not tk.intents.shown.is_empty(),
		"2.5D tokens: in that fight the intents, badges and statuses add no nodes (%d foes show an intent)" % tk.intents.shown.size())
	sv.queue_free()
	await t.get_tree().process_frame


## The rim and the flash baked into a picture keep its feet where they were.
static func _test_baked_pictures(t: Node) -> void:
	var img := Image.create_empty(32, 48, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(10, 8, 12, 40), Color(0.05, 0.05, 0.06))   # a dark figure, feet on the bottom row
	var tex := ImageTexture.create_from_image(img)
	var dark_floor := Color(0.09, 0.08, 0.1)
	var rimmed := Tokens3D.rimmed_texture(tex, dark_floor, Palette.FOE)
	t.check(rimmed != tex and rimmed.get_width() == 34 and rimmed.get_height() == 50 and Tokens3D.pad_of(rimmed) == 1.0
		and absf(Tokens3D.texture_head(rimmed) - Tokens3D.texture_head(tex) - 1.0) < 0.01 and Tokens3D.texture_head(tex) == 40.0,
		"2.5D tokens: a dark creature over a dark floor gets a one-pixel rim baked in, its feet in the same place")
	t.check(Tokens3D.rimmed_texture(tex, Color(0.8, 0.78, 0.7), Palette.FOE) == tex,
		"2.5D tokens: no rim where the picture already reads over the floor")
	t.check(Tokens3D.flashed_texture(tex, Color(2.5, 2.5, 2.5)) == Tokens3D.flashed_texture(tex, Color(2.5, 2.5, 2.5)), "2.5D tokens: a flash picture is made once and cached")
	var ring := Tokens3D.mark_texture("ring_player")
	t.check(ring.get_width() == Tokens3D.MARK_RES and ring.get_image().get_pixel(Tokens3D.MARK_RES / 2, Tokens3D.MARK_RES / 2).a > 0.4
		and ring.get_image().get_pixel(1, 1).a == 0.0, "2.5D tokens: the player's ring texture is a filled disc with its edge, clear outside")
