class_name Board3D
extends BoardView
## The 2.5D board (ROADMAP 0.13.0, DESIGN_NOTES 9.8, view-contract.md): the same game seen from
## a three-quarter angle, walls standing up, figures standing in the room. The node main.gd
## holds as `board` when Settings > Display > View is 2.5D (main.set_board(Board3D.new())); it
## implements every BoardView method, so main.gd, the HUD's glue, the dev tools, the shots and
## the bots never know which board draws. View only: it reads GameState and never changes it.
##
## The scene (built in _init, so Board3D.new() is complete before it enters the tree):
##   Board3D (Node2D)
##     world (Node3D)      the 3D scene: `meshes` (BoardMeshes: floors, walls, faces, stairs,
##                         dressing, in 16x16 chunks), `env` (WorldEnvironment), the plain
##                         torches and tokens (when T3's / T2's parts are absent), and whatever
##                         the parts add
##     rig (CameraRig)     the orthographic Camera3D: follow, whole zoom steps, shake, snapping
##     overlay (Node2D)    screen space, above the 3D: attach_overlay() nodes (the pings), the
##                         plain overlays (path, targeting, areas, floaters, rings, intents)
##
## The parts (T2-T4) fill slots: `tokens_3d` (Tokens3D), `light_3d` (BoardLight3D),
## `overlays_3d` (Overlays3D), `picking` (Picking3D), `occlusion` (Occlusion3D). _make_parts()
## creates them, one line each; _ready() calls `part.attach(self, world, rig, overlay)` on each
## (a part that is a Node with no parent after that is added under the board, so its _process
## runs) and wires them: the rig shakes the camera (tokens_3d.shake_camera = false), occlusion
## finds the sprites (occlusion.sprite_of = tokens_3d.sprite_of) and gets every board material
## (occlusion.use_material). Each BoardView method calls the part that owns it when it is there
## (has_method checks), else does a plain version itself, so the board is whole alone:
##   tokens_3d:   refresh(), reload_art(), redraw(), redraw_tokens(), refresh_intents(force),
##                token_anchor(id, part), point_to_screen(at, h) (its pixel-snapped sprites);
##                replaces the plain sprites, rings, intents, floaters and projectiles
##   light_3d:    mark_dirty() (refresh, F8), update(GameState, delta) -> seen changed, `seen`,
##                set_fog_visible(on), `reduce_motion`; replaces the plain torches and the
##                board's own sight
##   overlays_3d: refresh() (overlays changed), attach_floor(node) (attach_overlay: the pings
##                draw on the floor), Overlays3D.point_to_local / local_to_point (that floor
##                canvas's world pixels); replaces the plain path, targeting and area overlays
##   picking:     screen_to_tile(s) (a figure's upper half picks its square), tile_to_screen(p)
##   occlusion:   its own _process (fades and outlines), use_material(m)
## Coordinates: square (x, y) is centred on (x, 0, y); a board point `at` at height h is
## Vector3(at.x, h, at.y) (view-contract.md 4). The overlay draws in screen space, so without
## T4's floor canvas point_to_local() is point_to_screen().

const BOARD_TOKEN_SIZE := Vector2(32, 32)
## Squares per side of a mesh chunk (T3 reads it to keep <= 8 lights per chunk).
const CHUNK := BoardMeshes.CHUNK
## Whole zoom steps (a square is TILE * zoom screen pixels wide: the art's pixels stay whole).
const ZOOM_STEPS_MIN := 1.0
const ZOOM_STEPS_MAX := 4.0
const BACKGROUND := Color(0.055, 0.043, 0.035)
const AMBIENT := Color(0.32, 0.3, 0.36)
const AMBIENT_ENERGY := 0.55
const TORCH_HEIGHT := 1.1
const TORCH_LEAD := 0.45   # squares toward the camera (see _place_plain_torches)
const TORCH_ENERGY := 1.6
const TORCH_ATTENUATION := 1.2
const FLASH_MONSTER := Color(2.5, 2.5, 2.5)
const FLASH_HERO := Color(2.2, 0.6, 0.5)

var world := Node3D.new()
var rig := CameraRig.new()
## The camera (the rig itself: a Camera3D), for the parts' attach().
var camera: Camera3D = rig
var overlay := _Overlay.new()
var meshes := BoardMeshes.new()
var env := WorldEnvironment.new()
var environment := Environment.new()

