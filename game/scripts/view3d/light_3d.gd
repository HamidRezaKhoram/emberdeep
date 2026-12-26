class_name BoardLight3D
extends Node3D
## 0.13.0 T3, light and fog for the 2.5D board (ROADMAP 0.13.0 "Light and fog", DESIGN_NOTES 9.8,
## docs/PERFORMANCE.md "The 2.5D view's budgets"). View only: it reads GameState and the pure
## `Lighting`, and never changes either. (Godot's own `Light3D` is the lights' base class, so this
## part is `BoardLight3D`.)
##
## What it does, all from the squares the top-down view uses:
## - **What the party sees:** `seen` = Lighting.visible_from(map, the heroes' squares, sight), the
##   very call and the very eyes MapView's LightOverlay makes (the eyes rounded from the
##   Presenter's positions), recomputed only when a hero changes square or the map changed.
## - **The fog data texture:** one texel per square of the explored part of the map (see
##   game/shaders/fog.gdshaderinc for the channels), set as the global shader uniforms the board
##   shader reads: explored and seen, explored and out of sight (remembered), unexplored. Only the
##   texels that changed are rewritten when the party moves (the squares that came into or went
##   out of sight, and squares a door revealed); the whole texture only for a new map or when the
##   explored part outgrows it.
## - **Torches:** an OmniLight3D on each hero who sees (the Light cantrip's and a Driftglobe's
##   radius where larger, as the top-down view), in the biome's torch colour, the party's torches
##   sharing their light (energy over the square root of how many, as 0.12.0's top-down torches),
##   flickering a little unless Reduce motion; no shadows (PERFORMANCE.md: 0 shadowed lights).
## - **A few fixed lights per biome:** the rooms whose kind holds a light source (a shrine's
##   candles, a barracks' brazier, the lair's glow, the stair landing's lamp, the fungal caverns'
##   glow ...; ROOM_LIGHTS and BIOME_ROOM_LIGHTS) and the stairs down, lit only while the party
##   sees that spot (the fog keeps torchlight off unseen squares anyway), at most FIXED_MAX.
## - **Never more than MAX_LIGHTS_PER_CHUNK (8) lights touching a chunk** (the Compatibility
##   renderer's per-object limit, rendering/limits/opengl/max_lights_per_object): fixed lights
##   that would put a board chunk over it are left dark, the farthest from the party first.
## - **Biome tints:** the torch colour and the remembered squares' tint per level biome
##   (BiomeLook.torch_color / remembered_color, the top-down view's), and the WorldEnvironment's
##   ambient light and background.
##
## The hooks Board3D (T1) calls, one line each:
##   _ready():            light = BoardLight3D.new(); light.attach(self, world, rig_camera, overlay)
##   refresh():           light.mark_dirty()
##   update_light(delta): if light.update(GameState, delta): seen_changed.emit()
##   seen_tiles():        return light.seen
##   _fog_visible_changed(on): light.set_fog_visible(on)
##   _reduce_motion_changed(on): light.reduce_motion = on
##   reload_art():        light.mark_dirty()   (BiomeLook.clear() re-reads the tints)
## and board.gdshader includes res://shaders/fog.gdshaderinc and calls it as that file shows.

## Squares per board chunk side (T1's board_meshes.gd builds one MultiMesh per texture per
## CHUNK x CHUNK block; T0's spike chose 16). Read from the board's `CHUNK` when it has one.
const CHUNK := 16
## The renderer's per-object light limit (Compatibility: rendering/limits/opengl/max_lights_per_object).
const MAX_LIGHTS_PER_CHUNK := 8
## How tall a chunk's box is (a wall at pitch 60, the tallest the owner may pick: 1.5 / cos 60).
const CHUNK_HEIGHT := 3.0
const TORCH_HEIGHT := 1.2        # squares above the floor a hero holds the torch
const TORCH_RADIUS := 4.5        # squares (LightOverlay.TORCH_RADIUS_TILES)
const TORCH_ENERGY := 1.1        # one hero's torch; shared by sqrt(heroes) as 0.12.0's top-down torches
const TORCH_ATTENUATION := 0.6
const FIXED_MAX := 4             # fixed (room) lights lit at once
const FIXED_HEIGHT := 1.5
## Ambient light over every explored square, so a square in sight away from a torch shows its art
## as the top-down view draws it (the fog's dusk does the falloff toward the edge of sight).
const AMBIENT_COLOR := Color(1, 1, 1)
const AMBIENT_ENERGY := 1.0
## Texels of slack round the explored part when the texture is (re)made, so a door opening rarely
## outgrows it.
const MARGIN := 24

