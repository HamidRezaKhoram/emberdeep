class_name BoardMeshes
extends Node3D
## The 2.5D board's squares as meshes (0.13.0 T1, DESIGN_NOTES 9.8, view-contract.md 4): floors
## and wall tops as flat quads from the same square tile PNGs as the top-down view (the biome's
## first: regions/<biome>/tiles/<name>, then tiles/<name>, then a drawn fallback), wall and door
## faces standing up (tiles/wall_face.png, door_*_face.png, 32x48; drawn in the wall's colour
## when missing), the stairs as a step down, and the biome's floor dressing.
##
## Square (x, y) is centred on (x, 0, y), one world unit wide. Every picture the level uses is
## packed into one atlas texture (BoardAtlas below: the PNGs are small, 32x32 and 32x48), each
## quad a MultiMesh instance whose custom data is its picture's rectangle in the atlas, so a
## CHUNK x CHUNK block of squares (T0's spike: 16x16, few enough lights per object for the
## Compatibility renderer) is at most three MultiMeshInstance3Ds: the flat quads (floors, wall
## tops, open doors, stairs), the standing faces, and the dressing (cut out). On a door opening
## only the chunks its squares (and their neighbours) touch are rebuilt, so the cost doesn't
## grow with the map. View only: it reads the dungeon.
##
## For the other 2.5D parts (T3, T4): `materials` ({"flat", "face", "dressing"}:
## ShaderMaterials of board.gdshader sharing the atlas; T4's cutaway works on "face"), `chunks`
## ({chunk: {kind: MultiMeshInstance3D}}), chunk_of(), chunk_aabb(), mesh_nodes(), `atlas`,
## the `chunks_rebuilt` signal (the chunks a build changed) and `material_hook` (called as
## material_hook.call(kind, material) for each material when made: a part may set its own
## uniforms, or its own shader, there).

const BoardShader := preload("res://shaders/board.gdshader")
const MapViewScript := preload("res://scripts/world/map_view.gd")
const CHUNK := 16
## How far the stairs' square sits below the floor (squares): a step down into the dark.
const STAIRS_DEPTH := 0.4
## The dressing lies a hair above the floor (no z-fighting at any zoom).
const DRESSING_LIFT := 0.003
## Floats per instance in a MultiMesh buffer: a 3x4 transform, a colour, the custom region.
const STRIDE := 20
## A side face (toward the east or west) is drawn a shade darker than a south face (T5's).
const SIDE_SHADE := AssetLibrary.SIDE_MODULATE
const FACE_FALLBACK_FRONT := 0.25   # the wall's colour darkened for a face with no art

const T := DungeonGenerator.Tile
## Squares that stand up to the wall's height (their faces show).
const STANDING := [T.WALL, T.DOOR_UNEXPLORED, T.DOOR_LOCKED, T.DOOR_TRAPPED, T.DOOR_SECRET]
const FACE_DIRS := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]

## The chunks a build or a door's update rebuilt (Vector2i chunk keys; all of them on a new map).
signal chunks_rebuilt(keys: Array)

const KINDS := ["flat", "face", "dressing"]
const KIND_FLAT := 0
const KIND_FACE := 1
const KIND_DRESS := 2

var art: AssetLibrary = AssetLibrary.new(BoardView.ART_DIR)
## The level's biome (BoardView.level_biome): a square outside any room uses it.
var level_biome := ""
## chunk (Vector2i) -> {kind ("flat" | "face" | "dressing"): MultiMeshInstance3D}
var chunks: Dictionary = {}
## kind -> ShaderMaterial (board.gdshader), made once, all on the atlas
var materials: Dictionary = {}
## Every picture the board draws, packed (pixel rectangles in the instances' custom data).
var atlas := BoardAtlas.new()
## Optional: called as material_hook.call(kind, material) for every new material.
var material_hook: Callable
var fog_visible := true
var aa_pixels := true
## The last full build's and the last update's time (ms), and how many chunks it rebuilt.
var last_build_ms := 0.0
var last_update_ms := 0.0
var last_rebuilt := 0
var builds := 0

