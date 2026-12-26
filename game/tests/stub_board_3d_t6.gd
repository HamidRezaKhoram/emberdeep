extends BoardView
## STUB, tests and the bench's self-check only (0.13.0 T6): NOT the 2.5D board. T1 owns the real
## one (scripts/view3d/board_3d.gd, Board3D). This stand-in exists so T6's checks can run in a
## branch without it: the View switch both ways (tests/test_view_setting.gd: a 3D board in the
## tree, its nodes freed when the view switches back) and the 2.5D bench's harness
## (`scripts/bench.sh --view=2.5d --board3d=res://tests/stub_board_3d_t6.gd`: draw calls,
## nodes, a door's rebuild, the build, lights per chunk, shadowed lights). It borrows T0's
## spike for the quads (tools/spike_25d/spike_25d.gd: 16x16 MultiMesh chunks), one torch and one
## billboard per hero, a billboard per creature in sight, and an orthographic camera at pitch 55.
## Picking and anchors are plain projections; no fog, overlays or cutaway.

const CHUNK := 16
const PITCH := CameraRig.PITCH_DEG
const SPIKE_PATH := "res://tools/spike_25d/spike_25d.gd"

var world: Node3D
var camera: Camera3D
var overlay: Node2D
var _spike: Object
var _chunks := {}   # Vector2i chunk -> [MultiMeshInstance3D]
var _drawn: DungeonGenerator
var _seen := {}
var _torches := {}   # hero id -> OmniLight3D
var _figures := {}   # creature id -> Sprite3D
var _eyes: Array = []


func _init() -> void:
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.05
	camera.far = 200.0
	world.add_child(camera)
	overlay = Node2D.new()
	overlay.name = "Overlay"
	add_child(overlay)
	_spike = load(SPIKE_PATH).new()
	_spike.set("CHUNK", CHUNK)


func _ready() -> void:
	get_viewport().canvas_transform = Transform2D.IDENTITY
	if not GameState.game_event.is_connected(presenter.push):
		GameState.game_event.connect(presenter.push)
	visibility_changed.connect(_on_visibility)
	_on_visibility()


func _exit_tree() -> void:
	if GameState.game_event.is_connected(presenter.push) and get_parent() == null:
		pass   # the next board keeps the Presenter's connection (adopt)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _spike != null:
		_spike.free()   # a Node made with .new() and never added: freed by hand
		_spike = null


func _on_visibility() -> void:
	world.visible = is_visible_in_tree()
	camera.current = is_visible_in_tree()


func _process(delta: float) -> void:
	_tick_peek(delta)
	presenter.advance(delta, _truth)
	var at = _subject_pos(camera_subject())
	if at != null:
		_aim(Vector3(at.x, 0, at.y))
	for id in _figures:
		var p = presenter.position_of(id, _pos_of(id))
		if p != null:
			_figures[id].position = Vector3(p.x, 0, p.y)


func _aim(target: Vector3) -> void:
	var p := deg_to_rad(PITCH)
	camera.size = get_viewport().get_visible_rect().size.y / (TILE * maxf(1.0, roundf(zoom_level)))
	camera.position = target + Vector3(0, sin(p), cos(p)) * 40.0
	camera.look_at(target, Vector3.UP)


func _pos_of(id: String) -> Vector2i:
	if GameState.players.has(id):
		return GameState.players[id]["pos"]
	if GameState.monsters.has(id):
		return GameState.monsters[id]["pos"]
	return Vector2i.ZERO


# --- the contract --------------------------------------------------------------------------

