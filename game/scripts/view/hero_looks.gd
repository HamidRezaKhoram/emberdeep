class_name HeroLooks
extends RefCounted
## The paper-doll token (0.9.0, docs/DESIGN_NOTES.md 9.4): a hero's looks (Looks, data in
## data/rules/looks.json) drawn from layers found by file name under art/ and tinted, composed
## once per look and cached as one texture. View only: it reads the hero, never changes it.
##
## Layers, back to front, each a 32x32 PNG (docs/ASSETS.md, "Hero layers"):
##   tokens/layers/cloak/cloak.png       tinted with the cloak's colour (the player's by default)
##   tokens/layers/body/<species>.png    tinted with the skin tone
##   tokens/layers/outfit/<class>.png    drawn as is (the class's clothes and gear)
##   tokens/layers/mark/<mark>.png       tinted with the mark's colour (none: no layer)
##   tokens/layers/beard/<beard>.png     tinted with the hair colour (none: no layer)
##   tokens/layers/hair/<style>.png      tinted with the hair colour
##   tokens/layers/horns/<species>.png   tinted with the skin tone (0.10.0: a Tiefling's horns,
##                                       coloured so they keep theirs; a Dragonborn's crest)
## A layer's grey pixels are multiplied by the tint; coloured pixels (eyes, tusks, a buckle)
## keep their colour. A grey pixel at alpha 254 is a highlight (0.10.0, the looks review):
## tinted, then mixed SHEEN toward white, so black hair keeps its shape on deep skin. A mark's
## colour is pushed lighter or darker when it would sit too close to the skin under it
## (mark_tint(): MARK_CONTRAST in L*), so freckles, scars and tattoos show on every tone. A missing file is drawn as a plain stand-in shape in the same colours,
## so the doll always shows (scripts/make-placeholders.py writes nicer stand-ins).
##
## The doll is drawn on a CANVAS x CANVAS image: the 32x32 frame scaled by the species'
## base scale and the height's scale, its feet at the bottom centre, so a tall hero stands
## taller than the tile and a gnome smaller. TILE_RECT is where the plain 32x32 tile sits on
## that canvas (draw the canvas over tile_rect.grow_individual(...) with draw_on()).
##
## Every peer composes the same pixels from the same looks (no randomness, no time): the
## token's hash (token_hash()) is equal on every machine whose view hash is.

const SIZE := 32
const CANVAS := 40
## Where a 32x32 tile sits on the canvas: the doll's feet at the tile's bottom.
const TILE_RECT := Rect2(4, 8, 32, 32)
const LAYER_DIR := "tokens/layers/"
## The parts drawn, back to front: [layer folder, how its file is named, how it is tinted].
const LAYERS := [["cloak", "cloak", "cloak"], ["body", "species", "skin"], ["outfit", "class", ""],
	["mark", "mark", "mark"], ["beard", "beard", "hair"], ["hair", "hair_style", "hair"], ["horns", "species", "skin"]]
## How far a highlight pixel (alpha 254) is mixed toward white after its tint.
const SHEEN := 0.35
## A mark at least this far in CIELAB L* from the skin it sits on (mark_tint()).
const MARK_CONTRAST := 18.0
## Skin at least this light in L* takes a darker mark; deeper skin a lighter one.
const DARK_SKIN_L := 40.0
const CACHE_MAX := 96

static var _cache: Dictionary = {}       # key -> ImageTexture
static var _images: Dictionary = {}      # key -> Image (for hashes and tests)
static var _art: AssetLibrary = null


## The library the layers come from (main.gd's map art); a default one under res://art/.
static func art() -> AssetLibrary:
	if _art == null:
		_art = AssetLibrary.new("res://art/")
	return _art


static func use_art(lib: AssetLibrary) -> void:
	if lib != _art:
		_art = lib
		clear()


## Forgets every composed token (F8 art reload, a changed palette).
static func clear() -> void:
	_cache.clear()
	_images.clear()


# --- the API -------------------------------------------------------------------------------

## The hero's token texture (CANVAS x CANVAS), composed once per look and cached.
static func token(hero: Dictionary) -> ImageTexture:
	var k := key(hero)
	if _cache.has(k):
		return _cache[k]
	var img := image(hero)
	if _cache.size() >= CACHE_MAX:
		_cache.clear()
		_images.clear()
	var tex := ImageTexture.create_from_image(img)
	_cache[k] = tex
	_images[k] = img
	return tex