## The parts T2-T4 build (null until their line in _make_parts()).
var tokens_3d = null
var light_3d = null
var overlays_3d = null
var picking = null
var occlusion = null
## The names T2-T4's tests and parts read (tests/test_board_view.gd, test_targeting.gd,
## Occlusion3D.wall_height()): the same parts under their tracks' own names.
var overlays:
	get: return overlays_3d
var tokens:
	get: return tokens_3d
var light:
	get: return light_3d
## How tall a standing square is (world units): CameraRig.wall_height().
var wall_h: float:
	get: return CameraRig.wall_height()

var _seen: Dictionary = {}
var _eyes_key: Array = []
var _light_dirty := true
var _drawn_dungeon: DungeonGenerator
var _zoom_accum := 0.0
var _clock := 0.0
var _vp_size := Vector2(1280, 720)
## The plain parts: torches, standing sprites, the intents' preview.
var _torches: Array[OmniLight3D] = []
var _sprites: Array[Sprite3D] = []
var _plain_intents := IntentIcons.new()
var _disc_cache: Dictionary = {}
var _pings: Pings = null
var _ping_heads := _PingHeads.new()
var _torch_lead := Vector3(CameraRig.back_dir().x, 0.0, CameraRig.back_dir().z).normalized() * TORCH_LEAD


func _init() -> void:
	world.name = "World3D"
	add_child(world)
	world.add_child(meshes)
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = BACKGROUND
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = AMBIENT
	environment.ambient_light_energy = AMBIENT_ENERGY
	env.name = "Environment"
	env.environment = environment
	world.add_child(env)
	rig.name = "Rig"
	add_child(rig)
	overlay.name = "Overlay"
	overlay.board = self
	add_child(overlay)
	_ping_heads.name = "PingHeads"
	_ping_heads.board = self
	_ping_heads.z_index = 20   # over the figures' marks and the floaters, as a ping is over all on the top-down board
	overlay.add_child(_ping_heads)
	meshes.art = art
	_plain_intents.view = self
	zoom_level = 2.0
	_make_parts()


## The parts of the other tracks, one line each, tokens first (occlusion reads its sprites):
##   tokens_3d = Tokens3D.new()            (T2, scripts/view3d/tokens_3d.gd)
##   light_3d = BoardLight3D.new()         (T3, scripts/view3d/light_3d.gd)
##   overlays_3d = Overlays3D.new()        (T4, scripts/view3d/overlays_3d.gd)
##   picking = Picking3D.new()             (T4, scripts/view3d/picking.gd)
##   occlusion = Occlusion3D.new()         (T4, scripts/view3d/occlusion.gd)
## (each track's class name as its file declares it).
func _make_parts() -> void:
	tokens_3d = Tokens3D.new()
	light_3d = BoardLight3D.new()
	overlays_3d = Overlays3D.new()
	picking = Picking3D.new()
	occlusion = Occlusion3D.new()


func _ready() -> void:
	# MapView's Camera2D may have left its canvas transform on the viewport: the overlay is
	# in screen space
	get_viewport().canvas_transform = Transform2D.IDENTITY
	if not GameState.game_event.is_connected(presenter.push):   # adopt(): already listening
		GameState.game_event.connect(presenter.push)
	_plain_intents.reload_art()
	for part in parts():
		_attach(part)
	visibility_changed.connect(_on_visibility_changed)
	_on_visibility_changed()
	_vp_size = get_viewport().get_visible_rect().size
	rig.zoom_shown = zoom_level
	rig.hud_px = hud_width
	rig.apply(_vp_size)


func _exit_tree() -> void:
	rig.current = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_plain_intents):
		_plain_intents.free()   # never in the tree: only its preview is used


## The parts present, in a fixed order.
func parts() -> Array:
	var out: Array = []
	for p in [tokens_3d, light_3d, overlays_3d, picking, occlusion]:
		if p != null:
			out.append(p)
	return out


func _attach(part) -> void:
	if part.has_method("attach"):
		part.attach(self, world, rig, overlay)
	if part is Node and (part as Node).get_parent() == null:
		add_child(part)
	if part == tokens_3d and "shake_camera" in part:
		part.shake_camera = false   # the rig shakes the camera (CameraRig.follow)
	if part == occlusion:
		if "sprite_of" in part and tokens_3d != null and tokens_3d.has_method("sprite_of"):
			part.sprite_of = tokens_3d.sprite_of
		if part.has_method("use_material"):
			for k in meshes.materials:
				part.use_material(meshes.materials[k])
			meshes.material_hook = func(_kind, m): part.use_material(m)