func refresh() -> void:
	presenter.mark_stale()
	var d: DungeonGenerator = GameState.dungeon
	if d == null:
		_clear_chunks()
		_drawn = null
		return
	var changed: Array[Vector2i] = []
	var everything := d.take_changes(changed)
	if everything or d != _drawn:
		_drawn = d
		_clear_chunks()
		_build_chunks(d, {})
	elif not changed.is_empty():
		var touched := {}
		for p in changed:
			for dp in [Vector2i.ZERO, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				touched[_chunk_of(p + dp)] = true
		for ch in touched:
			for n in _chunks.get(ch, []):
				n.queue_free()
			_chunks.erase(ch)
		_build_chunks(d, touched)
	update_light()
	_sync_figures()


func _chunk_of(p: Vector2i) -> Vector2i:
	return Vector2i(floori(float(p.x) / CHUNK), floori(float(p.y) / CHUNK))


func _clear_chunks() -> void:
	for ch in _chunks:
		for n in _chunks[ch]:
			n.queue_free()
	_chunks.clear()


func _build_chunks(d: DungeonGenerator, only: Dictionary) -> void:
	var tiles := {}
	if only.is_empty():
		for p in d.revealed:
			tiles[p] = d.get_tile(p)
	else:
		for ch in only:
			for x in range(ch.x * CHUNK, ch.x * CHUNK + CHUNK):
				for y in range(ch.y * CHUNK, ch.y * CHUNK + CHUNK):
					var q := Vector2i(x, y)
					if d.revealed.has(q):
						tiles[q] = d.get_tile(q)
	var tile_of := func(p: Vector2i) -> int: return d.get_tile(p) if d.revealed.has(p) else -1
	var built: Dictionary = _spike.call("_build_multimesh", world, tiles, _spike.call("wall_height", PITCH), tile_of)
	for ch in built:
		_chunks[ch] = built[ch]


func _sync_figures() -> void:
	var want := {}
	for id in GameState.player_order:
		if GameState.players.has(id):
			want[id] = true
	for id in GameState.monsters:
		var m: Dictionary = GameState.monsters[id]
		if shows_creature(m["pos"], bool(m.get("awake", false))):
			want[id] = true
	for id in _figures.keys():
		if not want.has(id):
			_figures[id].queue_free()
			_figures.erase(id)
	for id in want:
		if not _figures.has(id):
			var tex: Texture2D = null
			if GameState.players.has(id):
				tex = hero_token(GameState.players[id])
			else:
				tex = monster_texture(str(GameState.monsters[id]["key"]), id)
			if tex == null:
				tex = PlaceholderTexture2D.new()
				(tex as PlaceholderTexture2D).size = Vector2(32, 32)
			var s: Sprite3D = _spike.call("_token", tex, Vector3.ZERO, PITCH, true)
			world.add_child(s)
			_figures[id] = s
		var p: Vector2i = _pos_of(id)
		_figures[id].position = Vector3(p.x, 0, p.y)
	for id in _torches.keys():
		if not GameState.players.has(id):
			_torches[id].queue_free()
			_torches.erase(id)
	for id in GameState.player_order:
		if not GameState.players.has(id):
			continue
		if not _torches.has(id):
			_torches[id] = _spike.call("_torch", Vector3.ZERO, false)
			world.add_child(_torches[id])
		var hp: Vector2i = GameState.players[id]["pos"]
		_torches[id].position = Vector3(hp.x, 1.1, hp.y)


func reload_art() -> void:
	art.clear()
	BiomeLook.clear()
	_drawn = null
	for id in _figures:
		_figures[id].queue_free()
	_figures.clear()
	refresh()


func redraw() -> void:
	overlay.queue_redraw()


func redraw_tokens() -> void:
	overlay.queue_redraw()


func refresh_intents(_force: bool = false) -> void:
	pass


func update_light(_delta: float = 0.0) -> void:
	var d: DungeonGenerator = GameState.dungeon
	if d == null:
		return
	var eyes: Array = []
	for id in GameState.player_order:
		if GameState.players.has(id) and not GameState.players[id].get("dead", false):
			eyes.append(GameState.players[id]["pos"])
	if eyes == _eyes and not _seen.is_empty():
		return
	_eyes = eyes
	_seen = Lighting.visible_from(d, eyes, GameData.balance.sight_tiles)
	seen_changed.emit()


func tile_to_screen(p: Vector2i) -> Vector2:
	return point_to_screen(Vector2(p), 0.0)


func screen_to_tile(screen: Vector2) -> Vector2i:
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return Vector2i.ZERO
	var hit := from + dir * (-from.y / dir.y)
	return Vector2i(roundi(hit.x), roundi(hit.z))


func point_to_screen(at: Vector2, height: float = 0.0) -> Vector2:
	return camera.unproject_position(Vector3(at.x, height, at.y))


func point_to_local(at: Vector2, height: float = 0.0) -> Vector2:
	return point_to_screen(at, height)


func local_to_point(local: Vector2) -> Vector2:
	return Vector2(screen_to_tile(local))


func token_anchor(id: String, part: String = "center"):
	if not _figures.has(id):
		return null
	var p: Vector3 = _figures[id].position
	var h := {"feet": 0.0, "center": 0.5, "head": 1.0, "badge": 0.1}.get(part, 0.5) as float
	return camera.unproject_position(p + Vector3(0, h, 0))


func visible_tiles() -> Rect2i:
	var c := camera_focus()
	var half := get_viewport().get_visible_rect().size / (TILE * maxf(1.0, zoom_level)) / 2.0 + Vector2(3, 4)
	return Rect2i(Vector2i(c - half), Vector2i(half * 2.0))


func camera_focus() -> Vector2:
	var p := deg_to_rad(PITCH)
	var t := camera.position - Vector3(0, sin(p), cos(p)) * 40.0
	return Vector2(t.x, t.z)


func seen_tiles() -> Dictionary:
	return _seen


func attach_overlay(node: CanvasItem) -> void:
	overlay.add_child(node)


func _fog_visible_changed(_on: bool) -> void:
	pass