## Rooms whose kind holds a light, in any biome: colour "torch" (the biome's torchlight) or
## "accent" (the biome's accent), energy, range in squares. View only, read from the room's kind.
const ROOM_LIGHTS := {
	"shrine": {"color": "accent", "energy": 0.9, "range": 4.0},
	"lair": {"color": "accent", "energy": 1.0, "range": 5.0},
	"barracks": {"color": "torch", "energy": 0.8, "range": 4.0},
	"library": {"color": "torch", "energy": 0.6, "range": 3.5},
	"stair landing": {"color": "torch", "energy": 0.7, "range": 3.5},
}
## Per biome, room kinds that glow there only (the overgrown and fungal caverns' glowing growth,
## the mines' lanterns in a hall, the crypt's candles).
const BIOME_ROOM_LIGHTS := {
	"overgrown": {"cavern": {"color": "accent", "energy": 0.6, "range": 4.0}},
	"fungal_deep": {"cavern": {"color": "accent", "energy": 0.8, "range": 4.5}, "well room": {"color": "accent", "energy": 0.6, "range": 3.5}},
	"mines": {"hall": {"color": "torch", "energy": 0.7, "range": 4.0}},
	"crypt": {"crypt": {"color": "accent", "energy": 0.6, "range": 3.5}},
	"cellars": {"well room": {"color": "accent", "energy": 0.4, "range": 3.0}},
}
## The stairs down glow a little in the biome's accent, so the way on reads in the dark.
const STAIRS_LIGHT := {"color": "accent", "energy": 0.5, "range": 2.5}

## Microseconds spent in update() since the game started (all instances); also added to
## LightOverlay.spent_usec so PerfCounters' "lighting_ms" counts the 3D view's light too.
static var spent_usec := 0
## The instance that set the global fog uniforms last (a board swap frees the old one after the
## new one attached: only the owner turns the fog off on its way out).
static var _owner_id := 0

var board: BoardView
var world: Node3D
var camera: Camera3D
var overlay: Node2D
var reduce_motion := false
var fog_visible := true
## Squares the party sees now (Lighting.visible_from), {Vector2i: true}: what seen_tiles() returns.
var seen: Dictionary = {}
var torch_color := LightOverlay.TORCH_COLOR
var remembered_color := Lighting.REMEMBERED_COLOR
var accent_color := Color.WHITE
var biome := ""
## Counters for tests and the bench: full texture paints, texels rewritten in all, sight passes.
var full_paints := 0
var texels_written := 0
var sight_updates := 0
var fresh_by_box := 0                 # door reveals found from the doors' and rooms' box (no key scan)
var last_texels := 0

var _dungeon: DungeonGenerator
var _setting := ""
var _rect := Rect2i()                 # squares the texture covers (texel (0,0) = _rect.position)
var _bytes := PackedByteArray()
var _image: Image
var _texture: ImageTexture
var _revealed_n := -1
var _opened_n := -1
var _rooms_n := -1
var _eyes_key: Array = []
var _points: Array = []
var _dirty := true
var _clock := 0.0
var _torches: Array[OmniLight3D] = []
var _fixed: Array[OmniLight3D] = []
var _sources: Array = []              # [{at: Vector3, sq: Vector2i, color, energy, range}]
var _fresh: Array = []                # squares revealed since the last update
var _env: WorldEnvironment
var _chunk := CHUNK


