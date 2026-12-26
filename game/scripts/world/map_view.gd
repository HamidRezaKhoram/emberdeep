extends BoardView
## Top-down view of the dungeon: one of the boards behind BoardView (0.13.0 T0:
## scripts/view/board_view.gd holds what both views share, and callers only use that
## interface). Art comes from res://art/ by file name (docs/ASSETS.md); anything without a file is drawn as the plain colored shape, so art can be added one
## file at a time. Layers, bottom to top:
## - tiles: a TileMapLayer. Only the tiles a door opening changed (and their neighbours,
##   for wall autotiling) are repainted, so the cost doesn't grow with the map.
## - tokens: heroes, monsters and items, redrawn every frame only while the Presenter is
##   animating, and only those inside the camera's view.
## - light: LightOverlay shades what the party sees now (lit, warm near a hero), what it
##   remembers (dim, cold) and what it hasn't explored (dark); torches glow on the heroes.
##   Creatures that are awake and out of sight are not drawn (sleeping ones stay where
##   they were seen, dimmed).
## - effects: floating numbers and rings, above the shading so they always read.
## Positions come from the Presenter (animated), not straight from GameState. Board points
## (BoardView) map to world pixels as (point + 0.5) * TILE.

const COLORS := {   # fallbacks when there's no file
	DungeonGenerator.Tile.FLOOR: Color("3a3442"),
	DungeonGenerator.Tile.WALL: Color("6b6276"),
	DungeonGenerator.Tile.DOOR_UNEXPLORED: Color("c9a25a"),
	DungeonGenerator.Tile.DOOR_OPEN: Color("7a5c33"),
	DungeonGenerator.Tile.RUBBLE: Color("4b4450"),
	DungeonGenerator.Tile.DOOR_LOCKED: Color("c9a25a"),
	DungeonGenerator.Tile.DOOR_TRAPPED: Color("c9a25a"),
	DungeonGenerator.Tile.DOOR_SECRET: Color("6b6276"),
	DungeonGenerator.Tile.STAIRS_DOWN: Color("3a3442"),
}
## The mark drawn on a fallback tile so door kinds read without art: a keyhole, a red
## cross (a found trap), a door's outline in the wall (a found secret door), steps.
const MARKS := {
	DungeonGenerator.Tile.DOOR_LOCKED: "keyhole",
	DungeonGenerator.Tile.DOOR_TRAPPED: "cross",
	DungeonGenerator.Tile.DOOR_SECRET: "outline",
	DungeonGenerator.Tile.STAIRS_DOWN: "steps",
}
## Tiles a wall joins up with when choosing its autotile piece.
const JOINS_WALLS := [DungeonGenerator.Tile.WALL, DungeonGenerator.Tile.DOOR_UNEXPLORED,
	DungeonGenerator.Tile.DOOR_OPEN, DungeonGenerator.Tile.RUBBLE, DungeonGenerator.Tile.DOOR_LOCKED,
	DungeonGenerator.Tile.DOOR_TRAPPED, DungeonGenerator.Tile.DOOR_SECRET]
## Autotile mask bits: a wall's neighbour in this direction is wall-like.
const MASK_DIRS := [[Vector2i.UP, 1], [Vector2i.RIGHT, 2], [Vector2i.DOWN, 4], [Vector2i.LEFT, 8]]
## Hero colours come from Palette.hero() (Okabe-Ito, colour-blind safe), with a number badge.
const CAMERA_SHARPNESS := 12.0   # higher = camera catches up faster; frame-rate independent
const FLASH_MONSTER := Color(2.5, 2.5, 2.5)   # modulate above 1 brightens a sprite
const FLASH_HERO := Color(2.2, 0.6, 0.5)

var camera: Camera2D
## Higher = the camera catches up faster when it moves to another creature's turn.
const TURN_SHARPNESS := 5.0
## The part of the map area (each side) a followed creature may stand in without the view moving.
const DEADZONE := 0.22

var tile_layer := TileMapLayer.new()
## 0.12.0 T3: the biome's floor dressing (BiomeLook), a layer above the tiles and under the
## tokens, so a root or a puddle never covers a hero, a creature or an item. View only.
var dressing_layer := TileMapLayer.new()
var light := LightOverlay.new()
var _tokens := _TokenLayer.new()
var _effects := _EffectsLayer.new()
var intents := IntentIcons.new()   # 0.9.0 T3: what each foe in sight will do on its turn
var _sources: Dictionary = {}    # Texture2D instance id -> TileSet source id
var _fallbacks: Dictionary = {}  # Tile -> generated flat-color texture
var _drawn_dungeon: DungeonGenerator
var _clock := 0.0
var _top_shown := 0.0
## 0.12.0 T3: the dressing's sources (the level's biome is BoardView.level_biome).
var _dressing_sources: Dictionary = {}   # "id|biome|variant" -> TileSet source id