var _drawn: DungeonGenerator
var _wall_h := CameraRig.wall_height()
var _back := CameraRig.back_dir()
var _variants: Dictionary = {}      # region -> {name: Array of Texture2D} (the art chain's answer)
var _dressing_rect: Dictionary = {}  # "id|biome|variant" -> Rect2 in the atlas, or null
var _face_color: Dictionary = {}     # region -> Color: a face drawn with no art takes its wall top's
var _dress_options: Dictionary = {}  # biome -> its dressing ids
var _rect_cache: Dictionary = {}     # region -> {kind * 2 + face: [Rect2 per variant]}
var _shades: Array = []              # FACE_DIRS' shades (_face_shade), in order
## Every room of the map in one region (most levels): no per-square lookup of the region.
var _uniform := false
var _one_region := ""
var _floor_mesh: PlaneMesh
var _face_mesh: QuadMesh


func _init() -> void:
	name = "BoardMeshes"
	_floor_mesh = PlaneMesh.new()
	_floor_mesh.size = Vector2(1, 1)
	_face_mesh = QuadMesh.new()
	_face_mesh.size = Vector2(1, 1)
	for dir in FACE_DIRS:
		_shades.append(_face_shade(dir))


static func chunk_of(p: Vector2i) -> Vector2i:
	return Vector2i(floori(float(p.x) / CHUNK), floori(float(p.y) / CHUNK))


## The world-space box a chunk's squares fill (walls' height included).
func chunk_aabb(ch: Vector2i) -> AABB:
	return AABB(Vector3(ch.x * CHUNK - 0.5, -STAIRS_DEPTH, ch.y * CHUNK - 0.5), Vector3(CHUNK, _wall_h + STAIRS_DEPTH, CHUNK))


## Every MultiMeshInstance3D drawn now.
func mesh_nodes() -> Array:
	var out: Array = []
	for ch in chunks:
		out.append_array((chunks[ch] as Dictionary).values())
	return out


## How many quads are drawn now.
func quad_count() -> int:
	var n := 0
	for ch in chunks:
		for k in chunks[ch]:
			n += (chunks[ch][k] as MultiMeshInstance3D).multimesh.instance_count
	return n


## The dungeon changed (BoardView.refresh): a new map builds everything, a door opening
## rebuilds only the chunks its changed squares and their neighbours touch.
func update(d: DungeonGenerator) -> void:
	if d == null:
		clear()
		_drawn = null
		return
	var changed: Array[Vector2i] = []
	var everything := d.take_changes(changed)
	if everything or d != _drawn:
		build(d)
		return
	if changed.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var touched := {}
	for p in changed:
		touched[chunk_of(p)] = true
		for dir in FACE_DIRS:
			touched[chunk_of(p + dir)] = true
	_build_chunks(d, touched.keys())
	last_update_ms = (Time.get_ticks_usec() - t0) / 1000.0
	last_rebuilt = touched.size()
	chunks_rebuilt.emit(touched.keys())


## Builds every revealed square of `d` (a new delve, the stairs, a load, F8).
func build(d: DungeonGenerator) -> void:
	var t0 := Time.get_ticks_usec()
	clear()
	_drawn = d
	_variants.clear()
	_face_color.clear()
	_dress_options.clear()
	_rect_cache.clear()
	var keys := {}
	for p in d.revealed:
		keys[chunk_of(p)] = true
	_build_chunks(d, keys.keys())
	builds += 1
	last_build_ms = (Time.get_ticks_usec() - t0) / 1000.0
	last_rebuilt = keys.size()
	chunks_rebuilt.emit(keys.keys())


## Forgets the drawn map (no map, or F8 before a rebuild).
func clear() -> void:
	for ch in chunks:
		for k in chunks[ch]:
			(chunks[ch][k] as Node).free()
	chunks.clear()


## F8: forget every loaded picture, and build again.
func reload_art() -> void:
	art.clear()
	_variants.clear()
	_rect_cache.clear()
	_dressing_rect.clear()
	_face_color.clear()
	atlas.clear()
	clear()
	if _drawn != null:
		build(_drawn)


func set_fog_visible(on: bool) -> void:
	fog_visible = on
	for k in materials:
		(materials[k] as ShaderMaterial).set_shader_parameter("fog_enabled", on)