## Puts the part on the board: its lights under `world`, the WorldEnvironment configured (made if
## the world has none), the global fog uniforms pointed at its texture.
func attach(b: BoardView, w: Node3D, cam: Camera3D = null, ov: Node2D = null) -> void:
	board = b
	world = w
	camera = cam
	overlay = ov
	name = "Light"
	if b != null:
		reduce_motion = b.reduce_motion
		fog_visible = b.fog_visible
		var c = b.get("CHUNK")
		if c is int and c > 0:
			_chunk = c
	if w != null and get_parent() == null:
		w.add_child(self)
	_env = _find_environment(w)
	if _env == null and w != null:
		_env = WorldEnvironment.new()
		_env.name = "Environment"
		w.add_child(_env)
	if _env != null:
		if _env.environment == null:
			_env.environment = Environment.new()
		configure_environment(_env.environment)
	_owner_id = get_instance_id()
	_set_globals()
	_dirty = true


func _exit_tree() -> void:
	if _owner_id == get_instance_id():
		_owner_id = 0
		RenderingServer.global_shader_parameter_set("fog_on", false)


## GameState changed (Board3D.refresh(), F8): sight is recomputed on the next update.
## `everything`: the whole map is new (DungeonGenerator.take_changes() said true; F8's re-read of
## the biome tints): the texture is painted again whole and the lights re-tinted.
func mark_dirty(everything: bool = false) -> void:
	_dirty = true
	if everything:
		_dungeon = null


## The dev panel's fog off: every explored square drawn as if seen, torches lighting all.
func set_fog_visible(on: bool) -> void:
	fog_visible = on
	if _owner_id == get_instance_id():
		RenderingServer.global_shader_parameter_set("fog_on", on)


## Called every frame by Board3D.update_light(delta). Cheap unless a hero changed square or the
## map changed. Returns true when the seen set changed (Board3D emits seen_changed).
func update(gs = null, delta: float = 0.0) -> bool:
	var t0 := Time.get_ticks_usec()
	var changed := _update(gs if gs != null else _game_state(), delta)
	var spent := Time.get_ticks_usec() - t0
	spent_usec += spent
	LightOverlay.spent_usec += spent
	return changed


func _update(gs, delta: float) -> bool:
	_clock += delta
	var d: DungeonGenerator = gs.dungeon if gs != null else null
	if d == null:
		var had := not seen.is_empty()
		seen = {}
		_dungeon = null
		_place_torches([], [])
		_place_fixed()
		return had
	var lights := _hero_lights(gs)
	var points: Array = lights[0]
	var radii: Array = lights[1]
	var eyes: Array = []
	for p in points:
		eyes.append(Vector2i((p as Vector2).round()))
	var new_map := d != _dungeon or str(gs.setting_id) != _setting or d.revealed.size() < _revealed_n
	if new_map:
		_dungeon = d
		_setting = str(gs.setting_id)
		_retint(d)
		_revealed_n = -1
		_opened_n = -1
		_rooms_n = -1
		_dirty = true
	var revealed_grew := d.revealed.size() != _revealed_n
	if d.opened_doors.size() != _opened_n or revealed_grew:
		_dirty = true   # a door opened: lines of sight changed even if no hero moved
	_fresh = _new_revealed(d) if revealed_grew and not new_map else []
	if d.rooms.size() != _rooms_n:
		_collect_sources(d, maxi(_rooms_n, 0))
		_rooms_n = d.rooms.size()
	var sight := int(GameData.balance.sight_tiles)
	var was := seen
	var sight_changed := _dirty or eyes != _eyes_key
	if sight_changed:
		sight_updates += 1
		seen = Lighting.visible_from(d, eyes, sight)
		_eyes_key = eyes
		_points = points
	var repaint := new_map or not _covers(d, revealed_grew)
	if repaint:
		_paint_all(d, sight)
	elif sight_changed or revealed_grew:
		_paint_changed(d, was, sight, revealed_grew)
	_revealed_n = d.revealed.size()
	_opened_n = d.opened_doors.size()
	_dirty = false
	_place_torches(points, radii)
	_place_fixed()
	return sight_changed and seen != was


# --- what the party sees ---------------------------------------------------------------------

func _game_state():
	return Engine.get_main_loop().root.get_node_or_null("GameState") if Engine.get_main_loop() else null


