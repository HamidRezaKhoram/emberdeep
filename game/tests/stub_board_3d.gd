extends BoardView
## STUB (0.13.0 T4, tests only; not shipped: tests/* is excluded from exports). A minimal 2.5D
## board for T4's parts (picking.gd, overlays_3d.gd, occlusion.gd) until T1's Board3D
## (scripts/view3d/board_3d.gd) merges: the contract's coordinates (square (x, y) centred on
## (x, 0, y), tile 1.0), an orthographic Camera3D at PITCH 55 and YAW 0 placed as camera_rig.gd
## will (target + (sin yaw cos P, sin P, cos yaw cos P) * 40, look_at), camera.size =
## viewport height / (TILE * zoom), whole-number zoom steps; floors as per-square quads, walls
## (tops and faces) as one MultiMesh per material with cutaway.gdshader; tokens as Y-billboard
## Sprite3Ds (pixel_size 1/32, feet on the square's centre, scale.y = 1 / cos P). It is drawn
## plainly (no fog, no torches: T3's), only enough to see and test the overlays, the picking
## and the cut-away. Once Board3D exists the tests use it instead (BoardViewTests.board_3d_path).
##
## The hook lines Board3D needs are exactly the ones in _ready() and the delegating methods
## below (marked "T4 hook").

const PITCH := CameraRig.PITCH_DEG
const YAW := CameraRig.YAW_DEG
const DISTANCE := 40.0
const WALL_COLOR := Color("6b6276")

var world := Node3D.new()
var camera := Camera3D.new()
var overlay := Node2D.new()
var picking := Picking3D.new()
var overlays := Overlays3D.new()
var occlusion := Occlusion3D.new()
var wall_h := 1.5 / cos(deg_to_rad(PITCH))
var _seen: Dictionary = {}
var _eyes: Array = []
var _built: DungeonGenerator
var _built_revealed := -1
var _geometry := Node3D.new()
var _tokens: Dictionary = {}   # id -> Sprite3D
var _mats: Dictionary = {}
var _target := Vector2.ZERO


func _ready() -> void:
	add_child(world)
	world.add_child(_geometry)
	world.add_child(camera)
	add_child(overlay)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.05
	camera.far = 200.0
	camera.current = true
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.055, 0.043, 0.035)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1, 1, 1)
	env.environment = e
	world.add_child(env)
	get_viewport().canvas_transform = Transform2D.IDENTITY
	# T4 hook: Board3D's _ready creates and attaches the three parts
	picking.attach(self, world, camera, overlay)
	overlays.attach(self, world, camera, overlay)
	occlusion.attach(self, world, camera, overlay)
	if not GameState.game_event.is_connected(presenter.push):
		GameState.game_event.connect(presenter.push)
	_place_camera(true)


# --- T4 hook: the delegations -----------------------------------------------------------------

func tile_to_screen(p: Vector2i) -> Vector2:
	return picking.tile_to_screen(p)


func screen_to_tile(screen: Vector2) -> Vector2i:
	return picking.screen_to_tile(screen)


func point_to_screen(at: Vector2, height: float = 0.0) -> Vector2:
	return picking.point_to_screen(at, height)


func point_to_local(at: Vector2, height: float = 0.0) -> Vector2:
	return Overlays3D.point_to_local(at, height)


func local_to_point(local: Vector2) -> Vector2:
	return Overlays3D.local_to_point(local)


func attach_overlay(node: CanvasItem) -> void:
	overlays.attach_floor(node)


func _overlays_changed() -> void:
	if overlays.board != null:
		overlays.refresh()


# --- the rest of the contract, plainly ---------------------------------------------------------

func refresh() -> void:
	presenter.mark_stale()
	var d: DungeonGenerator = GameState.dungeon
	if d != null:
		var ch: Array[Vector2i] = []
		d.take_changes(ch)
		if d != _built or d.revealed.size() != _built_revealed or not ch.is_empty():
			_build(d)
	update_light()
	_sync_tokens()
	overlays.refresh()


func reload_art() -> void:
	art.clear()
	_mats.clear()
	_built = null
	refresh()


func redraw() -> void:
	overlays.refresh()


func redraw_tokens() -> void:
	_sync_tokens()


func refresh_intents(_force: bool = false) -> void:
	pass