## Calls `method` on `part` with `args` if the part is there and has it; true if it did.
static func _delegate(part, method: String, args: Array = []) -> bool:
	if part == null or not part.has_method(method):
		return false
	part.callv(method, args)
	return true


func _on_visibility_changed() -> void:
	var on := is_visible_in_tree()
	world.visible = on
	# the title screen shows no dungeon: no camera (so the 3D world isn't drawn), no environment
	env.environment = environment if on else null
	if is_inside_tree():
		rig.current = on
		if on:
			get_viewport().canvas_transform = Transform2D.IDENTITY
	for part in parts():
		_delegate(part, "set_board_visible", [on])


func adopt(old: BoardView) -> void:
	super.adopt(old)
	# whole steps only: the top-down board's 1.15x steps snap to the nearest whole zoom
	zoom_level = clampf(roundf(zoom_level), ZOOM_STEPS_MIN, ZOOM_STEPS_MAX)
	rig.zoom_shown = zoom_level
	meshes.level_biome = level_biome


# --- what every board implements -------------------------------------------------------------

func refresh() -> void:
	presenter.mark_stale()
	_light_dirty = true
	_update_map()
	_delegate(light_3d, "mark_dirty")
	for part in [tokens_3d, overlays_3d, occlusion]:
		_delegate(part, "refresh")
	if tokens_3d == null:
		_plain_intents.refresh()
		_update_plain_tokens()
	overlay.queue_redraw()


func reload_art() -> void:
	art.clear()
	BiomeLook.clear()
	_plain_intents.reload_art()
	_disc_cache.clear()
	meshes.reload_art()
	_delegate(light_3d, "mark_dirty")   # BiomeLook.clear() re-reads the tints
	for part in [tokens_3d, overlays_3d, occlusion]:
		_delegate(part, "reload_art")
	_drawn_dungeon = null
	refresh()


func redraw() -> void:
	for part in [tokens_3d, overlays_3d]:
		_delegate(part, "redraw")
	if tokens_3d == null:
		_update_plain_tokens()
	overlay.queue_redraw()


func redraw_tokens() -> void:
	if not _delegate(tokens_3d, "redraw_tokens"):
		_update_plain_tokens()


func refresh_intents(force: bool = false) -> void:
	if not _delegate(tokens_3d, "refresh_intents", [force]):
		_plain_intents.refresh(force)
		overlay.queue_redraw()


## What the party sees: T3's light when present (BoardLight3D.update: the same
## Lighting.visible_from call the top-down LightOverlay makes, its torches and fog texture);
## else the board's own, from the heroes' squares (recomputed only when a hero changes square
## or the map changed) and a plain torch on each hero. Emits seen_changed when it changes.
func update_light(delta: float = 0.0) -> void:
	if light_3d != null and light_3d.has_method("update"):
		var changed: bool = light_3d.update(GameState, delta)
		_seen = light_3d.seen
		if changed:
			if tokens_3d == null:
				_update_plain_tokens()
			seen_changed.emit()
		return
	var d: DungeonGenerator = GameState.dungeon
	if d == null:
		return
	var points: Array = []
	var radii: Array = []
	var eyes: Array = []
	for id in GameState.player_order:
		var h: Dictionary = GameState.players[id]
		if h.get("dead", false):
			continue
		var at = presenter.position_of(id, h["pos"])
		if at == null:
			continue
		points.append(Vector2(at))
		eyes.append(Vector2i(Vector2(at).round()))
		var ft := maxi(Spellcasting.light_feet(h), ItemEffects.light_feet(h))
		radii.append(float(ft) / float(GameData.heroes.feet_per_square) if ft > 0 else LightOverlay.TORCH_RADIUS_TILES)
	if _light_dirty or eyes != _eyes_key:
		var was := _seen
		_seen = Lighting.visible_from(d, eyes, GameData.balance.sight_tiles)
		_eyes_key = eyes
		_light_dirty = false
		if was != _seen:
			if tokens_3d == null:
				_update_plain_tokens()
			seen_changed.emit()
	_place_plain_torches(points, radii)