## [points, radii]: each hero who can see, at its drawn position (the Presenter's, as MapView's
## update_light), and its light's radius in squares.
func _hero_lights(gs) -> Array:
	var points: Array = []
	var radii: Array = []
	for id in gs.player_order:
		var h: Dictionary = gs.players[id]
		if h.get("dead", false):
			continue
		var at = Vector2(h["pos"])
		if board != null and board.presenter != null:
			at = board.presenter.position_of(id, h["pos"])
		if at == null:
			continue
		points.append(at)
		var ft := maxi(Spellcasting.light_feet(h), ItemEffects.light_feet(h))
		var r := TORCH_RADIUS
		if ft > 0:
			r = float(ft) / float(GameData.heroes.feet_per_square)
		radii.append(r)
	return [points, radii]


# --- the fog data texture --------------------------------------------------------------------

## The texel of square p: [explored, seen, dusk] as bytes (fog.gdshaderinc's channels).
static func texel(d: DungeonGenerator, p: Vector2i, visible: Dictionary, points: Array, sight: int) -> PackedByteArray:
	if d == null or not d.revealed.has(p):
		return PackedByteArray([0, 0, 0, 255])
	if not visible.has(p):
		return PackedByteArray([255, 0, 0, 255])
	var a := Lighting.shade(Lighting.Seen.VISIBLE, Lighting.nearest_light(Vector2(p), points), sight).a
	return PackedByteArray([255, 255, int(round(clampf(a / Lighting.DUSK_COLOR.a, 0.0, 1.0) * 255.0)), 255])


## How the texel's bytes read back (Lighting.Seen): what the shader's fog_overlay() branches on.
static func seen_of(bytes: PackedByteArray, i: int = 0) -> int:
	if bytes[i] < 128:
		return Lighting.Seen.UNKNOWN
	return Lighting.Seen.VISIBLE if bytes[i + 1] >= 128 else Lighting.Seen.REMEMBERED


## The square a texel index stands for, and back (tests, the bench).
func rect() -> Rect2i:
	return _rect


func texture() -> ImageTexture:
	return _texture


## The texel bytes of square p as the texture holds them (unexplored outside it).
func texel_at(p: Vector2i) -> PackedByteArray:
	if not _rect.has_point(p):
		return PackedByteArray([0, 0, 0, 255])
	var i := ((p.y - _rect.position.y) * _rect.size.x + (p.x - _rect.position.x)) * 4
	return _bytes.slice(i, i + 4)


## Does the texture still cover every explored square? (A door that revealed squares past it
## needs a new, larger texture.)
func _covers(d: DungeonGenerator, revealed_grew: bool) -> bool:
	if _texture == null or _rect.size == Vector2i.ZERO:
		return false
	if not revealed_grew:
		return true
	for p in _fresh:
		if not _rect.has_point(p):
			return false
	return true


## Squares revealed since the last update. A door's reveal (its corridor and the room behind)
## lies in the box round the doors opened and the rooms built since: those squares that are
## explored but whose texel still reads unexplored are the new ones; if they don't add up to how
## much `revealed` grew, every key after the last count (a Dictionary keeps insertion order, and
## the rules only add to it within one map).
func _new_revealed(d: DungeonGenerator) -> Array:
	var need := d.revealed.size() - _revealed_n
	if _revealed_n < 0 or need <= 0:
		return [] if _revealed_n >= 0 else d.revealed.keys()
	var box := Rect2i()
	var has := false
	for i in range(maxi(_rooms_n, 0), d.rooms.size()):
		var r: Rect2i = d.rooms[i]["rect"]
		box = r.grow(1) if not has else box.merge(r.grow(1))
		has = true
	for i in range(maxi(_opened_n, 0), d.opened_doors.size()):
		var r2 := Rect2i(d.opened_doors[i], Vector2i.ONE).grow(1)
		box = r2 if not has else box.merge(r2)
		has = true
	if has and box.get_area() <= 4 * need + 4096:
		var out: Array = []
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				var p := Vector2i(x, y)
				if d.revealed.has(p) and (not _rect.has_point(p) or _bytes[((p.y - _rect.position.y) * _rect.size.x + (p.x - _rect.position.x)) * 4] == 0):
					out.append(p)
		if out.size() == need:
			fresh_by_box += 1
			return out
	return d.revealed.keys().slice(_revealed_n)