## The material of a kind ("flat", "face", "dressing"), made the first time.
func material(kind: String) -> ShaderMaterial:
	if materials.has(kind):
		return materials[kind]
	var m := ShaderMaterial.new()
	m.shader = BoardShader
	m.set_shader_parameter("albedo_tex", atlas.texture)
	m.set_shader_parameter("cutout", kind == "dressing")
	m.set_shader_parameter("aa_pixels", aa_pixels)
	m.set_shader_parameter("fog_enabled", fog_visible)
	materials[kind] = m
	if material_hook.is_valid():
		material_hook.call(kind, m)
	return m


# --- building ---------------------------------------------------------------------------------

func _build_chunks(d: DungeonGenerator, keys: Array) -> void:
	_check_regions(d)
	for ch in keys:
		_build_chunk(d, ch)
	atlas.commit()


## Whether every room is in the level's biome (BoardView._region_at then gives it everywhere).
func _check_regions(d: DungeonGenerator) -> void:
	_uniform = true
	_one_region = level_biome
	for r in d.rooms:
		var reg := str(r.get("region", ""))
		if reg != "" and reg != level_biome:
			_uniform = false
			return


## One chunk: its squares' quads by kind, each kind one MultiMesh (the chunk's nodes reused).
func _build_chunk(d: DungeonGenerator, ch: Vector2i) -> void:
	var bufs := [[], [], []]   # floats per kind, STRIDE per quad
	var x0 := ch.x * CHUNK
	var y0 := ch.y * CHUNK
	for y in range(y0, y0 + CHUNK):
		for x in range(x0, x0 + CHUNK):
			var p := Vector2i(x, y)
			if d.revealed.has(p):
				_square(d, p, bufs)
	var old: Dictionary = chunks.get(ch, {})
	var now := {}
	for k in 3:
		var kind: String = KINDS[k]
		var floats: Array = bufs[k]
		var mmi: MultiMeshInstance3D = old.get(kind)
		if floats.is_empty():
			if mmi != null:
				mmi.free()
			continue
		if mmi == null:
			mmi = MultiMeshInstance3D.new()
			mmi.name = "%s_%d_%d" % [kind, ch.x, ch.y]
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.material_override = material(kind)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = _face_mesh if k == KIND_FACE else _floor_mesh
			mmi.multimesh = mm
			add_child(mmi)
		mmi.multimesh.instance_count = floats.size() / STRIDE
		mmi.multimesh.buffer = PackedFloat32Array(floats)
		# the box the camera culls by and the lights count by: the chunk's own
		mmi.custom_aabb = chunk_aabb(ch)
		now[kind] = mmi
	if now.is_empty():
		chunks.erase(ch)
	else:
		chunks[ch] = now


## Square p's quads as the build makes them: {"flat"|"face"|"dressing": [[Transform3D,
## Color, Rect2 (atlas pixels)], ...]} (tests; the build writes them straight into buffers).
func square_quads(d: DungeonGenerator, p: Vector2i) -> Dictionary:
	var bufs := [[], [], []]
	_square(d, p, bufs)
	var out := {}
	for k in 3:
		var f: Array = bufs[k]
		var list: Array = []
		for i in range(0, f.size(), STRIDE):
			var b := Basis(Vector3(f[i], f[i + 4], f[i + 8]), Vector3(f[i + 1], f[i + 5], f[i + 9]), Vector3(f[i + 2], f[i + 6], f[i + 10]))
			list.append([Transform3D(b, Vector3(f[i + 3], f[i + 7], f[i + 11])), Color(f[i + 12], f[i + 13], f[i + 14], f[i + 15]), Rect2(f[i + 16], f[i + 17], f[i + 18], f[i + 19])])
		out[KINDS[k]] = list
	return out