func tile_to_screen(p: Vector2i) -> Vector2:
	if picking != null and picking.has_method("tile_to_screen"):
		return picking.tile_to_screen(p)
	return point_to_screen(Vector2(p))


## The square under a screen point: T4's ray picking (a figure's upper half picks its square)
## when present, else the square where the camera's ray meets the floor (y = 0).
func screen_to_tile(screen: Vector2) -> Vector2i:
	if picking != null and picking.has_method("screen_to_tile"):
		return picking.screen_to_tile(screen)
	return Vector2i(floor_point(screen).round())


func point_to_screen(at: Vector2, height: float = 0.0) -> Vector2:
	if tokens_3d != null and tokens_3d.has_method("point_to_screen"):
		return tokens_3d.point_to_screen(at, height)
	if not rig.is_inside_tree():
		return Vector2.ZERO
	return rig.unproject_position(Vector3(at.x, height, at.y))


## The space of attach_overlay()'s nodes: T4's floor canvas (the top-down board's world
## pixels) when present, else the overlay's screen space.
func point_to_local(at: Vector2, height: float = 0.0) -> Vector2:
	if overlays_3d != null and overlays_3d.has_method("point_to_local"):
		return overlays_3d.point_to_local(at, height)
	return point_to_screen(at, height)


func local_to_point(local: Vector2) -> Vector2:
	if overlays_3d != null and overlays_3d.has_method("local_to_point"):
		return overlays_3d.local_to_point(local)
	return floor_point(local)


## The board point where the camera's ray through screen point `screen` meets the floor (y = 0).
func floor_point(screen: Vector2) -> Vector2:
	if not rig.is_inside_tree():
		return Vector2.ZERO
	var o := rig.project_ray_origin(screen)
	var n := rig.project_ray_normal(screen)
	if absf(n.y) < 1e-6:
		return Vector2(o.x, o.z)
	var t := -o.y / n.y
	var hit := o + n * t
	return Vector2(hit.x, hit.z)


## A token's parts on screen: T2's sprites when present; else the plain standing card:
## feet on the floor at its square's centre, its head at the card's top, the badge at its
## lower right.
func token_anchor(id: String, part: String = "center"):
	if tokens_3d != null and tokens_3d.has_method("token_anchor"):
		return tokens_3d.token_anchor(id, part)
	var at = _subject_pos(id)
	if at == null:
		return null
	var p := Vector2(at)
	var tall := _token_height(id)
	match part:
		"feet":
			return point_to_screen(p)
		"head":
			return point_to_screen(p, tall)
		"badge":
			return point_to_screen(p + Vector2(0.31, 0.0), tall * 0.2)
	return point_to_screen(p, tall * 0.5)


## How tall a plain token stands (world units): its picture's pixel height, shown whole.
func _token_height(id: String) -> float:
	var px := float(BOARD_TOKEN_SIZE.y)
	if GameState.players.has(id):
		var doll := hero_token(GameState.players[id])
		if doll != null:
			px = float(doll.get_height())
	return px / TILE * CameraRig.sprite_scale_y()


## The squares the camera shows, with a margin: the floor under the screen's corners, two more
## squares south (walls there stand up into view) and two all round.
func visible_tiles() -> Rect2i:
	if not rig.is_inside_tree():
		return Rect2i()
	var r := Rect2(floor_point(Vector2.ZERO), Vector2.ZERO)
	for c in [Vector2(_vp_size.x, 0), Vector2(0, _vp_size.y), _vp_size]:
		r = r.expand(floor_point(c))
	var lo := Vector2i(r.position.floor()) - Vector2i(2, 2)
	var hi := Vector2i(r.end.ceil()) + Vector2i(3, 5)
	return Rect2i(lo, hi - lo)


func camera_focus() -> Vector2:
	return rig.focus


func seen_tiles() -> Dictionary:
	return _seen


func attach_overlay(node: CanvasItem) -> void:
	if overlays_3d != null and overlays_3d.has_method("attach_floor"):
		overlays_3d.attach_floor(node)
	else:
		overlay.add_child(node)
	if node is Pings:
		# the pings' ring lies on the floor; their pin head and words stand up, in screen space
		# above the figures (_PingHeads): a ping on a creature's square shows over it
		var pings := node as Pings
		pings.standing = true
		_pings = pings
		if not pings.tree_exiting.is_connected(_on_pings_leaving):
			pings.tree_exiting.connect(_on_pings_leaving.bind(pings), CONNECT_ONE_SHOT)


