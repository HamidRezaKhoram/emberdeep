class_name Assets25dTests
extends RefCounted
## Tests for the 2.5D art names (0.13.0 T5, ROADMAP "The 2.5D art spec and pipeline for the
## owner"; DESIGN_NOTES 9.8; docs/ASSETS.md "The 2.5D art"; scripts/view/asset_library.gd):
## - every new name has a stand-in: the faces (tiles/<kind>_face.png, 32x48) in tiles/ and in
##   every biome's folder, the wall faces' normal maps, a standing token (32x48, the feet on the
##   bottom row's centre) for the grey hero and every paper-doll layer, and for every creature
##   either its standing stand-in or its square token standing as a card;
## - every new name falls back when its file is missing: a wall face drawn in the wall's colour
##   (the wall top's, else MapView's, darkened 25 %), a door, stair or rubble face stretched from
##   its square tile (else drawn with its mark), a square token stands as a card, a standing doll
##   from square layers, no normal map;
## - the chain: biome folders over the shared ones, the owner's tall file over standing/, variants;
## - the face reads the same in both views (the standing doll's head is the top-down doll's);
## - none of it touches the top-down view's names or colours.
## Run from test_main.gd: Assets25dTests.run(self).

const ROOT := "user://test_art_25d/"
const BIOMES := ["cellars", "overgrown", "mines", "crypt", "fungal_deep", "root_hollows", "barrows", "under_court",
	"howes", "sea_caves", "drowned_hall", "ice_graves", "black_river", "mill_deeps", "old_workings", "warrens", "sump"]
const T := DungeonGenerator.Tile


static func run(t: Node) -> void:
	_test_stand_ins(t)
	_test_standing_stand_ins(t)
	_test_face_fallbacks(t)
	_test_chain(t)
	_test_standing_fallbacks(t)
	_test_standing_hero(t)
	_test_top_down_untouched(t)
	_test_gallery(t)
	_remove_tree(ROOT)


# --- the shipped stand-ins ----------------------------------------------------------------------

static func _test_stand_ins(t: Node) -> void:
	var lib := AssetLibrary.new("res://art/")
	var missing: Array = []
	var wrong_size: Array = []
	for biome in [""] + BIOMES:
		for kind in AssetLibrary.FACE_NAMES:
			var v := lib.face_textures(kind, biome)
			var tex: Texture2D = v[0] if not v.is_empty() else null
			var want: String = AssetLibrary.region_stems("tiles/" + str(AssetLibrary.FACE_NAMES[kind]), biome)[0]
			if tex == null or AssetLibrary.fallback_of(tex) != "" or lib.stem_of(tex) != want:
				missing.append(want)
			elif tex.get_size() != Vector2(AssetLibrary.FACE_SIZE):
				wrong_size.append("%s %s" % [want, tex.get_size()])
		if lib.face_textures(T.WALL, biome).size() < 2:
			missing.append("%s wall_face_2" % biome)
	t.check(missing.is_empty(), "2.5D art: every face has its stand-in in tiles/ and in every biome's folder (%d names x %d) %s" % [AssetLibrary.FACE_NAMES.size(), BIOMES.size() + 1, str(missing.slice(0, 6))])
	t.check(wrong_size.is_empty(), "2.5D art: every face is 32 wide x 48 tall %s" % str(wrong_size.slice(0, 4)))
	t.check(lib.face_textures(T.FLOOR).is_empty() and lib.face(T.FLOOR) == null, "2.5D art: the floor doesn't stand (no face)")
	# a biome's face is its own colours, not the shared grey set
	var shared := lib.wall_face("").get_image().get_pixel(16, 20)
	var green := lib.wall_face("overgrown").get_image().get_pixel(16, 20)
	t.check(not shared.is_equal_approx(green), "2.5D art: the overgrown wall face is recoloured (%s vs %s)" % [green, shared])
	# normal maps: the wall faces have one, in every biome (the shared map: a recoloured face keeps its shape); doors none
	var nm := lib.normal_map(lib.wall_face(""))
	t.check(nm != null and lib.stem_of(nm) == "tiles/wall_face_n" and nm.get_size() == Vector2(32, 48), "2.5D art: tiles/wall_face_n.png is the wall face's normal map")
	var nm2 := lib.normal_map(lib.face_textures(T.WALL, "mines")[1])
	t.check(nm2 != null and lib.stem_of(nm2) == "tiles/wall_face_2_n", "2.5D art: a biome's wall_face_2 finds the shared folder's normal map")
	var blue_up := nm.get_image().get_pixel(16, 20)
	t.check(blue_up.b > 0.7 and absf(blue_up.r - 0.5) < 0.3, "2.5D art: the normal map points out of the wall (%s)" % blue_up)
	t.check(lib.normal_map(lib.door_face(T.DOOR_UNEXPLORED)) == null, "2.5D art: a face without a normal map lights flat (null)")
	t.check(lib.normal_map(lib.face_fallback(T.WALL, "nowhere")) == null, "2.5D art: a made face has no normal map")


