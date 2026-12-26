class_name LightOverlay
extends Node2D
## Draws Lighting's shading over the map: one pixel per tile for the part of the world the
## camera shows, scaled up with linear filtering (soft edges, smooth falloff), plus a warm
## PointLight2D on every hero that flickers a little like a torch. View only.
##
## Work happens only when something changed: the heroes' tiles (sight is recomputed),
## the camera's tile window or the map (repainted). Nothing is done on a quiet frame but
## the torch flicker. scripts/bench.sh times a full update (`light_update_ms`).

const TILE := 32
const TORCH_ENERGY := 0.6
const TORCH_RADIUS_TILES := 4.5
const TORCH_COLOR := Color(1.0, 0.72, 0.42)
## Microseconds spent in update() since the game started, every overlay together.
## View-only bookkeeping for PerfCounters' "lighting_ms".
static var spent_usec := 0

var reduce_motion := false
## 0.12.0 T3: the biome's torchlight and the cold overlay over remembered tiles (BiomeLook,
## set by MapView when a new map is drawn). View only.
var torch_color := TORCH_COLOR:
	set(v):
		torch_color = v
		for l in _torches:
			l.color = v
var remembered_color := Lighting.REMEMBERED_COLOR
## Tiles the party sees now (Lighting.visible_from); the map view reads it to hide
## creatures that are awake and out of sight.
var seen: Dictionary = {}

var _sprite := Sprite2D.new()
var _image: Image
var _texture: ImageTexture
var _torches: Array[PointLight2D] = []
var _torch_texture: GradientTexture2D
var _eyes_key := []        # hero tiles visible was computed from
var _area := Rect2i()
var _dungeon: DungeonGenerator
var _dirty := true
var _clock := 0.0
## How many times the overlay was repainted (tests check quiet frames do no work).
var repaints := 0


func _ready() -> void:
	_sprite.centered = false
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_sprite.scale = Vector2(TILE, TILE)
	_sprite.light_mask = 0    # the shading itself is not lit by the torches
	add_child(_sprite)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.45))
	_torch_texture = GradientTexture2D.new()
	_torch_texture.gradient = g
	_torch_texture.fill = GradientTexture2D.FILL_RADIAL
	_torch_texture.fill_from = Vector2(0.5, 0.5)
	_torch_texture.fill_to = Vector2(1.0, 0.5)
	_torch_texture.width = 128
	_torch_texture.height = 128


## The map or the heroes changed in the rules: recompute on the next update.
func mark_dirty() -> void:
	_dirty = true


## `d`: the map. `lights`: {hero id: Vector2 tile position (fractional while moving)} for
## every hero who can see. `area`: the camera's window in tiles. Cheap when nothing changed.
## `glow`: {hero id: torch radius in tiles} for a hero whose light is larger than a torch's
## (the Light cantrip: 40 ft; Spellcasting.light_feet()); others carry a torch.
func update(d: DungeonGenerator, lights: Dictionary, area: Rect2i, sight: int, delta: float, glow: Dictionary = {}) -> void:
	var t0 := Time.get_ticks_usec()
	_update(d, lights, area, sight, delta, glow)
	spent_usec += Time.get_ticks_usec() - t0


func _update(d: DungeonGenerator, lights: Dictionary, area: Rect2i, sight: int, delta: float, glow: Dictionary) -> void:
	_clock += delta
	var eyes: Array = []
	var points: Array = []
	var radii: Array = []
	for id in lights:
		var at: Vector2 = lights[id]
		points.append(at)
		radii.append(float(glow.get(id, TORCH_RADIUS_TILES)))
		eyes.append(Vector2i(at.round()))
	_place_torches(points, radii)
	if d != _dungeon:
		_dungeon = d
		_dirty = true
	var sight_changed := _dirty or eyes != _eyes_key
	if sight_changed:
		seen = Lighting.visible_from(d, eyes, sight)
		_eyes_key = eyes
	if sight_changed or area != _area:
		_area = area
		_repaint(d, points, sight)
	_dirty = false


func _repaint(d: DungeonGenerator, points: Array, sight: int) -> void:
	if _area.size.x <= 0 or _area.size.y <= 0:
		return
	repaints += 1
	var bytes := Lighting.paint(d, _area, seen, points, sight, remembered_color)
	if _image == null or _image.get_size() != _area.size:
		_image = Image.create_from_data(_area.size.x, _area.size.y, false, Image.FORMAT_RGBA8, bytes)
		_texture = ImageTexture.create_from_image(_image)
		_sprite.texture = _texture
	else:
		_image.set_data(_area.size.x, _area.size.y, false, Image.FORMAT_RGBA8, bytes)
		_texture.update(_image)
	_sprite.position = Vector2(_area.position * TILE)


func _place_torches(points: Array, radii: Array = []) -> void:
	while _torches.size() < points.size():
		var l := PointLight2D.new()
		l.texture = _torch_texture
		l.color = torch_color
		l.texture_scale = TORCH_RADIUS_TILES * TILE * 2.0 / _torch_texture.width
		l.range_item_cull_mask = 1
		add_child(l)
		_torches.append(l)
	for i in _torches.size():
		var l := _torches[i]
		l.visible = i < points.size()
		if not l.visible:
			continue
		l.position = Vector2(points[i]) * TILE + Vector2(TILE, TILE) / 2
		var r := float(radii[i]) if i < radii.size() else TORCH_RADIUS_TILES
		l.texture_scale = r * TILE * 2.0 / _torch_texture.width
		var flicker := 0.0
		if not reduce_motion:
			# view-only wobble from the clock, never from the game's dice
			flicker = 0.07 * sin(_clock * 9.3 + i * 1.7) + 0.05 * sin(_clock * 23.1 + i * 4.1)
		# 0.12.0 T3: a party's torches share their light (energy over the square root of how many),
		# so four heroes together don't wash the floor out under their tokens (the contrast ladder)
		l.energy = TORCH_ENERGY / sqrt(float(maxi(1, points.size()))) * (1.0 + flicker)