## The pings move to another board (main.set_board): the top-down one draws all of a ping.
func _on_pings_leaving(pings: Pings) -> void:
	if is_instance_valid(pings):
		pings.standing = false
	if _pings == pings:
		_pings = null


## A square's ping pin: the screen point where its head goes, over the head of a figure standing
## there (the top-down board's pin clears the square; here it clears the figure), else about a
## figure's height above the floor.
func ping_head_at(p: Vector2i) -> Vector2:
	for id in GameState.player_order:
		if Vector2i(GameState.players[id]["pos"]) == p:
			var h = token_anchor(id, "head")
			if h != null:
				return h
	for id in GameState.monsters:
		if Vector2i(GameState.monsters[id]["pos"]) == p:
			var h = token_anchor(id, "head")
			if h != null:
				return h
	return point_to_screen(Vector2(p), 1.0)


func _fog_visible_changed(on: bool) -> void:
	if meshes:
		meshes.set_fog_visible(on)
	_delegate(light_3d, "set_fog_visible", [on])


func _overlays_changed() -> void:
	_delegate(overlays_3d, "refresh")
	if overlay:
		overlay.queue_redraw()


func _tokens_changed() -> void:
	if not _delegate(tokens_3d, "redraw_tokens") and is_inside_tree():
		_update_plain_tokens()


func _hud_width_changed() -> void:
	if rig:
		rig.hud_px = hud_width


func _reduce_motion_changed(on: bool) -> void:
	if light_3d != null and "reduce_motion" in light_3d:
		light_3d.reduce_motion = on


# --- zoom: whole steps ------------------------------------------------------------------------

## Mouse wheel: one whole zoom step per notch (fractional steps, a trackpad's, add up).
func zoom_by(steps: float) -> void:
	_zoomed_by_hand = true
	_zoom_accum += steps
	var whole := int(_zoom_accum) if absf(_zoom_accum) >= 1.0 else 0
	_zoom_accum -= whole
	zoom_level = clampf(roundf(zoom_level) + whole, ZOOM_STEPS_MIN, ZOOM_STEPS_MAX)


## The window's zoom: 2 at 720 and 800 lines, 3 at 1080, 1 under 720; always whole.
func fit_zoom() -> float:
	var h := get_viewport_rect().size.y if is_inside_tree() else 720.0
	return clampf(floorf(h / 360.0), ZOOM_STEPS_MIN, 3.0)


func reset_zoom() -> void:
	_zoomed_by_hand = false
	_zoom_accum = 0.0
	zoom_level = fit_zoom()


# --- every frame ------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	_vp_size = get_viewport().get_visible_rect().size
	var was_animating := presenter.animating()
	presenter.advance(delta, _truth)
	update_light(delta)
	if not _zoomed_by_hand:
		zoom_level = fit_zoom()
	_tick_peek(delta)
	var follow := camera_subject()
	rig.hud_px = hud_width
	rig.follow(_subject_pos(follow), follow == focus_id, delta, _vp_size, zoom_level, reduce_motion, top_reserve, presenter.shake)
	if tokens_3d == null and (was_animating or presenter.animating()):
		_update_plain_tokens()
	if visible:
		overlay.queue_redraw()   # screen space: the camera moves everything on it
		_ping_heads.queue_redraw()


## The map: a new one (a new delve, the stairs, a load) gets its biome and a full build; a
## door opening rebuilds only its chunks (BoardMeshes.update).
func _update_map() -> void:
	var d: DungeonGenerator = GameState.dungeon
	if d != _drawn_dungeon:
		_drawn_dungeon = d
		level_biome = BiomeLook.level_biome(d, GameState.setting_id)
		meshes.level_biome = level_biome
		if light_3d == null:   # T3's part sets the environment's background and ambient itself
			environment.background_color = BACKGROUND
		rig.reset()
		for l in _torches:
			l.light_color = BiomeLook.torch_color(level_biome, GameState.setting_id)
	meshes.update(d)