func _ready() -> void:
	_reset_tileset()
	_tokens.view = self
	_effects.view = self
	_effects.light_mask = 0   # numbers and rings are not lit by the torches
	# Tokens keep their own colors: the warm torch light turned a green hero yellow, and in
	# hot-seat the player's color is how you tell your hero apart. The shading still dims them.
	_tokens.light_mask = 0
	intents.view = self
	intents.light_mask = 0
	add_child(tile_layer)
	add_child(dressing_layer)
	add_child(_tokens)
	add_child(light)
	add_child(intents)
	add_child(_effects)
	camera = Camera2D.new()
	camera.offset = _base_offset()
	add_child(camera)
	camera.make_current()
	if not GameState.game_event.is_connected(presenter.push):   # adopt(): already listening
		GameState.game_event.connect(presenter.push)


## Call when GameState changed: redraws what depends on it.
func refresh() -> void:
	presenter.mark_stale()
	light.mark_dirty()
	_update_tiles()
	_tokens.queue_redraw()
	_effects.queue_redraw()
	intents.refresh()


## Forgets every loaded file and redraws (debug F8: see new or edited art at once).
func reload_art() -> void:
	art.clear()
	intents.reload_art()
	BiomeLook.clear()
	_reset_tileset()
	_drawn_dungeon = null
	refresh()


func redraw() -> void:
	queue_redraw()
	_tokens.queue_redraw()
	_effects.queue_redraw()
	intents.queue_redraw()


func redraw_tokens() -> void:
	_tokens.queue_redraw()


func refresh_intents(force: bool = false) -> void:
	intents.refresh(force)


func seen_tiles() -> Dictionary:
	return light.seen


func attach_overlay(node: CanvasItem) -> void:
	add_child(node)


func _fog_visible_changed(on: bool) -> void:
	light.visible = on


func _overlays_changed() -> void:
	if _effects:
		_effects.queue_redraw()


func _tokens_changed() -> void:
	if _tokens:
		_tokens.queue_redraw()


func _hud_width_changed() -> void:
	if camera:
		camera.offset = _base_offset()


func _reduce_motion_changed(on: bool) -> void:
	light.reduce_motion = on


func _process(delta: float) -> void:
	_clock += delta
	var was_animating := presenter.animating()
	presenter.advance(delta, _truth)
	if was_animating or presenter.animating():
		_tokens.queue_redraw()
		_effects.queue_redraw()
		intents.queue_redraw()
	update_light(delta)
	if not _zoomed_by_hand:
		zoom_level = fit_zoom()
	_tick_peek(delta)
	var follow := camera_subject()
	var follow_pos = _subject_pos(follow)
	if follow_pos != null:
		var target: Vector2 = follow_pos * TILE + Vector2(TILE, TILE) / 2
		if camera.position.distance_to(target) > get_viewport_rect().size.length() / camera.zoom.x:
			camera.position = target   # a new delve or level, a load: cut, don't fly across the map
		elif follow == focus_id:
			camera.position = camera.position.lerp(target, 1.0 - exp(-CAMERA_SHARPNESS * delta))
		else:
			# another creature's turn: move only as far as keeps it inside the middle of the
			# map area, easing there (a cut with reduce motion, which never pans)
			var goal := keep_in_view(camera.position, target)
			camera.position = goal if reduce_motion else camera.position.lerp(goal, 1.0 - exp(-TURN_SHARPNESS * delta))
	if not is_equal_approx(camera.zoom.x, zoom_level):
		var z := zoom_level if reduce_motion else lerpf(camera.zoom.x, zoom_level, 1.0 - exp(-CAMERA_SHARPNESS * delta))
		if absf(z - zoom_level) < 0.002:
			z = zoom_level
		camera.zoom = Vector2(z, z)
	# the turn bar and banner over the top of the map: the hero sits in the middle of what
	# is left (eased, so the view doesn't jump when a fight starts)
	_top_shown = top_reserve if reduce_motion else lerpf(_top_shown, top_reserve, 1.0 - exp(-TURN_SHARPNESS * delta))
	var base := _base_offset()
	if presenter.shake > 0.0:
		# view-only wobble from the clock, never from the game's dice
		camera.offset = base + Vector2(sin(_clock * 93.0), cos(_clock * 71.0)) * presenter.shake * 24.0
	else:
		camera.offset = base