static func _test_standing_stand_ins(t: Node) -> void:
	var lib := AssetLibrary.new("res://art/")
	var bad: Array = []
	var groups := {}
	for n in AssetLibrary.names_25d():
		groups[n["group"]] = int(groups.get(n["group"], 0)) + 1
		if n["group"] != "Standing heroes":
			continue
		var tex := lib.standing_token("", str(n["stem"]))
		if lib.standing_source(str(n["stem"])) != "standing" or tex.get_size() != Vector2(32, 48):
			bad.append(n["stem"])
	t.check(bad.is_empty() and int(groups.get("Standing heroes", 0)) >= 28, "2.5D art: the grey hero and every paper-doll layer (%d) have a 32x48 standing stand-in %s" % [groups.get("Standing heroes", 0), str(bad.slice(0, 5))])
	t.check(int(groups.get("Faces", 0)) == AssetLibrary.FACE_NAMES.size() + 1 and int(groups.get("Normal maps", 0)) == 2, "2.5D art: the list names every face (and wall_face_2) and both normal maps %s" % str(groups))
	# every creature with a token stands: its standing stand-in, or its square token as a card
	var standing := 0
	var cards := 0
	var none: Array = []
	var feet: Array = []
	for key in GameData.monsters:
		var stem := "monsters/" + str(key)
		if lib.textures(stem).is_empty():
			continue   # no token at all: both views draw its shape
		match lib.standing_source(stem):
			"standing":
				standing += 1
				var img := lib.standing_token("monster", str(key)).get_image()
				if img.get_size() != Vector2i(32, 48) or not _feet_at_bottom(img):
					feet.append(key)
			"card":
				cards += 1
			_:
				none.append(key)
	t.check(none.is_empty() and standing >= 20 and cards >= 8, "2.5D art: every creature with a token stands (%d standing stand-ins, %d cards) %s" % [standing, cards, str(none)])
	t.check(feet.is_empty(), "2.5D art: every standing creature is 32x48 with something on its bottom rows, near the middle (its feet or its shadow) %s" % str(feet))
	# a figure keeps its face: the standing goblin's top 16 rows are the square goblin's
	var sq: Image = (lib.textures("monsters/goblin")[0] as Texture2D).get_image()
	var st := lib.standing_token("monster", "goblin").get_image()
	t.check(_rows_equal(sq, Vector2i.ZERO, st, Vector2i.ZERO, 32, 16), "2.5D art: a standing figure's head is its square token's (rows 0-15 unchanged)")
	# the same creature id picks the same variant in both views (one variant today: always the first)
	t.check(lib.standing_token("monster", "goblin", "", "m7") == lib.standing_token("monster", "goblin", "", "m7"), "2.5D art: a creature's standing variant is stable")
	t.check(lib.standing_token("monster", "no_such_creature") == null, "2.5D art: a creature with no picture at all gives null (the board draws its shape)")