## What the board draws in the camera's view now (bench and tests; draw calls in the
## Compatibility renderer without shadows are one per mesh node and sprite in view).
func drawn_in_view() -> Dictionary:
	var r := visible_tiles()
	var lo := BoardMeshes.chunk_of(r.position)
	var hi := BoardMeshes.chunk_of(r.end)
	var n := 0
	for ch in meshes.chunks:
		if ch.x >= lo.x and ch.x <= hi.x and ch.y >= lo.y and ch.y <= hi.y:
			n += (meshes.chunks[ch] as Dictionary).size()
	var sprites := 0   # every visible sprite of the board (the plain ones or T2's)
	var lights := 0
	for node in world.find_children("*", "", true, false):
		if node is SpriteBase3D and (node as Node3D).is_visible_in_tree():
			sprites += 1
		elif node is Light3D and (node as Node3D).is_visible_in_tree():
			lights += 1
	return {"meshes": n, "sprites": sprites, "lights": lights}


## Every node of the 3D board (meshes, lights, tokens, the parts' own).
func node_count() -> int:
	return _count(world) + 1


static func _count(n: Node) -> int:
	var c := 1
	for k in n.get_children():
		c += _count(k)
	return c


# --- the plain parts (when T2 / T3 aren't there) -----------------------------------------------

## A torch on each hero who sees (no shadows: PERFORMANCE.md's verdict), the biome's colour.
func _place_plain_torches(points: Array, radii: Array) -> void:
	while _torches.size() < points.size():
		var l := OmniLight3D.new()
		l.light_color = BiomeLook.torch_color(level_biome, GameState.setting_id)
		l.light_energy = TORCH_ENERGY
		l.omni_attenuation = TORCH_ATTENUATION
		l.shadow_enabled = false
		world.add_child(l)
		_torches.append(l)
	for i in _torches.size():
		var l := _torches[i]
		l.visible = i < points.size()
		if l.visible:
			var p: Vector2 = points[i]
			# held a little toward the camera: a light in a billboard's own plane leaves its
			# bearer dark (the sprite faces the camera, the light grazes it)
			l.position = Vector3(p.x, TORCH_HEIGHT, p.y) + _torch_lead
			l.omni_range = float(radii[i])


## The plain standing tokens: a Sprite3D per creature and item the party sees, from the same
## pictures as the top-down view (hero dolls, creature PNGs, item icons), feet on the square.
func _update_plain_tokens() -> void:
	if not is_inside_tree():
		return
	var n := 0
	var d: DungeonGenerator = GameState.dungeon
	if d != null:
		var area := visible_tiles()
		var pr := presenter
		for it in GameState.items:
			if area.has_point(it["pos"]) and _seen.has(it["pos"]):
				var tex := floor_item_texture(it)
				if tex == null:
					tex = _disc(Color("ffd36b"), false)
				_sprite(n, tex, Vector2(it["pos"]), Color.WHITE, 0.6)
				n += 1
		for id in GameState.monsters:
			var m: Dictionary = GameState.monsters[id]
			if not area.has_point(m["pos"]):
				continue
			var at = pr.position_of(id, m["pos"])
			if at == null or not shows_creature(Vector2i(Vector2(at).round()), m.get("awake", true)):
				continue
			var tex := monster_texture(str(m["key"]), id)
			if tex == null:
				tex = _disc(Palette.FOE, true)
			var mod := Color.WHITE if m.get("awake", true) else Color(0.55, 0.55, 0.6)
			if pr.flashes.has(id):
				mod = FLASH_MONSTER
			_sprite(n, tex, Vector2(at), mod, 1.0)
			n += 1
		for id in pr.ghosts:
			var g: Dictionary = pr.ghosts[id]
			var gat: Vector2 = pr.visual.get(id, Vector2(g["pos"]))
			if shows_creature(Vector2i(gat.round()), true):
				var tex := monster_texture(str(g.get("key", "")), id) if str(g.get("key", "")) != "" else null
				_sprite(n, tex if tex != null else _disc(Palette.FOE, true), gat, Color(1, 1, 1, float(g["alpha"])), 1.0)
				n += 1
		for id in GameState.player_order:
			var h: Dictionary = GameState.players[id]
			var at = pr.position_of(id, h["pos"])
			if at == null:
				continue
			var tex: Texture2D = hero_token(h)
			var mod := Color.WHITE
			if tex == null:
				var s := hero_texture(str(h.get("class", "")))
				tex = s[0]
				if tex != null and s[1]:
					mod = Palette.hero(int(h["color"]))
			if tex == null:
				tex = _disc(Palette.hero(int(h["color"])), false)
			if h.get("dead", false):
				mod = Color(0.25, 0.25, 0.25)
			elif int(h["hp"]) <= 0:
				mod = mod.darkened(0.55)
			if pr.flashes.has(id):
				var fc: Color = pr.flash_colors.get(id, Color())
				mod = FLASH_HERO if fc.a == 0.0 else fc * 1.6
			_sprite(n, tex, Vector2(at), mod, 1.0)
			n += 1
	for i in range(n, _sprites.size()):
		_sprites[i].visible = false


