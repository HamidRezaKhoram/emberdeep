class_name BiomeLook
extends RefCounted
## How a biome looks (0.12.0 T3, "The deep changes"; DESIGN_NOTES 9.6). View only: nothing here
## changes the game or reads its dice, so saves, replays and state hashes never see it.
##
## - The palette and dressing of each biome: data/rules/biome_palettes.json (the look's own file;
##   T1's Biomes.info() palette and dressing fill in a biome it doesn't list).
## - The tiles: art/regions/<biome>/tiles/, the map's existing override (MapView.cell_for), the
##   stand-ins written by scripts/recolour-biome.py (a gradient map of the grey set).
## - The biome of a square: its room's `region` (T1's generator), else its level's biome
##   (Biomes.of(world, level, seed)), so a level looks the same before and after T1 tags rooms.
## - The torchlight's colour and the remembered tiles' cold overlay per biome (LightOverlay).
## - Dressing: small sprites (art/dressing/<id>.png, variants _2, _3) on some floor tiles, picked
##   from the map's seed and the square (rails as a track along a room's middle row), drawn on a
##   layer under the tokens, so it never covers a creature, a hero or an item.
## - The contrast ladder (Dead Cells): floor < dressing < walls < doors and items < creatures and
##   effects. A token, number or marker keeps 3:1 (WCAG luminance) over every biome's floor:
##   readable() lightens a ring or rim colour until it does over the floor as a torch lights it
##   (lit_floor()), and a creature or item whose own picture is too dark there gets a thin rim
##   (needs_rim(), rim_texture()); numbers and areas keep their own colours (3:1 over the floor
##   itself, and their dark outline under the light).

const PATH := "res://data/rules/biome_palettes.json"
const KEYS: Array[String] = ["floor", "wall", "accent", "torch", "remembered"]
## The look with no biome (no map yet, or an id nobody knows): the colours before 0.12.0.
const NONE := {"floor": Color("3a3442"), "wall": Color("6b6276"), "accent": Color("c9a25a"),
	"torch": Color(1.0, 0.72, 0.42), "remembered": Color(0.03, 0.04, 0.08)}
const MIN_CONTRAST := 3.0          # ROADMAP 0.12.0: tokens and effects over every floor
const DRESSING_SHARE := 100        # of 1000 floor tiles carry a sprite (rails aside)
const DRESSING_DIR := "dressing/"
## A token's lightness for the ladder: this share of its opaque pixels is darker (the 75th
## percentile: the bright part the eye reads, not the outline).
const TOKEN_PERCENTILE := 0.75

static var _own: Dictionary = {}
static var _loaded := false
static var _palettes: Dictionary = {}    # id -> {key: Color}
static var _token_l: Dictionary = {}     # texture instance id -> luminance
static var _rims: Dictionary = {}        # texture instance id -> ImageTexture (white silhouette)
static var _ladder: Dictionary = {}      # biome id -> Color (ladder_floor)
static var _lit: Dictionary = {}         # biome id|world -> Color (lit_floor)
static var _readable: Dictionary = {}    # [colour, floor, ratio] -> Color (readable)
static var _art: AssetLibrary = null
## The floor's lightest tenth (FLOOR_PERCENTILE of its pixels are darker): what a token must
## stand out from, read from the floor pictures themselves (stand-ins or the owner's).
const FLOOR_PERCENTILE := 0.9


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
	_own = data.get("biomes", {}) if data is Dictionary else {}


## Forgets the cached palettes and token measures (F8 reload, tests).
static func clear() -> void:
	_loaded = false
	_own = {}
	_palettes.clear()
	_token_l.clear()
	_rims.clear()
	_ladder.clear()
	_lit.clear()
	_readable.clear()
	_art = null


## Every biome the look knows (its own file's ids, in file order).
static func ids() -> Array:
	_load()
	return _own.keys()


## {palette: {key: hex}, dressing: [ids]} for a biome: the look's file, else Biomes.info().
static func entry(id: String, world_id: String = "") -> Dictionary:
	_load()
	if _own.has(id):
		return _own[id]
	var e := Biomes.info(id, world_id) if id != "" else {}
	return {"palette": e.get("palette", {}), "dressing": e.get("dressing", [])}


## The biome's colours {floor, wall, accent, torch, remembered} (NONE's for "" or an unknown id).
static func palette(id: String, world_id: String = "") -> Dictionary:
	var key := id + "|" + world_id
	if _palettes.has(key):
		return _palettes[key]
	var out := NONE.duplicate()
	var p: Dictionary = entry(id, world_id).get("palette", {})
	for k in KEYS:
		var hex := str(p.get(k, "")).trim_prefix("#")
		if hex.is_valid_hex_number() and hex.length() == 6:
			out[k] = Color(hex)
	_palettes[key] = out
	return out


