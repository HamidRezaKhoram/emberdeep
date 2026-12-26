extends Node
## tools/render_sprites (0.13.0 T5, DESIGN_NOTES 9.8, docs/ASSETS.md "Rendering a model"): turns a
## 3D model (.glb / .gltf) into the game's standing token PNGs, seen from the 2.5D board's camera
## (orthographic, pitched PITCH degrees down, yaw YAW), on a transparent background, the way
## Hades' and Dead Cells' artists render their 3D models to sprites. The owner can model a figure
## instead of drawing it from the camera's angle by hand. Not part of the game: export_presets.cfg
## leaves tools/* out of every export. README.md beside this file has the walkthrough.
##
## Run in a window (it renders; headless has no renderer), e.g. with tools/render_sprites/render.sh:
##   xvfb-run -a .tools/godot --path game res://tools/render_sprites/render_sprites.tscn -- \
##       --model=/abs/goblin.glb --out=/abs/game/art/monsters/goblin.png [options]
## Options:
##   --pitch=55 --yaw=0     the camera (default: the game's, from scripts/view3d/camera_rig.gd if it says)
##   --size=32x48           the PNG's size in pixels (a square is 32 px wide: 1 model unit per square)
##   --scale=S              model units -> squares (default: fit the model to the frame, printed so a
##                          set of models can share one scale with --scale)
##   --margin=1             pixels kept clear at the top and sides when fitting
##   --facings=1            also render N turns of the model (facings/<name>_<degrees>.png beside --out)
##   --supersample=1        render N times larger and average down (softer shapes; alpha kept hard)
##   --outline              a 1 px dark outline round the figure, as the stand-ins have
##   --normals              also write <name>_n.png, the normal map (view space, OpenGL style: green up)
##   --flat                 no light: the model's own colours (for toon / hand-painted textures)
##   --center=origin        the feet are the model's origin (model it standing on 0,0,0); box: the
##                          middle of its bounding box (for a model whose origin is elsewhere)
##   --make-test-model=PATH write the original test figure (a procedural mesh) as a .glb and quit
##   --self-test            make the test figure, render it with every option, check the PNGs, quit 0/1
## The feet: the model's footprint is centred left-right, and its lowest point on screen sits on
## the PNG's bottom row, so the token's feet are at the bottom centre (the 2.5D spec).

const DEFAULT_PITCH := 50.0
const DEFAULT_YAW := 45.0
const PX_PER_SQUARE := 32.0
const DEFAULT_SIZE := Vector2i(32, 48)
const OUTLINE := Color8(16, 12, 14)
const CAMERA_DISTANCE := 40.0
const TEST_MODEL := "res://tools/render_sprites/models/test_figure.glb"

var _vp: SubViewport
var _cam: Camera3D
var _pivot: Node3D
var _sun: DirectionalLight3D
var _env: WorldEnvironment


func _ready() -> void:
	var a := parse_args(OS.get_cmdline_user_args())
	var code := 0
	if a.has("make-test-model"):
		code = 0 if write_test_model(str(a["make-test-model"])) == OK else 1
	elif a.has("self-test"):
		code = await self_test()
	elif a.has("model") and a.has("out"):
		var res := await render_model(str(a["model"]), str(a["out"]), options(a))
		code = 0 if res.get("ok", false) else 1
	else:
		printerr("render_sprites: give --model=PATH and --out=PATH.png (or --self-test, --make-test-model=PATH); see README.md")
		code = 2
	get_tree().quit(code)


static func parse_args(args: PackedStringArray) -> Dictionary:
	var out := {}
	for s in args:
		if not s.begins_with("--"):
			continue
		var kv := s.substr(2).split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else true
	return out