## The camera's offset that centres the hero in the part of the screen left of the HUD.
## Camera2D offsets are in world units, so the HUD's half width shrinks as the view zooms in.
func _base_offset() -> Vector2:
	var z := camera.zoom.x if camera else 1.0
	return Vector2(hud_width / 2.0 / z, -_top_shown / 2.0 / z)


## The camera position nearest `from` that has `target` (world pixels) inside the middle
## of the map area (DEADZONE of it left free on each side). Pure arithmetic, for tests.
func keep_in_view(from: Vector2, target: Vector2) -> Vector2:
	var view := (get_viewport_rect().size - Vector2(hud_width, 0)) / camera.zoom
	var half := view * (0.5 - DEADZONE)
	var d := target - from
	return from + Vector2(d.x - clampf(d.x, -half.x, half.x), d.y - clampf(d.y, -half.y, half.y))


## The map square under a point on the screen (a mouse position).
func screen_to_tile(screen: Vector2) -> Vector2i:
	var world: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * screen
	return Vector2i((world / TILE).floor())


## The screen point at the centre of map square p (tests and the smoke bot click there).
func tile_to_screen(p: Vector2i) -> Vector2:
	return get_viewport().get_canvas_transform() * (Vector2(p) * TILE + Vector2(TILE, TILE) / 2)


func point_to_screen(at: Vector2, height: float = 0.0) -> Vector2:
	return get_viewport().get_canvas_transform() * point_to_local(at, height)


## World pixels: the centre of square (x, y) is ((x + 0.5) * TILE, (y + 0.5) * TILE); a height
## goes straight up the screen.
func point_to_local(at: Vector2, height: float = 0.0) -> Vector2:
	return (at + Vector2(0.5, 0.5)) * TILE - Vector2(0, height * TILE)


func local_to_point(local: Vector2) -> Vector2:
	return local / TILE - Vector2(0.5, 0.5)


## The token's parts as _TokenLayer draws them: the square's bottom edge (feet), centre,
## top edge (head: floaters and intent icons rise from there) and lower-right (the badge).
func token_anchor(id: String, part: String = "center"):
	var at = _subject_pos(id)
	if at == null:
		return null
	var p := Vector2(at)
	match part:
		"feet":
			return point_to_screen(p + Vector2(0, 0.5))
		"head":
			return point_to_screen(p - Vector2(0, 0.5))
		"badge":
			return point_to_screen(p + Vector2(0.31, 0.31))
	return point_to_screen(p)


## Where the camera looks, in board points.
func camera_focus() -> Vector2:
	return local_to_point(camera.position) if camera else Vector2.ZERO


## Shades the map for what the heroes see now (cheap unless a hero changed tile, the map
## changed or the camera crossed a tile).
func update_light(delta: float = 0.0) -> void:
	if GameState.dungeon == null:
		return
	var lights := {}
	var glow := {}
	for id in GameState.player_order:
		var h: Dictionary = GameState.players[id]
		if h.get("dead", false):
			continue
		var at = presenter.position_of(id, h["pos"])
		if at != null:
			lights[id] = at
			var ft := maxi(Spellcasting.light_feet(h), ItemEffects.light_feet(h))   # the Light cantrip; 0.11.0 T2: a Driftglobe, Goggles of Night
			if ft > 0:   # the Light cantrip: its radius, not a torch's
				glow[id] = float(ft) / float(GameData.heroes.feet_per_square)
	var was: Dictionary = light.seen
	light.update(GameState.dungeon, lights, visible_tiles(), GameData.balance.sight_tiles, delta, glow)
	if not is_same(was, light.seen):
		_tokens.queue_redraw()   # a creature may have come into sight (or gone) with no state change
		seen_changed.emit()


## The part of the world the camera shows, in tiles, with a margin.
func visible_tiles() -> Rect2i:
	var size := get_viewport_rect().size / camera.zoom
	var top_left := camera.get_screen_center_position() - size / 2
	var r := Rect2i(Vector2i((top_left / TILE).floor()) - Vector2i(2, 2), Vector2i((size / TILE).ceil()) + Vector2i(4, 4))
	return r


# --- tiles ------------------------------------------------------------------

func _update_tiles() -> void:
	var d: DungeonGenerator = GameState.dungeon
	if d == null:
		tile_layer.clear()
		dressing_layer.clear()
		_drawn_dungeon = null
		return
	var changed: Array[Vector2i] = []
	var everything := d.take_changes(changed)
	if everything or d != _drawn_dungeon:
		_drawn_dungeon = d
		_apply_biome(d)
		tile_layer.clear()
		dressing_layer.clear()
		for p in d.revealed:
			_paint(d, p)
		return
	# a changed tile can change its neighbours' wall pieces too
	var todo := {}
	for p in changed:
		todo[p] = true
		for dir in DungeonGenerator.DIRS:
			todo[p + dir] = true
	for p in todo:
		_paint(d, p)