static func dressing_ids(id: String, world_id: String = "") -> Array:
	return Array(entry(id, world_id).get("dressing", []))


## The biome of this level of the delve: Biomes.of(world, level, seed), "" with no map.
static func level_biome(d: DungeonGenerator, world_id: String) -> String:
	if d == null:
		return ""
	return Biomes.of(world_id, d.level + 1, d.world_seed)


## The biome of room `rid`: its `region` (T1's generator writes it), else its level's.
static func room_biome(d: DungeonGenerator, rid: int, world_id: String) -> String:
	if d != null and rid >= 0 and rid < d.rooms.size():
		var r := str(d.rooms[rid].get("region", ""))
		if r != "":
			return r
	return level_biome(d, world_id)


## The dressing id drawn on square p ("" for none): only on a plain floor tile; picked from the
## map's seed, the level and the square, so it is the same on every machine and every redraw.
## Rails run as a track along the middle row of about three rooms in four of a biome that has them.
static func dressing_at(d: DungeonGenerator, p: Vector2i, biome: String, world_id: String = "") -> String:
	if d == null or d.get_tile(p) != DungeonGenerator.Tile.FLOOR:
		return ""
	var options := dressing_ids(biome, world_id)
	if options.is_empty():
		return ""
	var salt := d.world_seed * 31 + d.level * 7919
	if "rails" in options:
		var rid := d.room_at(p)
		if rid >= 0:
			var rect: Rect2i = d.rooms[rid]["rect"]
			if rect.size.x >= 3 and p.y == rect.position.y + rect.size.y / 2 \
					and AssetLibrary.pick_variant(4, Vector2i(rid, 0), salt + 3) != 0:
				return "rails"
		options = options.filter(func(o): return o != "rails")
		if options.is_empty():
			return ""
	if AssetLibrary.pick_variant(1000, p, salt + 17) >= DRESSING_SHARE:
		return ""
	return str(options[AssetLibrary.pick_variant(options.size(), p, salt + 29)])


## The torches' colour in this biome.
static func torch_color(id: String, world_id: String = "") -> Color:
	return palette(id, world_id)["torch"]


## The overlay over remembered tiles (explored, out of sight): the biome's near-black, at the
## overlay's own strength (Lighting.REMEMBERED_COLOR's alpha).
static func remembered_color(id: String, world_id: String = "") -> Color:
	var c: Color = palette(id, world_id)["remembered"]
	return Color(c.r, c.g, c.b, Lighting.REMEMBERED_COLOR.a)


## The dressing's tint: grey sprite pixels are multiplied by it (the biome's accent).
static func dressing_tint(id: String, world_id: String = "") -> Color:
	return palette(id, world_id)["accent"]


# --- the contrast ladder ------------------------------------------------------------------------

## The floor colour of a biome the ladder measures against: of every pixel of its floor
## pictures (art/regions/<id>/tiles/floor*, else tiles/floor*), the one at FLOOR_PERCENTILE of
## luminance (a light speck, not the mean); the palette's floor with no picture. Cached.
static func ladder_floor(id: String, world_id: String = "") -> Color:
	if _ladder.has(id):
		return _ladder[id]
	if _art == null:
		_art = AssetLibrary.new("res://art/")
	var stems := ["tiles/floor"] if id == "" else ["regions/%s/tiles/floor" % id, "tiles/floor"]
	# luminance by 8-bit grey level: a 256-bin histogram finds the percentile without a sort
	var bins := PackedInt32Array()
	bins.resize(256)
	var sample := {}   # bin -> a colour in it
	var n := 0
	for tex in _art.first_textures(stems):
		var img: Image = (tex as Texture2D).get_image()
		if img == null:
			continue
		if img.is_compressed():
			img.decompress()
		for y in mini(img.get_height(), 32):
			for x in mini(img.get_width(), 32):
				var c := img.get_pixel(x, y)
				if c.a > 0.5:
					var b := clampi(int(UiTheme.luminance(c) * 255.0), 0, 255)
					bins[b] += 1
					if not sample.has(b):
						sample[b] = c
					n += 1
	var out: Color = palette(id, world_id)["floor"]
	if n > 0:
		var want := int(n * FLOOR_PERCENTILE)
		var seen := 0
		for b in 256:
			seen += bins[b]
			if seen > want:
				out = sample[b]
				break
		out.a = 1.0
	_ladder[id] = out
	return out