func update_light(_delta: float = 0.0) -> void:
	var d: DungeonGenerator = GameState.dungeon
	if d == null:
		return
	var eyes: Array = []
	for id in GameState.player_order:
		var h: Dictionary = GameState.players[id]
		if not h.get("dead", false):
			eyes.append(Vector2i(h["pos"]))
	if eyes != _eyes or _seen.is_empty():
		_eyes = eyes
		_seen = Lighting.visible_from(d, eyes, GameData.balance.sight_tiles)
		seen_changed.emit()


func token_anchor(id: String, part: String = "center"):
	var at = _subject_pos(id)
	if at == null:
		return null
	var p := Vector2(at)
	var h := _token_height(id)
	match part:
		"feet":
			return point_to_screen(p)
		"head":
			return point_to_screen(p, h)
		"badge":
			return point_to_screen(p) + Vector2(0.31 * picking.square_px(), 0)
	return point_to_screen(p, h * 0.5)


func visible_tiles() -> Rect2i:
	var size := get_viewport().get_visible_rect().size
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in [Vector2.ZERO, Vector2(size.x, 0), Vector2(0, size.y), size]:
		var f := picking.screen_to_point(c)
		lo = Vector2(minf(lo.x, f.x), minf(lo.y, f.y))
		hi = Vector2(maxf(hi.x, f.x), maxf(hi.y, f.y))
	# walls south of the screen's bottom stand up into it
	var south := ceili(wall_h / tan(deg_to_rad(PITCH))) + 1
	var a := Vector2i(floori(lo.x) - 2, floori(lo.y) - 2)
	var b := Vector2i(ceili(hi.x) + 2, ceili(hi.y) + 2 + south)
	return Rect2i(a, b - a)


func camera_focus() -> Vector2:
	return _target


func seen_tiles() -> Dictionary:
	return _seen


func _fog_visible_changed(_on: bool) -> void:
	pass


func zoom_by(steps: float) -> void:
	_zoomed_by_hand = true
	zoom_level = clampf(roundf(zoom_level) + signf(steps), 1.0, ZOOM_MAX)


func fit_zoom() -> float:
	return maxf(1.0, floorf(super.fit_zoom()))


func _process(delta: float) -> void:
	presenter.advance(delta, _truth)
	_tick_peek(delta)
	if not _zoomed_by_hand:
		zoom_level = fit_zoom()
	_place_camera(reduce_motion)
	_sync_tokens()


## The camera on the followed creature, the map area left of the HUD and under the top bar.
func _place_camera(cut: bool) -> void:
	var at = _subject_pos(camera_subject())
	if at != null:
		_target = Vector2(at) if cut else _target.lerp(Vector2(at), 0.25)
	var vp := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1280, 720)
	camera.size = vp.y / (TILE * maxf(zoom_level, 0.25))
	var per := TILE * maxf(zoom_level, 0.25)   # screen px per world unit across
	var shift := Vector3(hud_width / 2.0 / per, 0, 0)
	var p := deg_to_rad(PITCH)
	var y := deg_to_rad(YAW)
	var target3 := Vector3(_target.x, 0, _target.y) + Basis(Vector3.UP, y) * shift
	camera.position = target3 + Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * DISTANCE
	camera.look_at(target3, Vector3.UP)
	# under the turn bar: the target sits in the middle of what is left below it
	camera.position += camera.basis.y * (top_reserve / 2.0 / per)


# --- drawing, plainly ----------------------------------------------------------------------

func _texture(stem: String) -> Texture2D:
	var v := art.textures(stem)
	return null if v.is_empty() else v[0]