func _paint(d: DungeonGenerator, p: Vector2i) -> void:
	var t := d.get_tile(p)
	if not d.revealed.has(p) or not TILE_NAMES.has(t):
		tile_layer.erase_cell(p)
		dressing_layer.erase_cell(p)
		return
	var cell := cell_for(d, p)
	tile_layer.set_cell(p, cell[0], cell[1])
	var dress := dressing_cell(d, p)
	if dress < 0:
		dressing_layer.erase_cell(p)
	else:
		dressing_layer.set_cell(p, dress, Vector2i.ZERO)


## [source id, atlas coords] for the tile at p: the region's art, else the default art,
## else the flat-color fallback. Walls use the 4x4 autotile sheet when there is one.
func cell_for(d: DungeonGenerator, p: Vector2i) -> Array:
	var t := d.get_tile(p)
	var name: String = TILE_NAMES[t]
	var region := _region_at(d, p, level_biome)
	if t == DungeonGenerator.Tile.WALL:
		var sheets := art.first_textures(_tile_stems(region, "wall_autotile"))
		if not sheets.is_empty():
			var sheet: Texture2D = sheets[AssetLibrary.pick_variant(sheets.size(), p, d.world_seed)]
			var src := _source_for(sheet)
			if src >= 0 and sheet.get_width() >= TILE * 4 and sheet.get_height() >= TILE * 4:
				var m := wall_mask(d, p)
				return [src, Vector2i(m % 4, m / 4)]
	var variants := art.first_textures(_tile_stems(region, name))
	if not variants.is_empty():
		var src := _source_for(variants[AssetLibrary.pick_variant(variants.size(), p, d.world_seed)])
		if src >= 0:
			return [src, Vector2i.ZERO]
	return [_source_for(_fallback(t)), Vector2i.ZERO]


## Which neighbours of the wall at p are wall-like: up 1, right 2, down 4, left 8.
## The autotile sheet's piece for mask m is at column m % 4, row m / 4.
static func wall_mask(d: DungeonGenerator, p: Vector2i) -> int:
	var m := 0
	for pair in MASK_DIRS:
		if d.get_tile(p + pair[0]) in JOINS_WALLS:
			m |= int(pair[1])
	return m


static func _tile_stems(region: String, name: String) -> Array:
	if region == "":
		return ["tiles/" + name]
	return ["regions/%s/tiles/%s" % [region, name], "tiles/" + name]


## 0.12.0 T3: a new map (a new delve, the stairs, a load): its biome's torchlight and remembered
## tint. View only.
func _apply_biome(d: DungeonGenerator) -> void:
	level_biome = BiomeLook.level_biome(d, GameState.setting_id)
	light.torch_color = BiomeLook.torch_color(level_biome, GameState.setting_id)
	light.remembered_color = BiomeLook.remembered_color(level_biome, GameState.setting_id)
	light.mark_dirty()


## The dressing layer's source for square p (BiomeLook.dressing_at: a sprite tinted with the
## biome's accent), or -1 for none (no dressing there, or no picture for it).
func dressing_cell(d: DungeonGenerator, p: Vector2i) -> int:
	var biome := _region_at(d, p, level_biome)
	var id := BiomeLook.dressing_at(d, p, biome, GameState.setting_id)
	if id == "":
		return -1
	var variants := art.textures(BiomeLook.DRESSING_DIR + id)
	if variants.is_empty():
		return -1
	var v := AssetLibrary.pick_variant(variants.size(), p, d.world_seed + 101)
	var key := "%s|%s|%d" % [id, biome, v]
	if _dressing_sources.has(key):
		return _dressing_sources[key]
	var tex: Texture2D = variants[v]
	var img := tex.get_image()
	if img == null or img.get_width() < TILE or img.get_height() < TILE:
		_dressing_sources[key] = -1
		return -1
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(BiomeLook.tinted(img.get_region(Rect2i(0, 0, TILE, TILE)), BiomeLook.dressing_tint(biome, GameState.setting_id)))
	src.texture_region_size = Vector2i(TILE, TILE)
	src.create_tile(Vector2i.ZERO)
	var id_src := dressing_layer.tile_set.add_source(src)
	_dressing_sources[key] = id_src
	return id_src


func _reset_tileset() -> void:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	tile_layer.tile_set = ts
	_sources.clear()
	var dts := TileSet.new()
	dts.tile_size = Vector2i(TILE, TILE)
	dressing_layer.tile_set = dts
	_dressing_sources.clear()


