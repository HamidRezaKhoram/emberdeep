class_name Tokens3D
extends Node3D
## The 2.5D board's tokens (0.13.0 T2, ROADMAP 0.13.0 "Tokens", DESIGN_NOTES 9.8): heroes'
## paper dolls (HeroLooks), creatures and floor items standing on their squares as Y-billboard
## Sprite3Ds, and every mark the top-down board draws on or around a token (the player's ring,
## the active, focus and highlight rings, the hero's number badge, status and Concentration
## icons, Bloodied, the duplicate's letter, the intent icons, the peddler) plus the Presenter's
## floaters, rings and projectiles. View only: it reads GameState and the Presenter, never
## changes them.
##
## Where things are drawn (view-contract.md 4 and 5):
## - a creature, hero or floor item: one Sprite3D each, pixel_size 1 / TILE, BILLBOARD_FIXED_Y,
##   nearest filtering, alpha cut DISCARD, its feet on the node's origin (offset.y = the texture's
##   height / 2), the node at the board point (x, 0, y) the Presenter shows it at (slides and
##   lunges included), snapped to the screen's pixel lattice, and scale.y = 1 / cos(pitch) so a
##   32x48 picture shows as 32x48 whole pixels at zoom 1. A flash bakes a brightened copy of the
##   picture (Sprite3D's modulate can't go above 1), a dark creature over its biome's floor a
##   rimmed copy (BiomeLook's contrast ladder), both cached. A dying creature fades with the alpha
##   cut off. A creature the party doesn't see is not drawn (BoardView.shows_creature).
## - rings on the floor (the player's ring, the turn's ring, focus, highlight; a foe's square):
##   flat Sprite3Ds a hair above the floor, so the figure stands over them (at most ten).
## - everything else on a 2D node in screen space under the board's overlay (`marks`, and
##   `effects` above it), placed with Camera3D.unproject_position at the token's anchors and
##   scaled by the zoom, drawn with the top-down board's own helpers (StatusIcons, TurnBar,
##   IntentIcons, UiTheme): no node and no draw call per token for them.
## Off-screen creatures and items get no sprite (the camera's floor rectangle with a margin).
##
## Board3D (T1) calls: attach() once, refresh() on every GameState change, reload_art(),
## redraw(), redraw_tokens(), refresh_intents(); and delegates token_anchor() and
## point_to_screen() here. The rest happens in _process (it runs after Board3D's, which advances
## the Presenter, as a child of its world).

const TILE := 32
## Tokens are not lit by the torches (0.13.0 integration: 0.12.0's rule, figures keep their
## colours; lit, heroes washed out yellow beside a torch). The fog still never draws them where
## the party doesn't see. One constant.
const SHADED := false
## The soft shadow under each standing figure: radius in squares, darkness (alpha), and its
## height above the floor (under the rings). All of them are one MultiMesh: one draw call.
const SHADOW_RADIUS := 0.34
const SHADOW_ALPHA := 0.42
const SHADOW_Y := 0.008
## A floor item stands half size (whole pixels at zoom 2 and 4) at the back of its square, so a
## creature standing on it stands in front of it.
const ITEM_SCALE := 0.5
const ITEM_BACK := 0.22
## The floor marks' height above the floor (they draw under the tokens' feet).
const MARK_Y := 0.02
## The top-down board's colours (MapView's FLASH_MONSTER, FLASH_HERO).
const FLASH_MONSTER := Color(2.5, 2.5, 2.5)
const FLASH_HERO := Color(2.2, 0.6, 0.5)
const SLEEP_MOD := Color(0.55, 0.55, 0.6)
## The top of a token without art (a disc or a square card), in art pixels above its feet.
const CARD_HEAD := 32.0
## Camera shake: art pixels the camera moves at shake 1 (MapView: 24).
const SHAKE_PX := 24.0
const CACHE_MAX := 256

var board: BoardView
var camera: Camera3D
var overlay: Node2D
## The 2D layers in the overlay: token marks and intents, then the Presenter's effects above.
var marks: _Marks
var effects: _Effects
var intents: IntentIcons
## Shake the camera with the Presenter's shake (through h_offset / v_offset, added to whatever
## the camera rig sets). Board3D sets it false if its camera rig shakes the camera itself.
var shake_camera := true

## id -> Sprite3D of a hero, creature or dying creature (ghost)
var _sprites: Dictionary = {}
## the floor items' sprites, reused in order
var _item_sprites: Array = []
## "kind|id" -> Sprite3D lying on the floor
var _floor: Dictionary = {}
## Every figure's floor shadow, one MultiMesh (see SHADOW_*).
var _shadows: MultiMeshInstance3D
## id -> {at: Vector2 (board point), head: art px above the feet, kind, ...}: the tokens drawn
## this frame, for the marks and the anchors
var drawn: Dictionary = {}
## the floor items drawn: [{at: Vector2, item}]
var drawn_items: Array = []
var _dirty := true
var _key: Array = []
var _view_key: Array = []
var _clock := 0.0
var _shake := Vector2.ZERO
## textures made here (rimmed, flashed, fallback cards, floor rings), by key
static var _made: Dictionary = {}
## texture instance id -> art pixels from its bottom row to its top opaque row
static var _heads: Dictionary = {}


## Puts the tokens under `world` (3D) and their marks under `overlay` (a Node2D in screen space,
## above the 3D view). `camera` is the board's orthographic Camera3D.
func attach(b: BoardView, world: Node3D, cam: Camera3D, ov: Node2D) -> void:
	board = b
	camera = cam
	overlay = ov
	name = "Tokens3D"
	if get_parent() != world:
		if get_parent() != null:
			get_parent().remove_child(self)
		world.add_child(self)
	marks = _Marks.new()
	marks.name = "TokenMarks"
	marks.tokens = self
	ov.add_child(marks)
	effects = _Effects.new()
	effects.name = "TokenEffects"
	effects.tokens = self
	effects.z_index = 10   # floaters over the floor overlays and pings, as in the top-down view
	ov.add_child(effects)
	intents = IntentIcons.new()
	intents.view = b
	intents.visible = false   # its logic only (which foe shows what); marks draws the icons
	marks.add_child(intents)
	if not b.seen_changed.is_connected(_on_seen_changed):
		b.seen_changed.connect(_on_seen_changed)
	if _shadows == null:
		_shadows = _make_shadows()
		add_child(_shadows)
	_dirty = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_EXIT_TREE:
		_unshake()
	if what == NOTIFICATION_PREDELETE:
		for n in [marks, effects]:
			if is_instance_valid(n):
				n.queue_free()


