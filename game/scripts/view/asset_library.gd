class_name AssetLibrary
extends RefCounted
## Finds art and sound files by name, so content can be added one file at a time with
## no code changes (docs/CONTENT_PLAN.md has the folder layout; docs/ASSETS.md the rules).
##
## - `stem` is a path without extension under `root`, e.g. "tiles/floor".
## - Variants: stem, stem_2, stem_3 … stem_9 (stops at the first gap).
## - A missing file gives an empty list; callers fall back to drawing shapes or silence.
## - Results are cached, misses included, so per-frame lookups cost one dictionary read.
##   `clear()` forgets everything (the F8 debug reload).
##
## Loading: in editor builds (running from the source folder) files are read straight
## from disk, so new or changed files show up without an import step and F8 reloads them.
## Exported games load Godot's imported copies (the raw files aren't in the export).

const MAX_VARIANTS := 9
const IMAGE_EXTENSIONS: Array[String] = ["png"]
const SOUND_EXTENSIONS: Array[String] = ["wav", "ogg"]

var root: String
## Read raw files from disk instead of imported resources. Default: editor builds only.
var live: bool
var _cache: Dictionary = {}   # "kind:stem" -> Array


func _init(root_dir: String, live_files: bool = OS.has_feature("editor")) -> void:
	root = root_dir if root_dir.ends_with("/") else root_dir + "/"
	live = live_files


func clear() -> void:
	_cache.clear()
	_made.clear()   # 0.13.0 T5: fallback faces, standing heroes
	_stems.clear()


## Every variant of an image, in order. [] if there is none.
func textures(stem: String) -> Array:
	return _lookup("tex", stem, IMAGE_EXTENSIONS)


## Every variant of a sound, in order. [] if there is none.
func sounds(stem: String) -> Array:
	return _lookup("snd", stem, SOUND_EXTENSIONS)


## The first stem in `stems` that has any variants, as its variant list; [] if none do.
## Use for "most specific first" lookups (region override, then default).
func first_textures(stems: Array) -> Array:
	for s in stems:
		var t := textures(str(s))
		if not t.is_empty():
			return t
	return []