## The TileSet source for a texture, added the first time it's used. Every whole
## TILE x TILE cell of the texture becomes a tile. -1 if the image is too small.
func _source_for(tex: Texture2D) -> int:
	var key := tex.get_instance_id()
	if _sources.has(key):
		return _sources[key]
	if tex.get_width() < TILE or tex.get_height() < TILE:
		push_warning("art: %s is %dx%d, smaller than one %dpx tile" % [tex.get_meta("source_path", tex.resource_path), tex.get_width(), tex.get_height(), TILE])
		_sources[key] = -1
		return -1
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(TILE, TILE)
	for x in tex.get_width() / TILE:
		for y in tex.get_height() / TILE:
			src.create_tile(Vector2i(x, y))
	var id := tile_layer.tile_set.add_source(src)
	_sources[key] = id
	return id


func _fallback(t: int) -> Texture2D:
	if not _fallbacks.has(t):
		var img := Image.create_empty(TILE, TILE, false, Image.FORMAT_RGBA8)
		img.fill(COLORS[t])
		_draw_mark(img, str(MARKS.get(t, "")))
		_fallbacks[t] = ImageTexture.create_from_image(img)
	return _fallbacks[t]


## Draws a fallback tile's mark (MARKS) into a TILE x TILE image.
static func _draw_mark(img: Image, mark: String) -> void:
	var dark := Color("2a2230")
	match mark:
		"keyhole":
			img.fill_rect(Rect2i(13, 9, 6, 6), dark)
			img.fill_rect(Rect2i(15, 14, 2, 9), dark)
		"cross":
			var red := Color("d8443a")
			for i in range(6, 26):
				img.fill_rect(Rect2i(i - 1, i - 1, 3, 3), red)
				img.fill_rect(Rect2i(31 - i - 1, i - 1, 3, 3), red)
		"outline":
			var door := Color("c9a25a")
			for i in range(6, 26, 3):
				img.fill_rect(Rect2i(i, 5, 2, 2), door)
				img.fill_rect(Rect2i(6, i, 2, 2), door)
				img.fill_rect(Rect2i(24, i, 2, 2), door)
		"steps":
			for k in 4:
				var shade := Color("6b6276").darkened(0.2 * k)
				img.fill_rect(Rect2i(4 + k * 3, 4 + k * 6, 24 - k * 6, 4), shade)


# --- tokens (pictures: BoardView.monster_texture, hero_token, floor_item_texture) ----------