# --- what Board3D calls --------------------------------------------------------------------

## GameState changed (`gs` is GameState; ignored, read through the autoload): tokens, marks
## and intents are brought up to date on the next frame.
func refresh(_gs = null) -> void:
	_dirty = true
	if intents:
		intents.refresh()
	_redraw_marks()


## The same state drawn again (palette, UI scale).
func redraw() -> void:
	_dirty = true
	if marks and marks.stamps:
		marks.stamps.clear()   # a palette or UI change: the badges' colours
	_redraw_marks()


## The Presenter's ghosts changed outside an animation.
func redraw_tokens() -> void:
	_dirty = true
	_redraw_marks()


func refresh_intents(force: bool = false) -> void:
	if intents:
		intents.refresh(force)
	_redraw_marks()


## F8: forget the pictures made from art (the board clears its AssetLibrary and HeroLooks).
func reload_art() -> void:
	clear_cache()
	if intents:
		intents.reload_art()
	if marks and marks.stamps:
		marks.stamps.clear()
	for s in _sprites.values():
		s.queue_free()
	_sprites.clear()
	_dirty = true


static func clear_cache() -> void:
	_made.clear()
	_heads.clear()


## The screen point of board point `at` at `height` squares above the floor (BoardView's
## point_to_screen for the 2.5D board).
func point_to_screen(at: Vector2, height: float = 0.0) -> Vector2:
	if camera == null or not camera.is_inside_tree():
		return Vector2.ZERO
	return camera.unproject_position(Vector3(at.x, height, at.y))


## The screen point of a drawn token's part (BoardView.ANCHORS): "feet" on the floor at the
## square the Presenter shows it on, "head" the top of the picture, "center" between them,
## "badge" its lower right (the hero's number); null when it isn't drawn (out of sight,
## unknown id, the camera not ready).
func token_anchor(id: String, part: String = "center"):
	if board == null or camera == null or not camera.is_inside_tree():
		return null
	var at = board._subject_pos(id)
	if at == null:
		if not board.presenter.ghosts.has(id) or not drawn.has(id):
			return null
		at = drawn[id]["at"]
	var head := head_px(id)
	var feet := feet_screen(Vector2(at))
	var z := zoom_px()
	match part:
		"feet":
			return feet
		"head":
			return feet - Vector2(0, head * z)
		"badge":
			return feet + Vector2(10.0, -6.0) * z
	return feet - Vector2(0, head * 0.5 * z)


## The drawn figures' screen rectangles, nearest the camera first (for T4's picking: a click on
## a figure's upper half picks its square; and its outlines): [{id, square: Vector2i, rect:
## Rect2 (the picture's opaque height and full width), sprite: Sprite3D}].
func figure_rects() -> Array:
	var out: Array = []
	if camera == null or not camera.is_inside_tree():
		return out
	var z := zoom_px()
	for id in drawn:
		var e: Dictionary = drawn[id]
		var s: Sprite3D = _sprites.get(id)
		if s == null or not s.visible or s.texture == null:
			continue
		var feet := feet_screen(e["at"])
		var w := float(s.texture.get_width()) * z
		var h := float(e["head"]) * z
		out.append({"id": id, "square": Vector2i(Vector2(e["at"]).round()), "rect": Rect2(feet - Vector2(w / 2.0, h), Vector2(w, h)), "sprite": s,
			"depth": camera.global_position.distance_to(s.global_position)})
	out.sort_custom(func(a, b): return a["depth"] < b["depth"])
	return out


## The Sprite3D drawing creature or hero `id` now, or null (T4's outline pass).
func sprite_of(id: String) -> Sprite3D:
	var s: Sprite3D = _sprites.get(id)
	return s if s != null and s.visible else null


## The screen point of a token's feet standing at board point `at`: where its sprite stands,
## snapped to the pixel lattice as the sprite is, so the marks stay on the picture's pixels.
func feet_screen(at: Vector2) -> Vector2:
	if camera == null or not camera.is_inside_tree():
		return Vector2.ZERO
	return camera.unproject_position(snap_to_pixels(Vector3(at.x, 0.0, at.y)))


## Art pixels from a token's feet to the top of its picture (a card without art: CARD_HEAD).
func head_px(id: String) -> float:
	if drawn.has(id):
		return float(drawn[id]["head"])
	var tex := _texture_of(id)
	return texture_head(tex) if tex != null else CARD_HEAD


## Screen pixels per art pixel now (BoardView.zoom_level's meaning, from the camera).
func zoom_px() -> float:
	if camera == null or camera.size <= 0.0:
		return 1.0
	return _viewport_size().y / (camera.size * TILE)


## The camera's pitch below the horizon, radians (55 degrees by default; camera_rig.gd's).
func pitch() -> float:
	if camera == null:
		return CameraRig.pitch()
	return asin(clampf(camera.global_transform.basis.z.y, -1.0, 1.0))


# --- every frame ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	if board == null or camera == null or not camera.is_inside_tree():
		return
	var pr: Presenter = board.presenter
	var animating := pr.animating()
	var key := [board.highlight_id, board.focus_id, GameState.current_actor(), GameState.mode, _area(), snappedf(pitch(), 0.0001),
		snappedf(zoom_px(), 0.0001), GameState.dungeon, GameState.event_seq, GameState.log_seq]
	if animating or _dirty or key != _key:
		_key = key
		_dirty = false
		sync()
		_redraw_marks()
	_apply_shake(pr)
	var vk := [camera.global_transform, camera.size, camera.h_offset, camera.v_offset, _viewport_size()]
	if vk != _view_key:
		_view_key = vk
		_redraw_marks()
	elif animating:
		_redraw_marks()


func _redraw_marks() -> void:
	if marks:
		marks.queue_redraw()
	if effects:
		effects.queue_redraw()


func _on_seen_changed() -> void:
	_dirty = true
	refresh_intents(true)


