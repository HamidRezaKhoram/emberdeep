class_name Overlays3D
extends Node3D
## The 2.5D board's floor overlays (0.13.0 T4, DESIGN_NOTES 9.8): the mouse's path, the
## targeting mode's squares in reach (near and far), the targets, the line to the chosen one,
## its cover mark, the cast mode's area, range, foes and allies inside and the aim, and the
## pings, all drawn ON THE FLOOR: walls in front hide them as they hide the floor (and fade with
## it, occlusion.gd), figures stand on top of them.
##
## How: the squares come from BoardView.overlay_squares(), the same squares the rules return
## (Rules.area() via CastMode, MouseController.plan()'s path, BoardView.targeting_squares()),
## kept in `drawn` (tests/test_targeting.gd compares them with the rules and with the
## top-down board). They are drawn by the top-down view's own 2D code (MouseController.
## draw_preview, AreaPreview.draw and draw_targeting) onto a 2D canvas in a SubViewport whose
## canvas is the board's world pixels (one square = BoardView.TILE, as on the top-down board)
## for the window of squares the camera shows; its texture lies on one unshaded quad just
## above the floor (one draw call, re-rendered only when an overlay or the window changes, or
## while a ping animates). The pixels per square follow the zoom (TILE * zoom_level), so the
## canvas is about as sharp as the screen across, foreshortened by the pitch as the floor is.
## Nodes given to attach_floor() (the pings: BoardView.attach_overlay) draw on that canvas too,
## in the top-down board's point_to_local space, unchanged.
##
## Board3D (T1), once in _ready:
##   overlays.attach(self, world, camera, overlay)
## and delegates:
##   func _overlays_changed(): if overlays: overlays.refresh()
##   func attach_overlay(node): overlays.attach_floor(node)
##   func point_to_local(at, h := 0.0): return Overlays3D.point_to_local(at, h)
##   func local_to_point(local): return Overlays3D.local_to_point(local)

## Height of the overlay quad above the floor (world units; orthographic depth is linear).
const LIFT := 0.012
## The window of squares is snapped to this many squares (fewer re-renders as the camera moves).
const SNAP := 4
## Squares of margin round the camera's footprint.
const MARGIN := 2
## The canvas's largest side, px (a GL texture limit the old laptops keep).
const MAX_PX := 4096

var board: BoardView
var camera: Camera3D
## What the overlay draws now: BoardView.overlay_squares() at the last refresh().
var drawn: Dictionary = {}
## The window of squares on the canvas now, and its pixels per square.
var window := Rect2i()
var px_per_square := float(BoardView.TILE)
## Re-renders of the canvas so far (the bench and the tests read it).
var renders := 0
var _sv: SubViewport
var _canvas: _FloorCanvas
var _quad: MeshInstance3D
var _plane: PlaneMesh
var _dirty := true


func attach(b: BoardView, w: Node3D, cam: Camera3D, _overlay: Node2D = null) -> void:
	board = b
	camera = cam
	name = "Overlays3D"
	_sv = SubViewport.new()
	_sv.name = "FloorCanvas"
	_sv.transparent_bg = true
	_sv.disable_3d = true
	_sv.size = Vector2i(64, 64)
	_sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	_sv.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	add_child(_sv)
	_canvas = _FloorCanvas.new()
	_canvas.overlays = self
	_sv.add_child(_canvas)
	_plane = PlaneMesh.new()
	_plane.size = Vector2(1, 1)
	_quad = MeshInstance3D.new()
	_quad.name = "FloorOverlay"
	_quad.mesh = _plane
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = _floor_shader()
	m.set_shader_parameter("canvas", _sv.get_texture())
	_quad.material_override = m
	_quad.visible = false
	add_child(_quad)
	if get_parent() == null:
		w.add_child(self)
	if not b.seen_changed.is_connected(refresh):
		b.seen_changed.connect(refresh)


## The overlays changed (targeting, casting, path_preview) or what the party sees: take the
## squares again and redraw.
func refresh() -> void:
	if board == null:
		return
	drawn = board.overlay_squares()
	_dirty = true
	if _canvas:
		_canvas.queue_redraw()