## The render options from parsed arguments, with the game's camera as the default.
static func options(a: Dictionary) -> Dictionary:
	var size := DEFAULT_SIZE
	if a.has("size"):
		var wh := str(a["size"]).split("x")
		if wh.size() == 2:
			size = Vector2i(int(wh[0]), int(wh[1]))
	return {"pitch": float(a.get("pitch", game_pitch())), "yaw": float(a.get("yaw", game_yaw())), "size": size,
		"scale": float(a.get("scale", 0.0)), "margin": int(a.get("margin", 1)), "facings": maxi(1, int(a.get("facings", 1))),
		"supersample": clampi(int(a.get("supersample", 1)), 1, 8), "outline": a.has("outline"), "normals": a.has("normals"),
		"flat": a.has("flat"), "center": str(a.get("center", "origin"))}


## The 2.5D camera's pitch (degrees) as the board's camera rig says (a constant there), else 55.
static func game_pitch() -> float:
	return _rig_angle(["PITCH_DEG", "PITCH_DEGREES", "PITCH"], DEFAULT_PITCH)


static func game_yaw() -> float:
	return _rig_angle(["YAW_DEG", "YAW_DEGREES", "YAW"], DEFAULT_YAW)


static func _rig_angle(names: Array, fallback: float) -> float:
	var path := "res://scripts/view3d/camera_rig.gd"
	if not ResourceLoader.exists(path):
		return fallback
	var s = load(path)
	if not s is Script:
		return fallback
	var m: Dictionary = (s as Script).get_script_constant_map()
	for n in names:
		if m.has(n) and (typeof(m[n]) == TYPE_FLOAT or typeof(m[n]) == TYPE_INT):
			var v := float(m[n])
			# a constant named without DEG and smaller than 3/4 of pi is in radians
			return rad_to_deg(v) if not str(n).contains("DEG") and absf(v) <= PI * 0.75 and v != 0.0 else v
	return fallback


# --- the stage -------------------------------------------------------------------------------

func _stage(size: Vector2i, flat: bool) -> void:
	if _vp != null:
		_vp.queue_free()
	_vp = SubViewport.new()
	_vp.size = size
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.near = 0.05
	_cam.far = CAMERA_DISTANCE * 3.0
	_vp.add_child(_cam)
	_cam.current = true
	_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.0 if flat else 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_env.environment = env
	_vp.add_child(_env)
	_sun = DirectionalLight3D.new()   # light from the top-left (docs/CONTENT_PLAN.md), a little in front
	_sun.light_energy = 0.0 if flat else 1.1
	_sun.shadow_enabled = false
	_vp.add_child(_sun)
	_sun.look_at_from_position(Vector3(-1.2, 2.0, 1.4), Vector3.ZERO, Vector3.UP)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)


## The camera's frame for a pitch and yaw (degrees): [back (unit, toward the camera), right, up].
static func camera_axes(pitch: float, yaw: float) -> Array:
	var p := deg_to_rad(pitch)
	var y := deg_to_rad(yaw)
	var back := Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p))
	var basis := Basis.looking_at(-back, Vector3.UP)
	return [back, basis.x, basis.y]