class _TokenLayer:
	extends Node2D
	var view

	func _draw() -> void:
		if GameState.dungeon == null:
			return
		var pr: Presenter = view.presenter
		var area: Rect2i = view.visible_tiles()
		var font := ThemeDB.fallback_font
		var half := Vector2(TILE, TILE) / 2
		for it in GameState.items:
			if area.has_point(it["pos"]):
				var tex: Texture2D = view.floor_item_texture(it)
				if tex:   # 0.12.0 T3: a dark icon over this biome's floor gets a candle-light rim
					BiomeLook.draw_rimmed(self, tex, Rect2(Vector2(it["pos"]) * TILE, Vector2(TILE, TILE)), Color.WHITE, view.floor_color_at(it["pos"]), UiTheme.CANDLE)
				else:
					draw_circle(Vector2(it["pos"] * TILE) + half, 5, Color("ffd36b"))
		ShopScreen.draw_peddlers(self, area, TILE)   # 0.11.0 T3: the peddler at the stair landings (view only)
		var active := GameState.current_actor()
		for id in GameState.monsters:
			var m: Dictionary = GameState.monsters[id]
			if not area.has_point(m["pos"]):
				continue
			var at = pr.position_of(id, m["pos"])
			if at != null and view.shows_creature(Vector2i(Vector2(at).round()), m.get("awake", true)):
				_draw_monster(at, id, str(m["key"]), str(m["name"]), m.get("awake", true), pr.flashes.has(id), id == active, 1.0, font)
		for id in pr.ghosts:
			var g: Dictionary = pr.ghosts[id]
			var gat: Vector2 = pr.visual.get(id, Vector2(g["pos"]))
			if view.shows_creature(Vector2i(gat.round()), true):
				_draw_monster(gat, id, str(g.get("key", "")), str(g["name"]), true, false, false, float(g["alpha"]), font)
		for id in GameState.player_order:
			var h: Dictionary = GameState.players[id]
			var at = pr.position_of(id, h["pos"])
			if at == null:
				continue
			_draw_hero(at, id, h, pr.flashes.has(id), pr.flash_colors.get(id, Color()), id == active, font)

	func _draw_sprite(tex: Texture2D, at: Vector2, modulate_color: Color) -> void:
		draw_texture_rect(tex, Rect2(at * TILE, Vector2(TILE, TILE)), false, modulate_color)

	func _draw_hero(at: Vector2, id: String, h: Dictionary, flash: bool, flash_color: Color, active: bool, font: Font) -> void:
		var c: Color = Palette.hero(int(h["color"]))
		var dead: bool = h.get("dead", false)
		var down := int(h["hp"]) <= 0
		var center: Vector2 = at * TILE + Vector2(TILE, TILE) / 2
		var doll: Texture2D = view.hero_token(h)
		var sprite: Array = [null, false] if doll != null else view.hero_texture(str(h.get("class", "")))
		if doll != null:
			# the player's ring at the feet: whatever cloak the hero wears, the colour says whose it is
			var ring := c if not dead else Color("2a2a2a")
			draw_set_transform(center + Vector2(0, TILE * 0.36), 0.0, Vector2(1.0, 0.38))
			draw_circle(Vector2.ZERO, TILE * 0.42, Color(ring, 0.55))
			# 0.12.0 T3: the ring's edge keeps 3:1 over this biome's floor (a dark blue lightened)
			draw_arc(Vector2.ZERO, TILE * 0.42, 0, TAU, 24, ring if dead else BiomeLook.readable(ring, view.floor_color_at(Vector2i(at.round()))), 2.5)
			draw_set_transform(Vector2.ZERO)
			var mod := Color.WHITE
			if dead:
				mod = Color(0.25, 0.25, 0.25)
			elif down:
				mod = Color(0.45, 0.45, 0.45)
			if flash:
				mod = FLASH_HERO if flash_color.a == 0.0 else flash_color * 1.6
			draw_texture_rect(doll, HeroLooks.canvas_rect(Rect2(at * TILE, Vector2(TILE, TILE))), false, mod)
		elif sprite[0] != null:
			var mod: Color = c if sprite[1] else Color.WHITE
			if dead:
				mod = Color(0.25, 0.25, 0.25)
			elif down:
				mod = mod.darkened(0.6)
			if flash:
				mod = FLASH_HERO if flash_color.a == 0.0 else flash_color * 1.6
			_draw_sprite(sprite[0], at, mod)
		else:
			if dead:
				c = Color("2a2a2a")
			elif down:
				c = c.darkened(0.6)
			if flash:
				c = Color("ff5040") if flash_color.a == 0.0 else flash_color
			elif not dead and not down:
				c = BiomeLook.readable(c, view.floor_color_at(Vector2i(at.round())))
			draw_circle(center, TILE * 0.4, c)
			draw_string(font, at * TILE + Vector2(0, TILE - 9), str(h["name"]).left(1), HORIZONTAL_ALIGNMENT_CENTER, TILE, 16, Color.BLACK)
		# friends wear round rings, foes square ones (a cue besides colour: Palette.SECOND_CUE)
		if active:
			draw_arc(center, TILE * 0.55, 0, TAU, 24, Palette.ACTIVE, 2.5)
		elif id == view.focus_id:
			draw_arc(center, TILE * 0.55, 0, TAU, 24, Color.WHITE, 1.0)
		if id == view.highlight_id:
			draw_arc(center, TILE * 0.68, 0, TAU, 28, Color(UiTheme.CANDLE, 0.9), 2.0, true)
		if not dead:
			_draw_badge(at, int(h["color"]), font)
		_draw_statuses(at, h)

	## The hero's number (1-6) in its colour, at the token's lower right.
	func _draw_badge(at: Vector2, index: int, font: Font) -> void:
		var c := Palette.hero(index)
		var r := Rect2(at * TILE + Vector2(TILE - 12, TILE - 12), Vector2(12, 12))
		draw_rect(r.grow(1), Color(0.05, 0.03, 0.04, 0.85))
		draw_rect(r, c)
		draw_string(font, r.position + Vector2(0, 10), Palette.hero_badge(index), HORIZONTAL_ALIGNMENT_CENTER, 12, 11, Palette.ink_on(c))

	func _draw_monster(at: Vector2, id: String, key: String, name: String, awake: bool, flash: bool, active: bool, alpha: float, font: Font) -> void:
		var r := Rect2(at * TILE + Vector2(4, 4), Vector2(TILE - 8, TILE - 8))
		var tex: Texture2D = view.monster_texture(key, id) if key != "" else null
		if tex:
			var mod := Color.WHITE if awake else Color(0.55, 0.55, 0.6)   # sleeping: dimmer
			if flash:
				mod = FLASH_MONSTER
			mod.a = alpha
			# 0.12.0 T3: a creature too dark for this biome's floor (a shadow, a bat) gets a thin
			# rim in the foes' colour, so it keeps 3:1 there (the contrast ladder)
			var rim := Palette.FOE if awake else Palette.FOE.darkened(0.3)
			rim.a = alpha
			BiomeLook.draw_rimmed(self, tex, Rect2(at * TILE, Vector2(TILE, TILE)), mod, view.floor_color_at(Vector2i(at.round())), rim)
		else:
			var c := BiomeLook.readable(Palette.FOE, view.floor_color_at(Vector2i(at.round()))) if awake else Palette.FOE.darkened(0.5)
			if flash:
				c = Color.WHITE
			c.a = alpha
			draw_rect(r, c)
			draw_string(font, at * TILE + Vector2(0, TILE - 9), name.left(1), HORIZONTAL_ALIGNMENT_CENTER, TILE, 16, Color(1, 1, 1, alpha))
		if alpha >= 1.0 and GameState.monsters.has(id):
			var m: Dictionary = GameState.monsters[id]
			if awake and Rules.is_bloodied(int(m["hp"]), int(m["max_hp"])):
				# Bloodied (SRD 5.2.1): an open ring under the crack, the turn bar's mark; the
				# crack and the gap are its second cue (Palette.SECOND_CUE), so it reads without colour
				var c := at * TILE + Vector2(TILE, TILE) / 2
				draw_arc(c, TILE * 0.5, 0.3, TAU - 0.3, 24, Color(Palette.BLOODIED, 0.85), 1.5, true)
				TurnBar.draw_crack(self, c + Vector2(TILE * 0.16, -TILE * 0.1), TILE * 0.3)   # small, off the face
		if active:
			draw_rect(Rect2(at * TILE, Vector2(TILE, TILE)).grow(-1), Palette.ACTIVE, false, 2.5)
		if id == view.highlight_id:
			draw_rect(Rect2(at * TILE, Vector2(TILE, TILE)).grow(3), Color(UiTheme.CANDLE, 0.9), false, 2.0)
		if alpha >= 1.0 and GameState.monsters.has(id):
			_draw_statuses(at, GameState.monsters[id])
			var letter := TurnBar.letter_of(id)   # 0.9.0 T2: "Goblin A", as on its turn-bar chip
			if letter != "":
				TurnBar.draw_letter(self, at * TILE + Vector2(0, TILE - 11), letter, 11.0)

	## Status icons (StatusIcons: conditions, Concentration) along the top of a token, small
	## enough to leave its face clear; the tooltip names them.
	func _draw_statuses(at: Vector2, c: Dictionary) -> void:
		if not c.has("conditions") and c.get("concentration", null) == null:
			return
		var items := StatusIcons.of(c)
		if not items.is_empty():
			StatusIcons.draw_row(self, items, at * TILE + Vector2(-2, -4), 10.0, 3)