## Equal within 8-bit rounding (a made face is stored as RGBA8).
static func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.006 and absf(a.g - b.g) < 0.006 and absf(a.b - b.b) < 0.006 and absf(a.a - b.a) < 0.006


static func _feet_at_bottom(img: Image) -> bool:
	for y in range(img.get_height() - 4, img.get_height()):
		for x in range(8, 24):
			if img.get_pixel(x, y).a > 0.5:
				return true
	return false


static func _rows_equal(a: Image, at_a: Vector2i, b: Image, at_b: Vector2i, w: int, h: int) -> bool:
	for y in h:
		for x in w:
			if not a.get_pixel(at_a.x + x, at_a.y + y).is_equal_approx(b.get_pixel(at_b.x + x, at_b.y + y)):
				return false
	return true


# --- fallbacks ---------------------------------------------------------------------------------

static func _test_face_fallbacks(t: Node) -> void:
	_remove_tree(ROOT)
	DirAccess.make_dir_recursive_absolute(ROOT)
	var lib := AssetLibrary.new(ROOT, true)
	var wall := lib.wall_face()
	var want: Color = AssetLibrary.FALLBACK_COLORS[T.WALL].darkened(AssetLibrary.FACE_FRONT_DARKEN)
	t.check(wall != null and AssetLibrary.fallback_of(wall) == "colour" and wall.get_size() == Vector2(32, 48), "2.5D fallback: no wall face, no wall: a 32x48 face is drawn")
	t.check(wall != null and _near(wall.get_image().get_pixel(16, 24), want), "2.5D fallback: in MapView's wall colour, 25%% darker (%s, want %s)" % [wall.get_image().get_pixel(16, 24) if wall else null, want])
	t.check(wall != null and wall.get_image().get_pixel(16, 0).get_luminance() > wall.get_image().get_pixel(16, 24).get_luminance()
		and wall.get_image().get_pixel(16, 47).get_luminance() < wall.get_image().get_pixel(16, 24).get_luminance(), "2.5D fallback: a lit lip on top, a shadow at the foot")
	t.check(lib.wall_face() == wall, "2.5D fallback: made once, then cached")
	for kind in AssetLibrary.FACE_NAMES:
		var f := lib.face(kind)
		if f == null or AssetLibrary.fallback_of(f) != "colour" or f.get_size() != Vector2(32, 48):
			t.check(false, "2.5D fallback: every kind's face is drawn with no file and no tile (%s)" % AssetLibrary.FACE_NAMES[kind])
			return
	var locked := lib.door_face(T.DOOR_LOCKED).get_image()
	t.check(locked.get_pixel(15, 30).is_equal_approx(Color("2a2230")), "2.5D fallback: a drawn locked door's face carries the keyhole")
	t.check(lib.door_face(T.DOOR_OPEN).get_image().get_pixel(16, 30).a == 0.0, "2.5D fallback: a drawn open door's face shows through its doorway")
	t.check(not lib.door_face(T.DOOR_TRAPPED).get_image().get_pixel(16, 24).is_equal_approx(lib.door_face(T.DOOR_UNEXPLORED).get_image().get_pixel(16, 24)), "2.5D fallback: a found trap's door face differs from a plain one (the cross)")
	# the wall's colour: from its top tile when there is one
	_write_png(ROOT + "tiles/wall.png", Vector2i(32, 32), Color(0.6, 0.2, 0.2))
	_write_png(ROOT + "regions/mines/tiles/wall.png", Vector2i(32, 32), Color(0.2, 0.5, 0.2))
	lib.clear()
	t.check(_near(lib.wall_face().get_image().get_pixel(16, 24), Color(0.6, 0.2, 0.2).darkened(0.25)), "2.5D fallback: the face takes the wall top's colour, 25 percent darker")
	t.check(_near(lib.wall_face("mines").get_image().get_pixel(16, 24), Color(0.2, 0.5, 0.2).darkened(0.25)), "2.5D fallback: a biome's face takes its own wall top's colour")
	t.check(_near(lib.wall_face("nowhere").get_image().get_pixel(16, 24), Color(0.6, 0.2, 0.2).darkened(0.25)), "2.5D fallback: a biome without its own wall uses the shared one's")
	# a door's face from its door tile, stretched: row y of the face shows row y*2/3 of the tile
	var door := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		door.fill_rect(Rect2i(0, y, 32, 1), Color(y / 31.0, 0.3, 0.1))
	DirAccess.make_dir_recursive_absolute(ROOT + "tiles")
	door.save_png(ROOT + "tiles/door_closed.png")
	_write_png(ROOT + "tiles/stairs_down.png", Vector2i(32, 32), Color.DIM_GRAY)
	lib.clear()
	var df := lib.door_face(T.DOOR_UNEXPLORED)
	var rows_ok := df.get_size() == Vector2(32, 48)
	for y in 48:
		rows_ok = rows_ok and df.get_image().get_pixel(5, y).is_equal_approx(door.get_pixel(5, y * 32 / 48))
	t.check(AssetLibrary.fallback_of(df) == "tile" and rows_ok, "2.5D fallback: a missing door face is its door tile stretched to 32x48 (rows 1.5x, nearest)")
	t.check(AssetLibrary.fallback_of(lib.stair_face()) == "tile" and lib.stair_face().get_image().get_pixel(3, 40).is_equal_approx(Color.DIM_GRAY), "2.5D fallback: a missing stairs face is the stairs tile stretched")
	t.check(AssetLibrary.fallback_of(lib.door_face(T.DOOR_LOCKED)) == "colour", "2.5D fallback: a door kind with neither face nor tile is drawn")
	# a file, once there, wins (after clear(): F8)
	lib.wall_face()
	_write_png(ROOT + "tiles/wall_face.png", Vector2i(32, 48), Color.BLUE)
	t.check(AssetLibrary.fallback_of(lib.wall_face()) == "colour", "2.5D fallback: cached until clear()")
	lib.clear()
	t.check(AssetLibrary.fallback_of(lib.wall_face()) == "" and lib.wall_face().get_image().get_pixel(0, 0).is_equal_approx(Color.BLUE), "2.5D fallback: after clear() the new wall face is used")
	t.check(lib.normal_map(lib.wall_face()) == null, "2.5D fallback: no _n.png, no normal map")


