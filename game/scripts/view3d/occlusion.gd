class_name Occlusion3D
extends Node
## "Nothing hides" for the 2.5D board (0.13.0 T4, DESIGN_NOTES 9.8, ROADMAP 0.13.0). In a
## three-quarter view a standing square (a wall, a closed or secret door) hides the floor and
## the figures up to WALL_H / tan(pitch) squares behind it (1.83 at 55 degrees). So:
## - every standing square between the camera and a hero, or the hovered square, fades to a
##   stub (STUB_H tall; cutaway.gdshaderinc sinks its quads, eased over FADE_TIME);
## - any figure (hero or creature) that a standing square covers, wholly or in part, shows its
##   outline through the wall (outline.gdshader as the token's material_overlay: only the part
##   that is covered gets the rim and a faint fill).
## What stands between is found by rays toward the orthographic camera from points over a
## figure's billboard (or a square's floor) against each standing square's box: exact for any
## pitch and yaw, and the same boxes the board draws (view-contract.md 4: square (x, y) spans
## x +- 0.5, z = y +- 0.5, a standing square is WALL_H tall). The shader only reads the
## squares chosen here, so the test (tests/test_board_view.gd, "nothing hides") reads the same
## function the picture uses: figure_state(), tile_state().
##
## Board3D (T1) makes one and calls, once, in its _ready:
##   occlusion.attach(self, world, camera, overlay)
## and after building or rebuilding wall materials: occlusion.use_material(m) for each
## ShaderMaterial that includes cutaway.gdshaderinc (or occlusion.scan(world)). Figures' sprites
## are found by `sprite_of` (a Callable id -> GeometryInstance3D), else the board's
## `tokens.sprite_of(id)` (T2), else nodes in the group "tokens_3d" with meta "token_id".
## View only: it reads GameState and never changes it.

const STUB_H := 0.3
const FADE_TIME := 0.18
const NO_TILE := Vector2i(-99999, -99999)
## The squares that stand up in the 2.5D view (the spike's and T1's `_stands`).
const STANDING := [DungeonGenerator.Tile.WALL, DungeonGenerator.Tile.DOOR_SECRET,
	DungeonGenerator.Tile.DOOR_UNEXPLORED, DungeonGenerator.Tile.DOOR_LOCKED,
	DungeonGenerator.Tile.DOOR_TRAPPED]
## Sample columns across a figure (squares from its middle, along the camera's right): the
## inner ones say whether it is hidden; the outer ones also widen the cut, so a hero is shown
## in a clean gap rather than a slot one wall wide.
const FIGURE_U := [-0.3, 0.0, 0.3]
const CUT_U := [-0.8, -0.4, 0.0, 0.4, 0.8]
## Sample rows up a figure, as parts of its drawn height.
const FIGURE_V := [0.06, 0.3, 0.55, 0.8, 0.97]
## Sample points on a square's floor (from its centre), and the wider ones for the cut.
const TILE_SAMPLES := [Vector2(0, 0), Vector2(-0.3, -0.3), Vector2(0.3, -0.3), Vector2(-0.3, 0.3), Vector2(0.3, 0.3)]
const TILE_CUT := [Vector2(-0.8, 0), Vector2(0.8, 0), Vector2(0, 0.4)]
const OUTLINE_SHADER := "res://shaders/outline.gdshader"

var board: BoardView
var world: Node3D
var camera: Camera3D
## Off: nothing fades and nothing is outlined (the dev panel, a test's control case).
var enabled := true
## The hovered square follows the mouse (over the map, not over the HUD); a test sets
## `hovered` itself with this off.
var follow_mouse := true
var hovered := NO_TILE
## id -> GeometryInstance3D (the figure's sprite), or an invalid Callable (see the header).
var sprite_of := Callable()
## Squares fading or faded now: {Vector2i: 0..1}; the squares that should be: {Vector2i: true}.
var fade: Dictionary = {}
var wanted: Dictionary = {}
## Figures behind a standing square now: {id: true}.
var outlined: Dictionary = {}
## Microseconds the last compute() took (the bench and the dev overlay may show it).
var spent_usec := 0
var _materials: Array = []
var _outline_mats: Dictionary = {}   # id -> ShaderMaterial
var _outline_shader: Shader
var _img: Image
var _tex: ImageTexture
var _rect := Rect2i()
var _tex_dirty := true
var _key: Array = []
var _images: Dictionary = {}   # texture instance id -> Image (figures' opaque pixels)
var _since := 0.0