## The composed doll as an Image (RGBA8, CANVAS x CANVAS). Pure: the same hero gives the same pixels.
static func image(hero: Dictionary) -> Image:
	var looks: Dictionary = hero.get("looks", {})
	if looks.is_empty():
		looks = Looks.default_for(str(hero.get("name", "")), str(hero.get("species", "")))
	return compose(looks, str(hero.get("species", "")), str(hero.get("class_id", "")), int(hero.get("color", 0)))


## The doll of `looks` for a hero of this species, class and player colour index.
static func compose(looks: Dictionary, species: String, class_id: String, color_index: int) -> Image:
	var frame := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for layer in LAYERS:
		var folder: String = layer[0]
		var id := _layer_id(layer, looks, species, class_id)
		if id == "" or id == "none":
			continue
		var img := _layer_image(folder, id)
		if img == null:
			continue
		var tint := _tint_color(str(layer[2]), looks, color_index)
		if folder == "mark":
			tint = mark_tint(tint, _tint_color("skin", looks, color_index))
		_tint(img, tint)
		frame.blend_rect(img, Rect2i(0, 0, SIZE, SIZE), Vector2i.ZERO)
	var s := scale_of(looks, species)
	var w := maxi(8, roundi(SIZE * s))
	frame.resize(w, w, Image.INTERPOLATE_NEAREST)
	var out := Image.create_empty(CANVAS, CANVAS, false, Image.FORMAT_RGBA8)
	var at := Vector2i((CANVAS - w) >> 1, CANVAS - w)
	out.blit_rect(frame, Rect2i(maxi(0, -at.x), maxi(0, -at.y), w, w), Vector2i(maxi(0, at.x), maxi(0, at.y)))
	return out


## How big the doll stands: the species' base scale (looks.json species_scale) times the
## height's (short, average, tall); never a rule.
static func scale_of(looks: Dictionary, species: String) -> float:
	return Looks.species_scale(species) * Looks.height_scale(looks)


## A cache key: everything the pixels depend on.
static func key(hero: Dictionary) -> String:
	var looks: Dictionary = hero.get("looks", {})
	var parts: Array = [str(hero.get("species", "")), str(hero.get("class_id", "")), str(int(hero.get("color", 0)))]
	for p in Looks.PARTS:
		parts.append(str(looks.get(p, "")))
	if looks.is_empty():
		parts.append(str(hero.get("name", "")))
	return "|".join(parts)


## SHA-256 of the token's pixels: equal on every peer that sees the same hero (tests, the
## dev panel, NETBOT lines).
static func token_hash(hero: Dictionary) -> String:
	token(hero)
	return _images[key(hero)].get_data().hex_encode().sha256_text()


## A hash of every hero's token, in party order (one value per game view).
static func party_hash(players: Dictionary, order: Array) -> String:
	var parts: Array = []
	for id in order:
		if players.has(id):
			parts.append(token_hash(players[id]))
	return ",".join(parts).sha256_text()


## Draws the hero's token on `canvas` over the tile rect `tile` (any size: the canvas grows
## with it), modulated by `mod`.
static func draw_on(canvas: CanvasItem, hero: Dictionary, tile: Rect2, mod: Color = Color.WHITE) -> void:
	canvas.draw_texture_rect(token(hero), canvas_rect(tile), false, mod)


## Where the CANVAS image goes for a tile drawn at `tile` (its feet at the tile's bottom).
static func canvas_rect(tile: Rect2) -> Rect2:
	var k := tile.size.x / float(SIZE)
	return Rect2(tile.position - TILE_RECT.position * k, Vector2(CANVAS, CANVAS) * k)


## A TextureRect showing the hero's token at `px` pixels (a tile of that size; the canvas
## around it is drawn too, so a tall hero isn't cut), pixel-crisp. For party rows, the
## sheet and the creator; call set_hero() on it again when the hero changes.
static func make_rect(px: float) -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.custom_minimum_size = Vector2(px, px) * float(CANVAS) / float(SIZE)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


# --- layers --------------------------------------------------------------------------------

static func _layer_id(layer: Array, looks: Dictionary, species: String, class_id: String) -> String:
	match str(layer[1]):
		"cloak":
			return "cloak"
		"species":
			if str(layer[0]) == "horns":
				return species if species in HORNED else ""   # most folk have no horns layer
			return species if species != "" else "human"
		"class":
			return class_id if class_id != "" else "fighter"
	return str(looks.get(str(layer[1]), ""))