static func _test_chain(t: Node) -> void:
	_remove_tree(ROOT)
	_write_png(ROOT + "tiles/wall_face.png", Vector2i(32, 48), Color.BLUE)
	_write_png(ROOT + "tiles/wall_face_2.png", Vector2i(32, 48), Color.CYAN)
	_write_png(ROOT + "tiles/wall_face_n.png", Vector2i(32, 48), Color(0.5, 0.5, 1.0))
	_write_png(ROOT + "tiles/wall_face_2_n.png", Vector2i(32, 48), Color(0.4, 0.5, 1.0))
	_write_png(ROOT + "regions/mines/tiles/wall_face.png", Vector2i(32, 48), Color.GREEN)
	_write_png(ROOT + "regions/crypt/tiles/door_open_face.png", Vector2i(32, 48), Color.RED)
	var lib := AssetLibrary.new(ROOT, true)
	t.check(AssetLibrary.region_stems("tiles/wall_face", "mines") == ["regions/mines/tiles/wall_face", "tiles/wall_face"] and AssetLibrary.region_stems("x", "") == ["x"], "2.5D chain: regions/<biome>/<name>, then <name>")
	t.check(lib.face_textures(T.WALL).size() == 2, "2.5D chain: wall face variants (wall_face, wall_face_2)")
	t.check(lib.wall_face("mines").get_image().get_pixel(0, 0).is_equal_approx(Color.GREEN) and lib.face_textures(T.WALL, "mines").size() == 1, "2.5D chain: a biome's own face wins (with its own variants)")
	t.check(lib.wall_face("cellars").get_image().get_pixel(0, 0).is_equal_approx(Color.BLUE), "2.5D chain: a biome without its own face uses the shared one")
	t.check(lib.door_face(T.DOOR_OPEN, "crypt").get_image().get_pixel(0, 0).is_equal_approx(Color.RED), "2.5D chain: a biome's door face")
	var stable := true
	var seen := {}
	for x in 12:
		var f := lib.wall_face("", Vector2i(x, 3), 99)
		seen[f] = true
		stable = stable and f == lib.wall_face("", Vector2i(x, 3), 99)
	t.check(stable and seen.size() == 2, "2.5D chain: a wall's face variant is picked from its square and the seed, stably")
	t.check(lib.stem_of(lib.normal_map(lib.face_textures(T.WALL)[1])) == "tiles/wall_face_2_n", "2.5D chain: each variant has its own normal map (wall_face_2_n)")
	t.check(lib.stem_of(lib.normal_map(lib.wall_face("mines"))) == "tiles/wall_face_n", "2.5D chain: a biome's face without its own _n uses the shared map")
	_write_png(ROOT + "regions/mines/tiles/wall_face_n.png", Vector2i(32, 48), Color(0.6, 0.5, 1.0))
	lib.clear()
	t.check(lib.stem_of(lib.normal_map(lib.wall_face("mines"))) == "regions/mines/tiles/wall_face_n", "2.5D chain: a biome's own normal map wins")