## Sprite `i` of the pool showing `tex` standing at board point `at`.
func _sprite(i: int, tex: Texture2D, at: Vector2, mod: Color, scale_k: float) -> void:
	while _sprites.size() <= i:
		var s := Sprite3D.new()
		s.pixel_size = 1.0 / TILE
		s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		s.shaded = true
		s.centered = true
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(s)
		_sprites.append(s)
	var s := _sprites[i]
	s.visible = true
	s.texture = tex
	s.modulate = mod
	s.offset = Vector2(0, tex.get_height() / 2.0)   # the feet on the square's centre
	s.position = Vector3(at.x, 0.0, at.y)
	s.scale = Vector3(scale_k, scale_k * CameraRig.sprite_scale_y(), scale_k)


## A plain stand-in picture: a disc (friends) or a square (foes) in `c`.
func _disc(c: Color, square: bool) -> Texture2D:
	var k := "%s|%d" % [c.to_html(), int(square)]
	if _disc_cache.has(k):
		return _disc_cache[k]
	var img := Image.create_empty(TILE, TILE, false, Image.FORMAT_RGBA8)
	for y in TILE:
		for x in TILE:
			var inside := (x >= 4 and x < TILE - 4 and y >= 4 and y < TILE - 4) if square else Vector2(x + 0.5, y + 0.5).distance_to(Vector2(16, 16)) <= 13.0
			if inside:
				img.set_pixel(x, y, c)
	_disc_cache[k] = ImageTexture.create_from_image(img)
	return _disc_cache[k]