## Brings every sprite to what the board shows now: who is drawn, where, with which picture.
func sync() -> void:
	drawn.clear()
	drawn_items.clear()
	var used := {}
	var used_floor := {}
	var d: DungeonGenerator = GameState.dungeon
	if d != null and board != null:
		var pr: Presenter = board.presenter
		var area := _area()
		var active := GameState.current_actor()
		var sy := 1.0 / maxf(0.05, cos(pitch()))
		var n_items := 0
		var per_square := {}
		for it in GameState.items:
			var p: Vector2i = it["pos"]
			if not area.has_point(p):
				continue
			var k := int(per_square.get(p, 0))
			per_square[p] = k + 1
			if k >= 3:
				continue
			var at := Vector2(p) + Vector2([0.0, -0.2, 0.2][k], -ITEM_BACK)
			_place_item(n_items, it, at, sy)
			drawn_items.append({"at": at, "item": it})
			n_items += 1
		for i in range(n_items, _item_sprites.size()):
			_item_sprites[i].visible = false
		for id in GameState.monsters:
			var m: Dictionary = GameState.monsters[id]
			if not area.has_point(m["pos"]):
				continue
			var at = pr.position_of(id, m["pos"])
			if at == null or not board.shows_creature(Vector2i(Vector2(at).round()), m.get("awake", true)):
				continue
			_place_monster(id, Vector2(at), str(m["key"]), str(m["name"]), m.get("awake", true), pr.flashes.has(id), 1.0, sy)
			used[id] = true
			if id == active:
				used_floor[_floor_mark("active|" + id, "square_active", Vector2(at), Palette.ACTIVE)] = true
			if id == board.highlight_id:
				used_floor[_floor_mark("highlight|" + id, "square_highlight", Vector2(at), Color(UiTheme.CANDLE, 0.9))] = true
		for id in pr.ghosts:
			var g: Dictionary = pr.ghosts[id]
			var gat: Vector2 = pr.visual.get(id, Vector2(g["pos"]))
			if not board.shows_creature(Vector2i(gat.round()), true):
				continue
			_place_monster(id, gat, str(g.get("key", "")), str(g["name"]), true, false, float(g["alpha"]), sy)
			used[id] = true
		for id in GameState.player_order:
			var h: Dictionary = GameState.players[id]
			var at = pr.position_of(id, h["pos"])
			if at == null:
				continue
			_place_hero(id, Vector2(at), h, pr.flashes.has(id), pr.flash_colors.get(id, Color()), sy, used_floor)
			used[id] = true
			if id == active:
				used_floor[_floor_mark("active|" + id, "ring_active", Vector2(at), Palette.ACTIVE)] = true
			elif id == board.focus_id:
				used_floor[_floor_mark("focus|" + id, "ring_focus", Vector2(at), Color.WHITE)] = true
			if id == board.highlight_id:
				used_floor[_floor_mark("highlight|" + id, "ring_highlight", Vector2(at), Color(UiTheme.CANDLE, 0.9))] = true
	else:
		for s in _item_sprites:
			s.visible = false
	for id in _sprites.keys():
		if used.has(id):
			continue
		var gone: bool = board == null or not (GameState.monsters.has(id) or GameState.players.has(id) or board.presenter.ghosts.has(id))
		if gone:
			_sprites[id].queue_free()
			_sprites.erase(id)
		else:
			_sprites[id].visible = false
	for k in _floor.keys():
		if not used_floor.has(k):
			_floor[k].queue_free()
			_floor.erase(k)
	_update_shadows()


## The figures' shadows: a soft dark disc on the floor under each drawn creature and hero (a
## dying one's fades with it), so a figure reads as standing in the room, not pasted on it.
func _update_shadows() -> void:
	if _shadows == null:
		return
	var mm := _shadows.multimesh
	var list: Array = []
	for id in drawn:
		var e: Dictionary = drawn[id]
		var s: Sprite3D = _sprites.get(id)
		if s != null and s.visible:
			list.append([Vector2(e["at"]), float(e.get("alpha", 1.0)) * (0.5 if e.get("dead", false) else 1.0)])
	mm.instance_count = list.size()
	for i in list.size():
		var at: Vector2 = list[i][0]
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * SHADOW_RADIUS * 2.0), Vector3(at.x, SHADOW_Y, at.y)))
		mm.set_instance_color(i, Color(0, 0, 0, SHADOW_ALPHA * float(list[i][1])))
	_shadows.visible = list.size() > 0


static func _make_shadows() -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Shadows"
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = plane
	mmi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = shadow_texture()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = -1   # under the floor rings (transparent too)
	m.disable_receive_shadows = true
	mmi.material_override = m
	# the camera culls by the whole level's box: the shadows move every frame
	mmi.custom_aabb = AABB(Vector3(-4096, -1, -4096), Vector3(8192, 2, 8192))
	return mmi


## A soft disc, opaque in the middle, fading to nothing at the edge (white: the instance colour
## darkens it).
static func shadow_texture() -> Texture2D:
	var k := "shadow"
	if _made.has(k):
		return _made[k]
	var n := 64
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) / 2.0
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c) / (n / 2.0)
			if d < 1.0:
				var a := clampf((1.0 - d) / 0.55, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a * a * (3.0 - 2.0 * a)))
	var t := ImageTexture.create_from_image(img)
	_remember(k, t)
	return t


