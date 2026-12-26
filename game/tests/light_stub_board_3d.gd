extends BoardView
## STUB (0.13.0 T3's tests only; NOT the game's 2.5D board, which is T1's
## scripts/view3d/board_3d.gd). Just enough of a 2.5D board to hang BoardLight3D on and render it
## before T1 merges: a `world` Node3D with the explored squares as chunked MultiMeshes (floors
## and wall tops from the tile PNGs, faces in the wall's colour, as T0's spike) drawn with
## tests/light_stub_board.gdshader (which includes the fog as board.gdshader must), an orthographic
## camera at pitch 55 / yaw 0, and the hooks T1's Board3D calls (attach, mark_dirty, update).
## Lives under tests/, so the board seam's scan of scripts/ never sees it.

const CHUNK := 16
const PITCH := CameraRig.PITCH_DEG
const WALL_COLOR := Color("6b6276")
const SHADER := preload("res://tests/light_stub_board.gdshader")

var world := Node3D.new()
var camera := Camera3D.new()
var overlay := Node2D.new()
var light := BoardLight3D.new()
var stub_mode := 0:
	set(v):
		stub_mode = v
		for m in _mats.values():
			m.set_shader_parameter("stub_mode", v)
var stub_bit := 0:
	set(v):
		stub_bit = v
		for m in _mats.values():
			m.set_shader_parameter("stub_bit", v)
var _mats := {}
var _meshes: Array = []


func _ready() -> void:
	add_child(world)
	world.add_child(camera)
	add_child(overlay)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.05
	camera.far = 200.0
	camera.current = true
	light.attach(self, world, camera, overlay)   # the one-line hook T1's Board3D makes in _ready()


static func wall_height() -> float:
	return 1.5 / cos(deg_to_rad(PITCH))


## Looks at board point `at` with a square `px` screen pixels wide.
func look_at_point(at: Vector2, px: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	camera.size = vp.y / px
	var p := deg_to_rad(PITCH)
	var target := Vector3(at.x, 0, at.y)
	camera.position = target + Vector3(0, sin(p), cos(p)) * 40.0
	camera.look_at(target, Vector3.UP)


## Rebuilds every explored square (the stub has no incremental rebuild: that is T1's).
func build(d: DungeonGenerator) -> void:
	for m in _meshes:
		m.queue_free()
	_meshes.clear()
	var by_chunk := {}
	var wh := wall_height()
	for p in d.revealed:
		var ch := Vector2i(floori(float(p.x) / CHUNK), floori(float(p.y) / CHUNK))
		if not by_chunk.has(ch):
			by_chunk[ch] = {}
		for q in _quads(d, p, wh):
			if not by_chunk[ch].has(q[0]):
				by_chunk[ch][q[0]] = []
			by_chunk[ch][q[0]].append(q[1])
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	for ch in by_chunk:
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
			world.add_child(mmi)
			_meshes.append(mmi)


static func _stands(t: int) -> bool:
	return t in [DungeonGenerator.Tile.WALL, DungeonGenerator.Tile.DOOR_SECRET, DungeonGenerator.Tile.DOOR_UNEXPLORED,
		DungeonGenerator.Tile.DOOR_LOCKED, DungeonGenerator.Tile.DOOR_TRAPPED]


func _quads(d: DungeonGenerator, p: Vector2i, wh: float) -> Array:
	var t := d.get_tile(p)
	var c := Vector3(p.x, 0, p.y)
	var key := str(TILE_NAMES.get(t, "floor"))
	if t == DungeonGenerator.Tile.DOOR_SECRET:
		key = "wall"
	if not _stands(t):
		return [[key, Transform3D(Basis(), c)]]
	var out: Array = [[key, Transform3D(Basis(), c + Vector3(0, wh, 0))]]
	for side in [[Vector2i(0, 1), 0.0, "face"], [Vector2i(1, 0), PI / 2, "face_side"], [Vector2i(-1, 0), -PI / 2, "face_side"], [Vector2i(0, -1), PI, "face_side"]]:
		var n: Vector2i = p + side[0]
		if d.revealed.has(n) and _stands(d.get_tile(n)):
			continue
		var b := Basis(Vector3.UP, side[1]).scaled(Vector3(1, wh, 1))
		out.append([side[2], Transform3D(b, c + Vector3(side[0].x * 0.5, wh * 0.5, side[0].y * 0.5))])
	return out


func _material(key: String) -> ShaderMaterial:
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("stub_mode", stub_mode)
	match key:
		"face":
			m.set_shader_parameter("use_tex", false)
			m.set_shader_parameter("tint", WALL_COLOR.darkened(0.25))
		"face_side":
			m.set_shader_parameter("use_tex", false)
			m.set_shader_parameter("tint", WALL_COLOR.darkened(0.4))
		_:
			var path := "res://art/tiles/%s.png" % key
			if ResourceLoader.exists(path):
				m.set_shader_parameter("albedo_tex", load(path))
			else:
				m.set_shader_parameter("use_tex", false)
				m.set_shader_parameter("tint", WALL_COLOR)
	_mats[key] = m
	return m


# The hooks a real Board3D gives the part (here only what the tests call).
func refresh() -> void:
	light.mark_dirty()


func update_light(delta: float = 0.0) -> void:
	if light.update(GameState, delta):
		seen_changed.emit()


func seen_tiles() -> Dictionary:
	return light.seen


func _fog_visible_changed(on: bool) -> void:
	light.set_fog_visible(on)


func _reduce_motion_changed(on: bool) -> void:
	light.reduce_motion = on