## The floor quad's shader: the canvas as drawn, unlit. A transparent SubViewport's 2D canvas
## holds premultiplied colour (blending over an empty target multiplies by alpha), so it is
## blended as premultiplied: mixing it again would darken every half-clear mark.
static func _floor_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D canvas : source_color, filter_linear, repeat_disable;
void fragment() {
	vec4 c = texture(canvas, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
"""
	return sh


## A 2D node (the pings) that draws on the floor in point_to_local() space.
func attach_floor(node: CanvasItem) -> void:
	_canvas.add_child(node)


## The canvas node attached nodes live in (its parent viewport is the floor's SubViewport).
func floor_canvas() -> Node2D:
	return _canvas


## Board point `at` (squares) at `height` in the floor canvas's space: the top-down board's
## world pixels, so a node drawn for the top-down board draws the same here.
static func point_to_local(at: Vector2, height: float = 0.0) -> Vector2:
	return (at + Vector2(0.5, 0.5)) * BoardView.TILE - Vector2(0, height * BoardView.TILE)


static func local_to_point(local: Vector2) -> Vector2:
	return local / BoardView.TILE - Vector2(0.5, 0.5)


## Anything on the canvas to show: an overlay's squares or an attached node with marks.
func has_content() -> bool:
	if not (drawn.get("path", []) as Array).is_empty() or not board.casting.is_empty() or not board.targeting.is_empty():
		return true
	return _attached_busy()


func _attached_busy() -> bool:
	if _canvas == null:
		return false
	for c in _canvas.get_children():
		if c.has_method("is_open") and (c.is_open() or not (c.get("markers") as Array).is_empty()):
			return true
	return false


func _process(_delta: float) -> void:
	if board == null or camera == null or not camera.is_inside_tree():
		return
	var busy := has_content()
	_quad.visible = busy and board.visible
	if not busy:
		return
	_place_window()
	# a caster or shooter whose walk is playing: the line starts where it is drawn
	if board.presenter.animating() and (not board.casting.is_empty() or not board.targeting.is_empty()):
		_dirty = true
		_canvas.queue_redraw()
	if _attached_busy():
		_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		renders += 1
	elif _dirty:
		_sv.render_target_update_mode = SubViewport.UPDATE_ONCE
		renders += 1
	_dirty = false


## The squares the camera shows (its footprint on the floor, with a margin), snapped, and the
## canvas sized and placed to cover them.
func _place_window() -> void:
	var vp := camera.get_viewport()
	var size := vp.get_visible_rect().size
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in [Vector2.ZERO, Vector2(size.x, 0), Vector2(0, size.y), size]:
		var hit = Plane(Vector3.UP, 0.0).intersects_ray(camera.project_ray_origin(c), camera.project_ray_normal(c))
		if hit == null:
			continue
		lo = Vector2(minf(lo.x, hit.x), minf(lo.y, hit.z))
		hi = Vector2(maxf(hi.x, hit.x), maxf(hi.y, hit.z))
	if lo.x == INF:
		return
	var a := Vector2i(floori((lo.x - MARGIN) / SNAP) * SNAP, floori((lo.y - MARGIN) / SNAP) * SNAP)
	var b := Vector2i(ceili((hi.x + MARGIN) / SNAP) * SNAP, ceili((hi.y + MARGIN) / SNAP) * SNAP)
	var win := Rect2i(a, b - a)
	var px := float(BoardView.TILE) * maxf(1.0, board.zoom_level)
	px = minf(px, floorf(MAX_PX / float(maxi(win.size.x, win.size.y))))
	if win == window and px == px_per_square:
		return
	window = win
	px_per_square = px
	_sv.size = Vector2i(roundi(win.size.x * px), roundi(win.size.y * px))
	var s := px / BoardView.TILE
	_sv.canvas_transform = Transform2D(0.0, Vector2(s, s), 0.0, -Vector2(win.position) * BoardView.TILE * s)
	_plane.size = Vector2(win.size)
	_quad.position = Vector3(win.position.x - 0.5 + win.size.x / 2.0, LIFT, win.position.y - 0.5 + win.size.y / 2.0)
	_dirty = true
	_canvas.queue_redraw()


## The canvas: draws `drawn` with the top-down view's own overlay code.
class _FloorCanvas:
	extends Node2D
	var overlays

	func _ready() -> void:
		light_mask = 0

	## The floor colour (pings keep 3:1 over it, as on the top-down board).
	func floor_color_at(p: Vector2i) -> Color:
		return overlays.board.floor_color_at(p)

	func _draw() -> void:
		var b: BoardView = overlays.board
		var o: Dictionary = overlays.drawn
		if o.is_empty():
			return
		var tile := BoardView.TILE
		if not (o["path"] as Array).is_empty():
			MouseController.draw_preview(self, {"path": o["path"], "reach": o["path_reach"], "goal": o["path_goal"],
				"kind": o["path_kind"], "provokes": int(b.path_preview.get("provokes", -1))}, tile)
		if not b.casting.is_empty():
			var c := b.casting.duplicate()
			c["tiles"] = o["area"]
			c["target_tiles"] = o["targets"]
			c["foe_tiles"] = o["foes_in_area"]
			c["ally_tiles"] = o["allies_in_area"]
			c["selected"] = o["selected"]
			var in_range := {}
			for p in o["area_range"]:
				in_range[p] = true
			var at = b.presenter.position_of(str(c.get("actor", "")), c["origin"])
			AreaPreview.draw(self, c, tile, in_range, Vector2(at) if at != null else Vector2(-9999, -9999))
		if not b.targeting.is_empty():
			var t := b.targeting.duplicate()
			t["targets"] = o["targets"]
			if o["selected"] != null:
				t["selected"] = o["selected"]
			t["cover"] = o["cover"]
			var at = b.presenter.position_of(str(t.get("actor", "")), t["origin"])
			AreaPreview.draw_targeting(self, t, [o["reach_near"], o["reach_far"]], Vector2(at) if at != null else Vector2(t["origin"]), tile)