## Which of `count` variants a tile shows. Depends only on the position and the map's
## seed, so a tile looks the same every time it's drawn, on every machine.
## View-only: never use this for game rules (those go through Dice).
static func pick_variant(count: int, p: Vector2i, seed_value: int) -> int:
	if count <= 1:
		return 0
	# integer hash (xorshift-multiply); stable across platforms, unlike hash() of a string
	var h := (p.x * 73856093) ^ (p.y * 19349663) ^ (seed_value * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return posmod(h, count)


func _lookup(kind: String, stem: String, exts: Array[String]) -> Array:
	var key := kind + ":" + stem
	if _cache.has(key):
		return _cache[key]
	var out: Array = []
	for i in MAX_VARIANTS:
		var s := stem if i == 0 else "%s_%d" % [stem, i + 1]
		var res: Resource = null
		for ext in exts:
			res = _load(root + s + "." + ext, ext)
			if res != null:
				break
		if res == null:
			break   # variants are numbered without gaps
		_stems[res.get_instance_id()] = s   # 0.13.0 T5: normal_map() and stem_of() find it again
		out.append(res)
	_cache[key] = out
	return out


func _load(path: String, ext: String) -> Resource:
	if live:
		if not FileAccess.file_exists(path):
			return null
		return _load_raw(path, ext)
	# Exported (or forced): imported resources only. Checking for the .import file
	# (kept in exports as a remap) avoids error spam for files that don't exist.
	if FileAccess.file_exists(path + ".import") or ResourceLoader.exists(path):
		return load(path)
	return null


static func _load_raw(path: String, ext: String) -> Resource:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	match ext:
		"png":
			var img := Image.new()
			if img.load_png_from_buffer(bytes) != OK:
				push_warning("art: can't read %s (not a PNG?)" % path)
				return null
			var tex := ImageTexture.create_from_image(img)
			tex.set_meta("source_path", path)   # for messages; raw textures have no resource_path
			return tex
		"wav":
			return AudioStreamWAV.load_from_buffer(bytes)
		"ogg":
			return AudioStreamOggVorbis.load_from_buffer(bytes)
	return null


# --- 0.13.0 T5: the 2.5D names (docs/ASSETS.md "The 2.5D art", DESIGN_NOTES 9.8) -------------
# The 2.5D board stands walls, doors, the stairs and every figure up from the floor. The floor
# and wall-top art stays the square 32x32 tiles/*.png; these names are new, each with a fallback,
# so a board never draws nothing:
#   tiles/wall_face.png (variants _2 ...), door_closed_face, door_open_face, door_locked_face,
#   door_trapped_face, door_secret_face, stairs_down_face, rubble_face: 32 wide x 48 tall, the
#   wall's (door's, heap's) front as the camera sees it. Missing: a door, the stairs or the rubble
#   is its square tile stretched to 32x48; a wall (or a door kind with no tile either) is drawn
#   in the wall's colour (FACE_FRONT_DARKEN darker, a lit lip on top, a shadow at the foot).
#   Standing tokens, 32 wide x 48 tall, the feet on the bottom row's centre: a tall file under
#   the token's own name (monsters/<key>.png, tokens/hero_<class>.png, tokens/layers/...) wins;
#   else standing/<the same name> (make-placeholders.py's stand-ins, or yours for the 2.5D view
#   only); else today's square token, which stands as a card (same sprite rules, just shorter).
#   <name>_n.png beside any of them: its normal map (optional; none: lit flat).
#   Biome folders override all of it: regions/<biome>/<name> before <name>.
# View only: nothing here touches the rules.

const FACE_SIZE := Vector2i(32, 48)
const STAND_SIZE := Vector2i(32, 48)
const STANDING_DIR := "standing/"
const NORMAL_SUFFIX := "_n"
## A picture at least this many times as tall as wide stands as a figure; shorter ones are cards.
const CARD_RATIO := 1.25
## The view contract's shades for a face drawn from the wall's colour: the front 25 % darker than
## the wall, the sides 40 % (a board darkens a front face texture for the sides by SIDE_MODULATE).
const FACE_FRONT_DARKEN := 0.25
const FACE_SIDE_DARKEN := 0.4
const SIDE_MODULATE := (1.0 - FACE_SIDE_DARKEN) / (1.0 - FACE_FRONT_DARKEN)
## Each standing tile kind's face (tiles/<name>.png); its square tile is the name without "_face".
const FACE_NAMES := {
	DungeonGenerator.Tile.WALL: "wall_face",
	DungeonGenerator.Tile.DOOR_UNEXPLORED: "door_closed_face",
	DungeonGenerator.Tile.DOOR_OPEN: "door_open_face",
	DungeonGenerator.Tile.RUBBLE: "rubble_face",
	DungeonGenerator.Tile.DOOR_LOCKED: "door_locked_face",
	DungeonGenerator.Tile.DOOR_TRAPPED: "door_trapped_face",
	DungeonGenerator.Tile.DOOR_SECRET: "door_secret_face",
	DungeonGenerator.Tile.STAIRS_DOWN: "stairs_down_face",
}
## The top-down view's colours for a tile with no file (MapView.COLORS; a test keeps them equal).
const FALLBACK_COLORS := {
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
## The mark a drawn face carries so the door kinds read with no art (MapView.MARKS).
const FALLBACK_MARKS := {
	DungeonGenerator.Tile.DOOR_LOCKED: "keyhole",
	DungeonGenerator.Tile.DOOR_TRAPPED: "cross",
	DungeonGenerator.Tile.DOOR_SECRET: "outline",
	DungeonGenerator.Tile.STAIRS_DOWN: "steps",
}

var _made: Dictionary = {}    # fallback faces and standing heroes: key -> Texture2D
var _stems: Dictionary = {}   # a loaded texture's instance id -> the stem it was found under


## The stems to look under for `stem` in `biome`, most specific first: regions/<biome>/<stem>,
## then <stem> (MapView's tile chain, for any name).
static func region_stems(stem: String, biome: String = "") -> Array:
	if biome == "":
		return [stem]
	return ["regions/%s/%s" % [biome, stem], stem]


## True for a picture that stands as a figure (32x48); false for a square card (or null).
static func is_standing(tex: Texture2D) -> bool:
	return tex != null and tex.get_height() >= tex.get_width() * CARD_RATIO


## A Sprite3D's offset that puts a token's feet (its bottom centre) on the node's origin.
static func feet_offset(tex: Texture2D) -> Vector2:
	return Vector2(0.0, tex.get_height() / 2.0) if tex != null else Vector2.ZERO


## The stem a loaded picture came from ("regions/mines/tiles/wall_face_2"), "" for one made here.
func stem_of(tex: Texture2D) -> String:
	return str(_stems.get(tex.get_instance_id(), "")) if tex != null else ""


## Where a made picture came from: "" (a file), "tile" (a face stretched from its square tile) or
## "colour" (a face drawn in the wall's colour).
static func fallback_of(tex: Texture2D) -> String:
	return str(tex.get_meta("art_fallback", "")) if tex != null and tex.has_meta("art_fallback") else ""


# --- faces ---------------------------------------------------------------------------------

## Every variant of tile kind `kind`'s face in `biome` (the files, most specific folder first), or
## [its fallback] when there is no file; [] for a kind that doesn't stand (the floor).
func face_textures(kind: int, biome: String = "") -> Array:
	if not FACE_NAMES.has(kind):
		return []
	var v := first_textures(region_stems("tiles/" + str(FACE_NAMES[kind]), biome))
	return v if not v.is_empty() else [face_fallback(kind, biome)]


## The face of `kind` at square p (a variant picked from the position and the map's seed, as
## the floor's are). Never null for a standing kind.
func face(kind: int, biome: String = "", p: Vector2i = Vector2i.ZERO, seed_value: int = 0) -> Texture2D:
	var v := face_textures(kind, biome)
	if v.is_empty():
		return null
	return v[pick_variant(v.size(), p, seed_value)]


## tiles/wall_face.png (and its variants) for `biome`, or the wall's colour.
func wall_face(biome: String = "", p: Vector2i = Vector2i.ZERO, seed_value: int = 0) -> Texture2D:
	return face(DungeonGenerator.Tile.WALL, biome, p, seed_value)


## A door's face: door_<kind>_face.png for the tile kind (closed, open, locked, trapped,
## secret), else its door tile stretched, else drawn in the door's colour with its mark.
func door_face(kind: int = DungeonGenerator.Tile.DOOR_UNEXPLORED, biome: String = "") -> Texture2D:
	return face(kind, biome)


## The stairs down's face: tiles/stairs_down_face.png, else the stairs tile stretched.
func stair_face(biome: String = "") -> Texture2D:
	return face(DungeonGenerator.Tile.STAIRS_DOWN, biome)


## The face drawn when kind's face has no file (cached until clear()): a door, the stairs or the
## rubble from its square tile, stretched to 32x48 (each tile row drawn 1.5 times, nearest); a
## wall, or anything with no tile either, in the wall's colour (the biome's wall top's mean
## colour, else MapView's), the front FACE_FRONT_DARKEN darker, with a lit lip on top and a
## shadow at the foot, and the door's panel and mark for the door kinds.
func face_fallback(kind: int, biome: String = "") -> Texture2D:
	var key := "face:%d:%s" % [kind, biome]
	if _made.has(key):
		return _made[key]
	var how := "colour"
	var img: Image = null
	if kind != DungeonGenerator.Tile.WALL and FACE_NAMES.has(kind):
		var tiles := first_textures(region_stems("tiles/" + str(FACE_NAMES[kind]).trim_suffix("_face"), biome))
		if not tiles.is_empty():
			img = stretch_to_face(_rgba(tiles[0]))
			how = "tile"
	if img == null:
		img = _colour_face(kind, biome)
	var tex := ImageTexture.create_from_image(img)
	tex.set_meta("art_fallback", how)
	_made[key] = tex
	return tex


## A square picture's top-left 32x32 drawn 32x48: output row y shows source row y * 2 / 3.
static func stretch_to_face(src: Image) -> Image:
	var out := Image.create_empty(FACE_SIZE.x, FACE_SIZE.y, false, Image.FORMAT_RGBA8)
	var w := mini(FACE_SIZE.x, src.get_width())
	var h := mini(FACE_SIZE.x, src.get_height())
	for y in FACE_SIZE.y:
		var sy := mini(h - 1, y * h / FACE_SIZE.y)
		out.blit_rect(src, Rect2i(0, sy, w, 1), Vector2i(0, y))
	return out


## The wall's colour in `biome`: the mean of its wall top's opaque pixels, else MapView's.
func wall_colour(biome: String = "") -> Color:
	var key := "wall_colour:" + biome
	if _made.has(key):
		return _made[key]
	var c: Color = FALLBACK_COLORS[DungeonGenerator.Tile.WALL]
	var v := first_textures(region_stems("tiles/wall", biome))
	if not v.is_empty():
		var img := _rgba(v[0])
		var sum := Vector3.ZERO
		var n := 0
		for y in mini(32, img.get_height()):
			for x in mini(32, img.get_width()):
				var p := img.get_pixel(x, y)
				if p.a > 0.5:
					sum += Vector3(p.r, p.g, p.b)
					n += 1
		if n > 0:
			c = Color(sum.x / n, sum.y / n, sum.z / n)
	_made[key] = c
	return c


func _colour_face(kind: int, biome: String) -> Image:
	var wall := wall_colour(biome)
	var img := Image.create_empty(FACE_SIZE.x, FACE_SIZE.y, false, Image.FORMAT_RGBA8)
	img.fill(wall.darkened(FACE_FRONT_DARKEN))
	img.fill_rect(Rect2i(0, 0, FACE_SIZE.x, 2), wall.lightened(0.15))      # the lip under the top
	img.fill_rect(Rect2i(0, FACE_SIZE.y - 3, FACE_SIZE.x, 3), wall.darkened(0.55))   # the foot
	var door: Color = FALLBACK_COLORS.get(kind, wall)
	match kind:
		DungeonGenerator.Tile.DOOR_UNEXPLORED, DungeonGenerator.Tile.DOOR_LOCKED, DungeonGenerator.Tile.DOOR_TRAPPED:
			img.fill_rect(Rect2i(6, 9, 20, 36), door.darkened(FACE_FRONT_DARKEN))
		DungeonGenerator.Tile.DOOR_OPEN:
			img.fill_rect(Rect2i(6, 9, 20, 39), Color(0, 0, 0, 0))   # the doorway: what's behind shows
			img.fill_rect(Rect2i(6, 9, 4, 39), door)                 # the leaf, swung back
		DungeonGenerator.Tile.RUBBLE:
			img.fill(Color(0, 0, 0, 0))
			img.fill_rect(Rect2i(3, 20, 26, 28), door)
			img.fill_rect(Rect2i(8, 14, 16, 6), door)
		DungeonGenerator.Tile.STAIRS_DOWN:
			img.fill_rect(Rect2i(4, 8, 24, 40), Color("1e1a1c"))
	_draw_face_mark(img, str(FALLBACK_MARKS.get(kind, "")))
	return img


## A drawn face's mark (MapView's, on the 32x48 face): a keyhole, a red cross, a dotted door
## outline in the wall, steps falling away.
static func _draw_face_mark(img: Image, mark: String) -> void:
	var dark := Color("2a2230")
	match mark:
		"keyhole":
			img.fill_rect(Rect2i(13, 22, 6, 6), dark)
			img.fill_rect(Rect2i(15, 27, 2, 9), dark)
		"cross":
			var red := Color("d8443a")
			for i in range(8, 24):
				img.fill_rect(Rect2i(i - 1, i + 7, 3, 3), red)
				img.fill_rect(Rect2i(31 - i - 1, i + 7, 3, 3), red)
		"outline":
			var door := Color("c9a25a")
			for i in range(6, 27, 3):
				img.fill_rect(Rect2i(i, 9, 2, 2), door)
			for y in range(9, 45, 3):
				img.fill_rect(Rect2i(6, y, 2, 2), door)
				img.fill_rect(Rect2i(24, y, 2, 2), door)
		"steps":
			for k in 6:
				var shade := Color("6b6276").darkened(0.12 * k)
				img.fill_rect(Rect2i(5 + k, 42 - k * 6, 22 - 2 * k, 3), shade)


# --- standing tokens -------------------------------------------------------------------------

## Every variant of the standing picture of `stem` ("monsters/goblin", "tokens/hero_fighter",
## "tokens/layers/body/elf"), in `biome`: the tall file under its own name if there is one (the
## owner's 32x48 art), else standing/<stem> (the stand-in, or a 2.5D-only picture), else the
## square token as a card. [] when there is no picture at all (the board draws its shape).
func standing_textures(stem: String, biome: String = "") -> Array:
	var key := "stand:%s|%s" % [stem, biome]
	if _cache.has(key):
		return _cache[key]
	var own := first_textures(region_stems(stem, biome))
	var out := own
	if own.is_empty() or not is_standing(own[0]):
		var st := first_textures(region_stems(STANDING_DIR + stem, biome))
		if not st.is_empty():
			out = st
	_cache[key] = out
	return out


## Which picture standing_textures(stem) gives: "tall" (the token's own file is 32x48),
## "standing" (standing/<stem>), "card" (the square token stands as is) or "" (none).
func standing_source(stem: String, biome: String = "") -> String:
	var v := standing_textures(stem, biome)
	if v.is_empty():
		return ""
	if stem_of(v[0]).contains(STANDING_DIR + stem):
		return "standing"
	return "tall" if is_standing(v[0]) else "card"


## A standing token by kind: "monster" (key: the monster key; `id` picks the creature's variant
## the way BoardView.monster_texture does, so it keeps its look in both views), "hero_class"
## (key: the class name; falls back to the grey tokens/hero, which the caller tints: see
## standing_hero_texture()), "hero" (tokens/hero), "item" (key: the item's name; falls back to
## items/item), anything else: key is the stem. null when there is no picture at all.
func standing_token(kind: String, key: String, biome: String = "", id: String = "") -> Texture2D:
	var stem := key
	match kind:
		"monster":
			stem = "monsters/" + key
		"hero_class":
			stem = "tokens/hero_" + key.to_lower().replace(" ", "_")
		"hero":
			stem = "tokens/hero"
		"item":
			stem = "items/" + key.to_lower().replace(" ", "_")
	var v := standing_textures(stem, biome)
	if v.is_empty() and kind == "item":
		v = standing_textures("items/item", biome)
	if v.is_empty() and kind == "hero_class":
		v = standing_textures("tokens/hero", biome)
	if v.is_empty():
		return null
	return v[posmod(hash(id), v.size())] if id != "" else v[0]


## A hero without looks, standing (BoardView.hero_texture's 2.5D twin): [texture, tint?]:
## hero_<class> as drawn, else the grey hero tinted with the player's colour; [null, false].
func standing_hero_texture(cls: String, biome: String = "") -> Array:
	var v := standing_textures("tokens/hero_" + cls.to_lower().replace(" ", "_"), biome)
	if not v.is_empty():
		return [v[0], false]
	v = standing_textures("tokens/hero", biome)
	return [null, false] if v.is_empty() else [v[0], true]


## A hero's standing paper doll (BoardView.hero_token's 2.5D twin): HeroLooks' layers, tints and
## scale on a 32x48 frame (each layer's standing picture: a tall file, standing/, else its square
## layer at the frame's bottom), scaled by the species and height (nearest), feet at the bottom
## centre. Cached per look until clear(). null for a hero without looks (use standing_hero_texture).
func standing_hero(hero: Dictionary) -> Texture2D:
	if typeof(hero.get("looks")) != TYPE_DICTIONARY or (hero["looks"] as Dictionary).is_empty():
		return null
	HeroLooks.use_art(self)
	var key := "hero:" + HeroLooks.key(hero)
	if _made.has(key):
		return _made[key]
	var tex := ImageTexture.create_from_image(standing_hero_image(hero))
	_made[key] = tex
	return tex


## The standing doll as an Image (pure: the same hero gives the same pixels on every machine).
func standing_hero_image(hero: Dictionary) -> Image:
	var looks: Dictionary = hero.get("looks", {})
	var species := str(hero.get("species", ""))
	var class_id := str(hero.get("class_id", ""))
	var color_index := int(hero.get("color", 0))
	if looks.is_empty():
		looks = Looks.default_for(str(hero.get("name", "")), species)
	var frame := Image.create_empty(STAND_SIZE.x, STAND_SIZE.y, false, Image.FORMAT_RGBA8)
	for layer in HeroLooks.LAYERS:
		var folder: String = layer[0]
		var id := HeroLooks._layer_id(layer, looks, species, class_id)
		if id == "" or id == "none":
			continue
		var img := standing_layer(folder, id)
		if img == null:
			continue
		var tint := HeroLooks._tint_color(str(layer[2]), looks, color_index)
		if folder == "mark":
			tint = HeroLooks.mark_tint(tint, HeroLooks._tint_color("skin", looks, color_index))
		HeroLooks._tint(img, tint)
		frame.blend_rect(img, Rect2i(Vector2i.ZERO, STAND_SIZE), Vector2i.ZERO)
	var s := HeroLooks.scale_of(looks, species)
	frame.resize(maxi(8, roundi(STAND_SIZE.x * s)), maxi(12, roundi(STAND_SIZE.y * s)), Image.INTERPOLATE_NEAREST)
	return frame


## One paper-doll layer on the 32x48 frame (an RGBA8 copy, untinted), or null for nothing.
func standing_layer(folder: String, id: String) -> Image:
	var v := standing_textures(HeroLooks.LAYER_DIR + folder + "/" + id)
	var img: Image = null
	if not v.is_empty():
		img = _rgba(v[0])
		if is_standing(v[0]):
			return _fit(img, STAND_SIZE)
	else:
		img = HeroLooks.stand_in(folder, id)   # no file at all: HeroLooks' drawn stand-in
	return as_card(img) if img != null else null


## A square picture (its top-left 32x32) at the bottom of a 32x48 frame: a card's pixels on the
## standing frame, so square and standing layers line up at the feet.
static func as_card(src: Image) -> Image:
	var out := Image.create_empty(STAND_SIZE.x, STAND_SIZE.y, false, Image.FORMAT_RGBA8)
	var w := mini(STAND_SIZE.x, src.get_width())
	var h := mini(STAND_SIZE.x, src.get_height())
	out.blit_rect(src, Rect2i(0, 0, w, h), Vector2i((STAND_SIZE.x - w) / 2, STAND_SIZE.y - h))
	return out


static func _fit(src: Image, size: Vector2i) -> Image:
	if src.get_size() == size:
		return src
	var out := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	out.blit_rect(src, Rect2i(0, 0, mini(size.x, src.get_width()), mini(size.y, src.get_height())), Vector2i.ZERO)
	return out


static func _rgba(tex: Texture2D) -> Image:
	var img: Image = tex.get_image().duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img


# --- normal maps -----------------------------------------------------------------------------

## The normal map beside a loaded picture (<its stem>_n.png; a biome's picture falls back to the
## shared folder's map, since a recoloured face keeps its shape), or null: light it flat. Faces
## made here have none.
func normal_map(tex: Texture2D) -> Texture2D:
	var stem := stem_of(tex)
	if stem == "":
		return null
	var stems := [stem + NORMAL_SUFFIX]
	if stem.begins_with("regions/"):
		var rest := stem.trim_prefix("regions/")
		stems.append(rest.substr(rest.find("/") + 1) + NORMAL_SUFFIX)
	for s in stems:
		var v := textures(str(s))
		if not v.is_empty():
			return v[0]
	return null


# --- the list (the dev gallery's 2.5D page, tests/test_assets_25d.gd) ----------------------------

## Every 2.5D art name: [{stem, group, size: Vector2i}], groups "Faces", "Normal maps",
## "Standing heroes" (tokens/hero and the paper doll's layers), "Standing creatures" (every
## monster key: its standing stand-in, or its square token standing as a card).
static func names_25d() -> Array:
	var out: Array = []
	for k in FACE_NAMES:
		out.append({"stem": "tiles/" + str(FACE_NAMES[k]), "group": "Faces", "size": FACE_SIZE})
		if FACE_NAMES[k] == "wall_face":
			out.append({"stem": "tiles/wall_face_2", "group": "Faces", "size": FACE_SIZE})
	for n in ["tiles/wall_face" + NORMAL_SUFFIX, "tiles/wall_face_2" + NORMAL_SUFFIX]:
		out.append({"stem": n, "group": "Normal maps", "size": FACE_SIZE})
	out.append({"stem": "tokens/hero", "group": "Standing heroes", "size": STAND_SIZE})
	for stem in layer_stems():
		out.append({"stem": stem, "group": "Standing heroes", "size": STAND_SIZE})
	for key in GameData.monsters:
		out.append({"stem": "monsters/" + str(key), "group": "Standing creatures", "size": STAND_SIZE})
	return out


## Every paper-doll layer's stem (tokens/layers/<folder>/<id>): each species' body, the horned
## folk's horns, each class's outfit, the cloak, every hair style, beard and mark with a layer.
static func layer_stems() -> Array:
	GameData.ensure_loaded()
	var out: Array = []
	for sp in GameData.species:
		out.append(HeroLooks.LAYER_DIR + "body/" + str(sp))
	for sp in HeroLooks.HORNED:
		out.append(HeroLooks.LAYER_DIR + "horns/" + str(sp))
	for cls in GameData.classes:
		out.append(HeroLooks.LAYER_DIR + "outfit/" + str(cls))
	out.append(HeroLooks.LAYER_DIR + "cloak/cloak")
	for pair in [["hair_style", "hair"], ["beard", "beard"], ["mark", "mark"]]:
		for e in Looks.choices(pair[0]):
			var id := str(e.get("id", "")) if e is Dictionary else str(e)
			if id != "" and id != "none" and id != "shaved":
				out.append(HeroLooks.LAYER_DIR + "%s/%s" % [pair[1], id])
	return out