static func _test_standing_fallbacks(t: Node) -> void:
	_remove_tree(ROOT)
	_write_png(ROOT + "monsters/goblin.png", Vector2i(32, 32), Color.GREEN)
	_write_png(ROOT + "monsters/wolf.png", Vector2i(32, 32), Color.GRAY)
	_write_png(ROOT + "standing/monsters/wolf.png", Vector2i(32, 48), Color.WHITE)
	_write_png(ROOT + "tokens/hero.png", Vector2i(32, 32), Color.LIGHT_GRAY)
	_write_png(ROOT + "items/item.png", Vector2i(32, 32), Color.GOLD)
	var lib := AssetLibrary.new(ROOT, true)
	var gob := lib.standing_token("monster", "goblin")
	t.check(gob != null and gob.get_size() == Vector2(32, 32) and lib.standing_source("monsters/goblin") == "card" and not AssetLibrary.is_standing(gob), "2.5D fallback: a square token with no standing picture stands as a card (itself)")
	t.check(AssetLibrary.feet_offset(gob) == Vector2(0, 16) and AssetLibrary.feet_offset(lib.standing_token("monster", "wolf")) == Vector2(0, 24), "2.5D: feet_offset puts the bottom centre on the origin (a card 16 px, a figure 24 px)")
	t.check(lib.standing_source("monsters/wolf") == "standing" and lib.standing_token("monster", "wolf").get_image().get_pixel(0, 0).is_equal_approx(Color.WHITE), "2.5D: standing/<stem> stands over the square token")
	_write_png(ROOT + "monsters/wolf.png", Vector2i(32, 48), Color.BROWN)
	lib.clear()
	t.check(lib.standing_source("monsters/wolf") == "tall" and lib.standing_token("monster", "wolf").get_image().get_pixel(0, 0).is_equal_approx(Color.BROWN), "2.5D: the owner's tall monsters/<key>.png wins over standing/ (the spec's own name)")
	_write_png(ROOT + "regions/crypt/standing/monsters/goblin.png", Vector2i(32, 48), Color.PURPLE)
	lib.clear()
	t.check(lib.standing_token("monster", "goblin", "crypt").get_image().get_pixel(0, 0).is_equal_approx(Color.PURPLE) and lib.standing_source("monsters/goblin") == "card", "2.5D: a biome folder overrides standing tokens too")
	t.check(lib.standing_token("item", "old coin") != null and lib.stem_of(lib.standing_token("item", "old coin")) == "items/item", "2.5D: an item with no picture of its own stands as items/item")
	var h := lib.standing_hero_texture("Fighter")
	t.check(h[0] != null and h[1] == true, "2.5D: a class with no token of its own: the grey hero, tinted by the caller")
	t.check(lib.standing_token("monster", "ogre") == null and lib.standing_source("monsters/ogre") == "", "2.5D: no picture at all: null")
	_write_png(ROOT + "monsters/ogre.png", Vector2i(32, 40), Color.ORANGE)
	lib.clear()
	t.check(lib.standing_source("monsters/ogre") == "tall", "2.5D: 32x40 is tall enough to stand (CARD_RATIO %.2f)" % AssetLibrary.CARD_RATIO)