func _paint_all(d: DungeonGenerator, sight: int) -> void:
	var lo := Vector2i(2147483647, 2147483647)
	var hi := Vector2i(-2147483647, -2147483647)
	for p in d.revealed:
		lo = Vector2i(mini(lo.x, p.x), mini(lo.y, p.y))
		hi = Vector2i(maxi(hi.x, p.x), maxi(hi.y, p.y))
	if d.revealed.is_empty():
		lo = Vector2i.ZERO
		hi = Vector2i.ZERO
	_rect = Rect2i(lo - Vector2i(MARGIN, MARGIN), hi - lo + Vector2i(1, 1) + Vector2i(MARGIN, MARGIN) * 2)
	_bytes = PackedByteArray()
	_bytes.resize(_rect.size.x * _rect.size.y * 4)
	for i in range(3, _bytes.size(), 4):
		_bytes[i] = 255   # alpha; the rest 0: unexplored
	var w := _rect.size.x
	var o := _rect.position
	for p in d.revealed:   # explored, out of sight (the most squares: no call each)
		_bytes[((p.y - o.y) * w + (p.x - o.x)) * 4] = 255
	for p in seen:         # then the seen squares, as texel() writes them
		if d.revealed.has(p):
			_write(p, texel(d, p, seen, _points, sight))
	full_paints += 1
	last_texels = _rect.size.x * _rect.size.y
	texels_written += last_texels
	_image = Image.create_from_data(_rect.size.x, _rect.size.y, false, Image.FORMAT_RGBA8, _bytes)
	_texture = ImageTexture.create_from_image(_image)
	_set_globals()


## Only the squares whose texel may differ: those that came into or went out of sight (and every
## seen square, whose dusk follows the torches), and squares a door revealed.
func _paint_changed(d: DungeonGenerator, was: Dictionary, sight: int, revealed_grew: bool) -> void:
	var touched := {}
	for p in was:
		touched[p] = true
	for p in seen:
		touched[p] = true
	if revealed_grew:
		for p in _fresh:
			touched[p] = true
	var n := 0
	for t in touched:
		var p: Vector2i = t
		if not _rect.has_point(p):
			continue
		var b := texel(d, p, seen, _points, sight)
		var i := ((p.y - _rect.position.y) * _rect.size.x + (p.x - _rect.position.x)) * 4
		if _bytes[i] != b[0] or _bytes[i + 1] != b[1] or _bytes[i + 2] != b[2]:
			_bytes[i] = b[0]
			_bytes[i + 1] = b[1]
			_bytes[i + 2] = b[2]
			n += 1
	last_texels = n
	texels_written += n
	if n > 0:
		_image.set_data(_rect.size.x, _rect.size.y, false, Image.FORMAT_RGBA8, _bytes)
		_texture.update(_image)


func _write(p: Vector2i, b: PackedByteArray) -> void:
	var i := ((p.y - _rect.position.y) * _rect.size.x + (p.x - _rect.position.x)) * 4
	_bytes[i] = b[0]
	_bytes[i + 1] = b[1]
	_bytes[i + 2] = b[2]
	_bytes[i + 3] = b[3]


# --- the global uniforms, tints and the environment ------------------------------------------

## The fog's global shader uniforms (project.godot [shader_globals]; fog.gdshaderinc).
func _set_globals() -> void:
	if _owner_id != get_instance_id():
		return
	if _texture != null:
		RenderingServer.global_shader_parameter_set("fog_data", _texture)
	RenderingServer.global_shader_parameter_set("fog_origin", _rect.position)
	RenderingServer.global_shader_parameter_set("fog_size", _rect.size)
	RenderingServer.global_shader_parameter_set("fog_remembered", remembered_color)
	RenderingServer.global_shader_parameter_set("fog_unknown", Lighting.UNKNOWN_COLOR)
	RenderingServer.global_shader_parameter_set("fog_dusk", Lighting.DUSK_COLOR)
	RenderingServer.global_shader_parameter_set("fog_on", fog_visible)