## Adds square p's quads to `bufs` (by kind).
func _square(d: DungeonGenerator, p: Vector2i, bufs: Array) -> void:
	var t := d.get_tile(p)
	if not BoardView.TILE_NAMES.has(t):
		return
	var region := _one_region if _uniform else BoardView._region_at(d, p, level_biome)
	var x := float(p.x)
	var z := float(p.y)
	if STANDING.has(t):
		var top := _top_rect(d, p, t, region)
		_flat(bufs[KIND_FLAT], x, _wall_h, z, Color.WHITE, top)
		var face := _face_rect(d, p, t, region)
		for i in 4:
			var shade: float = _shades[i]
			if shade <= 0.0:
				continue   # a face turned away (or edge-on) is never seen
			# every face toward the camera, a standing neighbour's side too: when T4's cut-away
			# sinks the wall in front, the wall behind shows its face, not a hole
			_upright(bufs[KIND_FACE], x, z, FACE_DIRS[i], 0.0, _wall_h, Color(shade, shade, shade), face)
		return
	if t == T.STAIRS_DOWN:
		_flat(bufs[KIND_FLAT], x, -STAIRS_DEPTH, z, Color.WHITE, _flat_rect(d, p, t, region))
		var riser := _stairs_rect(region)
		for dir in FACE_DIRS:
			if d.get_tile(p + dir) == T.STAIRS_DOWN:
				continue
			# the pit's inner side along this edge faces back into the square (-dir)
			var shade := _face_shade(-dir)
			if shade > 0.0:
				_upright(bufs[KIND_FACE], x + dir.x, z + dir.y, -dir, -STAIRS_DEPTH, STAIRS_DEPTH, Color(shade, shade, shade), riser)
		return
	_flat(bufs[KIND_FLAT], x, 0.0, z, Color.WHITE, _flat_rect(d, p, t, region))
	if t == T.FLOOR:
		var dress = _dressing(d, p, region)
		if dress != null:
			_flat(bufs[KIND_DRESS], x, DRESSING_LIFT, z, Color.WHITE, dress)


## How bright a face turned toward `dir` (the square it faces) is drawn, 0 when the camera
## can't see it: turned away, or edge-on (at yaw 0 the east and west faces are lines seen
## from the orthographic camera, so they cost quads for nothing). Follows CameraRig.YAW_DEG:
## at yaw 0 only the south faces show; at the owner's yaw 45 the south and east ones. The
## south face is drawn full, a face toward the east or west a shade darker
## (AssetLibrary.SIDE_MODULATE), so the two sides of a corner read apart (light from the
## camera's left, as Hades-like views draw it).
func _face_shade(dir: Vector2i) -> float:
	var flat_back := Vector3(_back.x, 0, _back.z).normalized()
	var k := Vector3(dir.x, 0, dir.y).dot(flat_back)
	if k <= 0.01:
		return 0.0
	return 1.0 if dir.y != 0 else SIDE_SHADE


## A flat quad (PlaneMesh, facing up) centred on (x, y, z).
static func _flat(buf: Array, x: float, y: float, z: float, col: Color, r: Rect2) -> void:
	buf.append_array([1.0, 0.0, 0.0, x, 0.0, 1.0, 0.0, y, 0.0, 0.0, 1.0, z,
		col.r, col.g, col.b, 1.0, r.position.x, r.position.y, r.size.x, r.size.y])


## An upright quad (QuadMesh) on the edge of the square centred at (x, 0, z) toward `dir`,
## facing `dir`, from height `bottom`, `h` tall.
static func _upright(buf: Array, x: float, z: float, dir: Vector2i, bottom: float, h: float, col: Color, r: Rect2) -> void:
	# QuadMesh faces +Z; turned about Y so it faces dir, then stretched to h tall
	var cx := float(dir.y)   # cos of the turn
	var sx := float(dir.x)   # sin of the turn
	var ox := x + dir.x * 0.5
	var oy := bottom + h * 0.5
	var oz := z + dir.y * 0.5
	buf.append_array([cx, 0.0, sx, ox, 0.0, h, 0.0, oy, -sx, 0.0, cx, oz,
		col.r, col.g, col.b, 1.0, r.position.x, r.position.y, r.size.x, r.size.y])


# --- art --------------------------------------------------------------------------------------

## The art chain's pictures for `name` in `region` (MapView._tile_stems: the biome's, then the
## default), cached for the build.
func _art(region: String, name: String) -> Array:
	var per: Dictionary = _variants.get(region, {})
	if per.is_empty():
		_variants[region] = per
	if not per.has(name):
		per[name] = art.first_textures(MapViewScript._tile_stems(region, name))
	return per[name]