# --- the standing paper doll -------------------------------------------------------------------

static func _hero(species: String, cls: String, height: String = "average") -> Dictionary:
	var looks := Looks.default_for("Tamsin", species)
	looks["height"] = height
	return {"name": "Tamsin", "species": species, "class_id": cls, "color": 1, "looks": looks}


static func _test_standing_hero(t: Node) -> void:
	var lib := AssetLibrary.new("res://art/")
	var h := _hero("human", "fighter")
	HeroLooks.use_art(lib)
	var img := lib.standing_hero_image(h)
	t.check(img.get_size() == Vector2i(32, 48), "2.5D doll: an average human stands 32x48")
	var top := HeroLooks.compose(h["looks"], "human", "fighter", 1)
	t.check(_rows_equal(top, Vector2i(4, 8), img, Vector2i.ZERO, 32, 16), "2.5D doll: the standing doll's head is the top-down doll's (rows 0-15, same tints)")
	t.check(_feet_at_bottom(img), "2.5D doll: the feet on the bottom rows")
	t.check(lib.standing_hero(h) == lib.standing_hero(h) and lib.standing_hero({"name": "x"}) == null, "2.5D doll: cached per look; no looks: null")
	var big := lib.standing_hero_image(_hero("goliath", "fighter", "tall"))
	var small := lib.standing_hero_image(_hero("halfling", "rogue", "short"))
	var s := HeroLooks.scale_of(_hero("goliath", "fighter", "tall")["looks"], "goliath")
	t.check(big.get_size() == Vector2i(roundi(32 * s), roundi(48 * s)) and small.get_height() < 48 and big.get_height() > 48, "2.5D doll: species and height scale it (goliath %s, halfling %s)" % [big.get_size(), small.get_size()])
	t.check(lib.standing_hero_image(h).get_data() == lib.standing_hero_image(h).get_data(), "2.5D doll: the same hero gives the same pixels")
	# fallbacks: no layer files at all: HeroLooks' drawn stand-ins on the standing frame (a card)
	_remove_tree(ROOT)
	DirAccess.make_dir_recursive_absolute(ROOT)
	var empty := AssetLibrary.new(ROOT, true)
	HeroLooks.use_art(empty)
	var card := empty.standing_hero_image(h)
	var square := HeroLooks.compose(h["looks"], "human", "fighter", 1)
	t.check(card.get_size() == Vector2i(32, 48) and _rows_equal(square, Vector2i(4, 8), card, Vector2i(0, 16), 32, 32), "2.5D doll: with no layers at all, the drawn square doll stands as a card at the frame's bottom")
	# a square layer file stands as a card; a standing one is used; a tall file under the layer's own name wins
	_write_png(ROOT + "tokens/layers/body/human.png", Vector2i(32, 32), Color(0.9, 0.9, 0.9))
	empty.clear()
	t.check(empty.standing_layer("body", "human").get_pixel(0, 16).a > 0.5 and empty.standing_layer("body", "human").get_pixel(0, 15).a == 0.0, "2.5D doll: a square layer sits at the standing frame's bottom")
	_write_png(ROOT + "standing/tokens/layers/body/human.png", Vector2i(32, 48), Color(0.8, 0.8, 0.8))
	empty.clear()
	t.check(empty.standing_layer("body", "human").get_pixel(0, 0).is_equal_approx(Color(0.8, 0.8, 0.8)), "2.5D doll: standing/tokens/layers/... is used")
	HeroLooks.use_art(AssetLibrary.new("res://art/"))   # leave the shared doll cache on the shipped art


