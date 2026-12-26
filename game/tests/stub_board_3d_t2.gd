extends BoardView
## STUB (0.13.0 T2, test only): a minimal 2.5D board for Tokens3D's tests and shots until T1's
## real Board3D (scripts/view3d/board_3d.gd) is merged. NOT the game's board: it lives under
## tests/ so the board seam's scan of scripts/ never sees it. It has what Tokens3D needs and the
## contract asks: a 3D world with flat floor quads and box walls (one MultiMesh each, plain
## colours or the floor PNG), an orthographic camera at PITCH degrees following the focus hero
## and snapped to the pixel lattice, a screen-space overlay, the party's sight
## (Lighting.visible_from), picking by a ray to the floor, and Tokens3D attached with the
## same one-line hooks T1's Board3D is asked to make (see the report / tokens_3d.gd's header).

const PITCH := CameraRig.PITCH_DEG
const YAW := CameraRig.YAW_DEG
const DISTANCE := 40.0
const WALL_FACE_PX := 48.0

var world := Node3D.new()
var camera := Camera3D.new()
var overlay := Node2D.new()
var tokens := Tokens3D.new()
var env := WorldEnvironment.new()
var _seen: Dictionary = {}
var _seen_key := []
var _drawn_dungeon: DungeonGenerator
var _floor_mm := MultiMeshInstance3D.new()
var _wall_mm := MultiMeshInstance3D.new()
var _focus := Vector2.ZERO
## torches on the heroes (an OmniLight3D each), for the shots and the draw-call count
var torches := true
var _lights: Array = []


func _ready() -> void:
	add_child(world)
	world.add_child(camera)
	add_child(overlay)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.05
	camera.far = 200.0
	camera.current = true
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.055, 0.043, 0.035)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.72, 0.8)
	e.ambient_light_energy = 0.9
	env.environment = e
	world.add_child(env)
	world.add_child(_floor_mm)
	world.add_child(_wall_mm)
	get_viewport().canvas_transform = Transform2D.IDENTITY
	tokens.attach(self, world, camera, overlay)   # the hook T1's Board3D makes (T2)
	if not GameState.game_event.is_connected(presenter.push):
		GameState.game_event.connect(presenter.push)
	visibility_changed.connect(func(): world.visible = visible)
	_place_camera(true)


func _process(delta: float) -> void:
	presenter.advance(delta, _truth)
	update_light(delta)
	_tick_peek(delta)
	_place_camera(false)


func _place_camera(cut: bool) -> void:
	var at = _subject_pos(camera_subject())
	if at != null:
		_focus = Vector2(at) if cut or reduce_motion else _focus.lerp(Vector2(at), 0.25)
	var p := deg_to_rad(PITCH)
	var y := deg_to_rad(YAW)
	var vh := get_viewport().get_visible_rect().size.y if is_inside_tree() else 720.0
	camera.size = vh / (TILE * maxf(1.0, roundf(zoom_level)))
	# the target snapped to the screen's pixel lattice (Tokens3D snaps the tokens to the same)
	var target := Vector3(_focus.x, 0.0, _focus.y)
	var dir := Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p))
	camera.position = target + dir * DISTANCE
	camera.look_at(target)
	var px := camera.size / vh
	var r := camera.global_transform.basis.x
	var u := camera.global_transform.basis.y
	var c := camera.position
	camera.position = c + r * (roundf(c.dot(r) / px) * px - c.dot(r)) + u * (roundf(c.dot(u) / px) * px - c.dot(u))


# --- the contract ------------------------------------------------------------------------

func refresh() -> void:
	presenter.mark_stale()
	var d: DungeonGenerator = GameState.dungeon
	if d != null:
		var changed: Array[Vector2i] = []
		var everything := d.take_changes(changed)
		if everything or d != _drawn_dungeon or not changed.is_empty():
			_drawn_dungeon = d
			_build(d)
	_seen_key = []
	update_light()
	tokens.refresh(GameState)   # the hook (T2)