func attach(b: BoardView, w: Node3D, cam: Camera3D, _overlay: Node2D = null) -> void:
	board = b
	world = w
	camera = cam
	name = "Occlusion3D"
	if get_parent() == null:
		b.add_child(self)


# --- the camera and the walls ----------------------------------------------------------------

## The camera's pitch down, radians (from its transform: works with any rig).
func pitch() -> float:
	var forward := -camera.global_transform.basis.z
	return asin(clampf(-forward.y, -1.0, 1.0))


## How tall a standing square is: the board's own `wall_h` if it has one, else 1.5 / cos(pitch)
## (view-contract.md 4: a 48 px face shows 48 whole pixels).
func wall_height() -> float:
	var h = board.get("wall_h") if board != null else null
	if typeof(h) in [TYPE_FLOAT, TYPE_INT] and float(h) > 0.0:
		return float(h)
	return 1.5 / cos(pitch())


static func stands(d: DungeonGenerator, p: Vector2i) -> bool:
	return d != null and d.revealed.has(p) and d.get_tile(p) in STANDING


## A standing square's height now (settled: once the fades have finished).
func height_of(p: Vector2i, settled: bool = false) -> float:
	var f := 0.0
	if enabled:
		f = (1.0 if wanted.has(p) else 0.0) if settled else float(fade.get(p, 0.0))
	return lerpf(wall_height(), STUB_H, f)


## Where the ray from q toward the camera first enters a box p.x +- 0.5, 0..h, p.y +- 0.5
## (0 if q is inside it), or -1 if it misses.
static func ray_box(q: Vector3, dir: Vector3, p: Vector2i, h: float) -> float:
	var lo := Vector3(p.x - 0.5, 0.0, p.y - 0.5)
	var hi := Vector3(p.x + 0.5, h, p.y + 0.5)
	var t0 := 0.0
	var t1 := INF
	for axis in 3:
		var d := dir[axis]
		if absf(d) < 1e-9:
			if q[axis] < lo[axis] or q[axis] > hi[axis]:
				return -1.0
			continue
		var ta := (lo[axis] - q[axis]) / d
		var tb := (hi[axis] - q[axis]) / d
		if ta > tb:
			var s := ta
			ta = tb
			tb = s
		t0 = maxf(t0, ta)
		t1 = minf(t1, tb)
		if t0 > t1:
			return -1.0
	return t0 if t1 > 1e-4 else -1.0


## Every standing square between point q and the camera, given each one's height (a float for
## all, or heights.call(p) -> float). `except`: a square never counted (the hovered wall itself).
func walls_between(q: Vector3, heights: Variant, except: Vector2i = NO_TILE) -> Array:
	var out: Array = []
	var d: DungeonGenerator = GameState.dungeon
	if d == null or camera == null:
		return out
	var dir := camera.global_transform.basis.z.normalized()
	if dir.y <= 0.001:
		return out
	var tmax := (wall_height() - q.y) / dir.y
	if tmax <= 0.0:
		return out
	var a := Vector2(q.x, q.z)
	var b := a + Vector2(dir.x, dir.z) * tmax
	for p in cells_along(a, b):
		if p == except or not stands(d, p):
			continue
		var h: float = heights if heights is float else float(heights.call(p))
		if ray_box(q, dir, p, h) >= 0.0:
			out.append(p)
	return out


## The squares a floor segment a -> b crosses, in order (a grid walk: square (x, y) spans
## x +- 0.5, y +- 0.5), so a diagonal camera (yaw 45) misses no corner.
static func cells_along(a: Vector2, b: Vector2) -> Array:
	var c := Vector2i(floori(a.x + 0.5), floori(a.y + 0.5))
	var end := Vector2i(floori(b.x + 0.5), floori(b.y + 0.5))
	var out: Array = [c]
	var d := b - a
	var sx := 1 if d.x > 0.0 else -1
	var sy := 1 if d.y > 0.0 else -1
	var tx := INF if absf(d.x) < 1e-9 else ((c.x + 0.5 * sx) - a.x) / d.x
	var ty := INF if absf(d.y) < 1e-9 else ((c.y + 0.5 * sy) - a.y) / d.y
	var dx := INF if absf(d.x) < 1e-9 else 1.0 / absf(d.x)
	var dy := INF if absf(d.y) < 1e-9 else 1.0 / absf(d.y)
	var guard := 0
	while c != end and guard < 64:
		guard += 1
		if tx < ty:
			c.x += sx
			tx += dx
		else:
			c.y += sy
			ty += dy
		out.append(c)
	return out