# --- the top-down view keeps its own ----------------------------------------------------------

static func _test_top_down_untouched(t: Node) -> void:
	var mv: Script = load("res://scripts/world/map_view.gd")
	var colors: Dictionary = mv.get_script_constant_map()["COLORS"]
	var marks: Dictionary = mv.get_script_constant_map()["MARKS"]
	t.check(colors == AssetLibrary.FALLBACK_COLORS and marks == AssetLibrary.FALLBACK_MARKS, "2.5D: the faces' fallback colours and marks are MapView's")
	var names := {}
	for n in BoardView.TILE_NAMES.values():
		names[n] = true
	var clash: Array = []
	for n in AssetLibrary.names_25d():
		if names.has(str(n["stem"]).get_file()) and str(n["group"]) == "Faces":
			clash.append(n["stem"])
	t.check(clash.is_empty() and AssetLibrary.FACE_NAMES.size() == BoardView.TILE_NAMES.size() - 1, "2.5D: every tile kind but the floor has a face, and no face reuses a top-down name %s" % str(clash))
	# the square tokens the top-down view draws are untouched: still 32x32, never the standing pictures
	var lib := AssetLibrary.new("res://art/")
	var tall: Array = []
	for stem in ["monsters/goblin", "monsters/ogre", "tokens/hero", "tokens/layers/body/human", "tiles/wall", "tiles/door_closed"]:
		var v := lib.textures(stem)
		if v.is_empty() or (v[0] as Texture2D).get_size() != Vector2(32, 32):
			tall.append(stem)
	t.check(tall.is_empty(), "2.5D: the top-down tokens and tiles are still 32x32 %s" % str(tall))


# --- the dev gallery's 2.5D page -------------------------------------------------------------

static func _test_gallery(t: Node) -> void:
	var lib := AssetLibrary.new("res://art/")
	var faces := DevGallery.face_rows(lib)
	t.check(faces.size() == AssetLibrary.FACE_NAMES.size() * (BiomeLook.ids().size() + 1), "2.5D gallery: every face of every biome is on the page (%d)" % faces.size())
	t.check(faces.all(func(r): return r["how"] == "generated"), "2.5D gallery: today's faces are make-placeholders.py's (generated.json knows them) %s" % str(faces.filter(func(r): return r["how"] != "generated").map(func(r): return r["stem"]).slice(0, 4)))
	var stand := DevGallery.standing_rows(lib)
	var stems := stand.map(func(r): return r["stem"])
	var absent: Array = AssetLibrary.layer_stems().filter(func(s): return not s in stems)
	t.check(absent.is_empty() and "tokens/hero" in stems and "monsters/goblin" in stems and "monsters/wolf" in stems, "2.5D gallery: every standing name with a picture is on the page %s" % str(absent))
	var made: Array = stand.filter(func(r): return r["source"] == "standing")
	t.check(made.size() >= 50 and made.all(func(r): return r["status"] == "generated"), "2.5D gallery: every standing stand-in (%d) is make-placeholders.py's %s" % [made.size(), str(made.filter(func(r): return r["status"] != "generated").map(func(r): return r["stem"]).slice(0, 4))])
	t.check(DevPanel.GALLERY_PAGES.has("2.5D"), "2.5D gallery: the dev panel has the 2.5D page")


# --- helpers ---------------------------------------------------------------------------------

static func _write_png(path: String, size: Vector2i, color: Color) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(color)
	img.save_png(path)


static func _remove_tree(dir: String) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for f in da.get_files():
		da.remove(f)
	for sub in da.get_directories():
		_remove_tree(dir.path_join(sub))
	DirAccess.remove_absolute(dir)