func _place_hero(id: String, at: Vector2, h: Dictionary, flash: bool, flash_color: Color, sy: float, used_floor: Dictionary) -> void:
	var c: Color = Palette.hero(int(h["color"]))
	var dead: bool = h.get("dead", false)
	var down := int(h["hp"]) <= 0
	var doll: Texture2D = hero_picture(h)
	var sprite: Array = [null, false] if doll != null else class_picture(str(h.get("class", "")))
	var tex: Texture2D
	var mod := Color.WHITE
	var card := false
	if doll != null:
		tex = doll
		# the player's ring at the feet: whatever cloak the hero wears, the colour says whose it is
		var ring := c if not dead else Color("2a2a2a")
		var edge := ring if dead else BiomeLook.readable(ring, board.floor_color_at(Vector2i(at.round())))
		used_floor[_floor_mark("ring|" + id, "ring_player", at, edge)] = true
		if dead:
			mod = Color(0.25, 0.25, 0.25)
		elif down:
			mod = Color(0.45, 0.45, 0.45)
	elif sprite[0] != null:
		tex = sprite[0]
		mod = c if sprite[1] else Color.WHITE
		if dead:
			mod = Color(0.25, 0.25, 0.25)
		elif down:
			mod = mod.darkened(0.6)
	else:
		tex = card_texture("disc")
		card = true
		mod = c
		if dead:
			mod = Color("2a2a2a")
		elif down:
			mod = c.darkened(0.6)
		else:
			mod = BiomeLook.readable(c, board.floor_color_at(Vector2i(at.round())))
	if flash:
		# the top-down board's flash: the picture times FLASH_HERO (or the event's colour x 1.6)
		var fc := FLASH_HERO if flash_color.a == 0.0 else flash_color * 1.6
		if card:
			mod = Color("ff5040") if flash_color.a == 0.0 else flash_color
		else:
			tex = flashed_texture(tex, Color(mod.r * fc.r, mod.g * fc.g, mod.b * fc.b))
			mod = Color.WHITE
	var s := _sprite(id)
	_set_picture(s, tex, at, mod, 1.0, sy, 1.0)
	drawn[id] = {"at": at, "head": texture_head(tex), "kind": "hero", "card": card, "name": str(h["name"]),
		"color": int(h["color"]), "dead": dead}


func _place_monster(id: String, at: Vector2, key: String, mname: String, awake: bool, flash: bool, alpha: float, sy: float) -> void:
	var tex: Texture2D = monster_picture(key, id) if key != "" else null
	var mod := Color.WHITE
	var card := false
	if tex != null:
		mod = Color.WHITE if awake else SLEEP_MOD
		# 0.12.0 T3: a creature too dark for this biome's floor gets a thin rim in the foes' colour
		var rim := Palette.FOE if awake else Palette.FOE.darkened(0.3)
		tex = rimmed_texture(tex, board.floor_color_at(Vector2i(at.round())), rim)
		if flash:
			tex = flashed_texture(tex, FLASH_MONSTER)
			mod = Color.WHITE
	else:
		card = true
		tex = card_texture("square")
		mod = BiomeLook.readable(Palette.FOE, board.floor_color_at(Vector2i(at.round()))) if awake else Palette.FOE.darkened(0.5)
		if flash:
			mod = Color.WHITE
	mod.a = alpha
	var s := _sprite(id)
	_set_picture(s, tex, at, mod, alpha, sy, 1.0)
	drawn[id] = {"at": at, "head": texture_head(tex), "kind": "monster", "card": card, "name": mname,
		"awake": awake, "alpha": alpha}


func _place_item(i: int, it: Dictionary, at: Vector2, sy: float) -> void:
	while _item_sprites.size() <= i:
		var s := _new_sprite()
		s.name = "Item%d" % _item_sprites.size()
		_item_sprites.append(s)
	var s: Sprite3D = _item_sprites[i]
	var tex: Texture2D = board.floor_item_texture(it)
	var mod := Color.WHITE
	if tex == null:
		tex = card_texture("disc")
		mod = Color("ffd36b")
	else:   # 0.12.0 T3: a dark icon over this biome's floor gets a candle-light rim
		tex = rimmed_texture(tex, board.floor_color_at(it["pos"]), UiTheme.CANDLE)
	_set_picture(s, tex, at, mod, 1.0, sy, ITEM_SCALE)


func _sprite(id: String) -> Sprite3D:
	if _sprites.has(id):
		return _sprites[id]
	var s := _new_sprite()
	s.name = "Token_" + id
	_sprites[id] = s
	return s


func _new_sprite() -> Sprite3D:
	var s := Sprite3D.new()
	s.pixel_size = 1.0 / TILE
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.shaded = SHADED
	s.centered = true
	add_child(s)
	return s


## Sets a standing sprite: `tex` with its feet on board point `at`, `scale` of full size.
func _set_picture(s: Sprite3D, tex: Texture2D, at: Vector2, mod: Color, alpha: float, sy: float, scale_k: float) -> void:
	if s.texture != tex:
		s.texture = tex
	var h := float(tex.get_height())
	var off := Vector2(0, h / 2.0 - pad_of(tex))
	if s.offset != off:
		s.offset = off
	s.pixel_size = scale_k / TILE
	s.scale = Vector3(1.0, sy, 1.0)
	s.position = snap_to_pixels(Vector3(at.x, 0.0, at.y))
	s.modulate = mod
	var cut := SpriteBase3D.ALPHA_CUT_DISCARD if alpha >= 1.0 else SpriteBase3D.ALPHA_CUT_DISABLED
	if s.alpha_cut != cut:
		s.alpha_cut = cut
	s.visible = true


## A flat mark on the floor under a token (a ring or a square), returning its key.
func _floor_mark(k: String, shape: String, at: Vector2, col: Color) -> String:
	var s: Sprite3D = _floor.get(k)
	if s == null:
		s = Sprite3D.new()
		s.name = "Floor_" + k.replace("|", "_")
		s.axis = Vector3.AXIS_Y
		s.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		s.shaded = false
		s.transparent = true
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		s.double_sided = true
		add_child(s)
		_floor[k] = s
	var tex := mark_texture(shape)
	s.texture = tex
	s.pixel_size = float(MARKS[shape][0]) / float(tex.get_width())
	s.position = Vector3(at.x, MARK_Y, at.y)
	s.modulate = col
	s.visible = true
	return k


## The texture a token would show (for an anchor asked before the first sync).
func _texture_of(id: String) -> Texture2D:
	if board == null:
		return null
	if GameState.players.has(id):
		var h: Dictionary = GameState.players[id]
		var doll: Texture2D = hero_picture(h)
		return doll if doll != null else class_picture(str(h.get("class", "")))[0]
	if GameState.monsters.has(id):
		var m: Dictionary = GameState.monsters[id]
		return monster_picture(str(m["key"]), id)
	return null


## T5's standing pictures (AssetLibrary, 32x48, feet at the bottom centre), else the board's
## square ones (which stand as cards): a hero's paper doll, a hero without looks by class, a
## creature (its variant picked by id, as the top-down board picks it).
func hero_picture(h: Dictionary) -> Texture2D:
	var a: AssetLibrary = board.art
	if a != null and a.has_method("standing_hero"):
		var t: Texture2D = a.standing_hero(h)
		if t != null:
			return t
	return board.hero_token(h)