# --- the subjects: figures and the hovered square ----------------------------------------------

## A figure's drawn place: [board point, height in squares], or null when it isn't drawn.
## The height is read off its token's anchors (head above feet), so any token drawing works.
func figure_place(id: String):
	var at = board._subject_pos(id)
	if at == null:
		return null
	var feet = board.token_anchor(id, "feet")
	var head = board.token_anchor(id, "head")
	var h := 1.5 / cos(pitch())   # a 32x48 standing token
	if feet != null and head != null:
		var o := camera.unproject_position(Vector3.ZERO)
		var per_up := (camera.unproject_position(Vector3.UP) - o).length()   # px per unit of height
		if per_up > 0.001:
			h = maxf(0.2, (feet.y - head.y) / per_up)
	return [Vector2(at), h]


## Points over a figure's billboard: columns `us` (squares along the camera's right) by rows
## `vs` (parts of its height); with `opaque`, only those on the figure's own pixels where its
## sprite's picture can be read (a doll's transparent margin hides nothing and shows nothing).
func figure_samples(id: String, us: Array = FIGURE_U, vs: Array = FIGURE_V, opaque: bool = true) -> Array:
	var place = figure_place(id)
	if place == null:
		return []
	var at: Vector2 = place[0]
	var h: float = place[1]
	var right := camera.global_transform.basis.x
	right.y = 0.0
	right = right.normalized() if right.length() > 0.001 else Vector3.RIGHT
	var img: Image = null
	var px_per_unit := float(BoardView.TILE)
	var node := sprite_for(id)
	if opaque and node is Sprite3D and (node as Sprite3D).texture != null:
		var sp := node as Sprite3D
		img = _image_of(sp.texture)
		px_per_unit = 1.0 / maxf(0.0001, sp.pixel_size * absf(sp.scale.x))
	var out: Array = []
	var all: Array = []
	for u in us:
		for v in vs:
			var q := Vector3(at.x, 0.0, at.y) + right * float(u) + Vector3.UP * float(v) * h
			all.append(q)
			if img != null:
				var x := int(img.get_width() / 2.0 + float(u) * px_per_unit)
				var y := int(img.get_height() * (1.0 - float(v)))
				if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height() or img.get_pixel(x, y).a < 0.5:
					continue
			out.append(q)
	return out if not out.is_empty() else all


func _image_of(tex: Texture2D) -> Image:
	var key := tex.get_instance_id()
	if not _images.has(key):
		var img := tex.get_image()
		if img != null and img.is_compressed():
			img.decompress()
		_images[key] = img
	return _images[key]


## Points over square p: its floor, or its top when p itself stands.
func tile_samples(p: Vector2i, offsets: Array = TILE_SAMPLES) -> Array:
	var y := 0.001
	if stands(GameState.dungeon, p):
		y = height_of(p) + 0.001
	var out: Array = []
	for o in offsets:
		out.append(Vector3(p.x + o.x, y, p.y + o.y))
	return out


# --- the occlusion function (the test reads it) -------------------------------------------------

## How a figure shows: {samples, covered (points a standing square covers now, or once the
## fades settle), outlined (its outline shows), hidden (covered everywhere and no outline)}.
func figure_state(id: String, settled: bool = true) -> Dictionary:
	var pts := figure_samples(id)
	var covered := 0
	var hf := func(p): return height_of(p, settled)
	for q in pts:
		if not walls_between(q, hf).is_empty():
			covered += 1
	var out := outlined.has(id)
	return {"samples": pts.size(), "covered": covered, "outlined": out,
		"hidden": pts.size() > 0 and covered == pts.size() and not out}