## A flat square's picture (floor, open door, rubble, stairs) in the atlas: the region's art,
## else the default art, else the drawn fallback (MapView's colours and marks).
func _flat_rect(d: DungeonGenerator, p: Vector2i, t: int, region: String) -> Rect2:
	var rects := _rects(region, t, false)
	return rects[AssetLibrary.pick_variant(rects.size(), p, d.world_seed)] if rects.size() > 1 else rects[0]


## The atlas rectangles of a square kind's pictures in a region (its variants, else the drawn
## fallback), worked out once a build: [Rect2, ...]. `face`: its standing face's.
func _rects(region: String, t: int, face: bool) -> Array:
	var key := t * 2 + int(face)
	var per: Dictionary = _rect_cache.get(region, {})
	if per.is_empty():
		_rect_cache[region] = per
	if per.has(key):
		return per[key]
	var out: Array = []
	if face:
		# T5's faces (AssetLibrary.face_textures: the biome's files, then the shared ones, else
		# its square tile stretched or a face drawn in the wall's colour)
		for tex in art.face_textures(t, region):
			out.append(atlas.whole(tex))
		if out.is_empty():
			var wall := _wall_color(region)
			out.append(atlas.image("face%d|%s" % [t, wall.to_html()], func(): return fallback_face(t, wall)))
	else:
		for tex in _art(region, BoardView.TILE_NAMES[t]):
			out.append(atlas.tile(tex))
		if out.is_empty():
			out.append(atlas.image("flat%d" % t, func(): return _fallback_image(t)))
	per[key] = out
	return out


## A standing square's top: a wall's autotile piece when there is a sheet (the top-down view's
## own choice, MapView.wall_mask), else its plain art.
func _top_rect(d: DungeonGenerator, p: Vector2i, t: int, region: String) -> Rect2:
	if t == T.WALL:
		var sheets := _art(region, "wall_autotile")
		if not sheets.is_empty():
			var sheet: Texture2D = sheets[AssetLibrary.pick_variant(sheets.size(), p, d.world_seed)]
			if sheet.get_width() >= BoardView.TILE * 4 and sheet.get_height() >= BoardView.TILE * 4:
				var whole := atlas.whole(sheet)
				var m := MapViewScript.wall_mask(d, p)
				return Rect2(whole.position + Vector2((m % 4) * BoardView.TILE, (m / 4) * BoardView.TILE), Vector2(BoardView.TILE, BoardView.TILE))
	return _flat_rect(d, p, t, region)


## A standing square's faces: <name>_face (the biome's first), else a face drawn in the colour
## of the region's wall top, darker (and a door's face shows a door).
func _face_rect(d: DungeonGenerator, p: Vector2i, t: int, region: String) -> Rect2:
	var rects := _rects(region, t, true)
	return rects[AssetLibrary.pick_variant(rects.size(), p, d.world_seed + 7)] if rects.size() > 1 else rects[0]


## The stairs' riser: tiles/stairs_down_face, else drawn in the floor's colour.
func _stairs_rect(region: String) -> Rect2:
	var riser := art.stair_face(region)   # T5's: the file, else the stairs tile stretched
	if riser != null:
		return atlas.whole(riser)
	return atlas.image("face%d" % T.STAIRS_DOWN, func(): return fallback_face(T.STAIRS_DOWN, MapViewScript.COLORS[T.WALL]))


## The colour a face with no art is drawn from: the region's wall top's average colour (so a
## green-walled biome gets green faces), else MapView's wall colour.
func _wall_color(region: String) -> Color:
	if _face_color.has(region):
		return _face_color[region]
	var c: Color = MapViewScript.COLORS[T.WALL]
	var tops := _art(region, "wall")
	if tops.is_empty():
		tops = _art(region, "wall_autotile")
	if not tops.is_empty():
		var img := BoardAtlas.rgba(tops[0])
		if img != null:
			c = BoardAtlas.average(img)
	_face_color[region] = c
	return c


## The drawn flat fallback (MapView's colours and marks, so both views agree).
static func _fallback_image(t: int) -> Image:
	var img := Image.create_empty(BoardView.TILE, BoardView.TILE, false, Image.FORMAT_RGBA8)
	img.fill(MapViewScript.COLORS[t])
	MapViewScript._draw_mark(img, str(MapViewScript.MARKS.get(t, "")))
	return img