func class_picture(cls: String) -> Array:
	var a: AssetLibrary = board.art
	if a != null and a.has_method("standing_hero_texture"):
		var r: Array = a.standing_hero_texture(cls, board.level_biome)
		if r[0] != null:
			return r
	return board.hero_texture(cls)


func monster_picture(key: String, id: String) -> Texture2D:
	var a: AssetLibrary = board.art
	if a != null and a.has_method("standing_token"):
		var t: Texture2D = a.standing_token("monster", key, board.level_biome, id)
		if t != null:
			return t
	return board.monster_texture(key, id)


## Moves a floor point (y = 0) the least so it projects onto the screen's whole-pixel lattice
## (the camera rig snaps the camera to the same lattice), so a token never shimmers.
func snap_to_pixels(pos: Vector3) -> Vector3:
	if camera == null or not camera.is_inside_tree():
		return pos
	var px := camera.size / maxf(1.0, _viewport_size().y)
	var r := camera.global_transform.basis.x
	var u := camera.global_transform.basis.y
	var a := pos.dot(r)
	var b := pos.dot(u)
	var da := roundf(a / px) * px - a
	var db := roundf(b / px) * px - b
	var det := r.x * u.z - r.z * u.x
	if absf(det) < 1e-6:
		return pos
	return pos + Vector3((da * u.z - r.z * db) / det, 0.0, (r.x * db - da * u.x) / det)


## The squares the camera shows on the floor, with a margin of two (tall figures, sliding ones).
func _area() -> Rect2i:
	if camera == null or not camera.is_inside_tree():
		return Rect2i()
	var vs := _viewport_size()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in [Vector2.ZERO, Vector2(vs.x, 0), Vector2(0, vs.y), vs]:
		var o := camera.project_ray_origin(c)
		var n := camera.project_ray_normal(c)
		if absf(n.y) < 1e-4:
			continue
		var p := o + n * (-o.y / n.y)
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
	if lo.x == INF:
		return Rect2i()
	var a := Vector2i(floori(lo.x) - 2, floori(lo.y) - 2)
	return Rect2i(a, Vector2i(ceili(hi.x) + 3, ceili(hi.y) + 4) - a)


func _viewport_size() -> Vector2:
	if camera == null or not camera.is_inside_tree():
		return Vector2(1280, 720)
	return camera.get_viewport().get_visible_rect().size


## Shakes the camera (h_offset / v_offset, in world units) by the Presenter's shake, as the
## top-down board shakes its Camera2D's offset; nothing with reduce motion.
func _apply_shake(pr: Presenter) -> void:
	var want := Vector2.ZERO
	if shake_camera and pr.shake > 0.0 and not board.reduce_motion:
		want = Vector2(sin(_clock * 93.0), cos(_clock * 71.0)) * pr.shake * SHAKE_PX / TILE
	if want == _shake:
		return
	camera.h_offset += want.x - _shake.x
	camera.v_offset += want.y - _shake.y
	_shake = want


func _unshake() -> void:
	if camera != null and is_instance_valid(camera) and _shake != Vector2.ZERO:
		camera.h_offset -= _shake.x
		camera.v_offset -= _shake.y
	_shake = Vector2.ZERO


# --- pictures made here --------------------------------------------------------------------

## Art pixels from a texture's bottom row (its feet) up to its top opaque row, and its padding.
static func texture_head(tex: Texture2D) -> float:
	if tex == null:
		return CARD_HEAD
	var k := tex.get_instance_id()
	if not _heads.has(k):
		var img := tex.get_image()
		var head := float(tex.get_height())
		if img != null and not img.is_empty():
			if img.is_compressed():
				img = img.duplicate() as Image
				img.decompress()
			var used := img.get_used_rect()
			if used.size.y > 0:
				head = float(tex.get_height() - used.position.y)
		_heads[k] = head - pad_of(tex)
	return _heads[k]


## Rows of padding a made texture has under its feet (a rimmed copy: 1).
static func pad_of(tex: Texture2D) -> float:
	return float(tex.get_meta("feet_pad", 0)) if tex != null else 0.0