## A new map or setting: its level biome's torch colour, remembered tint and accent (BiomeLook,
## the top-down view's own), on the lights, the uniforms and the environment.
func _retint(d: DungeonGenerator) -> void:
	biome = board.level_biome if board != null and board.level_biome != "" else BiomeLook.level_biome(d, _setting)
	torch_color = BiomeLook.torch_color(biome, _setting)
	remembered_color = BiomeLook.remembered_color(biome, _setting)
	accent_color = BiomeLook.palette(biome, _setting)["accent"]
	for l in _torches:
		l.light_color = torch_color
	_set_globals()
	if _env != null and _env.environment != null:
		configure_environment(_env.environment)


## The 2.5D board's environment: unexplored space is the top-down view's unknown colour, and an
## even ambient light shows every explored square's art as the top-down view does (torches add
## their warmth on top; the fog darkens what is out of sight).
func configure_environment(e: Environment) -> void:
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(Lighting.UNKNOWN_COLOR.r, Lighting.UNKNOWN_COLOR.g, Lighting.UNKNOWN_COLOR.b)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = AMBIENT_COLOR
	e.ambient_light_energy = AMBIENT_ENERGY
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR


static func _find_environment(w: Node) -> WorldEnvironment:
	if w == null:
		return null
	for c in w.get_children():
		if c is WorldEnvironment:
			return c
	return null


# --- torches ---------------------------------------------------------------------------------

func _place_torches(points: Array, radii: Array) -> void:
	while _torches.size() < points.size():
		var l := _omni(torch_color, TORCH_RADIUS)
		l.name = "Torch%d" % _torches.size()
		add_child(l)
		_torches.append(l)
	var energy := TORCH_ENERGY / sqrt(float(maxi(1, points.size())))
	for i in _torches.size():
		var l := _torches[i]
		l.visible = i < points.size()
		if not l.visible:
			continue
		var at: Vector2 = points[i]
		l.position = Vector3(at.x, TORCH_HEIGHT, at.y)
		l.omni_range = float(radii[i]) if i < radii.size() else TORCH_RADIUS
		var flicker := 0.0
		if not reduce_motion:
			# view-only wobble from the clock, never from the game's dice (LightOverlay's)
			flicker = 0.07 * sin(_clock * 9.3 + i * 1.7) + 0.05 * sin(_clock * 23.1 + i * 4.1)
		l.light_energy = energy * (1.0 + flicker)