## Floating numbers and rings, drawn above the light overlay so they always read.
class _EffectsLayer:
	extends Node2D
	var view

	func _draw() -> void:
		var pr: Presenter = view.presenter
		var half := Vector2(TILE, TILE) / 2
		if not view.path_preview.is_empty() and view.targeting.is_empty() and view.casting.is_empty():
			MouseController.draw_preview(self, view.path_preview, TILE)
		if not view.casting.is_empty():
			var drawn = view.presenter.position_of(str(view.casting.get("actor", "")), view.casting["origin"])
			AreaPreview.draw(self, view.casting, TILE, view.light.seen, Vector2(drawn) if drawn != null else Vector2(-9999, -9999))
		if not view.targeting.is_empty():
			_draw_targeting(view.targeting, half)
		for p in pr.projectiles:
			_draw_projectile(p, half)
		for r in pr.rings:
			var k := 1.0 - float(r["t"]) / float(r["dur"])
			var radius := lerpf(float(r["from"]), float(r["to"]), 1.0 - (1.0 - k) * (1.0 - k)) * TILE
			var col: Color = r["color"]
			col.a = 1.0 - k
			draw_arc(Vector2(r["pos"]) * TILE + half, radius, 0, TAU, 32, col, float(r["width"]), true)
		for f in pr.floaters:
			var rise := Presenter.floater_rise(f)
			var col: Color = f["color"]
			col.a = clampf(float(f["t"]) / 0.3, 0.0, 1.0)
			var size := int(f.get("size", 15))
			# 0.12.0: as wide as the text needs (a chapter heading is long), centred on its square
			var text := str(f["text"])
			var width := maxf(TILE * 5, UiTheme.font("damage").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 8.0)
			var pos := Vector2(f["pos"]) * TILE + Vector2(TILE * 0.5 - width * 0.5, -4 - rise)
			# UiTheme's damage style: bold, with a dark outline so numbers read on lit and dark tiles alike
			UiTheme.draw_text(self, pos, text, "damage", width, col, HORIZONTAL_ALIGNMENT_CENTER, maxi(4, size / 4), size)

	## The squares in reach and sight, the line to the target, brackets on it.
	func _draw_targeting(t: Dictionary, half: Vector2) -> void:
		var origin: Vector2i = t["origin"]
		var reach := BoardView.targeting_squares(t, view.light.seen)   # the squares both views mark
		for p in reach[0]:
			var cell := Rect2(Vector2(p) * TILE, Vector2(TILE, TILE)).grow(-2)
			draw_rect(cell, Color(1.0, 0.85, 0.45, 0.12))
			draw_rect(cell, Color(1.0, 0.85, 0.45, 0.35), false, 1.0)
		for p in reach[1]:
			draw_rect(Rect2(Vector2(p) * TILE, Vector2(TILE, TILE)).grow(-2), Color(0.85, 0.6, 0.35, 0.18), false, 1.0)
		for p in t.get("targets", []):   # foes in reach: a square ring (foes' shape, Palette)
			draw_rect(Rect2(Vector2(p) * TILE, Vector2(TILE, TILE)).grow(-1), Color(Palette.TARGET, 0.55), false, 1.5)
		if t.has("selected"):
			var sel: Vector2i = t["selected"]
			# from where the hero is drawn (its walk may still be playing), not only where it stands
			var drawn = view.presenter.position_of(str(t.get("actor", "")), origin)
			var a: Vector2 = (Vector2(drawn) if drawn != null else Vector2(origin)) * TILE + half
			var b := Vector2(sel) * TILE + half
			var disadv := int(t.get("mode", 0)) < 0
			var col := Palette.TARGET_DISADV if disadv else Palette.TARGET
			if disadv:   # Disadvantage: a dotted line and a hatched square, not only a colour
				draw_dashed_line(a, b, Color(col, 0.85), 2.0, 2.5, true)
				var cell := Rect2(Vector2(sel) * TILE, Vector2(TILE, TILE))
				for k in range(-TILE, TILE, 6):
					var p0 := cell.position + Vector2(maxf(0, k), maxf(0, -k))
					var p1 := cell.position + Vector2(minf(TILE, k + TILE), minf(TILE, TILE - k))
					draw_line(p0, p1, Color(col, 0.45), 1.5)
			else:
				draw_dashed_line(a, b, Color(col, 0.8), 2.0, 6.0, true)
			if int(t.get("cover", 0)) > 0:   # behind cover: a shield with its +2 or +5 (Palette "cover")
				AreaPreview.draw_cover_mark(self, Rect2(Vector2(sel) * TILE, Vector2(TILE, TILE)), int(t["cover"]), TILE)
			var rc := Rect2(Vector2(sel) * TILE, Vector2(TILE, TILE)).grow(3)
			var arm := 9.0
			for corner in [rc.position, Vector2(rc.end.x, rc.position.y), rc.end, Vector2(rc.position.x, rc.end.y)]:
				var sx := 1.0 if corner.x == rc.position.x else -1.0
				var sy := 1.0 if corner.y == rc.position.y else -1.0
				draw_line(corner, corner + Vector2(arm * sx, 0), col, 3.0)
				draw_line(corner, corner + Vector2(0, arm * sy), col, 3.0)

	## An arrow (a short line with a head), a fire bolt (a glowing ball with a trail) or a
	## falling flame (a column of light), at its point along the way.
	func _draw_projectile(p: Dictionary, half: Vector2) -> void:
		var a: Vector2 = Vector2(p["from"]) * TILE + half
		var b: Vector2 = Vector2(p["to"]) * TILE + half
		var k := float(p["k"])
		var at := a.lerp(b, k)
		var col: Color = p["color"]
		var dir := (b - a).normalized() if b != a else Vector2.RIGHT
		match str(p["kind"]):
			"arrow":
				draw_line(at - dir * 12.0, at, col, 2.0, true)
				draw_line(at, at - dir * 6.0 + dir.orthogonal() * 3.5, col, 2.0, true)
				draw_line(at, at - dir * 6.0 - dir.orthogonal() * 3.5, col, 2.0, true)
			"bolt":
				for i in 4:
					var back := at - dir * (5.0 * i)
					draw_circle(back, 6.0 - i * 1.2, Color(col, 0.85 - i * 0.2))
				draw_circle(at, 3.0, Color("fff2c0"))
			_:
				draw_rect(Rect2(Vector2(b.x - 5, a.y), Vector2(10, maxf(2.0, at.y - a.y))), Color(col, 0.55))
				draw_circle(at, 7.0, Color(col, 0.9))