## `tex` with a one-pixel rim in `rim` (made readable over `floor`) when it is too dark over
## that floor (BiomeLook.needs_rim), else `tex` itself: BiomeLook.draw_rimmed baked.
static func rimmed_texture(tex: Texture2D, floor: Color, rim: Color) -> Texture2D:
	if not BiomeLook.needs_rim(tex, floor):
		return tex
	var rc := BiomeLook.readable(rim, floor)
	rc.a = rim.a * 0.9
	var k := "rim|%d|%s" % [tex.get_instance_id(), rc.to_html()]
	if _made.has(k):
		return _made[k]
	var src := _rgba(tex)
	if src == null:
		return tex
	var w := src.get_width()
	var h := src.get_height()
	var out := Image.create_empty(w + 2, h + 2, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a > 0.5:
				for o in [Vector2i(0, 1), Vector2i(2, 1), Vector2i(1, 0), Vector2i(1, 2)]:
					out.set_pixel(x + o.x, y + o.y, rc)
	out.blend_rect(src, Rect2i(0, 0, w, h), Vector2i(1, 1))
	var t := ImageTexture.create_from_image(out)
	t.set_meta("feet_pad", 1)
	_remember(k, t)
	return t


## `tex` with every pixel times `mul` (clamped), as a CanvasItem modulate above 1 brightens:
## the hit flash, which a Sprite3D's modulate can't do.
static func flashed_texture(tex: Texture2D, mul: Color) -> Texture2D:
	var k := "flash|%d|%s" % [tex.get_instance_id(), "%.2f,%.2f,%.2f" % [mul.r, mul.g, mul.b]]
	if _made.has(k):
		return _made[k]
	var img := _rgba(tex)
	if img == null:
		return tex
	img = img.duplicate() as Image
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			if p.a > 0.0:
				img.set_pixel(x, y, Color(minf(1.0, p.r * mul.r), minf(1.0, p.g * mul.g), minf(1.0, p.b * mul.b), p.a))
	var t := ImageTexture.create_from_image(img)
	t.set_meta("feet_pad", tex.get_meta("feet_pad", 0))
	_remember(k, t)
	return t


## A token without art (white, tinted by modulate), standing on its lowest row: "disc" (a hero:
## MapView's circle of 0.4) or "square" (a creature: MapView's 24 px square).
static func card_texture(kind: String) -> Texture2D:
	var k := "card|" + kind
	if _made.has(k):
		return _made[k]
	var img := Image.create_empty(TILE, TILE, false, Image.FORMAT_RGBA8)
	if kind == "square":   # standing on its bottom edge
		img.fill_rect(Rect2i(4, 8, TILE - 8, TILE - 8), Color.WHITE)
	else:
		var r := TILE * 0.4
		var centre := Vector2(TILE / 2.0, TILE - r)   # resting on the floor
		for y in TILE:
			for x in TILE:
				var dd := Vector2(x + 0.5, y + 0.5).distance_to(centre)
				if dd <= r:
					img.set_pixel(x, y, Color(1, 1, 1, clampf(r - dd + 0.5, 0.0, 1.0)))
	var t := ImageTexture.create_from_image(img)
	_remember(k, t)
	return t


## The floor marks: [size in squares, shape, radius or half side in squares, line width in art px,
## fill alpha] (MapView's: the player's ring 0.42 filled at 0.55 with a 2.5 px edge, the turn's
## ring 0.55 x 2.5, focus 0.55 x 1, highlight 0.68 x 2; a foe's square: the tile less 1 px x 2.5,
## highlighted 3 px out x 2).
const MARKS := {
	"ring_player": [1.0, "circle", 0.42, 2.5, 0.55],
	"ring_active": [1.25, "circle", 0.55, 2.5, 0.0],
	"ring_focus": [1.25, "circle", 0.55, 1.0, 0.0],
	"ring_highlight": [1.5, "circle", 0.68, 2.0, 0.0],
	"square_active": [1.25, "square", 0.5 - 1.0 / 32.0, 2.5, 0.0],
	"square_highlight": [1.5, "square", 0.5 + 3.0 / 32.0, 2.0, 0.0],
}
## Texture pixels per square for the floor marks (smooth at zoom 4).
const MARK_RES := 128


static func mark_texture(shape: String) -> Texture2D:
	var k := "mark|" + shape
	if _made.has(k):
		return _made[k]
	var spec: Array = MARKS[shape]
	var n := int(float(spec[0]) * MARK_RES)
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	var k_px := float(MARK_RES)   # texture px per square
	var rad := float(spec[2]) * k_px
	var half_w := float(spec[3]) / TILE * k_px / 2.0
	var fill := float(spec[4])
	var c := Vector2(n, n) / 2.0
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5) - c
			var dist := p.length() if spec[1] == "circle" else maxf(absf(p.x), absf(p.y))
			var edge := clampf(half_w + 0.5 - absf(dist - rad), 0.0, 1.0)
			var inside := fill * clampf(rad - dist + 0.5, 0.0, 1.0)
			var a := maxf(edge, inside)
			if a > 0.0:
				img.set_pixel(x, y, Color(1, 1, 1, a))
	var t := ImageTexture.create_from_image(img)
	_remember(k, t)
	return t


static func _rgba(tex: Texture2D) -> Image:
	var img := tex.get_image()
	if img == null or img.is_empty():
		return null
	img = img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img


static func _remember(k: String, t: Texture2D) -> void:
	if _made.size() >= CACHE_MAX:
		_made.clear()
	_made[k] = t


# --- the marks: badges, statuses, Bloodied, letters, intents, peddlers ---------------------

## Token marks in screen space: every badge, status icon, letter, intent icon and Bloodied mark
## is a stamp, drawn once by the top-down board's own helpers into one atlas (_Stamps) at the
## zoom's whole scale, then placed at its token's anchor as a textured rect from that atlas, so
## all of them batch into a few draw calls however many tokens stand in view.
class _Marks:
	extends Node2D
	var tokens: Tokens3D
	var stamps: _Stamps
	var _peddlers: Array = []

	func _ready() -> void:
		stamps = _Stamps.new()
		stamps.name = "Stamps"
		add_child(stamps)

	func _draw() -> void:
		var t := tokens
		if t == null or t.board == null or t.camera == null or GameState.dungeon == null:
			_hide_peddlers(0)
			return
		var z := t.zoom_px()
		stamps.use_scale(z)
		for id in t.drawn:
			var e: Dictionary = t.drawn[id]
			var feet := t.feet_screen(e["at"])
			var head := float(e["head"])
			if e["kind"] == "hero":
				var h: Dictionary = GameState.players.get(id, {})
				if e["card"]:   # no art: the hero's initial on its disc
					_stamp("initial|%s|ink" % str(e["name"]).left(1), feet, Vector2(0, -13), z)
				if not e["dead"]:   # the hero's number (1-6) in its colour, at the figure's lower right
					_stamp("badge|%d" % int(e["color"]), feet, Vector2(10, -6), z)
				if not h.is_empty():
					_statuses(h, feet, head, z)
			elif float(e["alpha"]) >= 1.0 and GameState.monsters.has(id):
				var m: Dictionary = GameState.monsters[id]
				if e["card"]:
					_stamp("initial|%s|white" % str(e["name"]).left(1), feet, Vector2(0, -12), z)
				if e["awake"] and Rules.is_bloodied(int(m["hp"]), int(m["max_hp"])):
					# Bloodied (SRD 5.2.1): an open ring round the figure and the crack, the turn bar's mark
					_stamp("bloodied", feet, Vector2(0, -head * 0.5), z)
				_statuses(m, feet, head, z)
				var letter := TurnBar.letter_of(id)   # 0.9.0 T2: "Goblin A", as on its turn-bar chip
				if letter != "":
					_stamp("letter|" + letter, feet, Vector2(-16 + 5.5, -11 + 5.5), z)
		_intents(z)
		_draw_peddlers(z)

	## One stamp centred at `feet` + `off` (art pixels) at zoom `z`; skipped until the atlas has it.
	func _stamp(key: String, feet: Vector2, off: Vector2, z: float) -> void:
		var src := stamps.region(key)
		if src.size.x <= 0.0:
			return
		var side := _Stamps.CELL * z
		draw_texture_rect_region(stamps.texture(), Rect2(feet + off * z - Vector2(side, side) * 0.5, Vector2(side, side)), src)

	## Status icons (conditions, Concentration) along the figure's top, three and a "+N"
	## (StatusIcons.draw_row's layout: 10 art px each, 1 apart, from the top-left corner).
	func _statuses(c: Dictionary, feet: Vector2, head: float, z: float) -> void:
		if not c.has("conditions") and c.get("concentration", null) == null:
			return
		var items := StatusIcons.of(c)
		var x := -18.0
		for i in mini(items.size(), 3):
			_stamp("status|" + str(items[i]["id"]), feet, Vector2(x + 5.0, -head - 4.0 + 5.0), z)
			x += 11.0
		if items.size() > 3:
			_stamp("plus|%d" % mini(9, items.size() - 3), feet, Vector2(x + 5.0, -head - 4.0 + 5.0), z)

	## Each foe's intent over its head, with its target's badge (IntentIcons' layout).
	func _intents(z: float) -> void:
		var it_layer: IntentIcons = tokens.intents
		if it_layer == null or it_layer.shown.is_empty():
			return
		var pr: Presenter = tokens.board.presenter
		for id in it_layer.shown:
			if not GameState.monsters.has(id) or (pr.busy() and pr.shown_actor == id) or not tokens.drawn.has(id):
				continue
			var e: Dictionary = tokens.drawn[id]
			var feet := tokens.feet_screen(e["at"])
			var it: Dictionary = it_layer.shown[id]
			var center := Vector2(0, -float(e["head"]) - IntentIcons.LIFT + IntentIcons.SIDE / 2.0)
			var hero: Dictionary = GameState.players.get(str(it.get("target", "")), {})
			if not hero.is_empty():
				center.x -= 6.0   # room for the target's badge
			_stamp("intent|" + IntentPreview.icon(it), feet, center, z)
			if not hero.is_empty():
				_stamp("tbadge|%d" % int(hero["color"]), feet, center + Vector2(IntentIcons.SIDE / 2.0 + 1.0 + 5.5, -1.0 + 5.5), z)

	## The peddler at the stair landings (ShopScreen.draw_peddlers), standing on its square: each
	## drawn by a child node placed so the tile's art pixels map to the screen at the zoom.
	func _draw_peddlers(z: float) -> void:
		var n := 0
		var area := tokens._area()
		for r in Shop.peddler_rooms(GameState):
			var p := Shop.peddler_tile(GameState, int(r))
			if not area.has_point(p) or not GameState.dungeon.revealed.get(p, false):
				continue
			while _peddlers.size() <= n:
				var c := _Peddler.new()
				add_child(c)
				_peddlers.append(c)
			var node: _Peddler = _peddlers[n]
			node.tile = p
			# the figure's feet (its tile's centre plus 0.36 of a tile) on the square's centre
			node.position = tokens.feet_screen(Vector2(p)) - (Vector2(p * TILE) + Vector2(16, 16 + 11.52)) * z
			node.scale = Vector2(z, z)
			node.visible = true
			node.queue_redraw()
			n += 1
		_hide_peddlers(n)

	func _hide_peddlers(from: int) -> void:
		for i in range(from, _peddlers.size()):
			_peddlers[i].visible = false