func _omni(color: Color, radius: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.omni_range = radius
	l.omni_attenuation = TORCH_ATTENUATION
	l.shadow_enabled = false
	return l


# --- fixed lights ----------------------------------------------------------------------------

## The light sources of the explored rooms (their kind's light, ROOM_LIGHTS / BIOME_ROOM_LIGHTS,
## in the room's own biome) and the stairs down once known. Rooms only grow within a map, so
## only rooms from `from` on are looked at (0: a new map, all of them).
func _collect_sources(d: DungeonGenerator, from: int = 0) -> void:
	if from == 0:
		_sources.clear()
	_sources = _sources.filter(func(s): return not s.get("stairs", false))
	for rid in range(from, d.rooms.size()):
		var r: Dictionary = d.rooms[rid]
		var kind := str(r.get("kind", ""))
		var rb := BiomeLook.room_biome(d, rid, _setting)
		var spec: Dictionary = BIOME_ROOM_LIGHTS.get(rb, {}).get(kind, ROOM_LIGHTS.get(kind, {}))
		if spec.is_empty():
			continue
		var c: Vector2i = r["center"]
		_sources.append(_source(spec, c, rb))
	if d.stairs != DungeonGenerator.NO_STAIRS and d.revealed.has(d.stairs):
		var st := _source(STAIRS_LIGHT, d.stairs, BiomeLook.level_biome(d, _setting))
		st["stairs"] = true
		_sources.append(st)


func _source(spec: Dictionary, sq: Vector2i, b: String) -> Dictionary:
	var pal := BiomeLook.palette(b, _setting)
	var col: Color = pal["accent"] if spec["color"] == "accent" else pal["torch"]
	return {"sq": sq, "at": Vector3(sq.x, FIXED_HEIGHT, sq.y), "color": col,
		"energy": float(spec["energy"]), "range": float(spec["range"])}


## Lights the fixed sources the party sees, nearest the party first, at most FIXED_MAX, leaving
## dark any that would put a chunk over MAX_LIGHTS_PER_CHUNK with the torches.
func _place_fixed() -> void:
	var lit: Array = []
	if not seen.is_empty():
		var centre := Vector2.ZERO
		for p in _points:
			centre += p
		centre /= maxf(1.0, float(_points.size()))
		var cands: Array = _sources.filter(func(s): return seen.has(s["sq"]))
		cands.sort_custom(func(a, b): return centre.distance_squared_to(Vector2(a["sq"])) < centre.distance_squared_to(Vector2(b["sq"])))
		var counts := {}
		for t in _torches:
			if t.visible:
				_add_counts(counts, t.position, t.omni_range, 1)
		for s in cands:
			if lit.size() >= FIXED_MAX:
				break
			var ok := true
			for ch in chunks_touched(s["at"], s["range"], _chunk):
				if int(counts.get(ch, 0)) >= MAX_LIGHTS_PER_CHUNK:
					ok = false
					break
			if ok:
				_add_counts(counts, s["at"], s["range"], 1)
				lit.append(s)
	while _fixed.size() < lit.size():
		var l := _omni(Color.WHITE, 3.0)
		l.name = "Fixed%d" % _fixed.size()
		add_child(l)
		_fixed.append(l)
	for i in _fixed.size():
		var l := _fixed[i]
		l.visible = i < lit.size()
		if l.visible:
			var s: Dictionary = lit[i]
			l.position = s["at"]
			l.light_color = s["color"]
			l.omni_range = s["range"]
			var flicker := 0.0
			if not reduce_motion:
				flicker = 0.04 * sin(_clock * 5.1 + i * 2.3)
			l.light_energy = float(s["energy"]) * (1.0 + flicker)


func _add_counts(counts: Dictionary, at: Vector3, r: float, n: int) -> void:
	for ch in chunks_touched(at, r, _chunk):
		counts[ch] = int(counts.get(ch, 0)) + n


## The chunks (Vector2i, CHUNK x CHUNK squares each, chunk (0,0) = squares 0..CHUNK-1) whose box
## (squares' edges, floor to CHUNK_HEIGHT) a light's sphere touches, as the renderer culls lights.
static func chunks_touched(at: Vector3, r: float, chunk: int = CHUNK) -> Array:
	var out: Array = []
	var c0 := Vector2i(floori((at.x - r + 0.5) / chunk), floori((at.z - r + 0.5) / chunk))
	var c1 := Vector2i(floori((at.x + r + 0.5) / chunk), floori((at.z + r + 0.5) / chunk))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var lo := Vector3(cx * chunk - 0.5, 0.0, cz * chunk - 0.5)
			var hi := Vector3(cx * chunk + chunk - 0.5, CHUNK_HEIGHT, cz * chunk + chunk - 0.5)
			var q := Vector3(clampf(at.x, lo.x, hi.x), clampf(at.y, lo.y, hi.y), clampf(at.z, lo.z, hi.z))
			if q.distance_squared_to(at) <= r * r:
				out.append(Vector2i(cx, cz))
	return out


## Every light lit now (the torches and the fixed lights): [{at, range}].
func lit_lights() -> Array:
	var out: Array = []
	for l in _torches + _fixed:
		if l.visible:
			out.append({"at": l.position, "range": l.omni_range, "shadow": l.shadow_enabled})
	return out


## {chunk: lights touching it} for the lights lit now (tests, the bench).
func lights_per_chunk() -> Dictionary:
	var counts := {}
	for l in lit_lights():
		_add_counts(counts, l["at"], l["range"], 1)
	return counts