## A face with no art (view-contract 6): 32x48 in `wall` darkened, with courses of stone; a
## door's face shows a door in the door's colour with its kind's mark (a keyhole, a red cross,
## an outline for a found secret door); the stairs' riser is dark steps in the floor's colour.
static func fallback_face(t: int, wall: Color) -> Image:
	var w := BoardView.TILE
	var h := BoardView.TILE * 3 / 2
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	if t == T.STAIRS_DOWN:
		var fl: Color = MapViewScript.COLORS[T.FLOOR]
		img.fill(fl.darkened(0.45))
		for k in 3:
			img.fill_rect(Rect2i(0, 10 + k * 14, w, 2), fl.darkened(0.7))
		return img
	img.fill(wall.darkened(FACE_FALLBACK_FRONT))
	var mortar := wall.darkened(0.55)
	for row in range(0, h, 12):   # courses of stone, so the face reads as a wall, not a card
		img.fill_rect(Rect2i(0, row, w, 1), mortar)
		var off := 0 if (row / 12) % 2 == 0 else 8
		for col in range(off, w, 16):
			img.fill_rect(Rect2i(col, row, 1, 12), mortar)
	img.fill_rect(Rect2i(0, h - 2, w, 2), wall.darkened(0.6))   # the foot of the wall
	if not t in [T.DOOR_UNEXPLORED, T.DOOR_LOCKED, T.DOOR_TRAPPED, T.DOOR_SECRET]:
		return img
	# the door's colour a shade down, so it sits in the wall's light and not on top of it
	var door: Color = Color(MapViewScript.COLORS[T.DOOR_UNEXPLORED]).darkened(0.2)
	var frame := Rect2i(6, 8, 20, h - 8)
	if t == T.DOOR_SECRET:
		for i in range(frame.position.y, h, 3):   # a found secret door: its outline in the stone
			img.fill_rect(Rect2i(frame.position.x, i, 2, 2), door)
			img.fill_rect(Rect2i(frame.end.x - 2, i, 2, 2), door)
		for i in range(frame.position.x, frame.end.x, 3):
			img.fill_rect(Rect2i(i, frame.position.y, 2, 2), door)
		return img
	img.fill_rect(frame, door.darkened(0.35))
	img.fill_rect(frame.grow(-2), door)
	for i in range(frame.position.x + 5, frame.end.x - 2, 5):   # planks
		img.fill_rect(Rect2i(i, frame.position.y + 2, 1, frame.size.y - 2), door.darkened(0.3))
	var dark := Color("2a2230")
	match t:
		T.DOOR_LOCKED:
			img.fill_rect(Rect2i(14, 22, 4, 4), dark)
			img.fill_rect(Rect2i(15, 25, 2, 6), dark)
		T.DOOR_TRAPPED:
			var red := Color("d8443a")
			for i in 12:
				img.fill_rect(Rect2i(10 + i, 20 + i, 2, 2), red)
				img.fill_rect(Rect2i(21 - i, 20 + i, 2, 2), red)
		_:
			img.fill_rect(Rect2i(20, 28, 3, 3), dark)   # a handle
	return img


## The biome's dressing on floor square p (BiomeLook.dressing_at, tinted as the top-down view
## tints it) in the atlas, or null.
func _dressing(d: DungeonGenerator, p: Vector2i, biome: String):
	# BiomeLook.dressing_at's own first tests, cheaper here (most squares have none): the
	# biome's options, and the share of squares dressed; the same answer, a fifth of the cost
	if not _dress_options.has(biome):
		_dress_options[biome] = BiomeLook.dressing_ids(biome, GameState.setting_id)
	var options: Array = _dress_options[biome]
	if options.is_empty():
		return null
	if not options.has("rails") and AssetLibrary.pick_variant(1000, p, d.world_seed * 31 + d.level * 7919 + 17) >= BiomeLook.DRESSING_SHARE:
		return null
	var id := BiomeLook.dressing_at(d, p, biome, GameState.setting_id)
	if id == "":
		return null
	var variants := art.textures(BiomeLook.DRESSING_DIR + id)
	if variants.is_empty():
		return null
	var v := AssetLibrary.pick_variant(variants.size(), p, d.world_seed + 101)
	var key := "%s|%s|%d" % [id, biome, v]
	if _dressing_rect.has(key):
		return _dressing_rect[key]
	var img := BoardAtlas.rgba(variants[v])
	if img == null or img.get_width() < BoardView.TILE or img.get_height() < BoardView.TILE:
		_dressing_rect[key] = null
		return null
	var tinted := BiomeLook.tinted(img.get_region(Rect2i(0, 0, BoardView.TILE, BoardView.TILE)), BiomeLook.dressing_tint(biome, GameState.setting_id))
	_dressing_rect[key] = atlas.image("dress|" + key, func(): return tinted)
	return _dressing_rect[key]