## The marks' atlas: each stamp (a key such as "status|prone", "badge|2", "intent|strike",
## "letter|A", "bloodied") drawn once into a CELL x CELL art-pixel cell of a SubViewport at the
## zoom's whole scale, by the same helpers the top-down board draws with. A new key is added on
## first use and shows from the next frame; a new scale, palette or art draws them all again.
class _Stamps:
	extends Node
	const CELL := 40.0          # art pixels a cell (the Bloodied ring is 32 across, plus its width)
	const COLUMNS := 16
	var vp := SubViewport.new()
	var painter := _Painter.new()
	var keys: Array = []
	var _index: Dictionary = {}
	var _scale := 0             # the scale being drawn
	var _shown_scale := 0       # the scale the texture holds
	var _shown := 0             # keys the texture holds
	var _pending := false

	func _ready() -> void:
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.size = Vector2i(16, 16)
		add_child(vp)
		painter.stamps = self
		vp.add_child(painter)

	func texture() -> Texture2D:
		return vp.get_texture()

	## The scale stamps are drawn at: the zoom's, whole (1-4), so they map pixel for pixel.
	func use_scale(z: float) -> void:
		var s := clampi(int(ceilf(z - 0.01)), 1, 4)
		if s != _scale:
			_scale = s
			_render()

	## Draws every stamp again (a palette or art change).
	func clear() -> void:
		keys.clear()
		_index.clear()
		_shown = 0
		_render()

	## The source rect of `key` in the atlas as it is now, or an empty rect until it is drawn.
	func region(key: String) -> Rect2:
		var i: int = _index.get(key, -1)
		if i < 0:
			i = keys.size()
			keys.append(key)
			_index[key] = i
			_render()
		if i >= _shown or _shown_scale <= 0:
			return Rect2()
		var side := CELL * _shown_scale
		return Rect2(Vector2(i % COLUMNS, i / COLUMNS) * side, Vector2(side, side))

	func _render() -> void:
		if _pending or _scale <= 0:
			return
		_pending = true
		_render_now.call_deferred()

	func _render_now() -> void:
		var side := int(CELL * _scale)
		var rows := maxi(1, ceili(float(keys.size()) / COLUMNS))
		var want := Vector2i(side * COLUMNS, side * rows)
		if vp.size != want:
			vp.size = want
		painter.scale_px = _scale
		painter.count = keys.size()
		painter.queue_redraw()
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var drawn_scale := _scale
		var drawn_count := keys.size()
		await RenderingServer.frame_post_draw
		_pending = false
		_shown_scale = drawn_scale
		_shown = drawn_count
		if drawn_scale != _scale or drawn_count != keys.size():
			_render()   # more keys (or another scale) asked for meanwhile
		var p := get_parent()
		if p is CanvasItem:
			(p as CanvasItem).queue_redraw()