func reload_art() -> void:
	art.clear()
	BiomeLook.clear()
	tokens.reload_art()   # the hook (T2)
	refresh()


func redraw() -> void:
	tokens.redraw()   # the hook (T2)


func redraw_tokens() -> void:
	tokens.redraw_tokens()   # the hook (T2)


func refresh_intents(force: bool = false) -> void:
	tokens.refresh_intents(force)   # the hook (T2)


func update_light(_delta: float = 0.0) -> void:
	var d: DungeonGenerator = GameState.dungeon
	if d == null:
		return
	var eyes: Array = []
	for id in GameState.player_order:
		var h: Dictionary = GameState.players[id]
		if h.get("dead", false):
			continue
		var at = presenter.position_of(id, h["pos"])
		if at != null:
			eyes.append(Vector2i(Vector2(at).round()))
	var key := [d, eyes]
	if key == _seen_key:
		return
	_seen_key = key
	_seen = Lighting.visible_from(d, eyes, GameData.balance.sight_tiles)
	_place_torches(eyes)
	seen_changed.emit()


func _place_torches(eyes: Array) -> void:
	for l in _lights:
		l.queue_free()
	_lights.clear()
	if not torches:
		return
	for e in eyes:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.72, 0.42)
		l.omni_range = 4.5
		l.light_energy = 1.4
		l.shadow_enabled = false
		l.position = Vector3(e.x, 1.1, e.y)
		world.add_child(l)
		_lights.append(l)


func tile_to_screen(p: Vector2i) -> Vector2:
	return point_to_screen(Vector2(p))


func screen_to_tile(screen: Vector2) -> Vector2i:
	var o := camera.project_ray_origin(screen)
	var n := camera.project_ray_normal(screen)
	var hit := o + n * (-o.y / n.y)
	return Vector2i(floori(hit.x + 0.5), floori(hit.z + 0.5))


func point_to_screen(at: Vector2, height: float = 0.0) -> Vector2:
	return tokens.point_to_screen(at, height)   # the delegation (T2)


func point_to_local(at: Vector2, height: float = 0.0) -> Vector2:
	return point_to_screen(at, height)


func local_to_point(local: Vector2) -> Vector2:
	var o := camera.project_ray_origin(local)
	var n := camera.project_ray_normal(local)
	var hit := o + n * (-o.y / n.y)
	return Vector2(hit.x, hit.z)


func token_anchor(id: String, part: String = "center"):
	return tokens.token_anchor(id, part)   # the delegation (T2)


func visible_tiles() -> Rect2i:
	return tokens._area()


func camera_focus() -> Vector2:
	return _focus


func seen_tiles() -> Dictionary:
	return _seen


func attach_overlay(node: CanvasItem) -> void:
	overlay.add_child(node)


func _fog_visible_changed(_on: bool) -> void:
	pass


func _tokens_changed() -> void:
	if tokens:
		tokens.redraw_tokens()   # the hook (T2)


# --- a plain floor and walls (STUB: T1 builds the real ones) -----------------------------

func _build(d: DungeonGenerator) -> void:
	var floors: Array = []
	var walls: Array = []
	for p in d.revealed:
		var t := d.get_tile(p)
		if t == DungeonGenerator.Tile.WALL or t == DungeonGenerator.Tile.DOOR_SECRET:
			walls.append(p)
		else:
			floors.append(p)
	var wall_h := WALL_FACE_PX / TILE / cos(deg_to_rad(PITCH))
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE
	var fm := StandardMaterial3D.new()
	var ft := art.textures("tiles/floor")
	if not ft.is_empty():
		fm.albedo_texture = ft[0]
		fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	else:
		fm.albedo_color = Color("3a3442")
	pm.material = fm
	_floor_mm.multimesh = _mm(pm, floors, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, wall_h, 1.0)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color("6b6276")
	bm.material = wm
	_wall_mm.multimesh = _mm(bm, walls, wall_h / 2.0)


static func _mm(mesh: Mesh, at: Array, y: float) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(at[i].x, y, at[i].y)))
	return mm