## The layer's pixels (a copy in RGBA8, 32x32), from art or a stand-in; null for nothing.
static func _layer_image(folder: String, id: String) -> Image:
	var v := art().textures(LAYER_DIR + folder + "/" + id)
	if not v.is_empty():
		var img: Image = (v[0] as Texture2D).get_image().duplicate()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		if img.get_size() != Vector2i(SIZE, SIZE):
			img = img.get_region(Rect2i(0, 0, mini(SIZE, img.get_width()), mini(SIZE, img.get_height())))
			var padded := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
			padded.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
			img = padded
		return img
	return stand_in(folder, id)


static func _tint_color(kind: String, looks: Dictionary, color_index: int) -> Color:
	match kind:
		"skin":
			return Looks.color_of("skin", str(looks.get("skin", "")), Color("a07e56"))
		"hair":
			return Looks.color_of("hair", str(looks.get("hair", "")), Color("3c2a21"))
		"mark":
			return Looks.color_of("mark", str(looks.get("mark", "")), Color("2b2b38"))
		"cloak":
			var c := str(looks.get("cloak", Looks.PLAYER_CLOAK))
			return Palette.hero(color_index) if c == Looks.PLAYER_CLOAK else Looks.color_of("cloak", c, Palette.hero(color_index))
	return Color.WHITE


## Multiplies the grey pixels of `img` by `tint`; coloured pixels keep their colour. A grey
## pixel at alpha 254 (a highlight) is tinted, then mixed SHEEN toward white, and made opaque.
static func _tint(img: Image, tint: Color) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			if p.a <= 0.0 or absf(p.r - p.g) > 0.02 or absf(p.g - p.b) > 0.02:
				continue
			var c := Color(p.r * tint.r, p.g * tint.g, p.b * tint.b, p.a)
			if p.a8 == 254:
				c = c.lerp(Color.WHITE, SHEEN)
				c.a = 1.0
			img.set_pixel(x, y, c)


## The colour a mark is drawn in over `skin`: its own, or pushed lighter (on skin deeper than
## DARK_SKIN_L: brighter in its own hue, then a little paler) or darker (on lighter skin) until its middle grey (the layers' G2, 72 %) stands MARK_CONTRAST in
## L* from the skin's light grey (G1). Pure: the same pair gives the same colour everywhere.
static func mark_tint(mark: Color, skin: Color) -> Color:
	var s_l := Palette.to_lab(skin * 0.925).x
	var c := mark
	for i in 8:
		var m_l := Palette.to_lab(Color(c.r * 0.72, c.g * 0.72, c.b * 0.72)).x
		if absf(m_l - s_l) >= MARK_CONTRAST:
			break
		if s_l >= DARK_SKIN_L:
			c = c.darkened(0.25)
		elif c.v < 1.0:
			c = Color.from_hsv(c.h, c.s, minf(1.0, c.v + 0.15))   # lighter, keeping its hue (white would grey it)
		else:
			c = Color.from_hsv(c.h, maxf(0.35, c.s - 0.15), 1.0)
	c.a = 1.0
	return c


# --- stand-ins (no file) ------------------------------------------------------------------

## The species with a horns layer (a stand-in is drawn for these when the file is missing).
const HORNED := ["dragonborn", "tiefling"]
const _G := Color(0.92, 0.92, 0.92)       # light grey: tinted to the full colour
const _GD := Color(0.62, 0.62, 0.62)      # darker grey: a shade of it
const _EYE := Color("201418")
const _LIGHT := Color("f2e8d4")           # an eye's catchlight
const _HORN := Color("5e4a44")            # a Tiefling's horns (coloured: never tinted)