## How square p shows: {samples, covered, hidden (every point covered)}.
func tile_state(p: Vector2i, settled: bool = true) -> Dictionary:
	var pts := tile_samples(p)
	var covered := 0
	var hf := func(q): return height_of(q, settled)
	for q in pts:
		if not walls_between(q, hf, p).is_empty():
			covered += 1
	return {"samples": pts.size(), "covered": covered, "hidden": covered == pts.size()}


## Works out which standing squares fade and which figures are outlined, from where the heroes
## are drawn now, the hovered square and the camera. Only each column's lowest point is cast:
## the rays toward an orthographic camera are parallel and every box stands on the floor, so
## the ray from a point higher up the same column crosses a subset of the boxes the lowest
## one crosses (it reaches the walls' height sooner along the same line).
func compute() -> void:
	var t0 := Time.get_ticks_usec()
	wanted = {}
	outlined = {}
	if enabled and GameState.dungeon != null and camera != null and camera.is_inside_tree():
		var full := wall_height()
		var low := [FIGURE_V[0]]
		for id in GameState.player_order:
			for q in figure_samples(id, CUT_U, low, false):
				for p in walls_between(q, full):
					wanted[p] = true
		if hovered != NO_TILE:
			var pts := tile_samples(hovered)
			pts.append_array(tile_samples(hovered, TILE_CUT))
			for q in pts:
				for p in walls_between(q, full, hovered):
					wanted[p] = true
		for id in drawn_figures():
			# each column's lowest point, opaque or not: a covered point higher up the column
			# means this one is covered too (0.13.0 integration: the standing dolls' feet are
			# transparent between the legs, so the opaque lowest row could miss a covered body)
			for q in figure_samples(str(id), FIGURE_U, low, false):
				if not walls_between(q, full).is_empty():
					outlined[id] = true
					break
	spent_usec = Time.get_ticks_usec() - t0


## The figures drawn now (a visible sprite): the only ones that can be covered or outlined.
## A level holds hundreds of creatures, nearly all off screen; looking at every one each frame
## (and every half second for the outlines) cost the 2.5D view its slowest frames (0.13.0
## integration: the bench's frame p95 46 ms with all 493, 29 ms with occlusion off).
func drawn_figures() -> Array:
	var out: Array = []
	for id in Picking3D.figure_ids():
		if sprite_for(str(id)) != null:
			out.append(id)
	return out


# --- each frame ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if board == null or camera == null:
		return
	if follow_mouse:
		hovered = _mouse_tile()
	_since += delta
	var key := _inputs_key()
	if key != _key or _since > 0.5:
		_key = key
		_since = 0.0
		compute()
	step(delta)
	_apply_outlines()


## Eases each square's fade toward wanted (at once with reduce motion) and updates the shader.
func step(delta: float) -> void:
	var speed := INF if board.reduce_motion or delta <= 0.0 else delta / FADE_TIME
	var keys := fade.keys()
	for p in wanted:
		if not fade.has(p):
			keys.append(p)
	for p in keys:
		var was := float(fade.get(p, 0.0))
		var goal := 1.0 if wanted.has(p) else 0.0
		var now := goal if speed == INF else move_toward(was, goal, speed)
		if now <= 0.0:
			if fade.has(p):
				fade.erase(p)
				_tex_dirty = true
		elif now != was:
			fade[p] = now
			_tex_dirty = true
	if _tex_dirty:
		_upload()


## The settled state at once (a test, a cut of the camera): fades done, outlines placed.
func settle() -> void:
	compute()
	step(0.0)
	_apply_outlines()


## What compute() depends on: the camera, the map's explored squares and doors, the hovered
## square, every figure's drawn place (a figure's height is read again at least every half
## second). Unchanged: the last answer stands.
func _inputs_key() -> Array:
	var d: DungeonGenerator = GameState.dungeon
	var key: Array = [hovered, camera.global_transform.basis, d, enabled]
	if d != null:
		key.append(d.revealed.size())
		key.append(d.doors.size())
	for id in drawn_figures():
		key.append(id)
		key.append(board._subject_pos(str(id)))
	return key