func _material(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	var m: Material
	if key.begins_with("cut:"):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/cutaway.gdshader")
		var tex := _texture("tiles/" + key.substr(4))
		sm.set_shader_parameter("use_texture", tex != null)
		sm.set_shader_parameter("albedo_tex", tex)
		var col := Color.WHITE
		if tex == null:
			col = WALL_COLOR.darkened(0.25 if key == "cut:wall_face" else (0.4 if key == "cut:wall_side" else 0.0))
		sm.set_shader_parameter("albedo_color", col)
		occlusion.use_material(sm)
		m = sm
	else:
		var st := StandardMaterial3D.new()
		st.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		st.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		var tex := _texture("tiles/" + key)
		if tex != null:
			st.albedo_texture = tex
		else:
			st.albedo_color = Color("3a3442")
		m = st
	_mats[key] = m
	return m


func _top_key(t: int) -> String:
	match t:
		DungeonGenerator.Tile.FLOOR:
			return "floor"
		DungeonGenerator.Tile.STAIRS_DOWN:
			return "stairs_down"
		DungeonGenerator.Tile.RUBBLE:
			return "rubble"
		DungeonGenerator.Tile.DOOR_OPEN:
			return "door_open"
	return "wall"


func _build(d: DungeonGenerator) -> void:
	_built = d
	_built_revealed = d.revealed.size()
	for c in _geometry.get_children():
		c.queue_free()
	var lists := {}   # material key -> [Transform3D]
	for p in d.revealed:
		var t := d.get_tile(p)
		var c := Vector3(p.x, 0, p.y)
		if not Occlusion3D.stands(d, p):
			_add(lists, _top_key(t), Transform3D(Basis(), c))
			continue
		_add(lists, "cut:" + ("wall" if t == DungeonGenerator.Tile.WALL or t == DungeonGenerator.Tile.DOOR_SECRET else "door_closed"), Transform3D(Basis(), c + Vector3(0, wall_h, 0)))
		for side in [[Vector2i(0, 1), 0.0, "cut:wall_face"], [Vector2i(1, 0), PI / 2, "cut:wall_side"], [Vector2i(-1, 0), -PI / 2, "cut:wall_side"], [Vector2i(0, -1), PI, "cut:wall_side"]]:
			# a face toward a standing neighbour is hidden inside it, until that neighbour fades
			# (Occlusion3D): then the camera-facing one (+Z at yaw 0) shows instead of a hole
			if Occlusion3D.stands(d, p + side[0]) and side[0] != Vector2i(0, 1):
				continue
			var b := Basis(Vector3.UP, side[1]).scaled(Vector3(1, wall_h, 1))
			_add(lists, side[2], Transform3D(b, c + Vector3(side[0].x * 0.5, wall_h * 0.5, side[0].y * 0.5)))
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	for key in lists:
		var list: Array = lists[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = quad if str(key).contains("face") or str(key).contains("side") else plane
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _material(key)
		_geometry.add_child(mmi)


static func _add(lists: Dictionary, key: String, xf: Transform3D) -> void:
	if not lists.has(key):
		lists[key] = []
	lists[key].append(xf)


func _token_texture(id: String) -> Texture2D:
	if GameState.players.has(id):
		var h: Dictionary = GameState.players[id]
		var doll := hero_token(h)
		if doll != null:
			return doll
		var s: Array = hero_texture(str(h.get("class", "")))
		if s[0] != null:
			return s[0]
	elif GameState.monsters.has(id):
		var tex := monster_texture(str(GameState.monsters[id]["key"]), id)
		if tex != null:
			return tex
	var img := Image.create_empty(32, 48, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(8, 4, 16, 44), Color("c9a25a") if GameState.players.has(id) else Palette.FOE)
	return ImageTexture.create_from_image(img)


func _token_height(id: String) -> float:
	var s: Sprite3D = _tokens.get(id)
	var px := 48.0 if s == null or s.texture == null else float(s.texture.get_height())
	return px / TILE / cos(deg_to_rad(PITCH))


## The Sprite3D of a creature (Occlusion3D's sprite lookup, as T2's tokens_3d will offer).
func sprite_of(id: String) -> GeometryInstance3D:
	return _tokens.get(id)


func _sync_tokens() -> void:
	var want := {}
	for id in Picking3D.figure_ids():
		var at = _subject_pos(id)
		if at == null:
			continue
		want[id] = true
		var s: Sprite3D = _tokens.get(id)
		if s == null:
			s = Sprite3D.new()
			s.texture = _token_texture(id)
			s.pixel_size = 1.0 / TILE
			s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			s.shaded = false
			s.centered = true
			s.offset = Vector2(0, s.texture.get_height() / 2.0)
			s.scale = Vector3(1, 1.0 / cos(deg_to_rad(PITCH)), 1)
			s.set_meta("token_id", id)
			s.add_to_group("tokens_3d")
			world.add_child(s)
			_tokens[id] = s
		s.position = Vector3(at.x, 0, at.y)
	for id in _tokens.keys():
		if not want.has(id):
			_tokens[id].queue_free()
			_tokens.erase(id)