## Loads a .glb / .gltf from any path (res://, user:// or the file system) as a node tree, or null.
static func load_model(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var real := ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path
	var err := doc.append_from_file(real, state)
	if err != OK:
		printerr("render_sprites: can't read %s (%s)" % [path, error_string(err)])
		return null
	var root := doc.generate_scene(state)
	return root as Node3D


## The model's box in the pivot's space (every mesh's AABB through its transform).
static func model_aabb(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var todo: Array = [root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children())
		if n is VisualInstance3D:
			var b: AABB = (n as VisualInstance3D).global_transform * (n as VisualInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
	return box


## Every vertex of the model's meshes in the pivot's space (for a tight fit on screen).
static func model_points(root: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var todo: Array = [root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children())
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var xf := (n as MeshInstance3D).global_transform
			for v in (n as MeshInstance3D).mesh.get_faces():
				out.append(xf * v)
	return out


## Renders `model_path` into `out_path` (and the facings and normal map if asked). Returns
## {ok, scale, files: [paths]}.
func render_model(model_path: String, out_path: String, opt: Dictionary) -> Dictionary:
	var model := load_model(model_path)
	if model == null:
		return {"ok": false}
	var size: Vector2i = opt["size"]
	var ss: int = opt["supersample"]
	_stage(size * ss, opt["flat"])
	_pivot.add_child(model)
	await get_tree().process_frame
	var axes := camera_axes(opt["pitch"], opt["yaw"])
	var right: Vector3 = axes[1]
	var up: Vector3 = axes[2]
	var box := model_aabb(model)
	# the feet on the origin: the model's own origin (a model is made standing on it), its lowest
	# point lifted to the floor; a model whose origin lies outside its box is centred on the box
	var foot := Vector3(0.0, box.position.y, 0.0)
	if opt.get("center", "origin") == "box" or not Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(0.01).has_point(Vector2.ZERO):
		foot = Vector3(box.get_center().x, box.position.y, box.get_center().z)
	model.position -= foot
	var points := model_points(model)
	var facings: int = opt["facings"]
	# where the model's vertices land on screen over every facing (in model units, before the scale)
	var min_u := INF
	var max_u := -INF
	var max_r := 0.0
	for f in facings:
		var rot := Basis(Vector3.UP, TAU * f / facings)
		for v in points:
			var c: Vector3 = rot * v
			min_u = minf(min_u, c.dot(up))
			max_u = maxf(max_u, c.dot(up))
			max_r = maxf(max_r, absf(c.dot(right)))
	var h_units := size.y / PX_PER_SQUARE
	var w_units := size.x / PX_PER_SQUARE
	var margin := float(opt["margin"]) / PX_PER_SQUARE
	var scale: float = opt["scale"]
	if scale <= 0.0:
		scale = minf((h_units - margin) / maxf(0.001, max_u - min_u), (w_units * 0.5 - margin) / maxf(0.001, max_r))
	_pivot.scale = Vector3.ONE * scale
	# the lowest point on screen on the bottom row: the camera's centre half a frame above it
	var target := up * (min_u * scale + h_units * 0.5)
	_cam.size = h_units
	_cam.look_at_from_position(target + axes[0] * CAMERA_DISTANCE, target, Vector3.UP)
	var files: Array = []
	var base := out_path.get_basename()
	for f in facings:
		_pivot.rotation.y = TAU * f / facings
		var deg := roundi(360.0 * f / facings)
		var path := out_path if f == 0 else base.get_base_dir().path_join("facings").path_join("%s_%d.png" % [base.get_file(), deg])
		var img := await _capture(ss, opt["outline"])
		if _save(img, path):
			files.append(path)
		if opt["normals"]:
			_normal_pass(model, true)
			var n := await _capture(ss, false)
			_normal_pass(model, false)
			var npath := path.get_basename() + AssetLibrary.NORMAL_SUFFIX + ".png"
			if _save(n, npath):
				files.append(npath)
	print("RENDER_SPRITES model=%s out=%s size=%dx%d pitch=%.1f yaw=%.1f scale=%.4f facings=%d files=%d" % [
		model_path, out_path, size.x, size.y, opt["pitch"], opt["yaw"], scale, facings, files.size()])
	model.queue_free()
	return {"ok": files.size() > 0, "scale": scale, "files": files}


func _save(img: Image, path: String) -> bool:
	var real := ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path
	DirAccess.make_dir_recursive_absolute(real.get_base_dir())
	var err := img.save_png(real)
	if err != OK:
		printerr("render_sprites: can't write %s (%s)" % [path, error_string(err)])
	return err == OK


func _capture(ss: int, outline: bool) -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	if ss > 1:
		img = box_down(img, ss)
	harden_alpha(img)
	if outline:
		add_outline(img, OUTLINE)
	return img


## An image `ss` times smaller, each pixel the alpha-weighted mean of its ss x ss block.
static func box_down(img: Image, ss: int) -> Image:
	var w := img.get_width() / ss
	var h := img.get_height() / ss
	var out := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var acc := Vector3.ZERO
			var a := 0.0
			for j in ss:
				for i in ss:
					var p := img.get_pixel(x * ss + i, y * ss + j)
					acc += Vector3(p.r, p.g, p.b) * p.a
					a += p.a
			var n := float(ss * ss)
			out.set_pixel(x, y, Color(acc.x / a, acc.y / a, acc.z / a, a / n) if a > 0.0 else Color(0, 0, 0, 0))
	return out


## Alpha to 0 or 1 at one half (the game draws tokens with an alpha cut, so no soft edges).
static func harden_alpha(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			p.a = 1.0 if p.a >= 0.5 else 0.0
			if p.a == 0.0:
				p = Color(0, 0, 0, 0)
			img.set_pixel(x, y, p)


## A 1 px outline: every clear pixel beside an opaque one (4-neighbours) in `c`.
static func add_outline(img: Image, c: Color) -> void:
	var edge: Array = []
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			if img.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and img.get_pixelv(q).a > 0.0:
					edge.append(Vector2i(x, y))
					break
	for p in edge:
		img.set_pixelv(p, c)


## The normal pass: each surface's normal in the standing sprite's own frame (x the camera's right,
## y up, z level toward the camera: what a Y-fixed billboard's tangent space is in the game), as
## colour (OpenGL style: green up). A surface facing the camera level is (128, 128, 255).
const NORMAL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back;
uniform vec3 axis_right = vec3(1.0, 0.0, 0.0);
uniform vec3 axis_back = vec3(0.0, 0.0, 1.0);
uniform bool undo_srgb = false;
void fragment() {
	vec3 w = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 n = vec3(dot(w, axis_right), w.y, dot(w, axis_back)) * 0.5 + 0.5;
	ALBEDO = undo_srgb ? mix(pow((n + vec3(0.055)) / vec3(1.055), vec3(2.4)), n / vec3(12.92), lessThan(n, vec3(0.04045))) : n;
}
"""

## Whether the renderer writes ALBEDO through an sRGB curve that the normal pass must undo
## (measured by the self-test: a level, camera-facing surface must read 128, 128, 255).
static var UNDO_SRGB := false
var _saved_materials: Dictionary = {}


func _normal_pass(root: Node, on: bool) -> void:
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = NORMAL_SHADER
	mat.shader = sh
	var back := _cam.global_transform.basis.z
	back.y = 0.0
	mat.set_shader_parameter("axis_right", _cam.global_transform.basis.x)
	mat.set_shader_parameter("axis_back", back.normalized() if back.length() > 0.001 else Vector3(0, 0, 1))
	mat.set_shader_parameter("undo_srgb", UNDO_SRGB)
	var todo: Array = [root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children())
		if n is GeometryInstance3D:
			var g := n as GeometryInstance3D
			if on:
				_saved_materials[g.get_instance_id()] = g.material_override
				g.material_override = mat
			else:
				g.material_override = _saved_materials.get(g.get_instance_id())
	_sun.visible = not on


# --- the test figure ------------------------------------------------------------------------

## An original test figure built from Godot's primitive meshes (a hooded adventurer with a staff,
## about 1.9 units tall, facing +Z, its feet on y = 0), as a scene.
static func test_figure() -> Node3D:
	var root := Node3D.new()
	root.name = "TestFigure"
	var add := func(nm: String, mesh: Mesh, at: Vector3, color: Color) -> void:
		var mi := MeshInstance3D.new()
		mi.name = nm
		mi.mesh = mesh
		mi.position = at
		if mesh is SphereMesh:   # low-poly: a small file, and facets read well at 32 px
			mesh.radial_segments = 12
			mesh.rings = 6
		elif mesh is CapsuleMesh:
			mesh.radial_segments = 12
			mesh.rings = 4
		elif mesh is CylinderMesh:
			mesh.radial_segments = 10
			mesh.rings = 1
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.9
		(mesh as PrimitiveMesh).material = m
		root.add_child(mi)
		mi.owner = root
	var leg := BoxMesh.new()
	leg.size = Vector3(0.17, 0.55, 0.2)
	add.call("LegL", leg, Vector3(-0.12, 0.275, 0), Color("4e3a2a"))
	var leg2 := leg.duplicate() as BoxMesh
	add.call("LegR", leg2, Vector3(0.12, 0.275, 0), Color("4e3a2a"))
	var body := CapsuleMesh.new()
	body.radius = 0.25
	body.height = 0.85
	add.call("Body", body, Vector3(0, 0.95, 0), Color("4a5296"))
	var belt := CylinderMesh.new()
	belt.top_radius = 0.26
	belt.bottom_radius = 0.26
	belt.height = 0.08
	add.call("Belt", belt, Vector3(0, 0.82, 0), Color("6c4a2a"))
	var head := SphereMesh.new()
	head.radius = 0.2
	head.height = 0.4
	add.call("Head", head, Vector3(0, 1.52, 0.02), Color("c89878"))
	var hood := CylinderMesh.new()
	hood.top_radius = 0.0
	hood.bottom_radius = 0.24
	hood.height = 0.42
	add.call("Hood", hood, Vector3(0, 1.78, -0.02), Color("323866"))
	var arm := BoxMesh.new()
	arm.size = Vector3(0.12, 0.55, 0.14)
	add.call("ArmL", arm, Vector3(-0.32, 1.0, 0), Color("4a5296"))
	add.call("ArmR", arm.duplicate() as BoxMesh, Vector3(0.32, 1.0, 0), Color("4a5296"))
	var staff := CylinderMesh.new()
	staff.top_radius = 0.035
	staff.bottom_radius = 0.035
	staff.height = 1.8
	add.call("Staff", staff, Vector3(0.42, 0.9, 0.08), Color("7a5a3a"))
	var gem := SphereMesh.new()
	gem.radius = 0.07
	gem.height = 0.14
	add.call("Gem", gem, Vector3(0.42, 1.82, 0.08), Color("8ad0ff"))
	return root


## Writes the test figure as a .glb (GLTFDocument), so the render reads a real model file.
static func write_test_model(path: String) -> Error:
	var fig := test_figure()
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(fig, state)
	if err == OK:
		var real := ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path
		DirAccess.make_dir_recursive_absolute(real.get_base_dir())
		err = doc.write_to_filesystem(state, real)
	fig.free()
	print("RENDER_SPRITES test model %s: %s" % [path, error_string(err)])
	return err


# --- the self-test --------------------------------------------------------------------------

## Makes the test figure, renders it (front with its normal map, four facings, the outline,
## supersampled, a 32x32 card and the flat light) and checks what the PNGs must be. 0 when all pass.
func self_test() -> int:
	var dir := "user://render_sprites_self_test/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var model := dir + "test_figure.glb"
	var fails: Array = []
	if write_test_model(model) != OK:
		fails.append("the test figure could not be written as a .glb")
	var shipped := ProjectSettings.globalize_path(TEST_MODEL)
	if not FileAccess.file_exists(shipped):
		fails.append("the shipped test model %s is missing" % TEST_MODEL)
	var opt := options({"normals": true, "outline": true})
	var r := await render_model(model, dir + "figure.png", opt)
	var img := Image.load_from_file(ProjectSettings.globalize_path(dir + "figure.png"))
	if not r.get("ok", false) or img == null:
		fails.append("no figure.png")
	else:
		_check_token(img, DEFAULT_SIZE, fails, "front")
		var n := Image.load_from_file(ProjectSettings.globalize_path(dir + "figure_n.png"))
		var mid := _torso_normal(img, n) if n != null else Color()
		print("RENDER_SPRITES normal at the body's front %s" % mid)
		# seen from above, the torso faces the camera and a little up: about (0.5, 0.5-0.75, 0.9+)
		if n == null or mid.b < 0.85 or absf(mid.r - 0.5) > 0.1 or mid.g < 0.5 or mid.g > 0.78 or n.get_pixel(0, 0).a != 0.0:
			fails.append("the normal map's torso faces the camera, a little up: about (0.5, 0.6, 0.95), got %s" % mid)
		var head := n.get_pixel(16, 3) if n != null else Color()
		if n != null and head.a > 0.0 and head.g < 0.55:
			fails.append("the hood's top faces up (green over a half), got %s" % head)
		if img.get_pixel(0, 0).a != 0.0 or img.get_pixel(31, 0).a != 0.0:
			fails.append("transparent corners")
		var outlined := false
		for y in img.get_height():
			for x in img.get_width():
				outlined = outlined or img.get_pixel(x, y).is_equal_approx(OUTLINE)
		if not outlined:
			fails.append("--outline draws the outline")
	var turns := await render_model(model, dir + "turns.png", options({"facings": 4}))
	var front := Image.load_from_file(ProjectSettings.globalize_path(dir + "turns.png"))
	var side := Image.load_from_file(ProjectSettings.globalize_path(dir + "facings/turns_90.png"))
	if turns.get("files", []).size() != 4 or front == null or side == null or side.get_data() == front.get_data():
		fails.append("four facings, the side unlike the front (%d files)" % turns.get("files", []).size())
	var soft := await render_model(model, dir + "soft.png", options({"supersample": 4, "pitch": 50, "yaw": 0}))
	var simg := Image.load_from_file(ProjectSettings.globalize_path(dir + "soft.png")) if soft.get("ok", false) else null
	if simg == null:
		fails.append("supersampled render")
	else:
		_check_token(simg, DEFAULT_SIZE, fails, "supersampled at 50")
	var card := await render_model(shipped, dir + "card.png", options({"size": "32x32", "flat": true}))
	var cimg := Image.load_from_file(ProjectSettings.globalize_path(dir + "card.png")) if card.get("ok", false) else null
	if cimg == null:
		fails.append("the shipped .glb renders as a 32x32 card")
	else:
		_check_token(cimg, Vector2i(32, 32), fails, "card")
	var same := await render_model(model, dir + "again.png", opt)
	var again := Image.load_from_file(ProjectSettings.globalize_path(dir + "again.png")) if same.get("ok", false) else null
	if again == null or img == null or again.get_data() != img.get_data():
		fails.append("the same model renders to the same pixels")
	for f in fails:
		printerr("RENDER_SPRITES self-test FAIL: " + str(f))
	print("RENDER_SPRITES self-test %s (%d problems) pngs in %s" % ["ok" if fails.is_empty() else "FAILED", fails.size(), ProjectSettings.globalize_path(dir)])
	return 0 if fails.is_empty() else 1


## A token: the right size, something drawn, its lowest pixel on the bottom row near the middle
## (the feet at the bottom centre) and its top within a couple of pixels of the frame's (fitted).
static func _check_token(img: Image, size: Vector2i, fails: Array, what: String) -> void:
	if img.get_size() != size:
		fails.append("%s: %s, not %s" % [what, img.get_size(), size])
		return
	var top := -1
	var bottom := -1
	for y in size.y:
		for x in size.x:
			if img.get_pixel(x, y).a > 0.5:
				if top < 0:
					top = y
				bottom = y
	if top < 0:
		fails.append("%s: nothing drawn" % what)
		return
	var feet := false
	for y in range(size.y - 3, size.y):
		for x in range(size.x / 2 - 5, size.x / 2 + 5):
			feet = feet or img.get_pixel(x, y).a > 0.5
	if bottom < size.y - 1 or not feet:
		fails.append("%s: the feet at the bottom centre (lowest row %d, something near the middle of the bottom rows: %s)" % [what, bottom, feet])
	var left := size.x
	var right := -1
	for y in size.y:
		for x in size.x:
			if img.get_pixel(x, y).a > 0.5:
				left = mini(left, x)
				right = maxi(right, x)
	if top > 3 and left > 2 and right < size.x - 3:
		fails.append("%s: fitted to the frame (top row %d, columns %d-%d)" % [what, top, left, right])


## The mean normal over the figure's torso: the middle columns, 35-65 % down the figure.
static func _torso_normal(img: Image, n: Image) -> Color:
	var top := img.get_height()
	var bottom := 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				top = mini(top, y)
				bottom = maxi(bottom, y)
	var acc := Color(0, 0, 0, 0)
	var k := 0
	for y in range(top + int((bottom - top) * 0.35), top + int((bottom - top) * 0.65)):
		for x in range(img.get_width() / 2 - 4, img.get_width() / 2 + 3):
			var p := n.get_pixel(x, y)
			if p.a > 0.5:
				acc += p
				k += 1
	return acc / float(k) if k > 0 else Color()