## A plain drawn layer for `folder`/`id` when the file is missing (the same layout as
## make-placeholders.py's, simpler); null for an id that draws nothing.
static func stand_in(folder: String, id: String) -> Image:
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	match folder:
		"cloak":
			img.fill_rect(Rect2i(8, 14, 16, 16), _GD)
			img.fill_rect(Rect2i(7, 24, 18, 6), _GD)
		"body":
			var wide := 1 if id in ["dwarf", "goliath", "orc", "dragonborn"] else 0
			if id == "tiefling":
				img.fill_rect(Rect2i(21, 27, 3, 2), _GD)
				img.fill_rect(Rect2i(23, 23, 2, 4), _GD)
			_oval(img, 16, 10, 7, 7, _G)
			img.fill_rect(Rect2i(7 - wide, 16, 3 + wide, 8), _G)
			img.fill_rect(Rect2i(22, 16, 3 + wide, 8), _G)
			if id == "elf":
				img.fill_rect(Rect2i(8, 7, 2, 3), _G)
				img.fill_rect(Rect2i(22, 7, 2, 3), _G)
			if id == "dragonborn":
				img.fill_rect(Rect2i(12, 11, 8, 5), _G)
				img.fill_rect(Rect2i(12, 15, 8, 1), _GD)
			img.fill_rect(Rect2i(13, 9, 2, 2), _EYE)
			img.fill_rect(Rect2i(17, 9, 2, 2), _EYE)
			img.set_pixel(13, 9, _LIGHT)
			img.set_pixel(17, 9, _LIGHT)
			if id == "orc":
				img.fill_rect(Rect2i(13, 14, 1, 2), Color("f0e6c8"))
				img.fill_rect(Rect2i(18, 14, 1, 2), Color("f0e6c8"))
		"outfit":
			var c: Color = {"fighter": Color("8a8f99"), "rogue": Color("5a4636"), "cleric": Color("d8cfa8"), "wizard": Color("4a4f8a")}.get(id, Color("7a6a55"))
			img.fill_rect(Rect2i(10, 15, 12, 11), c)
			img.fill_rect(Rect2i(11, 26, 4, 6), c.darkened(0.3))
			img.fill_rect(Rect2i(17, 26, 4, 6), c.darkened(0.3))
		"mark":
			match id:
				"freckles":
					for p in [Vector2i(12, 12), Vector2i(14, 13), Vector2i(18, 12), Vector2i(20, 13)]:
						img.set_pixelv(p, _GD)
				"scar":
					for i in 5:
						img.set_pixel(19 + (i >> 1), 7 + i, _GD)
				"woad":
					img.fill_rect(Rect2i(11, 11, 3, 1), _GD)
					img.fill_rect(Rect2i(18, 11, 3, 1), _GD)
				"tattoo":
					img.fill_rect(Rect2i(11, 11, 1, 3), _GD)
					img.fill_rect(Rect2i(10, 12, 3, 1), _GD)
				_:
					return null
		"beard":
			match id:
				"stubble":
					img.fill_rect(Rect2i(12, 14, 8, 2), _GD)
				"short":
					_oval(img, 16, 15, 5, 3, _G)
				"long_braid":
					_oval(img, 16, 15, 5, 3, _G)
					img.fill_rect(Rect2i(15, 17, 3, 7), _G)
				_:
					return null
		"horns":
			match id:
				"tiefling":
					img.fill_rect(Rect2i(10, 2, 2, 3), _HORN)
					img.fill_rect(Rect2i(20, 2, 2, 3), _HORN)
				"dragonborn":
					img.fill_rect(Rect2i(7, 3, 2, 4), _GD)
					img.fill_rect(Rect2i(23, 3, 2, 4), _GD)
				_:
					return null
		"hair":
			match id:
				"shaved":
					return null
				"cropped":
					img.fill_rect(Rect2i(10, 3, 12, 3), _G)
				"long":
					img.fill_rect(Rect2i(9, 3, 14, 3), _G)
					img.fill_rect(Rect2i(8, 5, 3, 12), _G)
					img.fill_rect(Rect2i(21, 5, 3, 12), _G)
				"braid":
					img.fill_rect(Rect2i(10, 3, 12, 3), _G)
					img.fill_rect(Rect2i(22, 6, 2, 12), _GD)
				"bun":
					img.fill_rect(Rect2i(10, 3, 12, 3), _G)
					_oval(img, 16, 2, 3, 2, _G)
				"topknot":
					img.fill_rect(Rect2i(12, 3, 8, 2), _G)
					img.fill_rect(Rect2i(15, 0, 2, 4), _G)
				_:
					return null
		_:
			return null
	return img


static func _oval(img: Image, cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for y in SIZE:
		for x in SIZE:
			if pow((x + 0.5 - cx) / rx, 2) + pow((y + 0.5 - cy) / ry, 2) <= 1.0:
				img.set_pixel(x, y, c)