func _mouse_tile() -> Vector2i:
	var vp := board.get_viewport()
	if vp == null:
		return NO_TILE
	var mp := vp.get_mouse_position()
	if not vp.get_visible_rect().has_point(mp) or vp.gui_get_hovered_control() != null:
		return NO_TILE
	var hit = Plane(Vector3.UP, 0.0).intersects_ray(camera.project_ray_origin(mp), camera.project_ray_normal(mp))
	return NO_TILE if hit == null else Vector2i(floori(hit.x + 0.5), floori(hit.z + 0.5))


# --- the wall materials ------------------------------------------------------------------------

## A ShaderMaterial whose shader includes cutaway.gdshaderinc: it gets the fades.
func use_material(m: ShaderMaterial) -> void:
	if m != null and not _materials.has(m):
		_materials.append(m)
		_set_params(m)


## Registers every cut-away material under `root` (material_override of its geometry).
func scan(root: Node) -> void:
	if root is GeometryInstance3D:
		var m = (root as GeometryInstance3D).material_override
		if m is ShaderMaterial and _has_cut(m):
			use_material(m)
	for c in root.get_children():
		scan(c)


func materials() -> Array:
	return _materials


static func _has_cut(m: ShaderMaterial) -> bool:
	if m.shader == null:
		return false
	for u in m.shader.get_shader_uniform_list():
		if str(u.get("name", "")) == "cut_tex":
			return true
	return false


func _upload() -> void:
	_tex_dirty = false
	if fade.is_empty():
		_rect = Rect2i()
	else:
		var lo := Vector2i(1 << 30, 1 << 30)
		var hi := Vector2i(-(1 << 30), -(1 << 30))
		for p in fade:
			lo = Vector2i(mini(lo.x, p.x), mini(lo.y, p.y))
			hi = Vector2i(maxi(hi.x, p.x), maxi(hi.y, p.y))
		_rect = Rect2i(lo, hi - lo + Vector2i.ONE)
		var size := _rect.size
		if _img == null or _img.get_size() != size:
			_img = Image.create_empty(size.x, size.y, false, Image.FORMAT_R8)
		_img.fill(Color(0, 0, 0))
		for p in fade:
			_img.set_pixelv(p - _rect.position, Color(float(fade[p]), 0, 0))
		if _tex == null or _tex.get_size() != Vector2(size):
			_tex = ImageTexture.create_from_image(_img)
		else:
			_tex.update(_img)
	for m in _materials:
		_set_params(m)


func _set_params(m: ShaderMaterial) -> void:
	m.set_shader_parameter("cut_tex", _tex)
	m.set_shader_parameter("cut_origin", Vector2(_rect.position))
	m.set_shader_parameter("cut_size", Vector2(_rect.size))
	m.set_shader_parameter("cut_stub_h", STUB_H)
	m.set_shader_parameter("cut_wall_h", wall_height() if camera != null else CameraRig.wall_height())


# --- outlines ----------------------------------------------------------------------------------

func sprite_for(id: String) -> GeometryInstance3D:
	if sprite_of.is_valid():
		return sprite_of.call(id)
	var tokens = board.get("tokens")
	if tokens != null and tokens is Object and tokens.has_method("sprite_of"):
		return tokens.sprite_of(id)
	if is_inside_tree():
		for n in get_tree().get_nodes_in_group("tokens_3d"):
			if n is GeometryInstance3D and str(n.get_meta("token_id", "")) == id:
				return n
	return null


## The colour of a figure's outline: a hero's player colour, the foes' red.
static func outline_color(id: String) -> Color:
	if GameState.players.has(id):
		return Palette.hero(int(GameState.players[id].get("color", 0)))
	return Palette.FOE


func _apply_outlines() -> void:
	for id in drawn_figures():
		var node := sprite_for(str(id))
		if node == null:
			continue
		var mine: ShaderMaterial = _outline_mats.get(id)
		if outlined.has(id):
			if mine == null:
				if _outline_shader == null:
					_outline_shader = load(OUTLINE_SHADER)
				mine = ShaderMaterial.new()
				mine.shader = _outline_shader
				_outline_mats[id] = mine
			var tex = node.get("texture")
			mine.set_shader_parameter("sprite_tex", tex)
			mine.set_shader_parameter("outline_color", outline_color(str(id)))
			if node.material_overlay != mine:
				node.material_overlay = mine
		elif mine != null and node.material_overlay == mine:
			node.material_overlay = null