## `c`, lightened toward white in steps until it stands `ratio`:1 over `floor` (or white).
static func readable(c: Color, floor: Color, ratio: float = MIN_CONTRAST) -> Color:
	var key := [c, floor, ratio]
	if _readable.has(key):
		return _readable[key]
	if _readable.size() > 4096:   # colours with changing alpha (fades): don't grow without end
		_readable.clear()
	var out := c
	for i in 12:
		if UiTheme.contrast(out, floor) >= ratio:
			break
		out = out.lerp(Color.WHITE, 0.18)
		out.a = c.a
	_readable[key] = out
	return out


## The lightness the ladder reads for a picture: TOKEN_PERCENTILE of its opaque pixels'
## luminance (cached per texture).
static func token_luminance(tex: Texture2D) -> float:
	if tex == null:
		return 0.0
	var key := tex.get_instance_id()
	if _token_l.has(key):
		return _token_l[key]
	var img := tex.get_image()
	var ls: Array[float] = []
	if img != null:
		if img.is_compressed():
			img.decompress()
		for y in img.get_height():
			for x in img.get_width():
				var px := img.get_pixel(x, y)
				if px.a > 0.5:
					ls.append(UiTheme.luminance(px))
	ls.sort()
	var l := ls[int(ls.size() * TOKEN_PERCENTILE)] if not ls.is_empty() else 0.0
	_token_l[key] = l
	return l


## The ladder floor as a hero's torch lights it at its brightest (LightOverlay: the light adds
## the torch's colour times its energy, flicker at its peak, to the tile's own colour): what a
## token standing in the light must stand out from.
static func lit_floor(id: String, world_id: String = "") -> Color:
	var key := id + "|" + world_id
	if _lit.has(key):
		return _lit[key]
	var f := ladder_floor(id, world_id)
	var t := torch_color(id, world_id)
	var k := LightOverlay.TORCH_ENERGY * 1.12
	var out := Color(minf(1.0, f.r * (1.0 + k * t.r)), minf(1.0, f.g * (1.0 + k * t.g)), minf(1.0, f.b * (1.0 + k * t.b)))
	_lit[key] = out
	return out


## A picture over `floor` under MIN_CONTRAST: it is drawn with a rim (draw_rimmed).
static func needs_rim(tex: Texture2D, floor: Color) -> bool:
	var l := token_luminance(tex)
	var lf := UiTheme.luminance(floor)
	return (maxf(l, lf) + 0.05) / (minf(l, lf) + 0.05) < MIN_CONTRAST


## A white silhouette of a picture (its alpha), for the rim (cached per texture).
static func rim_texture(tex: Texture2D) -> Texture2D:
	var key := tex.get_instance_id()
	if _rims.has(key):
		return _rims[key]
	var img := tex.get_image()
	if img == null or img.is_empty():
		_rims[key] = null
		return null
	img = img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			img.set_pixel(x, y, Color(1, 1, 1, 1.0 if img.get_pixel(x, y).a > 0.5 else 0.0))
	var t := ImageTexture.create_from_image(img)
	_rims[key] = t
	return t


## Draws `tex` in `rect` and, when it is too dark over `floor`, a one-pixel rim around it in
## `rim` (made readable over the floor first). The rim is four offset silhouettes under it.
static func draw_rimmed(ci: CanvasItem, tex: Texture2D, rect: Rect2, mod: Color, floor: Color, rim: Color) -> void:
	if needs_rim(tex, floor):
		var sil := rim_texture(tex)
		if sil != null:
			var rc := readable(rim, floor)
			rc.a = minf(rim.a, mod.a) * 0.9
			var px := rect.size.x / float(maxi(1, tex.get_width()))
			for off in [Vector2(-px, 0), Vector2(px, 0), Vector2(0, -px), Vector2(0, px)]:
				ci.draw_texture_rect(sil, Rect2(rect.position + off, rect.size), false, rc)
	ci.draw_texture_rect(tex, rect, false, mod)


## Grey pixels of `img` multiplied by `tint`; coloured pixels keep their colour (HeroLooks' rule).
static func tinted(img: Image, tint: Color) -> Image:
	var out: Image = img.duplicate()
	if out.is_compressed():
		out.decompress()
	out.convert(Image.FORMAT_RGBA8)
	for y in out.get_height():
		for x in out.get_width():
			var p := out.get_pixel(x, y)
			if p.a <= 0.0 or absf(p.r - p.g) > 0.02 or absf(p.g - p.b) > 0.02:
				continue
			out.set_pixel(x, y, Color(p.r * tint.r, p.g * tint.g, p.b * tint.b, p.a))
	return out