## Every picture the board draws, packed on one texture (shelves, 512 px wide, growing down),
## so a chunk is a few draw calls whatever the biome's art. Rectangles are in pixels: a grown
## atlas keeps every rectangle given out, only the texture's height changes.
class BoardAtlas:
	const WIDTH := 512
	var texture := ImageTexture.new()
	var _img: Image
	var _rects: Dictionary = {}   # texture instance id or image key -> Rect2 (pixels)
	var _x := 0
	var _y := 0
	var _row := 0
	var _dirty := false

	func _init() -> void:
		clear()

	func clear() -> void:
		_img = Image.create_empty(WIDTH, 256, false, Image.FORMAT_RGBA8)
		_rects.clear()
		_x = 0
		_y = 0
		_row = 0
		_dirty = true
		commit()

	## The first TILE x TILE cell of a picture (a bigger PNG is a sheet of variants).
	func tile(tex: Texture2D) -> Rect2:
		var r := whole(tex)
		return Rect2(r.position, Vector2(minf(r.size.x, BoardView.TILE), minf(r.size.y, BoardView.TILE)))

	## A whole picture.
	func whole(tex: Texture2D) -> Rect2:
		var k := tex.get_instance_id()
		var r = _rects.get(k)
		if r != null:
			return r
		var img := rgba(tex)
		if img == null:
			img = Image.create_empty(BoardView.TILE, BoardView.TILE, false, Image.FORMAT_RGBA8)
			img.fill(Color.MAGENTA)
		return _put(k, img)

	## An image made by `make` (a fallback, a tinted dressing), packed once under `key`.
	func image(key: String, make: Callable) -> Rect2:
		if _rects.has(key):
			return _rects[key]
		return _put(key, make.call())

	func _put(key, img: Image) -> Rect2:
		var w := img.get_width()
		var h := img.get_height()
		if _x + w > WIDTH:
			_x = 0
			_y += _row
			_row = 0
		while _y + h > _img.get_height():
			var grown := Image.create_empty(WIDTH, _img.get_height() * 2, false, Image.FORMAT_RGBA8)
			grown.blit_rect(_img, Rect2i(0, 0, WIDTH, _img.get_height()), Vector2i.ZERO)
			_img = grown
		_img.blit_rect(img, Rect2i(0, 0, w, h), Vector2i(_x, _y))
		var r := Rect2(_x, _y, w, h)
		_rects[key] = r
		_x += w
		_row = maxi(_row, h)
		_dirty = true
		return r

	## Sends the packed pixels to the texture (after a build).
	func commit() -> void:
		if not _dirty:
			return
		_dirty = false
		if texture.get_width() == _img.get_width() and texture.get_height() == _img.get_height():
			texture.update(_img)
		else:
			texture.set_image(_img)

	func size() -> Vector2i:
		return _img.get_size()

	func count() -> int:
		return _rects.size()

	## A texture's pixels as RGBA8, or null.
	static func rgba(tex: Texture2D) -> Image:
		var img := tex.get_image() if tex != null else null
		if img == null:
			return null
		img = img.duplicate()
		if img.is_compressed():
			img.decompress()
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		return img

	## The mean colour of an image's opaque pixels.
	static func average(img: Image) -> Color:
		var sum := Color(0, 0, 0, 0)
		var n := 0
		for y in range(0, img.get_height(), 2):
			for x in range(0, img.get_width(), 2):
				var c := img.get_pixel(x, y)
				if c.a > 0.5:
					sum += c
					n += 1
		if n == 0:
			return Color("6b6276")
		return Color(sum.r / n, sum.g / n, sum.b / n, 1.0)