## The board point's ring on the floor, as screen points (a circle of `radius` squares).
func floor_ring(at: Vector2, radius: float, segments: int = 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in segments + 1:
		var a := TAU * k / segments
		pts.append(point_to_screen(at + Vector2(cos(a), sin(a)) * radius))
	return pts


## Square p's outline on the floor (shrunk by `inset` squares), as screen points.
func floor_square(p: Vector2i, inset: float = 0.06) -> PackedVector2Array:
	var h := 0.5 - inset
	var c := Vector2(p)
	return PackedVector2Array([point_to_screen(c + Vector2(-h, -h)), point_to_screen(c + Vector2(h, -h)),
		point_to_screen(c + Vector2(h, h)), point_to_screen(c + Vector2(-h, h))])


## The plain overlays in screen space (when T4's / T2's parts aren't there): the path, the
## targeting squares, an area, the heroes' rings, the foes' intents, floaters, rings and shots.
func _draw_plain_overlay(ci: CanvasItem) -> void:
	if GameState.dungeon == null:
		return
	var z := rig.zoom_shown
	if overlays_3d == null:
		var o := overlay_squares()
		var path: Array = o["path"]
		for i in path.size():
			var reach := i < int(o["path_reach"])
			ci.draw_colored_polygon(floor_square(path[i], 0.3), Color(UiTheme.CANDLE, 0.55 if reach else 0.25))
		for p in o["reach_near"]:
			_quad(ci, p, Color(1.0, 0.85, 0.45, 0.12), Color(1.0, 0.85, 0.45, 0.35))
		for p in o["reach_far"]:
			_quad(ci, p, Color(0, 0, 0, 0), Color(0.85, 0.6, 0.35, 0.3))
		for p in o["area_range"]:
			_quad(ci, p, Color(0, 0, 0, 0), Color(0.7, 0.75, 1.0, 0.25))
		for p in o["area"]:
			_quad(ci, p, Color(1.0, 0.55, 0.25, 0.22), Color(1.0, 0.6, 0.3, 0.7))
		for p in o["targets"]:
			_quad(ci, p, Color(0, 0, 0, 0), Color(Palette.TARGET, 0.7))
		if o["selected"] != null:
			var sel: Vector2i = o["selected"]
			_quad(ci, sel, Color(Palette.TARGET, 0.18), Palette.TARGET, 2.5)
			var actor := str(targeting.get("actor", casting.get("actor", "")))
			var from = _subject_pos(actor)
			if from != null:
				ci.draw_dashed_line(point_to_screen(from), point_to_screen(Vector2(sel)), Color(Palette.TARGET, 0.8), 2.0, 6.0, true)
	if tokens_3d == null:
		var active := GameState.current_actor()
		for id in GameState.player_order:
			var at = _subject_pos(id)
			if at == null:
				continue
			var h: Dictionary = GameState.players[id]
			var c: Color = Palette.hero(int(h["color"])) if not h.get("dead", false) else Color("2a2a2a")
			ci.draw_polyline(floor_ring(at, 0.42), Color(c, 0.9), 2.0, true)
			if id == active:
				ci.draw_polyline(floor_ring(at, 0.55), Palette.ACTIVE, 2.5, true)
			elif id == highlight_id:
				ci.draw_polyline(floor_ring(at, 0.62), Color(UiTheme.CANDLE, 0.9), 2.0, true)
		for id in _plain_intents.shown:
			if not GameState.monsters.has(id) or (presenter.busy() and presenter.shown_actor == id):
				continue
			var head = token_anchor(id, "head")
			if head != null:
				IntentIcons.draw_icon(ci, IntentPreview.icon(_plain_intents.shown[id]), Vector2(head) - Vector2(0, IntentIcons.SIDE * z * 0.6), IntentIcons.SIDE * z, art)
		for r in presenter.rings:
			var k := 1.0 - float(r["t"]) / float(r["dur"])
			var radius := lerpf(float(r["from"]), float(r["to"]), 1.0 - (1.0 - k) * (1.0 - k))
			var col: Color = r["color"]
			col.a = 1.0 - k
			ci.draw_polyline(floor_ring(Vector2(r["pos"]), radius, 32), col, float(r["width"]), true)
		for p in presenter.projectiles:
			var a := point_to_screen(Vector2(p["from"]), 0.6)
			var b := point_to_screen(Vector2(p["to"]), 0.6)
			var at := a.lerp(b, float(p["k"]))
			ci.draw_line(at - (b - a).normalized() * 10.0 * z, at, p["color"], 2.0 * z, true)
		for f in presenter.floaters:
			var rise := Presenter.floater_rise(f) * z
			var col: Color = f["color"]
			col.a = clampf(float(f["t"]) / 0.3, 0.0, 1.0)
			var size := int(f.get("size", 15))
			var text := str(f["text"])
			var width := maxf(TILE * 5 * z, UiTheme.font("damage").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size * z)).x + 8.0)
			var pos := point_to_screen(Vector2(f["pos"]), CameraRig.sprite_scale_y()) + Vector2(-width * 0.5, -4.0 * z - rise)
			UiTheme.draw_text(ci, pos, text, "damage", width, col, HORIZONTAL_ALIGNMENT_CENTER, maxi(4, int(size * z) / 4), int(size * z))


func _quad(ci: CanvasItem, p: Vector2i, fill: Color, edge: Color, width: float = 1.0) -> void:
	var q := floor_square(p)
	if fill.a > 0.0:
		ci.draw_colored_polygon(q, fill)
	if edge.a > 0.0:
		var closed := q.duplicate()
		closed.append(q[0])
		ci.draw_polyline(closed, edge, width, true)


## The screen-space layer above the 3D (attach_overlay's nodes are its children).
class _Overlay:
	extends Node2D
	var board

	func _draw() -> void:
		if board != null:
			board._draw_plain_overlay(self)


## The pings' standing part (Pings.draw_standing), in screen space above everything on the board.
class _PingHeads:
	extends Node2D
	var board

	func _draw() -> void:
		if board == null or board._pings == null or not is_instance_valid(board._pings):
			return
		var pg: Pings = board._pings
		if pg.markers.is_empty() and not pg.is_open():
			return
		pg.draw_standing(self, func(p: Vector2i) -> Vector2: return board.tile_to_screen(p), board.ping_head_at, pg.screen_map_area(get_viewport_rect().size))