## Draws the stamps into the atlas, each centred in its cell, in art pixels times scale_px.
class _Painter:
	extends Node2D
	var stamps: _Stamps
	var scale_px := 1
	var count := 0

	func _draw() -> void:
		var side := _Stamps.CELL * scale_px
		for i in mini(count, stamps.keys.size()):
			var c := (Vector2(i % _Stamps.COLUMNS, i / _Stamps.COLUMNS) + Vector2(0.5, 0.5)) * side
			draw_set_transform(c, 0.0, Vector2(scale_px, scale_px))
			_stamp(str(stamps.keys[i]))
		draw_set_transform(Vector2.ZERO)

	func _stamp(key: String) -> void:
		var part := key.split("|")
		var font := ThemeDB.fallback_font
		match part[0]:
			"badge":   # MapView's hero badge: 12 px, its number in ink on the colour
				var i := int(part[1])
				var col := Palette.hero(i)
				var r := Rect2(Vector2(-6, -6), Vector2(12, 12))
				draw_rect(r.grow(1), Color(0.05, 0.03, 0.04, 0.85))
				draw_rect(r, col)
				draw_string(font, r.position + Vector2(0, 10), Palette.hero_badge(i), HORIZONTAL_ALIGNMENT_CENTER, 12, 11, Palette.ink_on(col))
			"tbadge":   # IntentIcons' target badge: 11 px
				var i := int(part[1])
				var col := Palette.hero(i)
				var r := Rect2(Vector2(-5.5, -5.5), Vector2(11, 11))
				draw_rect(r.grow(1), Color(0.05, 0.03, 0.04, 0.9))
				draw_rect(r, col)
				draw_string(font, r.position + Vector2(0, 9.5), Palette.hero_badge(i), HORIZONTAL_ALIGNMENT_CENTER, 11, 10, Palette.ink_on(col))
			"status":
				StatusIcons.draw(self, part[1], Rect2(Vector2(-5, -5), Vector2(10, 10)))
			"plus":
				var p := Vector2(-5, 3.5)
				draw_string_outline(font, p, "+" + part[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 3, Color(0, 0, 0, 0.85))
				draw_string(font, p, "+" + part[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UiTheme.INK)
			"intent":
				IntentIcons.draw_icon(self, part[1], Vector2.ZERO, IntentIcons.SIDE, stamps_art())
			"letter":
				TurnBar.draw_letter(self, Vector2(-5.5, -5.5), part[1], 11.0)
			"bloodied":
				draw_arc(Vector2.ZERO, 16.0, 0.3, TAU - 0.3, 24, Color(Palette.BLOODIED, 0.85), 1.5, true)
				TurnBar.draw_crack(self, Vector2(32 * 0.16, -32 * 0.1), 32 * 0.3)
			"initial":
				draw_string(font, Vector2(-16, 7), part[1], HORIZONTAL_ALIGNMENT_CENTER, 32, 16, Color.BLACK if part[2] == "ink" else Color.WHITE)

	func stamps_art() -> AssetLibrary:
		var m := stamps.get_parent()
		if m != null and m.get("tokens") != null and m.tokens.board != null:
			return m.tokens.board.art
		return null


class _Peddler:
	extends Node2D
	var tile := Vector2i.ZERO

	func _draw() -> void:
		ShopScreen.draw_peddlers(self, Rect2i(tile, Vector2i.ONE), TILE)


# --- the Presenter's effects: floaters, rings, projectiles -------------------------------

## The Presenter's floating numbers and words, expanding rings (on the floor) and shots in
## flight, in screen space above everything (MapView's _EffectsLayer, placed by projection).
class _Effects:
	extends Node2D
	var tokens: Tokens3D

	func _draw() -> void:
		var t := tokens
		if t == null or t.board == null or t.camera == null or not t.camera.is_inside_tree():
			return
		var pr: Presenter = t.board.presenter
		var z := t.zoom_px()
		var flat := sin(t.pitch())   # a circle on the floor shows this flat
		for r in pr.rings:
			var k := 1.0 - float(r["t"]) / float(r["dur"])
			var radius := lerpf(float(r["from"]), float(r["to"]), 1.0 - (1.0 - k) * (1.0 - k)) * TILE
			var col: Color = r["color"]
			col.a = 1.0 - k
			draw_set_transform(t.point_to_screen(Vector2(r["pos"])), 0.0, Vector2(z, z * flat))
			draw_arc(Vector2.ZERO, radius, 0, TAU, 32, col, float(r["width"]), true)
		for p in pr.projectiles:
			_projectile(p, z)
		for f in pr.floaters:
			var rise := Presenter.floater_rise(f)
			var col: Color = f["color"]
			col.a = clampf(float(f["t"]) / 0.3, 0.0, 1.0)
			var size := int(f.get("size", 15))
			var text := str(f["text"])
			var width := maxf(TILE * 5, UiTheme.font("damage").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 8.0)
			# from the top of a standing token on that square (MapView: the tile's top edge)
			draw_set_transform(t.point_to_screen(Vector2(f["pos"])), 0.0, Vector2(z, z))
			UiTheme.draw_text(self, Vector2(-width * 0.5, -CARD_HEAD - 4 - rise), text, "damage", width, col, HORIZONTAL_ALIGNMENT_CENTER, maxi(4, size / 4), size)
		draw_set_transform(Vector2.ZERO)

	## An arrow, a fire bolt (chest high) or a falling flame (a column of light onto the target).
	func _projectile(p: Dictionary, z: float) -> void:
		var chest := Vector2(0, -CARD_HEAD * 0.5 * z)
		var b: Vector2 = tokens.point_to_screen(Vector2(p["to"])) + chest
		var a: Vector2 = tokens.point_to_screen(Vector2(p["from"])) + chest
		if str(p["kind"]) == "flame":
			a = b - Vector2(0, 2.5 * TILE * z)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(z, z))
		a /= z
		b /= z
		var k := float(p["k"])
		var at := a.lerp(b, k)
		var col: Color = p["color"]
		var dir := (b - a).normalized() if b != a else Vector2.RIGHT
		match str(p["kind"]):
			"arrow":
				draw_line(at - dir * 12.0, at, col, 2.0, true)
				draw_line(at, at - dir * 6.0 + dir.orthogonal() * 3.5, col, 2.0, true)
				draw_line(at, at - dir * 6.0 - dir.orthogonal() * 3.5, col, 2.0, true)
			"bolt":
				for i in 4:
					var back := at - dir * (5.0 * i)
					draw_circle(back, 6.0 - i * 1.2, Color(col, 0.85 - i * 0.2))
				draw_circle(at, 3.0, Color("fff2c0"))
			_:
				draw_rect(Rect2(Vector2(b.x - 5, a.y), Vector2(10, maxf(2.0, at.y - a.y))), Color(col, 0.55))
				draw_circle(at, 7.0, Color(col, 0.9))
